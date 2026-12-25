import 'package:flutter/material.dart';
import '../services/app_settings.dart';

/// Sade, şık, çerçevesiz açılış introsu.
/// Büyük şeffaf PNG uydu logosu ve global marka adı "SATALIGN PRO" akıcı animasyonla belirir.
class SplashIntroScreen extends StatefulWidget {
  const SplashIntroScreen({super.key, required this.nextScreen});

  final Widget nextScreen;

  @override
  State<SplashIntroScreen> createState() => _SplashIntroScreenState();
}

class _SplashIntroScreenState extends State<SplashIntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );

    _fade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
    );

    _scale = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: Curves.easeOutCubic,
      ),
    );

    _ctrl.forward();
    Future.delayed(const Duration(milliseconds: 1850), _goNext);
  }

  void _goNext() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 480),
        pageBuilder: (_, __, ___) => widget.nextScreen,
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF040915),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goNext,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 0.95,
              colors: [
                Color(0xFF0D2246),
                Color(0xFF060E1F),
                Color(0xFF030711),
              ],
            ),
          ),
          child: Center(
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      key: const Key('intro_satellite_logo'),
                      width: 235,
                      height: 235,
                      child: Image.asset(
                        'assets/icon/intro_satellite.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.satellite_alt,
                          color: appSettings.currentThemePreset.seedColor,
                          size: 110,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'SATALIGN PRO',
                      key: const Key('intro_brand_title'),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 5.5,
                        shadows: [
                          Shadow(
                            color: appSettings.currentThemePreset.seedColor
                                .withOpacity(0.55),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'by DARG Studio',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.55),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 2.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
