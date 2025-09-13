import 'dart:convert';

class Order {
  final int id;
  final String code;
  final OrderStatus status;
  final String statusHtml;
  final OrderCustomer customer;
  final String createdAt;
  final String amount;
  final String amountFormatted;
  final String taxAmount;
  final String taxAmountFormatted;
  final String shippingAmount;
  final String shippingAmountFormatted;
  final OrderMethod shippingMethod;
  final OrderStatus shippingStatus;
  final String shippingStatusHtml;
  final OrderMethod paymentMethod;
  final OrderStatus paymentStatus;
  final String paymentStatusHtml;
  final int productsCount;
  final List<dynamic> products;

  Order({
    required this.id,
    required this.code,
    required this.status,
    required this.statusHtml,
    required this.customer,
    required this.createdAt,
    required this.amount,
    required this.amountFormatted,
    required this.taxAmount,
    required this.taxAmountFormatted,
    required this.shippingAmount,
    required this.shippingAmountFormatted,
    required this.shippingMethod,
    required this.shippingStatus,
    required this.shippingStatusHtml,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.paymentStatusHtml,
    required this.productsCount,
    required this.products,
  });

  /// المصنّع الأصلي (للـ API القديم)
  factory Order.fromJson(Map<String, dynamic> json) {
    return Order(
      id: json['id'],
      code: json['code'],
      status: OrderStatus.fromJson(json['status']),
      statusHtml: json['status_html'],
      customer: OrderCustomer.fromJson(json['customer']),
      createdAt: json['created_at'],
      amount: json['amount'],
      amountFormatted: json['amount_formatted'],
      taxAmount: json['tax_amount'],
      taxAmountFormatted: json['tax_amount_formatted'],
      shippingAmount: json['shipping_amount'],
      shippingAmountFormatted: json['shipping_amount_formatted'],
      shippingMethod: OrderMethod.fromJson(json['shipping_method']),
      shippingStatus: OrderStatus.fromJson(json['shipping_status']),
      shippingStatusHtml: json['shipping_status_html'],
      paymentMethod: OrderMethod.fromJson(json['payment_method']),
      paymentStatus: OrderStatus.fromJson(json['payment_status']),
      paymentStatusHtml: json['payment_status_html'],
      productsCount: json['products_count'] ?? 0,
      products: (json['products'] as List).toList(),
    );
  }

  /// مصنع متوافق مع /api/carts (زي الويب)
  factory Order.fromCartsApi(Map<String, dynamic> json) {
    String _s(v) => (v ?? '').toString();
    String _fmt(v) => _s(v).isEmpty ? '0.00' : _s(v);

    final Map<String, dynamic> user =
        (json['usersId'] is Map)
            ? Map<String, dynamic>.from(json['usersId'])
            : {};
    final Map<String, dynamic> shipping =
        (json['shippingMethodsId'] is Map)
            ? Map<String, dynamic>.from(json['shippingMethodsId'])
            : {};
    final List items =
        (json['cartItemsList'] is List)
            ? List.from(json['cartItemsList'])
            : const [];

    // اجماليّات
    final double subtotal =
        double.tryParse(_fmt(json['total'])) ?? 0.0; // مجموع المنتجات
    final double shippingPrice =
        double.tryParse(_fmt(json['shippingPrice'])) ?? 0.0;
    final double tamaraFee =
        double.tryParse(_fmt(json['tamaraFee'])) ?? 0.0; // لو تعتبر ضريبة/رسوم
    final double coupons = double.tryParse(_fmt(json['couponsValue'])) ?? 0.0;
    final double grandTotal = subtotal + shippingPrice + tamaraFee - coupons;

    List<dynamic> legacyProducts =
        items.map((it) {
          final Map i = Map<String, dynamic>.from(it);
          final Map p = Map<String, dynamic>.from(i['productsId'] ?? {});

          // الصور جاية JSON String
          String imageName = '';
          try {
            final images = p['images'];
            final List imgs =
                images is String
                    ? (jsonDecode(images) as List)
                    : (images as List? ?? const []);
            if (imgs.isNotEmpty) imageName = imgs.first.toString();
          } catch (_) {}

          // ابنِ URL كامل للصورة (عدّل المسار لو مختلف عندك)
          String imageUrl =
              imageName.isEmpty
                  ? ''
                  : (imageName.startsWith('http')
                      ? imageName
                      : 'https://maherjewellery.com.sa:4000/uploads/$imageName');

          final String name =
              _s(p['name']).isNotEmpty ? _s(p['name']) : _s(p['nameEn']);

          final int qty =
              (i['quantity'] is int)
                  ? i['quantity'] as int
                  : int.tryParse(_s(i['quantity'])) ?? 0;

          final String price = _fmt(i['price']); // سعر الوحدة في العنصر
          final String total = _fmt(i['total']); // إجمالي العنصر (سعر * كمية)

          return {
            // مفاتيح متوافقة مع الـ UI الحالي
            'product_id': p['id'],
            'product_slug': _s(p['slug']), // غالباً مش موجود في carts
            'product_name': name.isEmpty ? 'N/A' : name,
            'product_image': imageUrl,
            'attributes': '',

            'quantity': qty,
            'amount_formatted': 'SAR $price',
            'total_formatted': 'SAR $total',
          };
        }).toList();

    // عدد المنتجات الحقيقي (مجموع الكميات)
    final int productsCount = items.fold<int>(0, (sum, it) {
      final q =
          (it is Map && (it['quantity'] is int))
              ? it['quantity'] as int
              : int.tryParse(_s((it as Map)['quantity'])) ?? 1;
      return sum + q;
    });

    final String statusVal =
        _s(json['orderStatus']).isEmpty ? 'pending' : _s(json['orderStatus']);

    return Order(
      id: (json['id'] as num).toInt(),
      code: '#${json['id']}',

      status: OrderStatus(value: statusVal, label: statusVal),
      statusHtml: '',

      customer: OrderCustomer(
        name: _s(user['fullName']),
        email: _s(user['email']),
        phone: _s(user['phone']),
      ),

      createdAt: _s(json['createdAt']),

      // خلي amount هو الإجمالي النهائي اللي طالبه (يشمل الشحن والرسوم ويطرح الكوبون)
      amount: grandTotal.toStringAsFixed(2),
      amountFormatted: 'SAR ${grandTotal.toStringAsFixed(2)}',

      // الضريبة/الرسوم (لو عندك قيمة ضريبة مستقلة بدّل tamaraFee بها)
      taxAmount: tamaraFee.toStringAsFixed(2),
      taxAmountFormatted: 'SAR ${tamaraFee.toStringAsFixed(2)}',

      shippingAmount: shippingPrice.toStringAsFixed(2),
      shippingAmountFormatted: 'SAR ${shippingPrice.toStringAsFixed(2)}',

      shippingMethod: OrderMethod(
        value: _s(shipping['name']),
        label: _s(shipping['name']),
      ),

      shippingStatus: OrderStatus(value: statusVal, label: statusVal),
      shippingStatusHtml: '',

      paymentMethod: OrderMethod(
        value: _s(json['paymentMethod']),
        label: _s(json['paymentMethod']),
      ),

      paymentStatus: OrderStatus(value: '', label: ''),
      paymentStatusHtml: '',

      productsCount: productsCount,
      products: legacyProducts, // ← ← نغذي الشاشة مباشرة بالشكل القديم
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'status': status.toJson(),
      'status_html': statusHtml,
      'customer': customer.toJson(),
      'created_at': createdAt,
      'amount': amount,
      'amount_formatted': amountFormatted,
      'tax_amount': taxAmount,
      'tax_amount_formatted': taxAmountFormatted,
      'shipping_amount': shippingAmount,
      'shipping_amount_formatted': shippingAmountFormatted,
      'shipping_method': shippingMethod.toJson(),
      'shipping_status': shippingStatus.toJson(),
      'shipping_status_html': shippingStatusHtml,
      'payment_method': paymentMethod.toJson(),
      'payment_status': paymentStatus.toJson(),
      'payment_status_html': paymentStatusHtml,
      'products_count': productsCount,
      'products': products,
    };
  }
}

class OrderStatus {
  final String value;
  final String label;

  OrderStatus({required this.value, required this.label});

  factory OrderStatus.fromJson(Map<String, dynamic> json) {
    return OrderStatus(value: json['value'] ?? '', label: json['label'] ?? '');
  }

  Map<String, dynamic> toJson() {
    return {'value': value, 'label': label};
  }
}

class OrderMethod {
  final String value;
  final String label;

  OrderMethod({required this.value, required this.label});

  factory OrderMethod.fromJson(Map<String, dynamic> json) {
    return OrderMethod(value: json['value'] ?? '', label: json['label'] ?? '');
  }

  Map<String, dynamic> toJson() {
    return {'value': value, 'label': label};
  }
}

class OrderCustomer {
  final String name;
  final String email;
  final String phone;

  OrderCustomer({required this.name, required this.email, required this.phone});

  factory OrderCustomer.fromJson(Map<String, dynamic> json) {
    return OrderCustomer(
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      phone: json['phone'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'email': email, 'phone': phone};
  }
}

class OrderListResponse {
  final List<Order> data;
  final OrderLinks links;
  final OrderMeta meta;
  final bool error;
  final String? message;

  OrderListResponse({
    required this.data,
    required this.links,
    required this.meta,
    required this.error,
    this.message,
  });

  factory OrderListResponse.fromJson(Map<String, dynamic> json) {
    return OrderListResponse(
      data: (json['data'] as List).map((item) => Order.fromJson(item)).toList(),
      links: OrderLinks.fromJson(json['links']),
      meta: OrderMeta.fromJson(json['meta']),
      error: json['error'] ?? false,
      message: json['message'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'data': data.map((item) => item.toJson()).toList(),
      'links': links.toJson(),
      'meta': meta.toJson(),
      'error': error,
      'message': message,
    };
  }
}

class OrderLinks {
  final String first;
  final String last;
  final String? prev;
  final String? next;

  OrderLinks({required this.first, required this.last, this.prev, this.next});

  factory OrderLinks.fromJson(Map<String, dynamic> json) {
    return OrderLinks(
      first: json['first'],
      last: json['last'],
      prev: json['prev'],
      next: json['next'],
    );
  }

  Map<String, dynamic> toJson() {
    return {'first': first, 'last': last, 'prev': prev, 'next': next};
  }
}

class OrderMeta {
  final int currentPage;
  final int from;
  final int lastPage;
  final List<OrderMetaLink> links;
  final String path;
  final int perPage;
  final int to;
  final int total;

  OrderMeta({
    required this.currentPage,
    required this.from,
    required this.lastPage,
    required this.links,
    required this.path,
    required this.perPage,
    required this.to,
    required this.total,
  });

  factory OrderMeta.fromJson(Map<String, dynamic> json) {
    return OrderMeta(
      currentPage: json['current_page'],
      from: json['from'],
      lastPage: json['last_page'],
      links:
          (json['links'] as List)
              .map((item) => OrderMetaLink.fromJson(item))
              .toList(),
      path: json['path'],
      perPage: json['per_page'],
      to: json['to'],
      total: json['total'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'current_page': currentPage,
      'from': from,
      'last_page': lastPage,
      'links': links.map((item) => item.toJson()).toList(),
      'path': path,
      'per_page': perPage,
      'to': to,
      'total': total,
    };
  }
}

class OrderMetaLink {
  final String? url;
  final String label;
  final bool active;

  OrderMetaLink({this.url, required this.label, required this.active});

  factory OrderMetaLink.fromJson(Map<String, dynamic> json) {
    return OrderMetaLink(
      url: json['url'],
      label: json['label'],
      active: json['active'],
    );
  }

  Map<String, dynamic> toJson() {
    return {'url': url, 'label': label, 'active': active};
  }
}
