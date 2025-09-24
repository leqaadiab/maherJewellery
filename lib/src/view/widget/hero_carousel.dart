import 'dart:async';

import 'package:flutter/material.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:video_player/video_player.dart';

import '../../utils/app_network_image.dart';

enum SlideType { image, video }

class HeroSlide {
  final String source; // asset path or network url
  final SlideType type; // image | video
  final String? title;
  final String? subtitle;
  final VoidCallback? onTap;

  const HeroSlide.image(this.source, {this.title, this.subtitle, this.onTap})
    : type = SlideType.image;

  const HeroSlide.video(this.source, {this.title, this.subtitle, this.onTap})
    : type = SlideType.video;
}

class HeroCarousel extends StatefulWidget {
  final List<HeroSlide> slides;

  /// Inner height (the widget adds external padding around itself)
  final double height;

  final Color overlayFrom;
  final Color overlayTo;
  final Color accent;
  final EdgeInsets contentPadding;
  final double borderRadius;

  /// Page auto-play
  final bool autoPlay;
  final Duration autoPlayInterval;
  final bool pauseOnTouch;

  /// If true, when a video slide is active we won't auto-advance pages.
  final bool pausePageAutoPlayOnVideo;

  const HeroCarousel({
    super.key,
    required this.slides,
    this.height = 240,
    this.overlayFrom = Colors.transparent,
    this.overlayTo = const Color(0xCC000000),
    this.accent = AppColors.primary,
    this.contentPadding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
    this.borderRadius = 16,
    this.autoPlay = true,
    this.autoPlayInterval = const Duration(seconds: 3),
    this.pauseOnTouch = true,
    this.pausePageAutoPlayOnVideo = true,
  });

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel>
    with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  late final AnimationController _kb; // Ken Burns
  Timer? _autoTimer;
  bool _userTouching = false;
  int _index = 0;

  static const double _overscan = 1.14; // a bit larger than the box
  static const double _parallaxXMax = 10; // px
  static const double _parallaxYMax = 6; // px

  @override
  void initState() {
    super.initState();
    _kb = AnimationController(vsync: this, duration: const Duration(seconds: 7))
      ..repeat(reverse: true);

    if (widget.autoPlay) _maybeStartAuto();
  }

  @override
  void didUpdateWidget(covariant HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoPlay != oldWidget.autoPlay ||
        widget.autoPlayInterval != oldWidget.autoPlayInterval ||
        widget.pausePageAutoPlayOnVideo != oldWidget.pausePageAutoPlayOnVideo) {
      _stopAuto();
      if (widget.autoPlay) _maybeStartAuto();
    }
  }

  @override
  void dispose() {
    _stopAuto();
    _kb.dispose();
    _pageController.dispose();
    super.dispose();
  }

  bool get _activeSlideIsVideo =>
      _index >= 0 &&
      _index < widget.slides.length &&
      widget.slides[_index].type == SlideType.video;

  void _maybeStartAuto() {
    if (widget.slides.isEmpty) return;
    _autoTimer?.cancel();
    _autoTimer = Timer.periodic(widget.autoPlayInterval, (_) {
      if (_userTouching || !_pageController.hasClients) return;
      if (widget.pausePageAutoPlayOnVideo && _activeSlideIsVideo) {
        return; // stay on video
      }
      _goToNextPage();
    });
  }

  void _stopAuto() {
    _autoTimer?.cancel();
    _autoTimer = null;
  }

  // NEW: go to next page helper
  void _goToNextPage() {
    if (!_pageController.hasClients || widget.slides.isEmpty) return;
    final next = (_index + 1) % widget.slides.length;
    _pageController.animateToPage(
      next,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    final core = SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: Stack(
          children: [
            Listener(
              onPointerDown:
                  widget.pauseOnTouch ? (_) => _userTouching = true : null,
              onPointerUp:
                  widget.pauseOnTouch ? (_) => _userTouching = false : null,
              child: PageView.builder(
                controller: _pageController,
                itemCount: widget.slides.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                },
                itemBuilder: (context, index) {
                  final slide = widget.slides[index];

                  return GestureDetector(
                    onTap: slide.onTap,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_pageController, _kb]),
                      builder: (context, _) {
                        // page delta
                        double page = _index.toDouble();
                        if (_pageController.hasClients &&
                            _pageController.page != null) {
                          page = _pageController.page!;
                        }
                        final delta = (page - index).clamp(-1.0, 1.0);

                        // drag effects
                        final opacity = (1 - delta.abs() * 0.25).clamp(
                          0.0,
                          1.0,
                        );
                        final scaleDrag =
                            1.02 + (1 - delta.abs()) * 0.03; // 1.02→1.05
                        final parallaxX = delta * _parallaxXMax;
                        final verticalDir = (index.isEven ? -1.0 : 1.0);
                        final parallaxY =
                            verticalDir * (1 - delta.abs()) * _parallaxYMax;

                        // ken burns (stronger when active)
                        final active = (1 - delta.abs()).clamp(0.0, 1.0);
                        final t = _kb.value; // 0..1
                        final kbScale =
                            _lerp(1.00, 1.04, t) * (1.0 + active * 0.02);
                        final kbPanX = _lerp(-8, 8, t) * active;
                        final kbPanY = _lerp(-4, 4, t) * active;

                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            // media (image/video) with the same transforms
                            ClipRect(
                              child: Transform.translate(
                                offset: Offset(
                                  parallaxX + kbPanX,
                                  parallaxY + kbPanY,
                                ),
                                child: Transform.scale(
                                  scale: scaleDrag * kbScale,
                                  child: Opacity(
                                    opacity: opacity,
                                    child: OverflowBox(
                                      maxWidth: size.width * _overscan,
                                      maxHeight: widget.height * _overscan,
                                      child: _SlideMedia(
                                        slide: slide,
                                        width: size.width * _overscan,
                                        height: widget.height * _overscan,
                                        isActive: _index == index,
                                        // NEW: when video ends, advance to next page
                                        onEnded: _goToNextPage,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // gradient overlay
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    widget.overlayFrom,
                                    widget.overlayTo,
                                  ],
                                ),
                              ),
                            ),

                            // texts
                            // Positioned.fill(
                            //   child: Padding(
                            //     padding: widget.contentPadding,
                            //     child: Column(
                            //       mainAxisAlignment: MainAxisAlignment.end,
                            //       crossAxisAlignment: CrossAxisAlignment.start,
                            //       children: [
                            //         if (slide.title != null &&
                            //             slide.title!.isNotEmpty)
                            //           Text(
                            //             slide.title!,
                            //             style: const TextStyle(
                            //               fontSize: 20,
                            //               fontWeight: FontWeight.w700,
                            //               color: Colors.white,
                            //             ),
                            //           ),
                            //         if (slide.subtitle != null &&
                            //             slide.subtitle!.isNotEmpty) ...[
                            //           const SizedBox(height: 4),
                            //           Text(
                            //             slide.subtitle!,
                            //             style: TextStyle(
                            //               fontSize: 14,
                            //               fontWeight: FontWeight.w600,
                            //               color: widget.accent,
                            //             ),
                            //           ),
                            //         ],
                            //       ],
                            //     ),
                            //   ),
                            // ),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),

            // dots
            Positioned(
              left: 0,
              right: 0,
              bottom: 10,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  widget.slides.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: _index == i ? 20 : 6,
                    decoration: BoxDecoration(
                      color: _index == i ? widget.accent : Colors.white54,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // outer padding so rounded corners look great
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: core,
    );
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;
}

/// Renders either image or video and manages video lifecycle.
class _SlideMedia extends StatefulWidget {
  final HeroSlide slide;
  final double width;
  final double height;
  final bool isActive;
  final VoidCallback? onEnded; // NEW

  const _SlideMedia({
    required this.slide,
    required this.width,
    required this.height,
    required this.isActive,
    this.onEnded, // NEW
  });

  @override
  State<_SlideMedia> createState() => _SlideMediaState();
}

class _SlideMediaState extends State<_SlideMedia>
    with AutomaticKeepAliveClientMixin {
  VideoPlayerController? _vc;
  bool _initialized = false;

  bool get _isNetwork => widget.slide.source.startsWith('http');

  @override
  void initState() {
    super.initState();
    if (widget.slide.type == SlideType.video) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    try {
      _vc =
          _isNetwork
              ? VideoPlayerController.networkUrl(Uri.parse(widget.slide.source))
              : VideoPlayerController.asset(widget.slide.source);

      await _vc!.setLooping(false); // NEW: no repeat
      await _vc!.setVolume(0); // muted
      await _vc!.initialize();

      // NEW: listen for end -> only trigger if this slide is active
      _vc!.addListener(() {
        final v = _vc!;
        if (!mounted) return;
        if (v.value.isInitialized &&
            !v.value.isPlaying &&
            v.value.position >= v.value.duration &&
            widget.isActive) {
          widget.onEnded?.call();
        }
      });

      if (mounted) {
        setState(() => _initialized = true);
        if (widget.isActive) {
          _vc!.seekTo(Duration.zero);
          _vc!.play();
        }
      }
    } catch (_) {
      // ignore init errors gracefully
    }
  }

  @override
  void didUpdateWidget(covariant _SlideMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.slide.type == SlideType.video && _vc != null && _initialized) {
      // اشتغل بس لما السلايد يبقى Active بعد ما كان غير نشط
      if (widget.isActive && !oldWidget.isActive) {
        _vc!.seekTo(Duration.zero);
        _vc!.play();
      }
      // وقف/صفّر لما يخرج من الفيو
      else if (!widget.isActive && oldWidget.isActive) {
        _vc!.pause();
        _vc!.seekTo(Duration.zero);
      }
    }
  }

  @override
  void dispose() {
    _vc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (widget.slide.type == SlideType.image) {
      if (_isNetwork) {
        return AppNetworkImage(
          widget.slide.source,
          width: widget.width,
          height: widget.height,
          fit: BoxFit.cover,
        );
      }
      return Image.asset(
        widget.slide.source,
        width: widget.width,
        height: widget.height,
        fit: BoxFit.cover,
      );
    }

    // video
    if (!_initialized || _vc == null) {
      // graceful placeholder
      return const ColoredBox(color: AppColors.primary);
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: _vc!.value.size.width,
        height: _vc!.value.size.height,
        child: VideoPlayer(_vc!),
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}
