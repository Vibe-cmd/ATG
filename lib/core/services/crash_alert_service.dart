import 'package:latlong2/latlong.dart';

import '../models/crash.dart';
import '../models/emergency.dart';
import '../models/request_models.dart';
import '../models/sms_message.dart';
import '../utils/log.dart';
import '../utils/result.dart';
import 'crash_repository.dart';
import 'emergency_repository.dart';
import 'request_repository.dart';
import 'sms_service.dart';

/// Who the alert is about and where they are.
class AlertContext {
  const AlertContext({
    required this.userId,
    required this.name,
    required this.position,
    this.areaText,
    this.vehicleId,
    this.contactName,
    this.contactPhone,
  });

  final String userId;
  final String name;
  final LatLng position;

  /// "Baner, Pune".
  final String? areaText;
  final String? vehicleId;

  /// The trusted contact from the profile.
  final String? contactName;
  final String? contactPhone;

  bool get hasContact => (contactPhone ?? '').trim().isNotEmpty;
}

/// What the crash response managed to do. Each step is independent: a failed
/// SOS request must not stop the contact SMS.
class CrashResponse {
  const CrashResponse({
    this.requestId,
    this.requestFailure,
    this.requestSkipped = false,
    this.smsSent = false,
    this.contactMissing = false,
    this.eventLogged = false,
    this.crashLogged = false,
  });

  /// The SOS request that was created, if any.
  final String? requestId;
  final Failure? requestFailure;

  /// `auto_open_sos` was off.
  final bool requestSkipped;
  final bool smsSent;
  final bool contactMissing;
  final bool eventLogged;
  final bool crashLogged;
}

/// "https://maps.google.com/?q=18.55900,73.78680". A plain link that opens in
/// any maps app. Five decimals is about a metre.
String locationLink(LatLng p) =>
    'https://maps.google.com/?q=${p.latitude.toStringAsFixed(5)},'
    '${p.longitude.toStringAsFixed(5)}';

/// The text the trusted contact receives after a detected crash.
String crashAlertText(AlertContext c) =>
    'ATG alert: ${c.name} may have been in a crash'
    '${(c.areaText ?? '').isEmpty ? '' : ' near ${c.areaText}'}. '
    'Help has been requested. Location: ${locationLink(c.position)}';

/// The text the trusted contact receives when the user sends an SOS by hand.
String sosAlertText(AlertContext c, {String? problem}) =>
    'ATG alert: ${c.name} sent an SOS'
    '${problem == null ? '' : ' ($problem)'}'
    '${(c.areaText ?? '').isEmpty ? '' : ' near ${c.areaText}'}. '
    'Location: ${locationLink(c.position)}';

/// Everything that happens when crash detection decides to act, and the same
/// contact alert for a normal SOS. In the demo the SMS is a row in the
/// simulated inbox (`sms_outbox`).
class CrashAlertService {
  const CrashAlertService({
    required this.requests,
    required this.emergency,
    required this.crash,
    required this.sms,
  });

  final RequestRepository requests;
  final EmergencyRepository emergency;
  final CrashRepository crash;
  final SmsService sms;

  /// The countdown ran out: SOS request (accident), emergency event, crash
  /// event, then the SMS to the trusted contact.
  Future<CrashResponse> onSosSent(
    CrashSettings settings,
    AlertContext c, {
    required double peakG,
    required bool stillnessOk,
  }) async {
    String? requestId;
    Failure? requestFailure;
    var requestSkipped = false;

    if (settings.autoOpenSos) {
      final created = await requests.create(
        NewRequest(
          kind: RequestKind.sos,
          problem: Problem.accident,
          position: c.position,
          vehicleId: c.vehicleId,
          addressText: c.areaText,
          triage: const {
            'problem': 'accident',
            'symptoms': ['Crash detected by the app'],
            'flow': 'crash',
            'source': 'crash_detect',
          },
        ),
      );
      requestId = created.valueOrNull;
      requestFailure = created.failureOrNull;
    } else {
      requestSkipped = true;
    }

    final eventLogged =
        (await emergency.logEvent(
          EmergencyKind.crash,
          position: c.position,
          source: EmergencySource.crashDetect,
        )).failureOrNull ==
        null;

    final crashLogged =
        (await crash.logEvent(
          peakG: peakG,
          stillnessOk: stillnessOk,
          outcome: CrashOutcome.sosSent,
          requestId: requestId,
        )).failureOrNull ==
        null;

    var smsSent = false;
    var contactMissing = false;
    if (settings.alertContact) {
      if (c.hasContact) {
        smsSent = await _send(c, crashAlertText(c));
      } else {
        contactMissing = true;
      }
    }

    return CrashResponse(
      requestId: requestId,
      requestFailure: requestFailure,
      requestSkipped: requestSkipped,
      smsSent: smsSent,
      contactMissing: contactMissing,
      eventLogged: eventLogged,
      crashLogged: crashLogged,
    );
  }

  /// The driver cancelled during the countdown. Only the log is written.
  Future<void> onCancelled({
    required double peakG,
    required bool stillnessOk,
  }) async {
    await crash.logEvent(
      peakG: peakG,
      stillnessOk: stillnessOk,
      outcome: CrashOutcome.cancelled,
    );
  }

  /// A settings-screen test run reached the end of its countdown. Nothing is
  /// sent: no request, no SMS. The run is logged as a test.
  Future<void> onTestFinished({
    required double peakG,
    required bool stillnessOk,
  }) async {
    await crash.logEvent(
      peakG: peakG,
      stillnessOk: stillnessOk,
      outcome: CrashOutcome.test,
    );
  }

  /// A normal SOS was sent by hand: tell the trusted contact too, when the
  /// user asked for contact alerts. Returns true when the SMS was written.
  Future<bool> onManualSos(
    CrashSettings settings,
    AlertContext c, {
    String? problem,
  }) async {
    if (!settings.alertContact || !c.hasContact) return false;
    return _send(c, sosAlertText(c, problem: problem));
  }

  Future<bool> _send(AlertContext c, String body) async {
    try {
      await sms.send(
        toUserId: c.userId,
        toPhone: c.contactPhone,
        body: body,
        kind: SmsKind.alert,
      );
      return true;
    } on Object catch (e) {
      log('crash', 'contact SMS failed: ${e.runtimeType}');
      return false;
    }
  }
}
