import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:martfury/src/model/order.dart';
import 'package:martfury/src/service/order_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/product_detail_screen.dart';

import '../../service/product_service.dart';
import '../../utils/app_network_image.dart';

class OrderDetailScreen extends StatefulWidget {
  final Order order;
  const OrderDetailScreen({super.key, required this.order});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  final OrderService _orderService = OrderService();

  Order? _currentOrder; // موديلك الحالي (لو متاح)
  Map<String, dynamic>? _rawOrder; // ردّ API الجديد (cartItemsList..)
  bool _isLoading = false;
  final ProductService _productService = ProductService(); // فوق مع المتغيّرات

  // ---------- helpers ----------
  String _getS(Map m, List<String> keys, {String def = ''}) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString();
    }
    return def;
  }

  int _getI(Map m, List<String> keys, {int def = 0}) {
    for (final k in keys) {
      final v = m[k];
      if (v is int) return v;
      if (v is String) {
        final p = int.tryParse(v);
        if (p != null) return p;
      }
    }
    return def;
  }

  String _formatCurrency(dynamic v) {
    if (v == null) return 'N/A';
    final s = v.toString();
    // عدِّل البادئة حسب الإعدادات عندك لو لزم
    return s.startsWith('SAR') || s.startsWith('ر.س') ? s : 'SAR $s';
  }

  String _composeImageUrl(String raw) {
    if (raw.isEmpty) return '';
    if (raw.startsWith('http')) return raw;
    // NOTE: عدّل الـ base path هنا لو مختلف عندك
    return 'https://maherjewellery.com.sa:4000/uploads/$raw';
  }

  @override
  void initState() {
    super.initState();
    _currentOrder = widget.order;
    _loadOrderDetails(); // بنحاول نجيب الشكل الجديد علشان نطبع المنتجات لو الموديل ناقص
  }

  Future<void> _loadOrderDetails() async {
    try {
      setState(() => _isLoading = true);
      final details = await _orderService.getOrderDetails(_currentOrder!.id);

      // بعض الـ APIs بترجع data كـ Map، وأحياناً List فيها عنصر واحد
      final d = details['data'];
      Map<String, dynamic>? orderMap;
      if (d is Map<String, dynamic>) {
        orderMap = d;
      } else if (d is List && d.isNotEmpty && d.first is Map) {
        orderMap = Map<String, dynamic>.from(d.first as Map);
      }

      if (mounted) {
        setState(() {
          _rawOrder = orderMap;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // =============== Normalized items (موحّدة المصدر) ===============
  List<Map<String, dynamic>> _getOrderItems() {
    // 1) لو عندك منتجات داخل موديل Order (الشكل القديم)
    if (_currentOrder?.products.isNotEmpty == true) {
      return _currentOrder!.products.map<Map<String, dynamic>>((p) {
        final Map pm = p as Map;
        return {
          'id': _getI(pm, ['product_id', 'id']),
          'slug': _getS(pm, ['product_slug', 'slug']),
          'name': _getS(pm, ['product_name', 'name', 'title'], def: 'N/A'),
          'image': _getS(pm, [
            'product_image',
            'image_url',
            'image',
            'thumb',
            'thumbnail',
          ]),
          'attributes': pm['attributes']?.toString() ?? '',
          'quantity': _getI(pm, ['quantity', 'qty'], def: 0),
          'amount_formatted': _getS(pm, [
            'amount_formatted',
            'price_formatted',
            'price_text',
            'price',
          ], def: 'N/A'),
          'total_formatted': _getS(pm, [
            'total_formatted',
            'total_text',
            'total',
          ], def: 'N/A'),
        };
      }).toList();
    }

    // 2) fallback: cartItemsList من الـ API الجديد
    final list = _rawOrder?['cartItemsList'];
    if (list is List) {
      return list.map<Map<String, dynamic>>((item) {
        final Map it = Map<String, dynamic>.from(item);
        final Map prod = Map<String, dynamic>.from(it['productsId'] ?? {});
        // images في الرد جاية JSON string
        String img = '';
        try {
          final images = prod['images'];
          if (images != null) {
            final arr =
                images is String
                    ? (jsonDecode(images) as List)
                    : (images as List);
            if (arr.isNotEmpty) img = _composeImageUrl(arr.first.toString());
          }
        } catch (_) {}
        return {
          'id': prod['id'],
          'slug': _getS(prod, [
            'slug',
          ]), // في غالبية الردود مش موجود، فهنعتمد على id
          'name': _getS(prod, ['name', 'nameEn'], def: 'N/A'),
          'image': img,
          'attributes': '', // مفيش attributes في الرد دا
          'quantity': _getI(it, ['quantity'], def: 0),
          'amount_formatted': _formatCurrency(it['price']),
          'total_formatted': _formatCurrency(it['total']),
        };
      }).toList();
    }

    return const [];
  }

  // =============== UI helpers (status) ===============
  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return const Color(0xFFFFB800);
      case 'processing':
        return const Color(0xFF2196F3);
      case 'completed':
        return const Color(0xFF4CAF50);
      case 'canceled':
        return const Color(0xFFF44336);
      default:
        return const Color(0xFF9E9E9E);
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Icons.schedule;
      case 'processing':
        return Icons.local_shipping;
      case 'completed':
        return Icons.check_circle;
      case 'canceled':
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  String _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'orders.status_pending'.tr();
      case 'processing':
        return 'orders.status_processing'.tr();
      case 'completed':
        return 'orders.status_completed'.tr();
      case 'canceled':
        return 'orders.status_cancelled'.tr();
      default:
        return status;
    }
  }

  // =============== Navigation to product ===============
  Future<void> _navigateToProduct(dynamic product) async {
    Map<String, dynamic> p =
        product is Map<String, dynamic> ? product : <String, dynamic>{};

    // لو العنصر جاي من carts هيبقى جواه productsId
    final Map<String, dynamic> raw =
        p['productsId'] is Map ? Map<String, dynamic>.from(p['productsId']) : p;

    // استخرج القيم من أي شكل متاح
    final int? productId =
        (p['product_id'] ?? raw['id']) is int
            ? (p['product_id'] ?? raw['id']) as int
            : int.tryParse('${p['product_id'] ?? raw['id'] ?? ''}');

    final String slug = (p['product_slug'] ?? raw['slug'] ?? '').toString();
    final String productName =
        (p['product_name'] ?? raw['name'] ?? 'N/A').toString();

    // صورة (لو images سترينج JSON)
    String productImage = (p['product_image'] ?? '').toString();
    if (productImage.isEmpty) {
      final imgs = raw['images'];
      if (imgs is String && imgs.isNotEmpty) {
        try {
          final List list = List.from(jsonDecode(imgs));
          if (list.isNotEmpty) productImage = list.first.toString();
        } catch (_) {}
      }
    }

    try {
      // أضف لسجل المُشاهدة (اختياري)
      await ProductService.addToRecentlyViewed({
        'id': productId,
        'slug': slug.isNotEmpty ? slug : null,
        'image': productImage,
      });

      // أفضلية الـ slug لو موجود
      if (slug.isNotEmpty) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(product: {'id': productId}),
          ),
        );
        return;
      }

      // افتح بالـ id لو متاح
      if (productId != null) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(product: {'id': productId}),
          ),
        );
        return;
      }

      // مفيش ولا واحد
      throw Exception('no_id_or_slug');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Product "$productName" is no longer available'),
          backgroundColor: const Color(0xFFF44336),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // =============== UI building ===============
  @override
  Widget build(BuildContext context) {
    final items = _getOrderItems();
    final orderStatus =
        _currentOrder?.status.value ??
        (_rawOrder?['orderStatus']?.toString() ?? 'pending');
    final statusColor = _getStatusColor(orderStatus);
    final statusIcon = _getStatusIcon(orderStatus);

    // customer
    final customerName =
        _currentOrder?.customer.name ??
        (_rawOrder?['usersId']?['fullName']?.toString() ??
            (_rawOrder?['addressesId']?['firstName']?.toString() ?? ''));
    final customerEmail =
        _currentOrder?.customer.email ??
        (_rawOrder?['usersId']?['email']?.toString() ??
            (_rawOrder?['addressesId']?['email']?.toString() ?? ''));

    // shipping
    final shippingMethod =
        _currentOrder?.shippingMethod.label ??
        (_rawOrder?['shippingMethodsId']?['name']?.toString() ?? '—');
    final shippingStatus =
        _currentOrder?.shippingStatus.label ?? _getStatusText(orderStatus);

    // payment
    final paymentMethod =
        _currentOrder?.paymentMethod.label ??
        (_rawOrder?['paymentMethod']?.toString() ?? '—');

    // totals
    final totalFormatted =
        _currentOrder?.amountFormatted ?? _formatCurrency(_rawOrder?['total']);
    final shippingAmountFormatted =
        _currentOrder?.shippingAmountFormatted ??
        _formatCurrency(_rawOrder?['shippingPrice']);
    final taxFormatted = _currentOrder?.taxAmountFormatted ?? '—';

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: Text(
          'orders.order_details'.tr(),
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
      ),
      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Status Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            statusColor.withValues(alpha: .1),
                            statusColor.withValues(alpha: .05),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: statusColor.withValues(alpha: .3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: statusColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              statusIcon,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _getStatusText(orderStatus),
                                  style: kAppTextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: statusColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Order ${_currentOrder?.code ?? ''}',
                                  style: kAppTextStyle(
                                    fontSize: 14,
                                    color: AppColors.getSecondaryTextColor(
                                      context,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, size: 20),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _currentOrder?.code ?? ''),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'orders.order_number_copied'.tr(),
                                  ),
                                ),
                              );
                            },
                            color: statusColor,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Order Info
                    _buildSectionCard(
                      title: 'orders.order_information'.tr(),
                      icon: Icons.receipt_long,
                      child: Column(
                        children: [
                          _buildInfoRow(
                            'orders.order_number_label'.tr(),
                            _currentOrder?.code ?? '—',
                            icon: Icons.tag,
                          ),
                          _buildInfoRow(
                            'orders.order_date_label'.tr(),
                            _formatDate(
                              _currentOrder?.createdAt ??
                                  _rawOrder?['createdAt'],
                            ),
                            icon: Icons.calendar_today,
                          ),
                          // _buildInfoRow(
                          //   'orders.tax_amount_label'.tr(),
                          //   taxFormatted,
                          //   icon: Icons.account_balance,
                          // ),
                          _buildInfoRow(
                            'orders.shipping_amount_label'.tr(),
                            shippingAmountFormatted,
                            icon: Icons.local_shipping,
                          ),
                          _buildInfoRow(
                            'orders.total_amount_label'.tr(),
                            totalFormatted,
                            icon: Icons.attach_money,
                            isTotal: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Customer
                    _buildSectionCard(
                      title: 'orders.customer_information'.tr(),
                      icon: Icons.person,
                      child: Column(
                        children: [
                          _buildInfoRow(
                            'orders.customer_name'.tr(),
                            customerName.isEmpty ? '—' : customerName,
                            icon: Icons.person_outline,
                          ),
                          _buildInfoRow(
                            'common.email'.tr(),
                            customerEmail.isEmpty ? '—' : customerEmail,
                            icon: Icons.email_outlined,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Shipping
                    _buildSectionCard(
                      title: 'orders.shipping_information'.tr(),
                      icon: Icons.local_shipping,
                      child: Column(
                        children: [
                          _buildInfoRow(
                            'orders.shipping_method'.tr(),
                            shippingMethod,
                            icon: Icons.local_shipping_outlined,
                          ),
                          _buildInfoRow(
                            'orders.shipping_status'.tr(),
                            shippingStatus,
                            icon: Icons.track_changes,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Payment
                    _buildSectionCard(
                      title: 'orders.payment_information'.tr(),
                      icon: Icons.payment,
                      child: _buildInfoRow(
                        'orders.payment_method'.tr(),
                        paymentMethod,
                        icon: Icons.credit_card,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Products
                    _buildSectionCard(
                      title: 'orders.products'.tr(),
                      icon: Icons.shopping_bag,
                      child:
                          items.isEmpty
                              ? _emptyProducts(context)
                              : Column(
                                children:
                                    items.asMap().entries.map((e) {
                                      final isLast = e.key == items.length - 1;
                                      return Padding(
                                        padding: EdgeInsets.only(
                                          bottom: isLast ? 0 : 16,
                                        ),
                                        child: _buildProductItem(items[e.key]),
                                      );
                                    }).toList(),
                              ),
                    ),
                  ],
                ),
              ),
    );
  }

  String _formatDate(dynamic dateString) {
    try {
      final d =
          dateString is String
              ? DateTime.parse(dateString)
              : DateTime.parse(dateString.toString());
      return DateFormat('dd MMM yyyy').format(d);
    } catch (_) {
      return '—';
    }
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.getSkeletonColor(context).withValues(alpha: .1),
            spreadRadius: 1,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: .1),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 20),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.all(16), child: child),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value, {
    IconData? icon,
    bool isTotal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 18,
              color: AppColors.getSecondaryTextColor(context),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: kAppTextStyle(
                fontSize: 14,
                color: AppColors.getSecondaryTextColor(context),
                fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: kAppTextStyle(
                fontSize: 14,
                fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
                color:
                    isTotal
                        ? AppColors.primary
                        : AppColors.getPrimaryTextColor(context),
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyProducts(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(
            Icons.shopping_bag_outlined,
            size: 48,
            color: AppColors.getSecondaryTextColor(context),
          ),
          const SizedBox(height: 16),
          Text(
            'orders.no_products_in_order'.tr(),
            style: kAppTextStyle(
              fontSize: 16,
              color: AppColors.getSecondaryTextColor(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductItem(Map item) {
    final String imageUrl = item['image']?.toString() ?? '';
    final String name = item['name']?.toString() ?? 'N/A';
    final String attrs = item['attributes']?.toString() ?? '';
    final String qty = (item['quantity'] ?? 0).toString();
    final String price = item['amount_formatted']?.toString() ?? 'N/A';
    final String total = item['total_formatted']?.toString() ?? 'N/A';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.getBackgroundColor(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.getBorderColor(context)),
      ),
      child: InkWell(
        onTap: () => _navigateToProduct(item),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: AppColors.getCardBackgroundColor(context),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child:
                      imageUrl.isNotEmpty
                          ? AppNetworkImage(
                            imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _imgFallback(context),
                          )
                          : _imgFallback(context),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: kAppTextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.getPrimaryTextColor(context),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios,
                          size: 14,
                          color: AppColors.getSecondaryTextColor(
                            context,
                          ).withValues(alpha: .6),
                        ),
                      ],
                    ),
                    if (attrs.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              Theme.of(context).brightness == Brightness.dark
                                  ? Colors.blue[900]!.withValues(alpha: .2)
                                  : Colors.blue[50],
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          attrs,
                          style: kAppTextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                    ? Colors.blue[300]
                                    : Colors.blue[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildProductDetailChip(
                          'orders.quantity_label'.tr(),
                          qty,
                          Icons.inventory_2_outlined,
                        ),
                        _buildProductDetailChip(
                          'orders.price_label'.tr(),
                          price,
                          Icons.attach_money,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calculate,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${'orders.total_label'.tr()}: $total',
                            style: kAppTextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imgFallback(BuildContext context) => Container(
    color: AppColors.getSkeletonColor(context),
    child: Icon(
      Icons.image_not_supported,
      size: 32,
      color: AppColors.getSecondaryTextColor(context),
    ),
  );

  Widget _buildProductDetailChip(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.getBorderColor(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.getSecondaryTextColor(context)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '$label: $value',
              style: kAppTextStyle(
                fontSize: 12,
                color: AppColors.getSecondaryTextColor(context),
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
