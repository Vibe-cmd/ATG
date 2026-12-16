import 'dart:async';
import 'dart:typed_data';

import 'package:atg/core/models/fuel.dart';
import 'package:atg/core/models/place.dart' show FuelOption;
import 'package:atg/core/services/document_image_source.dart';
import 'package:atg/core/services/fuel_repository.dart';
import 'package:atg/core/services/media_service.dart';
import 'package:atg/core/services/request_media_repository.dart';
import 'package:atg/core/utils/result.dart';

import 'fake_requests.dart';
import 'fakes.dart';

/// The fuel rates in memory. They are the rates of the fake request repository,
/// so an admin change here changes what the next order costs, as on the server.
class FakeFuelRepository implements FuelRepository {
  FakeFuelRepository(this._requests);

  final FakeRequestRepository _requests;

  /// Make `rates()` fail.
  Failure? ratesFailure;

  /// Make `setRate` fail.
  Failure? setFailure;
  int ratesCalls = 0;

  @override
  Future<Result<List<FuelRate>>> rates() async {
    ratesCalls++;
    final f = ratesFailure;
    return f == null ? Ok(_requests.rates.values.toList()) : Err(f);
  }

  @override
  Future<Result<void>> setRate(
    FuelOption fuel, {
    required double pricePerLitre,
    required double deliveryFee,
  }) async {
    final f = setFailure;
    if (f != null) return Err(f);
    _requests.rates[fuel] = FuelRate(
      fuel: fuel,
      pricePerLitre: pricePerLitre,
      deliveryFee: deliveryFee,
    );
    return const Ok(null);
  }
}

/// Stored photos and voice notes, readable only by the people the storage
/// policy allows: the client, and the assigned mechanic once accepted.
class FakeRequestMediaRepository implements RequestMediaRepository {
  FakeRequestMediaRepository(this._backend, this._requests);

  final FakeBackend _backend;
  final FakeRequestRepository _requests;
  final files = <String, Uint8List>{};
  Failure? uploadFailure;

  @override
  Future<Result<void>> upload({
    required String userId,
    required String requestId,
    PickedImage? photo,
    RecordedAudio? voice,
  }) async {
    final f = uploadFailure;
    if (f != null) return Err(f);
    String? photoPath;
    String? voicePath;
    if (photo != null) {
      photoPath = requestMediaPath(userId, requestId, 'photo', photo.extension);
      files[photoPath] = photo.bytes;
    }
    if (voice != null) {
      voicePath = requestMediaPath(userId, requestId, 'voice', voice.extension);
      files[voicePath] = voice.bytes;
    }
    _requests.attachMedia(requestId, photo: photoPath, voice: voicePath);
    return const Ok(null);
  }

  @override
  Future<Result<Uint8List>> download(String path) async {
    final parts = path.split('/');
    final request = parts.length == 3 ? _requests.requestById(parts[1]) : null;
    final me = _backend.currentUserId;
    final allowed =
        request != null &&
        (request.clientId == me ||
            (request.mechanicId == me && request.status.isAssigned));
    final bytes = files[path];
    if (!allowed || bytes == null) {
      return const Err(
        Failure(FailureKind.permission, 'We could not load that file.'),
      );
    }
    return Ok(bytes);
  }
}

/// A photo picker that returns a tiny image, or null when cancelled.
class FakePhotoPicker implements PhotoPicker {
  FakePhotoPicker({this.cancel = false});

  bool cancel;
  int picks = 0;

  @override
  List<ImageOrigin> get origins => const [ImageOrigin.sample];

  @override
  Future<PickedImage?> pick(ImageOrigin origin) async {
    picks++;
    if (cancel) return null;
    return PickedImage(
      bytes: Uint8List.fromList(tinyPng),
      extension: 'png',
      name: 'photo.png',
    );
  }
}

/// A recorder that needs no microphone. Set [permission] false to refuse.
class FakeVoiceRecorder implements VoiceRecorder {
  FakeVoiceRecorder({this.permission = true});

  bool permission;
  bool recording = false;
  bool disposed = false;

  @override
  Future<bool> start() async {
    if (!permission) return false;
    recording = true;
    return true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    if (!recording) return null;
    recording = false;
    return RecordedAudio(
      bytes: sampleVoiceNote(length: const Duration(milliseconds: 200)),
      extension: 'wav',
      duration: const Duration(seconds: 3),
    );
  }

  @override
  Future<void> cancel() async => recording = false;

  @override
  Future<void> dispose() async => disposed = true;
}

/// A player that records what it was asked to play.
class FakeVoicePlayer implements VoicePlayer {
  final played = <Uint8List>[];
  final _state = StreamController<bool>.broadcast();
  bool stopped = false;

  @override
  Stream<bool> get playing => _state.stream;

  @override
  Future<void> play(Uint8List bytes, {required String extension}) async {
    played.add(bytes);
    _state.add(true);
  }

  @override
  Future<void> stop() async {
    stopped = true;
    _state.add(false);
  }

  @override
  Future<void> dispose() => _state.close();
}
