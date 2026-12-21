import 'package:atg/core/services/realtime_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a job channel echoes to the sender, so one phone can show its own bot',
    () {
      // Phase 7a: with `self: false` the presenter's bot sent the mechanic's
      // positions but the client map on the same phone never got them (marker
      // still, ETA frozen, "Signal lost"). The role filter in the providers
      // drops a device's own echoes, so two phones are unaffected.
      expect(realtimeChannelOptions.self, isTrue);
      expect(realtimeChannelOptions.ack, isFalse);
    },
  );
}
