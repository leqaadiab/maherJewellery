class Ad {
  final int id;
  final String name;
  final String image; // رابط كامل
  final String? link;
  final String? position;

  Ad({
    required this.id,
    required this.name,
    required this.image,
    this.link,
    this.position,
  });

  factory Ad.fromJson(Map<String, dynamic> json) {
    return Ad(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      name: (json['name'] ?? json['title'] ?? '').toString(),
      image: (json['image'] ?? '').toString(),
      link: json['link']?.toString(),
      position: json['position']?.toString(),
    );
  }
}
