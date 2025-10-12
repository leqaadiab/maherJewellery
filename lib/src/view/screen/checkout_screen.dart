import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/model/address.dart';
import 'package:martfury/src/model/payment_type.dart';
import 'package:martfury/src/model/shipping_method.dart';
import 'package:martfury/src/service/address_service.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/payment_service.dart';
import 'package:martfury/src/service/shipping_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:webview_flutter/webview_flutter.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen>
    with TickerProviderStateMixin {
  // Services
  final _shippingService = ShippingService();
  final _paymentService = PaymentService();
  final _addressService = AddressService();
  final _cartService = CartService();

  // Animations
  late final AnimationController _a;
  late final Animation<double> _fade;
  late final Animation<double> _slide;

  // State
  bool _loading = true;
  bool _placing = false;
  String? _error;
  int _step = 0;

  // Data
  List<ShippingMethod> _shipping = [];
  List<Address> _addresses = [];
  List<PaymentType> _payment = [];

  ShippingMethod? _selectedShipping;
  Address? _selectedAddress;

  String _paymentMethod = 'transfer';
  PaymentType? _selectedPaymentType;
  InstalmentOption? _selectedInstalment;
  bool _giftPackaging = true;

  // Totals - Fixed tax calculation
  double _grandTotal = 0;

  double get _subtotal => _grandTotal / 1.15;
  double get _tax => _grandTotal - _subtotal;
  double get _shippingPrice => _selectedShipping?.value ?? 0;
  double get _tamaraFee => 0;

  @override
  void initState() {
    super.initState();
    _a = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fade = CurvedAnimation(parent: _a, curve: Curves.easeOut);
    _slide = Tween<double>(begin: 24, end: 0).animate(_fade);
    _bootstrap();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final uid = await TokenService.getUserId();
      if (uid == null) throw Exception('login_required');

      final shipping = await _shippingService.getShippingMethods();
      final addresses = await _addressService.getAddresses(usersId: uid);

      final items = await _cartService.getMyCartItemsForUi();
      final cartSummary = await _cartService.getMyCartSummary();
      _grandTotal =
          double.tryParse(cartSummary?['total']?.toString() ?? '0') ?? 0.0;

      List<PaymentType> types = [];
      try {
        types = await _paymentService.getPaymentTypes(_grandTotal);
      } catch (_) {}

      setState(() {
        _shipping = shipping;
        _addresses = addresses;
        _payment = types;
        _selectedShipping = shipping.isNotEmpty ? shipping.first : null;
        _selectedAddress = addresses.isNotEmpty ? addresses.first : null;
        _loading = false;
      });

      _a.forward();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _tamaraLocale() {
    final l = context.locale;
    return l.languageCode == 'ar' ? 'ar_SA' : 'en_US';
  }

  void _next() => setState(() => _step = (_step + 1).clamp(0, 3));
  void _prev() => setState(() => _step = (_step - 1).clamp(0, 3));

  bool _canGoNext() {
    switch (_step) {
      case 0:
        return _selectedShipping != null;
      case 1:
        return _selectedAddress != null;
      case 2:
        if (_selectedPaymentType?.isInstalments == true) {
          return _selectedInstalment != null;
        }
        return true;
      case 3:
        return true;
      default:
        return false;
    }
  }

  void _snack(String msg, {bool ok = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: kAppTextStyle(color: Colors.white)),
        backgroundColor: ok ? const Color(0xFF16a34a) : const Color(0xFFef4444),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _placeOrderTransfer() async {
    if (_selectedShipping == null) {
      return _snack(tr('checkout.select_shipping_first'));
    }
    if (_selectedAddress == null) {
      return _snack(tr('checkout.select_address_first'));
    }

    setState(() => _placing = true);
    try {
      await _cartService.placeOrder(
        paymentMethod: 'transfer',
        shippingMethodsId: _selectedShipping!.id,
        shippingPrice: _selectedShipping!.value,
        giftPackaging: _giftPackaging,
        addressesId: _selectedAddress!.id,
        done: true,
        tamaraFee: 0,
      );
      _snack(tr('checkout.order_received_success'), ok: true);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthRequiredException {
      _snack(tr('auth.login_required'));
    } catch (e) {
      _snack(tr('checkout.order_place_failed', namedArgs: {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  Future<void> _placeOrderGeidea() async {
    if (_selectedShipping == null) {
      return _snack(tr('checkout.select_shipping_first'));
    }
    if (_selectedAddress == null) {
      return _snack(tr('checkout.select_address_first'));
    }

    setState(() => _placing = true);
    try {
      try {
        await _cartService.placeOrder(
          paymentMethod: 'geidea',
          shippingMethodsId: _selectedShipping!.id,
          shippingPrice: _selectedShipping!.value,
          giftPackaging: _giftPackaging,
          addressesId: _selectedAddress!.id,
          done: false,
          tamaraFee: 0,
        );
      } catch (_) {}

      final cartId = await _cartService.getCurrentCartId();
      if (cartId == null) throw Exception('Cart not found');

      final url = await _paymentService.createGeideaCheckout(cartsId: cartId);
      if (url == null) throw Exception('Geidea URL not returned');

      if (!mounted) return;
      final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder:
              (_) => PaymentWebViewScreen(url: url.toString(), title: 'Geidea'),
        ),
      );

      if (ok == true) {
        _snack(tr('checkout.order_received_success'), ok: true);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } else if (ok == false) {
        _snack(tr('checkout.payment_cancelled'));
      }
    } on AuthRequiredException {
      _snack(tr('auth.login_required'));
    } catch (e) {
      _snack(tr('checkout.order_place_failed', namedArgs: {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  Future<void> _placeOrderOnline() async {
    if (_selectedShipping == null) {
      return _snack(tr('checkout.select_shipping_first'));
    }
    if (_selectedAddress == null) {
      return _snack(tr('checkout.select_address_first'));
    }

    if (_selectedPaymentType == null) {
      return _snack(tr('checkout.payment_method_not_found'));
    }

    if (_selectedPaymentType!.isInstalments && _selectedInstalment == null) {
      return _snack(tr('checkout.select_instalments'));
    }

    setState(() => _placing = true);
    try {
      try {
        await _cartService.placeOrder(
          paymentMethod: _selectedPaymentType!.name,
          shippingMethodsId: _selectedShipping!.id,
          shippingPrice: _selectedShipping!.value,
          giftPackaging: _giftPackaging,
          addressesId: _selectedAddress!.id,
          done: false,
          tamaraFee: 0,
        );
      } catch (_) {}

      final cartId = await _cartService.getCurrentCartId();
      if (cartId == null) throw Exception('Cart not found');

      final isPayNow = _selectedPaymentType!.isPayNow;
      final paymentType = isPayNow ? 'PAY_NOW' : 'PAY_BY_INSTALMENTS';
      final instalments =
          isPayNow ? 0 : (_selectedInstalment?.instalments ?? 3);

      final url = await _paymentService.createCheckout(
        cartsId: cartId,
        paymentType: paymentType,
        instalments: instalments,
        locale: _tamaraLocale(),
      );

      if (url == null) throw Exception('Checkout URL not returned');

      if (!mounted) return;
      final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder:
              (_) => PaymentWebViewScreen(
                url: url.toString(),
                title: _getPaymentDisplayName(_selectedPaymentType!),
              ),
        ),
      );

      if (ok == true) {
        _snack(tr('checkout.order_received_success'), ok: true);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } else if (ok == false) {
        _snack(tr('checkout.payment_cancelled'));
      }
    } on AuthRequiredException {
      _snack(tr('auth.login_required'));
    } catch (e) {
      _snack(tr('checkout.order_place_failed', namedArgs: {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  String _getPaymentDisplayName(PaymentType paymentType) {
    if (paymentType.isPayNow) {
      return tr(
        'checkout.pay_now_with_provider',
        namedArgs: {'provider': 'Tamara'},
      );
    } else if (paymentType.isInstalments) {
      return tr(
        'checkout.instalments_with_provider',
        namedArgs: {'provider': 'Tamara'},
      );
    }
    return paymentType.displayName(context);
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    if (_loading) return const _LoadingView();
    if (_error != null) {
      return _ErrorView(message: _error!, onRetry: _bootstrap);
    }

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        slivers: [
          _appBar(isRtl),
          SliverToBoxAdapter(child: _headerSteps()),
          SliverToBoxAdapter(
            child: AnimatedBuilder(
              animation: _a,
              builder:
                  (_, __) => Transform.translate(
                    offset: Offset(0, _slide.value),
                    child: FadeTransition(
                      opacity: _fade,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: _stepContent(),
                      ),
                    ),
                  ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
      bottomNavigationBar: _bottomBar(),
    );
  }

  SliverAppBar _appBar(bool isRtl) {
    return SliverAppBar(
      pinned: true,
      elevation: 0,
      backgroundColor: AppColors.primary,
      title: Text(
        tr('checkout.place_order'),
        style: kAppTextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.getPrimaryTextColor(context),
        ),
      ),
      leading: IconButton(
        icon: Icon(
          isRtl ? Icons.arrow_back_ios_new : Icons.arrow_forward_ios,
          color: AppColors.getPrimaryTextColor(context),
          size: 18,
        ),
        onPressed: () => Navigator.pop(context),
      ),
    );
  }

  Widget _headerSteps() {
    final steps = [
      tr('checkout.step_shipping'),
      tr('checkout.step_address'),
      tr('checkout.step_payment'),
      tr('checkout.step_review'),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: List.generate(steps.length, (i) {
          final active = i <= _step;
          return Expanded(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor:
                      active ? const Color(0xFFbba97b) : Colors.grey.shade300,
                  child:
                      active && i < _step
                          ? const Icon(
                            Icons.check,
                            color: Colors.white,
                            size: 18,
                          )
                          : Text(
                            '${i + 1}',
                            style: kAppTextStyle(
                              color: active ? Colors.white : Colors.black54,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                ),
                if (i < steps.length - 1)
                  Expanded(
                    child: Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color:
                          i < _step
                              ? const Color(0xFFbba97b)
                              : Colors.grey.shade300,
                    ),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _stepContent() {
    switch (_step) {
      case 0:
        return _ShippingStep(
          methods: _shipping,
          selected: _selectedShipping,
          onChanged: (m) => setState(() => _selectedShipping = m),
        );
      case 1:
        return _AddressStep(
          addresses: _addresses,
          selected: _selectedAddress,
          onChanged: (a) => setState(() => _selectedAddress = a),
        );
      case 2:
        return _PaymentStep(
          paymentMethod: _paymentMethod,
          paymentTypes: _payment,
          selectedPaymentType: _selectedPaymentType,
          selectedInstalment: _selectedInstalment,
          giftPackaging: _giftPackaging,
          onPaymentMethodChanged:
              (method, paymentType) => setState(() {
                _paymentMethod = method;
                _selectedPaymentType = paymentType;
                _selectedInstalment = null;
              }),
          onInstalmentChanged:
              (opt) => setState(() => _selectedInstalment = opt),
          onGiftPackagingChanged: (v) => setState(() => _giftPackaging = v),
        );
      case 3:
        return _SummaryStep(
          subtotal: _subtotal,
          tax: _tax,
          shipping: _shippingPrice,
          tamaraFee: _tamaraFee,
          total: _grandTotal + _shippingPrice + _tamaraFee,
          shippingMethod: _selectedShipping,
          address: _selectedAddress,
          paymentType: _selectedPaymentType,
          paymentMethod: _paymentMethod,
          giftPackaging: _giftPackaging,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _bottomBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            if (_step > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed: _placing ? null : _prev,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Color(0xFFbba97b)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    tr('common.previous'),
                    style: kAppTextStyle(
                      color: const Color(0xFFbba97b),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (_step > 0) const SizedBox(width: 12),
            Expanded(
              flex: _step == 0 ? 1 : 2,
              child: ElevatedButton(
                onPressed:
                    (_placing || !_canGoNext())
                        ? null
                        : _step == 3
                        ? () {
                          if (_paymentMethod == 'transfer') {
                            _placeOrderTransfer();
                          } else if (_paymentMethod == 'geidea') {
                            _placeOrderGeidea();
                          } else {
                            _placeOrderOnline();
                          }
                        }
                        : _next,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFbba97b),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child:
                    _placing
                        ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : Text(
                          _step == 3
                              ? tr('checkout.place_order')
                              : tr('common.next'),
                          style: kAppTextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ====================== Sub Widgets ======================

class _ShippingStep extends StatelessWidget {
  final List<ShippingMethod> methods;
  final ShippingMethod? selected;
  final ValueChanged<ShippingMethod> onChanged;
  const _ShippingStep({
    required this.methods,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('checkout.select_shipping_method'),
          style: kAppTextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        const SizedBox(height: 12),
        if (methods.isEmpty)
          _EmptyCard(
            icon: Icons.local_shipping_outlined,
            title: tr('common.unable_to_load'),
            subtitle: tr('checkout.select_shipping_first'),
          )
        else
          ...methods.map(
            (m) => _SelectCard(
              title: m.name,
              isPrice: true,
              subtitle: m.value.toStringAsFixed(2),
              icon: Icons.local_shipping_outlined,
              selected: selected?.id == m.id,
              onTap: () => onChanged(m),
            ),
          ),
        const SizedBox(height: 80),
      ],
    );
  }
}

class _AddressStep extends StatelessWidget {
  final List<Address> addresses;
  final Address? selected;
  final ValueChanged<Address> onChanged;
  const _AddressStep({
    required this.addresses,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('checkout.select_delivery_address'),
          style: kAppTextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        const SizedBox(height: 12),
        if (addresses.isEmpty)
          _EmptyCard(
            icon: Icons.location_off_outlined,
            title: tr('checkout.no_addresses_title'),
            subtitle: tr('checkout.no_addresses_desc'),
          )
        else
          ...addresses.map(
            (a) => _SelectCard(
              title: a.name,
              subtitle: a.address,
              icon: Icons.location_on_outlined,
              selected: selected?.id == a.id,
              onTap: () => onChanged(a),
            ),
          ),
        const SizedBox(height: 80),
      ],
    );
  }
}

class _PaymentStep extends StatelessWidget {
  final String paymentMethod;
  final List<PaymentType> paymentTypes;
  final PaymentType? selectedPaymentType;
  final InstalmentOption? selectedInstalment;
  final bool giftPackaging;
  final Function(String, PaymentType?) onPaymentMethodChanged;
  final ValueChanged<InstalmentOption> onInstalmentChanged;
  final ValueChanged<bool> onGiftPackagingChanged;

  const _PaymentStep({
    required this.paymentMethod,
    required this.paymentTypes,
    required this.selectedPaymentType,
    required this.selectedInstalment,
    required this.giftPackaging,
    required this.onPaymentMethodChanged,
    required this.onInstalmentChanged,
    required this.onGiftPackagingChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('checkout.payment_method_title'),
          style: kAppTextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        const SizedBox(height: 12),

        // Transfer (always available)
        _SelectCard.radio(
          title: tr('checkout.payment_transfer_title'),
          subtitle: tr('checkout.payment_transfer_subtitle'),
          icon: Icons.account_balance_outlined,
          value: 'transfer',
          groupValue: paymentMethod,
          onChanged: (value) => onPaymentMethodChanged(value, null),
        ),

        // Geidea (always available)
        _SelectCard.radio(
          title: 'geidea_title'.tr(),
          subtitle: tr('geidea_subtitle'),
          icon: Icons.credit_card_outlined,
          value: 'geidea',
          groupValue: paymentMethod,
          onChanged: (value) => onPaymentMethodChanged(value, null),
        ),

        // Dynamic payment methods from API with Tamara label
        ...paymentTypes.map((paymentType) {
          IconData icon = Icons.payment_outlined;
          String value = paymentType.name.toLowerCase();
          String title;
          String subtitle;

          if (paymentType.isPayNow) {
            icon = Icons.credit_card_outlined;
            title = tr(
              'checkout.pay_now_with_provider',
              namedArgs: {'provider': 'tamara'.tr()},
            );
            subtitle = tr('checkout.pay_now_subtitle');
          } else if (paymentType.isInstalments) {
            icon = Icons.credit_score_outlined;
            title = tr(
              'checkout.instalments_with_provider',
              namedArgs: {'provider': 'tamara'.tr()},
            );
            subtitle = tr('checkout.instalments_subtitle');
          } else {
            title = paymentType.displayName(context);
            subtitle =
                paymentType.description ??
                tr('checkout.payment_online_subtitle');
          }

          return _SelectCard.radio(
            title: title,
            subtitle: subtitle,
            icon: icon,
            value: value,
            groupValue: paymentMethod,
            onChanged: (value) => onPaymentMethodChanged(value, paymentType),
          );
        }),

        // Instalments picker
        if (selectedPaymentType?.isInstalments == true)
          _InstalmentsPicker(
            type: selectedPaymentType!,
            selected: selectedInstalment,
            onChanged: onInstalmentChanged,
          ),

        const SizedBox(height: 16),
        _GiftPackagingCard(
          value: giftPackaging,
          onChanged: onGiftPackagingChanged,
        ),

        const SizedBox(height: 80),
      ],
    );
  }
}

class _InstalmentsPicker extends StatelessWidget {
  final PaymentType type;
  final InstalmentOption? selected;
  final ValueChanged<InstalmentOption> onChanged;
  const _InstalmentsPicker({
    required this.type,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final options = type.supportedInstalments;
    if (options.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFbba97b).withValues(alpha: .06),
        border: Border.all(
          color: const Color(0xFFbba97b).withValues(alpha: .25),
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'checkout.select_instalments_for_provider',
              namedArgs: {'provider': 'tamara'.tr()},
            ),
            style: kAppTextStyle(
              color: const Color(0xFFbba97b),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                options
                    .map(
                      (o) => _Chip(
                        text: tr(
                          'checkout.instalments_months',
                          namedArgs: {'months': o.instalments.toString()},
                        ),
                        selected: selected == o,
                        onTap: () => onChanged(o),
                      ),
                    )
                    .toList(),
          ),
        ],
      ),
    );
  }
}

class _GiftPackagingCard extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _GiftPackagingCard({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(context),
      child: Row(
        children: [
          _iconBox(
            Icons.card_giftcard_outlined,
            color: value ? const Color(0xFF10B981) : Colors.grey,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('checkout.gift_wrapping'),
                  style: kAppTextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('checkout.gift_wrapping_desc'),
                  style: kAppTextStyle(
                    color: AppColors.getSecondaryTextColor(context),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: const Color(0xFF10B981),
            activeTrackColor: const Color(0xFF10B981).withValues(alpha: .3),
          ),
        ],
      ),
    );
  }
}

class _SummaryStep extends StatelessWidget {
  final double subtotal, tax, shipping, tamaraFee, total;
  final ShippingMethod? shippingMethod;
  final Address? address;
  final PaymentType? paymentType;
  final String paymentMethod;
  final bool giftPackaging;

  const _SummaryStep({
    required this.subtotal,
    required this.tax,
    required this.shipping,
    required this.tamaraFee,
    required this.total,
    required this.shippingMethod,
    required this.address,
    required this.paymentType,
    required this.paymentMethod,
    required this.giftPackaging,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon() {
      if (paymentMethod == 'transfer') {
        return Icons.account_balance_outlined;
      }
      if (paymentMethod == 'geidea') {
        return Icons.credit_card_outlined;
      }
      if (paymentType == null) {
        return Icons.payment_outlined;
      }
      if (paymentType!.isPayNow) {
        return Icons.credit_card_outlined;
      }
      if (paymentType!.isInstalments) {
        return Icons.credit_score_outlined;
      }
      return Icons.payment_outlined;
    }

    String name(BuildContext context) {
      if (paymentMethod == 'transfer') {
        return tr('checkout.payment_transfer_title');
      }
      if (paymentMethod == 'geidea') {
        return 'Geidea';
      }
      if (paymentType == null) {
        return paymentMethod;
      }
      if (paymentType!.isPayNow) {
        return tr(
          'checkout.pay_now_with_provider',
          namedArgs: {'provider': 'Tamara'},
        );
      } else if (paymentType!.isInstalments) {
        return tr(
          'checkout.instalments_with_provider',
          namedArgs: {'provider': 'Tamara'},
        );
      }
      return paymentType!.displayName(context);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('checkout.review_order'),
          style: kAppTextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        const SizedBox(height: 12),
        _InfoCard(
          title: tr('checkout.shipping_details'),
          icon: Icons.local_shipping_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shippingMethod?.name ?? tr('checkout.not_set'),
                style: kAppTextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Directionality(
                textDirection: Directionality.of(context),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      shipping.toStringAsFixed(2),
                      style: kAppTextStyle(
                        color: const Color(0xFF10B981),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    SvgPicture.asset(
                      'assets/svg/Saudi_Riyal_Symbol.svg',
                      width: 14,
                      height: 14,
                      colorFilter: const ColorFilter.mode(
                        Color(0xFF10B981),
                        BlendMode.srcIn,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _InfoCard(
          title: tr('checkout.delivery_address'),
          icon: Icons.location_on_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                address?.name ?? tr('checkout.not_set'),
                style: kAppTextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                address?.address ?? '',
                style: kAppTextStyle(
                  color: AppColors.getSecondaryTextColor(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _InfoCard(
          title: tr('checkout.payment_method'),
          icon: icon(),
          child: Text(
            name(context),
            style: kAppTextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        if (giftPackaging) ...[
          const SizedBox(height: 12),
          _InfoCard(
            title: tr('checkout.extra_services'),
            icon: Icons.card_giftcard_outlined,
            child: Text(
              tr('checkout.gift_wrapping'),
              style: kAppTextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _TotalCard(
          subtotal: subtotal,
          tax: tax,
          shipping: shipping,
          tamara: tamaraFee,
          total: total,
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}

class _SelectCard extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;
  final bool isPrice;
  final String? value, groupValue;
  final ValueChanged<String>? onChanged;

  const _SelectCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.isPrice = false,
  }) : value = null,
       groupValue = null,
       onChanged = null;

  const _SelectCard.radio({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.groupValue,
    required this.onChanged,
    this.isPrice = false,
  }) : selected = false,
       onTap = null;

  @override
  Widget build(BuildContext context) {
    final isRadio = value != null && groupValue != null && onChanged != null;
    final isSelected = isRadio ? value == groupValue : selected;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: _cardDeco(selected: isSelected, context),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isRadio ? () => onChanged!(value!) : onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _check(isSelected),
                const SizedBox(width: 12),
                _iconBox(
                  icon,
                  color: isSelected ? const Color(0xFFbba97b) : Colors.grey,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: kAppTextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Directionality(
                        textDirection: Directionality.of(context),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                subtitle,
                                style: kAppTextStyle(
                                  color: AppColors.getSecondaryTextColor(
                                    context,
                                  ),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            if (isPrice) ...[
                              const SizedBox(width: 4),
                              SvgPicture.asset(
                                'assets/svg/Saudi_Riyal_Symbol.svg',
                                width: 13,
                                height: 13,
                                colorFilter: ColorFilter.mode(
                                  AppColors.getSecondaryTextColor(context),
                                  BlendMode.srcIn,
                                ),
                              ),
                            ],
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
      ),
    );
  }

  Widget _check(bool isSelected) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFbba97b) : Colors.transparent,
        border: Border.all(
          color: isSelected ? const Color(0xFFbba97b) : Colors.grey.shade400,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child:
          isSelected
              ? const Icon(Icons.check, size: 16, color: Colors.white)
              : null,
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _InfoCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _cardDeco(context),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          _iconBox(icon, color: const Color(0xFFbba97b)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: kAppTextStyle(
                    fontSize: 12,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                const SizedBox(height: 6),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final double subtotal, tax, shipping, tamara, total;
  const _TotalCard({
    required this.subtotal,
    required this.tax,
    required this.shipping,
    required this.tamara,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xffa69150), Color(0xFFBBA97B)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFbba97b).withValues(alpha: .3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          _row(tr('checkout.subtotal'), subtotal, context, white: true),
          const SizedBox(height: 8),
          _row(tr('checkout.taxes'), tax, context, white: true),
          const SizedBox(height: 8),
          _row(tr('checkout.shipping'), shipping, context, white: true),
          if (tamara > 0) ...[
            const SizedBox(height: 8),
            _row(tr('checkout.tamara_fee'), tamara, context, white: true),
          ],
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: .35), height: 1),
          const SizedBox(height: 12),
          Directionality(
            textDirection: Directionality.of(context),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr('checkout.total'),
                  style: kAppTextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      total.toStringAsFixed(2),
                      style: kAppTextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                      ),
                    ),
                    const SizedBox(width: 4),
                    SvgPicture.asset(
                      'assets/svg/Saudi_Riyal_Symbol.svg',
                      width: 20,
                      height: 20,
                      colorFilter: const ColorFilter.mode(
                        Colors.white,
                        BlendMode.srcIn,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    String label,
    double value,
    BuildContext context, {
    bool white = false,
  }) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: kAppTextStyle(
              color:
                  white
                      ? Colors.white.withValues(alpha: .95)
                      : Colors.grey.shade700,
              fontWeight: FontWeight.w600,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value.toStringAsFixed(2),
                style: kAppTextStyle(
                  color: white ? Colors.white : const Color(0xFF1E293B),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              SvgPicture.asset(
                'assets/svg/Saudi_Riyal_Symbol.svg',
                width: 14,
                height: 14,
                colorFilter: ColorFilter.mode(
                  white ? Colors.white : const Color(0xFF1E293B),
                  BlendMode.srcIn,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFbba97b) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFbba97b)),
        ),
        child: Text(
          text,
          style: kAppTextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFFbba97b),
          ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDeco(context),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(
            title,
            style: kAppTextStyle(
              color: Colors.grey.shade700,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: kAppTextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDeco(BuildContext context, {bool selected = false}) =>
    BoxDecoration(
      color: AppColors.getCardBackgroundColor(context),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: selected ? const Color(0xFFbba97b) : Colors.grey.shade200,
        width: selected ? 2 : 1,
      ),
      boxShadow: [
        BoxShadow(
          color: (selected ? const Color(0xFFbba97b) : Colors.black).withValues(
            alpha: .06,
          ),
          blurRadius: selected ? 12 : 6,
          offset: const Offset(0, 3),
        ),
      ],
    );

Widget _iconBox(IconData icon, {Color color = Colors.grey}) => Container(
  padding: const EdgeInsets.all(10),
  decoration: BoxDecoration(
    color: color.withValues(alpha: .08),
    borderRadius: BorderRadius.circular(12),
  ),
  child: Icon(icon, color: color),
);

class _LoadingView extends StatelessWidget {
  const _LoadingView();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .1),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const CircularProgressIndicator(
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation(Color(0xFFbba97b)),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              tr('common.loading_data'),
              style: kAppTextStyle(
                color: AppColors.getPrimaryTextColor(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: const Color(0xFFef4444).withValues(alpha: .1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.error_outline,
                  size: 40,
                  color: Color(0xFFef4444),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr('common.unable_to_load'),
                textAlign: TextAlign.center,
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: kAppTextStyle(color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(
                  tr('common.retry'),
                  style: kAppTextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFbba97b),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PaymentWebViewScreen extends StatefulWidget {
  final String url;
  final String title;
  const PaymentWebViewScreen({
    super.key,
    required this.url,
    required this.title,
  });

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  bool _handleReturn(String url) {
    final base = Uri.parse(AppConfig.apiBaseUrl);
    final uri = Uri.tryParse(url);
    if (uri == null) return false;

    final sameHost = uri.host == base.host;
    final path = uri.path.toLowerCase();

    final success =
        path.contains('thank') ||
        path.contains('success') ||
        path.contains('thank-you') ||
        path.contains('complete');

    final cancelled =
        path.contains('cancel') ||
        path.contains('fail') ||
        path.contains('error') ||
        path.contains('decline');

    if (sameHost && (success || cancelled)) {
      Navigator.pop(context, success);
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.white)
          ..setNavigationDelegate(
            NavigationDelegate(
              onPageFinished: (_) => setState(() => _loading = false),
              onNavigationRequest: (req) {
                if (_handleReturn(req.url)) return NavigationDecision.prevent;
                return NavigationDecision.navigate;
              },
            ),
          )
          ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: kAppTextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: const Color(0xFFbba97b),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: () => Navigator.pop(context, null),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            Container(
              color: Colors.white,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation(Color(0xFFbba97b)),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'common.loading'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

extension FirstWhereOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? firstWhereOrNull(bool Function(T) test) {
    for (final element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}
