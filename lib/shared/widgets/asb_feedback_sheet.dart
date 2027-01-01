import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/core_providers.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../features/auth/auth_provider.dart';
import 'asb_adaptive_sheet.dart';
import 'asb_close_button.dart';
import 'asb_icons.dart';
import 'asb_text_context_menu.dart';
import 'asb_toast.dart';

/// Opens the approved «پیشنهاد شما و گزارش مشکل» sheet (bottom sheet on
/// mobile, centered dialog on desktop). Works cleanly for guests too so login
/// bugs can always be reported.
Future<void> showAsbFeedbackSheet(
  BuildContext context,
  WidgetRef ref, {
  String? currentRoute,
}) {
  return showAsbAdaptiveSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    desktopMaxWidth: 480.0,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (_) => AsbFeedbackSheet(currentRoute: currentRoute),
  );
}

enum AsbFeedbackKind {
  suggestion('suggestion', 'پیشنهاد و بهبود'),
  bug('bug', 'گزارش مشکل'),
  typo('typo', 'غلط املایی یا تایپی');

  const AsbFeedbackKind(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

class AsbFeedbackSheet extends ConsumerStatefulWidget {
  const AsbFeedbackSheet({super.key, this.currentRoute});

  final String? currentRoute;

  @override
  ConsumerState<AsbFeedbackSheet> createState() => _AsbFeedbackSheetState();
}

class _AsbFeedbackSheetState extends ConsumerState<AsbFeedbackSheet> {
  final _messageCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  AsbFeedbackKind _kind = AsbFeedbackKind.suggestion;
  bool _submitting = false;
  String? _status;
  bool _isError = false;

  @override
  void dispose() {
    _messageCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  String _platformName() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      _ => 'app',
    };
  }

  Future<void> _submit() async {
    final msg = _messageCtrl.text.trim();
    if (msg.length < 5) {
      setState(() {
        _isError = true;
        _status = 'لطفاً شرح پیام خود را دست‌کم در ۵ نویسه بنویسید.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _status = null;
      _isError = false;
    });

    try {
      final auth = ref.read(authProvider);
      final token = ref.read(supabaseClientProvider)?.auth.currentSession?.accessToken;
      final api = ref.read(apiClientProvider);

      final headers = <String, String>{};
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final resp = await api.dio.post<Map<String, dynamic>>(
        '${AppConfig.apiBaseUrl}/feedback',
        data: <String, dynamic>{
          'kind': _kind.apiValue,
          'message': msg,
          'contact': auth.isLoggedIn ? '' : _contactCtrl.text.trim(),
          'platform': _platformName(),
          'appVersion': '$kCurrentAppVersionName+$kCurrentAppVersionCode',
          'route': widget.currentRoute ?? '',
        },
        options: Options(
          contentType: Headers.jsonContentType,
          headers: headers.isEmpty ? null : headers,
        ),
      );

      final data = resp.data ?? const <String, dynamic>{};
      if (resp.statusCode != null &&
          resp.statusCode! >= 200 &&
          resp.statusCode! < 300 &&
          data['ok'] == true) {
        if (!mounted) return;
        Navigator.of(context).pop();
        showAsbToast(context, 'پیام شما ثبت شد. سپاسگزاریم.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _isError = true;
        _status = (data['error']?.toString().isNotEmpty == true)
            ? data['error'].toString()
            : 'ارسال پیام انجام نشد. لطفاً دوباره تلاش کنید.';
      });
    } on DioException catch (e) {
      final body = e.response?.data;
      final serverErr = body is Map ? body['error']?.toString() : null;
      if (!mounted) return;
      setState(() {
        _isError = true;
        _status = (serverErr != null && serverErr.isNotEmpty)
            ? serverErr
            : 'خطا در برقراری ارتباط. لطفاً دوباره تلاش کنید.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _status = 'خطا در برقراری ارتباط. لطفاً دوباره تلاش کنید.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        shape: isDesktopNative
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.border),
              )
            : const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          bottom: !isDesktopNative,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              isDesktopNative ? 18 : 12,
              20,
              bottomInset + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isDesktopNative) ...[
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.border,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const AsbSvgIcon(
                        AsbIcons.flag,
                        size: 20,
                        color: AsbColors.ochre,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'پیشنهاد شما و گزارش مشکل',
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      AsbCloseButton(
                        color: palette.textSecondary,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'اگر در برنامه یا وبگاه خطایی دیده‌اید یا پیشنهادی برای بهتر شدن آن دارید، با ما در میان بگذارید.',
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 13.8,
                      height: 1.8,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in AsbFeedbackKind.values)
                        Material(
                          color: _kind == k
                              ? AsbColors.ochre.withValues(alpha: 0.14)
                              : palette.body,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => setState(() => _kind = k),
                            borderRadius: BorderRadius.circular(999),
                            hoverColor: AsbColors.ochre.withValues(alpha: 0.10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: _kind == k
                                      ? AsbColors.ochre
                                      : palette.border,
                                ),
                              ),
                              child: Text(
                                k.label,
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13,
                                  fontWeight: _kind == k
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _kind == k
                                      ? AsbColors.ochre
                                      : palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'پیام شما',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _messageCtrl,
                    contextMenuBuilder: buildAsbTextContextMenu,
                    textDirection: TextDirection.rtl,
                    minLines: 4,
                    maxLines: 6,
                    maxLength: 2000,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14.2,
                      color: palette.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'شرح پیشنهاد یا مشکل خود را بنویسید…',
                      hintStyle: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 13.8,
                        color: palette.textSecondary.withValues(alpha: 0.65),
                      ),
                      counterText: '',
                      filled: true,
                      fillColor: palette.body,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: palette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: palette.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AsbColors.ochre),
                      ),
                    ),
                  ),
                  if (!auth.isLoggedIn) ...[
                    const SizedBox(height: 12),
                    Text(
                      'ایمیل یا شناسه‌ی تلگرام (اختیاری، برای پاسخ)',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _contactCtrl,
                      contextMenuBuilder: buildAsbTextContextMenu,
                      textDirection: TextDirection.rtl,
                      maxLength: 160,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 14.2,
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'مثلاً name@example.com یا @id',
                        hintStyle: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 13.8,
                          color: palette.textSecondary.withValues(alpha: 0.65),
                        ),
                        counterText: '',
                        filled: true,
                        fillColor: palette.body,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AsbColors.ochre),
                        ),
                      ),
                    ),
                  ],
                  if (_status != null && _status!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      _status!,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13,
                        color: _isError ? AsbColors.danger : AsbColors.ochre,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submitting ? null : () => unawaited(_submit()),
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'ارسال پیام',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
