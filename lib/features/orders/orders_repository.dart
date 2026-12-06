import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../../database/database_helper.dart';
import '../../models/deleted_cart_item.dart';
import '../../models/order.dart';
import '../../models/order_item.dart';

class TopSellingProduct {
  final int productId;
  final String productName;
  final double quantitySold;
  final double totalRevenue;

  TopSellingProduct({
    required this.productId,
    required this.productName,
    required this.quantitySold,
    required this.totalRevenue,
  });
}

class CashierSalesSummary {
  final String cashierName;
  final int totalOrders;
  final double totalSales;
  final double cashSales;
  final double cardSales;
  final double creditSales;
  final double avgOrderValue;

  CashierSalesSummary({
    required this.cashierName,
    required this.totalOrders,
    required this.totalSales,
    required this.cashSales,
    required this.cardSales,
    required this.creditSales,
    required this.avgOrderValue,
  });
}

class ProductNetProfitSummary {
  final int productId;
  final String productName;
  final double buyPrice;
  final double sellPrice;
  final double quantitySold;
  final double totalRevenue;
  final double totalCost;
  final double netProfit;
  final double profitPercentage;

  ProductNetProfitSummary({
    required this.productId,
    required this.productName,
    required this.buyPrice,
    required this.sellPrice,
    required this.quantitySold,
    required this.totalRevenue,
    required this.totalCost,
    required this.netProfit,
    required this.profitPercentage,
  });
}

class OrdersRepository {
  final DatabaseHelper _databaseHelper = DatabaseHelper.instance;

  Future<void> _deductRawMaterialRecipeStock(DatabaseExecutor db, int productId, double soldQuantity) async {
    try {
      final recipes = await db.rawQuery('''
        SELECT raw_material_id, quantity_required
        FROM product_recipes
        WHERE product_id = ?
      ''', [productId]);

      for (final r in recipes) {
        final rawMatId = r['raw_material_id'] as int;
        final qtyReq = (r['quantity_required'] as num).toDouble();
        final totalDeduct = qtyReq * soldQuantity;

        await db.rawUpdate('''
          UPDATE raw_materials
          SET stock_quantity = stock_quantity - ?
          WHERE id = ?
        ''', [totalDeduct, rawMatId]);
      }
    } catch (e) {
      debugPrint('Error deducting raw material recipe stock: $e');
    }
  }

  Future<String> _getEffectiveBusinessDate(DatabaseExecutor txn, {int? shiftId}) async {
    try {
      final lastClosingRows = await txn.rawQuery('''
        SELECT MAX(created_at) AS last_closed
        FROM daily_treasury
      ''');
      String? lastClosedAt;
      if (lastClosingRows.isNotEmpty && lastClosingRows.first['last_closed'] != null) {
        lastClosedAt = lastClosingRows.first['last_closed'] as String;
      }

      String query = '''
        SELECT business_date, created_at
        FROM orders
        WHERE status IN ('COMPLETED', 'OPEN', 'SUSPENDED')
      ''';
      List<dynamic> args = [];
      if (lastClosedAt != null && lastClosedAt.isNotEmpty) {
        query += ' AND created_at > ? ';
        args.add(lastClosedAt);
      }
      query += ' ORDER BY created_at ASC LIMIT 1';

      final sessionOrders = await txn.rawQuery(query, args);
      if (sessionOrders.isNotEmpty) {
        final bDate = sessionOrders.first['business_date'] as String?;
        if (bDate != null && bDate.isNotEmpty) {
          return bDate;
        }
        final cAt = sessionOrders.first['created_at'] as String;
        return cAt.substring(0, 10);
      }
    } catch (e) {
      debugPrint('Error getting effective business date: $e');
    }
    return DateTime.now().toIso8601String().substring(0, 10);
  }

  Future<void> finalizeShiftOrdersBusinessDate(String businessDate, String closedAtIso) async {
    try {
      final db = await _databaseHelper.database;
      final lastClosingRows = await db.rawQuery('''
        SELECT MAX(created_at) AS last_closed
        FROM daily_treasury
        WHERE created_at < ?
      ''', [closedAtIso]);

      String? prevClosedAt;
      if (lastClosingRows.isNotEmpty && lastClosingRows.first['last_closed'] != null) {
        prevClosedAt = lastClosingRows.first['last_closed'] as String;
      }

      String whereClause = "WHERE (business_date IS NULL OR business_date = '')";
      List<dynamic> args = [];
      if (prevClosedAt != null && prevClosedAt.isNotEmpty) {
        whereClause += " AND created_at > ?";
        args.add(prevClosedAt);
      }

      await db.rawUpdate('''
        UPDATE orders
        SET business_date = ?
        $whereClause
      ''', [businessDate, ...args]);
    } catch (e) {
      debugPrint('Error finalizing shift orders business date: $e');
    }
  }

  Future<double> getShiftTotalCost(String? lastClosedTimestamp) async {
    try {
      final db = await _databaseHelper.database;
      String whereClause = "WHERE o.status = 'COMPLETED'";
      List<dynamic> args = [];

      if (lastClosedTimestamp != null && lastClosedTimestamp.isNotEmpty) {
        whereClause += " AND o.created_at > ?";
        args.add(lastClosedTimestamp);
      }

      final result = await db.rawQuery('''
        SELECT SUM(oi.quantity * COALESCE(NULLIF(oi.buy_price, 0.0), p.buy_price, 0.0)) AS total_cost
        FROM order_items oi
        JOIN orders o ON oi.order_id = o.id
        LEFT JOIN products p ON oi.product_id = p.id
        $whereClause
      ''', args);

      if (result.isNotEmpty && result.first['total_cost'] != null) {
        return (result.first['total_cost'] as num).toDouble();
      }
    } catch (e) {
      debugPrint('Error getting shift total cost: $e');
    }
    return 0.0;
  }

  Future<OrderModel?> getOpenOrderByTable(int tableId) async {
    final db = await _databaseHelper.database;
    final maps = await db.rawQuery('''
      SELECT o.*, c.name as customer_name
      FROM orders o
      LEFT JOIN customers c ON o.customer_id = c.id
      WHERE o.table_id = ? AND o.status IN ('OPEN', 'SUSPENDED')
      ORDER BY o.id DESC
      LIMIT 1
    ''', [tableId]);

    if (maps.isEmpty) return null;
    return OrderModel.fromMap(maps.first, customerName: maps.first['customer_name'] as String?);
  }

  Future<int> createOrder(OrderModel order, List<OrderItemModel> items) async {
    final db = await _databaseHelper.database;

    return await db.transaction((txn) async {
      final bDate = order.businessDate ?? await _getEffectiveBusinessDate(txn, shiftId: order.shiftId);
      final orderWithBDate = order.copyWith(businessDate: bDate);
      final orderId = await txn.insert('orders', orderWithBDate.toMap());

      for (final item in items) {
        final itemWithOrderId = item.copyWith(orderId: orderId);
        await txn.insert('order_items', itemWithOrderId.toMap());

        if (order.status == 'COMPLETED') {
          await txn.rawUpdate('''
            UPDATE products
            SET stock_quantity = stock_quantity - ?
            WHERE id = ? AND track_stock = 1
          ''', [item.quantity, item.productId]);
          await _deductRawMaterialRecipeStock(txn, item.productId, item.quantity);
        }
      }

      if (order.orderType == 'DINE_IN' && order.tableId != null) {
        final tableStatus = order.status == 'COMPLETED' ? 0 : 1;
        await txn.update(
          'restaurant_tables',
          {'status': tableStatus},
          where: 'id = ?',
          whereArgs: [order.tableId],
        );
      }

      return orderId;
    });
  }

  Future<void> _ensureDeletedCartItemsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS deleted_cart_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER,
        table_id INTEGER,
        table_name TEXT,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        quantity REAL NOT NULL,
        price REAL NOT NULL,
        total_amount REAL NOT NULL,
        deleted_by TEXT,
        shift_id INTEGER,
        business_date TEXT,
        created_at TEXT NOT NULL
      );
    ''');
  }

  Future<void> _recordDeletedOrderItems(
    DatabaseExecutor txn, {
    required List<int> oldOrderIds,
    required List<OrderItemModel> newItems,
    int? tableId,
    String? deletedBy,
    int? shiftId,
    String? businessDate,
  }) async {
    if (oldOrderIds.isEmpty) return;
    await _ensureDeletedCartItemsTable(txn);

    final placeholders = List.filled(oldOrderIds.length, '?').join(',');
    final oldRows = await txn.rawQuery('''
      SELECT oi.product_id,
             COALESCE(p.name, 'صنف غير معروف #' || oi.product_id) AS product_name,
             oi.price,
             oi.quantity,
             COALESCE(oi.discount, 0.0) AS discount
      FROM order_items oi
      LEFT JOIN products p ON oi.product_id = p.id
      WHERE oi.order_id IN ($placeholders)
    ''', oldOrderIds);

    if (oldRows.isEmpty) return;

    String? tableName;
    if (tableId != null) {
      final tRows = await txn.query(
        'restaurant_tables',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [tableId],
        limit: 1,
      );
      if (tRows.isNotEmpty) {
        tableName = tRows.first['name'] as String?;
      }
    }

    final Map<String, Map<String, dynamic>> oldGrouped = {};
    for (final row in oldRows) {
      final pid = row['product_id'] as int;
      final pName = row['product_name'] as String? ?? 'صنف غير معروف #$pid';
      final price = (row['price'] as num? ?? 0.0).toDouble();
      final qty = (row['quantity'] as num? ?? 0.0).toDouble();
      final discount = (row['discount'] as num? ?? 0.0).toDouble();
      final netTotal = (price * qty) - discount;
      final key = '${pid}_${price.toStringAsFixed(2)}';

      final existing = oldGrouped[key];
      if (existing == null) {
        oldGrouped[key] = {
          'product_id': pid,
          'product_name': pName,
          'price': price,
          'quantity': qty,
          'net_total': netTotal,
        };
      } else {
        existing['quantity'] = (existing['quantity'] as double) + qty;
        existing['net_total'] = (existing['net_total'] as double) + netTotal;
      }
    }

    final Map<String, double> newQtyByKey = {};
    for (final item in newItems) {
      final key = '${item.productId}_${item.price.toStringAsFixed(2)}';
      newQtyByKey[key] = (newQtyByKey[key] ?? 0.0) + item.quantity;
    }

    final nowIso = DateTime.now().toIso8601String();
    final bDate = businessDate ?? await _getEffectiveBusinessDate(txn, shiftId: shiftId);

    for (final entry in oldGrouped.entries) {
      final oldQty = entry.value['quantity'] as double;
      final newQty = newQtyByKey[entry.key] ?? 0.0;
      final deletedQty = oldQty - newQty;

      if (deletedQty > 0.001) {
        final price = entry.value['price'] as double;
        final netTotal = entry.value['net_total'] as double;
        final unitNetPrice = oldQty > 0 ? (netTotal / oldQty) : price;
        final deletedAmount = deletedQty * unitNetPrice;

        await txn.insert('deleted_cart_items', {
          'order_id': oldOrderIds.first,
          'table_id': tableId,
          'table_name': tableName,
          'product_id': entry.value['product_id'],
          'product_name': entry.value['product_name'],
          'quantity': deletedQty,
          'price': price,
          'total_amount': deletedAmount,
          'deleted_by': deletedBy,
          'shift_id': shiftId,
          'business_date': bDate,
          'created_at': nowIso,
        });
      }
    }
  }

  Future<bool> reduceSavedItemsOnHeldOrder({
    required int orderId,
    required int tableId,
    required List<OrderItemModel> remainingCartItems,
    String? deletedBy,
    int? shiftId,
  }) async {
    final db = await _databaseHelper.database;

    return await db.transaction((txn) async {
      final openOrdersRows = await txn.rawQuery('''
        SELECT id, discount_amount FROM orders
        WHERE table_id = ? AND status IN ('OPEN', 'SUSPENDED')
        ORDER BY id ASC
      ''', [tableId]);

      final List<int> openOrderIds = openOrdersRows.map((r) => r['id'] as int).toList();
      if (!openOrderIds.contains(orderId)) {
        openOrderIds.insert(0, orderId);
      }

      final placeholders = List.filled(openOrderIds.length, '?').join(',');
      final oldRows = await txn.rawQuery('''
        SELECT id, order_id, product_id, price, quantity, COALESCE(discount, 0.0) AS discount
        FROM order_items
        WHERE order_id IN ($placeholders)
        ORDER BY id ASC
      ''', openOrderIds);

      if (oldRows.isEmpty) return false;

      final Map<String, double> oldQtyByKey = {};
      for (final row in oldRows) {
        final pid = row['product_id'] as int;
        final price = (row['price'] as num? ?? 0.0).toDouble();
        final qty = (row['quantity'] as num? ?? 0.0).toDouble();
        final key = '${pid}_${price.toStringAsFixed(2)}';
        oldQtyByKey[key] = (oldQtyByKey[key] ?? 0.0) + qty;
      }

      final Map<String, double> remainingQtyByKey = {};
      for (final item in remainingCartItems) {
        final key = '${item.productId}_${item.price.toStringAsFixed(2)}';
        remainingQtyByKey[key] = (remainingQtyByKey[key] ?? 0.0) + item.quantity;
      }

      bool hasReduction = false;
      for (final entry in oldQtyByKey.entries) {
        final rem = remainingQtyByKey[entry.key] ?? 0.0;
        if (entry.value - rem > 0.001) {
          hasReduction = true;
          break;
        }
      }
      if (!hasReduction) return false;

      final bDate = await _getEffectiveBusinessDate(txn, shiftId: shiftId);
      await _recordDeletedOrderItems(
        txn,
        oldOrderIds: openOrderIds,
        newItems: remainingCartItems,
        tableId: tableId,
        deletedBy: deletedBy,
        shiftId: shiftId,
        businessDate: bDate,
      );

      // Update saved order_items quantities down to match remainingQtyByKey (without adding unsaved isNew items)
      final Map<String, double> allowedRemaining = Map<String, double>.from(remainingQtyByKey);
      double remainingDbSubtotal = 0.0;
      int remainingDbCount = 0;

      for (final row in oldRows) {
        final itemId = row['id'] as int;
        final pid = row['product_id'] as int;
        final price = (row['price'] as num? ?? 0.0).toDouble();
        final oldQty = (row['quantity'] as num? ?? 0.0).toDouble();
        final discount = (row['discount'] as num? ?? 0.0).toDouble();
        final key = '${pid}_${price.toStringAsFixed(2)}';

        final avail = allowedRemaining[key] ?? 0.0;
        if (avail <= 0.001) {
          await txn.delete('order_items', where: 'id = ?', whereArgs: [itemId]);
        } else if (avail + 0.001 < oldQty) {
          final ratio = oldQty > 0 ? (avail / oldQty) : 1.0;
          final newDisc = discount * ratio;
          await txn.update(
            'order_items',
            {'quantity': avail, 'discount': newDisc},
            where: 'id = ?',
            whereArgs: [itemId],
          );
          allowedRemaining[key] = 0.0;
          remainingDbSubtotal += (price * avail) - newDisc;
          remainingDbCount++;
        } else {
          allowedRemaining[key] = avail - oldQty;
          remainingDbSubtotal += (price * oldQty) - discount;
          remainingDbCount++;
        }
      }

      final primaryOrderId = openOrderIds.first;
      if (remainingDbCount == 0 && remainingCartItems.isEmpty) {
        for (final oid in openOrderIds) {
          await txn.delete('order_items', where: 'order_id = ?', whereArgs: [oid]);
          await txn.delete('orders', where: 'id = ?', whereArgs: [oid]);
        }
        await txn.update(
          'restaurant_tables',
          {'status': 0},
          where: 'id = ?',
          whereArgs: [tableId],
        );
      } else {
        final discAmount = openOrdersRows.isNotEmpty
            ? (openOrdersRows.first['discount_amount'] as num? ?? 0.0).toDouble()
            : 0.0;
        final newTotal = (remainingDbSubtotal - discAmount).clamp(0.0, double.infinity);
        await txn.update(
          'orders',
          {'subtotal': remainingDbSubtotal, 'total': newTotal},
          where: 'id = ?',
          whereArgs: [primaryOrderId],
        );
      }

      return true;
    });
  }

  Future<int> saveOrUpdateTableOrder({
    int? existingOrderId,
    required int tableId,
    required List<OrderItemModel> items,
    required double total,
    double subtotal = 0.0,
    double discountAmount = 0.0,
    String status = 'OPEN',
    String? cashierName,
    int? shiftId,
  }) async {
    final db = await _databaseHelper.database;

    return await db.transaction((txn) async {
      int orderId;

      // Find ALL open orders for this table to prevent duplicate open order records
      final openOrdersRows = await txn.rawQuery('''
        SELECT id FROM orders
        WHERE table_id = ? AND status IN ('OPEN', 'SUSPENDED')
        ORDER BY id ASC
      ''', [tableId]);

      final List<int> openOrderIds = openOrdersRows.map((r) => r['id'] as int).toList();

      if (existingOrderId != null && !openOrderIds.contains(existingOrderId)) {
        openOrderIds.add(existingOrderId);
      }

      final List<OrderItemModel> finalItems = List.from(items);

      if (finalItems.isEmpty && openOrderIds.isNotEmpty) {
        final bDate = await _getEffectiveBusinessDate(txn, shiftId: shiftId);
        await _recordDeletedOrderItems(
          txn,
          oldOrderIds: openOrderIds,
          newItems: const [],
          tableId: tableId,
          deletedBy: cashierName,
          shiftId: shiftId,
          businessDate: bDate,
        );
        // If all items were removed from the table order, delete items and cancel open order
        for (final oid in openOrderIds) {
          await txn.delete('order_items', where: 'order_id = ?', whereArgs: [oid]);
          await txn.delete('orders', where: 'id = ?', whereArgs: [oid]);
        }
        await txn.update(
          'restaurant_tables',
          {'status': 0},
          where: 'id = ?',
          whereArgs: [tableId],
        );
        return openOrderIds.first;
      }

      if (openOrderIds.isNotEmpty) {
        // Use the earliest open order as the main active order
        orderId = openOrderIds.first;

        final calculatedTotal = finalItems.fold(0.0, (sum, i) => sum + (i.price * i.quantity));
        final calcSubtotal = calculatedTotal + discountAmount;

        final bDate = await _getEffectiveBusinessDate(txn, shiftId: shiftId);
        await _recordDeletedOrderItems(
          txn,
          oldOrderIds: openOrderIds,
          newItems: finalItems,
          tableId: tableId,
          deletedBy: cashierName,
          shiftId: shiftId,
          businessDate: bDate,
        );
        // Update the primary order
        await txn.update(
          'orders',
          {
            'subtotal': subtotal > 0 ? subtotal : calcSubtotal,
            'discount_amount': discountAmount,
            'total': calculatedTotal > 0 ? calculatedTotal : total,
            'status': status,
            'cashier_name': cashierName,
            'shift_id': shiftId,
            'business_date': bDate,
          },
          where: 'id = ?',
          whereArgs: [orderId],
        );

        // Delete order_items from ALL open orders for this table
        for (final oid in openOrderIds) {
          await txn.delete('order_items', where: 'order_id = ?', whereArgs: [oid]);
        }

        // Clean up any duplicate open order rows
        if (openOrderIds.length > 1) {
          final duplicateIds = openOrderIds.sublist(1);
          for (final dupId in duplicateIds) {
            await txn.delete('orders', where: 'id = ?', whereArgs: [dupId]);
          }
        }
      } else {
        // No open order exists yet for this table, create a new one
        final newOrder = OrderModel(
          tableId: tableId,
          shiftId: shiftId,
          cashierName: cashierName,
          orderType: 'DINE_IN',
          subtotal: subtotal > 0 ? subtotal : total + discountAmount,
          discountAmount: discountAmount,
          total: total,
          status: status,
          createdAt: DateTime.now().toIso8601String(),
        );
        orderId = await txn.insert('orders', newOrder.toMap());
      }

      // دمج العناصر المتطابقة (نفس الصنف والسعر والملاحظات وطابعة المطبخ) قبل الحفظ في قاعدة البيانات
      final List<OrderItemModel> mergedFinalItems = [];
      for (final item in finalItems) {
        final idx = mergedFinalItems.indexWhere((m) =>
          m.productId == item.productId &&
          (m.price - item.price).abs() < 0.01 &&
          (m.notes ?? '').trim() == (item.notes ?? '').trim() &&
          (m.kitchenPrinter ?? '').trim() == (item.kitchenPrinter ?? '').trim()
        );
        if (idx >= 0) {
          final existing = mergedFinalItems[idx];
          mergedFinalItems[idx] = existing.copyWith(
            quantity: existing.quantity + item.quantity,
          );
        } else {
          mergedFinalItems.add(item);
        }
      }

      // Insert all updated final items under the primary order
      for (final item in mergedFinalItems) {
        final itemWithOrderId = item.copyWith(orderId: orderId);
        await txn.insert('order_items', itemWithOrderId.toMap());
      }

      // Mark table as occupied (status = 1) if items exist
      await txn.update(
        'restaurant_tables',
        {'status': finalItems.isNotEmpty ? 1 : 0},
        where: 'id = ?',
        whereArgs: [tableId],
      );

      return orderId;
    });
  }

  Future<int> checkoutAndCompleteOrder({
    int? existingOrderId,
    int? tableId,
    String? customerPhone,
    String? customerAddress,
    String? cashierName,
    int? shiftId,
    String paymentMethod = 'CASH',
    required String orderType,
    required List<OrderItemModel> items,
    required double total,
    double subtotal = 0.0,
    double discountAmount = 0.0,
  }) async {
    final db = await _databaseHelper.database;

    return await db.transaction((txn) async {
      int orderId;

      final bDate = await _getEffectiveBusinessDate(txn, shiftId: shiftId);

      if (existingOrderId != null) {
        orderId = existingOrderId;
        await _recordDeletedOrderItems(
          txn,
          oldOrderIds: [existingOrderId],
          newItems: items,
          tableId: tableId,
          deletedBy: cashierName,
          shiftId: shiftId,
          businessDate: bDate,
        );
        await txn.update(
          'orders',
          {
            'subtotal': subtotal > 0 ? subtotal : total + discountAmount,
            'discount_amount': discountAmount,
            'total': total,
            'status': 'COMPLETED',
            'payment_method': paymentMethod,
            'customer_phone': customerPhone,
            'customer_address': customerAddress,
            'cashier_name': cashierName,
            'shift_id': shiftId,
            'business_date': bDate,
            'created_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [orderId],
        );
        await txn.delete('order_items', where: 'order_id = ?', whereArgs: [orderId]);
      } else {
        final newOrder = OrderModel(
          tableId: tableId,
          shiftId: shiftId,
          cashierName: cashierName,
          orderType: orderType,
          paymentMethod: paymentMethod,
          customerPhone: customerPhone,
          customerAddress: customerAddress,
          subtotal: subtotal > 0 ? subtotal : total + discountAmount,
          discountAmount: discountAmount,
          total: total,
          status: 'COMPLETED',
          createdAt: DateTime.now().toIso8601String(),
          businessDate: bDate,
        );
        orderId = await txn.insert('orders', newOrder.toMap());
      }

      for (final item in items) {
        final itemWithOrderId = item.copyWith(orderId: orderId);
        await txn.insert('order_items', itemWithOrderId.toMap());

        // Deduct inventory stock
        await txn.rawUpdate('''
          UPDATE products
          SET stock_quantity = stock_quantity - ?
          WHERE id = ? AND track_stock = 1
        ''', [item.quantity, item.productId]);
        await _deductRawMaterialRecipeStock(txn, item.productId, item.quantity);
      }

      // Free table if Dine-In
      if (tableId != null) {
        await txn.update(
          'restaurant_tables',
          {'status': 0},
          where: 'id = ?',
          whereArgs: [tableId],
        );
        await txn.rawUpdate('''
          UPDATE orders
          SET status = 'CANCELLED'
          WHERE table_id = ? AND status IN ('OPEN', 'SUSPENDED') AND id != ?
        ''', [tableId, orderId]);
      }

      return orderId;
    });
  }

  Future<int> checkoutCreditOrder({
    int? existingOrderId,
    int? tableId,
    required String debtorName,
    String? debtorPhone,
    String? cashierName,
    int? shiftId,
    required String orderType,
    required List<OrderItemModel> items,
    required double total,
    double subtotal = 0.0,
    double discountAmount = 0.0,
  }) async {
    final db = await _databaseHelper.database;

    return await db.transaction((txn) async {
      int orderId;
      final bDate = await _getEffectiveBusinessDate(txn, shiftId: shiftId);
      final notesStr = 'دين على الزبون: $debtorName${debtorPhone != null && debtorPhone.isNotEmpty ? ' ($debtorPhone)' : ''}';

      if (existingOrderId != null) {
        orderId = existingOrderId;
        await _recordDeletedOrderItems(
          txn,
          oldOrderIds: [existingOrderId],
          newItems: items,
          tableId: tableId,
          deletedBy: cashierName,
          shiftId: shiftId,
          businessDate: bDate,
        );
        await txn.update(
          'orders',
          {
            'subtotal': subtotal > 0 ? subtotal : total + discountAmount,
            'discount_amount': discountAmount,
            'total': total,
            'status': 'CREDIT',
            'payment_method': 'CREDIT',
            'notes': notesStr,
            'customer_phone': debtorPhone,
            'cashier_name': cashierName,
            'shift_id': shiftId,
            'business_date': bDate,
            'created_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [orderId],
        );
        await txn.delete('order_items', where: 'order_id = ?', whereArgs: [orderId]);
      } else {
        final newOrder = OrderModel(
          tableId: tableId,
          shiftId: shiftId,
          cashierName: cashierName,
          orderType: orderType,
          paymentMethod: 'CREDIT',
          status: 'CREDIT',
          notes: notesStr,
          customerPhone: debtorPhone,
          subtotal: subtotal > 0 ? subtotal : total + discountAmount,
          discountAmount: discountAmount,
          total: total,
          createdAt: DateTime.now().toIso8601String(),
          businessDate: bDate,
        );
        orderId = await txn.insert('orders', newOrder.toMap());
      }

      for (final item in items) {
        final itemWithOrderId = item.copyWith(orderId: orderId);
        await txn.insert('order_items', itemWithOrderId.toMap());

        // Deduct inventory stock
        await txn.rawUpdate('''
          UPDATE products
          SET stock_quantity = stock_quantity - ?
          WHERE id = ? AND track_stock = 1
        ''', [item.quantity, item.productId]);
        await _deductRawMaterialRecipeStock(txn, item.productId, item.quantity);
      }

      // Free table if Dine-In
      if (tableId != null) {
        await txn.update(
          'restaurant_tables',
          {'status': 0},
          where: 'id = ?',
          whereArgs: [tableId],
        );
        await txn.rawUpdate('''
          UPDATE orders
          SET status = 'CANCELLED'
          WHERE table_id = ? AND status IN ('OPEN', 'SUSPENDED') AND id != ?
        ''', [tableId, orderId]);
      }

      return orderId;
    });
  }

  Future<void> settleDebtOrder(int orderId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      await txn.update(
        'orders',
        {
          'status': 'COMPLETED',
          'payment_method': 'CASH',
          'created_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<void> settlePartialOrFullDebt(List<OrderModel> creditOrders, double amountToPay) async {
    final db = await _databaseHelper.database;
    if (creditOrders.isEmpty || amountToPay <= 0) return;

    final firstOrder = creditOrders.first;
    final nowStr = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final debtorTitle = firstOrder.notes ?? firstOrder.customerName ?? 'سداد دين';
      final newOrder = OrderModel(
        shiftId: firstOrder.shiftId,
        cashierName: firstOrder.cashierName ?? 'المدير',
        orderType: firstOrder.orderType,
        paymentMethod: 'CASH',
        status: 'COMPLETED',
        subtotal: amountToPay,
        total: amountToPay,
        notes: debtorTitle,
        customerPhone: firstOrder.customerPhone,
        createdAt: nowStr,
      );
      await txn.insert('orders', newOrder.toMap());

      // 2. Deduct amountToPay from the credit orders list
      double remainingToDeduct = amountToPay;
      for (final order in creditOrders) {
        if (remainingToDeduct <= 0) break;

        if (remainingToDeduct >= order.total) {
          remainingToDeduct -= order.total;
          await txn.update(
            'orders',
            {
              'status': 'SETTLED',
              'total': 0.0,
            },
            where: 'id = ?',
            whereArgs: [order.id],
          );
        } else {
          final newTotal = order.total - remainingToDeduct;
          remainingToDeduct = 0;
          await txn.update(
            'orders',
            {
              'total': newTotal,
            },
            where: 'id = ?',
            whereArgs: [order.id],
          );
        }
      }
    });
  }

  Future<List<OrderModel>> getAllOrders() async {
    final db = await _databaseHelper.database;
    final maps = await db.rawQuery('''
      SELECT o.*, c.name as customer_name
      FROM orders o
      LEFT JOIN customers c ON o.customer_id = c.id
      ORDER BY o.created_at DESC, o.id DESC
    ''');
    return maps.map((e) => OrderModel.fromMap(e, customerName: e['customer_name'] as String?)).toList();
  }

  Future<List<OrderModel>> getSuspendedOrders() async {
    final db = await _databaseHelper.database;
    final maps = await db.rawQuery('''
      SELECT o.*, c.name as customer_name
      FROM orders o
      LEFT JOIN customers c ON o.customer_id = c.id
      WHERE o.status IN ('SUSPENDED', 'OPEN')
      ORDER BY o.created_at DESC, o.id DESC
    ''');
    return maps.map((e) => OrderModel.fromMap(e, customerName: e['customer_name'] as String?)).toList();
  }

  Future<List<OrderItemModel>> getOrderItems(int orderId) async {
    final db = await _databaseHelper.database;
    final maps = await db.rawQuery('''
      SELECT oi.*, p.name as product_name,
             CASE WHEN oi.print_to_kitchen = 1 OR p.print_to_kitchen = 1 THEN 1 ELSE 0 END as item_print_to_kitchen,
             COALESCE(NULLIF(oi.kitchen_printer, ''), NULLIF(p.kitchen_printer, '')) as item_kitchen_printer
      FROM order_items oi
      LEFT JOIN products p ON oi.product_id = p.id
      WHERE oi.order_id = ?
    ''', [orderId]);

    return maps.map((e) {
      final isPrint = (e['item_print_to_kitchen'] as int? ?? 0) == 1;
      return OrderItemModel.fromMap(
        e,
        productName: e['product_name'] as String?,
        printToKitchen: isPrint,
        kitchenPrinter: e['item_kitchen_printer'] as String?,
      );
    }).toList();
  }

  /// يرجع العناصر الجديدة فقط (الزيادة بالكمية أو الأصناف المضافة حديثاً) لطباعة المطبخ
  Future<List<OrderItemModel>> getKitchenDeltaItems(int? existingOrderId, List<OrderItemModel> newItems) async {
    final List<OrderItemModel> kitchenItems = newItems.where((i) => i.printToKitchen).toList();
    if (kitchenItems.isEmpty) return [];

    // تجميع الأصناف الحالية في السلة حسب الصنف والملاحظات وطابعة المطبخ
    final Map<String, OrderItemModel> consolidatedNew = {};
    for (final item in kitchenItems) {
      final key = _getKitchenItemKey(item);
      if (consolidatedNew.containsKey(key)) {
        final existing = consolidatedNew[key]!;
        consolidatedNew[key] = existing.copyWith(
          quantity: existing.quantity + item.quantity,
          productName: (existing.productName != null && existing.productName!.isNotEmpty)
              ? existing.productName
              : item.productName,
          kitchenPrinter: (existing.kitchenPrinter != null && existing.kitchenPrinter!.isNotEmpty)
              ? existing.kitchenPrinter
              : item.kitchenPrinter,
        );
      } else {
        consolidatedNew[key] = item;
      }
    }

    if (existingOrderId == null) {
      return consolidatedNew.values.toList();
    }

    final oldItems = await getOrderItems(existingOrderId);
    if (oldItems.isEmpty) {
      return consolidatedNew.values.toList();
    }

    // تجميع الأصناف المطبوعة أو المسجلة سابقاً لنفس الطلب في قاعدة البيانات
    final Map<String, double> consolidatedOldQty = {};
    for (final item in oldItems) {
      if (!item.printToKitchen) continue;
      final key = _getKitchenItemKey(item);
      consolidatedOldQty[key] = (consolidatedOldQty[key] ?? 0.0) + item.quantity;
    }

    final List<OrderItemModel> deltaItems = [];

    for (final entry in consolidatedNew.entries) {
      final key = entry.key;
      final newItem = entry.value;
      final oldQty = consolidatedOldQty[key] ?? 0.0;

      final deltaQty = newItem.quantity - oldQty;
      if (deltaQty > 0.001) {
        deltaItems.add(newItem.copyWith(quantity: deltaQty));
      }
    }

    return deltaItems;
  }

  String _getKitchenItemKey(OrderItemModel item) {
    final note = (item.notes ?? '').trim();
    final printer = (item.kitchenPrinter ?? '').trim();
    return '${item.productId}_${note}_$printer';
  }


  Future<void> completeOrder(int orderId, int? tableId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      await txn.update(
        'orders',
        {'status': 'COMPLETED'},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      final items = await txn.query('order_items', where: 'order_id = ?', whereArgs: [orderId]);
      for (final item in items) {
        final productId = item['product_id'] as int;
        final qty = (item['quantity'] as num).toDouble();
        await txn.rawUpdate('''
          UPDATE products
          SET stock_quantity = stock_quantity - ?
          WHERE id = ? AND track_stock = 1
        ''', [qty, productId]);
        await _deductRawMaterialRecipeStock(txn, productId, qty);
      }

      if (tableId != null) {
        await txn.update(
          'restaurant_tables',
          {'status': 0},
          where: 'id = ?',
          whereArgs: [tableId],
        );
      }
    });
  }

  Future<void> deleteOrder(int orderId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      await txn.delete('order_items', where: 'order_id = ?', whereArgs: [orderId]);
      await txn.delete('orders', where: 'id = ?', whereArgs: [orderId]);
    });
  }

  Future<double> calculateNetProfit() async {
    final db = await _databaseHelper.database;
    final result = await db.rawQuery('''
      SELECT SUM((oi.price - oi.buy_price) * oi.quantity - COALESCE(oi.discount, 0)) as net_profit
      FROM order_items oi
      JOIN orders o ON oi.order_id = o.id
      WHERE o.status = 'COMPLETED'
    ''');
    final val = result.first['net_profit'];
    return (val as num? ?? 0.0).toDouble();
  }

  Future<List<TopSellingProduct>> getTopSellingProducts({
    String? datePrefix,
    String? fromDate,
    String? toDate,
    String? orderType,
    int? selectedCatId,
    int? selectedProdId,
    String? afterTimestamp,
    int? limit,
  }) async {
    final db = await _databaseHelper.database;
    String whereClause = "WHERE o.status = 'COMPLETED'";
    List<dynamic> whereArgs = [];

    if (afterTimestamp != null && afterTimestamp.isNotEmpty) {
      whereClause += " AND o.created_at > ?";
      whereArgs.add(afterTimestamp);
    } else {
      final dateCol = "COALESCE(NULLIF(o.business_date, ''), SUBSTR(o.created_at, 1, 10))";
      if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
        whereClause += " AND $dateCol >= ? AND $dateCol <= ?";
        whereArgs.add(fromDate);
        whereArgs.add(toDate);
      } else if (datePrefix != null && datePrefix.isNotEmpty) {
        whereClause += " AND $dateCol LIKE ?";
        whereArgs.add('$datePrefix%');
      }
    }

    if (orderType != null && orderType.isNotEmpty && orderType != 'ALL') {
      whereClause += " AND o.order_type = ?";
      whereArgs.add(orderType);
    }

    if (selectedCatId != null) {
      whereClause += " AND p.category_id = ?";
      whereArgs.add(selectedCatId);
    }

    if (selectedProdId != null) {
      whereClause += " AND oi.product_id = ?";
      whereArgs.add(selectedProdId);
    }

    final limitClause = (limit != null && limit > 0) ? 'LIMIT $limit' : '';

    final maps = await db.rawQuery('''
      SELECT
        oi.product_id,
        COALESCE(p.name, 'صنف غير معروف #' || oi.product_id) AS product_name,
        SUM(oi.quantity) AS total_qty,
        SUM((oi.price * oi.quantity) - COALESCE(oi.discount, 0)) AS total_sales
      FROM order_items oi
      JOIN orders o ON oi.order_id = o.id
      LEFT JOIN products p ON oi.product_id = p.id
      $whereClause
      GROUP BY oi.product_id, COALESCE(p.name, 'صنف غير معروف #' || oi.product_id)
      ORDER BY total_qty DESC, total_sales DESC
      $limitClause
    ''', whereArgs);

    return maps.map((m) => TopSellingProduct(
      productId: m['product_id'] as int,
      productName: m['product_name'] as String? ?? 'صنف غير معروف',
      quantitySold: (m['total_qty'] as num? ?? 0.0).toDouble(),
      totalRevenue: (m['total_sales'] as num? ?? 0.0).toDouble(),
    )).toList();
  }

  Future<double> calculateNetProfitForPeriod({
    String? datePrefix,
    String? fromDate,
    String? toDate,
  }) async {
    final db = await _databaseHelper.database;
    String whereClause = "WHERE o.status = 'COMPLETED'";
    List<dynamic> whereArgs = [];

    final dateCol = "COALESCE(NULLIF(o.business_date, ''), SUBSTR(o.created_at, 1, 10))";
    if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
      whereClause += " AND $dateCol >= ? AND $dateCol <= ?";
      whereArgs.add(fromDate);
      whereArgs.add(toDate);
    } else if (datePrefix != null && datePrefix.isNotEmpty) {
      whereClause += " AND $dateCol LIKE ?";
      whereArgs.add('$datePrefix%');
    }

    final result = await db.rawQuery('''
      SELECT SUM((oi.price - oi.buy_price) * oi.quantity - COALESCE(oi.discount, 0)) as net_profit
      FROM order_items oi
      JOIN orders o ON oi.order_id = o.id
      $whereClause
    ''', whereArgs);
    final val = result.first['net_profit'];
    return (val as num? ?? 0.0).toDouble();
  }

  Future<List<CashierSalesSummary>> getCashierSalesReport({
    String? datePrefix,
    String? fromDate,
    String? toDate,
    String? selectedCashier,
    String? fallbackCashierName,
  }) async {
    final db = await _databaseHelper.database;

    // Automatically reassign any unassigned or 'الكاشير العام' orders to the first registered user or fallback
    String defaultUser = fallbackCashierName ?? 'الكاشير';
    try {
      final userRows = await db.query('users', orderBy: 'id ASC', limit: 1);
      if (userRows.isNotEmpty && userRows.first['username'] != null) {
        defaultUser = userRows.first['username'] as String;
      }
    } catch (_) {}

    await db.rawUpdate('''
      UPDATE orders
      SET cashier_name = ?
      WHERE cashier_name IS NULL OR cashier_name = '' OR cashier_name = 'الكاشير العام'
    ''', [defaultUser]);

    String whereClause = "WHERE o.status = 'COMPLETED'";
    List<dynamic> whereArgs = [];

    final dateCol = "COALESCE(NULLIF(o.business_date, ''), SUBSTR(o.created_at, 1, 10))";
    if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
      whereClause += " AND $dateCol >= ? AND $dateCol <= ?";
      whereArgs.add(fromDate);
      whereArgs.add(toDate);
    } else if (datePrefix != null && datePrefix.isNotEmpty) {
      whereClause += " AND $dateCol LIKE ?";
      whereArgs.add('$datePrefix%');
    }

    if (selectedCashier != null && selectedCashier.isNotEmpty && selectedCashier != 'ALL') {
      whereClause += " AND (o.cashier_name = ? OR s.user_name = ?)";
      whereArgs.add(selectedCashier);
      whereArgs.add(selectedCashier);
    }

    final maps = await db.rawQuery('''
      SELECT 
        COALESCE(NULLIF(o.cashier_name, ''), NULLIF(s.user_name, ''), ?) AS cashier_name,
        COUNT(o.id) AS total_orders,
        SUM(o.total) AS total_sales,
        SUM(CASE WHEN o.payment_method = 'CASH' THEN o.total ELSE 0 END) AS cash_sales,
        SUM(CASE WHEN o.payment_method = 'CARD' THEN o.total ELSE 0 END) AS card_sales,
        SUM(CASE WHEN o.payment_method = 'CREDIT' THEN o.total ELSE 0 END) AS credit_sales
      FROM orders o
      LEFT JOIN shifts s ON o.shift_id = s.id
      $whereClause
      GROUP BY 1
      ORDER BY total_sales DESC
    ''', [defaultUser, ...whereArgs]);

    return maps.map((m) {
      final tOrders = (m['total_orders'] as num? ?? 0).toInt();
      final tSales = (m['total_sales'] as num? ?? 0.0).toDouble();
      final cSales = (m['cash_sales'] as num? ?? 0.0).toDouble();
      final cardSales = (m['card_sales'] as num? ?? 0.0).toDouble();
      final crSales = (m['credit_sales'] as num? ?? 0.0).toDouble();
      final avgVal = tOrders > 0 ? tSales / tOrders : 0.0;

      return CashierSalesSummary(
        cashierName: m['cashier_name'] as String? ?? defaultUser,
        totalOrders: tOrders,
        totalSales: tSales,
        cashSales: cSales,
        cardSales: cardSales,
        creditSales: crSales,
        avgOrderValue: avgVal,
      );
    }).toList();
  }

  Future<List<ProductNetProfitSummary>> getProductNetProfitReport({
    String? datePrefix,
    String? fromDate,
    String? toDate,
    String? orderType,
    int? selectedCatId,
    int? selectedProdId,
  }) async {
    final db = await _databaseHelper.database;
    String whereClause = "WHERE o.status = 'COMPLETED'";
    List<dynamic> whereArgs = [];

    final dateCol = "COALESCE(NULLIF(o.business_date, ''), SUBSTR(o.created_at, 1, 10))";
    if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
      whereClause += " AND $dateCol >= ? AND $dateCol <= ?";
      whereArgs.add(fromDate);
      whereArgs.add(toDate);
    } else if (datePrefix != null && datePrefix.isNotEmpty) {
      whereClause += " AND $dateCol LIKE ?";
      whereArgs.add('$datePrefix%');
    }

    if (orderType != null && orderType.isNotEmpty && orderType != 'ALL') {
      whereClause += " AND o.order_type = ?";
      whereArgs.add(orderType);
    }

    if (selectedCatId != null) {
      whereClause += " AND p.category_id = ?";
      whereArgs.add(selectedCatId);
    }

    if (selectedProdId != null) {
      whereClause += " AND oi.product_id = ?";
      whereArgs.add(selectedProdId);
    }

    final maps = await db.rawQuery('''
      SELECT 
        oi.product_id,
        COALESCE(p.name, 'صنف غير معروف') AS product_name,
        COALESCE(NULLIF(oi.buy_price, 0.0), p.buy_price, 0.0) AS buy_price,
        AVG(oi.price) AS sell_price,
        SUM(oi.quantity) AS total_qty,
        SUM((oi.price * oi.quantity) - COALESCE(oi.discount, 0)) AS total_revenue,
        SUM(oi.quantity * COALESCE(NULLIF(oi.buy_price, 0.0), p.buy_price, 0.0)) AS total_cost,
        SUM((oi.price * oi.quantity) - COALESCE(oi.discount, 0) - (oi.quantity * COALESCE(NULLIF(oi.buy_price, 0.0), p.buy_price, 0.0))) AS net_profit
      FROM order_items oi
      JOIN orders o ON oi.order_id = o.id
      LEFT JOIN products p ON oi.product_id = p.id
      $whereClause
      GROUP BY oi.product_id, COALESCE(p.name, 'صنف غير معروف')
      ORDER BY net_profit DESC
    ''', whereArgs);

    return maps.map((m) {
      final bPrice = (m['buy_price'] as num? ?? 0.0).toDouble();
      final sPrice = (m['sell_price'] as num? ?? 0.0).toDouble();
      final qty = (m['total_qty'] as num? ?? 0.0).toDouble();
      final revenue = (m['total_revenue'] as num? ?? 0.0).toDouble();
      final cost = (m['total_cost'] as num? ?? 0.0).toDouble();
      final profit = (m['net_profit'] as num? ?? 0.0).toDouble();
      final marginPct = revenue > 0 ? (profit / revenue) * 100 : 0.0;

      return ProductNetProfitSummary(
        productId: m['product_id'] as int,
        productName: m['product_name'] as String? ?? 'صنف غير معروف',
        buyPrice: bPrice,
        sellPrice: sPrice,
        quantitySold: qty,
        totalRevenue: revenue,
        totalCost: cost,
        netProfit: profit,
        profitPercentage: marginPct,
      );
    }).toList();
  }

  Future<SessionPeriodInfo> getSessionPeriodInfo({
    String? datePrefix,
    String? fromDate,
    String? toDate,
  }) async {
    final db = await _databaseHelper.database;
    String whereClause = "WHERE status = 'COMPLETED'";
    List<dynamic> whereArgs = [];

    final dateCol = "COALESCE(NULLIF(business_date, ''), SUBSTR(created_at, 1, 10))";
    if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
      whereClause += " AND $dateCol >= ? AND $dateCol <= ?";
      whereArgs.add(fromDate);
      whereArgs.add(toDate);
    } else if (datePrefix != null && datePrefix.isNotEmpty) {
      whereClause += " AND $dateCol LIKE ?";
      whereArgs.add('$datePrefix%');
    }

    final firstOrderMap = await db.rawQuery('''
      SELECT created_at FROM orders
      $whereClause
      ORDER BY id ASC
      LIMIT 1
    ''', whereArgs);

    String? firstOrderTime;
    if (firstOrderMap.isNotEmpty && firstOrderMap.first['created_at'] != null) {
      firstOrderTime = firstOrderMap.first['created_at'] as String;
    }

    String treasuryWhere = "";
    List<dynamic> treasuryArgs = [];
    if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
      treasuryWhere = "WHERE DATE(date) >= DATE(?) AND DATE(date) <= DATE(?)";
      treasuryArgs.add(fromDate);
      treasuryArgs.add(toDate);
    } else if (datePrefix != null && datePrefix.isNotEmpty) {
      treasuryWhere = "WHERE date LIKE ?";
      treasuryArgs.add('$datePrefix%');
    }

    final treasuryMap = await db.rawQuery('''
      SELECT created_at, closed_by FROM daily_treasury
      $treasuryWhere
      ORDER BY id DESC
      LIMIT 1
    ''', treasuryArgs);

    String? closingTime;
    String? closedBy;
    bool isClosed = false;

    if (treasuryMap.isNotEmpty && treasuryMap.first['created_at'] != null) {
      closingTime = treasuryMap.first['created_at'] as String;
      closedBy = treasuryMap.first['closed_by'] as String?;
      isClosed = true;
    } else {
      final lastOrderMap = await db.rawQuery('''
        SELECT created_at FROM orders
        $whereClause
        ORDER BY id DESC
        LIMIT 1
      ''', whereArgs);
      if (lastOrderMap.isNotEmpty && lastOrderMap.first['created_at'] != null) {
        closingTime = lastOrderMap.first['created_at'] as String;
      }
    }

    return SessionPeriodInfo(
      firstOrderTime: firstOrderTime,
      closingTime: closingTime,
      closedBy: closedBy,
      isClosed: isClosed,
    );
  }

  /// تحويل الفاتورة المفتوحة من طاولة إلى طاولة أخرى (دمج الأصناف إذا كانت الطاولة المستقبلة مشغولة)
  Future<bool> transferTableOrder({
    required int sourceTableId,
    required int targetTableId,
  }) async {
    final db = await _databaseHelper.database;

    return await db.transaction((txn) async {
      // 1. Get open order for source table
      final sourceOrders = await txn.rawQuery('''
        SELECT id FROM orders
        WHERE table_id = ? AND status IN ('OPEN', 'SUSPENDED')
        ORDER BY id DESC
        LIMIT 1
      ''', [sourceTableId]);

      if (sourceOrders.isEmpty) return false;
      final sourceOrderId = sourceOrders.first['id'] as int;

      // 2. Check if target table has an open order
      final targetOrders = await txn.rawQuery('''
        SELECT id FROM orders
        WHERE table_id = ? AND status IN ('OPEN', 'SUSPENDED')
        ORDER BY id DESC
        LIMIT 1
      ''', [targetTableId]);

      if (targetOrders.isNotEmpty) {
        final targetOrderId = targetOrders.first['id'] as int;

        // Copy source order items to target order
        final sourceItems = await txn.query('order_items', where: 'order_id = ?', whereArgs: [sourceOrderId]);
        for (final itemMap in sourceItems) {
          final itemMapToInsert = Map<String, dynamic>.from(itemMap);
          itemMapToInsert.remove('id');
          itemMapToInsert['order_id'] = targetOrderId;
          await txn.insert('order_items', itemMapToInsert);
        }

        // Recalculate target order total
        final allTargetItems = await txn.rawQuery('''
          SELECT SUM((price * quantity) - discount) as new_total
          FROM order_items
          WHERE order_id = ?
        ''', [targetOrderId]);

        final newTotal = (allTargetItems.first['new_total'] as num? ?? 0.0).toDouble();
        await txn.update('orders', {'total': newTotal}, where: 'id = ?', whereArgs: [targetOrderId]);

        // Delete source order
        await txn.delete('order_items', where: 'order_id = ?', whereArgs: [sourceOrderId]);
        await txn.delete('orders', where: 'id = ?', whereArgs: [sourceOrderId]);
      } else {
        // Transfer source order to target table
        await txn.update(
          'orders',
          {'table_id': targetTableId},
          where: 'id = ?',
          whereArgs: [sourceOrderId],
        );
      }

      // 3. Update table statuses: source -> vacant (0), target -> occupied (1)
      await txn.update('restaurant_tables', {'status': 0}, where: 'id = ?', whereArgs: [sourceTableId]);
      await txn.update('restaurant_tables', {'status': 1}, where: 'id = ?', whereArgs: [targetTableId]);

      return true;
    });
  }

  /// استرجاع الفاتورة بالكامل (Refund Full Order) - إعادة المخزن وخفض المبيعات والوارد
  Future<bool> refundFullOrder(int orderId) async {
    final db = await _databaseHelper.database;
    return await db.transaction((txn) async {
      final orderMaps = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
      if (orderMaps.isEmpty) return false;

      final orderStatus = orderMaps.first['status'] as String;
      if (orderStatus == 'REFUNDED') return false; // Already refunded

      // 1. Restock items into inventory
      final items = await txn.query('order_items', where: 'order_id = ?', whereArgs: [orderId]);
      for (final item in items) {
        final productId = item['product_id'] as int;
        final qty = (item['quantity'] as num).toDouble();
        await txn.rawUpdate('''
          UPDATE products
          SET stock_quantity = stock_quantity + ?
          WHERE id = ? AND track_stock = 1
        ''', [qty, productId]);
      }

      // 2. Update order status to REFUNDED
      await txn.update(
        'orders',
        {'status': 'REFUNDED'},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      // 3. Free table if linked
      final tableId = orderMaps.first['table_id'] as int?;
      if (tableId != null) {
        await txn.update('restaurant_tables', {'status': 0}, where: 'id = ?', whereArgs: [tableId]);
      }

      return true;
    });
  }

  /// استرجاع جزئي لصنف محدد في الفاتورة (Partial Item Refund) - إعادة الكمية وإعادة حساب المجموع
  Future<bool> refundOrderItem({
    required int orderId,
    required int orderItemId,
    required double refundQuantity,
  }) async {
    final db = await _databaseHelper.database;
    return await db.transaction((txn) async {
      final itemMaps = await txn.query('order_items', where: 'id = ? AND order_id = ?', whereArgs: [orderItemId, orderId]);
      if (itemMaps.isEmpty) return false;

      final currentQty = (itemMaps.first['quantity'] as num).toDouble();
      final productId = itemMaps.first['product_id'] as int;

      final actualRefundQty = refundQuantity > currentQty ? currentQty : refundQuantity;

      // 1. Restock returned quantity in inventory
      await txn.rawUpdate('''
        UPDATE products
        SET stock_quantity = stock_quantity + ?
        WHERE id = ? AND track_stock = 1
      ''', [actualRefundQty, productId]);

      if (actualRefundQty >= currentQty) {
        // Remove item completely
        await txn.delete('order_items', where: 'id = ?', whereArgs: [orderItemId]);
      } else {
        // Reduce item quantity
        final newQty = currentQty - actualRefundQty;
        await txn.update('order_items', {'quantity': newQty}, where: 'id = ?', whereArgs: [orderItemId]);
      }

      // 2. Recalculate remaining items total & count
      final remainingItems = await txn.rawQuery('''
        SELECT SUM((price * quantity) - COALESCE(discount, 0)) as new_total,
               COUNT(*) as items_count
        FROM order_items
        WHERE order_id = ?
      ''', [orderId]);

      final itemsCount = (remainingItems.first['items_count'] as num? ?? 0).toInt();
      final newSubtotal = (remainingItems.first['new_total'] as num? ?? 0.0).toDouble();

      if (itemsCount == 0 || newSubtotal <= 0) {
        await txn.update('orders', {
          'status': 'REFUNDED',
          'subtotal': 0,
          'total': 0,
        }, where: 'id = ?', whereArgs: [orderId]);
      } else {
        final orderMaps = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        double discountAmount = 0.0;
        double taxAmount = 0.0;
        if (orderMaps.isNotEmpty) {
          discountAmount = (orderMaps.first['discount_amount'] as num? ?? 0.0).toDouble();
          taxAmount = (orderMaps.first['tax_amount'] as num? ?? 0.0).toDouble();
        }

        final newTotal = (newSubtotal - discountAmount + taxAmount).clamp(0.0, double.infinity);

        await txn.update('orders', {
          'subtotal': newSubtotal,
          'total': newTotal,
        }, where: 'id = ?', whereArgs: [orderId]);
      }

      return true;
    });
  }

  Future<bool> cancelTableOrder(int tableId, {String? cancelledBy, String? cancelReason}) async {
    final db = await _databaseHelper.database;
    return await db.transaction((txn) async {
      final openOrders = await txn.rawQuery('''
        SELECT id, total FROM orders
        WHERE table_id = ? AND status NOT IN ('COMPLETED', 'REFUNDED')
      ''', [tableId]);

      for (final orderMap in openOrders) {
        final orderId = orderMap['id'] as int;

        final itemsTotalMap = await txn.rawQuery('''
          SELECT SUM((price * quantity) - COALESCE(discount, 0)) as items_total
          FROM order_items
          WHERE order_id = ?
        ''', [orderId]);

        double originalTotal = (orderMap['total'] as num? ?? 0.0).toDouble();
        if (itemsTotalMap.isNotEmpty && itemsTotalMap.first['items_total'] != null) {
          final calcTotal = (itemsTotalMap.first['items_total'] as num).toDouble();
          if (calcTotal > 0) {
            originalTotal = calcTotal;
          }
        }

        final updateData = <String, dynamic>{
          'status': 'CANCELLED',
        };
        if (originalTotal > 0) {
          updateData['total'] = originalTotal;
        }
        if (cancelledBy != null && cancelledBy.isNotEmpty) {
          updateData['cashier_name'] = cancelledBy;
        }
        if (cancelReason != null && cancelReason.isNotEmpty) {
          updateData['notes'] = cancelReason;
        }

        await txn.update(
          'orders',
          updateData,
          where: 'id = ?',
          whereArgs: [orderId],
        );
      }

      await txn.update(
        'restaurant_tables',
        {'status': 0},
        where: 'id = ?',
        whereArgs: [tableId],
      );

      return true;
    });
  }

  Future<int> createCancelledOrder({
    required String cashierName,
    required String orderType,
    required double total,
    double subtotal = 0.0,
    double discountAmount = 0.0,
    double taxAmount = 0.0,
    String? notes,
  }) async {
    final db = await _databaseHelper.database;
    final nowStr = DateTime.now().toIso8601String();
    return await db.insert('orders', {
      'cashier_name': cashierName,
      'order_type': orderType,
      'subtotal': subtotal > 0 ? subtotal : total,
      'discount_amount': discountAmount,
      'tax_amount': taxAmount,
      'total': total,
      'payment_method': 'CASH',
      'status': 'CANCELLED',
      'notes': notes,
      'created_at': nowStr,
    });
  }

  Future<bool> updateCancelledOrderDetails({
    required int orderId,
    required String cashierName,
    required double total,
    String? notes,
  }) async {
    final db = await _databaseHelper.database;
    final count = await db.update(
      'orders',
      {
        'cashier_name': cashierName,
        'total': total,
        if (notes != null) 'notes': notes,
      },
      where: 'id = ?',
      whereArgs: [orderId],
    );
    return count > 0;
  }

  Future<List<DeletedCartItemModel>> getDeletedCartItems({
    String? datePrefix,
    String? fromDate,
    String? toDate,
    String? afterTimestamp,
    String? selectedCashier,
  }) async {
    final db = await _databaseHelper.database;
    await _ensureDeletedCartItemsTable(db);

    String whereClause = "WHERE 1=1";
    List<dynamic> whereArgs = [];

    if (afterTimestamp != null && afterTimestamp.isNotEmpty) {
      whereClause += " AND created_at > ?";
      whereArgs.add(afterTimestamp);
    } else {
      final dateCol = "COALESCE(NULLIF(business_date, ''), SUBSTR(created_at, 1, 10))";
      if (fromDate != null && fromDate.isNotEmpty && toDate != null && toDate.isNotEmpty) {
        whereClause += " AND $dateCol >= ? AND $dateCol <= ?";
        whereArgs.add(fromDate);
        whereArgs.add(toDate);
      } else if (datePrefix != null && datePrefix.isNotEmpty) {
        whereClause += " AND $dateCol LIKE ?";
        whereArgs.add('$datePrefix%');
      }
    }

    if (selectedCashier != null && selectedCashier.isNotEmpty && selectedCashier != 'ALL') {
      whereClause += " AND deleted_by = ?";
      whereArgs.add(selectedCashier);
    }

    final maps = await db.rawQuery('''
      SELECT *
      FROM deleted_cart_items
      $whereClause
      ORDER BY created_at DESC, id DESC
    ''', whereArgs);

    return maps.map((m) => DeletedCartItemModel.fromMap(m)).toList();
  }

  Future<void> cleanOrphanedOpenTableOrders() async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      await txn.rawUpdate('''
        UPDATE orders
        SET status = 'CANCELLED'
        WHERE status = 'OPEN' 
          AND table_id IS NOT NULL 
          AND (
            table_id IN (SELECT id FROM restaurant_tables WHERE status = 0)
            OR table_id NOT IN (SELECT id FROM restaurant_tables)
          )
      ''');
    });
  }
}

class SessionPeriodInfo {
  final String? firstOrderTime;
  final String? closingTime;
  final String? closedBy;
  final bool isClosed;

  const SessionPeriodInfo({
    this.firstOrderTime,
    this.closingTime,
    this.closedBy,
    this.isClosed = false,
  });
}
