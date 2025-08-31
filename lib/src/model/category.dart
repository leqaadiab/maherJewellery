// lib/src/model/category.dart
import 'package:martfury/core/app_config.dart';

class ImageSizes {
  final String origin;
  final String thumb;
  final String medium;
  final String small;

  ImageSizes({
    required this.origin,
    required this.thumb,
    required this.medium,
    required this.small,
  });

  factory ImageSizes.fromJson(Map<String, dynamic> json) {
    String ok(String? v) {
      if (v == null || v.isEmpty) return '';
      if (v.startsWith('http')) return v;
      return '${AppConfig.filesBaseUrl}$v';
    }

    final origin = json['origin'] ?? json['url'] ?? json['image'] ?? '';
    return ImageSizes(
      origin: ok(origin?.toString()),
      thumb: ok(json['thumb']?.toString() ?? origin?.toString()),
      medium: ok(json['medium']?.toString() ?? origin?.toString()),
      small: ok(json['small']?.toString() ?? origin?.toString()),
    );
  }
}

class Category {
  final int id;
  final String name;
  final String slug;
  final String? icon; // svg/png اسم ملف
  final String? iconImage; // banar أو أي صورة إضافية
  final bool isFeatured;
  final dynamic parentId;
  final ImageSizes? imageWithSizes;
  final List<Category> children;

  Category({
    required this.id,
    required this.name,
    required this.slug,
    this.icon,
    this.iconImage,
    required this.isFeatured,
    this.parentId,
    this.imageWithSizes,
    this.children = const [],
  });

  static bool _asBool(dynamic v) {
    if (v == null) return false;
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return false;
  }

  static int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    if (v is num) return v.toInt();
    return 0;
  }

  static String _pickName(Map<String, dynamic> j) {
    // الـAPI عندك بيرجع name / nameEn
    return (j['name'] ?? j['nameEn'] ?? j['title'] ?? '').toString();
  }

  static String? _fullFile(String? file) {
    if (file == null || file.isEmpty) return null;
    if (file.startsWith('http')) return file;
    return '${AppConfig.filesBaseUrl}$file';
  }

  static ImageSizes? _pickImage(Map<String, dynamic> j) {
    // عندك الحقل "image" مجرد اسم ملف
    if (j['image'] != null && j['image'].toString().isNotEmpty) {
      final f = j['image'].toString();
      return ImageSizes.fromJson({
        'origin': f,
        'thumb': f,
        'medium': f,
        'small': f,
      });
    }
    // احتياطي لو جالك image_with_sizes
    if (j['image_with_sizes'] is Map<String, dynamic>) {
      return ImageSizes.fromJson(j['image_with_sizes'] as Map<String, dynamic>);
    }
    return null;
  }

  static List<Category> _pickChildren(Map<String, dynamic> j) {
    // بعض السيرفرات بتسميها children أو childrens
    final raw = (j['children'] ?? j['childrens'] ?? []) as List<dynamic>;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(Category.fromJson)
        .toList();
  }

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: _asInt(json['id']),
      name: _pickName(json),
      slug: (json['slug'] ?? '').toString(),
      icon: _fullFile(json['icon']?.toString()),
      iconImage: _fullFile((json['banar'] ?? json['icon_image'])?.toString()),
      isFeatured: _asBool(json['is_featured']),
      parentId: json['parentId'] ?? json['parent_id'],
      imageWithSizes: _pickImage(json),
      children: _pickChildren(json),
    );
  }
}
