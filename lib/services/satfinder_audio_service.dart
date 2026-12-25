import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app_settings.dart';

/// Gerçek Satfinder Ses Motoru:
/// - Harici ses dosyası gerekmeden saf Dart ile yüksek kaliteli PCM WAV tonları üretir.
/// - Hedefe yaklaştıkça sesi incelir ve hızlanır (650Hz -> 1150Hz -> 1700Hz).
/// - Tam kilitlenince net, tiz Satfinder kilit tonu (2250Hz) çalar.
/// - Test ortamında veya desteksiz platformlarda sessizce fallback yapar.
class SatfinderAudioService {
  SatfinderAudioService._();
  static final SatfinderAudioService instance = SatfinderAudioService._();

  AudioPlayer? _player;
  Uint8List? _farWav;
  Uint8List? _midWav;
  Uint8List? _nearWav;
  Uint8List? _lockWav;
  bool _initialized = false;
  DateTime _lastPlay = DateTime.fromMillisecondsSinceEpoch(0);

  void _ensureInit() {
    if (_initialized) return;
    _initialized = true;
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (!isMobile) return;

    try {
      _player = AudioPlayer();
      _player?.setReleaseMode(ReleaseMode.stop);
      _player?.setVolume(1.0);
      _farWav = _generateToneWav(freqHz: 680, durationMs: 75, volume: 0.72);
      _midWav = _generateToneWav(freqHz: 1120, durationMs: 70, volume: 0.80);
      _nearWav = _generateToneWav(freqHz: 1680, durationMs: 65, volume: 0.88);
      _lockWav = _generateToneWav(freqHz: 2220, durationMs: 130, volume: 0.95);
    } catch (_) {
      _player = null;
    }
  }

  /// Hata açısına göre (0° = tam kilit, 30° = uzak) Satfinder tonu ve titreşim çalar.
  void playProximityTone({
    required double errorDeg,
    required double lockThresholdDeg,
    required double maxRangeDeg,
  }) {
    if (!appSettings.beepEnabled) return;
    if (errorDeg > maxRangeDeg) return;

    final locked = errorDeg <= lockThresholdDeg;
    final ratio = ((errorDeg - lockThresholdDeg) /
            math.max(1.0, maxRangeDeg - lockThresholdDeg))
        .clamp(0.0, 1.0);

    // Kilitliyken 165ms, uzakken 680ms aralıkla hızlanan bip
    final intervalMs = locked ? 165 : (170 + ratio * 510).round();
    final now = DateTime.now();
    if (now.difference(_lastPlay).inMilliseconds < intervalMs) return;
    _lastPlay = now;

    _ensureInit();

    if (_player != null) {
      final wav = locked
          ? _lockWav
          : (ratio < 0.25
              ? _nearWav
              : (ratio < 0.6 ? _midWav : _farWav));
      if (wav != null) {
        _player!.play(BytesSource(wav)).catchError((_) {});
      }
    } else {
      SystemSound.play(SystemSoundType.click);
    }

    if (appSettings.hapticEnabled) {
      if (locked) {
        HapticFeedback.mediumImpact();
      } else if (ratio < 0.35) {
        HapticFeedback.selectionClick();
      }
    }
  }

  /// Kilit anında kısa onay titreşimi + tiz kilit tonu.
  void playLockConfirmed() {
    if (appSettings.hapticEnabled) {
      HapticFeedback.heavyImpact();
    }
    if (!appSettings.beepEnabled) return;
    _ensureInit();
    if (_player != null && _lockWav != null) {
      _player!.play(BytesSource(_lockWav!)).catchError((_) {});
    } else {
      SystemSound.play(SystemSoundType.click);
    }
  }

  /// 16-bit PCM mono 22050Hz saf sinüs + yumuşak zarf (click/pop olmadan) WAV üretici.
  static Uint8List _generateToneWav({
    required double freqHz,
    required int durationMs,
    required double volume,
  }) {
    const sampleRate = 22050;
    final numSamples = (sampleRate * durationMs / 1000).round();
    final dataSize = numSamples * 2;
    final buffer = ByteData(44 + dataSize);

    // RIFF header
    void writeStr(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeStr(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    writeStr(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);

    final fadeSamples = (sampleRate * 0.008).round();
    for (int i = 0; i < numSamples; i++) {
      double env = 1.0;
      if (i < fadeSamples) {
        env = i / fadeSamples;
      } else if (i > numSamples - fadeSamples) {
        env = (numSamples - i) / fadeSamples;
      }
      final t = i / sampleRate;
      // Hafif 2. harmonik ekleyerek gerçek Satfinder buzzer tınısı ver
      final sample = (0.82 * math.sin(2 * math.pi * freqHz * t) +
              0.18 * math.sin(2 * math.pi * freqHz * 2.0 * t)) *
          volume *
          env;
      final pcm = (sample * 32767).round().clamp(-32768, 32767);
      buffer.setInt16(44 + i * 2, pcm, Endian.little);
    }

    return buffer.buffer.asUint8List();
  }
}
