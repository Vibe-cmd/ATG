import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/mechanic.dart';
import '../utils/result.dart';
import 'document_image_source.dart';
import 'failure_mapper.dart';

/// The signed-in mechanic's own application, documents and online switch.
abstract interface class MechanicRepository {
  /// Null when the user has never applied.
  Future<Result<MechanicProfile?>> fetchMine(String userId);

  Future<Result<List<MechanicDocument>>> fetchMyDocuments(String userId);

  /// Calls `submit_mechanic_application`. Also adds the mechanic role.
  Future<Result<void>> submitApplication(MechanicApplication application);

  /// Uploads the file, then records it with `submit_mechanic_document`.
  Future<Result<void>> submitDocument(
    String userId,
    DocType type,
    PickedImage image,
  );

  /// Calls `set_mechanic_online`; the server refuses unless approved.
  Future<Result<void>> setOnline(bool online, {double? lat, double? lng});
}

const mechanicDocsBucket = 'mechanic-docs';

/// `<user id>/<doc type>.<ext>`: the folder is the owner's id, which is what
/// the storage policy checks.
String documentPath(String userId, DocType type, String extension) =>
    '$userId/${type.db}.$extension';

class SupabaseMechanicRepository implements MechanicRepository {
  const SupabaseMechanicRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<MechanicProfile?>> fetchMine(String userId) async {
    try {
      final row = await _client
          .from('mechanic_profiles')
          .select()
          .eq('user_id', userId)
          .maybeSingle();
      return Ok(row == null ? null : MechanicProfile.fromJson(row));
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'mechanic',
          fallback: 'Could not load your mechanic profile.',
        ),
      );
    }
  }

  @override
  Future<Result<List<MechanicDocument>>> fetchMyDocuments(String userId) async {
    try {
      final rows = await _client
          .from('mechanic_documents')
          .select()
          .eq('mechanic_id', userId)
          .order('uploaded_at');
      return Ok(rows.map(MechanicDocument.fromJson).toList());
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'mechanic',
          fallback: 'Could not load your documents.',
        ),
      );
    }
  }

  @override
  Future<Result<void>> submitApplication(
    MechanicApplication application,
  ) async {
    try {
      await _client.rpc(
        'submit_mechanic_application',
        params: application.toRpcParams(),
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'mechanic',
          fallback: 'Could not send your application.',
        ),
      );
    }
  }

  @override
  Future<Result<void>> submitDocument(
    String userId,
    DocType type,
    PickedImage image,
  ) async {
    final path = documentPath(userId, type, image.extension);
    try {
      await _client.storage
          .from(mechanicDocsBucket)
          .uploadBinary(
            path,
            image.bytes,
            fileOptions: FileOptions(
              contentType: image.contentType,
              upsert: true,
            ),
          );
      await _client.rpc(
        'submit_mechanic_document',
        params: {'p_doc_type': type.db, 'p_file_path': path},
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'mechanic',
          fallback: 'Could not send the ${type.label.toLowerCase()}.',
        ),
      );
    }
  }

  @override
  Future<Result<void>> setOnline(
    bool online, {
    double? lat,
    double? lng,
  }) async {
    try {
      await _client.rpc(
        'set_mechanic_online',
        params: {'p_online': online, 'p_lat': lat, 'p_lng': lng},
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(
          e,
          tag: 'mechanic',
          fallback: 'Could not change your online status.',
        ),
      );
    }
  }
}
