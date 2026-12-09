import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:happy_day_pos/core/services/sound_service.dart';
import 'package:happy_day_pos/database/database_helper.dart';
import 'package:happy_day_pos/features/products/products_provider.dart';
import 'package:happy_day_pos/features/purchases/purchases_provider.dart';
import 'package:happy_day_pos/features/purchases/purchases_repository.dart';
import 'package:happy_day_pos/features/purchases/widgets/add_purchase_dialog.dart';
import 'package:happy_day_pos/features/raw_materials/raw_materials_provider.dart';
import 'package:happy_day_pos/features/settings/settings_provider.dart';
import 'package:happy_day_pos/features/shifts/shifts_provider.dart';
import 'package:happy_day_pos/models/purchase.dart';
import 'package:happy_day_pos/models/supplier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('cashbox_purchase_inventory_test_');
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
            CREATE TABLE shifts(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_name TEXT,
              opened_at TEXT NOT NULL,
              closed_at TEXT,
              opening_cash REAL DEFAULT 0,
              closing_cash_expected REAL DEFAULT 0,
              closing_cash_actual REAL DEFAULT 0,
              status TEXT DEFAULT 'OPEN'
            )
          ''');
          await db.execute('''
            CREATE TABLE cash_transactions(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              shift_id INTEGER NOT NULL,
              type TEXT NOT NULL,
              amount REAL NOT NULL,
              reason TEXT NOT NULL,
              created_at TEXT NOT NULL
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

  setUp(() async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('purchase_items');
    await db.delete('purchases');
    await db.delete('suppliers');
    await db.delete('products');
    await db.delete('categories');
    await db.delete('raw_materials');
    await db.delete('cash_transactions');
    await db.delete('shifts');
  });

  tearDownAll(() async {
    try {
      await DatabaseHelper.instance.deleteDatabaseFile();
    } catch (_) {}
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('PurchasesRepository.createPurchaseInvoice inventory updates', () {
    test('updates product stock, enables track_stock, updates raw materials, and supports name matching', () async {
      final db = await DatabaseHelper.instance.database;
      final repo = PurchasesRepository();

      final supplierId = await db.insert('suppliers', {
        'name': 'مورد الفارس',
        'phone': '07701234567',
        'balance': 0.0,
      });

      final trackedProdId = await db.insert('products', {
        'name': 'بيبسي علب',
        'barcode': '111222',
        'buy_price': 250.0,
        'price': 500.0,
        'stock_quantity': 10.0,
        'track_stock': 1,
      });

      final untrackedProdId = await db.insert('products', {
        'name': 'ماء معدني',
        'barcode': '333444',
        'buy_price': 100.0,
        'price': 250.0,
        'stock_quantity': 0.0,
        'track_stock': 0,
      });

      final namedProdId = await db.insert('products', {
        'name': 'Coffee Beans',
        'buy_price': 4000.0,
        'price': 8000.0,
        'stock_quantity': 5.0,
        'track_stock': 0,
      });

      final directRmId = await db.insert('raw_materials', {
        'name': 'طحين',
        'unit': 'كيلوغرام',
        'cost_per_unit': 1000.0,
        'stock_quantity': 20.0,
        'min_stock': 5.0,
      });

      final namedRmId = await db.insert('raw_materials', {
        'name': 'سكر أبيض',
        'unit': 'كيلوغرام',
        'cost_per_unit': 1200.0,
        'stock_quantity': 8.0,
        'min_stock': 2.0,
      });

      final invoice = PurchaseInvoiceModel(
        supplierId: supplierId,
        supplierName: 'مورد الفارس',
        invoiceNumber: 'INV-1001',
        totalAmount: 100000.0,
        paidAmount: 60000.0,
        remainingAmount: 40000.0,
        paymentStatus: 'PARTIAL',
        createdAt: DateTime.now().toIso8601String(),
        items: [
          PurchaseItemModel(
            productId: trackedProdId,
            itemName: 'بيبسي علب',
            unitPrice: 300.0,
            quantity: 24.0,
            subtotal: 7200.0,
          ),
          PurchaseItemModel(
            productId: untrackedProdId,
            itemName: 'ماء معدني',
            unitPrice: 120.0,
            quantity: 50.0,
            subtotal: 6000.0,
          ),
          const PurchaseItemModel(
            itemName: '  coffee beans  ',
            unitPrice: 4500.0,
            quantity: 3.0,
            subtotal: 13500.0,
          ),
          PurchaseItemModel(
            rawMaterialId: directRmId,
            itemName: 'طحين',
            unitPrice: 1100.0,
            quantity: 15.0,
            subtotal: 16500.0,
          ),
          const PurchaseItemModel(
            itemName: 'سكر أبيض',
            unitPrice: 1300.0,
            quantity: 10.0,
            subtotal: 13000.0,
          ),
        ],
      );

      final success = await repo.createPurchaseInvoice(
        invoice: invoice,
        updateInventory: true,
      );
      expect(success, isTrue);

      final p1 = (await db.query('products', where: 'id = ?', whereArgs: [trackedProdId])).first;
      expect((p1['stock_quantity'] as num).toDouble(), equals(34.0));
      expect((p1['buy_price'] as num).toDouble(), equals(300.0));
      expect(p1['track_stock'], equals(1));

      final p2 = (await db.query('products', where: 'id = ?', whereArgs: [untrackedProdId])).first;
      expect((p2['stock_quantity'] as num).toDouble(), equals(50.0));
      expect((p2['buy_price'] as num).toDouble(), equals(120.0));
      expect(p2['track_stock'], equals(1));

      final p3 = (await db.query('products', where: 'id = ?', whereArgs: [namedProdId])).first;
      expect((p3['stock_quantity'] as num).toDouble(), equals(8.0));
      expect((p3['buy_price'] as num).toDouble(), equals(4500.0));
      expect(p3['track_stock'], equals(1));

      final rm1 = (await db.query('raw_materials', where: 'id = ?', whereArgs: [directRmId])).first;
      expect((rm1['stock_quantity'] as num).toDouble(), equals(35.0));
      expect((rm1['cost_per_unit'] as num).toDouble(), equals(1100.0));

      final rm2 = (await db.query('raw_materials', where: 'id = ?', whereArgs: [namedRmId])).first;
      expect((rm2['stock_quantity'] as num).toDouble(), equals(18.0));
      expect((rm2['cost_per_unit'] as num).toDouble(), equals(1300.0));

      // Verify matched product_id and raw_material_id were saved on purchase_items
      final purchases = await repo.getAllPurchases();
      expect(purchases.length, equals(1));
      expect(purchases.first.items[2].productId, equals(namedProdId));
      expect(purchases.first.items[3].rawMaterialId, equals(directRmId));
      expect(purchases.first.items[4].rawMaterialId, equals(namedRmId));
    });

    test('does not change product or raw material stock when updateInventory is false', () async {
      final db = await DatabaseHelper.instance.database;
      final repo = PurchasesRepository();

      final supplierId = await db.insert('suppliers', {'name': 'مورد عام', 'balance': 0.0});
      final prodId = await db.insert('products', {
        'name': 'شاي',
        'buy_price': 1000.0,
        'price': 2000.0,
        'stock_quantity': 10.0,
        'track_stock': 0,
      });
      final rmId = await db.insert('raw_materials', {
        'name': 'حليب',
        'unit': 'لتر',
        'cost_per_unit': 1500.0,
        'stock_quantity': 4.0,
        'min_stock': 1.0,
      });

      final invoice = PurchaseInvoiceModel(
        supplierId: supplierId,
        supplierName: 'مورد عام',
        invoiceNumber: 'INV-2001',
        totalAmount: 5000.0,
        paidAmount: 5000.0,
        remainingAmount: 0.0,
        paymentStatus: 'PAID',
        createdAt: DateTime.now().toIso8601String(),
        items: [
          PurchaseItemModel(
            productId: prodId,
            itemName: 'شاي',
            unitPrice: 1200.0,
            quantity: 5.0,
            subtotal: 6000.0,
          ),
          PurchaseItemModel(
            rawMaterialId: rmId,
            itemName: 'حليب',
            unitPrice: 1600.0,
            quantity: 10.0,
            subtotal: 16000.0,
          ),
        ],
      );

      final success = await repo.createPurchaseInvoice(
        invoice: invoice,
        updateInventory: false,
      );
      expect(success, isTrue);

      final prod = (await db.query('products', where: 'id = ?', whereArgs: [prodId])).first;
      expect((prod['stock_quantity'] as num).toDouble(), equals(10.0));
      expect(prod['track_stock'], equals(0));

      final rm = (await db.query('raw_materials', where: 'id = ?', whereArgs: [rmId])).first;
      expect((rm['stock_quantity'] as num).toDouble(), equals(4.0));
    });
  });

  testWidgets('AddPurchaseDialog searches allProducts + rawMaterials and refreshes providers after save', (tester) async {
    tester.view.physicalSize = const Size(1400, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late int prodId;
    late int rmId;
    late int cat2;

    final settingsProvider = SettingsProvider();
    final purchasesProvider = PurchasesProvider();
    final productsProvider = ProductsProvider();
    final rawMaterialsProvider = RawMaterialsProvider();
    final shiftsProvider = ShiftsProvider();

    await tester.runAsync(() async {
      final db = await DatabaseHelper.instance.database;
      final cat1 = await db.insert('categories', {'name': 'مشروبات'});
      cat2 = await db.insert('categories', {'name': 'مأكولات'});

      await db.insert('suppliers', {
        'name': 'شركة الرافدين',
        'phone': '07800000000',
        'balance': 0.0,
      });

      prodId = await db.insert('products', {
        'category_id': cat1,
        'name': 'عصير برتقال',
        'barcode': '777888',
        'buy_price': 500.0,
        'price': 1000.0,
        'stock_quantity': 12.0,
        'track_stock': 0,
      });

      rmId = await db.insert('raw_materials', {
        'name': 'زعفران',
        'unit': 'غرام',
        'cost_per_unit': 2000.0,
        'stock_quantity': 50.0,
        'min_stock': 10.0,
      });

      await purchasesProvider.loadAllData();
      await productsProvider.loadProducts();
      await rawMaterialsProvider.loadRawMaterials();
    });

    // Simulate active category/search filter elsewhere in POS (e.g. cat2) so `productsProvider.products` is empty
    productsProvider.selectCategory(cat2);
    expect(productsProvider.products, isEmpty);
    expect(productsProvider.allProducts.length, equals(1));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settingsProvider),
          ChangeNotifierProvider.value(value: purchasesProvider),
          ChangeNotifierProvider.value(value: productsProvider),
          ChangeNotifierProvider.value(value: rawMaterialsProvider),
          ChangeNotifierProvider.value(value: shiftsProvider),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  showDialog(
                    context: ctx,
                    builder: (_) => const AddPurchaseDialog(),
                  );
                },
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();

    // 1. Select supplier from DropdownButtonFormField<SupplierModel>
    await tester.tap(find.byType(DropdownButtonFormField<SupplierModel>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('شركة الرافدين').last);
    await tester.pumpAndSettle();

    // 2. Quick-add product by barcode even though ProductsProvider.products filter excluded cat1!
    final quickSearchField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText?.contains('الباركود') == true,
    );
    await tester.enterText(quickSearchField, '777888');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Increment qty of product row from '1' to '8'
    await tester.enterText(find.widgetWithText(TextFormField, '1').first, '8');
    await tester.pumpAndSettle();

    // 3. Also open Search List and pick Raw Material 'زعفران'
    await tester.tap(find.textContaining('قائمة المواد'));
    await tester.pumpAndSettle();
    expect(find.text('زعفران'), findsOneWidget);
    await tester.tap(find.text('زعفران'));
    await tester.pumpAndSettle();

    // 4. Tap Save Invoice (DB transaction + provider reloads run via sqflite_common_ffi isolate)
    await tester.tap(find.text('حفظ وتسجيل الفاتورة'));
    for (int i = 0; i < 30; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.byType(AddPurchaseDialog).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.byType(AddPurchaseDialog), findsNothing);
    expect(purchasesProvider.purchases.length, equals(1));

    // 5. Verify in-memory providers were refreshed immediately!
    final updatedProd = productsProvider.allProducts.firstWhere((p) => p.id == prodId);
    expect(updatedProd.stockQuantity, equals(20.0)); // 12 + 8
    expect(updatedProd.trackStock, isTrue);

    final updatedRm = rawMaterialsProvider.rawMaterials.firstWhere((r) => r.id == rmId);
    expect(updatedRm.stockQuantity, equals(51.0)); // 50 + 1
  });
}
