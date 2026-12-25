import 'dart:math' as math;

class SunPosition {
  const SunPosition({
    required this.azimuthDeg,
    required this.elevationDeg,
  });

  final double azimuthDeg;
  final double elevationDeg;

  bool get isUp => elevationDeg > 1.0;
}

/// Gerçek astronomik güneş konumu hesaplayıcı (NOAA / USNO güneş algoritması).
/// Verilen GPS konumu ve anlık UTC zamanına göre Güneş'in gökyüzündeki gerçek Azimuth ve Elevation açılarını verir.
/// Metal çatı ve çanak yanında sapan manyetik pusulayı ±0.5° hassasiyetle sıfırlamak için kullanılır.
class SunMath {
  static const double _deg2Rad = math.pi / 180.0;
  static const double _rad2Deg = 180.0 / math.pi;

  static SunPosition calculateSunPosition({
    required double latDeg,
    required double lonDeg,
    DateTime? utcTime,
  }) {
    final now = (utcTime ?? DateTime.now()).toUtc();

    // Julian Day hesabı
    final jd = now.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
    final n = jd - 2451545.0; // J2000.0'dan beri geçen gün sayısı

    // Ortalama boylam ve anomali (derece)
    final l = (280.460 + 0.9856474 * n) % 360.0;
    final g = ((357.528 + 0.9856003 * n) % 360.0) * _deg2Rad;

    // Ekliptik boylam
    final lambda = (l + 1.915 * math.sin(g) + 0.020 * math.sin(2 * g)) * _deg2Rad;

    // Eksen eğikliği (obliquity)
    final epsilon = (23.439 - 0.0000004 * n) * _deg2Rad;

    // Sağ açıklık (RA) ve Deklinasyon (Dec)
    final sinDec = math.sin(epsilon) * math.sin(lambda);
    final dec = math.asin(sinDec.clamp(-1.0, 1.0));
    final ra = math.atan2(math.cos(epsilon) * math.sin(lambda), math.cos(lambda));

    // Greenwich Ortalama Yıldız Zamanı (GMST, derece)
    final gmst = (280.46061837 + 360.98564736629 * n) % 360.0;
    final lmst = (gmst + lonDeg) * _deg2Rad;

    // Saat açısı (Hour Angle)
    final ha = lmst - ra;
    final lat = latDeg * _deg2Rad;

    // Yükseklik (Elevation)
    final sinEl = math.sin(lat) * math.sin(dec) + math.cos(lat) * math.cos(dec) * math.cos(ha);
    final elRad = math.asin(sinEl.clamp(-1.0, 1.0));

    // Azimuth (Kuzey = 0°, Doğu = 90°, Güney = 180°, Batı = 270°)
    final azRad = math.atan2(
      -math.sin(ha),
      math.tan(dec) * math.cos(lat) - math.sin(lat) * math.cos(ha),
    );
    var azDeg = (azRad * _rad2Deg) % 360.0;
    if (azDeg < 0) azDeg += 360.0;

    return SunPosition(
      azimuthDeg: azDeg,
      elevationDeg: elRad * _rad2Deg,
    );
  }
}
