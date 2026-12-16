import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/log.dart';

/// Loads once, reloads on every change to the table, and reloads again when
/// the Realtime subscription is confirmed (a row written while Realtime was
/// still connecting would be missed otherwise; see D-016). If Realtime
/// cannot connect, a slow timer keeps the data fresh.
Stream<T> watchPostgres<T>({
  required SupabaseClient client,
  String tag = 'request',
  required String channel,
  required String table,
  required String filterColumn,
  required String filterValue,
  required Future<T> Function() load,
}) {
  late final StreamController<T> controller;
  RealtimeChannel? realtime;
  Timer? fallback;

  Future<void> reload() async {
    try {
      final value = await load();
      if (!controller.isClosed) controller.add(value);
    } on Object catch (e) {
      log(tag, '$table load failed: ${e.runtimeType}');
      if (!controller.isClosed) controller.addError(e);
    }
  }

  controller = StreamController<T>(
    onListen: () {
      reload();
      realtime = client
          .channel(channel)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: filterColumn,
              value: filterValue,
            ),
            callback: (_) => reload(),
          )
          .subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              fallback?.cancel();
              fallback = null;
              reload();
            } else if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut) {
              fallback ??= Timer.periodic(
                const Duration(seconds: 4),
                (_) => reload(),
              );
            }
          });
    },
    onCancel: () async {
      fallback?.cancel();
      final c = realtime;
      if (c != null) await client.removeChannel(c);
    },
  );
  return controller.stream;
}
