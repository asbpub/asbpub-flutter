import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import '../network/api_client.dart';

/// Provides the initialized Supabase client (may be null in headless tests).
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

/// Provides the shared Dio-based API client wired to the current Supabase JWT.
final apiClientProvider = Provider<AsbApiClient>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return AsbApiClient(
    accessTokenProvider: () => supabase?.auth.currentSession?.accessToken,
    isTokenExpired: () {
      final session = supabase?.auth.currentSession;
      if (session == null) return false;
      final exp = session.expiresAt;
      if (exp == null) return session.isExpired;
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return session.isExpired || exp <= nowSec + 60;
    },
    refreshAccessToken: () async {
      if (supabase == null) return null;
      try {
        final res = await supabase.auth.refreshSession();
        return res.session?.accessToken ??
            supabase.auth.currentSession?.accessToken;
      } catch (_) {
        return supabase.auth.currentSession?.accessToken;
      }
    },
  );
});

/// Provides the singleton local Drift SQLite database.
final appDatabaseProvider = Provider<AsbDatabase>((ref) {
  final db = AsbDatabase();
  ref.onDispose(db.close);
  return db;
});
