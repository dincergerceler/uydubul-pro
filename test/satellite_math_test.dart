import 'package:flutter_test/flutter_test.dart';
import 'package:uydubul_pro/services/satellite_math.dart';

void main() {
  group('SatelliteMath yörünge hesaplamaları', () {
    test('İstanbul için Türksat 42°E açıları doğru aralıkta olmalı', () {
      // İstanbul: 41.0082°N, 28.9784°E -> Türksat 42.0°E
      // Gerçek değerler: Azimuth ~161.3°, Elevation ~41.1°, LNB Skew ~-14.5°
      final angles = SatelliteMath.calculateLookAngles(
        userLatDeg: 41.0082,
        userLonDeg: 28.9784,
        satLonDeg: 42.0,
      );

      expect(angles.isVisible, isTrue);
      expect(angles.azimuthDeg, closeTo(161.3, 1.0));
      expect(angles.elevationDeg, closeTo(41.1, 1.0));
      expect(angles.lnbSkewDeg, closeTo(-14.5, 1.5));
    });

    test('Lefkoşa (KKTC) için Türksat 42°E açıları doğru aralıkta olmalı', () {
      // Lefkoşa: 35.1856°N, 33.3823°E -> Türksat 42.0°E
      // Gerçek değerler: Azimuth ~165.4°, Elevation ~48.3°, LNB Skew ~-12.0°
      final angles = SatelliteMath.calculateLookAngles(
        userLatDeg: 35.1856,
        userLonDeg: 33.3823,
        satLonDeg: 42.0,
      );

      expect(angles.isVisible, isTrue);
      expect(angles.azimuthDeg, closeTo(165.4, 1.0));
      expect(angles.elevationDeg, closeTo(48.3, 1.0));
      expect(angles.lnbSkewDeg, closeTo(-12.0, 1.5));
    });
  });
}
