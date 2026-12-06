import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/top_notification.dart';
import '../../../../core/services/print_service.dart';
import '../../../models/daily_treasury.dart';
import '../../auth/auth_provider.dart';
import '../../orders/orders_provider.dart';
import '../../settings/settings_provider.dart';
import '../../shifts/shifts_provider.dart';
import '../../tables/tables_provider.dart';
import '../../payroll/payroll_provider.dart';
import '../../purchases/purchases_provider.dart';
import '../../treasury/treasury_provider.dart';

class DayClosingScreen extends StatefulWidget {
  const DayClosingScreen({super.key});

  @override
  State<DayClosingScreen> createState() => _DayClosingScreenState();
}

class _DayClosingScreenState extends State<DayClosingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<OrdersProvider>().loadOrders();
        context.read<ShiftsProvider>().loadCurrentShift();
        context.read<TreasuryProvider>().loadTreasuryRecords();
        context.read<TreasuryProvider>().loadActiveOtherExpenses();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final currencySym = settingsProvider.currencySymbol;
    final isEng = settingsProvider.isEnglish;
    final isDark = settingsProvider.isDarkMode;
    final ordersProvider = context.watch<OrdersProvider>();
    final shiftsProvider = context.watch<ShiftsProvider>();
    final authProvider = context.watch<AuthProvider>();

    final totalInflow = ordersProvider.currentShiftSalesTotal;
    final fullTodayCount = ordersProvider.fullTodayOrdersCount;
    final currentShiftCount = ordersProvider.currentShiftCompletedOrders.length;
    final isShiftOpen = shiftsProvider.currentShift != null && shiftsProvider.currentShift!.isOpen;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_clock, size: 26),
            const SizedBox(width: 10),
            Text(isEng ? 'Day Closing & Treasury' : 'إغلاق اليوم والخزينة', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Info Card
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
                  ),
                  color: isDark ? const Color(0xFF1E293B) : AppColors.primary,
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: isDark ? Colors.blueGrey.shade800 : Colors.white24,
                          child: const Icon(Icons.today, size: 36, color: Colors.white),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEng ? 'Shift Start Date: ${ordersProvider.currentShiftFirstInvoiceDate}' : 'تاريخ بداية الشيفت (أول فاتورة): ${ordersProvider.currentShiftFirstInvoiceDate}',
                                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isEng ? 'Shift Status: ${isShiftOpen ? "Open & Active ✅" : "Closed 🔒"} | User: ${authProvider.currentUserName}' : 'حالة الشيفت الحالي: ${isShiftOpen ? "مفتوح ومستمر ✅" : "مغلق 🔒"} | المنفذ: ${authProvider.currentUserName}',
                                style: TextStyle(color: isDark ? Colors.grey.shade300 : Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Stats Overview Row (Total Inflow, Orders Count)
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricCard(
                        title: isEng ? 'Total Inflow' : 'الوارد الكلي',
                        value: '${totalInflow.toStringAsFixed(0)} $currencySym',
                        icon: Icons.payments,
                        color: Colors.green.shade700,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildMetricCard(
                        title: isEng ? 'Completed Invoices' : 'فواتير اليوم',
                        value: isEng ? '$fullTodayCount Invoices' : '$fullTodayCount ($currentShiftCount بالشيفت)',
                        icon: Icons.receipt_long,
                        color: Colors.blue.shade700,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 30),

                Text(
                  isEng ? 'Day Closing & Treasury Action:' : 'تصفية الخزينة وإغلاق اليوم:',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                ),
                const SizedBox(height: 14),

                // Main Integrated EOD & Treasury Action Card
                Card(
                  elevation: 4,
                  color: isDark ? const Color(0xFF1F2937) : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(22.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.deepOrange.shade900.withValues(alpha: 0.3) : Colors.deepOrange.shade50,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.lock_reset_rounded, size: 40, color: isDark ? const Color(0xFFFF8A65) : Colors.deepOrange.shade800),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEng ? 'Close Day & Settlement' : 'إغلاق اليوم وتصفية الخزينة والشيفت',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? const Color(0xFFFF8A65) : Colors.deepOrange.shade900),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isEng ? 'Saves treasury records, settles the shift, and performs automatic database backup to target folder.' : 'عند الضغط، تظهر شاشة الخزينة لتأكيد الوارد الكلي والمصروف وتصفية الخزينة وإغلاق اليوم رسمياً.',
                                style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                              ),
                              const SizedBox(height: 16),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.deepOrange.shade800,
                                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    elevation: 3,
                                  ),
                                  onPressed: () => _showIntegratedDayClosingDialog(
                                    context,
                                    totalInflow,
                                    currentShiftCount,
                                    authProvider.currentUserName,
                                    shiftsProvider,
                                  ),
                                  icon: const Icon(Icons.arrow_forward_ios, size: 18, color: Colors.white),
                                  label: Text(
                                    isEng ? 'Close Day & Shift Now' : 'إغلاق اليوم وتصفية الشيفت',
                                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool isDark = false,
  }) {
    return Card(
      elevation: 2,
      color: isDark ? const Color(0xFF1F2937) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.2 : 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.grey, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _printDailyClosingReceipt(
    BuildContext context,
    double incomeVal,
    double expenseVal,
    double netIncomeVal,
    int todayOrdersCount,
    String userName,
    String? notes, {
    bool? includeSoldItems,
  }) async {
    final settingsProvider = context.read<SettingsProvider>();
    final ordersProvider = context.read<OrdersProvider>();
    final treasuryProvider = context.read<TreasuryProvider>();
    final payrollProvider = context.read<PayrollProvider>();
    final purchasesProvider = context.read<PurchasesProvider>();

    await treasuryProvider.loadActiveOtherExpenses();
    await purchasesProvider.loadAllData();
    await payrollProvider.loadPayrollData();

    final currencySym = settingsProvider.currencySymbol;

    final firstInvoiceTime = ordersProvider.currentShiftFirstInvoiceDate;
    final closingTime = DateTime.now().toIso8601String().length >= 16
        ? DateTime.now().toIso8601String().substring(0, 16).replaceAll('T', ' ')
        : DateTime.now().toIso8601String();

    final completedOrders = ordersProvider.currentShiftCompletedOrders;
    final totalDiscounts = completedOrders.fold(0.0, (sum, o) => sum + o.discountAmount);

    final cardSales = completedOrders.where((o) => o.paymentMethod == 'CARD').fold(0.0, (sum, o) => sum + o.total);
    final debtSales = completedOrders.where((o) => o.paymentMethod == 'CREDIT' || o.paymentMethod == 'DEBT').fold(0.0, (sum, o) => sum + o.total);

    final refundedOrders = ordersProvider.currentShiftRefundedOrders;
    final refundedCount = refundedOrders.length;
    final refundedTotal = refundedOrders.fold(0.0, (sum, o) => sum + o.total);

    final cancelledOrders = ordersProvider.currentShiftCancelledOrders;
    final cancelledCount = cancelledOrders.length;
    final cancelledTotal = cancelledOrders.fold(0.0, (sum, o) => sum + o.total);

    // 1. Calculate Purchases / Materials Cost for shift date
    final reportDate = firstInvoiceTime.length >= 10 ? firstInvoiceTime.substring(0, 10) : DateTime.now().toIso8601String().substring(0, 10);
    final filteredPurchases = purchasesProvider.purchases.where((p) {
      final dateStr = p.createdAt.length >= 10 ? p.createdAt.substring(0, 10) : p.createdAt;
      return dateStr == reportDate;
    }).toList();
    final purchasesCost = filteredPurchases.fold(0.0, (sum, p) => sum + p.totalAmount);

    // 2. Calculate Payroll Expenses for shift date
    final filteredPayments = payrollProvider.payments.where((p) => p.paymentDate == reportDate).toList();
    final salaryExpenses = filteredPayments.fold(0.0, (sum, p) => sum + p.netSalary);

    final totalAllExpenses = purchasesCost + salaryExpenses + expenseVal;
    final finalNetProfit = incomeVal - totalAllExpenses;

    final List<List<String>> customRows = [];

    // 1. General Sales & P&L Comprehensive Summary (الملخص العام والمالي الشامل)
    customRows.add(['الوارد الكلي (إجمالي المبيعات)', '$todayOrdersCount فاتورة', '${incomeVal.toStringAsFixed(0)} $currencySym']);
    if (cardSales > 0) {
      customRows.add(['• المبيعات بالبطاقة (CARD)', '-', '${cardSales.toStringAsFixed(0)} $currencySym']);
    }
    if (debtSales > 0) {
      customRows.add(['• المبيعات بالآجل (DEBT)', '-', '${debtSales.toStringAsFixed(0)} $currencySym']);
    }
    if (totalDiscounts > 0) {
      customRows.add(['إجمالي الخصومات والتخفيضات الممنوحة (-)', '-', '-${totalDiscounts.toStringAsFixed(0)} $currencySym']);
    }
    if (refundedCount > 0) {
      customRows.add(['الفواتير والعمليات المسترجعة', '$refundedCount فاتورة', '-${refundedTotal.toStringAsFixed(0)} $currencySym']);
    }
    if (cancelledCount > 0) {
      customRows.add([
        'الفواتير والعمليات الملغية',
        '$cancelledCount فاتورة',
        '${cancelledTotal.toStringAsFixed(0)} $currencySym',
      ]);
    }

    final lastClosed = ordersProvider.lastClosedTimestamp;
    final deletedCartItems = (lastClosed != null && lastClosed.isNotEmpty)
        ? await ordersProvider.getDeletedCartItems(afterTimestamp: lastClosed)
        : await ordersProvider.getDeletedCartItems();
    final deletedCartTotal = deletedCartItems.fold(0.0, (sum, d) => sum + d.totalAmount);
    customRows.add([
      'المواد المحذوفة من السلة',
      '${deletedCartItems.length} عملية',
      '${deletedCartTotal.toStringAsFixed(0)} $currencySym',
    ]);

    if (purchasesCost > 0) {
      customRows.add(['تكلفة خامات ومشتريات المواد الأولية (-)', '-', '-${purchasesCost.toStringAsFixed(0)} $currencySym']);
    }
    if (salaryExpenses > 0) {
      customRows.add(['رواتب ومستحقات الموظفين المسددة (-)', '-', '-${salaryExpenses.toStringAsFixed(0)} $currencySym']);
    }
    customRows.add([
      'مصاريف أخرى (-)',
      '-',
      expenseVal > 0 ? '-${expenseVal.toStringAsFixed(0)} $currencySym' : '0',
    ]);
    customRows.add(['صافي ربح اليوم النهائي والأخير (=)', '=', '${finalNetProfit.toStringAsFixed(0)} $currencySym']);

    // 2. Itemized Product Sales Breakdown (تفاصيل مبيعات الأصناف والمنتجات المباعة)
    final shouldIncludeSoldItems = includeSoldItems ?? settingsProvider.showSoldItemsInDayClosing;
    if (shouldIncludeSoldItems) {
      final lastClosed = ordersProvider.lastClosedTimestamp;
      final topProducts = (lastClosed != null && lastClosed.isNotEmpty)
          ? await ordersProvider.getTopSellingProducts(afterTimestamp: lastClosed)
          : await ordersProvider.getTopSellingProducts();

      customRows.add(['--- تفاصيل مبيعات الأصناف والمنتجات المباعة ---', '---', '---']);
      if (topProducts.isEmpty) {
        customRows.add(['لا توجد منتجات مباعة اليوم', '0', '0 $currencySym']);
      } else {
        for (var p in topProducts) {
          final qty = p.quantitySold;
          final total = p.totalRevenue;
          final qtyStr = qty % 1 == 0
              ? qty.toInt().toString()
              : qty.toStringAsFixed(3).replaceAll(RegExp(r'([.]*0)(?!.*\d)'), '');
          customRows.add([
            p.productName,
            'كمية: $qtyStr',
            '${total.toStringAsFixed(0)} $currencySym',
          ]);
        }
      }
    }

    if (notes != null && notes.isNotEmpty) {
      customRows.add(['ملاحظات الإغلاق والتصفية', '-', notes]);
    }

    if (deletedCartItems.isNotEmpty) {
      customRows.add(['--- تفاصيل المواد المحذوفة من السلة / الطاولات ---', '---', '---']);
      for (final d in deletedCartItems) {
        final tableLabel = (d.tableName != null && d.tableName!.isNotEmpty) ? ' (${d.tableName})' : '';
        customRows.add([
          '${d.productName}$tableLabel',
          'كمية: ${d.formattedQuantity}',
          '${d.totalAmount.toStringAsFixed(0)} $currencySym',
        ]);
      }
    }

    final success = await PrintService.printReport(
      reportTitle: 'تقرير الملخص العام والمالي الشامل 🔒',
      dateRangeText: closingTime,
      generatedBy: userName,
      totalSales: incomeVal,
      totalExpenses: totalAllExpenses,
      totalOrders: todayOrdersCount,
      netProfit: finalNetProfit,
      firstInvoiceTime: firstInvoiceTime,
      dayClosingTime: closingTime,
      customHeaders: ['البيان / اسم المنتج والفرع', 'التفاصيل / الكمية', 'المبلغ الصافي'],
      customDataRows: customRows,
      settings: settingsProvider,
    );

    if (context.mounted) {
      if (success) {
        TopNotification.showSuccess(context, '🖨️ تم إرسال التقرير الشامل والمفصل للطابعة بنجاح!');
      } else {
        TopNotification.showError(context, '⚠️ تعذر الطباعة المباشرة، يرجى التحقق من إعدادات الطابعة');
      }
    }
  }

  // Integrated Day Closing & Treasury Dialog (الخزينة المدمجة داخل إغلاق اليوم)
  void _showIntegratedDayClosingDialog(
    BuildContext context,
    double defaultIncome,
    int todayOrdersCount,
    String userName,
    ShiftsProvider shiftsProvider,
  ) {
    final currencySym = context.read<SettingsProvider>().currencySymbol;
    final incomeController = TextEditingController(text: defaultIncome.toStringAsFixed(0));
    final notesController = TextEditingController();
    bool includeSoldItems = context.read<SettingsProvider>().showSoldItemsInDayClosing;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = context.watch<SettingsProvider>().isDarkMode;
            final treasuryProvider = context.watch<TreasuryProvider>();
            final incomeVal = double.tryParse(incomeController.text.trim()) ?? 0.0;
            final expenseVal = treasuryProvider.totalActiveOtherExpenses;
            final netIncomeVal = incomeVal - expenseVal;

            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
              ),
              title: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: isDark ? Colors.deepOrange.shade900.withValues(alpha: 0.4) : Colors.deepOrange.shade100,
                    child: Icon(Icons.lock_reset_rounded, color: isDark ? const Color(0xFFFF8A65) : Colors.deepOrange.shade800),
                  ),
                  const SizedBox(width: 12),
                  Text('تصفية الخزينة وإغلاق اليوم', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: isDark ? Colors.white : Colors.black87)),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF2C2216) : Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isDark ? Colors.orange.shade800 : Colors.orange.shade200),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'تاريخ أول فاتورة: ${context.read<OrdersProvider>().currentShiftFirstInvoiceDate}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? const Color(0xFFFDBA74) : Colors.black87),
                            ),
                            Text(
                              'الفواتير: $todayOrdersCount | المنفذ: $userName',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? const Color(0xFFFDBA74) : Colors.black87),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 1. الوارد الكلي اليومي
                      TextField(
                        controller: incomeController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: isDark ? const Color(0xFF34D399) : Colors.green.shade900,
                        ),
                        decoration: InputDecoration(
                          labelText: 'الوارد الكلي اليومي (إجمالي المبيعات) *',
                          labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? const Color(0xFF6EE7B7) : Colors.green.shade800),
                          prefixIcon: Icon(Icons.add_card, color: isDark ? const Color(0xFF34D399) : Colors.green, size: 28),
                          suffixStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? const Color(0xFF6EE7B7) : Colors.green.shade800),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: isDark ? const Color(0xFF059669) : Colors.green.shade300),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: isDark ? const Color(0xFF34D399) : Colors.green, width: 2),
                          ),
                          suffixText: currencySym,
                          filled: true,
                          fillColor: isDark ? const Color(0xFF0F291E) : Colors.green.shade50.withValues(alpha: 0.5),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),

                      const SizedBox(height: 14),

                      // ملاحظات اختياري
                      TextField(
                        controller: notesController,
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                        decoration: InputDecoration(
                          labelText: 'ملاحظات وتفاصيل الإغلاق (اختياري)',
                          labelStyle: TextStyle(color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                          prefixIcon: Icon(Icons.note_alt_outlined, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: isDark ? const Color(0xFF4B5563) : Colors.grey.shade400),
                          ),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF111827) : Colors.transparent,
                        ),
                      ),

                      const SizedBox(height: 10),

                      CheckboxListTile(
                        value: includeSoldItems,
                        onChanged: (val) => setDialogState(() => includeSoldItems = val ?? false),
                        title: Text(
                          'تضمين تفاصيل المواد المباعة في التقرير المطبوع',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87),
                        ),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                    side: BorderSide(color: isDark ? const Color(0xFF4B5563) : Colors.grey.shade400),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء (إبقاء اليوم مفتوحاً)'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? const Color(0xFF60A5FA) : Colors.blue.shade900,
                    side: BorderSide(color: isDark ? const Color(0xFF3B82F6) : Colors.blue.shade700, width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _printDailyClosingReceipt(
                    context,
                    incomeVal,
                    expenseVal,
                    netIncomeVal,
                    todayOrdersCount,
                    userName,
                    notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                    includeSoldItems: includeSoldItems,
                  ),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: const Text('طباعة التقرير اليومي 🖨️', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange.shade800,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    final tablesProvider = context.read<TablesProvider>();
                    final ordersProvider = context.read<OrdersProvider>();
                    final treasuryProvider = context.read<TreasuryProvider>();
                    final shiftsProvider = context.read<ShiftsProvider>();
                    final settingsProvider = context.read<SettingsProvider>();

                    await tablesProvider.loadTables();
                    await ordersProvider.cleanOrphanedOpenTableOrders();

                    final activeTables = tablesProvider.tables.where((t) => t.status == 1).toList();
                    final openTableOrders = ordersProvider.orders.where((o) => o.status == 'OPEN' && o.tableId != null && activeTables.any((t) => t.id == o.tableId)).toList();

                    if (activeTables.isNotEmpty || openTableOrders.isNotEmpty) {
                      if (!context.mounted) return;
                      showDialog(
                        context: context,
                        builder: (dialogCtx) => AlertDialog(
                          backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
                          ),
                          title: Row(
                            children: [
                              const Icon(Icons.table_restaurant_rounded, color: Colors.red, size: 30),
                              const SizedBox(width: 10),
                              Text(
                                '🚫 لا يمكن إغلاق اليوم!',
                                style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? const Color(0xFFF87171) : Colors.red, fontSize: 18),
                              ),
                            ],
                          ),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'لا يمكن تصفية وإغلاق اليوم لأن هناك طاولات مشغولة لم يتم تسديد فواتيرها بعد!\n\nيرجى إتمام دفع وتسديد فواتير جميع الطاولات في الكاشير أولاً.',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isDark ? Colors.grey.shade200 : Colors.black87),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF3A1A1A) : Colors.red.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: isDark ? Colors.red.shade900 : Colors.red.shade200),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.info_outline, color: Colors.red, size: 20),
                                        const SizedBox(width: 6),
                                        Text(
                                          'الطاولات المشغولة حالياً (${activeTables.length} طاولات):',
                                          style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? const Color(0xFFFCA5A5) : Colors.red.shade900, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      activeTables.isNotEmpty
                                          ? activeTables.map((t) => '• ${t.name} (سعة ${t.capacity} أفراد)').join('\n')
                                          : '• توجد طلبات معلقة مفتوحة على الطاولات',
                                      style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.black87),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          actions: [
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: isDark ? const Color(0xFF4338CA) : Colors.indigo),
                              onPressed: () => Navigator.pop(dialogCtx),
                              child: const Text('حسناً، استكمال الدفع أولاً', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );
                      return;
                    }

                    final nowIso = DateTime.now().toIso8601String();
                    final reportDate = ordersProvider.currentShiftFirstInvoiceDate;

                    // 1. Save treasury record with date of the first invoice of the shift
                    final treasuryRecord = DailyTreasuryModel(
                      date: reportDate,
                      dailyIncome: incomeVal,
                      dailyExpense: expenseVal,
                      netIncome: netIncomeVal,
                      notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                      closedBy: userName,
                      createdAt: nowIso,
                    );
                    await treasuryProvider.saveTreasuryRecord(treasuryRecord);
                    await treasuryProvider.closeActiveSession();

                    // Finalize shift orders business date
                    await ordersProvider.finalizeShiftOrdersBusinessDate(reportDate, nowIso);

                    // 2. Close current shift & Open new clean shift

                    if (shiftsProvider.currentShift != null) {
                      await shiftsProvider.closeShift(incomeVal);
                    }
                    await shiftsProvider.openShift(0.0, userName: userName);

                    // 3. Reset today session counters to 0 for active session
                    ordersProvider.resetTodaySession(nowIso);

                    // 4. Perform Automatic Backup to selected folder on Day Closing
                    final autoBackupSuccess = await settingsProvider.performAutoBackup(isClosingDay: true);

                    // Automatic print removed per request. Printing is done manually via "طباعة التقرير اليومي" button.

                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    if (!context.mounted) return;

                    TopNotification.showSuccess(
                      context,
                      autoBackupSuccess
                          ? '🔒 تم إغلاق اليوم وقفل الخزينة وإنشاء نسخة احتياطية أوتوماتيكياً بالمجلد المختار! 🎉'
                          : '🔒 تم حفظ الخزينة وإغلاق اليوم وتصفية الشيفت بنجاح!',
                    );
                  },
                  icon: const Icon(Icons.lock, color: Colors.white),
                  label: const Text('تأكيد وإغلاق اليوم والخزينة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
