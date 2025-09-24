import 'package:easy_localization/easy_localization.dart'
    hide StringTranslateExtension;
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:martfury/src/theme/app_colors.dart';

import '../../theme/app_fonts.dart';
import '../../utils/app_network_image.dart';

class ProductCard extends StatelessWidget {
  final String imageUrl;
  final String title;
  final double price;
  final double? originalPrice; // Make originalPrice optional
  final int? reviewsCount;
  final double? rating;
  final String? seller;
  final VoidCallback? onTap;
  final String? priceFormatted;
  final String? originalPriceFormatted;

  const ProductCard({
    Key? key,
    required this.imageUrl,
    required this.title,
    required this.price,
    this.originalPrice, // Now optional
    this.reviewsCount,
    this.rating,
    this.seller,
    this.onTap,
    this.priceFormatted,
    this.originalPriceFormatted,
  }) : super(key: key);

  // Helper method to format price
  String _formatPrice(double price) {
    return '\$${price.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    // Use formatted prices if provided, otherwise format the numeric prices
    final String displayPrice = priceFormatted ?? _formatPrice(price);
    final bool hasOriginalPrice = originalPrice != null && originalPrice! > 0;
    final bool hasDiscount = hasOriginalPrice && price != originalPrice;
    final String displayOriginalPrice =
        originalPriceFormatted ??
        (hasOriginalPrice ? _formatPrice(originalPrice!) : '');

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.getCardBackgroundColor(context),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Fixed aspect ratio image container
            AspectRatio(
              aspectRatio: 1.0, // Square aspect ratio
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(8),
                  topRight: Radius.circular(8),
                ),
                child: AppNetworkImage(
                  imageUrl,
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: double.infinity,
                      height: double.infinity,
                      color: AppColors.getSurfaceColor(context),
                      child: Icon(
                        Icons.image_not_supported,
                        color: AppColors.getHintTextColor(context),
                      ),
                    );
                  },
                ),
              ),
            ),
            // Content area with intrinsic sizing
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Title with fixed height for 2 lines
                  SizedBox(
                    height: 12.7 * 1.2 * 2, // fontSize * lineHeight * maxLines
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: kAppTextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.getPrimaryTextColor(context),
                        height: 1.2,
                      ),
                    ),
                  ),
                  // Price section
                  Directionality(
                    textDirection: Directionality.of(context),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Main Price with Riyal Symbol
                        Row(
                          children: [
                            Text(
                              displayPrice,
                              style: kAppTextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.priceColor,
                              ),
                            ),
                            const SizedBox(width: 4),
                            SvgPicture.asset(
                              'assets/svg/Saudi_Riyal_Symbol.svg',
                              width: 16,
                              height: 16,
                              colorFilter: const ColorFilter.mode(
                                AppColors.priceColor,
                                BlendMode.srcIn,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 1),

                        // Show original price only if there's a valid original price and discount
                        if (hasDiscount) ...[
                          Row(
                            children: [
                              Text(
                                displayOriginalPrice,
                                style: kAppTextStyle(
                                  fontSize: 16,
                                  decoration: TextDecoration.lineThrough,
                                  color: AppColors.originalPriceColor,
                                ),
                              ),
                              const SizedBox(width: 4),
                              SvgPicture.asset(
                                'assets/svg/Saudi_Riyal_Symbol.svg',
                                width: 16,
                                height: 16,
                                colorFilter: const ColorFilter.mode(
                                  AppColors.originalPriceColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ],
                          ),
                        ], // Empty space when no sale price
                      ],
                    ),
                  ),
                  // Rating and seller info
                  if (rating != null ||
                      (seller != null && seller!.isNotEmpty)) ...[
                    const SizedBox(height: 4),
                    if (rating != null) ...[
                      Row(
                        children: [
                          const Icon(
                            Icons.star,
                            size: 14,
                            color: Color(0xFFFBBF24),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            rating?.toStringAsFixed(1) ?? '',
                            style: kAppTextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.getPrimaryTextColor(context),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              '(${reviewsCount ?? 0})',
                              style: kAppTextStyle(
                                fontSize: 11,
                                color: AppColors.getSecondaryTextColor(context),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (seller != null &&
                        seller!.isNotEmpty &&
                        rating == null) ...[
                      Text(
                        context.tr(
                          'product.by_seller',
                          namedArgs: {'seller': seller!},
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kAppTextStyle(
                          fontSize: 11,
                          color: AppColors.getSecondaryTextColor(context),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
