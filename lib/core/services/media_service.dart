import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import 'document_image_source.dart';

/// The longest voice note. The recorder stops by itself at this length, which
/// keeps a note well under the 5 MB bucket limit.
const maxVoiceNote = Duration(seconds: 30);

/// A recorded voice note, ready to upload.
class RecordedAudio {
  const RecordedAudio({
    required this.bytes,
    required this.extension,
    required this.duration,
  });

  final Uint8List bytes;

  /// Lower-case, no dot: `m4a` or `wav` (the only ones the database accepts).
  final String extension;
  final Duration duration;

  String get contentType => extension == 'wav' ? 'audio/wav' : 'audio/mp4';
}

// Photos ---------------------------------------------------------------------

const samplePhotoAsset = 'assets/images/sample_photo.png';

/// Where a request photo comes from. Demo profile: a bundled sample picture.
/// Live profile: the camera or the gallery.
abstract interface class PhotoPicker {
  List<ImageOrigin> get origins;

  /// Null when the user cancels.
  Future<PickedImage?> pick(ImageOrigin origin);
}

class SimulatedPhotoPicker implements PhotoPicker {
  const SimulatedPhotoPicker({this._bundle});

  final AssetBundle? _bundle;

  @override
  List<ImageOrigin> get origins => const [ImageOrigin.sample];

  @override
  Future<PickedImage?> pick(ImageOrigin origin) async {
    final data = await (_bundle ?? rootBundle).load(samplePhotoAsset);
    return PickedImage(
      bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      extension: 'png',
      name: 'sample_photo.png',
    );
  }
}

class LivePhotoPicker implements PhotoPicker {
  LivePhotoPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  List<ImageOrigin> get origins => const [
    ImageOrigin.camera,
    ImageOrigin.gallery,
  ];

  @override
  Future<PickedImage?> pick(ImageOrigin origin) =>
      pickDeviceImage(_picker, origin);
}

// Voice notes ----------------------------------------------------------------

/// Records one voice note. Demo profile: a generated tone, so the flow can be
/// shown indoors with no microphone. Live profile: the microphone.
abstract interface class VoiceRecorder {
  /// Starts recording. False when the microphone permission is refused.
  Future<bool> start();

  /// Stops and returns the note; null if nothing was recorded.
  Future<RecordedAudio?> stop();

  /// Stops and throws the recording away.
  Future<void> cancel();

  Future<void> dispose();
}

/// A 16-bit mono WAV file holding a soft tone: the demo "voice note".
Uint8List sampleVoiceNote({
  Duration length = const Duration(seconds: 2),
  int sampleRate = 8000,
  double hz = 440,
}) {
  final samples = (length.inMilliseconds * sampleRate / 1000).round();
  final data = ByteData(44 + samples * 2);
  void tag(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    // Fade in and out so it does not click.
    final edge = math.min(i, samples - 1 - i) / (sampleRate * 0.05);
    final gain = edge >= 1 ? 1.0 : edge;
    final v = math.sin(2 * math.pi * hz * i / sampleRate) * 0.35 * gain;
    data.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}

class SimulatedVoiceRecorder implements VoiceRecorder {
  SimulatedVoiceRecorder({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  DateTime? _startedAt;

  @override
  Future<bool> start() async {
    _startedAt = _clock();
    return true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    final started = _startedAt;
    _startedAt = null;
    if (started == null) return null;
    return RecordedAudio(
      bytes: sampleVoiceNote(),
      extension: 'wav',
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Future<void> cancel() async => _startedAt = null;

  @override
  Future<void> dispose() async {}
}

class LiveVoiceRecorder implements VoiceRecorder {
  LiveVoiceRecorder({AudioRecorder? recorder})
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  DateTime? _startedAt;

  @override
  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    final path =
        '${Directory.systemTemp.path}/atg_voice_'
        '${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 48000,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    _startedAt = DateTime.now();
    return true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    final started = _startedAt;
    _startedAt = null;
    final path = await _recorder.stop();
    if (path == null || started == null) return null;
    final file = File(path);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      return RecordedAudio(
        bytes: bytes,
        extension: 'm4a',
        duration: DateTime.now().difference(started),
      );
    } finally {
      // The note now lives in memory and, soon, in the bucket.
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<void> cancel() async {
    _startedAt = null;
    await _recorder.cancel();
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Plays a voice note from bytes. The same player is used in both profiles: a
/// speaker is not something the demo needs to simulate.
abstract interface class VoicePlayer {
  /// Plays [bytes]; [playing] goes false again when it ends.
  Future<void> play(Uint8List bytes, {required String extension});

  Future<void> stop();

  Stream<bool> get playing;

  Future<void> dispose();
}

class AudioplayersVoicePlayer implements VoicePlayer {
  AudioplayersVoicePlayer({AudioPlayer? player})
    : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  @override
  Stream<bool> get playing =>
      _player.onPlayerStateChanged.map((s) => s == PlayerState.playing);

  @override
  Future<void> play(Uint8List bytes, {required String extension}) =>
      _player.play(
        BytesSource(
          bytes,
          mimeType: extension == 'wav' ? 'audio/wav' : 'audio/mp4',
        ),
      );

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}
