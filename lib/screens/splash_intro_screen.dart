import 'dart:math' as math;
import 'package:flutter/material.dart';

/// UyduBul Pro için sinematik animasyonlu açılış introsu:
/// Dönen radar halkaları, yörüngede süzülen uydu, parlayan uygulama ikonu ve akıcı geçiş.
class SplashIntroScreen extends StatefulWidget {
  const SplashIntroScreen({super.key, required this.nextScreen});

  final Widget nextScreen;

  @override
  State<SplashIntroScreen> createState() => _SplashIntroScreenState();
}

class _SplashIntroScreenState extends State<SplashIntroScreen>
    with TickerProviderStateMixin {
  late final AnimationController _orbitCtrl;
  late final AnimationController _entranceCtrl;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;

  @override
  void initState() {
    super.initState();

    _orbitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();

    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _logoScale = Tween<double>(begin: 0.62, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
      ),
    );

    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
      ),
    );

    _textFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.38, 0.90, curve: Curves.easeOut),
      ),
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.28),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.38, 0.92, curve: Curves.easeOutCubic),
      ),
    );

    _entranceCtrl.forward();

    Future.delayed(const Duration(milliseconds: 2450), _goNext);
  }

  void _goNext() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 520),
        pageBuilder: (_, __, ___) => widget.nextScreen,
        transitionsBuilder: (_, anim, __, child) {
          return FadeTransition(opacity: anim, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _orbitCtrl.dispose();
    _entranceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: _goNext,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.18),
              radius: 1.15,
              colors: [
                Color(0xFF0E2A5C),
                Color(0xFF07142B),
                Color(0xFF030712),
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Dönen radar halkaları & yörüngede uydu
              AnimatedBuilder(
                animation: _orbitCtrl,
                builder: (_, __) => CustomPaint(
                  painter: _OrbitalRadarPainter(progress: _orbitCtrl.value),
                ),
              ),

              // Merkez logo + başlık
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FadeTransition(
                      opacity: _logoFade,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: Container(
                          width: 132,
                          height: 132,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.cyanAccent.withOpacity(0.42),
                                blurRadius: 34,
                                spreadRadius: 4,
                              ),
                              BoxShadow(
                                color: Colors.amberAccent.withOpacity(0.22),
                                blurRadius: 52,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(30),
                            child: Image.asset(
                              'assets/icon/app_icon.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: const Color(0xFF0F2952),
                                child: const Icon(
                                  Icons.satellite_alt,
                                  color: Colors.cyanAccent,
                                  size: 64,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    FadeTransition(
                      opacity: _textFade,
                      child: SlideTransition(
                        position: _textSlide,
                        child: Column(
                          children: [
                            ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                colors: [Colors.white, Color(0xFF67E8F9), Color(0xFFFDE047)],
                              ).createShader(bounds),
                              child: const Text(
                                'UYDUBUL PRO',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 3.2,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'AR Uydu Bulucu  •  Profesyonel Usta Asistanı',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13.5,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 36),
                            SizedBox(
                              width: 140,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: const LinearProgressIndicator(
                                  minHeight: 3.5,
                                  backgroundColor: Colors.white12,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.cyanAccent),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Alt imza
              const Positioned(
                bottom: 28,
                left: 0,
                right: 0,
                child: Text(
                  'Türksat 42°E • Hotbird • Astra • Eutelsat',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 11.5,
                    letterSpacing: 1.1,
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

class _OrbitalRadarPainter extends CustomPainter {
  _OrbitalRadarPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.43);

    // Genişleyen 3 radar dalgası
    for (int i = 0; i < 3; i++) {
      final p = (progress + i / 3.0) % 1.0;
      final radius = 72.0 + p * 175.0;
      final alpha = (1.0 - p) * 0.28;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.cyanAccent.withOpacity(alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Sabit ince yörünge halkası
    const orbitR = 138.0;
    canvas.drawCircle(
      center,
      orbitR,
      Paint()
        ..color = Colors.white.withOpacity(0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Yörüngede dönen altın uydu noktası
    final angle = progress * math.pi * 2.0 - math.pi * 0.5;
    final satPos = Offset(
      center.dx + math.cos(angle) * orbitR,
      center.dy + math.sin(angle) * orbitR,
    );
    canvas.drawCircle(
      satPos,
      11,
      Paint()..color = Colors.amberAccent.withOpacity(0.28),
    );
    canvas.drawCircle(
      satPos,
      4.5,
      Paint()..color = Colors.amberAccent,
    );

    // Arka plan yıldızları
    final starPaint = Paint()..color = Colors.white.withOpacity(0.35);
    const stars = [
      Offset(0.12, 0.14),
      Offset(0.84, 0.18),
      Offset(0.22, 0.30),
      Offset(0.76, 0.33),
      Offset(0.15, 0.72),
      Offset(0.88, 0.68),
      Offset(0.32, 0.84),
      Offset(0.68, 0.80),
    ];
    for (int i = 0; i < stars.length; i++) {
      final twinkle = 0.4 + 0.6 * math.sin((progress * math.pi * 2) + i);
      starPaint.color = Colors.white.withOpacity(0.18 + 0.25 * twinkle);
      canvas.drawCircle(
        Offset(size.width * stars[i].dx, size.height * stars[i].dy),
        i.isEven ? 1.8 : 1.2,
        starPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitalRadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
