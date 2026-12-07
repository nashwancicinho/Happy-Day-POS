import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:happy_day_pos/database/database_helper.dart';
import 'package:happy_day_pos/features/auth/auth_provider.dart';
import 'package:happy_day_pos/features/categories/categories_provider.dart';
import 'package:happy_day_pos/features/management/management_hub_screen.dart';
import 'package:happy_day_pos/features/orders/orders_provider.dart';
import 'package:happy_day_pos/features/payroll/payroll_provider.dart';
import 'package:happy_day_pos/features/products/products_provider.dart';
import 'package:happy_day_pos/features/purchases/purchases_provider.dart';
import 'package:happy_day_pos/features/raw_materials/raw_materials_provider.dart';
import 'package:happy_day_pos/features/reports/reports_screen.dart';
import 'package:happy_day_pos/features/settings/settings_provider.dart';
import 'package:happy_day_pos/features/tables/tables_provider.dart';
import 'package:happy_day_pos/features/treasury/treasury_provider.dart';
import 'package:happy_day_pos/models/user.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('cashbox_reports_access_test_');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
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

    final appDir = Directory(p.join(tempDir.path, 'HappyDayPOS'));
    await appDir.create(recursive: true);
    final dbPath = p.join(appDir.path, 'restaurant_pos.db');
    final seedDb = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 7,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE users(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              username TEXT NOT NULL UNIQUE,
              password TEXT NOT NULL,
              role TEXT DEFAULT 'كاشير',
              is_active INTEGER DEFAULT 1,
              created_at TEXT,
              permissions TEXT,
              allowed_table_ids TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE settings(
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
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
              cashier_name TEXT,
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
            CREATE TABLE deleted_cart_items(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              order_id INTEGER,
              table_id INTEGER,
              table_name TEXT,
              product_id INTEGER,
              product_name TEXT NOT NULL,
              quantity REAL NOT NULL,
              price REAL NOT NULL,
              total_amount REAL NOT NULL,
              deleted_by TEXT,
              created_at TEXT NOT NULL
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
              price REAL NOT NULL,
              is_available INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE daily_treasury(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              date TEXT NOT NULL UNIQUE,
              opening_balance REAL DEFAULT 0,
              daily_sales REAL DEFAULT 0,
              daily_expense REAL DEFAULT 0,
              closing_balance REAL DEFAULT 0,
              notes TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE treasury_transactions(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              type TEXT NOT NULL,
              amount REAL NOT NULL,
              reason TEXT NOT NULL,
              notes TEXT,
              created_by TEXT,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE employees(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              role TEXT DEFAULT 'موظف',
              phone TEXT,
              base_salary REAL DEFAULT 0,
              is_daily INTEGER DEFAULT 0,
              daily_wage REAL DEFAULT 0,
              is_active INTEGER DEFAULT 1,
              created_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE salary_payments(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              employee_id INTEGER NOT NULL,
              payment_type TEXT NOT NULL,
              amount REAL NOT NULL,
              net_salary REAL DEFAULT 0,
              payment_date TEXT NOT NULL,
              notes TEXT,
              paid_by TEXT,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE shifts(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id INTEGER,
              opening_balance REAL DEFAULT 0,
              closing_balance REAL DEFAULT 0,
              status TEXT DEFAULT 'OPEN',
              opened_at TEXT,
              closed_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE day_closings(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              closing_date TEXT NOT NULL,
              closed_at TEXT NOT NULL,
              closed_by TEXT
            )
          ''');
          await db.insert('users', {
            'username': 'cashier_test',
            'password': '123',
            'role': 'كاشير',
            'is_active': 1,
          });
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

  Widget wrapWithProviders(
    Widget child, {
    required AuthProvider authProvider,
    required SettingsProvider settingsProvider,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
        ChangeNotifierProvider(create: (_) => CategoriesProvider()),
        ChangeNotifierProvider(create: (_) => ProductsProvider()),
        ChangeNotifierProvider(create: (_) => RawMaterialsProvider()),
        ChangeNotifierProvider(create: (_) => PurchasesProvider()),
        ChangeNotifierProvider(create: (_) => OrdersProvider()),
        ChangeNotifierProvider(create: (_) => TreasuryProvider()),
        ChangeNotifierProvider(create: (_) => PayrollProvider()),
        ChangeNotifierProvider(create: (_) => TablesProvider()),
      ],
      child: MaterialApp(home: child),
    );
  }

  testWidgets(
    'Cashier with perm_cashier_access_reports enabled can navigate to and open ReportsScreen',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late AuthProvider authProvider;
      late SettingsProvider settingsProvider;

      await tester.runAsync(() async {
        authProvider = AuthProvider();
        await authProvider.loadUsers();
        final loggedIn = await authProvider.login('cashier_test', '123');
        expect(loggedIn, isTrue);
        expect(authProvider.isManager, isFalse);

        settingsProvider = SettingsProvider();
        await settingsProvider.loadSettings();
        await settingsProvider.updateSetting('is_sound_enabled', 'false');
        await settingsProvider.setCashierPermission('perm_cashier_access_reports', true);
        await settingsProvider.setCashierPermission('perm_cashier_view_profit_reports', false);
      });

      int? navigatedIndex;
      await tester.pumpWidget(
        wrapWithProviders(
          ManagementHubScreen(
            onNavigate: (idx) {
              navigatedIndex = idx;
            },
          ),
          authProvider: authProvider,
          settingsProvider: settingsProvider,
        ),
      );
      await tester.pump();

      // ManagementHubScreen should navigate directly to index 11 without ManagerAuthDialog
      await tester.tap(find.text('التقارير'));
      await tester.pump();
      expect(find.text('إذن المدير مطلوب 🔒'), findsNothing);
      expect(navigatedIndex, equals(11));

      // ReportsScreen should open the report configuration form, not Access Denied
      await tester.pumpWidget(
        wrapWithProviders(
          const ReportsScreen(),
          authProvider: authProvider,
          settingsProvider: settingsProvider,
        ),
      );
      await tester.pump();

      expect(find.text('قسم غير متاح للكاشير'), findsNothing);
      expect(find.text('تحديد وتخصيص إعدادات التقرير المطلوب'), findsOneWidget);
      expect(find.text('👤 تقرير مبيعات الكاشير والمستخدمين'), findsOneWidget);
      expect(
        find.text('📈 تقرير أرباح وخسائر المتجر الشامل (المبيعات والمخزن والرواتب والمصاريف) (للمدير)'),
        findsOneWidget,
      );

      // Verify cashier report chip is selected by default when profit reports are disabled
      final cashierChip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('👤 تقرير مبيعات الكاشير والمستخدمين'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(cashierChip.selected, isTrue);

      final profitChip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('📈 تقرير أرباح وخسائر المتجر الشامل (المبيعات والمخزن والرواتب والمصاريف) (للمدير)'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(profitChip.selected, isFalse);
    },
  );

  testWidgets(
    'Cashier with perm_cashier_view_profit_reports enabled unlocks profit report types and reset clears overrides',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late AuthProvider authProvider;
      late SettingsProvider settingsProvider;
      late int userId;

      await tester.runAsync(() async {
        authProvider = AuthProvider();
        await authProvider.loadUsers();
        await authProvider.login('cashier_test', '123');
        userId = authProvider.currentUser!.id!;

        settingsProvider = SettingsProvider();
        await settingsProvider.loadSettings();
        await settingsProvider.updateSetting('is_sound_enabled', 'false');
        await settingsProvider.setCashierPermission('perm_cashier_access_reports', false);

        await authProvider.updateUserPermissions(userId, {
          'perm_cashier_access_reports': true,
          'perm_cashier_view_profit_reports': true,
        });
      });

      await tester.pumpWidget(
        wrapWithProviders(
          const ReportsScreen(),
          authProvider: authProvider,
          settingsProvider: settingsProvider,
        ),
      );
      await tester.pump();

      expect(
        find.text('📈 تقرير أرباح وخسائر المتجر الشامل (المبيعات والمخزن والرواتب والمصاريف)'),
        findsOneWidget,
      );

      // Clearing per-user permissions sets _currentUser.permissions back to null
      await tester.runAsync(() async {
        await authProvider.updateUserPermissions(userId, null);
      });
      expect(authProvider.currentUser!.permissions, isNull);
    },
  );

  test('UserModel copyWith clearPermissions resets permissions to null', () {
    const user = UserModel(
      id: 1,
      username: 'cashier',
      password: '123',
      permissions: {'perm_cashier_access_reports': true},
    );
    final cleared = user.copyWith(clearPermissions: true);
    expect(cleared.permissions, isNull);
  });
}
