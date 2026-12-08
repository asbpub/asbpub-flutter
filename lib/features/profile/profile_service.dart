import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/network/api_client.dart';
import '../../core/providers/core_providers.dart';

class UserOrderRecord {
  const UserOrderRecord({
    required this.orderCode,
    required this.status,
    required this.totalAmount,
    required this.provider,
    required this.createdAt,
    this.slug = '',
  });

  final String orderCode;
  final String status;
  final int totalAmount;
  final String provider;
  final String createdAt;
  final String slug;

  String get statusLabel => switch (status.toLowerCase()) {
        'approved' || 'paid' || 'completed' => 'تأییدشده',
        'pending' => 'در انتظار تأیید',
        'cancelled' || 'canceled' => 'لغوشده',
        'rejected' || 'failed' => 'ناموفق',
        _ => status,
      };

  factory UserOrderRecord.fromJson(Map<String, dynamic> json) {
    var slug = '';
    final items = json['order_items'];
    if (items is List && items.isNotEmpty && items.first is Map) {
      slug = (items.first['content_slug'] ?? '').toString();
    }
    return UserOrderRecord(
      orderCode: (json['order_code'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      totalAmount: json['total_amount'] is num
          ? (json['total_amount'] as num).round()
          : 0,
      provider: (json['provider'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      slug: slug,
    );
  }
}

class ProfileService {
  ProfileService({required this.api, required this.supabase});

  final AsbApiClient api;
  final SupabaseClient? supabase;

  Future<bool> updateDisplayName(String fullName) async {
    final client = supabase;
    if (client == null || client.auth.currentUser == null) return false;
    await client.auth.updateUser(
      UserAttributes(data: {'full_name': fullName.trim()}),
    );
    return true;
  }

  Future<List<UserOrderRecord>> fetchOrders() async {
    final client = supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return const [];
    try {
      final rows = await client
          .from('orders')
          .select(
            'order_code,status,total_amount,provider,created_at,order_items(content_slug)',
          )
          .eq('user_id', user.id)
          .order('created_at', ascending: false);
      return (rows as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(UserOrderRecord.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<bool> fetchNewsletterStatus() async {
    try {
      final res = await api.getApi('/newsletter/status');
      return res['subscribed'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> toggleNewsletter(bool subscribe) async {
    final res = await api.postApi(
      '/newsletter/toggle',
      data: {'subscribed': subscribe},
    );
    return res['subscribed'] == true;
  }
}

final profileServiceProvider = Provider<ProfileService>((ref) {
  return ProfileService(
    api: ref.watch(apiClientProvider),
    supabase: ref.watch(supabaseClientProvider),
  );
});
