class SupplierModel {
  final int? id;
  final String name;
  final String? phone;
  final String? address;
  final String? notes;
  final double balance; // Debt owed to supplier in IQD (المبلغ المستحق للمورد بالدينار)
  final double balanceUsd; // Debt owed to supplier in USD (المبلغ المستحق للمورد بالدولار)
  final String? createdAt;

  const SupplierModel({
    this.id,
    required this.name,
    this.phone,
    this.address,
    this.notes,
    this.balance = 0.0,
    this.balanceUsd = 0.0,
    this.createdAt,
  });

  bool get hasAnyDebt => balance > 0 || balanceUsd > 0;

  SupplierModel copyWith({
    int? id,
    String? name,
    String? phone,
    String? address,
    String? notes,
    double? balance,
    double? balanceUsd,
    String? createdAt,
  }) {
    return SupplierModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      notes: notes ?? this.notes,
      balance: balance ?? this.balance,
      balanceUsd: balanceUsd ?? this.balanceUsd,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'address': address,
      'notes': notes,
      'balance': balance,
      'balance_usd': balanceUsd,
      'created_at': createdAt ?? DateTime.now().toIso8601String(),
    };
  }

  factory SupplierModel.fromMap(Map<String, dynamic> map) {
    return SupplierModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? 'مورد غير معروف',
      phone: map['phone'] as String?,
      address: map['address'] as String?,
      notes: map['notes'] as String?,
      balance: (map['balance'] as num?)?.toDouble() ?? 0.0,
      balanceUsd: (map['balance_usd'] as num?)?.toDouble() ?? 0.0,
      createdAt: map['created_at'] as String?,
    );
  }
}
