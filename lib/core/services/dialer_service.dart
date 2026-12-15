import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

/// Places a phone call. Safety rule (CLAUDE.md): in the `demo` profile this
/// must be a [DemoDialer], so no real number (including 112 and 108) is ever
/// dialled during a demo.
abstract interface class DialerService {
  Future<void> dial(String number, {String? label});
}

class DemoCall {
  const DemoCall({required this.number, this.label, required this.at});

  final String number;
  final String? label;
  final DateTime at;
}

/// Records the call and lets the UI show a fake call sheet. Never dials.
/// It deliberately has no dependency on any telephony or launcher package.
class DemoDialer implements DialerService {
  DemoDialer({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _controller = StreamController<DemoCall>.broadcast();
  final _history = <DemoCall>[];

  Stream<DemoCall> get calls => _controller.stream;
  List<DemoCall> get history => List.unmodifiable(_history);

  @override
  Future<void> dial(String number, {String? label}) async {
    final call = DemoCall(number: number, label: label, at: _clock());
    _history.add(call);
    _controller.add(call);
  }

  void dispose() => _controller.close();
}

/// Opens the phone dialer with the number via a `tel:` link (live profile).
class UrlLauncherDialer implements DialerService {
  const UrlLauncherDialer();

  @override
  Future<void> dial(String number, {String? label}) async {
    final uri = Uri(scheme: 'tel', path: number);
    if (!await launchUrl(uri)) {
      throw StateError('Could not open the phone dialer.');
    }
  }
}
