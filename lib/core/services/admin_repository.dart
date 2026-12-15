import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/mechanic.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';
import 'mechanic_repository.dart';

/// Everything an admin does to verify mechanics. Row level security and the
/// RPCs refuse non-admins; the app only hides the screens.
abstract interface class AdminRepository {
  /// Every mechanic application, newest first, with owner details and how many
  /// documents are approved.
  Future<Result<List<MechanicProfile>>> listMechanics();

  Future<Result<MechanicProfile>> fetchMechanic(String mechanicId);

  /// The mechanic's documents, each with a short-lived signed link.
  Future<Result<List<MechanicDocument>>> fetchDocuments(String mechanicId);

  Future<Result<void>> reviewDocument(
    String documentId,
    ReviewStatus status, {
    String? note,
  });

  Future<Result<void>> setVerification(
    String mechanicId,
    Verification verification, {
    String? reason,
  });
}

class SupabaseAdminRepository implements AdminRepository {
  const SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  static const _select =
      '*, profiles(full_name, phone, email), mechanic_documents(id, review_status)';

  @override
  Future<Result<List<MechanicProfile>>> listMechanics() async {
    try {
      final rows = await _client
          .from('mechanic_profiles')
          .select(_select)
          .order('submitted_at', ascending: false);
      return Ok(rows.map(MechanicProfile.fromJson).toList());
    } on Object catch (e) {
      return Err(
        failureFrom(e, tag: 'admin', fallback: 'Could not load the queue.'),
      );
    }
  }

  @override
  Future<Result<MechanicProfile>> fetchMechanic(String mechanicId) async {
    try {
      final row = await _client
          .from('mechanic_profiles')
          .select(_select)
          .eq('user_id', mechanicId)
          .single();
      return Ok(MechanicProfile.fromJson(row));
    } on Object catch (e) {
      return Err(
        failureFrom(e, tag: 'admin', fallback: 'Could not load this mechanic.'),
      );
    }
  }

  @override
  Future<Result<List<MechanicDocument>>> fetchDocuments(
    String mechanicId,
  ) async {
    try {
      final rows = await _client
          .from('mechanic_documents')
          .select()
          .eq('mechanic_id', mechanicId)
          .order('uploaded_at');
      final docs = <MechanicDocument>[];
      for (final row in rows) {
        var doc = MechanicDocument.fromJson(row);
        try {
          final url = await _client.storage
              .from(mechanicDocsBucket)
              .createSignedUrl(doc.filePath, 600);
          doc = doc.copyWith(signedUrl: url);
        } on Object {
          // The row still shows; the preview falls back to an icon.
        }
        docs.add(doc);
      }
      return Ok(docs);
    } on Object catch (e) {
      return Err(
        failureFrom(e, tag: 'admin', fallback: 'Could not load the documents.'),
      );
    }
  }

  @override
  Future<Result<void>> reviewDocument(
    String documentId,
    ReviewStatus status, {
    String? note,
  }) async {
    try {
      await _client.rpc(
        'admin_review_document',
        params: {
          'p_document_id': documentId,
          'p_status': status.db,
          'p_note': note,
        },
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(e, tag: 'admin', fallback: 'Could not save the review.'),
      );
    }
  }

  @override
  Future<Result<void>> setVerification(
    String mechanicId,
    Verification verification, {
    String? reason,
  }) async {
    try {
      await _client.rpc(
        'admin_set_verification',
        params: {
          'p_mechanic_id': mechanicId,
          'p_verification': verification.db,
          'p_reason': reason,
        },
      );
      return const Ok(null);
    } on Object catch (e) {
      return Err(
        failureFrom(e, tag: 'admin', fallback: 'Could not save the decision.'),
      );
    }
  }
}
