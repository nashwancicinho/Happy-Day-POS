import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:happy_day_pos/core/services/sound_service.dart';
import 'package:happy_day_pos/core/theme/app_theme.dart';
import 'package:happy_day_pos/database/database_helper.dart';
import 'package:happy_day_pos/features/auth/auth_provider.dart';
import 'package:happy_day_pos/features/cashier/cashier_screen.dart';
import 'package:happy_day_pos/features/categories/categories_provider.dart';
import 'package:happy_day_pos/features/customers/customers_provider.dart';
import 'package:happy_day_pos/features/orders/orders_provider.dart';
import 'package:happy_day_pos/features/orders/orders_repository.dart';
import 'package:happy_day_pos/features/products/products_provider.dart';
import 'package:happy_day_pos/features/products/products_repository.dart';
import 'package:happy_day_pos/features/settings/settings_provider.dart';
import 'package:happy_day_pos/features/shifts/shifts_provider.dart';
import 'package:happy_day_pos/features/tables/tables_provider.dart';
import 'package:happy_day_pos/models/order_item.dart';
import 'package:happy_day_pos/models/product.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('cashbox_negative_stock_test_');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (MethodCall methodCall) async {
      return tempDir.path;
    });
    const audioGlobalChannel = MethodChannel('xyz.luan/audioplayers.global');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioGlobalChannel, (MethodCall methodCall) async {
      return null;
    });
    const audioChannel = MethodChannel('xyz.luan/audioplayers');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioChannel, (MethodCall methodCall) async {
      return null;
    });
    const audioEventsChannel = MethodChannel('xyz.luan/audioplayers.global/events');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioEventsChannel, (MethodCall methodCall) async {
      return null;
    });
    const windowManagerChannel = MethodChannel('window_manager');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(windowManagerChannel, (MethodCall methodCall) async {
      return false;
    });
    SoundService.instance.isEnabled = false;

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
          await db.execute('''
            CREATE TABLE settings(
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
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

  test('ProductModel.formattedStockQuantity formats zero, negative, and decimal quantities cleanly', () {
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: 10.0).formattedStockQuantity, '10');
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: 0.0).formattedStockQuantity, '0');
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: -0.0).formattedStockQuantity, '0');
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: -0.0001).formattedStockQuantity, '0');
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: -5.0).formattedStockQuantity, '-5');
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: -1.5).formattedStockQuantity, '-1.5');
    expect(const ProductModel(name: 'A', price: 100, stockQuantity: -0.25).formattedStockQuantity, '-0.25');
  });

  test('deducts tracked product stock into negative on sales, restores on refund, and adds on supply', () async {
    final db = await DatabaseHelper.instance.database;
    final ordersRepo = OrdersRepository();
    final productsRepo = ProductsRepository();

    final catId = await db.insert('categories', {'name': 'مشروبات'});
    final prodId = await productsRepo.insertProduct(
      ProductModel(
        categoryId: catId,
        name: 'عصير',
        price: 1500,
        stockQuantity: 1.0,
        trackStock: true,
        displayLocation: 'MAIN_ONLY',
      ),
    );

    // 1. Sell 3 units when stock is 1 -> stock becomes -2
    final orderId1 = await ordersRepo.checkoutAndCompleteOrder(
      orderType: 'TAKEAWAY',
      items: [OrderItemModel(productId: prodId, productName: 'عصير', quantity: 3, price: 1500)],
      total: 4500,
      cashierName: 'كاشير',
    );

    var prodRows = await db.query('products', where: 'id = ?', whereArgs: [prodId]);
    expect((prodRows.first['stock_quantity'] as num).toDouble(), equals(-2.0));

    // 2. Sell 2 more units on credit when stock is -2 -> stock becomes -4
    await ordersRepo.checkoutCreditOrder(
      debtorName: 'زبون',
      orderType: 'TAKEAWAY',
      items: [OrderItemModel(productId: prodId, productName: 'عصير', quantity: 2, price: 1500)],
      total: 3000,
      cashierName: 'كاشير',
    );

    prodRows = await db.query('products', where: 'id = ?', whereArgs: [prodId]);
    expect((prodRows.first['stock_quantity'] as num).toDouble(), equals(-4.0));

    // 3. Refund first order (3 units) -> stock becomes -1
    await ordersRepo.refundFullOrder(orderId1);
    prodRows = await db.query('products', where: 'id = ?', whereArgs: [prodId]);
    expect((prodRows.first['stock_quantity'] as num).toDouble(), equals(-1.0));

    // 4. Add 5 units supply -> stock becomes 4
    await productsRepo.addStockQuantity(prodId, 5.0);
    prodRows = await db.query('products', where: 'id = ?', whereArgs: [prodId]);
    expect((prodRows.first['stock_quantity'] as num).toDouble(), equals(4.0));
  });

  test('saveOrUpdateTableOrder keeps separate additions of the same product as separate order_items', () async {
    final db = await DatabaseHelper.instance.database;
    final ordersRepo = OrdersRepository();
    final productsRepo = ProductsRepository();

    final catId = await db.insert('categories', {'name': 'طاولات'});
    final prodId = await productsRepo.insertProduct(
      ProductModel(
        categoryId: catId,
        name: 'قهوة',
        price: 2000,
        trackStock: true,
        stockQuantity: 10,
      ),
    );
    final tableId = await db.insert('restaurant_tables', {
      'name': 'طاولة 99',
      'capacity': 4,
      'status': 0,
    });

    final t1 = DateTime(2026, 12, 8, 10, 0);
    final t2 = DateTime(2026, 12, 8, 10, 5);

    final orderId = await ordersRepo.saveOrUpdateTableOrder(
      tableId: tableId,
      items: [
        OrderItemModel(productId: prodId, productName: 'قهوة', quantity: 1, price: 2000, createdAt: t1),
        OrderItemModel(productId: prodId, productName: 'قهوة', quantity: 1, price: 2000, createdAt: t2),
      ],
      total: 4000,
      cashierName: 'كاشير',
    );

    final savedItems = await ordersRepo.getOrderItems(orderId);
    expect(savedItems.length, equals(2));
    expect(savedItems[0].quantity, equals(1.0));
    expect(savedItems[1].quantity, equals(1.0));
  });

  test('CashierScreen.addItemToCartList merges same-time additions and separates later additions', () {
    const product = ProductModel(id: 7, name: 'شاي', price: 1000, buyPrice: 400);
    final List<OrderItemModel> cart = [];
    final t0 = DateTime(2026, 12, 8, 10, 0, 0);

    // Add same product 4 times at the same time -> single row with quantity 4
    for (int i = 0; i < 4; i++) {
      CashierScreen.addItemToCartList(
        cart: cart,
        product: product,
        quantity: 1.0,
        price: product.price,
        now: t0.add(Duration(seconds: i)),
      );
    }

    expect(cart.length, equals(1));
    expect(cart.first.quantity, equals(4.0));
    expect(cart.first.isNew, isTrue);

    // Add same product at a later time (60+ seconds later) -> separate row
    CashierScreen.addItemToCartList(
      cart: cart,
      product: product,
      quantity: 1.0,
      price: product.price,
      now: t0.add(const Duration(seconds: 60)),
    );

    expect(cart.length, equals(2));
    expect(cart[0].quantity, equals(4.0));
    expect(cart[1].quantity, equals(1.0));

    // Adding again immediately after merges into the second row
    CashierScreen.addItemToCartList(
      cart: cart,
      product: product,
      quantity: 1.0,
      price: product.price,
      now: t0.add(const Duration(seconds: 62)),
    );

    expect(cart.length, equals(2));
    expect(cart[0].quantity, equals(4.0));
    expect(cart[1].quantity, equals(2.0));

    // Saved item (isNew: false) must never merge with a later addition even within seconds
    cart[1] = cart[1].copyWith(isNew: false);
    CashierScreen.addItemToCartList(
      cart: cart,
      product: product,
      quantity: 1.0,
      price: product.price,
      now: t0.add(const Duration(seconds: 65)),
    );

    expect(cart.length, equals(3));
    expect(cart[2].quantity, equals(1.0));
    expect(cart[2].isNew, isTrue);

    // Different notes stay separate even within the same second
    CashierScreen.addItemToCartList(
      cart: cart,
      product: product,
      quantity: 1.0,
      price: product.price,
      notes: 'بدون سكر',
      now: t0.add(const Duration(seconds: 66)),
    );

    expect(cart.length, equals(4));
    expect(cart[3].notes, equals('بدون سكر'));
  });

  testWidgets('CashierScreen allows adding tracked product when stock is 0 or negative and merges same-time additions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1920, 1080));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late int prodId;
    late ProductsProvider productsProvider;
    late CategoriesProvider categoriesProvider;
    late SettingsProvider settingsProvider;
    late OrdersProvider ordersProvider;
    late TablesProvider tablesProvider;
    late AuthProvider authProvider;
    late CustomersProvider customersProvider;
    late ShiftsProvider shiftsProvider;
    final productsRepo = ProductsRepository();

    await tester.runAsync(() async {
      final db = await DatabaseHelper.instance.database;
      final catId = await db.insert('categories', {'name': 'مخزون سالب'});
      prodId = await productsRepo.insertProduct(
        ProductModel(
          categoryId: catId,
          name: 'شاي سالب',
          price: 1000,
          stockQuantity: 0.0,
          trackStock: true,
          isAvailable: true,
          displayLocation: 'MAIN_ONLY',
        ),
      );

      productsProvider = ProductsProvider();
      categoriesProvider = CategoriesProvider();
      settingsProvider = SettingsProvider();
      ordersProvider = OrdersProvider();
      tablesProvider = TablesProvider();
      authProvider = AuthProvider();
      customersProvider = CustomersProvider();
      shiftsProvider = ShiftsProvider();

      await productsProvider.loadProducts();
      await categoriesProvider.loadCategories();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settingsProvider),
          ChangeNotifierProvider.value(value: productsProvider),
          ChangeNotifierProvider.value(value: categoriesProvider),
          ChangeNotifierProvider.value(value: ordersProvider),
          ChangeNotifierProvider.value(value: tablesProvider),
          ChangeNotifierProvider.value(value: authProvider),
          ChangeNotifierProvider.value(value: customersProvider),
          ChangeNotifierProvider.value(value: shiftsProvider),
        ],
        child: MaterialApp(
          theme: AppTheme.getTheme(settingsProvider.primaryColor, isDarkMode: false).copyWith(
            platform: TargetPlatform.macOS,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(textScaler: const TextScaler.linear(0.75)),
            child: child!,
          ),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CashierScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final productCardFinder = find.descendant(
      of: find.byType(Card),
      matching: find.text('شاي سالب'),
    );

    // Tap product 3 times when stockQuantity == 0 -> merges into 1 cart row with quantity 3
    await tester.tap(productCardFinder);
    await tester.pump();
    await tester.tap(productCardFinder);
    await tester.pump();
    await tester.tap(productCardFinder);
    await tester.pump();

    expect(find.text('السلة فارغة'), findsNothing);
    expect(find.byIcon(Icons.remove_circle_outline), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // Verify product in DB can also start negative and still be tapped, incrementing the same row to 4
    await tester.runAsync(() async {
      await productsRepo.updateStockQuantity(prodId, -2.0);
      await productsProvider.loadProducts();
    });
    await tester.pump();

    await tester.tap(productCardFinder);
    await tester.pump();
    expect(find.byIcon(Icons.remove_circle_outline), findsOneWidget);
    expect(find.text('4'), findsOneWidget);

    // Clean up test-created product
    await tester.runAsync(() async {
      await productsRepo.deleteProduct(prodId);
    });
  });
}
