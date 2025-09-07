import 'dart:convert';

import '../../core/app_config.dart';
import 'image_sizes.dart';
import 'store.dart';

String _str(dynamic v) {
  if (v == null) return '';
  final s = v.toString();
  if (s.toLowerCase() == 'null') return '';
  return s;
}

double _asDouble(dynamic v) {
  if (v == null) return 0.0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0.0;
}

int _asInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

bool _asBool(dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.toLowerCase();
    return s == 'true' || s == '1' || s == 'yes';
  }
  return false;
}

List<String> _parseImages(dynamic raw) {
  if (raw == null) return const [];
  List<dynamic> list;
  if (raw is List) {
    list = raw;
  } else if (raw is String) {
    final s = _str(raw);
    if (s.isEmpty) return const [];
    try {
      final dec = jsonDecode(s);
      if (dec is List) {
        list = dec;
      } else {
        // نص عادي مش JSON: اعتبره اسم ملف واحد
        list = [s];
      }
    } catch (_) {
      list = [s];
    }
  } else {
    return const [];
  }
  return list
      .map((e) => _str(e))
      .where((e) => e.isNotEmpty)
      .map((e) => e.startsWith('http') ? e : '${AppConfig.filesBaseUrl}$e')
      .toList();
}

/// يحاول يرجّع أول قيمة صالحة سواء كان الحقل List<String> أو String
String _firstOf(dynamic v) {
  if (v == null) return '';
  if (v is List && v.isNotEmpty) return _str(v.first);
  if (v is String) return _str(v);
  return '';
}

class Product {
  final int id;
  final String slug;
  final String name;
  final String? sku;
  final String? description;
  final String? content;
  final int? quantity;
  final bool isOutOfStock;
  final String stockStatusLabel;
  final String stockStatusHtml;
  final double price;
  final String priceFormatted;
  final double? originalPrice;
  final String originalPriceFormatted;
  final double? reviewsAvg;
  final int reviewsCount;
  final ImageSizes? imageWithSizes;
  final int? weight;
  final int? height;
  final int? wide;
  final int? length;
  final String imageUrl;
  final List<dynamic> productOptions;
  final Store? store;

  Product({
    required this.id,
    required this.slug,
    required this.name,
    this.sku,
    this.description,
    this.content,
    this.quantity,
    required this.isOutOfStock,
    required this.stockStatusLabel,
    required this.stockStatusHtml,
    required this.price,
    required this.priceFormatted,
    this.originalPrice,
    required this.originalPriceFormatted,
    this.reviewsAvg,
    required this.reviewsCount,
    this.imageWithSizes,
    this.weight,
    this.height,
    this.wide,
    this.length,
    required this.imageUrl,
    required this.productOptions,
    this.store,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    // صور
    final images = _parseImages(json['images']);
    final directImage = _str(json['image_url']);
    final imageUrl =
        images.isNotEmpty
            ? images.first
            : (directImage.isNotEmpty
                ? (directImage.startsWith('http')
                    ? directImage
                    : '${AppConfig.filesBaseUrl}$directImage')
                : '');

    // حالة المخزون: لو backend القديم مش موجود، استخدم available/quantity
    final available =
        json.containsKey('available')
            ? _asBool(json['available'])
            : !(_asBool(json['is_out_of_stock']));

    final quantity = json['quantity'] == null ? null : _asInt(json['quantity']);
    final isOut =
        json.containsKey('is_out_of_stock')
            ? _asBool(json['is_out_of_stock'])
            : !(available) || (quantity == 0);

    // أسعار
    final price = _asDouble(json['price']);
    final original =
        json['original_price'] != null
            ? _asDouble(json['original_price'])
            : (json['newPrice'] != null && _asDouble(json['newPrice']) > 0
                ? _asDouble(json['newPrice'])
                : null);

    // image_with_sizes (قد تكون Map بأسامي مختلفة حسب سيرفرك)
    ImageSizes? iws;
    final iwsRaw = json['image_with_sizes'];
    if (iwsRaw is Map<String, dynamic>) {
      iws = ImageSizes.fromJson(iwsRaw);
    }

    return Product(
      id: _asInt(json['id']),
      slug: _str(json['slug']), // قد يكون فاضي في /getData — دا مقصود
      name: _str(json['name']),
      sku:
          _str(json['sku']).isNotEmpty
              ? _str(json['sku'])
              : (_str(json['barcode']).isNotEmpty
                  ? _str(json['barcode'])
                  : null),
      description:
          _str(json['description']).isEmpty ? null : _str(json['description']),
      content: _str(json['content']).isEmpty ? null : _str(json['content']),
      quantity: quantity,
      isOutOfStock: isOut,
      stockStatusLabel: _str(json['stock_status_label']),
      stockStatusHtml: _str(json['stock_status_html']),
      price: price,
      priceFormatted:
          _str(json['price_formatted']).isNotEmpty
              ? _str(json['price_formatted'])
              : (price > 0 ? price.toString() : ''),
      originalPrice: original,
      originalPriceFormatted: _str(json['original_price_formatted']),
      reviewsAvg:
          json['reviews_avg'] != null ? _asDouble(json['reviews_avg']) : null,
      reviewsCount: _asInt(json['reviews_count']),
      imageWithSizes: iws,
      weight: json['weight'] != null ? _asInt(json['weight']) : null,
      height: json['height'] != null ? _asInt(json['height']) : null,
      wide: json['wide'] != null ? _asInt(json['wide']) : null,
      length: json['length'] != null ? _asInt(json['length']) : null,
      imageUrl: imageUrl,
      productOptions:
          (json['product_options'] is List)
              ? (json['product_options'] as List)
              : const [],
      store:
          (json['store'] is Map && (json['store'] as Map)['name'] != null)
              ? Store.fromJson(json['store'] as Map<String, dynamic>)
              : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'slug': slug,
      'name': name,
      'sku': sku,
      'description': description,
      'content': content,
      'quantity': quantity,
      'is_out_of_stock': isOutOfStock,
      'stock_status_label': stockStatusLabel,
      'stock_status_html': stockStatusHtml,
      'price': price,
      'price_formatted': priceFormatted,
      'original_price': originalPrice,
      'original_price_formatted': originalPriceFormatted,
      'reviews_avg': reviewsAvg,
      'reviews_count': reviewsCount,
      'image_with_sizes': imageWithSizes?.toJson(),
      'weight': weight,
      'height': height,
      'wide': wide,
      'length': length,
      'image_url': imageUrl,
      'product_options': productOptions,
      'store': store?.toJson(),
    };
  }

  /// يرجّع صورة مصغّرة موثوقة بدون الاعتماد على شكل image_with_sizes
  String getThumbnailUrl() {
    if (imageWithSizes != null) {
      // نحاول دعم الحالتين (List<String> أو String) بدون كسر
      final medium = _firstOf((imageWithSizes as dynamic).medium);
      final origin = _firstOf((imageWithSizes as dynamic).origin);
      final thumb = _firstOf((imageWithSizes as dynamic).thumb);
      final small = _firstOf((imageWithSizes as dynamic).small);

      if (AppConfig.productImageThumbnailSize == 'medium' &&
          medium.isNotEmpty) {
        return medium;
      }
      if (AppConfig.productImageThumbnailSize == 'large' && origin.isNotEmpty) {
        return origin;
      }
      if (AppConfig.productImageThumbnailSize == 'thumb' && thumb.isNotEmpty) {
        return thumb;
      }
      if (small.isNotEmpty) return small;
      if (thumb.isNotEmpty) return thumb;
      if (medium.isNotEmpty) return medium;
      if (origin.isNotEmpty) return origin;
    }
    return imageUrl;
  }
}
