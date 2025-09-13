class Address {
  final int id;

  // API fields (نفس الويب)
  final String name;
  final String firstName;
  final String lastName;
  final String company;
  final String address;
  final String apartment;
  final String zip;
  final String phone;
  final String email;

  /// المدينة: أحيانًا int وأحيانًا ككائن
  final int? cityId;
  final String? cityName;
  final String? cityNameEn;
  final String? govName;
  final String? govNameEn;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  Address({
    required this.id,
    required this.name,
    required this.firstName,
    required this.lastName,
    required this.company,
    required this.address,
    required this.apartment,
    required this.zip,
    required this.phone,
    required this.email,
    this.cityId,
    this.cityName,
    this.cityNameEn,
    this.govName,
    this.govNameEn,
    this.createdAt,
    this.updatedAt,
  });

  /// عنوان كامل للعرض
  String get computedFullAddress {
    final parts = <String>[];
    if (address.trim().isNotEmpty) parts.add(address.trim());
    if (apartment.trim().isNotEmpty) parts.add(apartment.trim());
    if ((cityName ?? '').trim().isNotEmpty) parts.add((cityName ?? '').trim());
    if (zip.trim().isNotEmpty) parts.add(zip.trim());
    return parts.join(', ');
  }

  factory Address.fromJson(Map<String, dynamic> json) {
    int? _cityId;
    String? _cityName;
    String? _cityNameEn;
    String? _govName;
    String? _govNameEn;

    final citiesField = json['citiesId'];
    if (citiesField is int) {
      _cityId = citiesField;
    } else if (citiesField is Map<String, dynamic>) {
      _cityId = citiesField['id'];
      _cityName = citiesField['name'];
      _cityNameEn = citiesField['nameEn'];
      final goves = citiesField['govesId'];
      if (goves is Map<String, dynamic>) {
        _govName = goves['name'];
        _govNameEn = goves['nameEn'];
      }
    }

    return Address(
      id: (json['id'] ?? 0) as int,
      name: (json['name'] ?? '') as String,
      firstName: (json['firstName'] ?? '') as String,
      lastName: (json['lastName'] ?? '') as String,
      company: (json['company'] ?? '') as String,
      address: (json['address'] ?? '') as String,
      apartment: (json['apartment'] ?? '') as String,
      zip: (json['zip'] ?? '') as String,
      phone: (json['phone'] ?? '') as String,
      email: (json['email'] ?? '') as String,
      cityId: _cityId,
      cityName: _cityName,
      cityNameEn: _cityNameEn,
      govName: _govName,
      govNameEn: _govNameEn,
      createdAt:
          json['createdAt'] != null
              ? DateTime.tryParse(json['createdAt'])
              : null,
      updatedAt:
          json['updatedAt'] != null
              ? DateTime.tryParse(json['updatedAt'])
              : null,
    );
  }

  /// Payload مناسب للـ POST/PUT
  Map<String, dynamic> toApiPayload({required int citiesId}) {
    return {
      "name": name,
      "firstName": firstName,
      "lastName": lastName,
      "company": company,
      "address": address,
      "apartment": apartment,
      "zip": zip,
      "phone": phone,
      "email": email,
      "citiesId": citiesId,
    };
  }

  Address copyWith({
    int? id,
    String? name,
    String? firstName,
    String? lastName,
    String? company,
    String? address,
    String? apartment,
    String? zip,
    String? phone,
    String? email,
    int? cityId,
    String? cityName,
    String? cityNameEn,
    String? govName,
    String? govNameEn,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Address(
      id: id ?? this.id,
      name: name ?? this.name,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      company: company ?? this.company,
      address: address ?? this.address,
      apartment: apartment ?? this.apartment,
      zip: zip ?? this.zip,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      cityId: cityId ?? this.cityId,
      cityName: cityName ?? this.cityName,
      cityNameEn: cityNameEn ?? this.cityNameEn,
      govName: govName ?? this.govName,
      govNameEn: govNameEn ?? this.govNameEn,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
