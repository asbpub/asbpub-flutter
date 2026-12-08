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
  );
});

/// Provides the singleton local Drift SQLite database.
final appDatabaseProvider = Provider<AsbDatabase>((ref) {
  final db = AsbDatabase();
  ref.onDispose(db.close);
  return db;
});
