class LogoSizes {
  final String origin;
  final String thumb;
  final String medium;
  final String small;

  LogoSizes({
    required this.origin,
    required this.thumb,
    required this.medium,
    required this.small,
  });

  factory LogoSizes.fromJson(Map<String, dynamic> json) {
    final o = (json['origin'] ?? json['url'] ?? '').toString();
    return LogoSizes(
      origin: o,
      thumb: (json['thumb'] ?? o).toString(),
      medium: (json['medium'] ?? o).toString(),
      small: (json['small'] ?? o).toString(),
    );
  }
}

class Brand {
  final int id;
  final String name;
  final String slug;
  final String? logo;
  final LogoSizes? logoWithSizes;
  final String? description;
  final bool isFeatured;
  final String? website;

  Brand({
    required this.id,
    required this.name,
    required this.slug,
    this.logo,
    this.logoWithSizes,
    this.description,
    required this.isFeatured,
    this.website,
  });

  factory Brand.fromJson(Map<String, dynamic> json) {
    return Brand(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      name: (json['name'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      logo: (json['logo'] as String?),
      logoWithSizes:
          (json['logo_with_sizes'] is Map)
              ? LogoSizes.fromJson(
                json['logo_with_sizes'] as Map<String, dynamic>,
              )
              : null,
      description: json['description']?.toString(),
      isFeatured: (json['is_featured'] == 1 || json['is_featured'] == true),
      website: json['website']?.toString(),
    );
  }
}
