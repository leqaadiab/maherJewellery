// lib/src/model/category.dart
import 'dart:ui';

import 'package:martfury/core/app_config.dart';

String _clean(dynamic v) {
  if (v == null) return '';
  final s = v.toString().trim();
  if (s.isEmpty) return '';
  final lower = s.toLowerCase();
  // بعض الـ APIs ترجع "null" كنص
  if (lower == 'null' || lower == 'undefined') return '';
  return s;
}

bool _isAr(Locale locale) => locale.languageCode.toLowerCase().startsWith('ar');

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

  static String _abs(String? v) {
    if (v == null || v.isEmpty) return '';
    if (v.startsWith('http://') || v.startsWith('https://')) return v;
    final s = v.startsWith('/') ? v.substring(1) : v;
    // موحّدة على :4000/uploads
    return '${AppConfig.imagesBaseUrl}/$s';
  }

  factory ImageSizes.fromJson(Map<String, dynamic> json) {
    final raw =
        (json['origin'] ?? json['url'] ?? json['image'] ?? '').toString();
    final origin = _abs(raw);
    final thumb = _abs((json['thumb'] ?? raw).toString());
    final medium = _abs((json['medium'] ?? raw).toString());
    final small = _abs((json['small'] ?? raw).toString());
    return ImageSizes(
      origin: origin,
      thumb: thumb,
      medium: medium,
      small: small,
    );
  }
}

class Category {
  final int id;

  /// الحقول المترجمة (جديدة)
  final String nameAr;
  final String nameEn;
  final String descriptionAr;
  final String descriptionEn;

  /// للحفاظ على التوافق مع الكود الحالي
  final String name;

  final String slug;

  /// رابط أيقونة (قد تكون svg)
  final String iconUrl;

  /// صورة مناسبة للعرض بـ Image.network (نفضّل PNG/JPG من image/banar)
  final String imageUrl;

  final bool isFeatured;
  final dynamic parentId;
  final ImageSizes? imageWithSizes;
  final List<Category> children;

  /// في حالة عدم وجود imageUrl صالحة، ده بيرجع iconUrl لو ليست SVG
  String get primaryImageUrl {
    if (imageUrl.isNotEmpty) return imageUrl;
    if (iconUrl.isNotEmpty && !_isSvg(iconUrl)) return iconUrl;
    return '';
  }

  Category({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.name, // fallback الموحّد للتوافق (غالباً العربية ثم الإنجليزية)
    required this.slug,
    required this.iconUrl,
    required this.imageUrl,
    required this.isFeatured,
    this.parentId,
    this.imageWithSizes,
    this.children = const [],
  });

  // ===== helpers =====
  static bool _asBool(dynamic v) {
    if (v == null) return false;
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return false;
  }

  static int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static String _abs(String? v) {
    if (v == null || v.isEmpty) return '';
    if (v.startsWith('http://') || v.startsWith('https://')) return v;
    final s = v.startsWith('/') ? v.substring(1) : v;
    return '${AppConfig.imagesBaseUrl}/$s';
  }

  static bool _isSvg(String? url) =>
      (url ?? '').toLowerCase().trim().endsWith('.svg');

  /// اختاري صورة للعرض (تفضيل image ثم banar) وتجنّب SVG
  static String _pickThumbUrl(Map<String, dynamic> j) {
    final rawImage = (j['image'] ?? '').toString();
    final rawBanar = (j['banar'] ?? j['banner'] ?? '').toString();
    final rawIcon = (j['icon'] ?? '').toString();

    final img = _abs(rawImage);
    final ban = _abs(rawBanar);
    final icon = _abs(rawIcon);

    if (img.isNotEmpty && !_isSvg(img)) return img;
    if (ban.isNotEmpty && !_isSvg(ban)) return ban;
    if (icon.isNotEmpty && !_isSvg(icon)) return icon;
    return '';
  }

  static ImageSizes? _pickImageSizes(Map<String, dynamic> j) {
    if (_clean(j['image']).isNotEmpty) {
      final f = j['image'].toString();
      return ImageSizes.fromJson({
        'origin': f,
        'thumb': f,
        'medium': f,
        'small': f,
      });
    }
    if (j['image_with_sizes'] is Map<String, dynamic>) {
      return ImageSizes.fromJson(j['image_with_sizes'] as Map<String, dynamic>);
    }
    if (_clean(j['banar']).isNotEmpty) {
      final f = j['banar'].toString();
      return ImageSizes.fromJson({
        'origin': f,
        'thumb': f,
        'medium': f,
        'small': f,
      });
    }
    return null;
  }

  static List<Category> _pickChildren(Map<String, dynamic> j) {
    final raw = (j['children'] ?? j['childrens'] ?? []) as List<dynamic>;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(Category.fromJson)
        .toList();
  }

  factory Category.fromJson(Map<String, dynamic> json) {
    final id = _asInt(json['id']);
    final ar = _clean(json['name']);
    final en = _clean(json['nameEn']);
    final dAr = _clean(json['description']);
    final dEn = _clean(json['descriptionEn']);
    // fallback متوافق مع الكود الحالي (لو العربية فاضية هياخد الإنجليزية)
    final compatName = ar.isNotEmpty ? ar : en;

    final slug = _clean(json['slug']);
    final iconUrl = _abs(_clean(json['icon']));
    final imgUrl = _pickThumbUrl(json);
    final isFeat = _asBool(
      json['is_featured'] ?? json['featured'] ?? json['isFeatured'],
    );
    final parent = json['parentId'] ?? json['parent_id'];

    return Category(
      id: id,
      nameAr: ar,
      nameEn: en,
      descriptionAr: dAr,
      descriptionEn: dEn,
      name: compatName,
      slug: slug,
      iconUrl: iconUrl,
      imageUrl: imgUrl,
      isFeatured: isFeat,
      parentId: parent,
      imageWithSizes: _pickImageSizes(json),
      children: _pickChildren(json),
    );
  }

  // ===== واجهة عرض حسب اللغة =====
  String nameFor(Locale locale) {
    if (_isAr(locale)) {
      return nameAr.isNotEmpty ? nameAr : (nameEn.isNotEmpty ? nameEn : name);
    }
    return nameEn.isNotEmpty ? nameEn : (nameAr.isNotEmpty ? nameAr : name);
  }

  String descriptionFor(Locale locale) {
    if (_isAr(locale)) {
      return descriptionAr.isNotEmpty ? descriptionAr : descriptionEn;
    }
    return descriptionEn.isNotEmpty ? descriptionEn : descriptionAr;
  }
}
