/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  AUDIO CUES — Tarteel-style start / stop / mistake feedback
///
///  Three preloaded players, one per cue, so a new cue never cuts off the
///  previous one. Playback is fire-and-forget: a failed cue must never delay
///  or break microphone capture. Durations mirror the bundled MP3s and are
///  used by [AppAudioProcessor.muteFor] to keep cues out of the recognizer.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

final class AudioCues {
  AudioCues() {
    _loaded = _load();
  }

  /// Bundled cue lengths (ffprobe, milliseconds). Stop is not muted because
  /// the microphone is already closed before it plays.
  static const Duration startLength = Duration(milliseconds: 223);
  static const Duration mistakeLength = Duration(milliseconds: 487);

  final AudioPlayer _startPlayer = AudioPlayer();
  final AudioPlayer _stopPlayer = AudioPlayer();
  final AudioPlayer _mistakePlayer = AudioPlayer();
  late final Future<void> _loaded;

  Future<void> _load() async {
    // Cues must coexist with microphone capture. iOS defaults to output-only
    // playback, and Android defaults to media focus; neither is safe here.
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playAndRecord,
            options: const {
              AVAudioSessionOptions.defaultToSpeaker,
              AVAudioSessionOptions.mixWithOthers,
            },
          ),
        ),
      );
    } catch (_) {
      // Unsupported desktop/web targets ignore the context.
    }

    try {
      await Future.wait([
        _prepare(_startPlayer, 'audio/recitation-start.mp3'),
        _prepare(_stopPlayer, 'audio/recitation-stop.mp3'),
        _prepare(_mistakePlayer, 'audio/recitation-mistake.mp3'),
      ]);
    } catch (_) {
      // Cues are optional feedback; capture must work without audio output.
    }
  }

  Future<void> _prepare(AudioPlayer player, String asset) async {
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setSource(AssetSource(asset));
  }

  void start() {
    unawaited(_stopPlayer.stop());
    unawaited(_play(_startPlayer));
  }

  void stop() {
    unawaited(_startPlayer.stop());
    unawaited(_play(_stopPlayer));
  }

  void mistake() => unawaited(_play(_mistakePlayer));

  Future<void> _play(AudioPlayer player) async {
    try {
      await _loaded;
      await player.stop();
      await player.resume();
    } catch (_) {
      // A failed cue must never interrupt the recording session.
    }
  }

  void dispose() {
    unawaited(_startPlayer.dispose());
    unawaited(_stopPlayer.dispose());
    unawaited(_mistakePlayer.dispose());
  }
}
