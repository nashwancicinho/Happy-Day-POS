class DeletedCartItemModel {
  final int? id;
  final int? orderId;
  final int? tableId;
  final String? tableName;
  final int productId;
  final String productName;
  final double quantity;
  final double price;
  final double totalAmount;
  final String? deletedBy;
  final int? shiftId;
  final String? businessDate;
  final String createdAt;

  const DeletedCartItemModel({
    this.id,
    this.orderId,
    this.tableId,
    this.tableName,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.price,
    required this.totalAmount,
    this.deletedBy,
    this.shiftId,
    this.businessDate,
    required this.createdAt,
  });

  String get formattedQuantity {
    if (quantity % 1 == 0) {
      return quantity.toInt().toString();
    }
    return quantity.toStringAsFixed(3).replaceAll(RegExp(r'([.]*0)(?!.*\d)'), '');
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'order_id': orderId,
      'table_id': tableId,
      'table_name': tableName,
      'product_id': productId,
      'product_name': productName,
      'quantity': quantity,
      'price': price,
      'total_amount': totalAmount,
      'deleted_by': deletedBy,
      'shift_id': shiftId,
      'business_date': businessDate,
      'created_at': createdAt,
    };
  }

  factory DeletedCartItemModel.fromMap(Map<String, dynamic> map) {
    return DeletedCartItemModel(
      id: map['id'] as int?,
      orderId: map['order_id'] as int?,
      tableId: map['table_id'] as int?,
      tableName: map['table_name'] as String?,
      productId: map['product_id'] as int,
      productName: map['product_name'] as String? ?? 'صنف غير معروف',
      quantity: (map['quantity'] as num? ?? 0.0).toDouble(),
      price: (map['price'] as num? ?? 0.0).toDouble(),
      totalAmount: (map['total_amount'] as num? ?? 0.0).toDouble(),
      deletedBy: map['deleted_by'] as String?,
      shiftId: map['shift_id'] as int?,
      businessDate: map['business_date'] as String?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}
