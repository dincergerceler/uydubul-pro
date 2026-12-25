import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'app_settings.dart';

/// iOS ve Android için Gerçek, Yüksek Sesli, Sıfır Gecikmeli Satfinder Ses Motoru:
/// - iOS AVAudioSessionCategory.playback + mixWithOthers ile sessiz modda ve Kamera açıkken bile
///   ana hoparlörden GÜÇLÜ ses verir!
/// - 4 farklı frekansta PCM WAV dosyasını geçici dizine 1 kez yazar ve PlayerMode.lowLatency
///   (iOS AVAudioPlayer) ile anlık, takılmasız çalar (BytesSource'un iOS'taki sessiz kalma sorununu çözer).
class SatfinderAudioService {
  SatfinderAudioService._();
  static final SatfinderAudioService instance = SatfinderAudioService._();

  AudioPlayer? _farPlayer;
  AudioPlayer? _midPlayer;
  AudioPlayer? _nearPlayer;
  AudioPlayer? _lockPlayer;

  String? _farPath;
  String? _midPath;
  String? _nearPath;
  String? _lockPath;

  bool _initializing = false;
  bool _ready = false;
  DateTime _lastPlay = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> init() async {
    if (_ready || _initializing) return;
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (!isMobile) return;

    _initializing = true;
    try {
      // iOS'ta kamera açıkken veya sessiz anahtarı açıkken bile hoparlörden yüksek ses çıkması için:
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {
              AVAudioSessionOptions.mixWithOthers,
            },
          ),
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );

      final dir = await getTemporaryDirectory();
      _farPath = await _writeWav(dir, 'sat_far.wav', freqHz: 720, durationMs: 85, volume: 0.85);
      _midPath = await _writeWav(dir, 'sat_mid.wav', freqHz: 1180, durationMs: 80, volume: 0.90);
      _nearPath = await _writeWav(dir, 'sat_near.wav', freqHz: 1720, durationMs: 75, volume: 0.95);
      _lockPath = await _writeWav(dir, 'sat_lock.wav', freqHz: 2280, durationMs: 145, volume: 1.0);

      _farPlayer = await _createLowLatencyPlayer();
      _midPlayer = await _createLowLatencyPlayer();
      _nearPlayer = await _createLowLatencyPlayer();
      _lockPlayer = await _createLowLatencyPlayer();

      _ready = true;
    } catch (_) {
      _ready = false;
    } finally {
      _initializing = false;
    }
  }

  Future<AudioPlayer> _createLowLatencyPlayer() async {
    final p = AudioPlayer();
    await p.setPlayerMode(PlayerMode.lowLatency);
    await p.setReleaseMode(ReleaseMode.stop);
    await p.setVolume(1.0);
    return p;
  }

  Future<String> _writeWav(
    Directory dir,
    String fileName, {
    required double freqHz,
    required int durationMs,
    required double volume,
  }) async {
    final file = File('${dir.path}/$fileName');
    final bytes = _generateToneWav(
      freqHz: freqHz,
      durationMs: durationMs,
      volume: volume,
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Hata açısına göre (0° = tam kilit, maxRangeDeg = uzak) yükselen Satfinder tonu çalar.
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

    final intervalMs = locked ? 175 : (185 + ratio * 500).round();
    final now = DateTime.now();
    if (now.difference(_lastPlay).inMilliseconds < intervalMs) return;
    _lastPlay = now;

    if (appSettings.soundStyle == 'classic') {
      SystemSound.play(SystemSoundType.click);
    } else {
      if (!_ready && !_initializing) {
        init();
      }
      if (_ready) {
        if (locked) {
          _playFile(_lockPlayer, _lockPath);
        } else if (ratio < 0.25) {
          _playFile(_nearPlayer, _nearPath);
        } else if (ratio < 0.6) {
          _playFile(_midPlayer, _midPath);
        } else {
          _playFile(_farPlayer, _farPath);
        }
      } else {
        SystemSound.play(SystemSoundType.click);
      }
    }

    if (appSettings.hapticEnabled) {
      if (locked) {
        HapticFeedback.mediumImpact();
      } else if (ratio < 0.35) {
        HapticFeedback.selectionClick();
      }
    }
  }

  /// Kilit anında veya ses açıldığında net Satfinder onay tonu çalar.
  void playLockConfirmed() {
    if (appSettings.hapticEnabled) {
      HapticFeedback.heavyImpact();
    }
    if (!appSettings.beepEnabled) return;
    if (appSettings.soundStyle == 'classic') {
      SystemSound.play(SystemSoundType.click);
      return;
    }
    if (!_ready && !_initializing) {
      init().then((_) {
        if (_ready) _playFile(_lockPlayer, _lockPath);
      });
      return;
    }
    if (_ready) {
      _playFile(_lockPlayer, _lockPath);
    } else {
      SystemSound.play(SystemSoundType.click);
    }
  }

  void _playFile(AudioPlayer? player, String? path) {
    if (player == null || path == null) return;
    player.stop().then((_) => player.play(DeviceFileSource(path))).catchError((_) {});
  }

  /// 16-bit PCM mono 22050Hz gerçek Satfinder buzzer tınılı WAV üretici.
  static Uint8List _generateToneWav({
    required double freqHz,
    required int durationMs,
    required double volume,
  }) {
    const sampleRate = 22050;
    final numSamples = (sampleRate * durationMs / 1000).round();
    final dataSize = numSamples * 2;
    final buffer = ByteData(44 + dataSize);

    void writeStr(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeStr(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little);
    buffer.setUint16(22, 1, Endian.little);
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
      final sample = (0.76 * math.sin(2 * math.pi * freqHz * t) +
              0.24 * math.sin(2 * math.pi * freqHz * 2.0 * t)) *
          volume *
          env;
      final pcm = (sample * 32767).round().clamp(-32768, 32767);
      buffer.setInt16(44 + i * 2, pcm, Endian.little);
    }

    return buffer.buffer.asUint8List();
  }
}
