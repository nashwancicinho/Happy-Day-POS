import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:happy_day_pos/database/database_helper.dart';
import 'package:happy_day_pos/features/orders/orders_repository.dart';
import 'package:happy_day_pos/models/order.dart';
import 'package:happy_day_pos/models/order_item.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('cashbox_items_report_test_');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      return tempDir.path;
    });

    // Pre-create minimal schema at version 7 so DatabaseHelper skips _onCreate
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

  test('getTopSellingProducts returns all sold items (>10), deleted items, and fractional quantities', () async {
    final db = await DatabaseHelper.instance.database;
    final repo = OrdersRepository();

    final categoryId = await db.insert('categories', {'name': 'مشروبات'});

    final List<int> productIds = [];
    for (int i = 1; i <= 15; i++) {
      final id = await db.insert('products', {
        'category_id': categoryId,
        'name': 'صنف رقم $i',
        'price': 1000.0 * i,
      });
      productIds.add(id);
    }

    // Create one product that will be deleted after selling
    final deletedProductId = await db.insert('products', {
      'category_id': categoryId,
      'name': 'صنف محذوف',
      'price': 2500.0,
    });

    final nowIso = DateTime.now().toIso8601String();
    final todayStr = nowIso.substring(0, 10);

    final items = <OrderItemModel>[
      for (int i = 0; i < productIds.length; i++)
        OrderItemModel(
          productId: productIds[i],
          quantity: i == 0 ? 0.5 : (i + 1).toDouble(),
          price: 1000.0 * (i + 1),
        ),
      OrderItemModel(
        productId: deletedProductId,
        quantity: 2.0,
        price: 2500.0,
      ),
    ];

    final expectedTotal = items.fold(0.0, (sum, item) => sum + item.subtotal);

    await repo.createOrder(
      OrderModel(
        orderType: 'TAKEAWAY',
        subtotal: expectedTotal,
        total: expectedTotal,
        status: 'COMPLETED',
        createdAt: nowIso,
        businessDate: todayStr,
      ),
      items,
    );

    // Delete one product after sale
    await db.delete('products', where: 'id = ?', whereArgs: [deletedProductId]);

    final reportItems = await repo.getTopSellingProducts(datePrefix: todayStr);

    expect(reportItems.length, equals(16));
    expect(
      reportItems.any((item) => item.productId == deletedProductId),
      isTrue,
    );

    final weightedItem = reportItems.firstWhere((item) => item.productId == productIds.first);
    expect(weightedItem.quantitySold, equals(0.5));

    final itemsReportTotal = reportItems.fold(0.0, (sum, item) => sum + item.totalRevenue);
    expect(itemsReportTotal, equals(expectedTotal));
  });
}
