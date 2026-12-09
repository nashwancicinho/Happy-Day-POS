import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/top_notification.dart';
import '../../models/purchase.dart';
import '../../models/raw_material.dart';
import '../../models/supplier.dart';
import '../raw_materials/raw_materials_provider.dart';
import '../settings/settings_provider.dart';
import 'purchases_provider.dart';
import 'widgets/add_purchase_dialog.dart';
import 'widgets/add_supplier_dialog.dart';
import 'widgets/supplier_payment_dialog.dart';

class PurchasesScreen extends StatefulWidget {
  final VoidCallback? onBack;
  const PurchasesScreen({super.key, this.onBack});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  DateTime? _selectedPurchaseDate;
  String _quickDateFilter = 'ALL'; // 'ALL', 'TODAY', 'YESTERDAY', 'MONTH', 'CUSTOM'

  String _fmtMoney(double val, {bool isUsd = false}) {
    if (!isUsd) return val.toStringAsFixed(0);
    if (val == val.roundToDouble()) return val.toStringAsFixed(0);
    return val.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PurchasesProvider>().loadAllData();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PurchasesProvider>();
    final settings = context.watch<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    final currencySym = settings.currencySymbol;
    final query = _searchController.text.trim().toLowerCase();

    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final yesterdayStr = DateTime.now().subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    final currentMonthStr = '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
    final selectedDateStr = _selectedPurchaseDate?.toIso8601String().substring(0, 10);

    final filteredPurchases = provider.purchases.where((p) {
      final pDate = p.createdAt.split("T").first.trim();

      // 1. Specific Date Filter
      if (selectedDateStr != null) {
        if (pDate != selectedDateStr) return false;
      }

      // 2. Quick Date Filter
      if (_quickDateFilter == 'TODAY') {
        if (pDate != todayStr) return false;
      } else if (_quickDateFilter == 'YESTERDAY') {
        if (pDate != yesterdayStr) return false;
      } else if (_quickDateFilter == 'MONTH') {
        if (!pDate.startsWith(currentMonthStr)) return false;
      }

      // 3. Text Query Filter
      if (query.isNotEmpty) {
        final matchesInvoice = p.invoiceNumber.toLowerCase().contains(query);
        final matchesSupplier = p.supplierName.toLowerCase().contains(query);
        final matchesItem = p.items.any((it) => it.itemName.toLowerCase().contains(query));
        final matchesNotes = p.notes != null && p.notes!.toLowerCase().contains(query);
        final matchesDate = pDate.contains(query);
        if (!matchesInvoice && !matchesSupplier && !matchesItem && !matchesNotes && !matchesDate) {
          return false;
        }
      }

      return true;
    }).toList();

    final filteredSuppliers = provider.suppliers.where((s) {
      if (query.isEmpty) return true;
      return s.name.toLowerCase().contains(query) ||
          (s.phone != null && s.phone!.contains(query)) ||
          (s.address != null && s.address!.toLowerCase().contains(query));
    }).toList();

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 150,
        leading: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
          label: Text(
            isEng ? 'Management' : 'لوحة الإدارة',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          onPressed: () {
            if (widget.onBack != null) {
              widget.onBack!();
            } else if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(isEng ? 'Purchases, Suppliers & Debts Management' : 'إدارة المشتريات والموردين والديون'),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.amberAccent,
          indicatorWeight: 3.5,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          tabs: [
            Tab(icon: const Icon(Icons.receipt_long), text: isEng ? 'Purchase Invoices' : 'فواتير المشتريات (Invoices)'),
            Tab(icon: const Icon(Icons.group_outlined), text: isEng ? 'Suppliers Directory & Debts' : 'دليل الموردين وديونهم (Suppliers)'),
            Tab(icon: const Icon(Icons.scale_rounded), text: isEng ? 'Raw Materials Inventory' : 'المواد الأولية والخامات (Materials)'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_tabController.index == 0) {
            _showAddPurchaseDialog(context);
          } else if (_tabController.index == 1) {
            _showAddSupplierDialog(context);
          } else {
            _showAddEditRawMaterialDialog(context);
          }
        },
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          _tabController.index == 0
              ? (isEng ? 'New Purchase Invoice 📦+' : 'فاتورة مشتريات جديدة 📦+')
              : _tabController.index == 1
                  ? (isEng ? 'Add New Supplier 🚚+' : 'إضافة مورد جديد 🚚+')
                  : (isEng ? 'Add Raw Material 🌾+' : 'إضافة مادة أولية جديدة 🌾+'),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: provider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Top Summary Statistics Cards Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  color: isDark ? const Color(0xFF111827) : Colors.grey.shade100,
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildSummaryCard(
                          title: isEng ? 'Total Purchases' : 'إجمالي المشتريات',
                          value: '${provider.totalPurchasesAmount.toStringAsFixed(0)} $currencySym',
                          icon: Icons.shopping_bag,
                          color: isDark ? const Color(0xFF818CF8) : Colors.indigo,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSummaryCard(
                          title: isEng ? 'Paid Amount' : 'المبالغ المدفوعة',
                          value: '${provider.totalPaidAmount.toStringAsFixed(0)} $currencySym',
                          icon: Icons.check_circle_outline,
                          color: isDark ? const Color(0xFF34D399) : Colors.green.shade800,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSummaryCard(
                          title: isEng ? 'Supplier Debts (Payable)' : 'ديون الموردين (كم أنا مدين له)',
                          value: provider.totalSuppliersDebtUsd > 0
                              ? '${provider.totalSuppliersDebt.toStringAsFixed(0)} $currencySym  |  ${_fmtMoney(provider.totalSuppliersDebtUsd, isUsd: true)} \$'
                              : '${provider.totalSuppliersDebt.toStringAsFixed(0)} $currencySym',
                          icon: Icons.error_outline,
                          color: isDark ? const Color(0xFFF87171) : Colors.red.shade800,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSummaryCard(
                          title: isEng ? 'Total Suppliers' : 'إجمالي الموردين',
                          value: isEng ? '${provider.suppliers.length} Suppliers' : '${provider.suppliers.length} مورد',
                          icon: Icons.group,
                          color: isDark ? const Color(0xFF2DD4BF) : Colors.teal.shade800,
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                ),

                // Search & Date Filter Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          // Text Search
                          Expanded(
                            child: SizedBox(
                              height: 42,
                              child: TextField(
                                controller: _searchController,
                                onChanged: (_) => setState(() {}),
                                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: isDark ? const Color(0xFF242F3E) : Colors.grey.shade50,
                                  hintText: isEng
                                      ? (_tabController.index == 0
                                          ? 'Search supplier, invoice no, item...'
                                          : 'Search supplier name, phone, address...')
                                      : (_tabController.index == 0
                                          ? 'ابحث باسم المورد، رقم الفاتورة، أو المادة...'
                                          : 'ابحث باسم المورد، الهاتف، العنوان...'),
                                  hintStyle: TextStyle(color: isDark ? Colors.grey.shade400 : Colors.grey.shade600, fontSize: 13),
                                  prefixIcon: Icon(Icons.search, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600, size: 20),
                                  suffixIcon: _searchController.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear, size: 16),
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() {});
                                          },
                                        )
                                      : null,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: isDark ? const Color(0xFF475569) : Colors.grey.shade400),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: isDark ? const Color(0xFF475569) : Colors.grey.shade400),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                ),
                              ),
                            ),
                          ),

                          // Date Picker Button (for Invoices tab)
                          if (_tabController.index == 0) ...[
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                backgroundColor: _selectedPurchaseDate != null
                                    ? AppColors.primary.withValues(alpha: 0.15)
                                    : null,
                                side: BorderSide(
                                  color: _selectedPurchaseDate != null
                                      ? AppColors.primary
                                      : (isDark ? const Color(0xFF475569) : Colors.grey.shade400),
                                  width: _selectedPurchaseDate != null ? 1.5 : 1,
                                ),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: Icon(
                                Icons.calendar_today,
                                size: 16,
                                color: _selectedPurchaseDate != null
                                    ? AppColors.primary
                                    : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                              ),
                              label: Text(
                                _selectedPurchaseDate != null
                                    ? selectedDateStr!
                                    : (isEng ? 'Pick Date' : 'تحديد تاريخ 📅'),
                                style: TextStyle(
                                  fontWeight: _selectedPurchaseDate != null ? FontWeight.bold : FontWeight.normal,
                                  color: _selectedPurchaseDate != null
                                      ? AppColors.primary
                                      : (isDark ? Colors.white : Colors.black87),
                                  fontSize: 13,
                                ),
                              ),
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _selectedPurchaseDate ?? DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked != null) {
                                  setState(() {
                                    _selectedPurchaseDate = picked;
                                    _quickDateFilter = 'CUSTOM';
                                  });
                                }
                              },
                            ),
                            if (_selectedPurchaseDate != null) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18, color: Colors.red),
                                tooltip: isEng ? 'Clear Date' : 'إلغاء فلتر التاريخ',
                                onPressed: () {
                                  setState(() {
                                    _selectedPurchaseDate = null;
                                    _quickDateFilter = 'ALL';
                                  });
                                },
                              ),
                            ],
                          ],
                        ],
                      ),

                      // Quick Date Filter Chips & Invoice Count/Total (for Invoices tab)
                      if (_tabController.index == 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Text(
                                  isEng ? 'Quick Date:' : 'الفترة السريعة:',
                                  style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                ),
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  label: Text(isEng ? 'All' : 'الكل'),
                                  selected: _quickDateFilter == 'ALL' && _selectedPurchaseDate == null,
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(() {
                                        _quickDateFilter = 'ALL';
                                        _selectedPurchaseDate = null;
                                      });
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  label: Text(isEng ? 'Today ☀️' : 'اليوم ☀️'),
                                  selected: _quickDateFilter == 'TODAY',
                                  selectedColor: Colors.amber.withValues(alpha: 0.25),
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(() {
                                        _quickDateFilter = 'TODAY';
                                        _selectedPurchaseDate = null;
                                      });
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  label: Text(isEng ? 'Yesterday ⏱️' : 'أمس ⏱️'),
                                  selected: _quickDateFilter == 'YESTERDAY',
                                  selectedColor: Colors.orange.withValues(alpha: 0.2),
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(() {
                                        _quickDateFilter = 'YESTERDAY';
                                        _selectedPurchaseDate = null;
                                      });
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  label: Text(isEng ? 'This Month 🗓️' : 'هذا الشهر 🗓️'),
                                  selected: _quickDateFilter == 'MONTH',
                                  selectedColor: Colors.blue.withValues(alpha: 0.2),
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(() {
                                        _quickDateFilter = 'MONTH';
                                        _selectedPurchaseDate = null;
                                      });
                                    }
                                  },
                                ),
                                if (_searchController.text.isNotEmpty || _selectedPurchaseDate != null || _quickDateFilter != 'ALL') ...[
                                  const SizedBox(width: 8),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.red.shade400,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    ),
                                    icon: const Icon(Icons.filter_alt_off, size: 16),
                                    label: Text(isEng ? 'Reset' : 'إعادة ضبط'),
                                    onPressed: () {
                                      setState(() {
                                        _searchController.clear();
                                        _selectedPurchaseDate = null;
                                        _quickDateFilter = 'ALL';
                                      });
                                    },
                                  ),
                                ],
                              ],
                            ),

                            // Statistics badge
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : Colors.indigo.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: isDark ? Colors.indigo.shade800 : Colors.indigo.shade200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${isEng ? "Invoices:" : "عدد الفواتير:"} ${filteredPurchases.length}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? const Color(0xFF818CF8) : Colors.indigo,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${isEng ? "Total:" : "المجموع:"} ${filteredPurchases.fold<double>(0.0, (sum, p) => sum + p.totalAmountIqd).toStringAsFixed(0)} $currencySym',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? const Color(0xFF818CF8) : Colors.indigo.shade900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // TabBar View Content
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      // TAB 1: PURCHASES INVOICES LIST
                      _buildInvoicesTab(context, filteredPurchases, isEng, currencySym, isDark),

                      // TAB 2: SUPPLIERS LIST & DEBTS
                      _buildSuppliersTab(context, filteredSuppliers, isEng, currencySym, isDark),

                      // TAB 3: RAW MATERIALS INVENTORY
                      _buildRawMaterialsTab(context, isEng, currencySym, isDark),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
  }) {
    return Card(
      color: isDark ? const Color(0xFF1F2937) : Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.25 : 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvoicesTab(BuildContext context, List<PurchaseInvoiceModel> purchases, bool isEng, String currencySym, bool isDark) {
    if (purchases.isEmpty) {
      final isFiltered = _searchController.text.isNotEmpty || _selectedPurchaseDate != null || _quickDateFilter != 'ALL';
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isFiltered ? Icons.search_off : Icons.receipt_long_outlined, size: 60, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              isFiltered
                  ? (isEng ? 'No purchase invoices match the selected date or search filter.' : 'لا توجد فواتير مشتريات تطابق التاريخ أو البحث المحدد.')
                  : (isEng ? 'No purchase invoices recorded yet' : 'لا توجد فواتير مشتريات مسجلة حالياً'),
              style: TextStyle(fontSize: 15, color: isDark ? Colors.grey.shade400 : Colors.grey, fontWeight: FontWeight.bold),
            ),
            if (isFiltered) ...[
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _searchController.clear();
                    _selectedPurchaseDate = null;
                    _quickDateFilter = 'ALL';
                  });
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(isEng ? 'Show All Invoices' : 'عرض كافة الفواتير'),
              ),
            ],
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: purchases.length,
      itemBuilder: (context, index) {
        final invoice = purchases[index];
        final isPaid = invoice.paymentStatus == 'PAID';
        final isPartial = invoice.paymentStatus == 'PARTIAL';

        final statusColor = isPaid
            ? (isDark ? const Color(0xFF34D399) : Colors.green)
            : isPartial
                ? (isDark ? const Color(0xFFFBBF24) : Colors.orange)
                : (isDark ? const Color(0xFFF87171) : Colors.red);
        final statusText = isPaid
            ? (isEng ? 'Fully Paid 🟢' : 'مدفوعة بالكامل 🟢')
            : isPartial
                ? (isEng ? 'Partially Paid 🟡' : 'مدفوعة جزئياً 🟡')
                : (isEng ? 'Credit / Unpaid 🔴' : 'آجل / غير مدفوعة 🔴');

        return Card(
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          elevation: 2,
          child: ExpansionTile(
            leading: CircleAvatar(
              backgroundColor: statusColor.withValues(alpha: isDark ? 0.25 : 0.15),
              child: Icon(Icons.receipt, color: statusColor),
            ),
            title: Row(
              children: [
                Text(
                  isEng ? 'Receipt #${invoice.invoiceNumber}' : 'وصل #${invoice.invoiceNumber}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ),
                if (invoice.isUsd) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: isDark ? 0.25 : 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade400),
                    ),
                    child: Text(
                      'USD \$ (${invoice.exchangeRate.toStringAsFixed(0)})',
                      style: TextStyle(
                        color: isDark ? const Color(0xFF34D399) : Colors.green.shade800,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Text(
              isEng
                  ? 'Supplier: ${invoice.supplierName} • Date: ${invoice.createdAt.split("T").first}'
                  : 'المورد: ${invoice.supplierName} • التاريخ: ${invoice.createdAt.split("T").first}',
              style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  invoice.isUsd
                      ? '${_fmtMoney(invoice.totalAmount, isUsd: true)} \$'
                      : '${invoice.totalAmount.toStringAsFixed(0)} $currencySym',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isDark ? const Color(0xFF818CF8) : Colors.indigo,
                  ),
                ),
                if (invoice.isUsd)
                  Text(
                    '≈ ${invoice.totalAmountIqd.toStringAsFixed(0)} $currencySym',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                    ),
                  ),
              ],
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          invoice.isUsd
                              ? (isEng
                                  ? 'Paid: ${_fmtMoney(invoice.paidAmount, isUsd: true)} \$ (${invoice.paidAmountIqd.toStringAsFixed(0)} $currencySym)'
                                  : 'المبلغ المدفوع: ${_fmtMoney(invoice.paidAmount, isUsd: true)} \$ (خُصم ${invoice.paidAmountIqd.toStringAsFixed(0)} $currencySym)')
                              : (isEng
                                  ? 'Paid Amount: ${invoice.paidAmount.toStringAsFixed(0)} $currencySym'
                                  : 'المبلغ المدفوع: ${invoice.paidAmount.toStringAsFixed(0)} $currencySym'),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isDark ? const Color(0xFF34D399) : Colors.green,
                          ),
                        ),
                        Text(
                          invoice.isUsd
                              ? (isEng
                                  ? 'Remaining USD Debt: ${_fmtMoney(invoice.remainingAmount, isUsd: true)} \$'
                                  : 'الدين المتبقي للمورد بالدولار: ${_fmtMoney(invoice.remainingAmount, isUsd: true)} \$')
                              : (isEng
                                  ? 'Remaining Debt to Supplier: ${invoice.remainingAmount.toStringAsFixed(0)} $currencySym'
                                  : 'الدين المتبقي للمورد: ${invoice.remainingAmount.toStringAsFixed(0)} $currencySym'),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isDark ? const Color(0xFFF87171) : Colors.red.shade800,
                          ),
                        ),
                      ],
                    ),
                    if (invoice.notes != null && invoice.notes!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        isEng ? 'Notes: ${invoice.notes}' : 'ملاحظات: ${invoice.notes}',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                      ),
                    ],
                    Divider(color: isDark ? const Color(0xFF374151) : Colors.grey.shade300),

                    Text(
                      isEng ? 'Purchased Items & Materials:' : 'المواد والمشتريات بالمشروعات:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),

                    for (var item in invoice.items)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Text(
                              '• ${item.itemName}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${item.quantity} × ${_fmtMoney(item.unitPrice, isUsd: invoice.isUsd)} ${invoice.isUsd ? "\$" : currencySym} = ',
                              style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.black87),
                            ),
                            Text(
                              '${_fmtMoney(item.subtotal, isUsd: invoice.isUsd)} ${invoice.isUsd ? "\$" : currencySym}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isDark ? const Color(0xFF818CF8) : Colors.indigo,
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.delete_forever, color: Colors.red),
                        label: Text(isEng ? 'Delete Invoice' : 'مسح الفاتورة', style: const TextStyle(color: Colors.red)),
                        onPressed: () => _confirmDeleteInvoice(context, invoice),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSuppliersTab(BuildContext context, List<SupplierModel> suppliers, bool isEng, String currencySym, bool isDark) {
    if (suppliers.isEmpty) {
      return Center(
        child: Text(
          isEng ? 'No suppliers registered yet' : 'لا يوجد موردون مسجلون حالياً',
          style: TextStyle(fontSize: 16, color: isDark ? Colors.grey.shade400 : Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: suppliers.length,
      itemBuilder: (context, index) {
        final supplier = suppliers[index];
        final hasDebt = supplier.hasAnyDebt;

        return Card(
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: hasDebt
                      ? (isDark ? Colors.red.shade900.withValues(alpha: 0.3) : Colors.red.shade100)
                      : (isDark ? Colors.teal.shade900.withValues(alpha: 0.3) : Colors.teal.shade100),
                  child: Icon(
                    Icons.business_center,
                    color: hasDebt
                        ? (isDark ? const Color(0xFFF87171) : Colors.red.shade800)
                        : (isDark ? const Color(0xFF2DD4BF) : Colors.teal.shade800),
                  ),
                ),
                const SizedBox(width: 14),

                // Supplier Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        supplier.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEng
                            ? 'Phone: ${supplier.phone ?? "N/A"} • Address: ${supplier.address ?? "N/A"}'
                            : 'هاتف: ${supplier.phone ?? "غير محدد"} • العنوان: ${supplier.address ?? "غير محدد"}',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                      ),
                      if (supplier.notes != null && supplier.notes!.isNotEmpty)
                        Text(
                          isEng ? 'Notes: ${supplier.notes}' : 'ملاحظات: ${supplier.notes}',
                          style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                        ),
                    ],
                  ),
                ),

                // Debt Amount Badge & Pay Button
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      isEng ? 'Debt Payable to Supplier:' : 'الدين المستحق له:',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                    ),
                    if (supplier.balance > 0 || supplier.balanceUsd <= 0)
                      Text(
                        '${supplier.balance.toStringAsFixed(0)} $currencySym',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: supplier.balance > 0
                              ? (isDark ? const Color(0xFFF87171) : Colors.red.shade800)
                              : (isDark ? const Color(0xFF34D399) : Colors.green.shade700),
                        ),
                      ),
                    if (supplier.balanceUsd > 0)
                      Text(
                        '${_fmtMoney(supplier.balanceUsd, isUsd: true)} \$',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark ? const Color(0xFFF87171) : Colors.red.shade800,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasDebt)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            icon: const Icon(Icons.payments, color: Colors.white, size: 16),
                            label: Text(
                              isEng ? 'Pay Debt 💳' : 'تسديد دين 💳',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) => SupplierPaymentDialog(supplier: supplier),
                              );
                            },
                          ),
                        IconButton(
                          icon: Icon(Icons.edit, color: isDark ? const Color(0xFF818CF8) : Colors.indigo, size: 20),
                          tooltip: isEng ? 'Edit Details' : 'تعديل البيانات',
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => AddSupplierDialog(supplierToEdit: supplier),
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                          tooltip: isEng ? 'Delete Supplier' : 'حذف المورد',
                          onPressed: () => _confirmDeleteSupplier(context, supplier),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddPurchaseDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AddPurchaseDialog(),
    );
  }

  void _showAddSupplierDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const AddSupplierDialog(),
    );
  }

  void _confirmDeleteSupplier(BuildContext context, SupplierModel supplier) {
    final settings = context.read<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
        title: Text(
          isEng ? 'Confirm Delete Supplier' : 'تأكيد مسح المورد',
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          isEng
              ? 'Are you sure you want to delete supplier (${supplier.name})?'
              : 'هل أنت متأكد من مسح المورد (${supplier.name})؟',
          style: TextStyle(color: isDark ? Colors.grey.shade300 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(isEng ? 'Cancel' : 'إلغاء', style: TextStyle(color: isDark ? Colors.grey.shade300 : null)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              if (supplier.id != null) {
                await context.read<PurchasesProvider>().deleteSupplier(supplier.id!);
                if (context.mounted) {
                  TopNotification.showSuccess(
                    context,
                    isEng ? '🎉 Supplier deleted successfully.' : '🎉 تم مسح المورد بنجاح.',
                  );
                }
              }
            },
            child: Text(isEng ? 'Delete Supplier' : 'مسح المورد', style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteInvoice(BuildContext context, PurchaseInvoiceModel invoice) {
    final settings = context.read<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
        title: Text(
          isEng ? 'Confirm Delete Purchase Invoice' : 'تأكيد مسح فاتورة المشتريات',
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          isEng
              ? 'Are you sure you want to delete receipt (#${invoice.invoiceNumber}) for supplier (${invoice.supplierName})?'
              : 'هل أنت متأكد من مسح الفاتورة رقم (#${invoice.invoiceNumber}) للمورد (${invoice.supplierName})؟',
          style: TextStyle(color: isDark ? Colors.grey.shade300 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(isEng ? 'Cancel' : 'إلغاء', style: TextStyle(color: isDark ? Colors.grey.shade300 : null)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              if (invoice.id != null) {
                await context.read<PurchasesProvider>().deletePurchaseInvoice(invoice.id!);
                if (context.mounted) {
                  TopNotification.showSuccess(
                    context,
                    isEng ? '🎉 Invoice deleted successfully.' : '🎉 تم مسح الفاتورة بنجاح.',
                  );
                }
              }
            },
            child: Text(isEng ? 'Delete Invoice' : 'مسح الفاتورة', style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildRawMaterialsTab(BuildContext context, bool isEng, String currencySym, bool isDark) {
    final rawMaterialsProvider = context.watch<RawMaterialsProvider>();
    final rawMaterials = rawMaterialsProvider.rawMaterials;
    final query = _searchController.text.trim().toLowerCase();

    final filtered = rawMaterials.where((rm) {
      if (query.isEmpty) return true;
      return rm.name.toLowerCase().contains(query) || rm.unit.toLowerCase().contains(query);
    }).toList();

    if (rawMaterialsProvider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          isEng ? 'No raw materials found' : 'لا توجد مواد أولية مضافة بعد',
          style: TextStyle(fontSize: 16, color: isDark ? Colors.grey.shade400 : Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: filtered.length,
      itemBuilder: (ctx, i) {
        final rm = filtered[i];
        return Card(
          color: isDark ? const Color(0xFF1F2937) : Colors.white,
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: isDark ? const Color(0xFF374151) : Colors.transparent),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: rm.isLowStock
                  ? (isDark ? Colors.red.shade900.withValues(alpha: 0.3) : Colors.red.shade100)
                  : (isDark ? Colors.amber.shade900.withValues(alpha: 0.3) : Colors.amber.shade100),
              child: Icon(
                rm.isLowStock ? Icons.warning_amber_rounded : Icons.rice_bowl,
                color: rm.isLowStock
                    ? (isDark ? const Color(0xFFF87171) : Colors.red.shade900)
                    : (isDark ? const Color(0xFFFBBF24) : Colors.amber.shade900),
              ),
            ),
            title: Text(
              rm.name,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  'الوحدة: ${rm.unit} | سعر الكلفة للوحدة: ${rm.costPerUnit.toStringAsFixed(0)} $currencySym',
                  style: TextStyle(color: isDark ? Colors.grey.shade300 : Colors.black87),
                ),
                Text(
                  'الرصيد المتاح: ${rm.stockQuantity.toStringAsFixed(0)} ${rm.unit} (الحد الأدنى: ${rm.minStock.toStringAsFixed(0)})',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: rm.isLowStock
                        ? (isDark ? const Color(0xFFF87171) : Colors.red.shade800)
                        : (isDark ? const Color(0xFF34D399) : Colors.green.shade800),
                  ),
                ),
              ],
            ),
            trailing: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _showAddStockDialog(context, rm),
                  icon: const Icon(Icons.add_shopping_cart, size: 16),
                  label: Text(isEng ? 'Add Stock' : 'تزويد الرصيد', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  icon: Icon(Icons.edit, color: isDark ? const Color(0xFF60A5FA) : Colors.blue),
                  onPressed: () => _showAddEditRawMaterialDialog(context, rawMaterial: rm),
                  tooltip: isEng ? 'Edit' : 'تعديل',
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _confirmDeleteRawMaterial(context, rm),
                  tooltip: isEng ? 'Delete' : 'حذف',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddEditRawMaterialDialog(BuildContext context, {RawMaterialModel? rawMaterial}) {
    final settings = context.read<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    final currencySym = settings.currencySymbol;

    final nameController = TextEditingController(text: rawMaterial?.name ?? '');
    String selectedUnit = rawMaterial?.unit ?? 'غرام';
    final costController = TextEditingController(text: rawMaterial?.costPerUnit.toStringAsFixed(0) ?? '0');
    final stockController = TextEditingController(text: rawMaterial?.stockQuantity.toStringAsFixed(0) ?? '0');
    final minStockController = TextEditingController(text: rawMaterial?.minStock.toStringAsFixed(0) ?? '100');

    final unitsList = ['غرام', 'كيلوغرام', 'قطعة', 'مل', 'لتر', 'علبة', 'طقم', 'كارتون'];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                child: Icon(rawMaterial == null ? Icons.add_box : Icons.edit, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Text(
                rawMaterial == null
                    ? (isEng ? 'Add New Raw Material' : 'إضافة مادة أولية جديدة')
                    : (isEng ? 'Edit Raw Material' : 'تعديل مادة أولية'),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 450,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    labelText: isEng ? 'Raw Material Name *' : 'اسم المادة الأولية * (مثلاً: لحم همبركر، طماطم)',
                    labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: unitsList.contains(selectedUnit) ? selectedUnit : unitsList.first,
                        dropdownColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                        decoration: InputDecoration(
                          labelText: isEng ? 'Unit *' : 'وحدة القياس *',
                          labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        items: unitsList.map((u) => DropdownMenuItem(value: u, child: Text(u, style: TextStyle(color: isDark ? Colors.white : Colors.black87)))).toList(),
                        onChanged: (val) {
                          if (val != null) setDialogState(() => selectedUnit = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: costController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                        decoration: InputDecoration(
                          labelText: isEng ? 'Cost per Unit ($currencySym)' : 'سعر كلفة الوحدة ($currencySym)',
                          labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stockController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                        decoration: InputDecoration(
                          labelText: isEng ? 'Current Stock Quantity' : 'الرصيد المتاح حالياً',
                          labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: minStockController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                        decoration: InputDecoration(
                          labelText: isEng ? 'Minimum Alert Stock' : 'حد التنبيه للنقصان',
                          labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(isEng ? 'Cancel' : 'إلغاء', style: TextStyle(color: isDark ? Colors.grey.shade300 : null)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.save, color: Colors.white),
              label: Text(
                isEng ? 'Save Material' : 'حفظ المادة الأولية',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              onPressed: () async {
                final name = nameController.text.trim();
                final cost = double.tryParse(costController.text.trim()) ?? 0.0;
                final stock = double.tryParse(stockController.text.trim()) ?? 0.0;
                final minStock = double.tryParse(minStockController.text.trim()) ?? 100.0;

                if (name.isEmpty) {
                  TopNotification.showWarning(dialogCtx, isEng ? 'Please enter name' : 'يرجى كتابة اسم المادة الأولية');
                  return;
                }

                Navigator.pop(dialogCtx);
                final rmProvider = context.read<RawMaterialsProvider>();
                final item = RawMaterialModel(
                  id: rawMaterial?.id,
                  name: name,
                  unit: selectedUnit,
                  costPerUnit: cost,
                  stockQuantity: stock,
                  minStock: minStock,
                );

                if (rawMaterial == null) {
                  await rmProvider.addRawMaterial(item);
                  if (context.mounted) {
                    TopNotification.showSuccess(context, isEng ? 'Raw material added!' : 'تمت إضافة المادة الأولية بنجاح!');
                  }
                } else {
                  await rmProvider.updateRawMaterial(item);
                  if (context.mounted) {
                    TopNotification.showSuccess(context, isEng ? 'Raw material updated!' : 'تم تحديث المادة الأولية بنجاح!');
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showAddStockDialog(BuildContext context, RawMaterialModel rawMaterial) {
    final settings = context.read<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    final currencySym = settings.currencySymbol;

    final qtyController = TextEditingController();
    final costController = TextEditingController(text: rawMaterial.costPerUnit.toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const CircleAvatar(
              backgroundColor: Colors.green,
              child: Icon(Icons.add_shopping_cart, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Text(
              isEng ? 'Add Stock: ${rawMaterial.name}' : 'تزويد رصيد: ${rawMaterial.name}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الرصيد المتاح حالياً: ${rawMaterial.stockQuantity.toStringAsFixed(0)} ${rawMaterial.unit}',
                style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade400 : Colors.grey),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: qtyController,
                keyboardType: TextInputType.number,
                autofocus: true,
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                decoration: InputDecoration(
                  labelText: isEng ? 'Quantity to Add (${rawMaterial.unit}) *' : 'الكمية المضافة بالمشتريات (${rawMaterial.unit}) *',
                  labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: costController,
                keyboardType: TextInputType.number,
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                decoration: InputDecoration(
                  labelText: isEng ? 'New Cost per Unit ($currencySym)' : 'سعر كلفة الوحدة الجديد ($currencySym)',
                  labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(isEng ? 'Cancel' : 'إلغاء', style: TextStyle(color: isDark ? Colors.grey.shade300 : null)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            icon: const Icon(Icons.check, color: Colors.white),
            label: Text(
              isEng ? 'Add Stock' : 'تحديث الرصيد',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            onPressed: () async {
              final addedQty = double.tryParse(qtyController.text.trim()) ?? 0.0;
              final newCost = double.tryParse(costController.text.trim());

              if (addedQty <= 0) {
                TopNotification.showWarning(dialogCtx, isEng ? 'Please enter valid quantity' : 'يرجى إدخال كمية صحيحة أكبر من الصفر');
                return;
              }

              Navigator.pop(dialogCtx);
              await context.read<RawMaterialsProvider>().addStockQuantity(rawMaterial.id!, addedQty, newCostPerUnit: newCost);
              if (context.mounted) {
                TopNotification.showSuccess(context, isEng ? 'Stock updated successfully!' : 'تم إضافة الشراء وتحديث الرصيد بنجاح!');
              }
            },
          ),
        ],
      ),
    );
  }

  void _confirmDeleteRawMaterial(BuildContext context, RawMaterialModel rawMaterial) {
    final settings = context.read<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
        title: Text(
          isEng ? 'Confirm Delete Raw Material' : 'تأكيد مسح المادة الأولية',
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          'هل أنت متأكد من مسح المادة الأولية (${rawMaterial.name})؟',
          style: TextStyle(color: isDark ? Colors.grey.shade300 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(isEng ? 'Cancel' : 'إلغاء', style: TextStyle(color: isDark ? Colors.grey.shade300 : null)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              if (rawMaterial.id != null) {
                await context.read<RawMaterialsProvider>().deleteRawMaterial(rawMaterial.id!);
                if (context.mounted) {
                  TopNotification.showSuccess(context, isEng ? 'Raw material deleted.' : 'تم مسح المادة الأولية بنجاح.');
                }
              }
            },
            child: Text(isEng ? 'Delete' : 'مسح المادة', style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
