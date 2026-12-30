import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

class WatchSyncClient {
  WatchSyncClient({WatchConnectivity? watch})
    : _watch = watch ?? WatchConnectivity();

  final WatchConnectivity _watch;

  Future<void> sendLogSet({String? exerciseKey, int? reps}) async {
    final isReachable = await _watch.isReachable;
    if (!isReachable) {
      throw StateError('Phone is not reachable');
    }

    final payload = <String, dynamic>{
      'action': 'log_set',
      if (exerciseKey != null && exerciseKey.isNotEmpty)
        'exercise_key': exerciseKey,
      if (reps != null && reps > 0) 'reps': reps,
    };
    await _watch.sendMessage(payload);
  }
}

final watchSyncClientProvider = Provider<WatchSyncClient>((ref) {
  return WatchSyncClient();
});
