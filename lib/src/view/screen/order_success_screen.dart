// lib/src/view/screen/order_success_screen.dart
import 'package:flutter/material.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';

class OrderSuccessScreen extends StatelessWidget {
  final String orderId;
  final double total;
  final String paymentMethod;

  const OrderSuccessScreen({
    super.key,
    required this.orderId,
    required this.total,
    required this.paymentMethod,
  });

  String get _money => 'ر.س ${total.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        title: Text(
          'تم استلام طلبك',
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.getBorderColor(context)),
            ),
            child: Column(
              children: [
                const Icon(Icons.check_circle, size: 64, color: Colors.green),
                const SizedBox(height: 12),
                Text(
                  'شكراً لك، تم استلام طلبك.',
                  style: kAppTextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                _kv('رقم الطلب', orderId),
                _kv('الإجمالي', _money),
                _kv('طريقة الدفع', _methodName(paymentMethod)),
              ],
            ),
          ),

          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      () => Navigator.of(context).popUntil((r) => r.isFirst),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.getBorderColor(context)),
                  ),
                  child: Text('متابعة التسوق', style: kAppTextStyle()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed:
                      () => Navigator.of(context).popUntil((r) => r.isFirst),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                  child: Text(
                    'العودة للرئيسية',
                    style: kAppTextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: kAppTextStyle(color: Colors.grey[600])),
          Text(v, style: kAppTextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  String _methodName(String m) {
    switch (m) {
      case 'transfer':
        return 'حوالة مصرفية';
      case 'online':
        return 'دفع أونلاين';
      case 'instalments':
        return 'تقسيط';
      default:
        return m;
    }
  }
}
