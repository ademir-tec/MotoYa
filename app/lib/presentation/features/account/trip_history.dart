import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/core/local_store.dart';
import 'package:motoya/composition/features/account/account_record_source.dart';
import 'package:motoya/domain/features/account/trip_history.dart';

/// "Mis viajes", newest first. With the server, the passenger's trips in

/// Firestore (the last 50); in the demo, kept on this phone.

class TripHistoryController extends Notifier<List<TripRecord>> {
  static const _key = 'trip_history';

  static const _kept = 50;

  @override
  List<TripRecord> build() {
    final records = ref.watch(accountRecordSourceProvider);

    if (records.enabled) {
      final subscription = records.history().listen(
        (trips) => state = trips,
        onError: (Object _) {},
      );

      ref.onDispose(subscription.cancel);

      return const [];
    }

    final raw = ref.watch(localStoreProvider).read(_key);

    if (raw == null) return const [];

    try {
      return [
        for (final j in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          ?TripRecord.fromJson(j),
      ];
    } on Object {
      return const [];
    }
  }

  /// The trip that just ended; the server's list replaces it when it comes.

  void add(TripRecord record) {
    state = [record, ...state];

    _save();
  }

  void rateLatest(int stars) {
    if (state.isEmpty) return;

    state = [state.first.withStars(stars), ...state.skip(1)];

    _save();
  }

  /// Signing out forgets the demo's history on this phone.

  void clear() {
    state = const [];

    ref.read(localStoreProvider).remove(_key);
  }

  void _save() {
    if (ref.read(accountRecordSourceProvider).enabled) return;

    ref
        .read(localStoreProvider)
        .write(
          _key,

          jsonEncode([for (final t in state.take(_kept)) t.toJson()]),
        );
  }
}
