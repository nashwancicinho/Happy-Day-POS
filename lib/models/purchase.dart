class PurchaseItemModel {
  final int? id;
  final int? purchaseId;
  final int? productId;
  final int? rawMaterialId;
  final String itemName;
  final double unitPrice;
  final double quantity;
  final double subtotal;

  const PurchaseItemModel({
    this.id,
    this.purchaseId,
    this.productId,
    this.rawMaterialId,
    required this.itemName,
    required this.unitPrice,
    required this.quantity,
    required this.subtotal,
  });

  PurchaseItemModel copyWith({
    int? id,
    int? purchaseId,
    int? productId,
    int? rawMaterialId,
    String? itemName,
    double? unitPrice,
    double? quantity,
    double? subtotal,
  }) {
    return PurchaseItemModel(
      id: id ?? this.id,
      purchaseId: purchaseId ?? this.purchaseId,
      productId: productId ?? this.productId,
      rawMaterialId: rawMaterialId ?? this.rawMaterialId,
      itemName: itemName ?? this.itemName,
      unitPrice: unitPrice ?? this.unitPrice,
      quantity: quantity ?? this.quantity,
      subtotal: subtotal ?? this.subtotal,
    );
  }

  Map<String, dynamic> toMap([int? pId]) {
    return {
      'id': id,
      'purchase_id': purchaseId ?? pId,
      'product_id': productId,
      'raw_material_id': rawMaterialId,
      'item_name': itemName,
      'unit_price': unitPrice,
      'quantity': quantity,
      'subtotal': subtotal,
    };
  }

  factory PurchaseItemModel.fromMap(Map<String, dynamic> map) {
    return PurchaseItemModel(
      id: map['id'] as int?,
      purchaseId: map['purchase_id'] as int?,
      productId: map['product_id'] as int?,
      rawMaterialId: map['raw_material_id'] as int?,
      itemName: map['item_name'] as String? ?? 'مادة',
      unitPrice: (map['unit_price'] as num?)?.toDouble() ?? 0.0,
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1.0,
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class PurchaseInvoiceModel {
  final int? id;
  final int supplierId;
  final String supplierName;
  final String invoiceNumber;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;
  final String paymentStatus; // 'PAID', 'PARTIAL', 'UNPAID'
  final String paymentMethod; // 'CASH', 'BANK'
  final String currency; // 'IQD', 'USD'
  final double exchangeRate; // IQD per 1 USD when currency == 'USD', 1.0 otherwise
  final String? notes;
  final String createdAt;
  final List<PurchaseItemModel> items;

  const PurchaseInvoiceModel({
    this.id,
    required this.supplierId,
    required this.supplierName,
    required this.invoiceNumber,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.paymentStatus,
    this.paymentMethod = 'CASH',
    this.currency = 'IQD',
    this.exchangeRate = 1.0,
    this.notes,
    required this.createdAt,
    this.items = const [],
  });

  bool get isUsd => currency.toUpperCase() == 'USD';
  String get currencySymbol => isUsd ? '\$' : 'د.ع';
  double get effectiveRate => isUsd ? (exchangeRate > 0 ? exchangeRate : 1.0) : 1.0;
  double get totalAmountIqd => totalAmount * effectiveRate;
  double get paidAmountIqd => paidAmount * effectiveRate;
  double get remainingAmountIqd => remainingAmount * effectiveRate;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'supplier_id': supplierId,
      'supplier_name': supplierName,
      'invoice_number': invoiceNumber,
      'total_amount': totalAmount,
      'paid_amount': paidAmount,
      'remaining_amount': remainingAmount,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'currency': currency,
      'exchange_rate': effectiveRate,
      'notes': notes,
      'created_at': createdAt,
    };
  }

  factory PurchaseInvoiceModel.fromMap(Map<String, dynamic> map, {List<PurchaseItemModel> items = const []}) {
    final currencyStr = (map['currency'] as String? ?? 'IQD').toUpperCase();
    return PurchaseInvoiceModel(
      id: map['id'] as int?,
      supplierId: map['supplier_id'] as int? ?? 0,
      supplierName: map['supplier_name'] as String? ?? 'مورد غير معروف',
      invoiceNumber: map['invoice_number'] as String? ?? '',
      totalAmount: (map['total_amount'] as num?)?.toDouble() ?? 0.0,
      paidAmount: (map['paid_amount'] as num?)?.toDouble() ?? 0.0,
      remainingAmount: (map['remaining_amount'] as num?)?.toDouble() ?? 0.0,
      paymentStatus: map['payment_status'] as String? ?? 'PAID',
      paymentMethod: map['payment_method'] as String? ?? 'CASH',
      currency: currencyStr,
      exchangeRate: (map['exchange_rate'] as num?)?.toDouble() ?? 1.0,
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String? ?? DateTime.now().toIso8601String(),
      items: items,
    );
  }
}
