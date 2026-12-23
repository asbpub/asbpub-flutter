import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/models/landing_model.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../commerce/checkout_sheet.dart';
import '../shell/desktop_top_bar.dart';

/// Arguments passed to [CustomLandingScreen] for a bespoke HTML landing page
/// hosted on a trusted Asb Publishing domain (`?embed=app`).
class AsbCustomLandingArgs {
  const AsbCustomLandingArgs({
    required this.url,
    this.title = '',
    this.fallbackRoute = '',
    this.slug = '',
    this.price = 0,
    this.specialPrice = 0,
    this.hasPaypal = false,
    this.paypalPrice,
    this.specialPaypalPrice,
    this.isPreorder = false,
    this.releaseIso = '',
  });

  final String url;
  final String title;
  final String fallbackRoute;
  final String slug;
  final int price;
  final int specialPrice;
  final bool hasPaypal;
  final double? paypalPrice;
  final double? specialPaypalPrice;
  final bool isPreorder;
  final String releaseIso;
}

/// Hosts a bespoke HTML/CSS landing page inside the native app WebView
/// (Windows WebView2, Android WebView, macOS WKWebView) with `?embed=app` so
/// website chrome is hidden and native purchase / preorder / reader actions
/// route straight into Flutter sheets and screens.
class CustomLandingScreen extends ConsumerStatefulWidget {
  const CustomLandingScreen({
    super.key,
    required this.args,
    this.onShowStandardView,
  });

  final AsbCustomLandingArgs args;
  final VoidCallback? onShowStandardView;

  @override
  ConsumerState<CustomLandingScreen> createState() =>
      _CustomLandingScreenState();
}

class _CustomLandingScreenState extends ConsumerState<CustomLandingScreen> {
  static const String _platformViewType = 'ir.asbpub.app/landing_webview';

  WebviewController? _winController;
  StreamSubscription<dynamic>? _winMsgSub;
  MethodChannel? _platformChannel;
  Uri? _resolvedUri;
  bool _booted = false;
  bool _ready = false;
  bool _failed = false;
  bool _lastIsDark = false;
  String? _errorText;

  bool get _isTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final uri = AsbLandingUrlPolicy.resolveTrustedLandingUri(
      widget.args.url,
      embed: true,
      isDark: isDark,
    );
    _resolvedUri = uri;

    if (!_booted) {
      _booted = true;
      _lastIsDark = isDark;
      if (uri == null) {
        _failed = true;
        _errorText = 'نشانیِ این صفحه معتبر نیست.';
        return;
      }
      if (_isWindows && !_isTestBinding) {
        unawaited(_initWindowsWebView(uri, isDark: isDark));
      } else if (!_isAndroid && !_isMacOS) {
        _failed = true;
        _errorText = 'نمایش صفحه‌ی اختصاصی روی این دستگاه در دسترس نیست.';
      }
    } else if (isDark != _lastIsDark) {
      _lastIsDark = isDark;
      _syncTheme(isDark);
    }
  }

  void _syncTheme(bool isDark) {
    if (_isWindows && _ready) {
      unawaited(
        _winController?.executeScript(
          'window.asbSetEmbedTheme && window.asbSetEmbedTheme(${isDark ? 'true' : 'false'});',
        ),
      );
    } else if (_platformChannel != null) {
      unawaited(
        _platformChannel!.invokeMethod<void>(
          'setTheme',
          <String, Object>{'dark': isDark},
        ),
      );
    }
  }

  Future<void> _initWindowsWebView(Uri uri, {required bool isDark}) async {
    try {
      final version = await WebviewController.getWebViewVersion();
      if (!mounted) return;
      if (version == null || version.isEmpty) {
        setState(() {
          _failed = true;
          _errorText =
              'موتور نمایشگر وب (WebView2) روی این سیستم نصب نیست.';
        });
        return;
      }

      final webview = WebviewController();
      await webview.initialize();
      if (!mounted) {
        await webview.dispose();
        return;
      }

      await webview.setBackgroundColor(
        isDark ? AsbColors.darkBody : AsbColors.lightBody,
      );
      await webview.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);

      _winMsgSub = webview.webMessage.listen((raw) {
        final action = AsbLandingAction.tryParse(raw);
        if (action != null && mounted) {
          unawaited(_handleBridgeAction(action));
        }
      });

      await webview.loadUrl(uri.toString());
      if (!mounted) {
        await _winMsgSub?.cancel();
        await webview.dispose();
        return;
      }

      setState(() {
        _winController = webview;
        _ready = true;
        _failed = false;
      });
    } catch (e) {
      debugPrint('[AsbCustomLanding] WebView2 init failed: $e');
      if (mounted) {
        setState(() {
          _failed = true;
          _errorText = 'بارگذاری صفحه‌ی اختصاصی انجام نشد.';
        });
      }
    }
  }

  void _onPlatformViewCreated(int id) {
    final channel = MethodChannel('${_platformViewType}_$id');
    _platformChannel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted) return;
      switch (call.method) {
        case 'onAction':
          final action = AsbLandingAction.tryParse(call.arguments);
          if (action != null) {
            await _handleBridgeAction(action);
          }
          break;
        case 'onLoaded':
          if (mounted) {
            setState(() {
              _ready = true;
              _failed = false;
            });
          }
          break;
        case 'onLoadError':
          if (mounted) {
            setState(() {
              _failed = true;
              _errorText = 'بارگذاری صفحه‌ی اختصاصی انجام نشد.';
            });
          }
          break;
      }
    });
  }

  Future<void> _handleBridgeAction(AsbLandingAction action) async {
    if (!mounted) return;
    final targetSlug =
        action.slug.isNotEmpty ? action.slug : widget.args.slug.trim();

    switch (action.action) {
      case 'buy':
      case 'preorder':
        await _openCheckout(
          slug: targetSlug,
          isPreorder: action.action == 'preorder' || widget.args.isPreorder,
        );
        break;
      case 'read':
        if (targetSlug.isNotEmpty) {
          context.push('/reader/${Uri.encodeComponent(targetSlug)}');
        }
        break;
      case 'open_work':
        if (targetSlug.isNotEmpty) {
          context.push('/work/${Uri.encodeComponent(targetSlug)}?standard=1');
        }
        break;
      case 'open_series':
        if (targetSlug.isNotEmpty) {
          context.push('/series/${Uri.encodeComponent(targetSlug)}');
        }
        break;
      case 'open_url':
        final target = Uri.tryParse(action.url);
        if (target != null &&
            (target.scheme == 'https' || target.scheme == 'http')) {
          await launchUrl(target, mode: LaunchMode.externalApplication);
        }
        break;
      case 'close':
        if (Navigator.of(context).canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
        break;
    }
  }

  Future<void> _openCheckout({
    required String slug,
    required bool isPreorder,
  }) async {
    if (slug.isEmpty) return;
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }

    var title = widget.args.title;
    var price = widget.args.price;
    final specialPrice = widget.args.specialPrice;
    var hasPaypal = widget.args.hasPaypal;
    var paypalPrice = widget.args.paypalPrice;
    final specialPaypalPrice = widget.args.specialPaypalPrice;

    if (slug != widget.args.slug || price <= 0) {
      final preorderItem = ref.read(preorderProvider).valueOrNull?.bySlug(slug);
      if (preorderItem != null) {
        title = preorderItem.title;
        price = preorderItem.effectivePreorderPrice;
        hasPaypal = preorderItem.paypal;
        paypalPrice = preorderItem.paypalPrice;
      } else {
        for (final book in ref.read(catalogProvider).books) {
          if (book.slug == slug) {
            title = book.title;
            price = isPreorder && book.preorderPrice > 0
                ? book.preorderPrice
                : book.price;
            hasPaypal = book.paypal;
            paypalPrice = book.paypalPrice;
            break;
          }
        }
      }
    }

    if (!mounted || price <= 0) return;
    await showAsbAdaptiveSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.asb.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CheckoutSheet(
        slug: slug,
        title: title.isNotEmpty ? title : 'اثر',
        price: price,
        specialPrice: specialPrice,
        hasPaypal: hasPaypal,
        paypalPrice: paypalPrice,
        specialPaypalPrice: specialPaypalPrice,
        returnTo: isPreorder ? '/preorder/$slug' : '/work/$slug',
      ),
    );
  }

  void _openStandardView() {
    if (widget.onShowStandardView != null) {
      widget.onShowStandardView!();
      return;
    }
    final raw = widget.args.fallbackRoute.trim();
    if (raw.isNotEmpty) {
      final sep = raw.contains('?') ? '&' : '?';
      final next = raw.contains('standard=1') ? raw : '$raw${sep}standard=1';
      context.pushReplacement(next);
      return;
    }
    if (widget.args.slug.isNotEmpty) {
      context.pushReplacement(
        '/work/${Uri.encodeComponent(widget.args.slug)}?standard=1',
      );
      return;
    }
    if (Navigator.of(context).canPop()) {
      context.pop();
    }
  }

  @override
  void dispose() {
    unawaited(_winMsgSub?.cancel());
    final ctrl = _winController;
    _winController = null;
    if (ctrl != null) {
      unawaited(ctrl.dispose());
    }
    _platformChannel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final topInset = asbDesktopHeaderTopInset(context);
    final showFallback = _failed || _isTestBinding || _resolvedUri == null;

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: Stack(
        children: [
          Positioned.fill(
            top: topInset,
            child: showFallback
                ? _buildFallbackView(context, palette)
                : _buildEmbeddedWebView(),
          ),
          if (!showFallback && !_ready)
            Positioned.fill(
              top: topInset,
              child: ColoredBox(
                color: palette.body,
                child: const Center(
                  child: CircularProgressIndicator(color: AsbColors.ochre),
                ),
              ),
            ),
          if (widget.onShowStandardView != null ||
              widget.args.fallbackRoute.isNotEmpty ||
              widget.args.slug.isNotEmpty)
            PositionedDirectional(
              top: topInset + 10,
              start: 14,
              child: Material(
                color: palette.surface.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: _openStandardView,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      'نمای استاندارد',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmbeddedWebView() {
    final uri = _resolvedUri;
    if (uri == null) return const SizedBox.shrink();

    if (_isWindows) {
      final ctrl = _winController;
      if (ctrl == null || !_ready) return const SizedBox.shrink();
      return Webview(ctrl);
    }

    final creationParams = <String, Object>{
      'url': uri.toString(),
      'dark': _lastIsDark,
    };

    if (_isAndroid) {
      return AndroidView(
        viewType: _platformViewType,
        creationParams: creationParams,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onPlatformViewCreated,
      );
    }

    if (_isMacOS) {
      return AppKitView(
        viewType: _platformViewType,
        creationParams: creationParams,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onPlatformViewCreated,
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildFallbackView(BuildContext context, AsbPalette palette) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.args.title.isNotEmpty
                    ? widget.args.title
                    : 'صفحه‌ی اختصاصی',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _errorText ??
                    'نمای اختصاصی روی این محیط در دسترس نیست؛ می‌توانید نمای استاندارد را ببینید.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 14,
                  height: 1.8,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: _openStandardView,
                    child: const Text('نمای استاندارد'),
                  ),
                  if (_resolvedUri != null)
                    OutlinedButton(
                      onPressed: () => launchUrl(
                        _resolvedUri!,
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Text('باز کردن در مرورگر'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
