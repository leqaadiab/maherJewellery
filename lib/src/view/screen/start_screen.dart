import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/main_screen.dart';
import 'package:martfury/src/view/screen/sign_in_screen.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});
  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _kb;

  int _currentPage = 0;

  static const double _overscan = 1.18;
  static const double _parallaxXMax = 10;
  static const double _parallaxYMax = 6;
  static const Duration _kbDuration = Duration(seconds: 7);

  final List<Map<String, String>> _data = [
    {
      'title1': 'onboarding.title1_1'.tr(),
      'title2': 'onboarding.title2_1'.tr(),
      'image': 'assets/images/onBoarding1.jpeg',
    },
    {
      'title1': 'onboarding.title1_2'.tr(),
      'title2': 'onboarding.title2_2'.tr(),
      'image': 'assets/images/onBoarding2.jpg',
    },
    {
      'title1': 'onboarding.title1_3'.tr(),
      'title2': 'onboarding.title2_3'.tr(),
      'image': 'assets/images/onBoarding3.jpg',
    },
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _kb = AnimationController(vsync: this, duration: _kbDuration)
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _kb.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _goHome() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const MainScreen()),
    );
  }

  void _goSignIn() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const SignInScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _data.length,
            onPageChanged: (i) => setState(() => _currentPage = i),
            itemBuilder: (context, index) {
              return AnimatedBuilder(
                animation: Listenable.merge([_pageController, _kb]),
                builder: (context, _) {
                  double page = _currentPage.toDouble();
                  if (_pageController.hasClients &&
                      _pageController.page != null) {
                    page = _pageController.page!;
                  }
                  final delta = (page - index).clamp(-1.0, 1.0);

                  final scaleDrag = 1.03 + (1 - delta.abs()) * 0.03;
                  final opacity = (1 - delta.abs() * 0.20).clamp(0.0, 1.0);
                  final parallaxX = delta * _parallaxXMax;
                  final verticalDir = (index % 2 == 0) ? -1.0 : 1.0;
                  final parallaxY =
                      verticalDir * (1 - delta.abs()) * _parallaxYMax;

                  final active = (1 - delta.abs()).clamp(0.0, 1.0);
                  final t = _kb.value;
                  final kbScale = _lerp(1.00, 1.04, t) * (1.0 + active * 0.02);
                  final kbPanX = _lerp(-8, 8, t) * active;
                  final kbPanY = _lerp(-4, 4, t) * active;

                  final item = _data[index];
                  final size = MediaQuery.of(context).size;

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: Center(
                          child: Transform.translate(
                            offset: Offset(
                              parallaxX + kbPanX,
                              parallaxY + kbPanY,
                            ),
                            child: Transform.scale(
                              scale: scaleDrag * kbScale,
                              alignment: Alignment.center,
                              child: Opacity(
                                opacity: opacity,
                                child: OverflowBox(
                                  maxWidth: size.width * _overscan,
                                  maxHeight: size.height * _overscan,
                                  child: Image.asset(
                                    item['image']!,
                                    fit: BoxFit.cover,
                                    width: size.width * _overscan,
                                    height: size.height * _overscan,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.transparent, Colors.black87],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),

                      Positioned(
                        left: 24,
                        right: 24,
                        bottom: 180,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 380),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder:
                              (child, anim) => SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.25),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: FadeTransition(
                                  opacity: anim,
                                  child: child,
                                ),
                              ),
                          child: Column(
                            key: ValueKey('t$index'),
                            children: [
                              Text(
                                item['title1']!,
                                textAlign: TextAlign.center,
                                softWrap: true,
                                style: kAppTextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item['title2']!,
                                textAlign: TextAlign.center,
                                softWrap: true,
                                style: kAppTextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _data.length,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 8,
                        width: _currentPage == i ? 24 : 8,
                        decoration: BoxDecoration(
                          color:
                              _currentPage == i
                                  ? AppColors.primary
                                  : Colors.white54,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _goHome,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 6,
                        shadowColor: AppColors.primary.withValues(alpha: 0.35),
                      ),
                      child: Text(
                        "app.lets_get_started".tr(),
                        style: kAppTextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: _goSignIn,
                    child: Text.rich(
                      TextSpan(
                        text: "auth.already_have_account".tr(),
                        style: kAppTextStyle(color: Colors.white70),
                        children: [
                          TextSpan(
                            text: "auth.sign_in".tr(),
                            style: kAppTextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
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

  double _lerp(double a, double b, double t) => a + (b - a) * t;
}
