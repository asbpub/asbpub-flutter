import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_provider.dart';

/// Reference-counted controller for Android `WindowManager.LayoutParams.FLAG_SECURE`.
///
/// Screens that render unlocked premium prose call [setProtected] on entry and
/// release on exit/dispose, ensuring `FLAG_SECURE` stays active as long as at
/// least one protected view is mounted and clears cleanly when the last leaves.
abstract final class AsbScreenSecurity {
  static const MethodChannel _barsChannel =
      MethodChannel('ir.asbpub.app/system_bars');

  static final Set<Object> _activeOwners = <Object>{};
  static bool _isSecure = false;

  static bool get isCurrentlySecure => _isSecure;

  static Future<void> setProtected(Object owner, bool protected) async {
    if (protected) {
      _activeOwners.add(owner);
    } else {
      _activeOwners.remove(owner);
    }
    final nextSecure = _activeOwners.isNotEmpty;
    if (nextSecure == _isSecure) return;
    _isSecure = nextSecure;
    try {
      await _barsChannel.invokeMethod<void>('setSecureScreen', {
        'secure': nextSecure,
      });
    } catch (_) {}
  }

  /// Returns `true` ONLY for full `site_admins` (`isAdmin`), never for
  /// `site_readers` (`accessType == 'reader'`) or regular buyers.
  static Future<bool> isAdminExempt(
    String? uid, {
    String? knownAccessType,
  }) async {
    if (knownAccessType == 'admin') return true;
    if (uid == null || uid.isEmpty) return false;
    if (AsbRoleCache.isKnownAdmin(uid)) return true;
    if (knownAccessType == 'reader') return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedAdmin = prefs.getBool('asb_is_admin_v1_$uid') ?? false;
      if (cachedAdmin) {
        AsbRoleCache.setKnownAdmin(uid, true);
        return true;
      }
    } catch (_) {}
    return false;
  }

  @visibleForTesting
  static void resetForTest() {
    _activeOwners.clear();
    _isSecure = false;
  }
}
