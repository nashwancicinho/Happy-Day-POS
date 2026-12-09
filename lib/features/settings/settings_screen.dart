import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/services/license_service.dart';
import '../../core/services/print_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/top_notification.dart';
import '../../core/widgets/update_dialog.dart';
import '../../database/database_helper.dart';
import '../../services/update_service.dart';
import '../auth/auth_provider.dart';
import '../auth/login_screen.dart';
import '../categories/categories_provider.dart';
import '../customers/customers_provider.dart';
import '../license/license_activation_screen.dart';
import '../orders/orders_provider.dart';
import '../payroll/payroll_provider.dart';
import '../products/products_provider.dart';
import '../purchases/purchases_provider.dart';
import '../raw_materials/raw_materials_provider.dart';
import '../shifts/shifts_provider.dart';
import '../tables/tables_provider.dart';
import '../treasury/treasury_provider.dart';
import 'settings_provider.dart';


enum _ResetActionType {
  productsAndCategories,
  accounts,
  inventory,
  factoryReset,
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _nameController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _headerController;
  late TextEditingController _footerController;
  late TextEditingController _cashierPrinterController;
  late TextEditingController _kitchenPrinterController;
  late TextEditingController _reportsPrinterController;
  late TextEditingController _barcodePrinterController;
  late TextEditingController _logoPathController;
  late TextEditingController _backupFolderController;
  late TextEditingController _usdExchangeRateController;
  String _selectedLogoIcon = 'storefront';
  String _selectedCurrency = 'د.ع';
  String _selectedHomeScreenMode = 'both';
  int _selectedTab = 0;

  List<Printer> _systemPrinters = [];
  bool _isLoadingPrinters = false;
  bool _isCheckingUpdate = false;
  String _currentAppVersion = '1.0.0';
  LicenseInfo? _licenseInfo;
  bool _isLoadingLicense = false;

  final List<Map<String, dynamic>> _logoPresets = [
    {'name': 'storefront', 'label': 'محل / متجر', 'labelEn': 'Store / Shop', 'icon': Icons.storefront_rounded},
    {'name': 'restaurant', 'label': 'مطعم شائعات', 'labelEn': 'Restaurant', 'icon': Icons.restaurant},
    {'name': 'fastfood', 'label': 'وجبات سريعة', 'labelEn': 'Fast Food', 'icon': Icons.fastfood},
    {'name': 'local_cafe', 'label': 'كافيه / قهوة', 'labelEn': 'Cafe / Coffee', 'icon': Icons.local_cafe},
    {'name': 'cake', 'label': 'حلويات / كيك', 'labelEn': 'Sweets & Bakery', 'icon': Icons.cake},
    {'name': 'dinner_dining', 'label': 'عشاء فاخر', 'labelEn': 'Fine Dining', 'icon': Icons.dinner_dining},
  ];

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _nameController = TextEditingController(text: settings.storeName);
    _addressController = TextEditingController(text: settings.storeAddress);
    _phoneController = TextEditingController(text: settings.storePhone);
    _headerController = TextEditingController(text: settings.receiptHeader);
    _footerController = TextEditingController(text: settings.receiptFooter);
    _cashierPrinterController = TextEditingController(text: settings.cashierPrinter);
    _kitchenPrinterController = TextEditingController(text: settings.kitchenPrinter);
    _reportsPrinterController = TextEditingController(text: settings.reportsPrinter);
    _barcodePrinterController = TextEditingController(text: settings.barcodePrinter);
    _logoPathController = TextEditingController(text: settings.storeLogoPath);
    _backupFolderController = TextEditingController(text: settings.backupFolderPath);
    _usdExchangeRateController = TextEditingController(
      text: settings.usdExchangeRate == settings.usdExchangeRate.roundToDouble()
          ? settings.usdExchangeRate.toStringAsFixed(0)
          : settings.usdExchangeRate.toString(),
    );
    _selectedLogoIcon = settings.settings['store_logo_icon'] ?? 'storefront';
    _selectedCurrency = settings.currencySymbol;
    _selectedHomeScreenMode = settings.homeScreenMode;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSystemPrinters();
      _loadCurrentVersion();
      _loadLicenseInfo();
    });
  }

  Future<void> _loadLicenseInfo() async {
    setState(() => _isLoadingLicense = true);
    final info = await LicenseService.instance.initAndGetLicenseInfo();
    if (mounted) {
      setState(() {
        _licenseInfo = info;
        _isLoadingLicense = false;
      });
    }
  }

  void _openPhoneCall(String phone) {
    try {
      Process.run('open', ['tel:$phone']);
    } catch (_) {}
  }

  void _openWhatsApp(String phone) {
    try {
      final clean = phone.replaceAll('+', '').replaceAll(' ', '');
      Process.run('open', ['https://wa.me/$clean']);
    } catch (_) {}
  }

  Future<void> _loadCurrentVersion() async {
    final ver = await UpdateService.getCurrentVersion();
    if (mounted) {
      setState(() {
        _currentAppVersion = ver;
      });
    }
  }

  Future<void> _checkForUpdatesManually() async {
    final isEng = context.read<SettingsProvider>().isEnglish;
    setState(() {
      _isCheckingUpdate = true;
    });
    try {
      final updateInfo = await UpdateService.checkForUpdates();
      if (!mounted) return;
      setState(() {
        _isCheckingUpdate = false;
      });

      if (updateInfo.hasUpdate) {
        UpdateDialog.show(context, updateInfo);
      } else {
        TopNotification.show(
          context,
          message: isEng
              ? 'You are running the latest version (v${updateInfo.currentVersion})'
              : 'أنت تستخدم أحدث إصدار من البرنامج (v${updateInfo.currentVersion})',
          type: TopNotificationType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCheckingUpdate = false;
        });
        TopNotification.show(
          context,
          message: isEng ? 'Failed to check for updates' : 'فشل الفحص عن التحديثات',
          type: TopNotificationType.error,
        );
      }
    }
  }

  Future<void> _loadSystemPrinters() async {
    if (!mounted) return;
    setState(() {
      _isLoadingPrinters = true;
    });
    try {
      final printers = await PrintService.getSystemPrinters();
      debugPrint('System printers loaded: ${printers.length}');
      if (mounted) {
        setState(() {
          _systemPrinters = printers;
          _isLoadingPrinters = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading printers: $e');
      if (mounted) {
        setState(() {
          _systemPrinters = [];
          _isLoadingPrinters = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _headerController.dispose();
    _footerController.dispose();
    _cashierPrinterController.dispose();
    _kitchenPrinterController.dispose();
    _reportsPrinterController.dispose();
    _barcodePrinterController.dispose();
    _logoPathController.dispose();
    _backupFolderController.dispose();
    _usdExchangeRateController.dispose();
    super.dispose();
  }

  void _saveSettings() async {
    final settingsProvider = context.read<SettingsProvider>();
    final parsedRate = double.tryParse(_usdExchangeRateController.text.trim());
    final validRate = (parsedRate != null && parsedRate > 0) ? parsedRate : settingsProvider.usdExchangeRate;
    final rateStr = validRate == validRate.roundToDouble() ? validRate.toStringAsFixed(0) : validRate.toString();

    try {
      await settingsProvider.updateAllSettings({
        'store_name': _nameController.text.trim(),
        'store_address': _addressController.text.trim(),
        'store_phone': _phoneController.text.trim(),
        'currency_symbol': _selectedCurrency,
        'usd_exchange_rate': rateStr,
        'home_screen_mode': _selectedHomeScreenMode,
        'receipt_header': _headerController.text.trim(),
        'receipt_footer': _footerController.text.trim(),
        'store_logo_icon': _selectedLogoIcon,
        'store_logo_path': _logoPathController.text.trim(),
        'cashier_printer': _cashierPrinterController.text.trim(),
        'kitchen_printer': _kitchenPrinterController.text.trim(),
        'reports_printer': _reportsPrinterController.text.trim(),
        'barcode_printer': _barcodePrinterController.text.trim(),
        'backup_folder_path': _backupFolderController.text.trim(),
      });

      await settingsProvider.loadSettings();

      if (mounted) {
        TopNotification.showSuccess(
          context,
          'تم حفظ وتثبيت إعدادات المطعم والشعار والطابعات في قاعدة البيانات بنجاح! 🎉',
        );
      }
    } catch (e) {
      debugPrint('Error saving settings: $e');
      if (mounted) {
        TopNotification.showWarning(context, 'حدث خطأ أثناء حفظ الإعدادات: $e');
      }
    }
  }

  Future<void> _pickLogoImage() async {
    try {
      final XFile? file = await openFile(
        acceptedTypeGroups: const <XTypeGroup>[
          XTypeGroup(
            label: 'إستعراض ملفات الصور',
            extensions: <String>['jpg', 'png', 'jpeg', 'webp', 'JPG', 'PNG', 'JPEG'],
          ),
        ],
      );
      if (file != null) {
        final bytes = await file.readAsBytes();
        final dbPath = await DatabaseHelper.getAppDatabaseDirectory();
        final ext = p.extension(file.path).isEmpty ? '.png' : p.extension(file.path);
        final localLogoFile = File(p.join(dbPath, 'app_store_logo$ext'));
        await localLogoFile.writeAsBytes(bytes);

        setState(() {
          _logoPathController.text = localLogoFile.path;
        });
        if (mounted) {
          TopNotification.showSuccess(context, '🖼️ تم اختيار وصرف صورة اللوجو وحفظها في مجلد التطبيق الدائم بنجاح!');
        }
        _saveSettings();
      }
    } catch (e) {
      debugPrint('Error picking logo image: $e');
      if (mounted) {
        TopNotification.showWarning(context, 'يرجى لصق مسار الصورة المباشر في الحقل أدناه.');
      }
    }
  }

  void _confirmResetAction(_ResetActionType actionType) {
    final isEng = context.read<SettingsProvider>().isEnglish;
    final isDark = context.read<SettingsProvider>().isDarkMode;
    final managerNameController = TextEditingController();
    final managerPassController = TextEditingController();

    late final String dialogTitle;
    late final String warningText;
    late final String confirmButtonLabel;
    late final String successMessage;
    late final IconData headerIcon;
    late final IconData buttonIcon;
    late final Color accentColor;

    switch (actionType) {
      case _ResetActionType.productsAndCategories:
        dialogTitle = isEng
            ? 'Confirm Clear Products & Categories'
            : 'تأكيد مسح الأصناف والتصنيفات فقط';
        warningText = isEng
            ? '⚠️ Warning: This will permanently delete all products, categories, and product recipes. Accounts, expenses, revenues, inventory raw materials, users, and settings will remain intact.'
            : '⚠️ تحذير: هذه العملية ستؤدي لحذف كافة الأصناف (المنتجات) والتصنيفات والوصفات فقط. ستبقى الحسابات والمصاريف والواردات والمستخدمين والإعدادات كما هي.';
        confirmButtonLabel = isEng ? 'Clear Products & Categories' : 'تأكيد مسح الأصناف والتصنيفات';
        successMessage = isEng
            ? '✅ All products and categories have been cleared successfully.'
            : '✅ تم مسح جميع الأصناف والتصنيفات بنجاح.';
        headerIcon = Icons.category_rounded;
        buttonIcon = Icons.delete_sweep_rounded;
        accentColor = Colors.deepOrange;
        break;
      case _ResetActionType.accounts:
        dialogTitle = isEng
            ? 'Confirm Clear All Accounts'
            : 'تأكيد مسح جميع الحسابات (المصاريف والواردات)';
        warningText = isEng
            ? '⚠️ Warning: This will permanently delete all invoices, sales, revenues, other expenses, daily treasury closings, treasury transactions, purchases, shifts, salary payments, and employee advances, and reset customer/supplier balances to 0. Products, categories, inventory, and settings will remain intact.'
            : '⚠️ تحذير: هذه العملية ستؤدي لحذف جميع الفواتير والمبيعات والواردات والمصاريف وحركات وإغلاقات الخزينة والمشتريات والرواتب والسلف والورديات، وتصفير أرصدة الديون والموردين. ستبقى الأصناف والتصنيفات والمخزن والإعدادات كما هي.';
        confirmButtonLabel = isEng ? 'Clear All Accounts' : 'تأكيد مسح جميع الحسابات';
        successMessage = isEng
            ? '✅ All accounts (expenses, revenues, and financial records) have been cleared successfully.'
            : '✅ تم مسح جميع الحسابات والمصاريف والواردات بنجاح.';
        headerIcon = Icons.account_balance_wallet_rounded;
        buttonIcon = Icons.cleaning_services_rounded;
        accentColor = Colors.purple;
        break;
      case _ResetActionType.inventory:
        dialogTitle = isEng
            ? 'Confirm Zero Out Inventory'
            : 'تأكيد تصفير المخزن';
        warningText = isEng
            ? '⚠️ Warning: This will reset stock quantities for all products and raw materials to 0. No products, categories, or financial records will be deleted.'
            : '⚠️ تحذير: هذه العملية ستؤدي لتصفير كميات المخزون لجميع الأصناف والمواد الخام لتصبح (0)، دون حذف أي أصناف أو تصنيفات أو حسابات.';
        confirmButtonLabel = isEng ? 'Zero Inventory Stock' : 'تأكيد تصفير المخزن';
        successMessage = isEng
            ? '✅ Inventory stock quantities have been reset to zero successfully.'
            : '✅ تم تصفير كميات المخزن بنجاح.';
        headerIcon = Icons.warehouse_rounded;
        buttonIcon = Icons.exposure_zero_rounded;
        accentColor = Colors.blue.shade700;
        break;
      case _ResetActionType.factoryReset:
        dialogTitle = isEng
            ? 'Confirm Factory Reset (Erase All Data)'
            : 'تأكيد مسح جميع المحتويات وإعادة تعيين المصنع';
        warningText = isEng
            ? '⚠️ Warning: This will permanently delete all products, categories, accounts, inventory, invoices, tables, users, and settings, and restore the system to its fresh installation state!'
            : '⚠️ تحذير: هذه العملية ستؤدي لحذف كافة محتويات النظام (الأصناف، التصنيفات، الحسابات، المخزن، الفواتير، الطاولات، والمستخدمين) وإعادة النظام لحالته الأولى عند التثبيت!';
        confirmButtonLabel = isEng ? 'Erase All & Factory Reset' : 'مسح جميع المحتويات وإعادة المصنع';
        successMessage = isEng
            ? '🗑️ All contents erased & factory reset completed! Please set up the new manager credentials.'
            : '🗑️ تم مسح جميع المحتويات وإعادة ضبط المصنع بنجاح! يرجى إدخال اسم ورمز المدير الجديد.';
        headerIcon = Icons.warning_amber_rounded;
        buttonIcon = Icons.delete_forever;
        accentColor = Colors.red;
        break;
    }

    bool isProcessing = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(headerIcon, color: accentColor, size: 30),
              const SizedBox(width: 10),
              Expanded(child: Text(dialogTitle)),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.18 : 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accentColor.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    warningText,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : accentColor,
                      fontWeight: FontWeight.bold,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isEng
                      ? 'Please enter Manager username and PIN to authorize:'
                      : 'يرجى إدخال اسم المدير وكلمة المرور للتحقق والصلاحية:',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: managerNameController,
                  enabled: !isProcessing,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Manager Username *' : 'اسم المدير *',
                    prefixIcon: const Icon(Icons.person),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: managerPassController,
                  enabled: !isProcessing,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Manager PIN *' : 'الرقم السري للمدير *',
                    prefixIcon: const Icon(Icons.lock),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isProcessing ? null : () => Navigator.pop(ctx),
              child: Text(isEng ? 'Cancel' : 'إلغاء (عدم المسح)'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: accentColor),
              onPressed: isProcessing
                  ? null
                  : () async {
                      final managerUser = managerNameController.text.trim();
                      final managerPass = managerPassController.text.trim();

                      if (managerUser.isEmpty || managerPass.isEmpty) {
                        TopNotification.showWarning(
                          ctx,
                          isEng
                              ? 'Please enter manager username and PIN first'
                              : 'يرجى إدخال اسم المدير والرقم السري أولاً',
                        );
                        return;
                      }

                      final authProvider = context.read<AuthProvider>();
                      final settingsProvider = context.read<SettingsProvider>();
                      final productsProvider = context.read<ProductsProvider>();
                      final categoriesProvider = context.read<CategoriesProvider>();
                      final tablesProvider = context.read<TablesProvider>();
                      final ordersProvider = context.read<OrdersProvider>();
                      final treasuryProvider = context.read<TreasuryProvider>();
                      final shiftsProvider = context.read<ShiftsProvider>();
                      final payrollProvider = context.read<PayrollProvider>();
                      final purchasesProvider = context.read<PurchasesProvider>();
                      final customersProvider = context.read<CustomersProvider>();
                      final rawMaterialsProvider = context.read<RawMaterialsProvider>();

                      setDialogState(() => isProcessing = true);

                      try {
                        final isValid = await authProvider.verifyManagerCredentials(managerUser, managerPass);

                        if (!isValid) {
                          setDialogState(() => isProcessing = false);
                          if (ctx.mounted) {
                            TopNotification.showError(
                              ctx,
                              isEng
                                  ? 'Invalid manager credentials! Access denied.'
                                  : 'بيانات اعتماد المدير غير صحيحة! لا تملك الصلاحية.',
                            );
                          }
                          return;
                        }

                        switch (actionType) {
                          case _ResetActionType.productsAndCategories:
                            await DatabaseHelper.instance.clearProductsAndCategories();
                            await productsProvider.loadProducts();
                            await categoriesProvider.loadCategories();
                            await settingsProvider.loadSettings();
                            break;

                          case _ResetActionType.accounts:
                            await DatabaseHelper.instance.clearAllAccounts();
                            await ordersProvider.loadOrders();
                            await treasuryProvider.loadTreasuryRecords();
                            await treasuryProvider.loadOtherExpenses();
                            await treasuryProvider.loadActiveTransactions();
                            await treasuryProvider.loadActiveOtherExpenses();
                            await shiftsProvider.loadCurrentShift();
                            await purchasesProvider.loadAllData();
                            await payrollProvider.loadPayrollData();
                            await customersProvider.loadCustomers();
                            await tablesProvider.loadTables();
                            break;

                          case _ResetActionType.inventory:
                            await DatabaseHelper.instance.resetInventoryStock();
                            await productsProvider.loadProducts();
                            await rawMaterialsProvider.loadRawMaterials();
                            break;

                          case _ResetActionType.factoryReset:
                            await DatabaseHelper.instance.resetAllData();
                            await authProvider.loadUsers();
                            await settingsProvider.loadSettings();
                            await productsProvider.loadProducts();
                            await categoriesProvider.loadCategories();
                            await tablesProvider.loadTables();
                            await ordersProvider.loadOrders();
                            await treasuryProvider.loadTreasuryRecords();
                            await treasuryProvider.loadOtherExpenses();
                            await treasuryProvider.loadActiveTransactions();
                            await treasuryProvider.loadActiveOtherExpenses();
                            await shiftsProvider.loadCurrentShift();
                            await payrollProvider.loadPayrollData();
                            await purchasesProvider.loadAllData();
                            await customersProvider.loadCustomers();
                            await rawMaterialsProvider.loadRawMaterials();
                            break;
                        }

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }

                        if (actionType == _ResetActionType.factoryReset) {
                          authProvider.logout();
                          if (mounted) {
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                              (route) => false,
                            );
                            TopNotification.showSuccess(context, successMessage);
                          }
                        } else if (mounted) {
                          TopNotification.showSuccess(context, successMessage);
                        }
                      } catch (e) {
                        setDialogState(() => isProcessing = false);
                        if (ctx.mounted) {
                          TopNotification.showError(
                            ctx,
                            isEng ? 'Operation failed: $e' : 'حدث خطأ أثناء تنفيذ العملية: $e',
                          );
                        }
                      }
                    },
              icon: isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(buttonIcon, color: Colors.white),
              label: Text(
                confirmButtonLabel,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    ).then((_) {
      managerNameController.dispose();
      managerPassController.dispose();
    });
  }

  void _showPrinterSelectionDialog(TextEditingController controller, String title) {
    final isEng = context.read<SettingsProvider>().isEnglish;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.print_rounded, color: Colors.teal),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.teal),
                tooltip: isEng ? 'Refresh printers' : 'تحديث الطابعات',
                onPressed: () async {
                  await _loadSystemPrinters();
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) _showPrinterSelectionDialog(controller, title);
                },
              ),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.star_rounded, color: Colors.amber),
                    title: Text(
                      isEng ? 'System Default Printer' : 'طابعة النظام الافتراضية (Default Printer)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onTap: () {
                      controller.text = isEng ? 'System Default Printer' : 'طابعة النظام الافتراضية (Default Printer)';
                      Navigator.pop(ctx);
                    },
                  ),
                  const Divider(),
                  if (_systemPrinters.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        isEng ? 'No mapped printers detected. You can type the printer name directly.' : 'لم يتم الكشف عن طابعات معرفة حالياً في الكمبيوتر. يمكنك كتابة الاسم المباشر للحقل.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    ..._systemPrinters.map((p) {
                      return ListTile(
                        leading: Icon(p.isDefault ? Icons.star_rounded : Icons.print_rounded, color: p.isDefault ? Colors.amber : Colors.teal),
                        title: Text(p.name + (p.isDefault ? (isEng ? ' (Default ⭐)' : ' (الافتراضية ⭐)') : '')),
                        subtitle: p.url != p.name ? Text(p.url, style: const TextStyle(fontSize: 11)) : null,
                        onTap: () {
                          controller.text = p.name;
                          Navigator.pop(ctx);
                        },
                      );
                    }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isEng ? 'Close' : 'إغلاق'),
            ),
          ],
        );
      },
    );
  }

  bool _isLoadedFromProvider = false;
  String? _lastLang;

  void _syncControllers(SettingsProvider settings) {
    final isEng = settings.isEnglish;

    String formatPrinterName(String val) {
      if (val == 'طابعة النظام الافتراضية (Default Printer)' || val == 'System Default Printer' || val.trim().isEmpty) {
        return isEng ? 'System Default Printer' : 'طابعة النظام الافتراضية (Default Printer)';
      }
      if (val == 'طابعة ملصقات الباركود (Barcode Printer)' || val == 'Barcode Label Printer') {
        return isEng ? 'Barcode Label Printer' : 'طابعة ملصقات الباركود (Barcode Printer)';
      }
      return val;
    }

    if ((!_isLoadedFromProvider || _lastLang != settings.appLanguage) && settings.settings.isNotEmpty) {
      _lastLang = settings.appLanguage;
      _nameController.text = settings.storeName;
      _addressController.text = settings.storeAddress;
      _phoneController.text = settings.storePhone;
      _headerController.text = settings.receiptHeader;
      _footerController.text = settings.receiptFooter;
      _cashierPrinterController.text = formatPrinterName(settings.cashierPrinter);
      _kitchenPrinterController.text = formatPrinterName(settings.kitchenPrinter);
      _reportsPrinterController.text = formatPrinterName(settings.reportsPrinter);
      _barcodePrinterController.text = formatPrinterName(settings.barcodePrinter);
      _logoPathController.text = settings.storeLogoPath;
      _backupFolderController.text = settings.backupFolderPath;
      _usdExchangeRateController.text = settings.usdExchangeRate == settings.usdExchangeRate.roundToDouble()
          ? settings.usdExchangeRate.toStringAsFixed(0)
          : settings.usdExchangeRate.toString();
      _selectedLogoIcon = settings.settings['store_logo_icon'] ?? 'storefront';
      _selectedCurrency = settings.currencySymbol;
      _selectedHomeScreenMode = settings.homeScreenMode;
      _isLoadedFromProvider = true;
    }
  }

  final List<Map<String, dynamic>> _colorThemes = [
    // 1. البرتقاليات والذهبيات (Oranges & Golds)
    {'name': 'البرتقالي الدافئ', 'nameEn': 'Warm Orange 🍊', 'hex': '#FF9800', 'color': const Color(0xFFFF9800)},
    {'name': 'البرتقالي الناري', 'nameEn': 'Flame Orange 🔥', 'hex': '#F4511E', 'color': const Color(0xFFF4511E)},
    {'name': 'المرجاني الجريء', 'nameEn': 'Coral Sunset 🪸', 'hex': '#FF5722', 'color': const Color(0xFFFF5722)},
    {'name': 'الذهبي العنبري', 'nameEn': 'Golden Amber 🍯', 'hex': '#FFA000', 'color': const Color(0xFFFFA000)},
    {'name': 'الأصفر الخردلي', 'nameEn': 'Mustard Gold 🌟', 'hex': '#FBC02D', 'color': const Color(0xFFFBC02D)},

    // 2. الأزرق والتركواز (Blues & Teals)
    {'name': 'الأزرق الملكي', 'nameEn': 'Royal Blue 💙', 'hex': '#1E88E5', 'color': const Color(0xFF1E88E5)},
    {'name': 'الكحلي العميق (Navy)', 'nameEn': 'Deep Navy ⚓', 'hex': '#0D47A1', 'color': const Color(0xFF0D47A1)},
    {'name': 'أزرق السافاير الفخم', 'nameEn': 'Sapphire Blue 💎', 'hex': '#1565C0', 'color': const Color(0xFF1565C0)},
    {'name': 'الأزرق السماوي (Cyan)', 'nameEn': 'Sky Cyan 🩵', 'hex': '#00ACC1', 'color': const Color(0xFF00ACC1)},
    {'name': 'الأخضر الفيروزي (Teal)', 'nameEn': 'Ocean Teal 🌊', 'hex': '#00897B', 'color': const Color(0xFF00897B)},
    {'name': 'الأزرق البترولي', 'nameEn': 'Petroleum Blue 🛢️', 'hex': '#006064', 'color': const Color(0xFF006064)},

    // 3. النيلي والبنفسجي (Indigos & Purples)
    {'name': 'النيلي العصري (Indigo)', 'nameEn': 'Modern Indigo 🔷', 'hex': '#3F51B5', 'color': const Color(0xFF3F51B5)},
    {'name': 'البنفسجي الفاخر', 'nameEn': 'Luxury Purple 💜', 'hex': '#8E24AA', 'color': const Color(0xFF8E24AA)},
    {'name': 'البنفسجي الليلي', 'nameEn': 'Deep Violet 🔮', 'hex': '#512DA8', 'color': const Color(0xFF512DA8)},
    {'name': 'البرقوقي الملكي (Plum)', 'nameEn': 'Royal Plum 🍇', 'hex': '#4A148C', 'color': const Color(0xFF4A148C)},

    // 4. الورديات والأحمر (Pinks & Reds)
    {'name': 'الوردي الفاخر (Magenta)', 'nameEn': 'Luxury Magenta 💖', 'hex': '#C2185B', 'color': const Color(0xFFC2185B)},
    {'name': 'الوردي الزهري الجذاب', 'nameEn': 'Vibrant Rose 🌸', 'hex': '#E91E63', 'color': const Color(0xFFE91E63)},
    {'name': 'الأحمر الياقوتي', 'nameEn': 'Ruby Red ❤️', 'hex': '#D32F2F', 'color': const Color(0xFFD32F2F)},
    {'name': 'الأحمر القرمزي', 'nameEn': 'Crimson Red 🌹', 'hex': '#C62828', 'color': const Color(0xFFC62828)},
    {'name': 'الأحمر الكرزي (Bordeaux)', 'nameEn': 'Dark Bordeaux 🍷', 'hex': '#880E4F', 'color': const Color(0xFF880E4F)},
    {'name': 'العنابي الكلاسيكي (Maroon)', 'nameEn': 'Classic Maroon 🥀', 'hex': '#B71C1C', 'color': const Color(0xFFB71C1C)},

    // 5. الأخضر والطبيعة (Greens & Nature)
    {'name': 'الأخضر الزمردي', 'nameEn': 'Emerald Green 💚', 'hex': '#2E7D32', 'color': const Color(0xFF2E7D32)},
    {'name': 'أخضر الغابات العميق', 'nameEn': 'Forest Green 🌲', 'hex': '#1B5E20', 'color': const Color(0xFF1B5E20)},
    {'name': 'الأخضر النعناعي (Mint)', 'nameEn': 'Cool Mint 🍃', 'hex': '#009688', 'color': const Color(0xFF009688)},
    {'name': 'الليموني المنعش (Lime)', 'nameEn': 'Fresh Lime 🍋', 'hex': '#689F38', 'color': const Color(0xFF689F38)},
    {'name': 'أخضر الزيتون الطبيعي', 'nameEn': 'Olive Green 🫒', 'hex': '#558B2F', 'color': const Color(0xFF558B2F)},

    // 6. الترابيات والداكن الفخم (Earth & Dark Elegance)
    {'name': 'بني القهوة الفاخر (Mocha)', 'nameEn': 'Rich Mocha ☕', 'hex': '#6D4C41', 'color': const Color(0xFF6D4C41)},
    {'name': 'البني البرونزي (Bronze)', 'nameEn': 'Classic Bronze 🥉', 'hex': '#795548', 'color': const Color(0xFF795548)},
    {'name': 'الرمادي الصخري (Slate)', 'nameEn': 'Slate Grey 🩶', 'hex': '#455A64', 'color': const Color(0xFF455A64)},
    {'name': 'الرمادي الداكن الساطع', 'nameEn': 'Dark Charcoal 🖤', 'hex': '#37474F', 'color': const Color(0xFF37474F)},
    {'name': 'الأسود الفخم الملكي', 'nameEn': 'Midnight Luxury 🎩', 'hex': '#212121', 'color': const Color(0xFF212121)},
  ];

  Future<void> _pickBackupFolder() async {
    try {
      final String? directoryPath = await getDirectoryPath();
      if (!mounted) return;
      if (directoryPath != null && directoryPath.isNotEmpty) {
        setState(() {
          _backupFolderController.text = directoryPath;
        });
        await context.read<SettingsProvider>().updateSetting('backup_folder_path', directoryPath);
        if (mounted) {
          TopNotification.showSuccess(context, '📁 تم اختيار وتحديد مجلد النسخ الاحتياطي بنجاح!');
        }
      }
    } catch (e) {
      debugPrint('Error picking directory: $e');
      if (mounted) {
        TopNotification.showWarning(context, 'تعذر فتح حوار اختيار المجلد تلقائياً. يمكنك كتابة أو نسخ مسار المجلد المباشر.');
      }
    }
  }

  Future<void> _performBackup() async {
    final settings = context.read<SettingsProvider>();
    String targetPath = _backupFolderController.text.trim();

    try {
      if (targetPath.isEmpty) {
        final String? selectedDir = await getDirectoryPath();
        if (selectedDir != null && selectedDir.isNotEmpty) {
          targetPath = selectedDir;
          setState(() {
            _backupFolderController.text = selectedDir;
          });
          await settings.updateSetting('backup_folder_path', selectedDir);
        } else {
          targetPath = await DatabaseHelper.getAppDatabaseDirectory();
        }
      }

      if (!mounted) return;
      TopNotification.showInfo(context, '⌛ جاري إنشاء نسخة احتياطية من قاعدة البيانات...');
      final savedFile = await DatabaseHelper.instance.backupDatabase(targetPath);

      if (mounted) {
        TopNotification.showSuccess(
          context,
          '🎉 تم حفظ النسخة الاحتياطية بنجاح في:\n${savedFile.path}',
        );
      }
    } catch (e) {
      debugPrint('Error performing backup: $e');
      if (mounted) {
        TopNotification.showWarning(context, 'حدث خطأ أثناء عمل النسخة الاحتياطية: $e');
      }
    }
  }

  Future<void> _performRestore() async {
    try {
      final XFile? file = await openFile(
        acceptedTypeGroups: const <XTypeGroup>[
          XTypeGroup(
            label: 'ملفات قواعد البيانات (.db, .sqlite)',
            extensions: <String>['db', 'sqlite', 'bak', 'DB', 'SQLITE'],
          ),
        ],
      );

      if (file == null) return;

      if (!mounted) return;

      final bool? confirm = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
                SizedBox(width: 10),
                Text('تأكيد استعادة النسخة الاحتياطية'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تنبيه مهم: استعادة النسخة الاحتياطية ستؤدي إلى استبدال قاعدة البيانات الحالية بالبيانات الموجودة في الملف المختار.',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                ),
                const SizedBox(height: 12),
                Text('الملف المختار: ${file.path}', style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87)),
                const SizedBox(height: 12),
                const Text('هل أنت أخيرًا متأكد من استكمال عملية الاستعادة؟'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade800,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('نعم، استعادة الآن'),
              ),
            ],
          );
        },
      );

      if (confirm != true) return;
      if (!mounted) return;

      TopNotification.showInfo(context, '⌛ جاري استعادة قاعدة البيانات وتحديث النظام...');
      await DatabaseHelper.instance.restoreDatabase(file.path);

      if (!mounted) return;

      await context.read<SettingsProvider>().loadSettings();
      if (!mounted) return;
      await context.read<CategoriesProvider>().loadCategories();
      if (!mounted) return;
      await context.read<ProductsProvider>().loadProducts();
      if (!mounted) return;
      await context.read<OrdersProvider>().loadOrders();
      if (!mounted) return;
      await context.read<ShiftsProvider>().loadCurrentShift();
      if (!mounted) return;
      await context.read<CustomersProvider>().loadCustomers();
      if (!mounted) return;
      await context.read<PurchasesProvider>().loadAllData();
      if (!mounted) return;
      await context.read<TreasuryProvider>().loadTreasuryRecords();
      if (!mounted) return;
      await context.read<TablesProvider>().loadTables();

      if (mounted) {
        TopNotification.showSuccess(
          context,
          '🎉 تم استعادة كافة بيانات النظام والمنتجات والفواتير والإعدادات بنجاح!',
        );
      }
    } catch (e) {
      debugPrint('Error performing restore: $e');
      if (mounted) {
        TopNotification.showWarning(context, 'فشلت عملية الاستعادة: $e');
      }
    }
  }

  Widget _buildBackupRestoreSection(BuildContext context, SettingsProvider settingsProvider) {
    final isEng = settingsProvider.isEnglish;
    final isDark = settingsProvider.isDarkMode;

    return Card(
      color: isDark ? const Color(0xFF1F2937) : Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isDark ? Colors.teal.shade900 : Colors.teal.shade700,
                  child: const Icon(Icons.sd_storage_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(
                  isEng ? 'Database Backup & Restore 💾' : 'النسخ الاحتياطي واستعادة البيانات 💾',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            Divider(height: 28, color: isDark ? const Color(0xFF374151) : Colors.grey.shade300),
            Text(
              isEng
                  ? 'Create database backups of all products, sales, and accounts in a safe location, or restore previous backups:'
                  : 'قم بإنشاء نسخة احتياطية لقاعدة البيانات لحفظ جميع المنتجات والمبيعات والحسابات في مكان آمن، أو استرجع نسخة سابقة عند الحاجة:',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey.shade300 : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF132A2F) : Colors.teal.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isDark ? Colors.teal.shade700 : Colors.teal.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.autorenew_rounded, color: isDark ? const Color(0xFF2DD4BF) : Colors.teal),
                      const SizedBox(width: 8),
                      Text(
                        isEng ? 'Automatic Backup Schedule:' : 'جدولة النسخ الاحتياطي الأوتوماتيكي:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    dropdownColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    initialValue: ['DAILY', 'WEEKLY', 'MONTHLY', 'OFF'].contains(settingsProvider.autoBackupFrequency)
                        ? settingsProvider.autoBackupFrequency
                        : 'DAILY',
                    decoration: InputDecoration(
                      labelText: isEng ? 'Auto-Backup Frequency' : 'مدة / تكرار خزن النسخ الاحتياطية تلقائياً',
                      labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                      prefixIcon: Icon(Icons.timer_outlined, color: isDark ? const Color(0xFF2DD4BF) : Colors.teal),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'DAILY',
                        child: Text(
                          isEng ? '📅 Daily Automatically (On Shift / EOD Closing)' : '📅 يومياً أوتوماتيكياً (عند إغلاق اليوم / الشفت)',
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'WEEKLY',
                        child: Text(
                          isEng ? '🗓️ Weekly Automatically (Every Week)' : '🗓️ أسبوعياً أوتوماتيكياً (كل أسبوع)',
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'MONTHLY',
                        child: Text(
                          isEng ? '📆 Monthly Automatically (Every Month)' : '📆 شهرياً أوتوماتيكياً (كل شهر)',
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'OFF',
                        child: Text(
                          isEng ? '🚫 Manual Only (Disable Auto-Backup)' : '🚫 يدوي فقط (تعطيل النسخ الأوتوماتيكي)',
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        settingsProvider.updateSetting('auto_backup_frequency', val);
                        TopNotification.showSuccess(
                          context,
                          isEng ? 'Auto backup frequency saved successfully!' : 'تم حفظ مدة النسخ الاحتياطي التلقائي بنجاح!',
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    settingsProvider.autoBackupFrequency == 'OFF'
                        ? (isEng ? 'Auto-backup is currently disabled. You can create manual backups anytime.' : 'النسخ الأوتوماتيكي معطل حالياً. يمكنك إنشاء نسخة احتياطية يدوياً في أي وقت.')
                        : (isEng ? 'Backup files will be saved automatically to target folder on EOD day closing.' : 'سيتم حفظ ملف النسخة الاحتياطية أوتوماتيكياً بالمجلد المختار عند إغلاق اليوم.'),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.teal.shade200 : Colors.teal.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _backupFolderController,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: isEng ? 'Default Backup Folder Path' : 'مجلد حفظ النسخ الاحتياطية (Default Backup Folder)',
                      labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                      hintText: '/Users/.../Backups or C:\\Backups',
                      hintStyle: TextStyle(color: isDark ? Colors.grey.shade500 : null),
                      prefixIcon: Icon(Icons.folder_special, color: isDark ? const Color(0xFF2DD4BF) : Colors.teal),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      helperText: isEng ? 'Choose custom storage directory on your PC for automatic database backups' : 'يمكنك اختيار مجلد حفظ مخصص على جهازك ليتم حفظ النسخ فيه تلقائياً',
                      helperStyle: TextStyle(color: isDark ? Colors.grey.shade400 : null),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: ElevatedButton.icon(
                    onPressed: _pickBackupFolder,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark ? const Color(0xFF132A2F) : Colors.teal.shade50,
                      foregroundColor: isDark ? const Color(0xFF2DD4BF) : Colors.teal.shade800,
                      side: BorderSide(color: isDark ? Colors.teal.shade700 : Colors.teal.shade300),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.folder_open_rounded),
                    label: Text(isEng ? 'Change Folder' : 'تغيير المجلد', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _performBackup,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.cloud_upload_rounded, size: 22),
                    label: Text(
                      isEng ? '📦 Create Backup Now' : '📦 إنشاء نسخة احتياطية الآن',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _performRestore,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange.shade800,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.restore_page_rounded, size: 22),
                    label: Text(
                      isEng ? '🔄 Restore Backup from File...' : '🔄 استعادة نسخة احتياطية من ملف...',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeColorSection(BuildContext context, SettingsProvider settingsProvider) {
    final currentHex = settingsProvider.themeColorHex.toUpperCase();
    final isEng = settingsProvider.isEnglish;
    final isDark = settingsProvider.isDarkMode;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: settingsProvider.primaryColor,
                  child: const Icon(Icons.palette_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(
                  isEng ? 'App Color Palette & Theme 🎨' : 'مظهر وألوان البرنامج (App Color Palette) 🎨',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(height: 28),
            Text(
              isEng ? 'Select your preferred primary theme color to apply instantly across all app screens:' : 'اختر اللون الرئيسي المفضل لديك ليتم تطبيقه فورياً على كافة واجهات وشاشات وأزرار البرنامج:',
              style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                ..._colorThemes.map((theme) {
                  final hex = (theme['hex'] as String).toUpperCase();
                  final isSelected = currentHex == hex;
                  final color = theme['color'] as Color;

                  return InkWell(
                    onTap: () async {
                      await settingsProvider.updateSetting('primary_color', theme['hex']);
                      if (context.mounted) {
                        TopNotification.showSuccess(
                          context,
                          isEng ? '🎨 Theme color updated successfully!' : '🎨 تم تطبيق مظهر [${theme['name']}] على الواجهة وتثبيته بنجاح!',
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? color.withValues(alpha: isDark ? 0.25 : 0.12)
                            : (isDark ? const Color(0xFF242F3E) : Colors.grey.shade50),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected ? color : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
                          width: isSelected ? 2.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: color,
                            child: isSelected ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isEng ? (theme['nameEn'] ?? theme['name']) as String : theme['name'] as String,
                            style: TextStyle(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? color : (isDark ? Colors.white : Colors.black87),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                // Custom Color Button
                InkWell(
                  onTap: () => _showCustomColorDialog(context, settingsProvider),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF242F3E) : Colors.blueGrey.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? const Color(0xFF475569) : Colors.blueGrey.shade300,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: settingsProvider.primaryColor,
                          child: const Icon(Icons.colorize_rounded, size: 14, color: Colors.white),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          isEng ? 'Custom Hex Color 🎨' : 'لون مخصص (كود Hex) 🎨',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.blueGrey.shade900,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomColorDialog(BuildContext context, SettingsProvider settingsProvider) {
    final isEng = settingsProvider.isEnglish;
    final controller = TextEditingController(text: settingsProvider.themeColorHex);
    Color previewColor = settingsProvider.primaryColor;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                CircleAvatar(
                  backgroundColor: previewColor,
                  radius: 14,
                ),
                const SizedBox(width: 10),
                Text(
                  isEng ? 'Custom Theme Color 🎨' : 'اختيار لون مخصص للثيم 🎨',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEng
                        ? 'Enter Hex color code (e.g. #FF5722 or #123456):'
                        : 'أدخل كود اللون بنظام Hex (مثال: #FF5722 أو #123456):',
                    style: TextStyle(fontSize: 13, color: settingsProvider.isDarkMode ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: previewColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade400),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            hintText: '#RRGGBB',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                          onChanged: (val) {
                            String clean = val.replaceAll('#', '').trim();
                            if (clean.length == 6) {
                              final intVal = int.tryParse(clean, radix: 16);
                              if (intVal != null) {
                                setDialogState(() {
                                  previewColor = Color(0xFF000000 | intVal);
                                });
                              }
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: Text(isEng ? 'Cancel' : 'إلغاء'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: previewColor,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  String hex = controller.text.trim();
                  if (!hex.startsWith('#')) hex = '#$hex';
                  if (RegExp(r'^#([A-Fa-f0-9]{6})$').hasMatch(hex)) {
                    await settingsProvider.updateSetting('primary_color', hex);
                    if (context.mounted) {
                      Navigator.pop(dialogCtx);
                      TopNotification.showSuccess(
                        context,
                        isEng ? '🎨 Custom color applied successfully!' : '🎨 تم تطبيق اللون المخصص وتثبيته بنجاح!',
                      );
                    }
                  } else {
                    TopNotification.showWarning(
                      context,
                      isEng ? 'Invalid Hex color format. Use #RRGGBB' : 'يرجى إدخال كود لون صحيح بصيغة #RRGGBB',
                    );
                  }
                },
                icon: const Icon(Icons.check, color: Colors.white, size: 18),
                label: Text(
                  isEng ? 'Apply Color' : 'تطبيق اللون',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLanguageSection(BuildContext context, SettingsProvider settingsProvider) {
    final currentLang = settingsProvider.appLanguage;
    final isEng = settingsProvider.isEnglish;
    final isDark = settingsProvider.isDarkMode;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.blue.shade700,
                  child: const Icon(Icons.language_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(
                  isEng ? 'Application Language 🌐' : 'لغة واجهة البرنامج (App Language) 🌐',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(height: 28),
            Text(
              isEng ? 'Choose interface display language for instant application across screens:' : 'اختر لغة العرض والواجهة المناسبة لك ليتم تطبيقه فورياً على كافة الواجهات والعمليات:',
              style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      await settingsProvider.updateSetting('app_language', 'ar');
                      if (context.mounted) {
                        TopNotification.showSuccess(context, '🇸🇦 تم تغيير لغة الواجهة إلى العربية بنجاح!');
                      }
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        color: currentLang == 'ar'
                            ? (isDark ? Colors.blue.withValues(alpha: 0.2) : Colors.blue.shade50)
                            : (isDark ? const Color(0xFF242F3E) : Colors.grey.shade50),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: currentLang == 'ar' ? Colors.blue.shade700 : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
                          width: currentLang == 'ar' ? 2.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text('🇸🇦', style: TextStyle(fontSize: 24)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('العربية (Arabic)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('الواجهة باللغة العربية (RTL)', style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.black54)),
                              ],
                            ),
                          ),
                          if (currentLang == 'ar') const Icon(Icons.check_circle_rounded, color: Colors.blue, size: 24),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      await settingsProvider.updateSetting('app_language', 'en');
                      if (context.mounted) {
                        TopNotification.showSuccess(context, '🇺🇸 App Language updated to English successfully!');
                      }
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        color: currentLang == 'en'
                            ? (isDark ? Colors.blue.withValues(alpha: 0.2) : Colors.blue.shade50)
                            : (isDark ? const Color(0xFF242F3E) : Colors.grey.shade50),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: currentLang == 'en' ? Colors.blue.shade700 : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
                          width: currentLang == 'en' ? 2.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text('🇺🇸', style: TextStyle(fontSize: 24)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('English (الإنجليزية)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('English interface (LTR)', style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.black54)),
                              ],
                            ),
                          ),
                          if (currentLang == 'en') const Icon(Icons.check_circle_rounded, color: Colors.blue, size: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isEng = settings.isEnglish;
    _syncControllers(settings);

    final tabs = [
      {
        'title': isEng ? 'Store & Receipt' : 'بيانات المطعم والفاتورة',
        'subtitle': isEng ? 'Store details, logo & currency' : 'اسم المطعم، اللوجو، العملة، والتذييل',
        'icon': Icons.storefront_rounded,
        'color': AppColors.primary,
      },
      {
        'title': isEng ? 'Printer Settings' : 'إعدادات الطابعات',
        'subtitle': isEng ? 'Cashier, Kitchen & Reports' : 'طابعة الكاشير، المطبخ والتقارير',
        'icon': Icons.print_rounded,
        'color': Colors.teal,
      },
      {
        'title': isEng ? 'General Settings' : 'الإعدادات العامة',
        'subtitle': isEng ? 'Night mode, table price & theme' : 'الوضع الليلي، أسعار الطاولات، والمظهر',
        'icon': Icons.tune_rounded,
        'color': Colors.purple,
      },
      {
        'title': isEng ? 'Backup & Updates' : 'النسخ الاحتياطي والتحديثات',
        'subtitle': isEng ? 'DB Backup & Software Updates' : 'حفظ القاعدة وتحديثات البرنامج',
        'icon': Icons.cloud_sync_rounded,
        'color': Colors.blue,
      },
      {
        'title': isEng ? 'Maintenance & Reset' : 'صيانة وإعادة التعيين',
        'subtitle': isEng ? 'Factory reset & data wipe' : 'إعادة تعيين المصنع والمسح الشامل',
        'icon': Icons.engineering_rounded,
        'color': Colors.red,
      },
      {
        'title': isEng ? 'About' : 'حول',
        'subtitle': isEng ? 'Version, License & Support' : 'إصدار البرنامج، مدة الاشتراك، والدعم',
        'icon': Icons.info_outline_rounded,
        'color': Colors.indigo,
      },
    ];

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.settings_suggest_rounded, color: AppColors.primary, size: 24),
            ),
            const SizedBox(width: 12),
            Text(
              isEng ? 'System & Restaurant Settings' : 'إعدادات النظام والمطعم',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: Row(
        children: [
          // Sidebar Navigation Panel
          Container(
            width: 290,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1F2937) : Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(3, 0),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  color: isDark ? const Color(0xFF111827) : Colors.grey.shade50,
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        isEng ? 'SETTINGS SECTIONS' : 'أقسام الإعدادات',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                    itemCount: tabs.length,
                    itemBuilder: (context, index) {
                      final tab = tabs[index];
                      final isSelected = _selectedTab == index;
                      final tabColor = tab['color'] as Color;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedTab = index;
                              });
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected ? tabColor.withValues(alpha: isDark ? 0.25 : 0.12) : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected ? tabColor : Colors.transparent,
                                  width: isSelected ? 1.5 : 0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isSelected ? tabColor : tabColor.withValues(alpha: isDark ? 0.2 : 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      tab['icon'] as IconData,
                                      color: isSelected ? Colors.white : tabColor,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tab['title'] as String,
                                          style: TextStyle(
                                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            fontSize: 14,
                                            color: isSelected
                                                ? (isDark ? Colors.white : Colors.black87)
                                                : (isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          tab['subtitle'] as String,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isSelected
                                                ? tabColor.withValues(alpha: 0.9)
                                                : (isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(Icons.chevron_left_rounded, color: tabColor, size: 20),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),

          // Main Tab Content Area
          Expanded(
            child: Container(
              color: isDark ? const Color(0xFF111827) : Colors.grey.shade50.withValues(alpha: 0.5),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: KeyedSubtree(
                        key: ValueKey<int>(_selectedTab),
                        child: _buildSelectedTabContent(context, settings, isEng),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            children: [
              if (_selectedTab != 5) ...[
                Icon(Icons.info_outline_rounded, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600, size: 20),
                const SizedBox(width: 8),
                Text(
                  isEng ? 'Click Save button to apply all changes across system' : 'تأكد من النقرفوق زر الحفظ أدناه لتطبيق كافة التعديلات فورياً',
                  style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700, fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _saveSettings,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 3,
                  ),
                  icon: const Icon(Icons.save_rounded, size: 22),
                  label: Text(
                    isEng ? 'Save All Settings 💾' : 'حفظ إعدادات المطعم والطابعات 💾',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ] else ...[
                Icon(Icons.verified_rounded, color: isDark ? const Color(0xFF818CF8) : Colors.indigo, size: 20),
                const SizedBox(width: 8),
                Text(
                  isEng ? 'CashBox POS - System Info, License & Support' : 'كاش بوكس - معلومات النظام والتراخيص وطلب الصيانة',
                  style: TextStyle(fontSize: 13, color: isDark ? const Color(0xFFA5B4FC) : Colors.indigo.shade800, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: () {
                    Clipboard.setData(const ClipboardData(text: '+9647507383367'));
                    TopNotification.showSuccess(context, 'تم نسخ رقم طلب الصيانة (\u202A+9647507383367\u202C)');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isEng ? 'Copy Maintenance: ' : 'نسخ رقم الصيانة: ',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '+9647507383367',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedTabContent(BuildContext context, SettingsProvider settings, bool isEng) {
    switch (_selectedTab) {
      case 0:
        return _buildStoreAndReceiptTab(context, settings, isEng);
      case 1:
        return _buildPrintersTab(context, settings, isEng);
      case 2:
        return _buildGeneralSettingsTab(context, settings, isEng);
      case 3:
        return _buildBackupAndUpdatesTab(context, settings, isEng);
      case 4:
        return _buildMaintenanceTab(context, settings, isEng);
      case 5:
        return _buildAboutTab(context, settings, isEng);
      default:
        return _buildStoreAndReceiptTab(context, settings, isEng);
    }
  }

  // TAB 0: Store & Receipt Info
  Widget _buildStoreAndReceiptTab(BuildContext context, SettingsProvider settings, bool isEng) {
    final isDark = settings.isDarkMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Store Info & Logo Card
        Card(
          elevation: 3,
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.primary,
                      child: const Icon(Icons.store, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isEng ? 'Restaurant Info & Printed Receipt Logo' : 'معلومات المطعم والشعار المطبوع بالفاتورة',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const Divider(height: 28),

                Text(
                  isEng ? 'Choose custom logo image from gallery (Custom Logo Image):' : 'اختيار صورة الشعار الخاص بالمطعم من المعرض (Custom Logo Image):',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _pickLogoImage,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.photo_library_rounded, size: 24),
                              label: Text(
                                isEng ? '🖼️ Choose Logo Image from Gallery' : '🖼️ فتح المعرض وااختيار صورة اللوجو من الجهاز',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          if (_logoPathController.text.isNotEmpty && File(_logoPathController.text).existsSync()) ...[
                            const SizedBox(width: 14),
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(
                                    File(_logoPathController.text),
                                    width: 65,
                                    height: 65,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  top: -6,
                                  right: -6,
                                  child: InkWell(
                                    onTap: () {
                                      setState(() {
                                        _logoPathController.clear();
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Colors.red,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.close, color: Colors.white, size: 14),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _logoPathController,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: isEng ? 'Image File Path' : 'مسار ملف الصورة بالجهاز (Path)',
                          hintText: '/Users/.../logo.png',
                          isDense: true,
                          prefixIcon: const Icon(Icons.link, size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                Text(
                  isEng ? 'Or choose a graphic logo icon preset for receipts:' : 'أو اختر شعار رمز جرافيكي جاهز للفاتورة:',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: _logoPresets.map((preset) {
                    final isSelected = _selectedLogoIcon == preset['name'];
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _selectedLogoIcon = preset['name'];
                        });
                        _saveSettings();
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.primary.withValues(alpha: 0.12) : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? AppColors.primary : Colors.grey.shade300,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              preset['icon'] as IconData,
                              color: isSelected ? AppColors.primary : Colors.grey.shade700,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isEng ? (preset['labelEn'] ?? preset['label']) as String : preset['label'] as String,
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? AppColors.primary : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Restaurant Name (Printed at header & footer) *' : 'اسم المطعم (يظهر أعلى وأسفل الفاتورة) *',
                    prefixIcon: const Icon(Icons.business),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),

                const SizedBox(height: 16),

                TextField(
                  controller: _addressController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Detailed Restaurant Address (Printed on receipt) *' : 'عنوان المطعم التفصيلي (يظهر بالفاتورة) *',
                    prefixIcon: const Icon(Icons.location_on),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),

                const SizedBox(height: 16),

                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Restaurant Phone Number (Printed on receipt) *' : 'رقم موبايل / هاتف المطعم (يظهر بالفاتورة) *',
                    prefixIcon: const Icon(Icons.phone),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),

                const Divider(height: 32),

                // Currency Selection
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                      child: Icon(Icons.monetization_on_rounded, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isEng ? 'Store Currency' : 'عملة النظام والفواتير (Store Currency)',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isEng ? 'Choose official store currency to apply across all invoices, prices, and reports:' : 'اختر العملة الرسمية للمتجر لتطبيقها فورياً على كافة الفواتير والأسعار والتقارير:',
                  style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _selectedCurrency = 'د.ع';
                          });
                          _saveSettings();
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: _selectedCurrency == 'د.ع'
                                ? AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.12)
                                : (isDark ? const Color(0xFF242F3E) : Colors.grey.shade50),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _selectedCurrency == 'د.ع' ? AppColors.primary : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
                              width: _selectedCurrency == 'د.ع' ? 2.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                isEng ? '🇮🇶 Iraqi Dinar (IQD)' : '🇮🇶 دينار عراقي (د.ع)',
                                style: TextStyle(
                                  fontWeight: _selectedCurrency == 'د.ع' ? FontWeight.bold : FontWeight.normal,
                                  color: _selectedCurrency == 'د.ع' ? AppColors.primary : (isDark ? Colors.white : Colors.black87),
                                  fontSize: 15,
                                ),
                              ),
                              if (_selectedCurrency == 'د.ع') ...[
                                const SizedBox(width: 8),
                                Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _selectedCurrency = '\$';
                          });
                          _saveSettings();
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: _selectedCurrency == '\$'
                                ? AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.12)
                                : (isDark ? const Color(0xFF242F3E) : Colors.grey.shade50),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _selectedCurrency == '\$' ? AppColors.primary : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
                              width: _selectedCurrency == '\$' ? 2.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                isEng ? '🇺🇸 US Dollar (\$)' : '🇺🇸 دولار أمريكي (\$)',
                                style: TextStyle(
                                  fontWeight: _selectedCurrency == '\$' ? FontWeight.bold : FontWeight.normal,
                                  color: _selectedCurrency == '\$' ? AppColors.primary : (isDark ? Colors.white : Colors.black87),
                                  fontSize: 15,
                                ),
                              ),
                              if (_selectedCurrency == '\$') ...[
                                const SizedBox(width: 8),
                                Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Divider(color: isDark ? const Color(0xFF374151) : Colors.grey.shade200),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.currency_exchange_rounded, color: isDark ? const Color(0xFF34D399) : Colors.green.shade700, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isEng
                            ? 'USD Exchange Rate for Purchases & Supplier Payments (1\$ = ... IQD)'
                            : 'سعر صرف الدولار للمشتريات وتسديد الموردين (1\$ = ... د.ع)',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  isEng
                      ? 'Used automatically when recording USD purchase invoices or paying USD supplier debts (deducted from IQD drawer & converted for item cost).'
                      : 'يُستخدم تلقائياً عند شراء مواد بالدولار أو تسديد ديون الموردين بالدولار لتحويل كلفة المخزن وخصم المبلغ من الصندوق بالدينار العراقي.',
                  style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.grey.shade700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _usdExchangeRateController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                        decoration: InputDecoration(
                          labelText: isEng ? '1 USD equals (IQD)' : 'سعر صرف كل 1 دولار (د.ع)',
                          prefixIcon: const Icon(Icons.attach_money_rounded, color: Colors.green),
                          suffixText: 'د.ع',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF242F3E) : Colors.grey.shade50,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.save_rounded, size: 18),
                      label: Text(
                        isEng ? 'Save Rate' : 'تثبيت سعر الصرف',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () async {
                        final parsed = double.tryParse(_usdExchangeRateController.text.trim());
                        if (parsed == null || parsed <= 0) {
                          TopNotification.showWarning(
                            context,
                            isEng ? 'Please enter a valid exchange rate greater than 0.' : 'يرجى إدخال سعر صرف صالح أكبر من 0.',
                          );
                          return;
                        }
                        await context.read<SettingsProvider>().setUsdExchangeRate(parsed);
                        if (!context.mounted) return;
                        TopNotification.showSuccess(
                          context,
                          isEng
                              ? 'Exchange rate saved: 1\$ = ${parsed.toStringAsFixed(0)} IQD'
                              : 'تم تثبيت سعر الصرف بنجاح: 1\$ = ${parsed.toStringAsFixed(0)} د.ع',
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),

        // Default Main Screen Mode Card (الشاشة الرئيسية الافتراضية)
        Card(
          elevation: 3,
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.blue.shade700,
                      child: const Icon(Icons.dashboard_customize_rounded, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEng ? 'Default Main Screen' : 'الشاشة الرئيسية الافتراضية للنظام',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isEng
                                ? 'Choose what displays as the primary landing screen when opening POS or navigating Home'
                                : 'اختر الشاشة التي تفتح كشاشة رئيسية عند بدء تشغيل البرنامج أو الضغط على الرئيسية',
                            style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black54),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),

                _buildHomeScreenOptionTile(
                  context,
                  isDark: isDark,
                  isEng: isEng,
                  modeKey: 'both',
                  title: isEng ? 'Tables & Takeaway (Default)' : 'طاولات وسفري معاً (الافتراضي)',
                  subtitle: isEng
                      ? 'Shows the landing page with options for Dine-In Tables and Takeaway POS'
                      : 'تظهر الشاشة الرئيسية الحالية التي تضم خياري صالة المطعم (الطاولات) وطلب سفري',
                  icon: Icons.storefront_rounded,
                  iconColor: Colors.blue,
                ),
                const SizedBox(height: 12),

                _buildHomeScreenOptionTile(
                  context,
                  isDark: isDark,
                  isEng: isEng,
                  modeKey: 'tables',
                  title: isEng ? 'Dine-In Hall (Tables Only)' : 'صالة المطعم (طاولات فقط)',
                  subtitle: isEng
                      ? 'Opens the tables and floor plan directly as the system main screen'
                      : 'تفتح الشاشة الرئيسية مباشرة على صالة ومخطط الطاولات لمتابعة الطلبات المحلية',
                  icon: Icons.table_restaurant_rounded,
                  iconColor: Colors.teal,
                ),
                const SizedBox(height: 12),

                _buildHomeScreenOptionTile(
                  context,
                  isDark: isDark,
                  isEng: isEng,
                  modeKey: 'cashier',
                  title: isEng ? 'Quick Cashier (Takeaway / POS Only)' : 'كاشير سريع (سفري فقط)',
                  subtitle: isEng
                      ? 'Opens the cashier and direct sales directly as the system main screen'
                      : 'تفتح الشاشة الرئيسية مباشرة على شاشة الكاشير والبيع السريع للطلبات والتوصيل',
                  icon: Icons.point_of_sale_rounded,
                  iconColor: Colors.green,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),

        // Receipt Messages Card
        Card(
          elevation: 3,
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Colors.purple,
                      child: Icon(Icons.receipt, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isEng ? 'Receipt Header & Footer Messages' : 'نصوص الترحيب والتذييل بالفاتورة',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const Divider(height: 28),

                TextField(
                  controller: _headerController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Receipt Top Welcome Message' : 'رسالة الترحيب أعلى الفاتورة',
                    prefixIcon: const Icon(Icons.short_text),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),

                const SizedBox(height: 16),

                TextField(
                  controller: _footerController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Receipt Bottom Footer Message' : 'رسالة الختام أسفل الفاتورة',
                    prefixIcon: const Icon(Icons.notes),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHomeScreenOptionTile(
    BuildContext context, {
    required bool isDark,
    required bool isEng,
    required String modeKey,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
  }) {
    final isSelected = _selectedHomeScreenMode == modeKey;
    final primary = AppColors.primary;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedHomeScreenMode = modeKey;
        });
        _saveSettings();
      },
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? primary.withValues(alpha: isDark ? 0.22 : 0.1)
              : (isDark ? const Color(0xFF242F3E) : Colors.grey.shade50),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? primary : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
            width: isSelected ? 2.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: iconColor.withValues(alpha: 0.15),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected ? primary : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? primary : (isDark ? Colors.grey.shade600 : Colors.grey.shade400),
                  width: isSelected ? 7.0 : 2.0,
                ),
                color: isSelected ? Colors.white : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TAB 1: Printers Configuration
  Widget _buildPrintersTab(BuildContext context, SettingsProvider settings, bool isEng) {
    final isDark = settings.isDarkMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          elevation: 3,
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Colors.teal,
                      child: Icon(Icons.print_rounded, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isEng ? 'Cashier & Kitchen Printer Settings (KOT)' : 'إعدادات طابعة الكاشير وطابعة المطبخ (KOT)',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      onPressed: _loadSystemPrinters,
                      icon: const Icon(Icons.refresh_rounded, color: Colors.teal),
                      tooltip: isEng ? 'Refresh system printers list' : 'تحديث قائمة طابعات الجهاز',
                    ),
                  ],
                ),
                const Divider(height: 24),

                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.teal.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.important_devices_rounded, color: Colors.teal, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _isLoadingPrinters
                              ? (isEng ? 'Querying system printers list...' : 'جاري الاستعلام عن طابعات جهاز الكمبيوتر...')
                              : _systemPrinters.isEmpty
                                  ? (isEng ? 'No mapped printers detected. System default printer will be used.' : 'لم يتم الكشف عن طابعات مخصصة في النظام. يمكنك الطباعة عبر طابعة النظام الافتراضية.')
                                  : (isEng ? 'Detected ${_systemPrinters.length} mapped system printers on your PC!' : 'تم الكشف عن ${_systemPrinters.length} طابعة معرفة ومجهزة في جهازك!'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal.shade900,
                          ),
                        ),
                      ),
                      if (_isLoadingPrinters)
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.teal)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                TextField(
                  controller: _cashierPrinterController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Invoice & Cashier Main Printer' : 'طابعة الفواتير والكاشير الرئيسية (Invoice Printer)',
                    prefixIcon: Icon(Icons.receipt_long, color: AppColors.primary),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_drop_down_circle_outlined, color: Colors.teal),
                      tooltip: isEng ? 'Select Mapped System Printer' : 'اختيار من طابعات الكمبيوتر Mapped Printers',
                      onPressed: () => _showPrinterSelectionDialog(_cashierPrinterController, isEng ? 'Select Invoice Printer' : 'اختر طابعة الفواتير والكاشير الرئيسية'),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    helperText: isEng ? 'Click dropdown arrow to pick PC printer or type printer name directly' : 'انقر على السهم لااختيار طابعة الكمبيوتر أو اكتب اسم الطابعة المباشر',
                  ),
                ),

                const SizedBox(height: 8),

                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final settingsProvider = context.read<SettingsProvider>();
                      final success = await PrintService.openCashDrawer(settingsProvider);
                      if (context.mounted) {
                        if (success) {
                          TopNotification.showSuccess(context, isEng ? 'Cash Drawer kick command sent successfully! 🔑' : 'تم إرسال إشارة فتح درج النقدية بنجاح! 🔑');
                        } else {
                          TopNotification.showWarning(context, isEng ? 'Failed to open cash drawer. Check printer connection.' : 'فشل إرسال إشارة فتح الدرج، تأكد من توصيل الكابل بالطابعة واختيار الطابعة الصحيحة.');
                        }
                      }
                    },
                    icon: const Icon(Icons.key, size: 18),
                    label: Text(isEng ? 'Test Open Cash Drawer 🔑' : 'اختبار فتح درج النقدية 🔑'),
                  ),
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: _kitchenPrinterController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Kitchen Order Ticket Printer (KOT)' : 'طابعة المطبخ وإرسال الطلبات (Kitchen KOT Printer)',
                    prefixIcon: const Icon(Icons.soup_kitchen, color: Colors.orange),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_drop_down_circle_outlined, color: Colors.orange),
                      tooltip: isEng ? 'Select Mapped System Printer' : 'اختيار من طابعات الكمبيوتر Mapped Printers',
                      onPressed: () => _showPrinterSelectionDialog(_kitchenPrinterController, isEng ? 'Select Kitchen (KOT) Printer' : 'اختر طابعة المطبخ (KOT)'),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    helperText: isEng ? 'Click dropdown arrow to pick kitchen printer or type printer name directly' : 'انقر على السهم لاختيار طابعة المطبخ من الكمبيوتر أو اكتب الاسم المباشر',
                  ),
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: _reportsPrinterController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Administrative & Financial Reports Printer' : 'طابعة التقارير الإدارية والمالية (Reports Printer)',
                    prefixIcon: const Icon(Icons.print, color: Colors.purple),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_drop_down_circle_outlined, color: Colors.purple),
                      tooltip: isEng ? 'Select Mapped System Printer' : 'اختيار من طابعات الكمبيوتر Mapped Printers',
                      onPressed: () => _showPrinterSelectionDialog(_reportsPrinterController, isEng ? 'Select Reports Printer' : 'اختر طابعة التقارير الإدارية'),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    helperText: isEng ? 'Used to print daily, monthly, and financial reports directly' : 'تستخدم لطباعة التقرير اليومي، الشهري، والمالي مباشرة من قسم التقارير',
                  ),
                ),

                const SizedBox(height: 12),

                SwitchListTile(
                  title: Text(
                    isEng ? 'Show sold items in Day Closing report' : 'إظهار تفاصيل المواد المباعة في تقرير إغلاق اليوم',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text(
                    isEng
                        ? 'If disabled, only the financial summary and treasury expenses will be printed'
                        : 'عند التعطيل، سيتم طباعة الملخص المالي ونفقات الخزينة فقط بدون قائمة المواد والمنتجات المباعة',
                    style: const TextStyle(fontSize: 12),
                  ),
                  secondary: const Icon(Icons.inventory_2_outlined, color: Colors.purple),
                  value: settings.showSoldItemsInDayClosing,
                  onChanged: (val) async {
                    await settings.setShowSoldItemsInDayClosing(val);
                  },
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: _barcodePrinterController,
                  decoration: InputDecoration(
                    labelText: isEng ? 'Barcode Label Printer' : 'طابعة ملصقات الباركود (Barcode Label Printer)',
                    prefixIcon: const Icon(Icons.qr_code_scanner, color: Colors.blue),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_drop_down_circle_outlined, color: Colors.blue),
                      tooltip: isEng ? 'Select Mapped System Printer' : 'اختيار من طابعات الكمبيوتر Mapped Printers',
                      onPressed: () => _showPrinterSelectionDialog(_barcodePrinterController, isEng ? 'Select Barcode Printer' : 'اختر طابعة ملصقات الباركود'),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    helperText: isEng ? 'Used for barcode sticker printing (e.g. Xprinter / Zebra)' : 'تستخدم لطباعة ملصقات الباركود للأصناف والمنتجات مباشرة (مثل طابعات Xprinter / Zebra)',
                  ),
                ),

                const SizedBox(height: 20),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue.shade300),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline, color: Colors.blue, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isEng
                              ? '💡 Single Printer Setup (Kitchen + Invoice):\nTo use 1 physical printer without opening the drawer on kitchen tickets, add the printer twice in Windows on the same USB port (e.g. USB001):\n1. Name one "Cashier Printer" (Cash Drawer: Open After Printing).\n2. Name the second "Kitchen Printer" (Cash Drawer: Disabled).\n3. Map them in this settings page accordingly.'
                              : '💡 طريقة ربط طابعة واحدة للمطبخ والكاشير مع فتح الدرج عند الفاتورة فقط:\nفي لوحة تحكم الويندوز (Devices & Printers)، قُم بإضافة الطابعة مرتين على نفس منفذ USB001:\n1. الأولى سمّها (طابعة الكاشير) واجعل خيار الدرج بها (Cash Drawer: Open After Printing).\n2. الثانية سمّها (طابعة المطبخ) واجعل خيار الدرج بها (Cash Drawer: Disabled).\n3. اختر الأولى لـ طابعة الكاشير والثانية لـ طابعة المطبخ من هذه الصفحة.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.blue.shade900,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // TAB 2: General Settings (الإعدادات العامة)
  Widget _buildGeneralSettingsTab(BuildContext context, SettingsProvider settings, bool isEng) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDarkModeSection(context, settings),
        const SizedBox(height: 20),
        _buildTableDisplaySection(context, settings),
        const SizedBox(height: 20),
        _buildThemeColorSection(context, settings),
        const SizedBox(height: 20),
        _buildDisplaySizesSection(context, settings),
        const SizedBox(height: 20),
        _buildLanguageSection(context, settings),
        const SizedBox(height: 20),
        _buildTopNotificationSection(context, settings),
      ],
    );
  }

  Widget _buildDarkModeSection(BuildContext context, SettingsProvider settings) {
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isDark ? Colors.indigo.shade800 : Colors.indigo,
                  child: Icon(isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEng ? 'Night Mode / Dark Theme 🌙' : 'الوضع الليلي (Dark Mode) 🌙',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEng
                            ? 'Switch app background and white surfaces to dark for eye comfort and power saving.'
                            : 'تحويل كافة واجهات وشاشات وخلفيات البرنامج البيضاء إلى مظهر داكن أنيق ومريح للعين.',
                        style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            SwitchListTile(
              value: isDark,
              activeTrackColor: settings.primaryColor,
              secondary: Icon(
                isDark ? Icons.bedtime_rounded : Icons.wb_sunny_outlined,
                color: isDark ? settings.primaryColor : Colors.grey,
                size: 28,
              ),
              title: Text(
                isEng ? 'Enable Night Mode (Dark Theme)' : 'تفعيل الوضع الليلي للبرنامج',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              subtitle: Text(
                isEng
                    ? 'When enabled, white colors across the application turn into sleek dark/black.'
                    : 'عند تفعيل الخيار، تتحول ألوان وخلفيات البرنامج البيضاء إلى الأسود الداكن المريح للعين.',
                style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              ),
              onChanged: (val) async {
                await settings.setDarkMode(val);
                if (context.mounted) {
                  TopNotification.showSuccess(
                    context,
                    val
                        ? (isEng ? '🌙 Night mode activated successfully' : '🌙 تم تفعيل الوضع الليلي بنجاح!')
                        : (isEng ? '☀️ Day mode activated successfully' : '☀️ تم تفعيل الوضع النهاري بنجاح!'),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableDisplaySection(BuildContext context, SettingsProvider settings) {
    final isEng = settings.isEnglish;
    final showPrice = settings.showPriceOnTable;
    final isDark = settings.isDarkMode;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.teal.shade700,
                  child: const Icon(Icons.table_restaurant_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEng ? 'Tables Display & Pricing 🏷️' : 'عرض الطاولات والأسعار 🏷️',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEng
                            ? 'Configure bill amount visibility inside table icons in restaurant layout.'
                            : 'التحكم في إظهار أو إخفاء مبلغ الفاتورة الإجمالي داخل أيقونة الطاولة في الصالة.',
                        style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            SwitchListTile(
              value: showPrice,
              activeTrackColor: settings.primaryColor,
              secondary: Icon(
                showPrice ? Icons.price_check_rounded : Icons.money_off_rounded,
                color: showPrice ? settings.primaryColor : Colors.grey,
                size: 28,
              ),
              title: Text(
                isEng ? 'Show Price Inside Table Icon' : 'إظهار السعر داخل أيقونة الطاولة',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              subtitle: Text(
                isEng
                    ? 'Display the current order total amount inside the table icon. When disabled, the price is hidden.'
                    : 'عند التفعيل يظهر مبلغ الحساب الإجمالي الحالي داخل أيقونة الطاولة المشغولة، وعند إطفاء الخيار لا يظهر السعر.',
                style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              ),
              onChanged: (val) async {
                await settings.setShowPriceOnTable(val);
                if (context.mounted) {
                  TopNotification.showSuccess(
                    context,
                    val
                        ? (isEng ? '🏷️ Table price display enabled' : '🏷️ تم تفعيل إظهار السعر داخل أيقونة الطاولة')
                        : (isEng ? '🚫 Table price display hidden' : '🚫 تم إخفاء السعر من داخل أيقونة الطاولة'),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDisplaySizesSection(BuildContext context, SettingsProvider settings) {
    final isEng = settings.isEnglish;
    final cashierItemSize = settings.cashierItemSize;
    final tablesCardSize = settings.tablesCardSize;
    final isDark = settings.isDarkMode;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: const Icon(Icons.aspect_ratio_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEng ? 'Display Sizes (Cashier & Tables)' : 'التحكم بأحجام العرض (الكاشير والطاولات)',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEng
                            ? 'Adjust the size of item cards in cashier and tables to best fit your screen.'
                            : 'تخصيص قياس بطاقات المواد في شاشة الكاشير وبطاقات الطاولات لتناسب شاشتك بدقة.',
                        style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),

            // 1. Cashier Items Card Size
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.grid_view_rounded, size: 20, color: Colors.orange),
                    const SizedBox(width: 8),
                    Text(
                      isEng ? 'Cashier Items & Categories Size:' : 'حجم بطاقات المواد والتصنيفات في الكاشير:',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.orange.withValues(alpha: 0.18) : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isDark ? Colors.orange.shade700 : Colors.orange.shade300),
                  ),
                  child: Text(
                    '${cashierItemSize.toInt()} px',
                    style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.orange.shade300 : Colors.orange.shade900, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Presets for Cashier Items
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildSizePresetChip(
                  label: isEng ? 'Small (85px)' : 'صغير (85px)',
                  isSelected: (cashierItemSize - 85).abs() < 2,
                  onTap: () => settings.setCashierItemSize(85.0),
                ),
                _buildSizePresetChip(
                  label: isEng ? 'Default / Medium (98px)' : 'افتراضي / متوسط (98px)',
                  isSelected: (cashierItemSize - 98).abs() < 2,
                  onTap: () => settings.setCashierItemSize(98.0),
                ),
                _buildSizePresetChip(
                  label: isEng ? 'Large (115px)' : 'كبير (115px)',
                  isSelected: (cashierItemSize - 115).abs() < 2,
                  onTap: () => settings.setCashierItemSize(115.0),
                ),
                _buildSizePresetChip(
                  label: isEng ? 'Extra Large (130px)' : 'كبير جداً (130px)',
                  isSelected: (cashierItemSize - 130).abs() < 2,
                  onTap: () => settings.setCashierItemSize(130.0),
                ),
              ],
            ),
            Slider(
              value: cashierItemSize.clamp(75.0, 140.0),
              min: 75.0,
              max: 140.0,
              divisions: 65,
              activeColor: AppColors.primary,
              label: '${cashierItemSize.toInt()} px',
              onChanged: (val) {
                settings.setCashierItemSize(val);
              },
            ),

            const Divider(height: 28),

            // 2. Tables Card Size
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.table_restaurant_rounded, size: 20, color: Colors.teal),
                    const SizedBox(width: 8),
                    Text(
                      isEng ? 'Tables Card Size:' : 'حجم بطاقات الطاولات:',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.teal.withValues(alpha: 0.18) : Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isDark ? Colors.teal.shade700 : Colors.teal.shade300),
                  ),
                  child: Text(
                    '${tablesCardSize.toInt()} px',
                    style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.teal.shade300 : Colors.teal.shade900, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Presets for Tables
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildSizePresetChip(
                  label: isEng ? 'Small (105px)' : 'صغير (105px)',
                  isSelected: (tablesCardSize - 105).abs() < 2,
                  onTap: () => settings.setTablesCardSize(105.0),
                ),
                _buildSizePresetChip(
                  label: isEng ? 'Default / Medium (135px)' : 'افتراضي / متوسط (135px)',
                  isSelected: (tablesCardSize - 135).abs() < 2,
                  onTap: () => settings.setTablesCardSize(135.0),
                ),
                _buildSizePresetChip(
                  label: isEng ? 'Large (165px)' : 'كبير (165px)',
                  isSelected: (tablesCardSize - 165).abs() < 2,
                  onTap: () => settings.setTablesCardSize(165.0),
                ),
                _buildSizePresetChip(
                  label: isEng ? 'Extra Large (195px)' : 'كبير جداً (195px)',
                  isSelected: (tablesCardSize - 195).abs() < 2,
                  onTap: () => settings.setTablesCardSize(195.0),
                ),
              ],
            ),
            Slider(
              value: tablesCardSize.clamp(90.0, 200.0),
              min: 90.0,
              max: 200.0,
              divisions: 110,
              activeColor: Colors.teal,
              label: '${tablesCardSize.toInt()} px',
              onChanged: (val) {
                settings.setTablesCardSize(val);
              },
            ),

            const SizedBox(height: 10),
            // Reset Button
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: Text(isEng ? 'Reset to Default Sizes' : 'استعادة الأحجام الافتراضية'),
                style: TextButton.styleFrom(
                  foregroundColor: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                ),
                onPressed: () {
                  settings.setCashierItemSize(98.0);
                  settings.setTablesCardSize(135.0);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSizePresetChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.18),
      backgroundColor: isDark ? const Color(0xFF242F3E) : null,
      labelStyle: TextStyle(
        color: isSelected ? (isDark ? Colors.white : AppColors.primary) : (isDark ? Colors.white.withValues(alpha: 0.85) : Colors.black87),
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isSelected ? AppColors.primary : (isDark ? const Color(0xFF475569) : Colors.grey.shade300),
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
    );
  }

  Widget _buildTopNotificationSection(BuildContext context, SettingsProvider settings) {
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: const Icon(Icons.notifications_active_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(
                  isEng ? 'Top Floating Notifications' : 'إعدادات الإشعارات العلوية المنبثقة',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(height: 28),
            SwitchListTile(
              value: settings.showTopNotifications,
              activeTrackColor: AppColors.primary,
              title: Text(
                isEng ? 'Show Top Floating Notifications' : 'إظهار الإشعارات العلوية المنبثقة',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              subtitle: Text(
                isEng
                    ? 'Display temporary alert banners at the top of the screen during operations.'
                    : 'عرض شريط التنبيهات المؤقت في أعلى الشاشة عند تفعيل العمليات وحفظ البيانات.',
                style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              ),
              onChanged: (val) {
                settings.setShowTopNotifications(val);
              },
            ),
            const Divider(height: 20),
            SwitchListTile(
              value: settings.isSoundEnabled,
              activeTrackColor: AppColors.primary,
              secondary: Icon(
                settings.isSoundEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                color: settings.isSoundEnabled ? AppColors.primary : Colors.grey,
                size: 28,
              ),
              title: Text(
                isEng ? 'POS Sound Effects' : 'المؤثرات الصوتية للكاشير (POS Sounds)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              subtitle: Text(
                isEng
                    ? 'Play audio feedback on barcode scan, item addition, payment success, and delete.'
                    : 'تشغيل أصوات تفاعلية عند إضافة مادة أو مسح باركود، إتمام الدفع، وحذف المواد والتنبيهات.',
                style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              ),
              onChanged: (val) {
                settings.setSoundEnabled(val);
              },
            ),
          ],
        ),
      ),
    );
  }

  // TAB 3: Backup & Updates
  Widget _buildBackupAndUpdatesTab(BuildContext context, SettingsProvider settings, bool isEng) {
    final isDark = settings.isDarkMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildBackupRestoreSection(context, settings),
        const SizedBox(height: 20),

        Card(
          elevation: 3,
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Color(0xFFFF9800),
                      child: Icon(Icons.system_update_rounded, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEng ? 'Software Updates' : 'تحديثات النظام والبرنامج',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isEng
                                ? 'Current Version: v$_currentAppVersion'
                                : 'الإصدار الحالي المثبت: v$_currentAppVersion',
                            style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Text(
                  isEng
                      ? 'Check for new updates online to install new features and improvements.'
                      : 'يمكنك الفحص عن التحديثات الجديدة عبر الإنترنت لتنزيل أحدث المميزات والإصلاحات تلقائياً.',
                  style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isCheckingUpdate ? null : _checkForUpdatesManually,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF9800),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _isCheckingUpdate
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.sync_rounded),
                    label: Text(
                      _isCheckingUpdate
                          ? (isEng ? 'Checking for updates...' : 'جاري الفحص...')
                          : (isEng ? 'Check for Updates Now 🔄' : 'فحص وجود تحديثات الآن 🔄'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMaintenanceResetCard({
    required bool isDark,
    required Color accentColor,
    required Color lightBgColor,
    required Color darkBgColor,
    required IconData icon,
    required String title,
    required String description,
    required String buttonLabel,
    required IconData buttonIcon,
    required VoidCallback onPressed,
  }) {
    return Card(
      elevation: 3,
      color: isDark ? darkBgColor : lightBgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: accentColor.withValues(alpha: isDark ? 0.55 : 0.35),
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: accentColor,
                  child: Icon(icon, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : accentColor,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Text(
              description,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: onPressed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: Icon(buttonIcon),
                label: Text(
                  buttonLabel,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TAB 4: Maintenance & Factory Reset
  Widget _buildMaintenanceTab(BuildContext context, SettingsProvider settings, bool isEng) {
    final isDark = settings.isDarkMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.amber.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? Colors.amber.shade700.withValues(alpha: 0.4) : Colors.amber.shade300,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.admin_panel_settings_rounded, color: Colors.amber.shade800, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEng
                      ? 'Choose the exact data scope you want to clear or reset. All operations require Manager username & PIN authorization.'
                      : 'اختر نوع المسح أو التصفير المطلوب بدقة. جميع العمليات التالية تتطلب التحقق من اسم المدير والرقم السري.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 1. مسح الأصناف والتصنيفات فقط
        _buildMaintenanceResetCard(
          isDark: isDark,
          accentColor: Colors.deepOrange.shade600,
          lightBgColor: Colors.deepOrange.shade50,
          darkBgColor: const Color(0xFF3A2318),
          icon: Icons.category_rounded,
          title: isEng
              ? 'Clear Products & Categories Only'
              : 'مسح الأصناف والتصنيفات فقط',
          description: isEng
              ? 'Deletes only products, categories, and their recipes. Accounts, expenses, revenues, inventory raw materials, users, and settings will not be affected.'
              : 'حذف جميع الأصناف (المنتجات) والتصنيفات ووصفاتها فقط، مع الإبقاء على جميع الحسابات والمصاريف والواردات والمستخدمين والإعدادات كما هي.',
          buttonLabel: isEng
              ? 'Clear Products & Categories...'
              : 'مسح الأصناف والتصنيفات فقط...',
          buttonIcon: Icons.delete_sweep_rounded,
          onPressed: () => _confirmResetAction(_ResetActionType.productsAndCategories),
        ),
        const SizedBox(height: 16),

        // 2. مسح جميع الحسابات (المصاريف والواردات)
        _buildMaintenanceResetCard(
          isDark: isDark,
          accentColor: Colors.purple.shade700,
          lightBgColor: Colors.purple.shade50,
          darkBgColor: const Color(0xFF2E1A3B),
          icon: Icons.account_balance_wallet_rounded,
          title: isEng
              ? 'Clear All Accounts (Expenses & Revenues)'
              : 'مسح جميع الحسابات (المصاريف والواردات)',
          description: isEng
              ? 'Deletes all sales invoices, revenues, other expenses, daily treasury closings, treasury transactions, purchases, shifts, salaries, and advances, and resets customer/supplier balances to zero. Keeps products, categories, inventory, and settings.'
              : 'حذف جميع الفواتير والمبيعات والواردات والمصاريف وحركات وإغلاقات الخزينة والمشتريات والرواتب والسلف والورديات، وتصفير أرصدة الديون والموردين، مع الإبقاء على الأصناف والتصنيفات والمخزن والإعدادات.',
          buttonLabel: isEng
              ? 'Clear All Accounts (Expenses & Revenues)...'
              : 'مسح جميع الحسابات والمصاريف والواردات...',
          buttonIcon: Icons.cleaning_services_rounded,
          onPressed: () => _confirmResetAction(_ResetActionType.accounts),
        ),
        const SizedBox(height: 16),

        // 3. تصفير المخزن
        _buildMaintenanceResetCard(
          isDark: isDark,
          accentColor: Colors.blue.shade700,
          lightBgColor: Colors.blue.shade50,
          darkBgColor: const Color(0xFF17283D),
          icon: Icons.warehouse_rounded,
          title: isEng
              ? 'Zero Out Inventory (Reset Stock to 0)'
              : 'تصفير المخزن',
          description: isEng
              ? 'Resets stock quantities for all products and raw materials to zero (0) without deleting any products, categories, or financial accounts.'
              : 'تصفير كميات المخزون لجميع الأصناف والمواد الخام لتصبح (0) مع الإبقاء على الأصناف والتصنيفات وجميع الحسابات كما هي.',
          buttonLabel: isEng
              ? 'Zero Out Inventory Stock...'
              : 'تصفير كميات المخزن...',
          buttonIcon: Icons.exposure_zero_rounded,
          onPressed: () => _confirmResetAction(_ResetActionType.inventory),
        ),
        const SizedBox(height: 16),

        // 4. مسح جميع المحتويات وإعادة تعيين المصنع
        _buildMaintenanceResetCard(
          isDark: isDark,
          accentColor: Colors.red.shade700,
          lightBgColor: Colors.red.shade50,
          darkBgColor: const Color(0xFF3F1D1D),
          icon: Icons.delete_forever,
          title: isEng
              ? 'Erase All Contents & Factory Reset'
              : 'مسح جميع المحتويات وإعادة تعيين المصنع',
          description: isEng
              ? 'Warning: Permanently deletes all system contents (products, categories, accounts, inventory, invoices, tables, users, and settings) and reverts to fresh default installation.'
              : 'تنبيه: مسح جميع محتويات النظام بالكامل (الأصناف، التصنيفات، الحسابات، المخزن، الفواتير، الطاولات، والمستخدمين) وإعادة البرنامج لحالته الأولى عند التثبيت الافتراضي.',
          buttonLabel: isEng
              ? 'Erase All Contents & Factory Reset...'
              : 'مسح جميع المحتويات وإعادة تعيين المصنع...',
          buttonIcon: Icons.warning_rounded,
          onPressed: () => _confirmResetAction(_ResetActionType.factoryReset),
        ),
      ],
    );
  }

  // TAB 5: About Screen (Version, Subscription Remaining Time, Maintenance Phone)
  Widget _buildAboutTab(BuildContext context, SettingsProvider settings, bool isEng) {
    final isDark = settings.isDarkMode;
    const maintenancePhone = '+9647507383367';
    final daysRemaining = _licenseInfo?.daysRemaining ?? 0;
    final isActivated = _licenseInfo?.isActivated ?? false;
    final isExpired = _licenseInfo?.isExpired ?? false;

    Color statusColor;
    String statusTitle;
    IconData statusIcon;

    if (isActivated) {
      statusColor = Colors.green;
      statusTitle = isEng ? 'Annual Subscription Active' : 'الاشتراك السنوي مفعّل';
      statusIcon = Icons.verified_user_rounded;
    } else if (isExpired) {
      statusColor = Colors.red;
      statusTitle = isEng ? 'Subscription Expired' : 'انتهت فترة الاشتراك';
      statusIcon = Icons.lock_clock_rounded;
    } else {
      statusColor = Colors.amber.shade800;
      statusTitle = isEng ? 'Free Trial Period' : 'الفترة التجريبية المجانية';
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // App Info & Version Card
            Card(
              elevation: 2,
              color: isDark ? const Color(0xFF1E1B4B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: isDark ? const Color(0xFF3730A3) : Colors.transparent),
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF1E1B4B), const Color(0xFF312E81)]
                        : [Colors.indigo.shade900, Colors.indigo.shade700],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 580;

                    final titleSection = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'كاش بوكس - CashBox POS',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade400,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                'v$_currentAppVersion',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isEng
                              ? 'Comprehensive Restaurant, Cafe & Hall POS Management System'
                              : 'النظام الشامل والمتكامل لإدارة مبيعات المطاعم، الكافيهات، والصالات',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    );

                    final updateBtn = OutlinedButton.icon(
                      onPressed: _isCheckingUpdate ? null : _checkForUpdatesManually,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: _isCheckingUpdate
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.sync_rounded, size: 16),
                      label: Text(
                        isEng ? 'Check Updates' : 'فحص التحديثات',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    );

                    final iconContainer = Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: const Icon(
                        Icons.point_of_sale_rounded,
                        size: 34,
                        color: Colors.white,
                      ),
                    );

                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              iconContainer,
                              const SizedBox(width: 12),
                              Expanded(child: titleSection),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: updateBtn,
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        iconContainer,
                        const SizedBox(width: 16),
                        Expanded(child: titleSection),
                        const SizedBox(width: 12),
                        updateBtn,
                      ],
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Subscription & Remaining Duration Card
            Card(
              elevation: 2,
              color: isDark ? const Color(0xFF1F2937) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(statusIcon, color: statusColor, size: 18),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isEng ? 'Subscription & License Status' : 'حالة ومدة الاشتراك بالبرنامج',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            statusTitle,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 20, color: isDark ? const Color(0xFF374151) : Colors.grey.shade300),
                    if (_isLoadingLicense)
                      const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 580;

                          final remainingDaysBox = Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? statusColor.withValues(alpha: 0.15)
                                  : statusColor.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? statusColor.withValues(alpha: 0.35)
                                    : statusColor.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEng ? 'Time Remaining on Subscription' : 'المدة المتبقية لانتهاء مدة الاشتراك:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      '$daysRemaining',
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w900,
                                        color: statusColor,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isEng ? 'Days' : 'يوماً متبقية',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: statusColor,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                if (_licenseInfo?.expiryDate != null)
                                  Text(
                                    isEng
                                        ? 'Expiry Date: ${_licenseInfo!.expiryDate!.toString().split(' ').first}'
                                        : 'تاريخ انتهاء الاشتراك: ${_licenseInfo!.expiryDate!.toString().split(' ').first}',
                                    style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                  )
                                else
                                  Text(
                                    isEng ? 'Valid full activation' : 'تفعيل نشط وساري',
                                    style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                  ),
                              ],
                            ),
                          );

                          final machineIdBox = Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF111827) : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: isDark ? const Color(0xFF374151) : Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEng ? 'Machine ID Code' : 'معرّف هذا الجهاز (Machine ID):',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isDark ? const Color(0xFF1F2937) : Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: isDark ? const Color(0xFF4B5563) : Colors.grey.shade300),
                                        ),
                                        child: SelectableText(
                                          _licenseInfo?.machineId ?? '...',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            letterSpacing: 1.1,
                                            color: isDark ? Colors.white : Colors.black87,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: isEng ? 'Copy Machine ID' : 'نسخ معرّف الجهاز',
                                      icon: Icon(Icons.copy_rounded, size: 18, color: isDark ? Colors.grey.shade300 : Colors.black87),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () {
                                        if (_licenseInfo?.machineId != null) {
                                          Clipboard.setData(ClipboardData(text: _licenseInfo!.machineId));
                                          TopNotification.showSuccess(context, 'تم نسخ معرّف الجهاز بنجاح!');
                                        }
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () async {
                                      await showDialog(
                                        context: context,
                                        builder: (ctx) => const Dialog(
                                          backgroundColor: Colors.transparent,
                                          child: LicenseActivationScreen(isModalDialog: true),
                                        ),
                                      );
                                      _loadLicenseInfo();
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isDark ? const Color(0xFF4338CA) : Colors.indigo,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    icon: const Icon(Icons.vpn_key_rounded, size: 16),
                                    label: Text(
                                      isEng ? 'Renew / Enter License Key' : 'تجديد أو إدخال كود الاشتراك 🔑',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                remainingDaysBox,
                                const SizedBox(height: 10),
                                machineIdBox,
                              ],
                            );
                          }

                          return Row(
                            children: [
                              Expanded(flex: 5, child: remainingDaysBox),
                              const SizedBox(width: 12),
                              Expanded(flex: 5, child: machineIdBox),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Maintenance & Technical Support Card
            Card(
              elevation: 2,
              color: isDark ? const Color(0xFF1F2937) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.teal.withValues(alpha: isDark ? 0.25 : 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.handyman_rounded, color: isDark ? const Color(0xFF2DD4BF) : Colors.teal, size: 18),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isEng ? 'Maintenance & Technical Support' : 'طلب الصيانة والدعم الفني',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 20, color: isDark ? const Color(0xFF374151) : Colors.grey.shade300),
                    Text(
                      isEng
                          ? 'For technical support, software maintenance, system setup, or license renewals, contact us directly:'
                          : 'لطلب الصيانة الفنية الفورية، الاستفسارات، تحديثات النظام، أو تجديد التراخيص، يرجى التواصل معنا عبر الرقم المعتمد أدناه:',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700, height: 1.3),
                    ),
                    const SizedBox(height: 12),

                    // Main Phone Contact Container
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF132A2F) : Colors.teal.shade50.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: isDark ? Colors.teal.shade700 : Colors.teal.shade200),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 620;

                          final phoneInfo = Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.teal.shade800 : Colors.teal,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.phone_in_talk_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isEng ? 'Maintenance & Support Line' : 'رقم طلب الصيانة والدعم المعتمد',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? const Color(0xFF2DD4BF) : Colors.teal.shade900,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        maintenancePhone,
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color: isDark ? Colors.white : Colors.black87,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isEng ? 'Available 24/7 for support & inquiries' : 'خدمة الصيانة متوفرة طوال أيام الأسبوع لخدمتكم',
                                      style: TextStyle(fontSize: 10.5, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );

                          final actionButtons = Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(const ClipboardData(text: maintenancePhone));
                                  TopNotification.showSuccess(context, 'تم نسخ رقم هاتف الصيانة ($maintenancePhone)');
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                                  foregroundColor: isDark ? const Color(0xFF2DD4BF) : Colors.teal.shade900,
                                  elevation: 1,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(color: isDark ? Colors.teal.shade700 : Colors.teal.shade300),
                                  ),
                                ),
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: Text(
                                  isEng ? 'Copy' : 'نسخ الرقم',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => _openWhatsApp(maintenancePhone),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF25D366),
                                  foregroundColor: Colors.white,
                                  elevation: 1,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                                label: const Text(
                                  'واتساب',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => _openPhoneCall(maintenancePhone),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isDark ? const Color(0xFF0F766E) : Colors.teal.shade700,
                                  foregroundColor: Colors.white,
                                  elevation: 1,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: const Icon(Icons.call, size: 16),
                                label: Text(
                                  isEng ? 'Call' : 'اتصال',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                            ],
                          );

                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                phoneInfo,
                                const SizedBox(height: 12),
                                actionButtons,
                              ],
                            );
                          }

                          return Row(
                            children: [
                              Expanded(child: phoneInfo),
                              const SizedBox(width: 12),
                              actionButtons,
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
