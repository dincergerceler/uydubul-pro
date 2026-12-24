import 'dart:math' as math;

/// Bir uydu için kullanıcının GPS konumundan hesaplanan gerçek çanak ayar açıları.
class SatelliteLookAngles {
  const SatelliteLookAngles({
    required this.azimuthDeg,
    required this.elevationDeg,
    required this.lnbSkewDeg,
    required this.distanceKm,
  });

  /// Gerçek Kuzey'den saat yönünde pusula yönü (0° - 360°).
  final double azimuthDeg;

  /// Ufuk çizgisinden yukarı yükseklik açısı (-90° .. +90°). > 5° ise uydu görünürdür.
  final double elevationDeg;

  /// Çanağın önünde durup LNB'ye bakarken LNB dönme açısı (derece).
  /// Negatif: saat yönünün tersine, Pozitif: saat yönünde.
  final double lnbSkewDeg;

  /// Uyduya olan eğik mesafe (km).
  final double distanceKm;

  bool get isVisible => elevationDeg > 5.0;

  String get skewInstruction {
    final absDeg = lnbSkewDeg.abs().toStringAsFixed(1);
    if (lnbSkewDeg.abs() < 0.5) {
      return 'LNB dik (0°)';
    }
    return lnbSkewDeg < 0
        ? 'Saat yönünün tersine $absDeg°'
        : 'Saat yönünde $absDeg°';
  }
}

/// Gerçek Jeosenkron (GEO) Uydu Yörünge Matematik Motoru.
/// Dünya yarıçapı (6378.137 km) ve Jeosenkron yörünge yarıçapı (42164.17 km) kullanılır.
class SatelliteMath {
  static const double _earthRadiusKm = 6378.137;
  static const double _geoOrbitRadiusKm = 42164.17;
  static const double _degToRad = math.pi / 180.0;
  static const double _radToDeg = 180.0 / math.pi;

  /// Verilen kullanıcı enlem/boylamı ve uydu boylamı için Azimuth, Elevation, LNB Skew ve Mesafe hesaplar.
  static SatelliteLookAngles calculateLookAngles({
    required double userLatDeg,
    required double userLonDeg,
    required double satLonDeg,
  }) {
    final lat = userLatDeg * _degToRad;
    final dLon = (satLonDeg - userLonDeg) * _degToRad;

    // 1. Merkezi açı (gamma)
    final cosGamma = math.cos(lat) * math.cos(dLon);
    final sinGamma = math.sqrt(math.max(0.0, 1.0 - cosGamma * cosGamma));

    // 2. Yükseklik Açısı (Elevation)
    const ratio = _earthRadiusKm / _geoOrbitRadiusKm;
    final elevationRad = math.atan2(cosGamma - ratio, sinGamma);
    final elevationDeg = elevationRad * _radToDeg;

    // 3. Yön Açısı (Azimuth — Kuzey=0°, Doğu=90°, Güney=180°, Batı=270°)
    // Kuzey yarımküre ve güney yarımküre için genel formül:
    final azRad = math.atan2(
      math.sin(dLon),
      -math.sin(lat) * math.cos(dLon),
    );
    var azimuthDeg = (azRad * _radToDeg) % 360.0;
    if (azimuthDeg < 0) azimuthDeg += 360.0;

    // 4. LNB Skew (Polarizasyon Eğim Açısı)
    // Çanağın önünden LNB'ye bakarken (kuzey yarımkürede batıdaki uydu pozitif, doğudaki uydu negatif)
    final skewRad = math.atan2(
      -math.sin(dLon),
      math.tan(lat),
    );
    final lnbSkewDeg = skewRad * _radToDeg;

    // 5. Eğik Mesafe (Slant Range, km)
    final distanceKm = math.sqrt(
      _earthRadiusKm * _earthRadiusKm +
          _geoOrbitRadiusKm * _geoOrbitRadiusKm -
          2 * _earthRadiusKm * _geoOrbitRadiusKm * cosGamma,
    );

    return SatelliteLookAngles(
      azimuthDeg: azimuthDeg,
      elevationDeg: elevationDeg,
      lnbSkewDeg: lnbSkewDeg,
      distanceKm: distanceKm,
    );
  }

  /// AR Gökyüzü görünümünde Clarke Kuşağı (jeosenkron uydu yayı) çizmek için noktalar üretir.
  static List<SatelliteLookAngles> generateClarkeBeltArc({
    required double userLatDeg,
    required double userLonDeg,
  }) {
    final points = <SatelliteLookAngles>[];
    for (double offset = -75; offset <= 75; offset += 5) {
      final angles = calculateLookAngles(
        userLatDeg: userLatDeg,
        userLonDeg: userLonDeg,
        satLonDeg: userLonDeg + offset,
      );
      if (angles.elevationDeg > 0) {
        points.add(angles);
      }
    }
    return points;
  }

  /// İki açı arasındaki en kısa işaretli farkı (-180° .. +180°) döndürür.
  static double shortestAngleDelta(double fromDeg, double toDeg) {
    var diff = (toDeg - fromDeg + 540.0) % 360.0 - 180.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }
}
