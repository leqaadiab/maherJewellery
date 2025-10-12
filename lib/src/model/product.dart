import 'dart:convert';
import 'dart:ui';

import '../../core/app_config.dart';
import 'image_sizes.dart';
import 'store.dart';

// =================== Utility Functions ===================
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

String _absUrl(String? pathOrUrl) {
  if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
  final lo = pathOrUrl.toLowerCase();
  if (lo.startsWith('http://') || lo.startsWith('https://')) return pathOrUrl;
  final cleaned =
      pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;
  return '${AppConfig.filesBaseUrl}$cleaned';
}

List<String> _parseImages(dynamic raw, {String? fallbackImage}) {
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
        list = [s];
      }
    } catch (_) {
      list = [s];
    }
  } else {
    return const [];
  }

  final images =
      list
          .map((e) => _str(e))
          .where((e) => e.isNotEmpty)
          .map((e) => e.startsWith('http') ? e : '${AppConfig.filesBaseUrl}$e')
          .toList();

  if (images.isEmpty && fallbackImage != null && fallbackImage.isNotEmpty) {
    images.add(_absUrl(fallbackImage));
  }

  return images;
}

String _firstOf(dynamic v) {
  if (v == null) return '';
  if (v is List && v.isNotEmpty) return _str(v.first);
  if (v is String) return _str(v);
  return '';
}

// =================== Product Model ===================
class Product {
  final int id;
  final String slug;

  // Localized fields
  final String name; // Usually Arabic from API
  final String? nameEn;
  final String? description;
  final String? descriptionEn;
  final String? shortDescription;
  final String? shortDescriptionEn;

  // Product details
  final String? sku;
  final String? barcode;
  final String? content;
  final int? quantity;
  final bool isOutOfStock;
  final String stockStatusLabel;
  final String stockStatusHtml;

  // Pricing
  final double price;
  final String priceFormatted;
  final double? originalPrice;
  final String originalPriceFormatted;
  final int? salePercent;

  // Reviews
  final double reviewsAvg;
  final int reviewsCount;

  // Images
  final ImageSizes? imageWithSizes;
  final String imageUrl;
  final List<String> images;

  // Dimensions
  final int? weight;
  final int? height;
  final int? wide;
  final int? length;

  // Relations
  final List<dynamic> productOptions;
  final List<dynamic> attributeSets;
  final List<dynamic> categories;
  final Store? store;

  // Meta
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final bool availableOnWebsite;

  Product({
    required this.id,
    required this.slug,
    required this.name,
    this.nameEn,
    this.description,
    this.descriptionEn,
    this.shortDescription,
    this.shortDescriptionEn,
    this.sku,
    this.barcode,
    this.content,
    this.quantity,
    required this.isOutOfStock,
    required this.stockStatusLabel,
    required this.stockStatusHtml,
    required this.price,
    required this.priceFormatted,
    this.originalPrice,
    required this.originalPriceFormatted,
    this.salePercent,
    required this.reviewsAvg,
    required this.reviewsCount,
    this.imageWithSizes,
    required this.imageUrl,
    required this.images,
    this.weight,
    this.height,
    this.wide,
    this.length,
    required this.productOptions,
    required this.attributeSets,
    required this.categories,
    this.store,
    this.createdAt,
    this.updatedAt,
    this.availableOnWebsite = true,
  });

  // =================== Factory Constructors ===================

  /// Create Product from raw API response
  factory Product.fromJson(Map<String, dynamic> json) {
    // Parse images with fallback
    final String mainImage = _absUrl(
      json['image']?.toString() ?? json['image_url']?.toString(),
    );
    final List<String> images = _parseImages(
      json['images'] ?? json['image_with_sizes']?['origin'],
      fallbackImage: mainImage,
    );

    // Check availability
    final available =
        json.containsKey('available')
            ? _asBool(json['available'])
            : !(_asBool(json['is_out_of_stock']));

    final quantity = json['quantity'] == null ? null : _asInt(json['quantity']);
    final availableOnWebsite = _asBool(json['availableOnWebsite'] ?? true);
    final isOut =
        json.containsKey('is_out_of_stock')
            ? _asBool(json['is_out_of_stock'])
            : !(available && availableOnWebsite) || (quantity == 0);

    // Parse pricing
    final price = _asDouble(json['price']);
    final original =
        json['original_price'] != null
            ? _asDouble(json['original_price'])
            : (json['newPrice'] != null && _asDouble(json['newPrice']) > 0
                ? _asDouble(json['newPrice'])
                : null);

    // Calculate sale percent if applicable
    int? salePercent;
    if (original != null && price > 0 && original > price) {
      salePercent = ((original - price) / original * 100).round();
    }

    // Parse image sizes if available
    ImageSizes? iws;
    final iwsRaw = json['image_with_sizes'];
    if (iwsRaw is Map<String, dynamic>) {
      iws = ImageSizes.fromJson(iwsRaw);
    }

    // Parse dates
    DateTime? createdAt;
    DateTime? updatedAt;
    try {
      if (json['createdAt'] != null) {
        createdAt = DateTime.parse(json['createdAt'].toString());
      }
      if (json['updatedAt'] != null) {
        updatedAt = DateTime.parse(json['updatedAt'].toString());
      }
    } catch (_) {
      // Ignore parsing errors
    }

    // Parse store if available
    Store? store;
    if (json['store'] is Map && (json['store'] as Map)['name'] != null) {
      store = Store.fromJson(json['store'] as Map<String, dynamic>);
    }

    // Generate slug
    String slug = _str(json['slug']);
    if (slug.isEmpty) {
      slug = _str(json['barcode']);
    }
    if (slug.isEmpty) {
      slug = _str(json['id']);
    }

    // Parse names and descriptions
    final nameAr = _str(json['name']);
    final nameEn = _str(json['nameEn'] ?? json['nameEN'] ?? json['name_en']);
    final descAr = _str(json['description']);
    final descEn = _str(
      json['descriptionEn'] ?? json['descriptionEN'] ?? json['description_en'],
    );
    final shortDescAr = _str(json['short_description']);
    final shortDescEn = _str(json['short_description_en']);

    // Parse reviews
    final reviewsAvg = _asDouble(
      json['reviews_avg'] ??
          json['reviewsAvg'] ??
          json['rating'] ??
          json['average_rating'] ??
          json['avg_rating'] ??
          0.0,
    );

    final reviewsCount = _asInt(
      json['reviews_count'] ??
          json['reviewsCount'] ??
          json['rating_count'] ??
          json['comments_count'] ??
          json['reviews'] ??
          0,
    );

    return Product(
      id: _asInt(json['id']),
      slug: slug,
      name:
          nameAr.isNotEmpty ? nameAr : (nameEn.isNotEmpty ? nameEn : 'Product'),
      nameEn: nameEn.isEmpty ? null : nameEn,
      description: descAr.isEmpty ? null : descAr,
      descriptionEn: descEn.isEmpty ? null : descEn,
      shortDescription: shortDescAr.isEmpty ? null : shortDescAr,
      shortDescriptionEn: shortDescEn.isEmpty ? null : shortDescEn,
      sku: _str(json['sku']).isNotEmpty ? _str(json['sku']) : null,
      barcode: _str(json['barcode']).isNotEmpty ? _str(json['barcode']) : null,
      content: _str(json['content']).isEmpty ? null : _str(json['content']),
      quantity: quantity,
      isOutOfStock: isOut,
      stockStatusLabel:
          _str(json['stock_status_label']).isNotEmpty
              ? _str(json['stock_status_label'])
              : (isOut ? 'Out of stock' : 'In stock'),
      stockStatusHtml:
          _str(json['stock_status_html']).isNotEmpty
              ? _str(json['stock_status_html'])
              : (isOut
                  ? '<span class="out-of-stock">Out of stock</span>'
                  : '<span class="in-stock">In stock</span>'),
      price: price,
      priceFormatted:
          _str(json['price_formatted']).isNotEmpty
              ? _str(json['price_formatted'])
              : (price > 0 ? price.toStringAsFixed(2) : '0.00'),
      originalPrice: original,
      originalPriceFormatted: _str(json['original_price_formatted']),
      salePercent: salePercent ?? _asInt(json['sale_percent']),
      reviewsAvg: reviewsAvg,
      reviewsCount: reviewsCount,
      imageWithSizes: iws,
      imageUrl: images.isNotEmpty ? images.first : mainImage,
      images: images,
      weight: json['weight'] != null ? _asInt(json['weight']) : null,
      height: json['height'] != null ? _asInt(json['height']) : null,
      wide: json['wide'] != null ? _asInt(json['wide']) : null,
      length: json['length'] != null ? _asInt(json['length']) : null,
      productOptions:
          (json['product_options'] is List)
              ? (json['product_options'] as List)
              : const [],
      attributeSets:
          (json['attribute_sets'] is List)
              ? (json['attribute_sets'] as List)
              : const [],
      categories:
          (json['categories'] ?? json['categores']) is List
              ? (json['categories'] ?? json['categores'] as List)
              : const [],
      store: store,
      createdAt: createdAt,
      updatedAt: updatedAt,
      availableOnWebsite: availableOnWebsite,
    );
  }

  /// Create a minimal Product for list views
  factory Product.fromListItem(Map<String, dynamic> json) {
    // Use a simpler parsing for list items to improve performance
    final price = _asDouble(json['price']);
    final images = _parseImages(json['images'] ?? json['image']);

    return Product(
      id: _asInt(json['id']),
      slug: _str(json['slug'] ?? json['barcode'] ?? json['id']),
      name: _str(json['name']),
      nameEn: _str(json['nameEn']),
      price: price,
      priceFormatted: price.toStringAsFixed(2),
      originalPrice:
          json['original_price'] != null
              ? _asDouble(json['original_price'])
              : null,
      originalPriceFormatted: '',
      reviewsAvg: _asDouble(json['reviews_avg'] ?? 0),
      reviewsCount: _asInt(json['reviews_count'] ?? 0),
      isOutOfStock: _asBool(json['is_out_of_stock']),
      stockStatusLabel:
          _asBool(json['is_out_of_stock']) ? 'Out of stock' : 'In stock',
      stockStatusHtml: '',
      imageUrl: images.isNotEmpty ? images.first : '',
      images: images,
      productOptions: const [],
      attributeSets: const [],
      categories: const [],
    );
  }

  // =================== Methods ===================

  /// Convert Product back to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'slug': slug,
      'name': name,
      'nameEn': nameEn,
      'description': description,
      'descriptionEn': descriptionEn,
      'short_description': shortDescription,
      'short_description_en': shortDescriptionEn,
      'sku': sku,
      'barcode': barcode,
      'content': content,
      'quantity': quantity,
      'is_out_of_stock': isOutOfStock,
      'stock_status_label': stockStatusLabel,
      'stock_status_html': stockStatusHtml,
      'price': price,
      'price_formatted': priceFormatted,
      'original_price': originalPrice,
      'original_price_formatted': originalPriceFormatted,
      'sale_percent': salePercent,
      'reviews_avg': reviewsAvg,
      'reviews_count': reviewsCount,
      'image_with_sizes': imageWithSizes?.toJson(),
      'weight': weight,
      'height': height,
      'wide': wide,
      'length': length,
      'image_url': imageUrl,
      'images': images,
      'product_options': productOptions,
      'attribute_sets': attributeSets,
      'categories': categories,
      'store': store?.toJson(),
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'availableOnWebsite': availableOnWebsite,
    };
  }

  /// Get minimal JSON for caching/storage
  Map<String, dynamic> toMinimalJson() {
    return {
      'id': id,
      'slug': slug,
      'name': name,
      'nameEn': nameEn,
      'price': price,
      'image': imageUrl,
      'is_out_of_stock': isOutOfStock,
    };
  }

  // =================== Localization Helpers ===================

  /// Get localized product name
  String nameFor(Locale locale) {
    final isAr = locale.languageCode.toLowerCase().startsWith('ar');
    if (isAr) {
      return name.isNotEmpty ? name : (nameEn ?? name);
    } else {
      return (nameEn != null && nameEn!.isNotEmpty) ? nameEn! : name;
    }
  }

  /// Get localized description
  String? descriptionFor(Locale locale) {
    final isAr = locale.languageCode.toLowerCase().startsWith('ar');
    if (isAr) {
      return (description != null && description!.isNotEmpty)
          ? description
          : (descriptionEn ?? description);
    } else {
      return (descriptionEn != null && descriptionEn!.isNotEmpty)
          ? descriptionEn
          : description;
    }
  }

  /// Get localized short description
  String? shortDescriptionFor(Locale locale) {
    final isAr = locale.languageCode.toLowerCase().startsWith('ar');
    if (isAr) {
      return (shortDescription != null && shortDescription!.isNotEmpty)
          ? shortDescription
          : (shortDescriptionEn ?? shortDescription);
    } else {
      return (shortDescriptionEn != null && shortDescriptionEn!.isNotEmpty)
          ? shortDescriptionEn
          : shortDescription;
    }
  }

  // =================== Image Helpers ===================

  /// Get the best thumbnail URL based on configuration
  String getThumbnailUrl() {
    if (imageWithSizes != null) {
      final medium = _firstOf(imageWithSizes!.medium);
      final origin = _firstOf(imageWithSizes!.origin);
      final thumb = _firstOf(imageWithSizes!.thumb);
      final small = _firstOf(imageWithSizes!.small);

      switch (AppConfig.productImageThumbnailSize) {
        case 'medium':
          if (medium.isNotEmpty) return medium;
          break;
        case 'large':
          if (origin.isNotEmpty) return origin;
          break;
        case 'thumb':
          if (thumb.isNotEmpty) return thumb;
          break;
      }

      // Fallback order
      if (small.isNotEmpty) return small;
      if (thumb.isNotEmpty) return thumb;
      if (medium.isNotEmpty) return medium;
      if (origin.isNotEmpty) return origin;
    }
    return imageUrl;
  }

  /// Get all available images
  List<String> getAllImages() {
    final Set<String> allImages = {};

    // Add main images
    allImages.addAll(images);

    // Add image with sizes
    if (imageWithSizes != null) {
      allImages.addAll(
        (imageWithSizes!.origin as List).map((e) => _absUrl(e.toString())),
      );
      allImages.addAll(
        (imageWithSizes!.medium as List).map((e) => _absUrl(e.toString())),
      );
    }

    // Add single image URL
    if (imageUrl.isNotEmpty) {
      allImages.add(imageUrl);
    }

    return allImages.toList();
  }

  // =================== Computed Properties ===================

  /// Check if product has a discount
  bool get hasDiscount =>
      originalPrice != null &&
      originalPrice! > price &&
      (originalPrice! - price).abs() > 0.01;

  /// Get discount percentage
  int get discountPercentage {
    if (!hasDiscount) return 0;
    if (salePercent != null) return salePercent!;
    return ((originalPrice! - price) / originalPrice! * 100).round();
  }

  /// Check if product is in stock
  bool get inStock => !isOutOfStock && (quantity == null || quantity! > 0);

  /// Check if product has reviews
  bool get hasReviews => reviewsCount > 0;

  /// Get formatted price with currency
  String getPriceFormatted({String currency = 'SAR'}) {
    if (priceFormatted.isNotEmpty) return priceFormatted;
    return '$currency ${price.toStringAsFixed(2)}';
  }

  /// Get formatted original price with currency
  String getOriginalPriceFormatted({String currency = 'SAR'}) {
    if (originalPrice == null) return '';
    if (originalPriceFormatted.isNotEmpty) return originalPriceFormatted;
    return '$currency ${originalPrice!.toStringAsFixed(2)}';
  }

  // =================== Utility Methods ===================

  /// Create a copy with updated fields
  Product copyWith({
    int? id,
    String? slug,
    String? name,
    String? nameEn,
    String? description,
    String? descriptionEn,
    String? shortDescription,
    String? shortDescriptionEn,
    String? sku,
    String? barcode,
    String? content,
    int? quantity,
    bool? isOutOfStock,
    String? stockStatusLabel,
    String? stockStatusHtml,
    double? price,
    String? priceFormatted,
    double? originalPrice,
    String? originalPriceFormatted,
    int? salePercent,
    double? reviewsAvg,
    int? reviewsCount,
    ImageSizes? imageWithSizes,
    String? imageUrl,
    List<String>? images,
    int? weight,
    int? height,
    int? wide,
    int? length,
    List<dynamic>? productOptions,
    List<dynamic>? attributeSets,
    List<dynamic>? categories,
    Store? store,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? availableOnWebsite,
  }) {
    return Product(
      id: id ?? this.id,
      slug: slug ?? this.slug,
      name: name ?? this.name,
      nameEn: nameEn ?? this.nameEn,
      description: description ?? this.description,
      descriptionEn: descriptionEn ?? this.descriptionEn,
      shortDescription: shortDescription ?? this.shortDescription,
      shortDescriptionEn: shortDescriptionEn ?? this.shortDescriptionEn,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      content: content ?? this.content,
      quantity: quantity ?? this.quantity,
      isOutOfStock: isOutOfStock ?? this.isOutOfStock,
      stockStatusLabel: stockStatusLabel ?? this.stockStatusLabel,
      stockStatusHtml: stockStatusHtml ?? this.stockStatusHtml,
      price: price ?? this.price,
      priceFormatted: priceFormatted ?? this.priceFormatted,
      originalPrice: originalPrice ?? this.originalPrice,
      originalPriceFormatted:
          originalPriceFormatted ?? this.originalPriceFormatted,
      salePercent: salePercent ?? this.salePercent,
      reviewsAvg: reviewsAvg ?? this.reviewsAvg,
      reviewsCount: reviewsCount ?? this.reviewsCount,
      imageWithSizes: imageWithSizes ?? this.imageWithSizes,
      imageUrl: imageUrl ?? this.imageUrl,
      images: images ?? this.images,
      weight: weight ?? this.weight,
      height: height ?? this.height,
      wide: wide ?? this.wide,
      length: length ?? this.length,
      productOptions: productOptions ?? this.productOptions,
      attributeSets: attributeSets ?? this.attributeSets,
      categories: categories ?? this.categories,
      store: store ?? this.store,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      availableOnWebsite: availableOnWebsite ?? this.availableOnWebsite,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Product && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Product(id: $id, name: $name, price: $price)';
}
