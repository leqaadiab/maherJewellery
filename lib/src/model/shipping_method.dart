class ShippingMethod {
  final int id;
  final String name;
  final String? logo;
  final double value;

  ShippingMethod({
    required this.id,
    required this.name,
    required this.value,
    this.logo,
  });

  factory ShippingMethod.fromJson(Map<String, dynamic> j) {
    return ShippingMethod(
      id: (j['id'] as num).toInt(),
      name: (j['name'] ?? '').toString(),
      logo: j['logo']?.toString(),
      value: ((j['value'] ?? 0) as num).toDouble(),
    );
  }
}
