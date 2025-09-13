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

  static String _abs(String? v) {
    if (v == null || v.isEmpty) return '';
    if (v.startsWith('http://') || v.startsWith('https://')) return v;
    final s = v.startsWith('/') ? v.substring(1) : v;
    // استخدمي imagesBaseUrl (الموحدة على :4000/uploads)
    return '${AppConfig.imagesBaseUrl}/$s';
  }

  factory ImageSizes.fromJson(Map<String, dynamic> json) {
    // مصادر شائعة للصور في الرد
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
    // تجنّبي svg للـ Image.network
    if (iconUrl.isNotEmpty && !iconUrl.toLowerCase().endsWith('.svg')) {
      return iconUrl;
    }
    return '';
  }

  Category({
    required this.id,
    required this.name,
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

  static String _pickName(Map<String, dynamic> j) {
    // الـ API عندك بيرجع name / nameEn
    return (j['name'] ?? j['nameEn'] ?? j['title'] ?? '').toString();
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

    // 1) image إن وجدت وليست SVG
    if (img.isNotEmpty && !_isSvg(img)) return img;

    // 2) banar إن وجد وليس SVG
    if (ban.isNotEmpty && !_isSvg(ban)) return ban;

    // 3) icon إن وجد وليس SVG (كحل أخير)
    if (icon.isNotEmpty && !_isSvg(icon)) return icon;

    // ما فيش صورة مناسبة للـ Image.network
    return '';
  }

  static ImageSizes? _pickImageSizes(Map<String, dynamic> j) {
    // عندك الحقل "image" مجرد اسم ملف – نعمل منه مجموعة أحجام بسيطة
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
    // ممكن نحاول من banar كمان
    if (j['banar'] != null && j['banar'].toString().isNotEmpty) {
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
    // بعض السيرفرات بتسميها children أو childrens
    final raw = (j['children'] ?? j['childrens'] ?? []) as List<dynamic>;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(Category.fromJson)
        .toList();
  }

  factory Category.fromJson(Map<String, dynamic> json) {
    final id = _asInt(json['id']);
    final name = _pickName(json);
    final slug = (json['slug'] ?? '').toString();

    // نبني روابط نهائية
    final iconUrl = _abs((json['icon'] ?? '').toString());
    final imgUrl = _pickThumbUrl(json);

    // is_featured قد تأتي بأسماء مختلفة
    final isFeat = _asBool(
      json['is_featured'] ?? json['featured'] ?? json['isFeatured'],
    );

    final parent = json['parentId'] ?? json['parent_id'];

    return Category(
      id: id,
      name: name,
      slug: slug,
      iconUrl: iconUrl,
      imageUrl: imgUrl,
      isFeatured: isFeat,
      parentId: parent,
      imageWithSizes: _pickImageSizes(json),
      children: _pickChildren(json),
    );
  }
}
