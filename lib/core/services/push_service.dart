import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../providers/core_providers.dart';

/// Native push notification registration client matching `/api/push/*` routes.
class PushSubscriptionService {
  PushSubscriptionService(this.api);

  final AsbApiClient api;

  Future<bool> registerToken(String fcmToken) async {
    if (fcmToken.trim().isEmpty) return false;
    try {
      await api.postApi(
        '/push/subscribe',
        data: {
          'token': fcmToken.trim(),
          'platform': 'android-flutter',
        },
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unregisterToken(String fcmToken) async {
    if (fcmToken.trim().isEmpty) return false;
    try {
      await api.postApi(
        '/push/unsubscribe',
        data: {'token': fcmToken.trim()},
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

final pushServiceProvider = Provider<PushSubscriptionService>((ref) {
  return PushSubscriptionService(ref.watch(apiClientProvider));
});
