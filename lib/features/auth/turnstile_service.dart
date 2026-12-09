import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TurnstileException implements Exception {
  const TurnstileException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Obtains a Cloudflare Turnstile token via the native Android WebView bridge
/// bound to `https://www.asbpub.ir/` (sitekey `0x4AAAAAAD458RlLbsbXZwcg`).
class TurnstileService {
  const TurnstileService();

  static const MethodChannel _channel = MethodChannel('ir.asbpub.app/turnstile');

  Future<String> getToken({bool isDark = false}) async {
    try {
      final token = await _channel.invokeMethod<String>(
        'getToken',
        {'dark': isDark},
      );
      if (token == null || token.trim().isEmpty) {
        throw const TurnstileException(
          'EMPTY_TOKEN',
          'تأیید امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و دوباره تلاش کنید.',
        );
      }
      return token.trim();
    } on PlatformException catch (e) {
      if (e.code == 'CANCELLED') {
        throw const TurnstileException(
          'CANCELLED',
          'تأیید امنیتی لغو شد.',
        );
      }
      if (e.code == 'TIMEOUT') {
        throw const TurnstileException(
          'TIMEOUT',
          'بررسی امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و صفحه را تازه کنید.',
        );
      }
      throw const TurnstileException(
        'TURNSTILE_ERROR',
        'تأیید امنیتی ناموفق بود. لطفاً دوباره تلاش کنید.',
      );
    } on MissingPluginException {
      throw const TurnstileException(
        'UNAVAILABLE',
        'تأیید امنیتی در این محیط در دسترس نیست.',
      );
    }
  }
}

final turnstileServiceProvider = Provider<TurnstileService>(
  (_) => const TurnstileService(),
);
