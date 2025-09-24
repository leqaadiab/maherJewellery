import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/io_client.dart';
import 'package:martfury/src/theme/app_colors.dart';

// Simple cache manager that ignores SSL certificates
class SimpleCacheManager extends CacheManager with ImageCacheManager {
  static const key = 'simple_cache';
  static final SimpleCacheManager _instance = SimpleCacheManager._();
  factory SimpleCacheManager() => _instance;

  SimpleCacheManager._()
    : super(
        Config(
          key,
          stalePeriod: const Duration(hours: 6),
          maxNrOfCacheObjects: 100,
          fileService: HttpFileService(
            httpClient: IOClient(
              HttpClient()
                ..connectionTimeout = const Duration(seconds: 10)
                ..userAgent = 'Flutter App'
                ..badCertificateCallback = (cert, host, port) => true,
            ), // Accept all certificates
          ),
        ),
      );
}

class AppNetworkImage extends StatelessWidget {
  final String url;
  final double? width;
  final int? cacheWidth;
  final int? cacheHeight;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;
  final Widget Function(BuildContext, String, Object)? errorBuilder;
  final Widget Function(BuildContext, String, DownloadProgress)?
  progressIndicatorBuilder;

  const AppNetworkImage(
    this.url, {
    super.key,
    this.width,
    this.cacheWidth,
    this.cacheHeight,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholder,
    this.errorWidget,
    this.errorBuilder,
    this.progressIndicatorBuilder,
  });

  @override
  Widget build(BuildContext context) {
    // Early return for invalid URLs
    if (url.isEmpty ||
        (!url.startsWith('http://') && !url.startsWith('https://'))) {
      return _buildContainer(
        color: const Color(0xFFE8E8E8),
        child:
            errorWidget ??
            const Icon(Icons.broken_image, size: 20, color: Colors.grey),
      );
    }

    return CachedNetworkImage(
      imageUrl: url,
      width: width,
      height: height,

      // Use our simple cache manager that ignores certificates
      cacheManager: SimpleCacheManager(),

      // Cache settings
      memCacheWidth: cacheWidth,
      memCacheHeight: cacheHeight,
      maxWidthDiskCache: 600,
      maxHeightDiskCache: 600,

      // Performance settings
      fit: fit,
      filterQuality: FilterQuality.low,
      fadeInDuration: const Duration(milliseconds: 200),
      fadeOutDuration: const Duration(milliseconds: 100),

      // Use ONLY progressIndicatorBuilder (not placeholder)
      progressIndicatorBuilder:
          progressIndicatorBuilder ??
          (context, url, progress) {
            // If custom placeholder provided, show it with progress
            if (placeholder != null) {
              return Stack(
                children: [
                  _buildContainer(
                    color: const Color(0xFFF0F0F0),
                    child: placeholder!,
                  ),
                  if (progress.progress != null && progress.progress! < 1.0)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: SizedBox(
                        height: 2,
                        child: LinearProgressIndicator(
                          value: progress.progress,
                          backgroundColor: Colors.grey.shade300,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }

            // Default progress indicator
            return _buildDefaultProgress(context, progress);
          },

      // Image builder
      imageBuilder: (context, imageProvider) {
        final image = Image(
          image: imageProvider,
          width: width,
          height: height,
          fit: fit,
          filterQuality: FilterQuality.low,
          gaplessPlayback: true,
        );

        return borderRadius != null
            ? ClipRRect(borderRadius: borderRadius!, child: image)
            : image;
      },

      // Error widget with debugging
      errorWidget: (context, url, error) {
        if (kDebugMode) {
          debugPrint('[AppNetworkImage] Error loading $url: $error');
        }

        if (errorBuilder != null) {
          return errorBuilder!(context, url, error);
        }

        return _buildContainer(
          color: const Color(0xFFE8E8E8),
          child:
              errorWidget ??
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.image_not_supported,
                    size: 20,
                    color: Colors.grey,
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(height: 4),
                    Text(
                      error.toString().length > 30
                          ? '${error.toString().substring(0, 30)}...'
                          : error.toString(),
                      style: const TextStyle(fontSize: 8, color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
        );
      },
    );
  }

  Widget _buildContainer({Color? color, required Widget child}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: borderRadius),
      alignment: Alignment.center,
      child: child,
    );
  }

  Widget _buildDefaultProgress(
    BuildContext context,
    DownloadProgress? progress,
  ) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.getSkeletonColor(context),
        borderRadius: borderRadius,
      ),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      ),
    );
  }
}
