import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:happy_day_pos/core/services/print_service.dart';
import 'package:happy_day_pos/features/settings/settings_provider.dart';
import 'package:happy_day_pos/models/order.dart';
import 'package:happy_day_pos/models/order_item.dart';

int _countPdfPages(List<int> pdfBytes) {
  final raw = String.fromCharCodes(pdfBytes);
  return RegExp(r'/Type\s*/Page(?!s)\b').allMatches(raw).length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildCustomerReceiptPdfBytes paginates long invoices across multiple pages on 80x297mm paper', () async {
    final settings = SettingsProvider();
    final items = List.generate(
      60,
      (i) => OrderItemModel(
        productId: i + 1,
        productName: 'مادة رقم ${i + 1}',
        quantity: 2,
        price: 1500,
      ),
    );
    final order = OrderModel(
      id: 101,
      orderType: 'TAKEAWAY',
      cashierName: 'أحمد',
      subtotal: 180000,
      total: 180000,
      status: 'COMPLETED',
      createdAt: DateTime(2026, 12, 9, 12, 0).toIso8601String(),
    );

    final pdfBytes = await PrintService.buildCustomerReceiptPdfBytes(
      order: order,
      items: items,
      settings: settings,
      pageFormat: PrintService.defaultBoundedRollFormat,
    );

    expect(pdfBytes, isNotEmpty);
    expect(_countPdfPages(pdfBytes), greaterThan(1));

    // When printer reports a long continuous roll (e.g. 3276mm), all 60 items stay on 1 page
    const continuousRoll = PdfPageFormat(80 * PdfPageFormat.mm, 3276 * PdfPageFormat.mm);
    final singleRollBytes = await PrintService.buildCustomerReceiptPdfBytes(
      order: order,
      items: items,
      settings: settings,
      pageFormat: continuousRoll,
    );
    expect(_countPdfPages(singleRollBytes), equals(1));
  });

  test('buildReportPdfBytes paginates long daily reports on 80x297mm and A4 without clipping items', () async {
    final settings = SettingsProvider();
    final products = List.generate(
      100,
      (i) => {
        'name': 'صنف مباع رقم ${i + 1}',
        'qty': i + 1,
        'total': (i + 1) * 1000.0,
      },
    );

    final rollBytes = await PrintService.buildReportPdfBytes(
      reportTitle: 'التقرير اليومي',
      dateRangeText: '2026-12-09',
      generatedBy: 'أحمد',
      totalSales: 5050000,
      totalExpenses: 50000,
      totalOrders: 40,
      netProfit: 5000000,
      deletedCartCount: 2,
      deletedCartTotal: 4000,
      productBreakdown: products,
      settings: settings,
      pageFormat: PrintService.defaultBoundedRollFormat,
    );

    expect(rollBytes, isNotEmpty);
    expect(_countPdfPages(rollBytes), greaterThan(1));

    final a4Bytes = await PrintService.buildReportPdfBytes(
      reportTitle: 'التقرير اليومي',
      dateRangeText: '2026-12-09',
      generatedBy: 'أحمد',
      totalSales: 5050000,
      totalExpenses: 50000,
      totalOrders: 40,
      netProfit: 5000000,
      deletedCartCount: 2,
      deletedCartTotal: 4000,
      productBreakdown: products,
      settings: settings,
      pageFormat: PdfPageFormat.a4,
    );

    expect(a4Bytes, isNotEmpty);
    expect(_countPdfPages(a4Bytes), greaterThan(1));
  });

  test('buildKitchenTicketPdfBytes paginates large kitchen orders on 80x297mm paper', () async {
    final settings = SettingsProvider();
    final items = List.generate(
      50,
      (i) => OrderItemModel(
        productId: i + 1,
        productName: 'وجبة مطبخ ${i + 1}',
        quantity: 1,
        price: 5000,
        printToKitchen: true,
      ),
    );
    final order = OrderModel(
      id: 202,
      orderType: 'DINE_IN',
      cashierName: 'نادل 1',
      total: 250000,
      status: 'OPEN',
      createdAt: DateTime(2026, 12, 9, 13, 0).toIso8601String(),
    );

    final kotBytes = await PrintService.buildKitchenTicketPdfBytes(
      order: order,
      items: items,
      settings: settings,
      tableName: 'طاولة 3',
      pageFormat: PrintService.defaultBoundedRollFormat,
    );

    expect(kotBytes, isNotEmpty);
    expect(_countPdfPages(kotBytes), greaterThan(1));
  });
}
