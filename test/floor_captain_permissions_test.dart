import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:happy_day_pos/database/database_helper.dart';
import 'package:happy_day_pos/features/auth/auth_provider.dart';
import 'package:happy_day_pos/models/user.dart';
import 'package:happy_day_pos/services/local_server_service.dart';
import 'package:happy_day_pos/services/waiter_api_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('cashbox_floor_captain_test_');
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
            CREATE TABLE users(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              username TEXT NOT NULL UNIQUE,
              password TEXT NOT NULL,
              role TEXT DEFAULT 'كاشير',
              is_active INTEGER DEFAULT 1,
              created_at TEXT,
              permissions TEXT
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
            CREATE TABLE restaurant_floors(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              sort_order INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE settings(
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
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
            CREATE TABLE restaurant_tables(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              capacity INTEGER DEFAULT 4,
              status INTEGER DEFAULT 0,
              sort_order INTEGER DEFAULT 0,
              shape TEXT DEFAULT 'square'
            )
          ''');
          await db.insert('restaurant_tables', {'id': 1, 'name': 'طاولة 1'});
          await db.insert('restaurant_tables', {'id': 2, 'name': 'طاولة 2'});
          await db.insert('restaurant_tables', {'id': 3, 'name': 'طاولة 3'});
          await db.insert('users', {
            'username': 'admin',
            'password': '123',
            'role': 'مدير',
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

  group('UserModel floor captain and table permissions', () {
    test('identifies floor captain role and evaluates table access', () {
      const captain = UserModel(
        id: 2,
        username: 'captain1',
        password: '111',
        role: 'كابتن الصالة',
        allowedTableIds: [1, 3],
      );

      expect(captain.isFloorCaptain, isTrue);
      expect(captain.isManager, isFalse);
      expect(captain.canAccessTable(1), isTrue);
      expect(captain.canAccessTable(2), isFalse);
      expect(captain.canAccessTable(3), isTrue);
      expect(captain.canAccessTable(null), isFalse);

      final unrestricted = captain.copyWith(clearAllowedTables: true);
      expect(unrestricted.allowedTableIds, isNull);
      expect(unrestricted.canAccessTable(2), isTrue);
      expect(unrestricted.canAccessTable(null), isTrue);

      const manager = UserModel(
        id: 1,
        username: 'admin',
        password: '123',
        role: 'مدير',
        allowedTableIds: [1],
      );
      expect(manager.canAccessTable(99), isTrue);
    });

    test('serializes and deserializes allowed_table_ids cleanly', () {
      const user = UserModel(
        id: 5,
        username: 'captain_vip',
        password: '222',
        role: 'كابتن الصالة',
        allowedTableIds: [10, 20],
      );

      final map = user.toMap();
      expect(map['allowed_table_ids'], '[10,20]');

      final restored = UserModel.fromMap(map);
      expect(restored.role, 'كابتن الصالة');
      expect(restored.isFloorCaptain, isTrue);
      expect(restored.allowedTableIds, [10, 20]);
    });
  });

  group('AuthProvider floor captain persistence', () {
    test('adds floor captain with allowed tables and updates them in DB', () async {
      final auth = AuthProvider();
      await auth.loadUsers();
      final loggedIn = await auth.login('admin', '123');
      expect(loggedIn, isTrue);
      expect(auth.isManager, isTrue);

      final added = await auth.addUser(
        const UserModel(
          username: 'captain_ali',
          password: '555',
          role: 'كابتن الصالة',
          allowedTableIds: [1, 3],
        ),
      );
      expect(added, isTrue);

      final captain = auth.users.firstWhere((u) => u.username == 'captain_ali');
      expect(captain.isFloorCaptain, isTrue);
      expect(captain.allowedTableIds, [1, 3]);
      expect(captain.canAccessTable(1), isTrue);
      expect(captain.canAccessTable(2), isFalse);

      // Update to table 2 only
      final updatedSpecific = await auth.updateUserAllowedTables(captain.id!, [2]);
      expect(updatedSpecific, isTrue);

      final reloadedSpecific = auth.users.firstWhere((u) => u.id == captain.id);
      expect(reloadedSpecific.allowedTableIds, [2]);
      expect(reloadedSpecific.canAccessTable(1), isFalse);
      expect(reloadedSpecific.canAccessTable(2), isTrue);

      // Reset to all tables (null)
      final updatedAll = await auth.updateUserAllowedTables(captain.id!, null);
      expect(updatedAll, isTrue);

      final reloadedAll = auth.users.firstWhere((u) => u.id == captain.id);
      expect(reloadedAll.allowedTableIds, isNull);
      expect(reloadedAll.canAccessTable(1), isTrue);
      expect(reloadedAll.canAccessTable(99), isTrue);
    });
  });

  group('LocalServerService waiter table filtering', () {
    test('filters tables for Floor Captain both with user_id and via login IP session', () async {
      final auth = AuthProvider();
      await auth.loadUsers();
      await auth.login('admin', '123');
      await auth.addUser(
        const UserModel(
          username: 'waiter_limited',
          password: '777',
          role: 'كابتن الصالة',
          allowedTableIds: [1, 3],
        ),
      );
      final waiter = auth.users.firstWhere((u) => u.username == 'waiter_limited');

      final started = await LocalServerService.instance.startServer(port: 18981);
      expect(started, isTrue);

      await HttpOverrides.runWithHttpOverrides(() async {
        try {
          final client = WaiterApiClient(baseUrl: 'http://127.0.0.1:${LocalServerService.instance.port}');

          // 1. Login as limited waiter
          final loggedUser = await client.login('waiter_limited', '777');
          expect(loggedUser, isNotNull);
          expect(loggedUser!['allowed_table_ids'], [1, 3]);

          // 2. Older waiter APK calls GET /api/tables WITHOUT user_id -> IP session filters to [1, 3]
          final tablesWithoutParam = await client.getTables();
          expect(tablesWithoutParam.map((t) => t['id']).toList(), [1, 3]);

          // 3. Updated waiter client calls GET /api/tables?user_id=... -> filters to [1, 3]
          final tablesWithParam = await client.getTables(userId: waiter.id);
          expect(tablesWithParam.map((t) => t['id']).toList(), [1, 3]);

          // 4. Full sync endpoint also respects user permissions
          final httpClient = HttpClient();
          final syncReq = await httpClient.getUrl(
            Uri.parse('http://127.0.0.1:${LocalServerService.instance.port}/api/sync/full'),
          );
          final syncResp = await syncReq.close();
          final syncBody = jsonDecode(await utf8.decoder.bind(syncResp).join()) as Map<String, dynamic>;
          final syncTables = (syncBody['data'] as Map<String, dynamic>)['tables'] as List;
          expect(syncTables.map((t) => (t as Map)['id']).toList(), [1, 3]);

          // 5. Manager login sees all tables [1, 2, 3]
          final loggedAdmin = await client.login('admin', '123');
          expect(loggedAdmin, isNotNull);
          final adminTables = await client.getTables();
          expect(adminTables.map((t) => t['id']).toList(), [1, 2, 3]);
          httpClient.close(force: true);
        } finally {
          await LocalServerService.instance.stopServer();
        }
      }, _RealHttpOverrides());
    });
  });
}

class _RealHttpOverrides extends HttpOverrides {}
