import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/top_notification.dart';
import '../../../models/supplier.dart';
import '../../settings/settings_provider.dart';
import '../../shifts/shifts_provider.dart';
import '../purchases_provider.dart';

class SupplierPaymentDialog extends StatefulWidget {
  final SupplierModel supplier;

  const SupplierPaymentDialog({super.key, required this.supplier});

  @override
  State<SupplierPaymentDialog> createState() => _SupplierPaymentDialogState();
}

class _SupplierPaymentDialogState extends State<SupplierPaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _amountController;
  late TextEditingController _notesController;
  String _paymentMethod = 'CASH';
  late String _paymentCurrency; // 'IQD' or 'USD'

  String _fmtVal(double val, {bool isUsd = false}) {
    if (!isUsd) return val.toStringAsFixed(0);
    if (val == val.roundToDouble()) return val.toStringAsFixed(0);
    return val.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  @override
  void initState() {
    super.initState();
    _paymentCurrency = (widget.supplier.balanceUsd > 0 && widget.supplier.balance <= 0) ? 'USD' : 'IQD';
    final initialAmount = _paymentCurrency == 'USD' ? widget.supplier.balanceUsd : widget.supplier.balance;
    _amountController = TextEditingController(
      text: _fmtVal(initialAmount, isUsd: _paymentCurrency == 'USD'),
    );
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _switchCurrency(String currency) {
    setState(() {
      _paymentCurrency = currency;
      final balanceForCurrency = currency == 'USD' ? widget.supplier.balanceUsd : widget.supplier.balance;
      _amountController.text = _fmtVal(balanceForCurrency, isUsd: currency == 'USD');
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isEng = settings.isEnglish;
    final isDark = settings.isDarkMode;
    final currencySymbol = settings.currencySymbol;
    final usdRate = settings.usdExchangeRate;

    final isUsd = _paymentCurrency == 'USD';
    final activeSym = isUsd ? '\$' : currencySymbol;
    final activeDebt = isUsd ? widget.supplier.balanceUsd : widget.supplier.balance;
    final hasBothDebts = widget.supplier.balance > 0 && widget.supplier.balanceUsd > 0;
    final typedAmount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    final iqdEquivalent = isUsd ? (typedAmount * usdRate) : typedAmount;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Icon(Icons.payments_outlined, color: isDark ? const Color(0xFF34D399) : Colors.green, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isEng ? 'Pay Debt to Supplier: ${widget.supplier.name}' : 'تسديد دين للمورد: ${widget.supplier.name}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasBothDebts) ...[
                  Text(
                    isEng ? 'Select Debt Currency to Settle:' : 'اختر عملة الدين المراد تسديده:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade300 : Colors.black87),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(isEng ? 'IQD Debt ($currencySymbol)' : 'دينار عراقي ($currencySymbol)'),
                        selected: !isUsd,
                        onSelected: (_) => _switchCurrency('IQD'),
                      ),
                      ChoiceChip(
                        label: Text(isEng ? 'USD Debt (\$)' : 'دولار أمريكي (\$)'),
                        selected: isUsd,
                        onSelected: (_) => _switchCurrency('USD'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Debt Info Badge
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.red.shade900.withValues(alpha: 0.3) : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? Colors.red.shade700 : Colors.red.shade200),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isEng
                                ? (isUsd ? 'Current USD Debt:' : 'Current IQD Debt:')
                                : (isUsd ? 'الدين المستحق حالياً (بالدولار):' : 'الدين المستحق حالياً (بالدينار):'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark ? Colors.grey.shade300 : Colors.black87,
                            ),
                          ),
                          Text(
                            '${_fmtVal(activeDebt, isUsd: isUsd)} $activeSym',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: isDark ? const Color(0xFFF87171) : Colors.red.shade800,
                            ),
                          ),
                        ],
                      ),
                      if (isUsd) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isEng ? 'Settings Exchange Rate:' : 'سعر الصرف المثبت بالإعدادات:',
                              style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                            ),
                            Text(
                              '1\$ = ${_fmtVal(usdRate)} $currencySymbol',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isDark ? const Color(0xFF34D399) : Colors.green.shade800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    labelText: isEng ? 'Paid Amount for Settlement ($activeSym) *' : 'المبلغ المدفوع للتسديد ($activeSym) *',
                    labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Center(
                        widthFactor: 1.0,
                        heightFactor: 1.0,
                        child: Text(
                          activeSym,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isDark ? const Color(0xFF34D399) : Colors.green,
                          ),
                        ),
                      ),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return isEng ? 'Please enter payment amount' : 'يرجى إدخال مبلغ التسديد';
                    }
                    final amount = double.tryParse(val.trim());
                    if (amount == null || amount <= 0) {
                      return isEng ? 'Please enter valid amount greater than 0' : 'يرجى إدخال مبلغ صحيح أكبر من 0';
                    }
                    if (amount > activeDebt + 0.0001) {
                      return isEng ? 'Paid amount is greater than total debt due!' : 'المبلغ المدفوع أكبر من إجمالي الدين المستحق!';
                    }
                    return null;
                  },
                ),

                if (isUsd && typedAmount > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.4) : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: isDark ? Colors.green.shade700 : Colors.green.shade300),
                    ),
                    child: Text(
                      isEng
                          ? 'Will deduct from IQD drawer: ${iqdEquivalent.toStringAsFixed(0)} $currencySymbol'
                          : 'سيُخصم من خزينة الدينار العراقي: ${iqdEquivalent.toStringAsFixed(0)} $currencySymbol',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFF34D399) : Colors.green.shade900,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                DropdownButtonFormField<String>(
                  initialValue: _paymentMethod,
                  dropdownColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    labelText: isEng ? 'Payment Method' : 'طريقة الدفع',
                    labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                    prefixIcon: Icon(Icons.payment, color: isDark ? Colors.grey.shade400 : null),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'CASH',
                      child: Text(
                        isEng ? 'Cash (Drawer Treasury)' : 'نقداً (من خزينة الكاشير)',
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'BANK',
                      child: Text(
                        isEng ? 'Bank Transfer / Card' : 'تحويل بانكي / كارت',
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _paymentMethod = val);
                  },
                ),
                const SizedBox(height: 14),

                TextFormField(
                  controller: _notesController,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    labelText: isEng ? 'Notes / Reference No' : 'ملاحظات / رقم الحوالة',
                    labelStyle: TextStyle(color: isDark ? Colors.grey.shade300 : null),
                    prefixIcon: Icon(Icons.note_alt_outlined, color: isDark ? Colors.grey.shade400 : null),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            isEng ? 'Cancel' : 'إلغاء',
            style: TextStyle(color: isDark ? Colors.grey.shade300 : null),
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          icon: const Icon(Icons.check_circle_outline, color: Colors.white),
          label: Text(
            isEng ? 'Confirm & Disburse Payment' : 'تأكيد التسديد وصرف المبلغ',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          onPressed: () async {
            if (!_formKey.currentState!.validate()) return;
            final amount = double.parse(_amountController.text.trim());
            final provider = context.read<PurchasesProvider>();
            ShiftsProvider? shiftsProvider;
            try {
              shiftsProvider = context.read<ShiftsProvider>();
            } catch (_) {}

            final success = await provider.paySupplierDebt(
              supplierId: widget.supplier.id!,
              supplierName: widget.supplier.name,
              amount: amount,
              paymentMethod: _paymentMethod,
              currency: _paymentCurrency,
              exchangeRate: isUsd ? usdRate : 1.0,
              notes: _notesController.text.trim(),
            );

            if (success && shiftsProvider != null) {
              await shiftsProvider.loadCurrentShift();
            }

            if (!context.mounted) return;
            if (success) {
              TopNotification.showSuccess(
                context,
                isEng
                    ? '🎉 Paid ${_fmtVal(amount, isUsd: isUsd)} $activeSym to supplier (${widget.supplier.name}) successfully!'
                    : '🎉 تم تسديد مبلغ ${_fmtVal(amount, isUsd: isUsd)} $activeSym للمورد (${widget.supplier.name}) وتسجيل الصرف بنجاح!',
              );
            } else {
              TopNotification.showWarning(
                context,
                isEng ? '⚠️ Error recording payment operation.' : '⚠️ حدث خطأ أثناء تسجيل عملية الدفع.',
              );
            }
            Navigator.pop(context);
          },
        ),
      ],
    );
  }
}
