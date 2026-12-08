import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:happy_day_pos/core/services/print_service.dart';
import 'package:happy_day_pos/database/database_helper.dart';
import 'package:happy_day_pos/features/orders/orders_repository.dart';
import 'package:happy_day_pos/features/settings/settings_provider.dart';
import 'package:happy_day_pos/models/order_item.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('cashbox_deleted_items_test_');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      return tempDir.path;
    });

    final appDir = Directory(p.join(tempDir.path, 'HappyDayPOS'));
    await appDir.create(recursive: true);
    final dbPath = p.join(appDir.path, 'restaurant_pos.db');
    final seedDb = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 7,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE categories(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE products(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              category_id INTEGER,
              name TEXT NOT NULL,
              barcode TEXT,
              buy_price REAL DEFAULT 0,
              price REAL NOT NULL,
              unit TEXT DEFAULT 'قطعة',
              is_weighted INTEGER DEFAULT 0,
              allow_price_change INTEGER DEFAULT 0,
              stock_quantity REAL DEFAULT 100,
              track_stock INTEGER DEFAULT 0,
              min_stock REAL DEFAULT 5,
              tax_rate REAL DEFAULT 0,
              image TEXT,
              is_available INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE restaurant_floors(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              sort_order INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE restaurant_tables(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              capacity INTEGER DEFAULT 4,
              status INTEGER DEFAULT 0,
              sort_order INTEGER DEFAULT 0,
              shape TEXT DEFAULT 'square'
            )
          ''');
          await db.execute('''
            CREATE TABLE customers(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              phone TEXT,
              address TEXT,
              email TEXT,
              notes TEXT,
              balance REAL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE orders(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              shift_id INTEGER,
              table_id INTEGER,
              customer_id INTEGER,
              order_type TEXT DEFAULT 'DINE_IN',
              subtotal REAL DEFAULT 0,
              discount_amount REAL DEFAULT 0,
              tax_amount REAL DEFAULT 0,
              total REAL DEFAULT 0,
              payment_method TEXT DEFAULT 'CASH',
              status TEXT DEFAULT 'OPEN',
              notes TEXT,
              created_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE order_items(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              order_id INTEGER NOT NULL,
              product_id INTEGER NOT NULL,
              buy_price REAL DEFAULT 0,
              quantity REAL DEFAULT 1,
              price REAL NOT NULL,
              discount REAL DEFAULT 0,
              notes TEXT,
              print_to_kitchen INTEGER DEFAULT 0,
              kitchen_printer TEXT,
              created_at TEXT
            )
          ''');
        },
      ),
    );
    await seedDb.close();
  });

  tearDownAll(() async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.close();
    } catch (_) {}
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('tracks deleted items and amounts after holding a table order', () async {
    final db = await DatabaseHelper.instance.database;
    final repo = OrdersRepository();

    final catId = await db.insert('categories', {'name': 'مأكولات'});
    final pizzaId = await db.insert('products', {
      'category_id': catId,
      'name': 'بيتزا',
      'price': 10000.0,
    });
    final colaId = await db.insert('products', {
      'category_id': catId,
      'name': 'كولا',
      'price': 2000.0,
    });
    final burgerId = await db.insert('products', {
      'category_id': catId,
      'name': 'برغر',
      'price': 5000.0,
    });
    final tableId = await db.insert('restaurant_tables', {
      'name': 'طاولة 5',
      'capacity': 4,
      'status': 0,
    });

    // 1. Hold initial order on table 5: Pizza x2 (20,000), Cola x3 (6,000), Burger x1 (5,000)
    final orderId = await repo.saveOrUpdateTableOrder(
      tableId: tableId,
      items: [
        OrderItemModel(productId: pizzaId, productName: 'بيتزا', quantity: 2, price: 10000),
        OrderItemModel(productId: colaId, productName: 'كولا', quantity: 3, price: 2000),
        OrderItemModel(productId: burgerId, productName: 'برغر', quantity: 1, price: 5000),
      ],
      total: 31000,
      cashierName: 'أحمد',
    );

    // 2. Return to table and delete Burger completely and reduce Cola from 3 -> 1 via immediate reduction
    final reduced = await repo.reduceSavedItemsOnHeldOrder(
      orderId: orderId,
      tableId: tableId,
      remainingCartItems: [
        OrderItemModel(productId: pizzaId, productName: 'بيتزا', quantity: 2, price: 10000),
        OrderItemModel(productId: colaId, productName: 'كولا', quantity: 1, price: 2000),
      ],
      deletedBy: 'أحمد',
    );
    expect(reduced, isTrue);

    // 3. Also test deleting Cola completely right at checkout
    await repo.checkoutAndCompleteOrder(
      existingOrderId: orderId,
      tableId: tableId,
      orderType: 'DINE_IN',
      items: [
        OrderItemModel(productId: pizzaId, productName: 'بيتزا', quantity: 2, price: 10000),
      ],
      total: 20000,
      cashierName: 'أحمد',
    );

    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final deletedItems = await repo.getDeletedCartItems(datePrefix: todayStr);

    // Expected deleted:
    // - Burger x1 = 5000
    // - Cola x2 = 4000 (step 2)
    // - Cola x1 = 2000 (step 3)
    // Total deleted = 11000 across 3 records
    expect(deletedItems.length, equals(3));
    expect(deletedItems.every((d) => d.tableName == 'طاولة 5'), isTrue);

    final totalDeletedAmount = deletedItems.fold(0.0, (sum, d) => sum + d.totalAmount);
    expect(totalDeletedAmount, equals(11000.0));
  });

  test('PrintService.buildReportPdfBytes generates daily report PDF with summary-only deleted items row', () async {
    final settings = SettingsProvider();
    final pdfBytes = await PrintService.buildReportPdfBytes(
      reportTitle: 'التقرير اليومي',
      dateRangeText: 'اليوم',
      generatedBy: 'أحمد',
      totalSales: 50000,
      totalExpenses: 5000,
      totalOrders: 10,
      netProfit: 45000,
      deletedCartCount: 3,
      deletedCartTotal: 11000,
      productBreakdown: const [
        {'name': 'بيتزا', 'qty': 2, 'total': 20000},
      ],
      settings: settings,
    );

    expect(pdfBytes, isNotEmpty);
  });
}
