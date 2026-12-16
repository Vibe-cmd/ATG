import 'dart:typed_data';

import 'package:atg/core/models/fuel.dart';
import 'package:atg/core/models/place.dart' show FuelOption;
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/document_image_source.dart' show ImageOrigin;
import 'package:atg/core/services/media_service.dart';
import 'package:atg/core/services/request_media_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _petrol = FuelRate(
  fuel: FuelOption.petrol,
  pricePerLitre: 104.50,
  deliveryFee: 50,
);

Map<String, dynamic> _requestRow({Map<String, dynamic> extra = const {}}) => {
  'id': 'r1',
  'client_id': 'c1',
  'kind': 'fuel_delivery',
  'problem': 'out_of_fuel',
  'status': 'searching',
  'client_lat': 18.559,
  'client_lng': 73.7868,
  ...extra,
};

void main() {
  group('FuelRate', () {
    test('adds the delivery fee to litres at the rate', () {
      expect(_petrol.fuelCost(5), 522.5);
      expect(_petrol.total(5), 572.5);
      expect(_petrol.total(2), 259);
      expect(_petrol.total(10), 1095);
    });

    test('rounds to paise like the server', () {
      const odd = FuelRate(
        fuel: FuelOption.diesel,
        pricePerLitre: 91.333,
        deliveryFee: 0,
      );
      expect(odd.total(5), 456.67);
    });

    test('reads a fuel_prices row, and refuses a row it cannot read', () {
      final rate = FuelRate.fromJson({
        'fuel_type': 'diesel',
        'price_per_litre': 92,
        'delivery_fee': 50.0,
      })!;
      expect(rate.fuel, FuelOption.diesel);
      expect(rate.pricePerLitre, 92);
      expect(rate.deliveryFee, 50);
      expect(
        FuelRate.fromJson({'fuel_type': 'cng', 'price_per_litre': 70}),
        isNotNull,
      );
      expect(
        FuelRate.fromJson({'fuel_type': 'plasma', 'price_per_litre': 1}),
        isNull,
      );
      expect(FuelRate.fromJson({'fuel_type': 'petrol'}), isNull);
    });

    test('the choices match the database', () {
      expect(fuelLitreChoices, [2, 5, 10]);
      expect(deliverableFuels, [FuelOption.petrol, FuelOption.diesel]);
    });
  });

  group('FuelOrder and NewFuelRequest', () {
    test('an order reads as litres of fuel', () {
      final o = FuelOrder.tryParse(type: 'petrol', litres: 5, amount: 572.5)!;
      expect(o.label, '5 L of petrol');
      expect(o.amount, 572.5);
      expect(FuelOrder.tryParse(type: null, litres: 5, amount: 1), isNull);
      expect(
        FuelOrder.tryParse(type: 'petrol', litres: null, amount: 1),
        isNull,
      );
    });

    test('sends the choice and the place, never a price', () {
      final params = const NewFuelRequest(
        fuel: FuelOption.diesel,
        litres: 10,
        position: LatLng(18.559, 73.7868),
        vehicleId: 'v1',
        addressText: 'Baner, Pune',
        triage: {'problem': 'out_of_fuel'},
      ).toRpcParams();
      expect(params, {
        'p_fuel': 'diesel',
        'p_litres': 10,
        'p_lat': 18.559,
        'p_lng': 73.7868,
        'p_vehicle_id': 'v1',
        'p_address_text': 'Baner, Pune',
        'p_triage': {'problem': 'out_of_fuel'},
      });
      expect(
        params.keys.any((k) => k.contains('amount') || k.contains('price')),
        isFalse,
      );
    });
  });

  group('request rows', () {
    test('a fuel request row carries the order and the media paths', () {
      final r = ServiceRequest.fromJson(
        _requestRow(
          extra: {
            'fuel_type': 'petrol',
            'fuel_litres': 5,
            'fuel_amount': 572.5,
            'photo_path': 'c1/r1/photo.png',
            'voice_path': 'c1/r1/voice.m4a',
          },
        ),
      );
      expect(r.isFuelDelivery, isTrue);
      expect(r.fuel!.litres, 5);
      expect(r.hasMedia, isTrue);
      expect(r.photoPath, 'c1/r1/photo.png');
      expect(r.voicePath, 'c1/r1/voice.m4a');
    });

    test('an ordinary row has no order and no media', () {
      final r = ServiceRequest.fromJson(_requestRow(extra: {'kind': 'sos'}));
      expect(r.isFuelDelivery, isFalse);
      expect(r.fuel, isNull);
      expect(r.hasMedia, isFalse);
    });

    test('the columns the app reads include the new ones', () {
      for (final c in [
        'fuel_type',
        'fuel_litres',
        'fuel_amount',
        'photo_path',
        'voice_path',
      ]) {
        expect(serviceRequestColumns, contains(c));
      }
    });

    test('copyWith keeps the order and media unless told otherwise', () {
      final r = ServiceRequest.fromJson(
        _requestRow(
          extra: {
            'fuel_type': 'diesel',
            'fuel_litres': 2,
            'fuel_amount': 234,
            'photo_path': 'c1/r1/photo.jpg',
          },
        ),
      );
      final moved = r.copyWith(
        status: RequestStatus.accepted,
        mechanicId: 'm1',
        voicePath: 'c1/r1/voice.wav',
      );
      expect(moved.status, RequestStatus.accepted);
      expect(moved.mechanicId, 'm1');
      expect(moved.fuel!.amount, 234);
      expect(moved.photoPath, 'c1/r1/photo.jpg');
      expect(moved.voicePath, 'c1/r1/voice.wav');
    });

    test('a candidate card carries the order but no private details', () {
      final card = RequestCard.fromJson({
        'client_name': 'Aarav',
        'kind': 'fuel_delivery',
        'problem': 'out_of_fuel',
        'distance_km': 1.2,
        'eta_min': 3,
        'fuel': {'type': 'petrol', 'litres': 5, 'amount': 572.5},
      });
      expect(card.fuel!.label, '5 L of petrol');
      expect(card.fuel!.amount, 572.5);
      final plain = RequestCard.fromJson({
        'client_name': 'Aarav',
        'kind': 'sos',
        'problem': 'flat_tyre',
      });
      expect(plain.fuel, isNull);
    });
  });

  group('media paths', () {
    test('match what the storage policy and the RPC expect', () {
      expect(
        requestMediaPath('user-1', 'req-9', 'photo', 'jpg'),
        'user-1/req-9/photo.jpg',
      );
      expect(
        requestMediaPath('user-1', 'req-9', 'voice', 'm4a'),
        'user-1/req-9/voice.m4a',
      );
    });
  });

  group('the demo voice note', () {
    test('is a valid 16-bit mono WAV of the asked length', () {
      final wav = sampleVoiceNote(
        length: const Duration(seconds: 1),
        sampleRate: 8000,
      );
      final d = ByteData.sublistView(wav);
      String tag(int at) => String.fromCharCodes(wav.sublist(at, at + 4));
      expect(tag(0), 'RIFF');
      expect(tag(8), 'WAVE');
      expect(tag(12), 'fmt ');
      expect(tag(36), 'data');
      expect(d.getUint16(20, Endian.little), 1); // PCM
      expect(d.getUint16(22, Endian.little), 1); // mono
      expect(d.getUint32(24, Endian.little), 8000);
      expect(d.getUint16(34, Endian.little), 16);
      expect(d.getUint32(40, Endian.little), 16000); // 8000 samples x 2 bytes
      expect(wav.length, 44 + 16000);
      expect(d.getUint32(4, Endian.little), wav.length - 8);
    });

    test('fades in and out, so it does not click', () {
      final wav = sampleVoiceNote();
      final d = ByteData.sublistView(wav);
      expect(d.getInt16(44, Endian.little).abs(), lessThan(50));
      expect(d.getInt16(wav.length - 2, Endian.little).abs(), lessThan(50));
      var peak = 0;
      for (var i = 44; i < wav.length; i += 2) {
        final v = d.getInt16(i, Endian.little).abs();
        if (v > peak) peak = v;
      }
      expect(peak, greaterThan(5000));
      expect(peak, lessThan(32767));
    });

    test('is far below the 5 MB bucket limit', () {
      expect(sampleVoiceNote().length, lessThan(100 * 1024));
    });
  });

  group('SimulatedVoiceRecorder', () {
    test('records a WAV between start and stop', () async {
      final r = SimulatedVoiceRecorder();
      expect(await r.start(), isTrue);
      final note = await r.stop();
      expect(note, isNotNull);
      expect(note!.extension, 'wav');
      expect(note.contentType, 'audio/wav');
      expect(note.duration, const Duration(seconds: 2));
      expect(note.bytes.length, greaterThan(44));
    });

    test('stop with no start, or after cancel, gives nothing', () async {
      final r = SimulatedVoiceRecorder();
      expect(await r.stop(), isNull);
      await r.start();
      await r.cancel();
      expect(await r.stop(), isNull);
    });

    test('an m4a note is sent as audio/mp4', () {
      final note = RecordedAudio(
        bytes: Uint8List(1),
        extension: 'm4a',
        duration: const Duration(seconds: 4),
      );
      expect(note.contentType, 'audio/mp4');
      expect(maxVoiceNote, const Duration(seconds: 30));
    });
  });

  testWidgets('the demo photo is bundled and is a real PNG', (tester) async {
    final photo = await tester.runAsync(
      () => const SimulatedPhotoPicker().pick(ImageOrigin.sample),
    );
    expect(photo, isNotNull);
    expect(photo!.extension, 'png');
    expect(photo.contentType, 'image/png');
    expect(photo.bytes.sublist(1, 4), [0x50, 0x4E, 0x47]); // "PNG"
    expect(photo.bytes.length, lessThan(5 * 1024 * 1024));
  });
}
