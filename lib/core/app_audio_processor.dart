import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:record/record.dart';

/// AppAudioProcessor
///
/// Delivers 16kHz Int16 PCM chunks to the TajweedFormer V4 ASR engine
/// using raw 16 kHz mono PCM capture with DSP disabled.
class AppAudioProcessor {
  static const int recordSampleRate = 16000;
  static const int numChannels = 1;
  static const int bytesPerSample = 2; // 16-bit PCM
  static const int chunkMs =
      320; // 320ms matches TajweedFormer c16_l64 context native chunk size (5120 samples @ 16kHz)
  static const int recordChunkBytes =
      (recordSampleRate * numChannels * bytesPerSample * chunkMs) ~/ 1000;

  static const RecordConfig _soloRecordConfig = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: recordSampleRate,
    numChannels: numChannels,
    autoGain: false,
    echoCancel: false,
    noiseSuppress: false,
  );

  int? _carryByte;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _subscription;
  Future<void>? _activeOp;

  /// Wall clock and sample window for the local-cue gate.
  final Stopwatch _cueClock = Stopwatch()..start();
  int _muteFromMs = 0;
  int _muteUntilMs = 0;

  Future<bool> hasPermission() async {
    final recorder = AudioRecorder();
    try {
      return await recorder.hasPermission();
    } finally {
      await recorder.dispose();
    }
  }

  Future<void> start({
    required void Function(Int16List chunk, bool isFinal) onChunk,
  }) async {
    while (_activeOp != null) {
      await _activeOp;
    }
    final completer = Completer<void>();
    _activeOp = completer.future;

    try {
      await _stopInternal();

      final recorder = AudioRecorder();
      _recorder = recorder;
      _carryByte = null;

      final recordStream = await recorder.startStream(_soloRecordConfig);

      _subscription = recordStream.listen(
        (Uint8List rawData) {
          final samples = _decodePcm16Le(rawData);
          if (samples != null) {
            _applyCueMute(samples);
            onChunk(samples, false);
          }
        },
        cancelOnError: false,
      );
    } finally {
      completer.complete();
      _activeOp = null;
    }
  }

  /// Frames an incoming little-endian PCM-16 byte packet into an [Int16List],
  /// carrying any trailing odd byte to the next packet.
  Int16List? _decodePcm16Le(Uint8List piece) {
    if (piece.isEmpty) return null;
    final carry = _carryByte;
    final Uint8List bytes;
    if (carry == null) {
      bytes = piece;
    } else {
      bytes = Uint8List(piece.length + 1)
        ..[0] = carry
        ..setRange(1, piece.length + 1, piece);
    }
    final even = bytes.length & ~1;
    _carryByte = bytes.length.isOdd ? bytes[bytes.length - 1] : null;
    if (even == 0) return null;

    if (Endian.host == Endian.little && bytes.offsetInBytes.isEven) {
      return Int16List.view(bytes.buffer, bytes.offsetInBytes, even ~/ 2);
    }

    final data = ByteData.sublistView(bytes, 0, even);
    final samples = Int16List(even ~/ 2);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = data.getInt16(i * 2, Endian.little);
    }
    return samples;
  }

  void clearBuffer() {
    _carryByte = null;
  }

  /// Zeroes only the next [duration] of captured audio (plus a 120ms tail) so
  /// a locally played cue never reaches the recognizer. Mirrors the reference
  /// cue-mute without touching any recognition audio setting.
  void muteFor(Duration duration) {
    final int now = _cueClock.elapsedMilliseconds;
    _muteFromMs = now > _muteUntilMs ? now : _muteFromMs;
    final int until = now + duration.inMilliseconds + 120;
    if (until > _muteUntilMs) _muteUntilMs = until;
  }

  void _applyCueMute(Int16List samples) {
    if (_muteUntilMs == 0) return;
    const int samplesPerMs = recordSampleRate ~/ 1000;
    final int end = _cueClock.elapsedMilliseconds;
    final int start = end - samples.length ~/ samplesPerMs;
    if (start >= _muteUntilMs) {
      _muteFromMs = 0;
      _muteUntilMs = 0;
      return;
    }
    if (end <= _muteFromMs) return;
    final int first = math.max(0, (_muteFromMs - start) * samplesPerMs);
    final int last = math.min(
      samples.length,
      (_muteUntilMs - start) * samplesPerMs,
    );
    if (first < last) samples.fillRange(first, last, 0);
  }

  Future<void> stop() async {
    while (_activeOp != null) {
      await _activeOp;
    }
    final completer = Completer<void>();
    _activeOp = completer.future;

    try {
      await _stopInternal();
    } finally {
      completer.complete();
      _activeOp = null;
    }
  }

  Future<void> _stopInternal() async {
    await _subscription?.cancel();
    _subscription = null;

    try {
      final recorder = _recorder;
      if (recorder != null && await recorder.isRecording()) {
        await recorder.stop();
      }
    } catch (_) {
    } finally {
      try {
        await _recorder?.dispose();
      } catch (_) {}
      _recorder = null;
      _carryByte = null;
      _muteFromMs = 0;
      _muteUntilMs = 0;
    }
  }

  Future<void> dispose() async {
    await stop();
  }
}
