import 'package:flutter/material.dart';
import 'package:publishare/core/theme/app_theme.dart';

/// Shows the logo briefly on load, then fades out to reveal [child].
///
/// It sits on top of the app rather than being a page you navigate away
/// from, so whatever page the URL points to (e.g. after a browser refresh)
/// is already loaded underneath.
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  bool _fading = false;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    // How long the logo stays before fading out.
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _fading = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (!_gone)
          AnimatedOpacity(
            opacity: _fading ? 0 : 1,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOut,
            onEnd: () => setState(() => _gone = true),
            child: _SplashView(controller: _controller),
          ),
      ],
    );
  }
}

class _SplashView extends StatelessWidget {
  final AnimationController controller;
  const _SplashView({required this.controller});

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    return Material(
      child: Container(
        // Soft brand-tinted glow behind the logo.
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 0.9,
            colors: [
              dark ? const Color(0xFF1A1F48) : const Color(0xFFE9EBFF),
              AppColors.background,
            ],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: CurvedAnimation(parent: controller, curve: Curves.easeIn),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1).animate(
                CurvedAnimation(parent: controller, curve: Curves.easeOutBack),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // In dark mode the logo sits on a white tile, since its
                  // transparent areas have stray pixels that show on dark.
                  Container(
                    padding: EdgeInsets.all(dark ? 22 : 0),
                    decoration: dark
                        ? BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(40),
                            boxShadow: AppShadows.glow(AppColors.primary),
                          )
                        : null,
                    child: Image.asset(
                      'assets/publishare_logo.png',
                      width: dark ? 110 : 140,
                      height: dark ? 110 : 140,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const SizedBox(
                    width: 120,
                    child: LinearProgressIndicator(minHeight: 3),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
