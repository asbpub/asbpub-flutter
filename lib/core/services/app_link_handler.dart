import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

class AsbAppLinkResult {
  const AsbAppLinkResult({
    required this.routePath,
    this.toastMessage,
    this.toastIsError = false,
    this.refreshOwnership = false,
    this.showTipThanks = false,
    this.showPurchaseThanks = false,
    this.showGiftSuccess = false,
  });

  final String routePath;
  final String? toastMessage;
  final bool toastIsError;
  final bool refreshOwnership;
  final bool showTipThanks;
  final bool showPurchaseThanks;
  final bool showGiftSuccess;
}

/// Maps incoming `https://www.asbpub.ir/...` Universal / App Links and BitPay
/// return URLs into clean in-app [GoRouter] locations + feedback toasts.
class AsbAppLinkHandler {
  AppLinks? _appLinks;
  StreamSubscription<Uri>? _sub;

  static const Set<String> _sectionSlugs = {
    'short-story',
    'flash-fiction',
    'novelette',
    'novel',
    'non-fiction',
  };

  static const Set<String> _staticRoutes = {
    '/categories',
    '/search',
    '/library',
    '/profile',
    '/notifications',
    '/tags',
    '/latest',
    '/magazine',
    '/creators',
    '/about',
    '/collab',
    '/support',
    '/privacy',
    '/terms',
    '/contact',
    '/gift',
  };

  /// Browser-only Asb routes (download / app landing / desk / API) that must
  /// never open inside Flutter and should be forwarded to the external browser.
  static bool isExternalOnlyUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return false;
    if (host == 'dl.asbpub.ir') return true;
    if (host != 'www.asbpub.org' &&
        host != 'asbpub.org' &&
        host != 'www.asbpub.ir' &&
        host != 'asbpub.ir') {
      return false;
    }

    var path = uri.path.trim().toLowerCase();
    if (path.endsWith('.html')) {
      path = path.substring(0, path.length - 5);
    }
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path == '/app' ||
        path.startsWith('/app/') ||
        path == '/download' ||
        path.startsWith('/download/') ||
        path == '/creators-desk' ||
        path.startsWith('/creators-desk/') ||
        path == '/admin' ||
        path.startsWith('/admin/') ||
        path == '/api' ||
        path.startsWith('/api/') ||
        path.startsWith('/.well-known');
  }

  static AsbAppLinkResult? resolveUri(Uri uri) {
    var effectiveUri = uri;
    var scheme = effectiveUri.scheme.toLowerCase();
    if (scheme == 'asbpub') {
      final rawHost = effectiveUri.host.trim();
      final lowerHost = rawHost.toLowerCase();
      final isWrapperHost = lowerHost.isEmpty ||
          lowerHost == 'open' ||
          lowerHost == 'app' ||
          lowerHost == 'www.asbpub.org' ||
          lowerHost == 'asbpub.org' ||
          lowerHost == 'www.asbpub.ir' ||
          lowerHost == 'asbpub.ir';
      var normalizedPath = isWrapperHost
          ? effectiveUri.path.trim()
          : '/$rawHost${effectiveUri.path.trim()}';
      if (normalizedPath.isEmpty) {
        normalizedPath = '/';
      } else if (!normalizedPath.startsWith('/')) {
        normalizedPath = '/$normalizedPath';
      }
      effectiveUri = Uri(
        scheme: 'https',
        host: 'www.asbpub.org',
        path: normalizedPath,
        query: effectiveUri.hasQuery ? effectiveUri.query : null,
        fragment: effectiveUri.fragment.isEmpty ? null : effectiveUri.fragment,
      );
      scheme = 'https';
    }
    final host = effectiveUri.host.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    if (host != 'www.asbpub.org' &&
        host != 'asbpub.org' &&
        host != 'www.asbpub.ir' &&
        host != 'asbpub.ir') {
      return null;
    }
    if (isExternalOnlyUri(effectiveUri)) return null;

    // Normalize path: strip `.html`, optional `/main` prefix, and trailing `/` (except root).
    var path = effectiveUri.path.trim();
    if (path.isEmpty) path = '/';
    if (path.endsWith('.html')) {
      path = path.substring(0, path.length - 5);
    }
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path == '/index') path = '/';
    if (path == '/main/latest') path = '/latest';
    if (path == '/main') {
      path = '/';
    } else if (path.startsWith('/main/')) {
      path = path.substring(5);
    }
    if (path == '/api' || path.startsWith('/api/')) {
      return null;
    }

    // Detect BitPay payment or tip return parameters.
    final qp = effectiveUri.queryParameters;
    final paymentParam = (qp['payment'] ?? qp['status'] ?? '').toLowerCase();
    final tipParam = (qp['tip'] ?? '').toLowerCase();
    String? toastMessage;
    var toastIsError = false;
    var refreshOwnership = false;
    var showTipThanks = false;
    var showPurchaseThanks = false;
    var showGiftSuccess = false;

    if (paymentParam == 'gift_success') {
      showGiftSuccess = true;
    } else if (paymentParam == 'success' || paymentParam == 'paid' || paymentParam == 'ok') {
      refreshOwnership = true;
      showPurchaseThanks = true;
    } else if (paymentParam == 'failed' || paymentParam == 'cancel' || paymentParam == 'cancelled') {
      toastMessage = 'پرداخت کامل نشد یا لغو شد.';
      toastIsError = true;
    } else if (tipParam == 'thanks' || tipParam == 'success' || tipParam == 'paid') {
      showTipThanks = true;
    } else if (tipParam == 'failed' || tipParam == 'cancel' || tipParam == 'cancelled') {
      toastMessage = 'پرداخت حمایتی کامل نشد.';
      toastIsError = true;
    }

    // Resolve GoRouter path
    var targetPath = '/';
    String safeDecodeSeg(String s) {
      try {
        return Uri.decodeComponent(s);
      } catch (_) {
        return s;
      }
    }

    final segs = path
        .split('/')
        .where((s) => s.isNotEmpty)
        .map(safeDecodeSeg)
        .toList(growable: false);
    final giftCode = (qp['code'] ?? qp['gift'] ?? '').trim();

    if (path == '/') {
      targetPath = '/';
    } else if (path == '/gift' && giftCode.isNotEmpty) {
      targetPath = '/gift/${Uri.encodeComponent(giftCode)}';
    } else if (path == '/library' && (qp['gift'] ?? '').trim().isNotEmpty) {
      targetPath = '/gift/${Uri.encodeComponent(qp['gift']!.trim())}';
    } else if (path == '/library' && (qp['view'] ?? '').trim().isNotEmpty) {
      targetPath = '/library?view=${Uri.encodeComponent(qp['view']!.trim())}';
    } else if (_staticRoutes.contains(path)) {
      targetPath = path;
    } else if (segs.length == 1 && _sectionSlugs.contains(segs.first)) {
      targetPath = '/${segs.first}';
    } else if (segs.length >= 2 &&
        (segs.first == 'category' ||
            segs.first == 'series' ||
            segs.first == 'creators' ||
            segs.first == 'gift' ||
            segs.first == 'preorder' ||
            segs.first == 'work' ||
            segs.first == 'reader')) {
      targetPath = '/${segs[0]}/${Uri.encodeComponent(segs[1])}';
    } else if (segs.length == 3 && _sectionSlugs.contains(segs.first)) {
      // Canonical site work URL: /:section/:creator/:slug
      targetPath =
          '/${segs[0]}/${Uri.encodeComponent(segs[1])}/${Uri.encodeComponent(segs[2])}';
    } else if (segs.length >= 4 && _sectionSlugs.contains(segs.first)) {
      // Legacy folder work URL: /:section/.../:creator/:slug
      targetPath =
          '/${segs.first}/${Uri.encodeComponent(segs[segs.length - 2])}/${Uri.encodeComponent(segs.last)}';
    } else if (segs.isNotEmpty && segs.first == 'magazine' && segs.length >= 2) {
      targetPath = '/work/${Uri.encodeComponent(segs.last)}';
    } else if (path.startsWith('/payment')) {
      targetPath = '/library';
    } else if (segs.isNotEmpty && segs.first == 'support') {
      targetPath = '/support';
    }

    // Preserve `#reader` on canonical or legacy story links by jumping straight to ReaderScreen!
    if (uri.fragment.trim().toLowerCase() == 'reader') {
      if (segs.length >= 3 && _sectionSlugs.contains(segs.first)) {
        targetPath = '/reader/${Uri.encodeComponent(segs.last)}';
      } else if (segs.length >= 2 &&
          (segs.first == 'work' || segs.first == 'reader')) {
        targetPath = '/reader/${Uri.encodeComponent(segs[1])}';
      }
    }

    // Preserve `#comments` / `?section=comments` on work routes.
    final wantsComments = uri.fragment.trim().toLowerCase() == 'comments' ||
        (qp['section'] ?? '').trim().toLowerCase() == 'comments';
    if (wantsComments &&
        ((segs.length >= 3 && _sectionSlugs.contains(segs.first)) ||
            (segs.length >= 2 && segs.first == 'work'))) {
      targetPath = '$targetPath?section=comments';
    }

    return AsbAppLinkResult(
      routePath: targetPath,
      toastMessage: toastMessage,
      toastIsError: toastIsError,
      refreshOwnership: refreshOwnership,
      showTipThanks: showTipThanks,
      showPurchaseThanks: showPurchaseThanks,
      showGiftSuccess: showGiftSuccess,
    );
  }

  Future<void> start({
    required void Function(AsbAppLinkResult result) onLink,
    void Function(Uri externalUri)? onExternalUri,
  }) async {
    try {
      _appLinks = AppLinks();
      final initial = await _appLinks!.getInitialLink();
      if (initial != null) {
        if (isExternalOnlyUri(initial)) {
          onExternalUri?.call(initial);
        } else {
          final resolved = resolveUri(initial);
          if (resolved != null) onLink(resolved);
        }
      }
      await _sub?.cancel();
      _sub = _appLinks!.uriLinkStream.listen(
        (uri) {
          if (isExternalOnlyUri(uri)) {
            onExternalUri?.call(uri);
          } else {
            final resolved = resolveUri(uri);
            if (resolved != null) onLink(resolved);
          }
        },
        onError: (Object e) {
          debugPrint('[AsbAppLinks] stream error: $e');
        },
      );
    } catch (e) {
      debugPrint('[AsbAppLinks] init skipped: $e');
    }
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
  }
}
