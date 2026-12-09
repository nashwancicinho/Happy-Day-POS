import 'package:flutter/material.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/top_notification.dart';
import '../../core/services/sound_service.dart';
import '../../database/database_helper.dart';
import 'settings_repository.dart';

class SettingsProvider extends ChangeNotifier {
  final SettingsRepository _repository = SettingsRepository();

  Map<String, String> _settings = {};
  bool _isLoading = false;

  Map<String, String> get settings => _settings;
  bool get isLoading => _isLoading;

  String get storeName => _settings['store_name'] ?? 'HAPPY DAY POS';
  String get storePhone => _settings['store_phone'] ?? '';
  String get storeAddress => _settings['store_address'] ?? '';
  double get taxRate => double.tryParse(_settings['tax_rate'] ?? '0.0') ?? 0.0;
  String get currencySymbol => _settings['currency_symbol'] ?? 'د.ع';
  double get usdExchangeRate {
    final val = double.tryParse(_settings['usd_exchange_rate'] ?? '1500') ?? 1500.0;
    return val > 0 ? val : 1500.0;
  }

  Future<void> setUsdExchangeRate(double rate) async {
    if (rate <= 0) return;
    final formatted = rate == rate.roundToDouble() ? rate.toStringAsFixed(0) : rate.toString();
    await updateSetting('usd_exchange_rate', formatted);
  }
  String get receiptHeader => _settings['receipt_header'] ?? 'أهلاً وسهلاً بكم';
  String get receiptFooter => _settings['receipt_footer'] ?? 'شكراً لزيارتكم';
  String get cashierPrinter => _settings['cashier_printer'] ?? 'طابعة الكاشير الرئيسية (POS-80)';
  String get kitchenPrinter => _settings['kitchen_printer'] ?? 'طابعة المطبخ الحرارية (KOT-Kitchen)';
  String get reportsPrinter => _settings['reports_printer'] ?? 'طابعة النظام الافتراضية (Default Printer)';
  String get barcodePrinter => _settings['barcode_printer'] ?? 'طابعة ملصقات الباركود (Barcode Printer)';
  String get storeLogoPath => _settings['store_logo_path'] ?? '';
  String get themeColorHex => _settings['primary_color'] ?? '#FF9800';
  String get backupFolderPath => _settings['backup_folder_path'] ?? '';
  String get autoBackupFrequency => _settings['auto_backup_frequency'] ?? 'DAILY';
  String get lastAutoBackupDate => _settings['last_auto_backup_date'] ?? '';
  String get appLanguage => _settings['app_language'] ?? 'ar';
  bool get isEnglish => appLanguage == 'en';
  TextDirection get textDirection => isEnglish ? TextDirection.ltr : TextDirection.rtl;
  Locale get locale => Locale(appLanguage);
  bool get showTopNotifications => (_settings['show_top_notifications'] ?? 'false') == 'true';
  double get screenScale => double.tryParse(_settings['app_screen_scale'] ?? '1.0') ?? 1.0;
  bool get autoOpenCashDrawer => (_settings['auto_open_cash_drawer'] ?? 'true') == 'true';
  bool get showSoldItemsInDayClosing => (_settings['show_sold_items_in_day_closing'] ?? 'false') == 'true';
  bool get isSoundEnabled => (_settings['sound_enabled'] ?? 'true') == 'true';
  bool get isDarkMode => (_settings['dark_mode'] ?? 'false') == 'true';
  bool get showPriceOnTable => (_settings['show_price_on_table'] ?? 'true') == 'true';
  String get homeScreenMode => _settings['home_screen_mode'] ?? 'both';

  Future<void> setHomeScreenMode(String mode) async {
    await updateSetting('home_screen_mode', mode);
  }

  Future<void> setDarkMode(bool value) async {
    AppColors.isDark = value;
    await updateSetting('dark_mode', value.toString());
  }

  Future<void> setShowPriceOnTable(bool value) async {
    await updateSetting('show_price_on_table', value.toString());
  }

  Future<void> setSoundEnabled(bool value) async {
    SoundService.instance.isEnabled = value;
    await updateSetting('sound_enabled', value.toString());
    if (value) {
      SoundService.instance.playBeep();
    }
  }

  Future<void> setShowTopNotifications(bool value) async {
    TopNotification.enabled = value;
    await updateSetting('show_top_notifications', value.toString());
  }

  Future<void> setShowSoldItemsInDayClosing(bool value) async {
    await updateSetting('show_sold_items_in_day_closing', value.toString());
  }

  Future<void> setScreenScale(double value) async {
    await updateSetting('app_screen_scale', value.toString());
  }

  double get tablesCardSize => double.tryParse(_settings['tables_card_size'] ?? '135.0') ?? 135.0;

  Future<void> setTablesCardSize(double value) async {
    await updateSetting('tables_card_size', value.toStringAsFixed(1));
  }

  double get cashierItemSize => double.tryParse(_settings['cashier_item_size'] ?? '98.0') ?? 98.0;

  Future<void> setCashierItemSize(double value) async {
    await updateSetting('cashier_item_size', value.toStringAsFixed(1));
  }

  // Cashier Screen Custom Sorting & Ordering
  List<String> getCashierMainOrder() {
    final raw = _settings['cashier_main_order'] ?? '';
    if (raw.isEmpty) return [];
    return raw.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  }

  Future<void> saveCashierMainOrder(List<String> order) async {
    await updateSetting('cashier_main_order', order.join(','));
  }

  List<int> getCategoryProductsOrder(int categoryId) {
    final raw = _settings['cashier_cat_order_$categoryId'] ?? '';
    if (raw.isEmpty) return [];
    return raw
        .split(',')
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .toList();
  }

  Future<void> saveCategoryProductsOrder(int categoryId, List<int> order) async {
    await updateSetting('cashier_cat_order_$categoryId', order.join(','));
  }

  Future<void> resetCashierMainOrder() async {
    await updateSetting('cashier_main_order', '');
  }

  Future<void> resetCategoryProductsOrder(int categoryId) async {
    await updateSetting('cashier_cat_order_$categoryId', '');
  }

  Color get primaryColor {
    final hex = themeColorHex.replaceAll('#', '');
    final val = int.tryParse(hex, radix: 16);
    if (val != null) {
      final col = Color(0xFF000000 | val);
      AppColors.primary = col;
      return col;
    }
    AppColors.primary = const Color(0xFFFF9800);
    return const Color(0xFFFF9800);
  }

  Future<void> loadSettings() async {
    _isLoading = true;
    notifyListeners();

    _settings = await _repository.getAllSettings();
    AppColors.isDark = isDarkMode;
    AppColors.primary = primaryColor;
    TopNotification.enabled = showTopNotifications;
    SoundService.instance.isEnabled = isSoundEnabled;
    _isLoading = false;
    notifyListeners();
  }

  Future<void> updateSetting(String key, String value) async {
    _settings[key] = value;
    await _repository.saveSetting(key, value);
    notifyListeners();
  }

  Future<void> updateAllSettings(Map<String, String> newSettings) async {
    _settings.addAll(newSettings);
    await _repository.saveAllSettings(newSettings);
    notifyListeners();
  }

  static const Map<String, bool> defaultCashierPermissions = {
    'perm_cashier_access_day_closing': true,
    'perm_cashier_access_debts': true,
    'perm_cashier_access_reports': false,
    'perm_cashier_access_products': false,
    'perm_cashier_access_categories': false,
    'perm_cashier_access_inventory': false,
    'perm_cashier_access_purchases': false,
    'perm_cashier_access_settings': false,
    'perm_cashier_allow_discount': true,
    'perm_cashier_allow_price_change': false,
    'perm_cashier_allow_delete_item': true,
    'perm_cashier_allow_cancel_order': true,
    'perm_cashier_allow_debt_sale': true,
    'perm_cashier_allow_settle_debt': false,
    'perm_cashier_allow_cash_trans': false,
    'perm_cashier_view_profit_reports': false,
  };

  bool getCashierPermission(String key, {bool? defaultVal}) {
    final fallback = defaultVal ?? defaultCashierPermissions[key] ?? true;
    final valStr = _settings[key];
    if (valStr == null) return fallback;
    return valStr.toLowerCase() == 'true' || valStr == '1';
  }

  Future<void> setCashierPermission(String key, bool value) async {
    await updateSetting(key, value.toString());
  }

  Future<void> setAllCashierPermissions(bool value) async {
    final Map<String, String> newMap = {};
    for (final k in defaultCashierPermissions.keys) {
      newMap[k] = value.toString();
    }
    await updateAllSettings(newMap);
  }

  Future<void> resetCashierPermissionsToDefault() async {
    final Map<String, String> newMap = {};
    for (final entry in defaultCashierPermissions.entries) {
      newMap[entry.key] = entry.value.toString();
    }
    await updateAllSettings(newMap);
  }

  Future<bool> performAutoBackup({bool isClosingDay = false}) async {
    try {
      final freq = autoBackupFrequency;
      if (freq == 'OFF') return false;

      String targetPath = backupFolderPath.trim();

      if (targetPath.isEmpty) {
        final appDocDir = await getApplicationDocumentsDirectory();
        targetPath = join(appDocDir.path, 'HappyDayPOS_Backups');
      }

      final backupFile = await DatabaseHelper.instance.backupDatabase(targetPath);
      await updateSetting('last_auto_backup_date', DateTime.now().toIso8601String());
      debugPrint('Auto backup executed successfully to: ${backupFile.path}');
      return true;
    } catch (e) {
      debugPrint('Auto backup failed: $e');
      return false;
    }
  }
}

