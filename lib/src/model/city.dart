class City {
  final int id;
  final String name;
  final String? nameEn;

  // حقل بسيط اختياري للحفظ إن حبيت تعرض اسم المحافظة
  final String? govName;
  final String? govNameEn;

  City({
    required this.id,
    required this.name,
    this.nameEn,
    this.govName,
    this.govNameEn,
  });

  factory City.fromJson(Map<String, dynamic> json) {
    String? govName;
    String? govNameEn;
    final goves = json['govesId'];
    if (goves is Map<String, dynamic>) {
      govName = goves['name'];
      govNameEn = goves['nameEn'];
    }
    return City(
      id: (json['id'] ?? 0) as int,
      name: (json['name'] ?? '') as String,
      nameEn: json['nameEn'] as String?,
      govName: govName,
      govNameEn: govNameEn,
    );
  }
}
