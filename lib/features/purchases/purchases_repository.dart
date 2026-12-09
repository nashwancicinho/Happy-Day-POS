import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../database/database_helper.dart';
import '../../models/purchase.dart';
import '../../models/supplier.dart';

class PurchasesRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  // --- SUPPLIERS METHODS ---

  Future<List<SupplierModel>> getAllSuppliers() async {
    final db = await _dbHelper.database;
    await _ensurePurchaseColumns(db);
    final maps = await db.query('suppliers', orderBy: 'id DESC');
    return maps.map((e) => SupplierModel.fromMap(e)).toList();
  }

  Future<int> insertSupplier(SupplierModel supplier) async {
    final db = await _dbHelper.database;
    await _ensurePurchaseColumns(db);
    return await db.insert(
      'suppliers',
      supplier.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateSupplier(SupplierModel supplier) async {
    final db = await _dbHelper.database;
    await _ensurePurchaseColumns(db);
    return await db.update(
      'suppliers',
      supplier.toMap(),
      where: 'id = ?',
      whereArgs: [supplier.id],
    );
  }

  Future<int> deleteSupplier(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'suppliers',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // --- PURCHASES METHODS ---

  Future<void> _addColumnIfMissing(Database db, String table, String column, String definition) async {
    try {
      final cols = await db.rawQuery('PRAGMA table_info($table)');
      final colNames = cols.map((c) => c['name'] as String).toSet();
      if (!colNames.contains(column)) {
        await db.execute('ALTER TABLE $table ADD COLUMN $column $definition;');
      }
    } catch (_) {}
  }

  Future<void> _ensurePurchaseColumns(Database db) async {
    await _addColumnIfMissing(db, 'purchase_items', 'raw_material_id', 'INTEGER');
    await _addColumnIfMissing(db, 'suppliers', 'balance_usd', 'REAL DEFAULT 0.0');
    await _addColumnIfMissing(db, 'purchases', 'currency', "TEXT NOT NULL DEFAULT 'IQD'");
    await _addColumnIfMissing(db, 'purchases', 'exchange_rate', 'REAL NOT NULL DEFAULT 1.0');
    await _addColumnIfMissing(db, 'supplier_payments', 'currency', "TEXT NOT NULL DEFAULT 'IQD'");
    await _addColumnIfMissing(db, 'supplier_payments', 'exchange_rate', 'REAL NOT NULL DEFAULT 1.0');
    await _addColumnIfMissing(db, 'supplier_payments', 'iqd_amount', 'REAL NOT NULL DEFAULT 0.0');
  }

  Future<bool> _updateProductStock(
    Transaction txn, {
    required int productId,
    required double addedQty,
    required double unitPrice,
  }) async {
    final prodRes = await txn.query(
      'products',
      columns: ['id', 'stock_quantity'],
      where: 'id = ?',
      whereArgs: [productId],
      limit: 1,
    );
    if (prodRes.isEmpty) return false;

    final currentStock = (prodRes.first['stock_quantity'] as num?)?.toDouble() ?? 0.0;
    final updateData = <String, dynamic>{
      'stock_quantity': currentStock + addedQty,
      'track_stock': 1,
    };
    if (unitPrice > 0) {
      updateData['buy_price'] = unitPrice;
    }

    await txn.update(
      'products',
      updateData,
      where: 'id = ?',
      whereArgs: [productId],
    );
    return true;
  }

  Future<bool> _updateRawMaterialStock(
    Transaction txn, {
    required int rawMaterialId,
    required double addedQty,
    required double unitPrice,
  }) async {
    final rmRes = await txn.query(
      'raw_materials',
      columns: ['id', 'stock_quantity'],
      where: 'id = ?',
      whereArgs: [rawMaterialId],
      limit: 1,
    );
    if (rmRes.isEmpty) return false;

    final currentStock = (rmRes.first['stock_quantity'] as num?)?.toDouble() ?? 0.0;
    final updateData = <String, dynamic>{
      'stock_quantity': currentStock + addedQty,
    };
    if (unitPrice > 0) {
      updateData['cost_per_unit'] = unitPrice;
    }

    await txn.update(
      'raw_materials',
      updateData,
      where: 'id = ?',
      whereArgs: [rawMaterialId],
    );
    return true;
  }

  Future<List<PurchaseInvoiceModel>> getAllPurchases() async {
    final db = await _dbHelper.database;
    await _ensurePurchaseColumns(db);
    final purchaseMaps = await db.query('purchases', orderBy: 'id DESC');

    List<PurchaseInvoiceModel> list = [];
    for (var pMap in purchaseMaps) {
      final pId = pMap['id'] as int;
      final itemMaps = await db.query(
        'purchase_items',
        where: 'purchase_id = ?',
        whereArgs: [pId],
      );
      final items = itemMaps.map((e) => PurchaseItemModel.fromMap(e)).toList();
      list.add(PurchaseInvoiceModel.fromMap(pMap, items: items));
    }
    return list;
  }

  Future<bool> createPurchaseInvoice({
    required PurchaseInvoiceModel invoice,
    required bool updateInventory,
  }) async {
    final db = await _dbHelper.database;
    await _ensurePurchaseColumns(db);

    try {
      await db.transaction((txn) async {
        final isUsd = invoice.isUsd;
        final rate = invoice.effectiveRate;

        // 1. Insert Purchase Invoice Header
        final purchaseId = await txn.insert('purchases', invoice.toMap());

        // 2. Insert Purchase Line Items & optionally update stock (products or raw_materials)
        for (var item in invoice.items) {
          int? resolvedProductId = item.productId;
          int? resolvedRawMaterialId = item.rawMaterialId;
          final costPerUnitIqd = item.unitPrice * rate;

          if (updateInventory) {
            if (resolvedProductId != null) {
              await _updateProductStock(
                txn,
                productId: resolvedProductId,
                addedQty: item.quantity,
                unitPrice: costPerUnitIqd,
              );
            } else if (resolvedRawMaterialId != null) {
              await _updateRawMaterialStock(
                txn,
                rawMaterialId: resolvedRawMaterialId,
                addedQty: item.quantity,
                unitPrice: costPerUnitIqd,
              );
            } else {
              // Fallback: match manually-typed item names against products or raw_materials
              final normalizedName = item.itemName.trim().toLowerCase();
              if (normalizedName.isNotEmpty) {
                final matchedProd = await txn.query(
                  'products',
                  columns: ['id'],
                  where: 'LOWER(TRIM(name)) = ?',
                  whereArgs: [normalizedName],
                  limit: 1,
                );
                if (matchedProd.isNotEmpty) {
                  resolvedProductId = matchedProd.first['id'] as int;
                  await _updateProductStock(
                    txn,
                    productId: resolvedProductId,
                    addedQty: item.quantity,
                    unitPrice: costPerUnitIqd,
                  );
                } else {
                  final matchedRm = await txn.query(
                    'raw_materials',
                    columns: ['id'],
                    where: 'LOWER(TRIM(name)) = ?',
                    whereArgs: [normalizedName],
                    limit: 1,
                  );
                  if (matchedRm.isNotEmpty) {
                    resolvedRawMaterialId = matchedRm.first['id'] as int;
                    await _updateRawMaterialStock(
                      txn,
                      rawMaterialId: resolvedRawMaterialId,
                      addedQty: item.quantity,
                      unitPrice: costPerUnitIqd,
                    );
                  }
                }
              }
            }
          }

          final itemToSave = item.copyWith(
            productId: resolvedProductId,
            rawMaterialId: resolvedRawMaterialId,
          );
          await txn.insert('purchase_items', itemToSave.toMap(purchaseId));
        }

        // 3. Update Supplier Balance in the invoice currency (USD or IQD) if there is remaining debt
        if (invoice.remainingAmount > 0) {
          final balanceCol = isUsd ? 'balance_usd' : 'balance';
          final suppRes = await txn.query(
            'suppliers',
            columns: [balanceCol],
            where: 'id = ?',
            whereArgs: [invoice.supplierId],
          );
          final currentBal = suppRes.isNotEmpty ? ((suppRes.first[balanceCol] as num?)?.toDouble() ?? 0.0) : 0.0;
          final newBal = currentBal + invoice.remainingAmount;
          await txn.update(
            'suppliers',
            {balanceCol: newBal},
            where: 'id = ?',
            whereArgs: [invoice.supplierId],
          );
        }

        // 4. Record Cash Transaction Out in IQD for paid amount if paidAmount > 0 and open shift exists
        if (invoice.paidAmount > 0) {
          final iqdPaidAmount = invoice.paidAmount * rate;
          final openShiftRes = await txn.query(
            'shifts',
            where: 'status = ?',
            whereArgs: ['OPEN'],
            orderBy: 'id DESC',
            limit: 1,
          );

          if (openShiftRes.isNotEmpty) {
            final shiftId = openShiftRes.first['id'] as int;
            final usdDetails = isUsd
                ? ' (${_fmtAmount(invoice.paidAmount)}\$ × ${rate.toStringAsFixed(0)} د.ع)'
                : '';
            await txn.insert('cash_transactions', {
              'shift_id': shiftId,
              'type': 'OUT',
              'amount': iqdPaidAmount,
              'reason': 'دفعة فاتورة مشتريات #${invoice.invoiceNumber} - ${invoice.supplierName}$usdDetails',
              'created_at': DateTime.now().toIso8601String(),
            });
          }
        }
      });
      return true;
    } catch (e) {
      debugPrint('Error creating purchase invoice transaction: $e');
      return false;
    }
  }

  Future<bool> deletePurchaseInvoice(int purchaseId) async {
    final db = await _dbHelper.database;
    try {
      await db.transaction((txn) async {
        await txn.delete('purchase_items', where: 'purchase_id = ?', whereArgs: [purchaseId]);
        await txn.delete('purchases', where: 'id = ?', whereArgs: [purchaseId]);
      });
      return true;
    } catch (e) {
      debugPrint('Error deleting purchase invoice: $e');
      return false;
    }
  }

  // --- SUPPLIER PAYMENTS & DEBTS ---

  String _fmtAmount(double val) {
    if (val == val.roundToDouble()) return val.toStringAsFixed(0);
    return val.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  Future<bool> paySupplierDebt({
    required int supplierId,
    required String supplierName,
    required double amount,
    required String paymentMethod,
    String currency = 'IQD',
    double exchangeRate = 1.0,
    String? notes,
  }) async {
    final db = await _dbHelper.database;
    await _ensurePurchaseColumns(db);

    try {
      await db.transaction((txn) async {
        final nowStr = DateTime.now().toIso8601String();
        final isUsd = currency.toUpperCase() == 'USD';
        final effectiveRate = isUsd ? (exchangeRate > 0 ? exchangeRate : 1.0) : 1.0;
        final iqdOutAmount = amount * effectiveRate;

        // 1. Insert Payment Record
        await txn.insert('supplier_payments', {
          'supplier_id': supplierId,
          'amount': amount,
          'payment_date': nowStr,
          'payment_method': paymentMethod,
          'currency': isUsd ? 'USD' : 'IQD',
          'exchange_rate': effectiveRate,
          'iqd_amount': iqdOutAmount,
          'notes': notes,
        });

        // 2. Reduce Supplier Debt Balance in the matching currency
        final balanceCol = isUsd ? 'balance_usd' : 'balance';
        final suppRes = await txn.query(
          'suppliers',
          columns: [balanceCol],
          where: 'id = ?',
          whereArgs: [supplierId],
        );
        final currentBal = suppRes.isNotEmpty ? ((suppRes.first[balanceCol] as num?)?.toDouble() ?? 0.0) : 0.0;
        final rawRemaining = currentBal - amount;
        final newBal = rawRemaining <= 0.0001 ? 0.0 : rawRemaining;

        await txn.update(
          'suppliers',
          {balanceCol: newBal},
          where: 'id = ?',
          whereArgs: [supplierId],
        );

        // 3. Record Cash Out Transaction in IQD in current Open Shift
        final openShiftRes = await txn.query(
          'shifts',
          where: 'status = ?',
          whereArgs: ['OPEN'],
          orderBy: 'id DESC',
          limit: 1,
        );

        if (openShiftRes.isNotEmpty) {
          final shiftId = openShiftRes.first['id'] as int;
          final usdInfo = isUsd
              ? ' (${_fmtAmount(amount)}\$ × ${effectiveRate.toStringAsFixed(0)} = ${iqdOutAmount.toStringAsFixed(0)} د.ع)'
              : '';
          final noteInfo = notes != null && notes.isNotEmpty ? ' ($notes)' : '';
          await txn.insert('cash_transactions', {
            'shift_id': shiftId,
            'type': 'OUT',
            'amount': iqdOutAmount,
            'reason': 'تسديد دين للمورد: $supplierName$usdInfo$noteInfo',
            'created_at': nowStr,
          });
        }
      });
      return true;
    } catch (e) {
      debugPrint('Error recording supplier payment: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getSupplierPayments(int supplierId) async {
    final db = await _dbHelper.database;
    return await db.query(
      'supplier_payments',
      where: 'supplier_id = ?',
      whereArgs: [supplierId],
      orderBy: 'id DESC',
    );
  }
}
