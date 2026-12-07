import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../auth/auth_provider.dart';
import '../auth/login_screen.dart';
import '../cashier/cashier_screen.dart';
import '../categories/categories_screen.dart';
import '../debts/debts_screen.dart';
import '../day_closing/presentation/day_closing_screen.dart';
import '../inventory/presentation/inventory_screen.dart';
import '../payroll/payroll_screen.dart';
import '../products/presentation/products_screen.dart';
import '../products/products_provider.dart';
import '../purchases/purchases_screen.dart';
import '../treasury/other_expenses_screen.dart';
import '../treasury/treasury_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/settings_provider.dart';
import '../tables/tables_screen.dart';
import '../tables/open_sales_screen.dart';
import '../users/users_screen.dart';
import 'home_operation_screen.dart';
import '../../services/local_server_service.dart';
import '../settings/sync_qr_widget.dart';
import '../tables/tables_provider.dart';
import '../orders/orders_provider.dart';
import '../../core/widgets/manager_auth_dialog.dart';
import '../../core/services/license_service.dart';
import '../../core/services/print_service.dart';
import '../../core/widgets/top_notification.dart';
import '../license/license_activation_screen.dart';
import '../management/management_hub_screen.dart';



class DashboardLayout extends StatefulWidget {
  const DashboardLayout({super.key});

  @override
  State<DashboardLayout> createState() => _DashboardLayoutState();
}

class _DashboardLayoutState extends State<DashboardLayout> with WindowListener {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int selectedIndex = 0;
  bool _initialModeSet = false;
  String? _lastKnownHomeMode;
  late final AppLifecycleListener _lifecycleListener;
  LicenseInfo? _licenseInfo;
  bool _isFullscreen = false;

  int _getHomeIndex(SettingsProvider settings) {
    switch (settings.homeScreenMode) {
      case 'tables':
        return 1;
      case 'cashier':
        return 2;
      case 'both':
      default:
        return 0;
    }
  }

  Future<void> _openGlobalCashDrawer() async {
    final settings = context.read<SettingsProvider>();
    TopNotification.showInfo(context, '🔑 جاري إرسال إشارة فتح درج النقدية...');
    final success = await PrintService.openCashDrawer(settings);
    if (!mounted) return;
    if (success) {
      TopNotification.showSuccess(context, '🔑 تم إرسال إشارة فتح درج النقدية للطابعة بنجاح!');
    } else {
      TopNotification.showWarning(context, '⚠️ تعذر إرسال إشارة فتح الدرج! يرجى التأكد من اختيار طابعة الكاشير في الإعدادات وفحص التوصيلات.');
    }
  }

  void _toggleFullscreen() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      try {
        final current = await windowManager.isFullScreen();
        if (current) {
          await windowManager.setFullScreen(false);
          await windowManager.unmaximize();
          await windowManager.setSize(const Size(1100, 750));
          await windowManager.center();
          if (mounted) {
            setState(() {
              _isFullscreen = false;
            });
          }
        } else {
          await windowManager.setFullScreen(true);
          if (mounted) {
            setState(() {
              _isFullscreen = true;
            });
          }
        }
      } catch (e) {
        debugPrint('windowManager toggle error: $e');
      }
    } else {
      setState(() {
        _isFullscreen = !_isFullscreen;
      });
      if (_isFullscreen) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
    }
  }

  Widget _buildScaledPage(Widget page, double scale) {
    if (scale == 1.0) return page;
    if (scale == 0.0) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final minW = constraints.maxWidth < 1280 ? 1280.0 : constraints.maxWidth;
          final minH = constraints.maxHeight < 720 ? 720.0 : constraints.maxHeight;
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: minW,
              height: minH,
              child: page,
            ),
          );
        },
      );
    }
    return Transform.scale(
      scale: scale,
      alignment: Alignment.topCenter,
      child: page,
    );
  }

  bool _openedFromHome = false;
  late final List<Widget> pages;

  void _navigateToPage(int index, {bool fromHome = false}) {
    context.read<ProductsProvider>().selectCategory(null);
    context.read<ProductsProvider>().setSearchQuery('');
    setState(() {
      selectedIndex = index;
      _openedFromHome = fromHome;
    });
  }

  @override
  void initState() {
    super.initState();
    pages = [
      HomeOperationScreen(
        onNavigate: (index) => _navigateToPage(index, fromHome: true),
      ),
      TablesScreen(
        onBack: () => _navigateToPage(_getHomeIndex(context.read<SettingsProvider>())),
        onOrderCompleted: () {
          if (_openedFromHome) {
            _navigateToPage(_getHomeIndex(context.read<SettingsProvider>()));
          }
        },
      ),
      CashierScreen(
        onOpenMenu: () => _scaffoldKey.currentState?.openDrawer(),
        onBack: () => _navigateToPage(_getHomeIndex(context.read<SettingsProvider>())),
        onOrderCompleted: () {
          if (_openedFromHome) {
            _navigateToPage(_getHomeIndex(context.read<SettingsProvider>()));
          }
        },
      ),
      ProductsScreen(onBack: () => _navigateToPage(14)),
      CategoriesScreen(onBack: () => _navigateToPage(14)),
      InventoryScreen(onBack: () => _navigateToPage(14)),
      PurchasesScreen(onBack: () => _navigateToPage(14)),
      const OtherExpensesScreen(),
      UsersScreen(onBack: () => _navigateToPage(14)),
      const DebtsScreen(),
      PayrollScreen(onBack: () => _navigateToPage(14)),
      ReportsScreen(onBack: () => _navigateToPage(14)),
      const SettingsScreen(),
      const DayClosingScreen(),
      ManagementHubScreen(
        onNavigate: _navigateToPage,
      ),
      const TreasuryScreen(),
      OpenSalesScreen(
        onOpenMenu: () => _scaffoldKey.currentState?.openDrawer(),
        onBack: () => _navigateToPage(_getHomeIndex(context.read<SettingsProvider>())),
        onNavigate: _navigateToPage,
      ),
    ];

    _lifecycleListener = AppLifecycleListener(
      onExitRequested: _handleExitRequested,
    );

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      windowManager.addListener(this);
      windowManager.isFullScreen().then((isFS) {
        if (mounted) setState(() => _isFullscreen = isFS);
      }).catchError((_) {});
    }

    // Start POS local network server for Waiter Mobile App
    LocalServerService.instance.startServer();
    LocalServerService.instance.setTableUpdateCallback(() {
      if (mounted) {
        context.read<TablesProvider>().loadTables();
        context.read<OrdersProvider>().loadOrders();
      }
    });

    _checkLicenseStatus();
  }

  Future<void> _checkLicenseStatus() async {
    final info = await LicenseService.instance.initAndGetLicenseInfo();
    if (!mounted) return;
    setState(() {
      _licenseInfo = info;
    });

    if (info.isExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => LicenseActivationScreen(
            isModalDialog: true,
            onActivated: () {
              _checkLicenseStatus();
            },
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      windowManager.removeListener(this);
    }
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() {
    if (mounted) setState(() => _isFullscreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (mounted) setState(() => _isFullscreen = false);
  }

  @override
  void onWindowMaximize() async {
    try {
      await windowManager.setFullScreen(true);
    } catch (_) {}
  }

  @override
  void onWindowUnmaximize() async {
    try {
      await windowManager.setFullScreen(false);
    } catch (_) {}
  }

  Future<AppExitResponse> _handleExitRequested() async {
    final isEng = context.read<SettingsProvider>().isEnglish;
    final shouldExit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.power_settings_new_rounded, color: Colors.red, size: 30),
            const SizedBox(width: 10),
            Text(isEng ? 'Confirm Exit Application' : 'تأكيد إغلاق البرنامج', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          isEng
              ? 'Are you sure you want to exit the application completely?'
              : 'هل أنت تأكد من رغبتك في إغلاق وخروج البرنامج بالكامل؟',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isEng ? 'No (Cancel)' : 'لا (إلغاء الإغلاق)', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade800,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isEng ? 'Yes, Exit App' : 'نعم، إغلاق البرنامج', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (shouldExit == true) {
      SystemNavigator.pop();
      exit(0);
    }

    return (shouldExit == true) ? AppExitResponse.exit : AppExitResponse.cancel;
  }



  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final settings = context.watch<SettingsProvider>();
    final isEng = settings.isEnglish;

    // Adapt initial or active screen according to user's configured homeScreenMode
    if (!_initialModeSet && !settings.isLoading) {
      selectedIndex = _getHomeIndex(settings);
      _initialModeSet = true;
      _lastKnownHomeMode = settings.homeScreenMode;
    } else if (_lastKnownHomeMode != null && _lastKnownHomeMode != settings.homeScreenMode) {
      _lastKnownHomeMode = settings.homeScreenMode;
      if ([0, 1, 2].contains(selectedIndex)) {
        selectedIndex = _getHomeIndex(settings);
      }
    }

    // 1. Check if user is logged in. If not, show LoginScreen
    if (!authProvider.isLoggedIn) {
      _initialModeSet = false;
      return const LoginScreen();
    }

    final currentScale = context.watch<SettingsProvider>().screenScale;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f11): _toggleFullscreen,
        const SingleActivator(LogicalKeyboardKey.keyD, control: true): _openGlobalCashDrawer,
        const SingleActivator(LogicalKeyboardKey.keyD, meta: true): _openGlobalCashDrawer,
      },
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _confirmExitApp(context);
          },
          child: Scaffold(
            key: _scaffoldKey,
            drawer: Drawer(
              child: Column(
                children: [
                  DrawerHeader(
                    decoration: BoxDecoration(
                      color: Theme.of(context).primaryColor,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.storefront, size: 44, color: Colors.white),
                          const SizedBox(height: 8),
                          const Text(
                            "CASHBOX POS",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "${authProvider.currentUserName} (${isEng ? (authProvider.currentUserRole == 'مدير' ? 'Manager' : (authProvider.currentUserRole == 'كابتن الصالة' ? 'Floor Captain' : (authProvider.currentUserRole == 'كاشير' ? 'Cashier' : authProvider.currentUserRole))) : authProvider.currentUserRole})",
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Consumer<SettingsProvider>(
                      builder: (context, settings, _) {
                        final isEnglish = settings.isEnglish;
                        return ListView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: [
                            _buildDrawerTile(0, Icons.home_outlined, Icons.home, isEnglish ? "Home" : "الرئيسية"),
                            _buildDrawerTile(16, Icons.receipt_long_outlined, Icons.receipt_long_rounded, isEnglish ? "Open Sales" : "المبيعات المفتوحة"),
                            _buildDrawerTile(15, Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, isEnglish ? "Treasury" : "الخزينة"),
                            _buildDrawerTile(7, Icons.receipt_long_outlined, Icons.receipt_long, isEnglish ? "Other Expenses" : "مصاريف أخرى"),
                            _buildDrawerTile(9, Icons.request_quote_outlined, Icons.request_quote, isEnglish ? "Debts Log" : "سجل الديون"),
                            _buildDrawerTile(14, Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, isEnglish ? "Management" : "الإدارة"),

                            const Divider(height: 16),
                            _buildDrawerTile(12, Icons.settings_outlined, Icons.settings, isEnglish ? "Settings" : "الإعدادات"),
                            _buildDrawerTile(13, Icons.lock_clock_outlined, Icons.lock_clock, isEnglish ? "Day Closing" : "إغلاق اليوم"),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            appBar: (selectedIndex == 2 || selectedIndex == 16)
                ? null
                : AppBar(
              automaticallyImplyLeading: false,
              titleSpacing: 12,
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // === 1. RIGHT SIDE: Menu Drawer + Active User Badge ===
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Builder(
                        builder: (context) => IconButton(
                          icon: const Icon(Icons.menu, size: 28, color: Colors.white),
                          tooltip: isEng ? 'Main Menu' : 'القائمة الرئيسية',
                          onPressed: () => Scaffold.of(context).openDrawer(),
                        ),
                      ),
                      if (selectedIndex == 1 && settings.homeScreenMode == 'both') ...[
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _navigateToPage(0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white30),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.home_rounded, size: 16, color: Colors.white),
                                const SizedBox(width: 5),
                                Text(
                                  isEng ? 'Home' : 'الرئيسية',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if ([3, 4, 5, 6, 8, 10, 11].contains(selectedIndex)) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _navigateToPage(14, fromHome: false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white30),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.arrow_back_rounded, size: 16, color: Colors.white),
                                const SizedBox(width: 5),
                                Text(
                                  isEng ? 'Management Hub' : 'لوحة الإدارة',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.person, size: 16, color: Colors.white),
                            const SizedBox(width: 6),
                            Text(
                              "${authProvider.currentUserName} (${isEng ? (authProvider.currentUserRole == 'مدير' ? 'Manager' : (authProvider.currentUserRole == 'كابتن الصالة' ? 'Floor Captain' : (authProvider.currentUserRole == 'كاشير' ? 'Cashier' : authProvider.currentUserRole))) : authProvider.currentUserRole})",
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // === 2. CENTER SIDE: Waiter App Sync + License Status ===
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => const SyncQrDialog(),
                          );
                        },
                        icon: const Icon(Icons.wifi_tethering_rounded, color: Colors.white, size: 18),
                        label: Text(
                          isEng ? 'Sync Waiter 📱' : 'ربط النادل 📱',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          elevation: 2,
                        ),
                      ),

                      if (_licenseInfo != null) ...[
                        const SizedBox(width: 10),
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LicenseActivationScreen(
                                  onActivated: () => _checkLicenseStatus(),
                                ),
                              ),
                            );
                            _checkLicenseStatus();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: _licenseInfo!.isActivated
                                  ? Colors.green.shade800
                                  : (_licenseInfo!.isExpired ? Colors.red.shade800 : Colors.amber.shade900),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white30),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _licenseInfo!.isActivated
                                      ? Icons.verified_user
                                      : (_licenseInfo!.isExpired ? Icons.lock : Icons.hourglass_top),
                                  color: Colors.white,
                                  size: 15,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _licenseInfo!.isActivated
                                      ? (isEng ? 'Annual (${_licenseInfo!.daysRemaining}d)' : 'اشتراك سنوي (${_licenseInfo!.daysRemaining} يوم)')
                                      : (_licenseInfo!.isExpired
                                          ? (isEng ? 'Expired 🔒' : 'منتهي 🔒')
                                          : (isEng ? 'Trial (${_licenseInfo!.daysRemaining}d)' : 'تجريبي (متبقي ${_licenseInfo!.daysRemaining} يوم)')),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // === 3. LEFT SIDE: Clock + Zoom Controls + Fullscreen + Logout + Exit ===
                  Flexible(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Clock
                          StreamBuilder(
                            stream: Stream.periodic(const Duration(seconds: 1)),
                            builder: (context, snapshot) {
                              final now = TimeOfDay.now();
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white12,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.access_time_rounded, size: 15, color: Colors.white),
                                    const SizedBox(width: 6),
                                    Text(
                                      now.format(context),
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),


                          const SizedBox(width: 6),

                          // Fullscreen Toggle
                          IconButton(
                            icon: Icon(
                              _isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                            tooltip: isEng
                                ? (_isFullscreen ? 'Restore Window (Exit Full Screen)' : 'Full Screen')
                                : (_isFullscreen ? 'استعادة النافذة (إلغاء ملء الشاشة)' : 'تكبير ملء الشاشة'),
                            onPressed: _toggleFullscreen,
                          ),

                          // Logout
                          IconButton(
                            icon: const Icon(Icons.logout, color: Colors.white, size: 22),
                            tooltip: isEng ? 'Logout' : 'تسجيل الخروج',
                            onPressed: () => _confirmLogout(context, authProvider),
                          ),

                          // Exit App
                          IconButton(
                            icon: const Icon(Icons.power_settings_new_rounded, color: Colors.redAccent, size: 24),
                            tooltip: isEng ? 'Exit Application' : 'إغلاق البرنامج بالكامل',
                            onPressed: () => _confirmExitApp(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              actions: const [],
            ),
            body: _buildScaledPage(pages[selectedIndex], currentScale),
          ),
        ),
      ),
    );
  }

  String? _getPermissionKeyForIndex(int index) {
    switch (index) {
      case 3:
        return 'perm_cashier_access_products';
      case 4:
        return 'perm_cashier_access_categories';
      case 5:
        return 'perm_cashier_access_inventory';
      case 6:
        return 'perm_cashier_access_purchases';
      case 7:
        return 'perm_cashier_access_settings';
      case 8:
        return 'perm_cashier_access_settings';
      case 9:
        return 'perm_cashier_access_debts';
      case 10:
        return 'perm_cashier_access_settings';
      case 11:
        return 'perm_cashier_access_reports';
      case 12:
        return 'perm_cashier_access_settings';
      case 13:
        return 'perm_cashier_access_day_closing';
      case 15:
        return 'perm_cashier_access_settings';
      default:
        return null;
    }
  }

  Widget _buildDrawerTile(int index, IconData icon, IconData selectedIcon, String label) {
    final settingsProvider = context.watch<SettingsProvider>();
    final homeIndex = _getHomeIndex(settingsProvider);
    final isSelected = (index == 0)
        ? (selectedIndex == homeIndex)
        : (selectedIndex == index && (index != homeIndex || settingsProvider.homeScreenMode == 'both')) ||
            (index == 14 && [3, 4, 5, 6, 8, 10, 11].contains(selectedIndex));
    final primaryColor = settingsProvider.primaryColor;
    final authProvider = context.watch<AuthProvider>();
    final permKey = _getPermissionKeyForIndex(index);
    final isCashier = !authProvider.isManager;
    final isRestricted = isCashier && permKey != null && !authProvider.hasPermission(context, permKey);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedTextColor = isDark ? Colors.white.withValues(alpha: 0.9) : Colors.black87;
    final unselectedIconColor = isDark ? Colors.white70 : Colors.grey[700];
    final activeTextColor = isDark ? Colors.white : primaryColor;
    final activeIconColor = isDark ? Colors.white : primaryColor;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2.5),
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? primaryColor.withValues(alpha: 0.28) : primaryColor.withValues(alpha: 0.12))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(
                  color: primaryColor,
                  width: 2.0,
                )
              : null,
          boxShadow: isSelected && isDark
              ? [
                  BoxShadow(
                    color: primaryColor.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            dense: true,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: Icon(
              isSelected ? selectedIcon : icon,
              color: isRestricted
                  ? (isDark ? Colors.grey[600] : Colors.grey[400])
                  : (isSelected ? activeIconColor : unselectedIconColor),
              size: 24,
            ),
            title: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isRestricted
                    ? (isDark ? Colors.grey[600] : Colors.grey[500])
                    : (isSelected ? activeTextColor : unselectedTextColor),
              ),
            ),
            trailing: isSelected
                ? Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 14,
                    color: activeTextColor,
                  )
                : (isRestricted ? const Icon(Icons.lock_outline, size: 18, color: Colors.orange) : null),
            onTap: () async {
              Navigator.pop(context);
              if (isRestricted) {
                final authorized = await ManagerAuthDialog.show(
                  context,
                  title: 'إذن المدير مطلوب 🔒',
                  reason: 'الدخول إلى شاشة ($label) محصورة أو تتطلب موافقة وإذن المدير',
                );
                if (!authorized) return;
                if (!mounted) return;
              }

              final targetIndex = (index == 0) ? _getHomeIndex(context.read<SettingsProvider>()) : index;
              _navigateToPage(targetIndex, fromHome: false);
            },
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext parentContext, AuthProvider authProvider) {
    final isEng = parentContext.read<SettingsProvider>().isEnglish;
    showDialog(
      context: parentContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.logout_rounded, color: Colors.orange, size: 28),
            const SizedBox(width: 10),
            Text(isEng ? 'Confirm Logout' : 'تأكيد تسجيل الخروج', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          isEng
              ? 'Are you sure you want to log out and return to login screen?'
              : 'هل أنت تأكد من رغبتك في تسجيل الخروج من النظام والعودة لشاشة الدخول؟',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(isEng ? 'No (Cancel)' : 'كلا (إلغاء)', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              authProvider.logout();
            },
            child: Text(isEng ? 'Yes, Log Out' : 'نعم، تسجيل الخروج', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmExitApp(BuildContext parentContext) {
    _handleExitRequested();
  }
}
