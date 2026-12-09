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
import 'package:happy_day_pos/features/purchases/widgets/supplier_payment_dialog.dart';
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

    tempDir = await Directory.systemTemp.createTemp('cashbox_usd_purchases_test_');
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
    await db.delete('supplier_payments');
    await db.delete('purchase_items');
    await db.delete('purchases');
    await db.delete('suppliers');
    await db.delete('products');
    await db.delete('raw_materials');
    await db.delete('cash_transactions');
    await db.delete('shifts');
    await db.delete('settings');
  });

  tearDownAll(() async {
    try {
      await DatabaseHelper.instance.deleteDatabaseFile();
    } catch (_) {}
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('USD purchases and supplier debt workflow', () {
    test('stores USD debt in balance_usd, deducts IQD from shift drawer, and converts inventory cost to IQD', () async {
      final db = await DatabaseHelper.instance.database;
      final repo = PurchasesRepository();

      final shiftId = await db.insert('shifts', {
        'user_name': 'Admin',
        'opened_at': DateTime.now().toIso8601String(),
        'opening_cash': 500000.0,
        'status': 'OPEN',
      });

      final supplierId = await db.insert('suppliers', {
        'name': 'شركة النخيل (دولار)',
        'balance': 0.0,
        'balance_usd': 0.0,
      });

      final prodId = await db.insert('products', {
        'name': 'بن برازيلي',
        'buy_price': 0.0,
        'price': 25000.0,
        'stock_quantity': 2.0,
        'track_stock': 0,
      });

      final rmId = await db.insert('raw_materials', {
        'name': 'هيل أخضر',
        'unit': 'كيلوغرام',
        'cost_per_unit': 0.0,
        'stock_quantity': 1.0,
      });

      // Exchange rate = 1500 IQD per 1 USD
      const exchangeRate = 1500.0;
      final invoice = PurchaseInvoiceModel(
        supplierId: supplierId,
        supplierName: 'شركة النخيل (دولار)',
        invoiceNumber: 'USD-001',
        totalAmount: 100.0, // $100
        paidAmount: 40.0,   // $40 paid -> should deduct 60,000 IQD
        remainingAmount: 60.0, // $60 debt -> kept in USD
        paymentStatus: 'PARTIAL',
        currency: 'USD',
        exchangeRate: exchangeRate,
        createdAt: DateTime.now().toIso8601String(),
        items: [
          PurchaseItemModel(
            productId: prodId,
            itemName: 'بن برازيلي',
            unitPrice: 10.0, // $10 -> 15,000 IQD in inventory buy_price
            quantity: 5.0,
            subtotal: 50.0,
          ),
          PurchaseItemModel(
            rawMaterialId: rmId,
            itemName: 'هيل أخضر',
            unitPrice: 25.0, // $25 -> 37,500 IQD in raw_materials cost_per_unit
            quantity: 2.0,
            subtotal: 50.0,
          ),
        ],
      );

      final created = await repo.createPurchaseInvoice(
        invoice: invoice,
        updateInventory: true,
      );
      expect(created, isTrue);

      // 1. Supplier owes $60 in USD (balance_usd), while IQD balance stays 0
      final suppRow = (await db.query('suppliers', where: 'id = ?', whereArgs: [supplierId])).first;
      expect((suppRow['balance'] as num).toDouble(), equals(0.0));
      expect((suppRow['balance_usd'] as num).toDouble(), equals(60.0));

      // 2. Inventory stock incremented & buy_price/cost_per_unit converted to IQD
      final prodRow = (await db.query('products', where: 'id = ?', whereArgs: [prodId])).first;
      expect((prodRow['stock_quantity'] as num).toDouble(), equals(7.0));
      expect((prodRow['buy_price'] as num).toDouble(), equals(15000.0));
      expect(prodRow['track_stock'], equals(1));

      final rmRow = (await db.query('raw_materials', where: 'id = ?', whereArgs: [rmId])).first;
      expect((rmRow['stock_quantity'] as num).toDouble(), equals(3.0));
      expect((rmRow['cost_per_unit'] as num).toDouble(), equals(37500.0));

      // 3. Cash drawer OUT is recorded in IQD (40 * 1500 = 60,000 IQD)
      final cashTxRows = await db.query('cash_transactions', where: 'shift_id = ?', whereArgs: [shiftId]);
      expect(cashTxRows.length, equals(1));
      expect(cashTxRows.first['type'], equals('OUT'));
      expect((cashTxRows.first['amount'] as num).toDouble(), equals(60000.0));

      // 4. Pay $60 USD supplier debt when Settings rate changes to 1520 IQD -> deducts 91,200 IQD
      final paid = await repo.paySupplierDebt(
        supplierId: supplierId,
        supplierName: 'شركة النخيل (دولار)',
        amount: 60.0,
        paymentMethod: 'CASH',
        currency: 'USD',
        exchangeRate: 1520.0,
        notes: 'تسديد كامل بالدولار',
      );
      expect(paid, isTrue);

      final suppAfterPay = (await db.query('suppliers', where: 'id = ?', whereArgs: [supplierId])).first;
      expect((suppAfterPay['balance_usd'] as num).toDouble(), equals(0.0));

      final cashAfterPay = await db.query('cash_transactions', where: 'shift_id = ?', whereArgs: [shiftId], orderBy: 'id ASC');
      expect(cashAfterPay.length, equals(2));
      expect((cashAfterPay[1]['amount'] as num).toDouble(), equals(91200.0));

      final paymentRecord = (await repo.getSupplierPayments(supplierId)).first;
      expect(paymentRecord['currency'], equals('USD'));
      expect((paymentRecord['amount'] as num).toDouble(), equals(60.0));
      expect((paymentRecord['exchange_rate'] as num).toDouble(), equals(1520.0));
      expect((paymentRecord['iqd_amount'] as num).toDouble(), equals(91200.0));

      // 5. Verify IQD conversion helper on loaded PurchaseInvoiceModel
      final loaded = (await repo.getAllPurchases()).first;
      expect(loaded.currency, equals('USD'));
      expect(loaded.exchangeRate, equals(1500.0));
      expect(loaded.totalAmount, equals(100.0));
      expect(loaded.totalAmountIqd, equals(150000.0));
      expect(loaded.paidAmountIqd, equals(60000.0));
    });

    testWidgets('AddPurchaseDialog USD mode uses settings exchange rate, updates inventory cost, USD supplier debt, and IQD cash out', (tester) async {
      tester.view.physicalSize = const Size(1400, 950);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late int supplierId;
      late int prodId;
      late int shiftId;

      final settingsProvider = SettingsProvider();
      final purchasesProvider = PurchasesProvider();
      final productsProvider = ProductsProvider();
      final rawMaterialsProvider = RawMaterialsProvider();
      final shiftsProvider = ShiftsProvider();

      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        await db.insert('settings', {'key': 'currency_symbol', 'value': 'د.ع'});
        await db.insert('settings', {'key': 'usd_exchange_rate', 'value': '1500'});

        shiftId = await db.insert('shifts', {
          'user_name': 'Cashier',
          'opened_at': DateTime.now().toIso8601String(),
          'opening_cash': 1000000.0,
          'status': 'OPEN',
        });

        supplierId = await db.insert('suppliers', {
          'name': 'مورد الدولار',
          'balance': 0.0,
          'balance_usd': 0.0,
        });

        prodId = await db.insert('products', {
          'name': 'شاشات كمبيوتر',
          'barcode': '999000',
          'buy_price': 0.0,
          'price': 200000.0,
          'stock_quantity': 0.0,
          'track_stock': 1,
        });

        await settingsProvider.loadSettings();
        await purchasesProvider.loadAllData();
        await productsProvider.loadProducts();
        await rawMaterialsProvider.loadRawMaterials();
        await shiftsProvider.loadCurrentShift();
      });

      expect(settingsProvider.usdExchangeRate, equals(1500.0));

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
                  onPressed: () => showDialog(
                    context: ctx,
                    builder: (_) => const AddPurchaseDialog(),
                  ),
                  child: const Text('Open Purchase'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Purchase'));
      await tester.pumpAndSettle();

      // Switch invoice currency to USD
      await tester.tap(find.textContaining('دولار أمريكي'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1\$ = 1500 د.ع'), findsOneWidget);

      // Select supplier
      await tester.tap(find.byType(DropdownButtonFormField<SupplierModel>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('مورد الدولار').last);
      await tester.pumpAndSettle();

      // Add product via quick barcode search
      final quickSearchField = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText?.contains('الباركود') == true,
      );
      await tester.enterText(quickSearchField, '999000');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // Set Buy Price = $100 and Qty = 2 (Total = $200)
      await tester.enterText(find.widgetWithText(TextFormField, '0').first, '100');
      await tester.enterText(find.widgetWithText(TextFormField, '1').first, '2');
      await tester.pumpAndSettle();

      // Select Partially Paid and pay $50 now -> $150 debt in USD & 75,000 IQD cash out
      final partialChip = find.textContaining('مدفوعة جزئياً');
      await tester.ensureVisible(partialChip);
      await tester.pumpAndSettle();
      await tester.tap(partialChip);
      await tester.pumpAndSettle();

      final partialPaidField = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText?.contains('المبلغ المدفوع حالياً') == true,
      );
      await tester.ensureVisible(partialPaidField);
      await tester.pumpAndSettle();
      await tester.enterText(partialPaidField, '50');
      await tester.pumpAndSettle();

      expect(find.text('يُخصم من الصندوق: 75000 د.ع'), findsOneWidget);

      // Save invoice
      final saveBtn = find.text('حفظ وتسجيل الفاتورة');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.byType(AddPurchaseDialog).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();

      expect(find.byType(AddPurchaseDialog), findsNothing);

      // Verify supplier USD debt & IQD product cost & IQD cash drawer transaction
      final updatedSupplier = purchasesProvider.suppliers.firstWhere((s) => s.id == supplierId);
      expect(updatedSupplier.balance, equals(0.0));
      expect(updatedSupplier.balanceUsd, equals(150.0));

      final updatedProd = productsProvider.allProducts.firstWhere((p) => p.id == prodId);
      expect(updatedProd.stockQuantity, equals(2.0));
      expect(updatedProd.buyPrice, equals(150000.0)); // $100 * 1500

      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        final cashOut = await db.query('cash_transactions', where: 'shift_id = ?', whereArgs: [shiftId]);
        expect(cashOut.length, equals(1));
        expect((cashOut.first['amount'] as num).toDouble(), equals(75000.0));
      });
    });

    testWidgets('SupplierPaymentDialog settles USD debt using settings exchange rate and deducts IQD', (tester) async {
      late int supplierId;
      late int shiftId;

      final settingsProvider = SettingsProvider();
      final purchasesProvider = PurchasesProvider();
      final shiftsProvider = ShiftsProvider();

      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        await db.insert('settings', {'key': 'currency_symbol', 'value': 'د.ع'});
        await db.insert('settings', {'key': 'usd_exchange_rate', 'value': '1550'});

        shiftId = await db.insert('shifts', {
          'user_name': 'Cashier',
          'opened_at': DateTime.now().toIso8601String(),
          'opening_cash': 1000000.0,
          'status': 'OPEN',
        });

        supplierId = await db.insert('suppliers', {
          'name': 'شركة استيراد',
          'balance': 0.0,
          'balance_usd': 100.0,
        });

        await settingsProvider.loadSettings();
        await purchasesProvider.loadAllData();
        await shiftsProvider.loadCurrentShift();
      });

      final supplier = purchasesProvider.suppliers.firstWhere((s) => s.id == supplierId);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settingsProvider),
            ChangeNotifierProvider.value(value: purchasesProvider),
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
                  onPressed: () => showDialog(
                    context: ctx,
                    builder: (_) => SupplierPaymentDialog(supplier: supplier),
                  ),
                  child: const Text('Pay Supplier'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pay Supplier'));
      await tester.pumpAndSettle();

      expect(find.text('100 \$'), findsOneWidget);
      expect(find.textContaining('155000 د.ع'), findsOneWidget);

      await tester.tap(find.text('تأكيد التسديد وصرف المبلغ'));
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.byType(SupplierPaymentDialog).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();

      expect(find.byType(SupplierPaymentDialog), findsNothing);
      final afterSupplier = purchasesProvider.suppliers.firstWhere((s) => s.id == supplierId);
      expect(afterSupplier.balanceUsd, equals(0.0));

      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        final cashOut = await db.query('cash_transactions', where: 'shift_id = ?', whereArgs: [shiftId]);
        expect(cashOut.length, equals(1));
        expect((cashOut.first['amount'] as num).toDouble(), equals(155000.0));
      });
    });
  });
}
