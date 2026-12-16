import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/result.dart';
import 'document_image_source.dart';
import 'failure_mapper.dart';
import 'media_service.dart';

const requestMediaBucket = 'request-media';

/// `<client id>/<request id>/photo.png` or `.../voice.m4a`: the path the
/// storage policy and `attach_request_media` both expect.
String requestMediaPath(
  String userId,
  String requestId,
  String name,
  String extension,
) => '$userId/$requestId/$name.$extension';

/// The photo and voice note on a request (migration 0010). The client uploads
/// them; the mechanic can read them only after accepting (a storage policy, not
/// this class, enforces that).
abstract interface class RequestMediaRepository {
  /// Uploads whichever of [photo] and [voice] is given, then records the paths
  /// on the request with `attach_request_media`.
  Future<Result<void>> upload({
    required String userId,
    required String requestId,
    PickedImage? photo,
    RecordedAudio? voice,
  });

  /// The bytes of a stored file, for showing or playing it.
  Future<Result<Uint8List>> download(String path);
}

class SupabaseRequestMediaRepository implements RequestMediaRepository {
  const SupabaseRequestMediaRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<void>> upload({
    required String userId,
    required String requestId,
    PickedImage? photo,
    RecordedAudio? voice,
  }) async {
    if (photo == null && voice == null) return const Ok(null);
    try {
      final bucket = _client.storage.from(requestMediaBucket);
      String? photoPath;
      String? voicePath;
      if (photo != null) {
        photoPath = requestMediaPath(
          userId,
          requestId,
          'photo',
          photo.extension,
        );
        await bucket.uploadBinary(
          photoPath,
          photo.bytes,
          fileOptions: FileOptions(
            contentType: photo.contentType,
            upsert: true,
          ),
        );
      }
      if (voice != null) {
        voicePath = requestMediaPath(
          userId,
          requestId,
          'voice',
          voice.extension,
        );
        await bucket.uploadBinary(
          voicePath,
          voice.bytes,
          fileOptions: FileOptions(
            contentType: voice.contentType,
            upsert: true,
          ),
        );
      }
      await _client.rpc(
        'attach_request_media',
        params: {
          'p_request_id': requestId,
          'p_photo_path': photoPath,
          'p_voice_path': voicePath,
        },
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'media',
          fallback: 'We could not attach the photo or voice note.',
        ),
      );
    }
  }

  @override
  Future<Result<Uint8List>> download(String path) async {
    try {
      return Ok(await _client.storage.from(requestMediaBucket).download(path));
    } on Object catch (e) {
      return Err(
        failureFrom(e, tag: 'media', fallback: 'We could not load that file.'),
      );
    }
  }
}
