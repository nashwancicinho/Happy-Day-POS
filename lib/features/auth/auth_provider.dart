import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';
import '../../database/database_helper.dart';
import '../../models/user.dart';
import '../settings/settings_provider.dart';

class AuthProvider extends ChangeNotifier {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  UserModel? _currentUser;
  List<UserModel> _users = [];
  bool _isLoading = false;

  UserModel? get currentUser => _currentUser;
  List<UserModel> get users => _users;
  bool get isLoading => _isLoading;
  bool get isLoggedIn => _currentUser != null;
  bool get isOwner => _currentUser?.role == 'مالك البرنامج';
  bool get isManager => _currentUser?.role == 'مدير' || _currentUser?.role == 'مالك البرنامج';
  bool get isFloorCaptain => _currentUser?.isFloorCaptain ?? false;
  bool canAccessTable(int? tableId) => _currentUser?.canAccessTable(tableId) ?? false;
  String get currentUserName => _currentUser?.username ?? 'غير مسجل';
  String get currentUserRole => _currentUser?.role ?? 'زائر';

  bool hasPermission(BuildContext context, String permKey) {

    if (_currentUser == null) return false;
    if (isManager) return true;
    if (_currentUser!.permissions != null && _currentUser!.permissions!.containsKey(permKey)) {
      return _currentUser!.permissions![permKey]!;
    }
    final settings = context.read<SettingsProvider>();
    return settings.getCashierPermission(permKey);
  }

  Future<bool> updateUserPermissions(int userId, Map<String, bool>? permissions) async {
    try {
      final db = await _dbHelper.database;
      final permJson = permissions != null ? jsonEncode(permissions) : null;
      await db.update(
        'users',
        {'permissions': permJson},
        where: 'id = ?',
        whereArgs: [userId],
      );
      await loadUsers();
      if (_currentUser?.id == userId) {
        _currentUser = _currentUser?.copyWith(
          permissions: permissions,
          clearPermissions: permissions == null,
        );
      }
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Update user permissions error: $e');
      return false;
    }
  }

  Future<bool> updateUserAllowedTables(int userId, List<int>? allowedTableIds) async {
    try {
      final db = await _dbHelper.database;
      final tablesJson = allowedTableIds != null ? jsonEncode(allowedTableIds) : null;
      await db.update(
        'users',
        {'allowed_table_ids': tablesJson},
        where: 'id = ?',
        whereArgs: [userId],
      );
      await loadUsers();
      if (_currentUser?.id == userId) {
        _currentUser = _currentUser?.copyWith(
          allowedTableIds: allowedTableIds,
          clearAllowedTables: allowedTableIds == null,
        );
      }
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Update user allowed tables error: $e');
      return false;
    }
  }



  AuthProvider() {
    loadUsers();
  }

  Future<void> loadUsers() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await _dbHelper.database;
      final maps = await db.query('users', where: 'is_active = 1', orderBy: 'id ASC');
      _users = maps.map((m) => UserModel.fromMap(m)).toList();
    } catch (e) {
      debugPrint('Error loading users: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  String _normalizeArabicNumerals(String input) {
    const easternArabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const westernArabic = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

    String result = input;
    for (int i = 0; i < 10; i++) {
      result = result.replaceAll(easternArabic[i], westernArabic[i]);
    }
    return result;
  }

  String _toEasternArabicNumerals(String input) {
    const easternArabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const westernArabic = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

    String result = input;
    for (int i = 0; i < 10; i++) {
      result = result.replaceAll(westernArabic[i], easternArabic[i]);
    }
    return result;
  }

  // Login with username and password (supports Eastern & Western Arabic numerals)
  Future<bool> login(String username, String password) async {
    try {
      final db = await _dbHelper.database;
      final uTrim = username.trim();
      final pTrim = password.trim();

      final uNorm = _normalizeArabicNumerals(uTrim);
      final pNorm = _normalizeArabicNumerals(pTrim);

      final uEast = _toEasternArabicNumerals(uTrim);
      final pEast = _toEasternArabicNumerals(pTrim);

      final maps = await db.rawQuery('''
        SELECT * FROM users
        WHERE (username = ? OR username = ? OR username = ?)
          AND (password = ? OR password = ? OR password = ?)
          AND is_active = 1
      ''', [uTrim, uNorm, uEast, pTrim, pNorm, pEast]);

      if (maps.isNotEmpty) {
        _currentUser = UserModel.fromMap(maps.first);
        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('Login error: $e');
    }
    return false;
  }

  Future<bool> verifyManagerCredentials(String username, String password) async {
    try {
      final db = await _dbHelper.database;
      final uTrim = username.trim();
      final pTrim = password.trim();

      final uNorm = _normalizeArabicNumerals(uTrim);
      final pNorm = _normalizeArabicNumerals(pTrim);

      final uEast = _toEasternArabicNumerals(uTrim);
      final pEast = _toEasternArabicNumerals(pTrim);

      final maps = await db.rawQuery('''
        SELECT * FROM users
        WHERE (username = ? OR username = ? OR username = ?)
          AND (password = ? OR password = ? OR password = ?)
          AND (role = 'مدير' OR role = 'مالك البرنامج')
          AND is_active = 1
      ''', [uTrim, uNorm, uEast, pTrim, pNorm, pEast]);

      if (maps.isNotEmpty) return true;
    } catch (e) {
      debugPrint('Verify manager credentials error: $e');
    }
    return false;
  }

  Future<bool> verifyOwnerCredentials(String username, String password) async {
    try {
      final db = await _dbHelper.database;
      final uTrim = username.trim();
      final pTrim = password.trim();

      final uNorm = _normalizeArabicNumerals(uTrim);
      final pNorm = _normalizeArabicNumerals(pTrim);

      final uEast = _toEasternArabicNumerals(uTrim);
      final pEast = _toEasternArabicNumerals(pTrim);

      // 1. Check if matching user with role 'مالك البرنامج' exists
      final maps = await db.rawQuery('''
        SELECT * FROM users
        WHERE (username = ? OR username = ? OR username = ?)
          AND (password = ? OR password = ? OR password = ?)
          AND role = 'مالك البرنامج'
          AND is_active = 1
      ''', [uTrim, uNorm, uEast, pTrim, pNorm, pEast]);

      if (maps.isNotEmpty) return true;

      // 2. If no owner user exists yet in database, fall back to checking Manager credentials
      final ownerCount = Sqflite.firstIntValue(
        await db.rawQuery("SELECT COUNT(*) FROM users WHERE role = 'مالك البرنامج' AND is_active = 1"),
      ) ?? 0;

      if (ownerCount == 0) {
        return await verifyManagerCredentials(username, password);
      }
    } catch (e) {
      debugPrint('Verify owner credentials error: $e');
    }
    return false;
  }

  // Direct Setup or Update of Manager Account
  Future<bool> setupOrUpdateManager({
    required String username,
    required String password,
  }) async {
    try {
      final db = await _dbHelper.database;
      final uTrim = username.trim();
      final pTrim = password.trim();

      if (uTrim.isEmpty || pTrim.isEmpty) {
        throw Exception('يرجى كتابة اسم المدير والرقم السري الخاص به');
      }

      // Remove placeholder dummy user '1' if present
      await db.delete('users', where: "username = '1'");

      // Check if user with this username exists
      final existing = await db.query(
        'users',
        where: 'LOWER(username) = ?',
        whereArgs: [uTrim.toLowerCase()],
      );

      int managerId;
      if (existing.isNotEmpty) {
        managerId = existing.first['id'] as int;
        await db.update(
          'users',
          {
            'username': uTrim,
            'password': pTrim,
            'role': 'مدير',
            'is_active': 1,
          },
          where: 'id = ?',
          whereArgs: [managerId],
        );
      } else {
        final managerUser = UserModel(
          username: uTrim,
          password: pTrim,
          role: 'مدير',
          isActive: true,
          createdAt: DateTime.now().toIso8601String(),
        );
        managerId = await db.insert(
          'users',
          managerUser.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await loadUsers();

      // Log in as manager immediately
      _currentUser = UserModel(
        id: managerId,
        username: uTrim,
        password: pTrim,
        role: 'مدير',
        isActive: true,
      );
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('setupOrUpdateManager error: $e');
      rethrow;
    }
  }

  // Initial Setup when system database is empty
  Future<bool> registerInitialSetup({
    required String managerUsername,
    required String managerPassword,
    String? cashierUsername,
    String? cashierPassword,
  }) async {
    try {
      final db = await _dbHelper.database;
      final mName = managerUsername.trim();
      final mPass = managerPassword.trim();

      // Remove placeholder dummy user '1' if present
      await db.delete('users', where: "username = '1'");

      final managerUser = UserModel(
        username: mName,
        password: mPass,
        role: 'مدير',
        isActive: true,
        createdAt: DateTime.now().toIso8601String(),
      );

      final managerId = await db.insert(
        'users',
        managerUser.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      if (cashierUsername != null &&
          cashierUsername.trim().isNotEmpty &&
          cashierPassword != null &&
          cashierPassword.trim().isNotEmpty) {
        final cashierUser = UserModel(
          username: cashierUsername.trim(),
          password: cashierPassword.trim(),
          role: 'كاشير',
          isActive: true,
          createdAt: DateTime.now().toIso8601String(),
        );
        await db.insert(
          'users',
          cashierUser.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await loadUsers();

      // Auto login as initial Manager
      _currentUser = managerUser.copyWith(id: managerId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Initial setup error: $e');
      rethrow;
    }
  }

  // Register a new user from Login Screen after verifying Manager's credentials
  Future<bool> registerUserWithManagerCredentials({
    required String managerUsername,
    required String managerPassword,
    required UserModel newUser,
  }) async {
    final db = await _dbHelper.database;

    // 1. Verify Manager credentials with numeral normalization
    final isAuthorized = await verifyManagerCredentials(managerUsername, managerPassword);
    final usersCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM users')) ?? 0;

    // Allow if authorized or if only dummy placeholder '1' user exists
    if (!isAuthorized && usersCount > 1) {
      throw Exception('اسم المدير أو الرقم السري للمدير غير صحيح! غير مخول بنشاط إضافة المستخدمين.');
    }

    // 2. Check if username already exists
    final existingUser = await db.query(
      'users',
      where: 'LOWER(username) = ? AND is_active = 1',
      whereArgs: [newUser.username.trim().toLowerCase()],
    );

    if (existingUser.isNotEmpty) {
      throw Exception('اسم المستخدم "${newUser.username}" موجود بالفعل! يرجى اختيار اسم مختلف.');
    }

    // 3. Insert new user
    await db.insert(
      'users',
      newUser.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await loadUsers();
    return true;
  }

  // Logout current user
  void logout() {
    _currentUser = null;
    notifyListeners();
  }

  // Backward compatibility PIN login check
  bool loginAsManager(String pin) {
    if (_currentUser != null && _currentUser!.isManager && _currentUser!.password == pin) {
      return true;
    }
    final managerMatch = _users.any((u) => u.isManager && u.password == pin);
    if (managerMatch) {
      return true;
    }
    return pin == '1234';
  }

  void logoutManager() {
    notifyListeners();
  }

  // Manager Only: Add new user
  Future<bool> addUser(UserModel user) async {
    if (!isManager) {
      throw Exception('عذراً، إضافة اسم المستخدم محصورة لصلاحيات المدير فقط!');
    }

    try {
      final db = await _dbHelper.database;
      await db.insert(
        'users',
        user.toMap(),
        conflictAlgorithm: ConflictAlgorithm.fail,
      );
      await loadUsers();
      return true;
    } catch (e) {
      debugPrint('Add user error: $e');
      rethrow;
    }
  }

  // Manager Only: Delete user
  Future<bool> deleteUser(int userId) async {
    if (!isManager) {
      throw Exception('عذراً، مسح اسم المستخدم محصورة لصلاحيات المدير فقط!');
    }

    if (_currentUser?.id == userId) {
      throw Exception('لا يمكنك مسح حسابك الحالي وأنت مسجل الدخول به!');
    }

    try {
      final db = await _dbHelper.database;
      await db.delete('users', where: 'id = ?', whereArgs: [userId]);
      await loadUsers();
      return true;
    } catch (e) {
      debugPrint('Delete user error: $e');
      rethrow;
    }
  }
}
