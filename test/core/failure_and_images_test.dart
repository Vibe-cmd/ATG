import 'package:atg/core/services/document_image_source.dart';
import 'package:atg/core/services/failure_mapper.dart';
import 'package:atg/core/utils/result.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('failureFrom', () {
    Failure map(String code, [String message = 'boom']) =>
        failureFrom(PostgrestException(message: message, code: code));

    test('our own rule messages are shown as written', () {
      final f = map('55000', 'only an approved mechanic can go online');
      expect(f.kind, FailureKind.invalid);
      expect(f.message, 'only an approved mechanic can go online');
      expect(map('22023', 'give a reason').message, 'give a reason');
    });

    test('a row level security refusal gets a plain sentence', () {
      final f = map(
        '42501',
        'new row violates row-level security policy for table "x"',
      );
      expect(f.kind, FailureKind.permission);
      expect(f.message, 'You do not have permission to do that.');
      expect(f.message, isNot(contains('row-level')));
    });

    test('our own permission message is kept', () {
      expect(map('42501', 'admin only').message, 'admin only');
    });

    test('duplicates, bad values and missing rows are calm', () {
      expect(map('23505').kind, FailureKind.conflict);
      expect(map('23514').kind, FailureKind.invalid);
      expect(map('P0002').kind, FailureKind.notFound);
      expect(map('PGRST301').message, contains('log in again'));
    });

    test('anything unknown uses the fallback and hides the raw text', () {
      final f = map('XX000', 'relation "secret_table" does not exist');
      expect(f.kind, FailureKind.unknown);
      expect(f.message, 'Something went wrong. Please try again.');
      expect(f.message, isNot(contains('secret_table')));
      expect(
        failureFrom(
          PostgrestException(message: 'x', code: 'XX000'),
          fallback: 'We could not save the vehicle.',
        ).message,
        'We could not save the vehicle.',
      );
    });

    test('storage errors: too large vs other', () {
      final big = failureFrom(
        const StorageException('too big', statusCode: '413'),
      );
      expect(big.message, contains('too large'));
      final other = failureFrom(
        const StorageException('nope', statusCode: '500'),
      );
      expect(other.message, contains('could not upload'));
    });

    test('a thrown socket or timeout error reads as being offline', () {
      final f = failureFrom(Exception('SocketException'));
      expect(f.kind, FailureKind.network);
      expect(f.message, contains('internet'));
    });
  });

  group('PickedImage', () {
    PickedImage of(String ext) =>
        PickedImage(bytes: Uint8List(1), extension: ext, name: 'x.$ext');

    test('content type follows the extension', () {
      expect(of('png').contentType, 'image/png');
      expect(of('jpg').contentType, 'image/jpeg');
      expect(of('jpeg').contentType, 'image/jpeg');
      expect(of('webp').contentType, 'image/webp');
      expect(of('bmp').contentType, 'image/png'); // safe default
    });
  });

  group('SimulatedDocumentImageSource', () {
    test('offers only the bundled sample and never the camera', () {
      expect(const SimulatedDocumentImageSource().origins, [
        ImageOrigin.sample,
      ]);
    });

    test('returns the sample document or the sample selfie', () async {
      const source = SimulatedDocumentImageSource();
      final doc = await source.pick(ImageOrigin.sample);
      final selfie = await source.pick(ImageOrigin.sample, selfie: true);
      expect(doc!.extension, 'png');
      expect(doc.name, 'sample_document.png');
      expect(doc.bytes.length, greaterThan(100));
      expect(selfie!.name, 'sample_selfie.png');
      // PNG signature, so the preview can decode it.
      expect(doc.bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(selfie.bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });
  });
}
