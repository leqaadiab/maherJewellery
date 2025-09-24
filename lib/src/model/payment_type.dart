import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class MoneyLimit {
  final double amount;
  final String currency;
  MoneyLimit({required this.amount, required this.currency});
  factory MoneyLimit.fromJson(Map<String, dynamic> j) => MoneyLimit(
    amount: ((j['amount'] ?? 0) as num).toDouble(),
    currency: (j['currency'] ?? '').toString(),
  );
}

class CustomerFee {
  final double percentageFee;
  final double fixedFee;
  final double maxCapping;
  final double applyAboveAmount;
  CustomerFee({
    required this.percentageFee,
    required this.fixedFee,
    required this.maxCapping,
    required this.applyAboveAmount,
  });
  factory CustomerFee.fromJson(Map<String, dynamic> j) => CustomerFee(
    percentageFee: ((j['percentage_fee'] ?? 0) as num).toDouble(),
    fixedFee: ((j['fixed_fee'] ?? 0) as num).toDouble(),
    maxCapping: ((j['max_capping'] ?? 0) as num).toDouble(),
    applyAboveAmount: ((j['apply_above_amount'] ?? 0) as num).toDouble(),
  );
}

class InstalmentOption {
  final int instalments;
  final MoneyLimit minLimit;
  final MoneyLimit maxLimit;
  final CustomerFee customerFee;
  InstalmentOption({
    required this.instalments,
    required this.minLimit,
    required this.maxLimit,
    required this.customerFee,
  });
  factory InstalmentOption.fromJson(Map<String, dynamic> j) => InstalmentOption(
    instalments: (j['instalments'] as num).toInt(),
    minLimit: MoneyLimit.fromJson(j['minLimit'] ?? const {}),
    maxLimit: MoneyLimit.fromJson(j['maxLimit'] ?? const {}),
    customerFee: CustomerFee.fromJson(j['customer_fee'] ?? const {}),
  );
}

class PaymentType {
  final String name;
  final String description;
  final String? descriptionAr;
  final MoneyLimit minLimit;
  final MoneyLimit maxLimit;
  final CustomerFee customerFee;
  final List<InstalmentOption> supportedInstalments;

  bool get isPayNow => name == 'PAY_NOW';
  bool get isInstalments => name == 'PAY_BY_INSTALMENTS';

  String displayName(BuildContext context) {
    if (context.locale.languageCode == 'ar' &&
        descriptionAr != null &&
        descriptionAr!.isNotEmpty) {
      return descriptionAr!;
    }

    return name
        .replaceAll('_', ' ')
        .toLowerCase()
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  PaymentType({
    required this.name,
    required this.description,
    required this.descriptionAr,
    required this.minLimit,
    required this.maxLimit,
    required this.customerFee,
    required this.supportedInstalments,
  });

  factory PaymentType.fromJson(Map<String, dynamic> j) {
    final inst =
        (j['supportedInstalments'] is List)
            ? (j['supportedInstalments'] as List)
                .map(
                  (e) => InstalmentOption.fromJson(e as Map<String, dynamic>),
                )
                .toList()
            : <InstalmentOption>[];
    return PaymentType(
      name: (j['name'] ?? '').toString(),
      description: (j['description'] ?? '').toString(),
      descriptionAr: j['descriptionAr']?.toString(),
      minLimit: MoneyLimit.fromJson(j['minLimit'] ?? const {}),
      maxLimit: MoneyLimit.fromJson(j['maxLimit'] ?? const {}),
      customerFee: CustomerFee.fromJson(j['customer_fee'] ?? const {}),
      supportedInstalments: inst,
    );
  }
}
