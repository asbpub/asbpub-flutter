import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/services/active_devices_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import 'asb_adaptive_sheet.dart';
import 'asb_close_button.dart';
import 'asb_confirm_dialog.dart';

const String kActiveDevicesRevokedToast = 'دسترسی این دستگاه از حساب شما قطع شد.';

String _platformBrandSvg(String platform, {required bool isDark}) {
  final p = platform.trim().toLowerCase();
  final main = isDark ? '#F5F1E8' : '#23201B';
  const accent = '#D49A00';
  final eye = isDark ? '#232323' : '#F1EDE2';

  if (p == 'windows' || p.startsWith('windows-')) {
    return '<svg viewBox="0 0 24 24" fill="none">'
        '<path d="M2.5 5.45L10.35 4.35V11.35H2.5V5.45Z" fill="$main"/>'
        '<path d="M11.65 4.18L21.5 2.75V11.35H11.65V4.18Z" fill="$accent"/>'
        '<path d="M2.5 12.65H10.35V19.65L2.5 18.55V12.65Z" fill="$main"/>'
        '<path d="M11.65 12.65H21.5V21.25L11.65 19.82V12.65Z" fill="$main"/>'
        '</svg>';
  }
  if (p == 'android' || p.startsWith('android-')) {
    return '<svg viewBox="0 0 24 24" fill="none">'
        '<line x1="7.5" y1="6.8" x2="5.4" y2="3.8" stroke="$main" stroke-width="1.6" stroke-linecap="round"/>'
        '<line x1="16.5" y1="6.8" x2="18.6" y2="3.8" stroke="$main" stroke-width="1.6" stroke-linecap="round"/>'
        '<path d="M4.5 14.2C4.5 9.95 7.85 6.5 12 6.5C16.15 6.5 19.5 9.95 19.5 14.2V16.4C19.5 17.28 18.78 18 17.9 18H6.1C5.22 18 4.5 17.28 4.5 16.4V14.2Z" fill="$accent"/>'
        '<circle cx="9.2" cy="12.6" r="1.15" fill="$eye"/>'
        '<circle cx="14.8" cy="12.6" r="1.15" fill="$eye"/>'
        '</svg>';
  }
  if (p.contains('safari')) {
    return '<svg viewBox="0 0 24 24" fill="none">'
        '<circle cx="12" cy="12" r="9" stroke="$main" stroke-width="1.6"/>'
        '<g transform="rotate(36 12 12)">'
        '<polygon points="12,5.6 14.3,12 9.7,12" fill="$accent"/>'
        '<polygon points="12,18.4 14.3,12 9.7,12" fill="$main"/>'
        '</g></svg>';
  }
  if (p == 'macos' ||
      p == 'ios' ||
      p.startsWith('macos-') ||
      p.startsWith('ios-')) {
    return '<svg viewBox="0 0 24 24" fill="none">'
        '<path d="M16.4 12.6c0-2.4 2-3.5 2-3.6-1.1-1.6-2.8-1.8-3.4-1.8-1.4-.2-2.8.8-3.5.8s-1.8-.8-3-.8C6.9 7.3 5.4 8.2 4.6 9.7c-1.7 2.9-.4 7.2 1.2 9.5.8 1.1 1.7 2.4 2.9 2.4 1.2-.1 1.6-.8 3-.8s1.8.8 3 .7c1.3 0 2.1-1.1 2.8-2.3.9-1.3 1.3-2.6 1.3-2.7-.1 0-2.4-.9-2.4-3.9z" fill="$main"/>'
        '<path d="M14.2 5.6c.6-.8 1.1-1.8 1-2.9-.9 0-2.1.6-2.7 1.4-.6.7-1.1 1.8-1 2.8 1 .1 2.1-.5 2.7-1.3z" fill="$accent"/>'
        '</svg>';
  }
  return '<svg viewBox="0 0 24 24" fill="none">'
      '<circle cx="12" cy="12" r="8.5" stroke="$main" stroke-width="1.6"/>'
      '<circle cx="12" cy="12" r="3.4" fill="$accent"/>'
      '</svg>';
}

String _relativeLastSeen(String iso) {
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return '';
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return 'همین الان';
  if (diff.inMinutes < 60) {
    return '${PersianUtils.toPersianDigits(diff.inMinutes)} دقیقه پیش';
  }
  if (diff.inHours < 24) {
    return '${PersianUtils.toPersianDigits(diff.inHours)} ساعت پیش';
  }
  if (diff.inDays == 1) return 'دیروز';
  if (diff.inDays < 30) {
    return '${PersianUtils.toPersianDigits(diff.inDays)} روز پیش';
  }
  final j = PersianUtils.toJalali(dt);
  final month = PersianUtils.jalaliMonthNames[j.month - 1];
  return PersianUtils.toPersianDigits('${j.day} $month ${j.year}');
}

/// Opens the Active Devices modal (`isLimitGate: false`) or the calm 5th-device
/// swap gate modal (`isLimitGate: true`). Returns `true` when a gate slot was
/// freed and this device successfully signed in, or `false` on cancel/dismiss.
Future<bool?> showAsbActiveDevicesModal(
  BuildContext context, {
  bool isLimitGate = false,
  List<AsbActiveDevice>? initialDevices,
}) {
  return showAsbAdaptiveSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: !isLimitGate,
    enableDrag: !isLimitGate,
    desktopMaxWidth: 500.0,
    desktopMaxHeightFactor: 0.84,
    builder: (_) => _AsbActiveDevicesSheet(
      isLimitGate: isLimitGate,
      initialDevices: initialDevices,
    ),
  );
}

class _AsbActiveDevicesSheet extends ConsumerStatefulWidget {
  const _AsbActiveDevicesSheet({
    required this.isLimitGate,
    this.initialDevices,
  });

  final bool isLimitGate;
  final List<AsbActiveDevice>? initialDevices;

  @override
  ConsumerState<_AsbActiveDevicesSheet> createState() =>
      _AsbActiveDevicesSheetState();
}

class _AsbActiveDevicesSheetState
    extends ConsumerState<_AsbActiveDevicesSheet> {
  final ScrollController _scrollController = ScrollController();
  List<AsbActiveDevice> _devices = const <AsbActiveDevice>[];
  String _currentDeviceId = '';
  bool _loading = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialDevices != null) {
      _devices = widget.initialDevices!;
    }
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final svc = ref.read(activeDevicesServiceProvider);
    final id = await svc.getOrCreateDeviceId();
    if (mounted) setState(() => _currentDeviceId = id);
    if (!widget.isLimitGate && widget.initialDevices == null) {
      if (mounted) setState(() => _loading = true);
      final list = await svc.listDevices();
      if (!mounted) return;
      if (list != null) {
        _devices = list;
        ref.read(activeDevicesProvider.notifier).setDevices(list);
      }
      setState(() => _loading = false);
    }
  }

  Future<void> _handleRevokeOne(String targetId) async {
    if (_busy) return;
    setState(() => _busy = true);
    final svc = ref.read(activeDevicesServiceProvider);
    try {
      if (widget.isLimitGate) {
        final res = await svc.swapDevice(targetId);
        if (!mounted) return;
        if (res.status == AsbDeviceCheckStatus.registered) {
          ref.read(activeDevicesProvider.notifier).setDevices(res.devices);
          Navigator.of(context).pop(true);
          return;
        }
        return;
      }
      final next = await svc.revokeDevice(targetId);
      if (!mounted) return;
      if (next != null) {
        setState(() => _devices = next);
        ref.read(activeDevicesProvider.notifier).setDevices(next);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleRevokeOthers() async {
    if (_busy) return;
    final ok = await showAsbConfirmDialog(
      context,
      message: 'از همه‌ی دستگاه‌های دیگر خارج می‌شوید؟',
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final next = await ref.read(activeDevicesServiceProvider).revokeOtherDevices();
      if (!mounted) return;
      if (next != null) {
        setState(() => _devices = next);
        ref.read(activeDevicesProvider.notifier).setDevices(next);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasOthers = _devices.any((d) => d.id != _currentDeviceId);
    final countLabel =
        '${PersianUtils.toPersianDigits(_devices.length)} از ${PersianUtils.toPersianDigits(kAsbActiveDevicesLimit)}';

    final borderColor = widget.isLimitGate
        ? AsbColors.ochre.withValues(alpha: 0.38)
        : palette.border;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: isDesktopNative
              ? BorderRadius.circular(20)
              : const BorderRadius.vertical(top: Radius.circular(20)),
          border: isDesktopNative ? Border.all(color: borderColor) : null,
        ),
        child: SafeArea(
          top: false,
          bottom: !isDesktopNative,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isDesktopNative && !widget.isLimitGate)
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  14,
                  isDesktopNative ? 14 : 12,
                  18,
                  12,
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.isLimitGate
                            ? 'ظرفیت ۴ دستگاه پُر است'
                            : 'دستگاه‌های فعال',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AsbColors.ochre.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AsbColors.ochre.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Text(
                        countLabel,
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.4,
                          fontWeight: FontWeight.w700,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                    const Spacer(),
                    AsbCloseButton(
                      color: palette.textSecondary,
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: palette.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Text(
                  widget.isLimitGate
                      ? 'برای ورود از یکی از دستگاه‌های فعال خود خارج شوید.'
                      : 'می‌توانید هم‌زمان با ۴ دستگاه به حسابتان وارد شوید.',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.8,
                    height: 1.75,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              Flexible(
                child: _loading && _devices.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: CircularProgressIndicator(color: AsbColors.ochre),
                        ),
                      )
                    : _devices.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 28,
                              horizontal: 18,
                            ),
                            child: Text(
                              'دستگاه فعالی ثبت نشده‌است.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13,
                                color: palette.textMuted,
                              ),
                            ),
                          )
                        : ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context)
                                .copyWith(scrollbars: false),
                            child: RawScrollbar(
                              controller: _scrollController,
                              scrollbarOrientation: ScrollbarOrientation.right,
                              radius: const Radius.circular(999),
                              thickness: 5,
                              crossAxisMargin: 4,
                              mainAxisMargin: 8,
                              thumbColor:
                                  AsbColors.ochre.withValues(alpha: 0.42),
                              child: ListView.separated(
                                controller: _scrollController,
                                shrinkWrap: true,
                                physics: const ClampingScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                                itemCount: _devices.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final dev = _devices[i];
                                  final isHere = !widget.isLimitGate &&
                                      _currentDeviceId.isNotEmpty &&
                                      dev.id == _currentDeviceId;
                                  final timeText = isHere
                                      ? 'همین الان'
                                      : _relativeLastSeen(dev.lastSeenAt);

                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isHere
                                          ? AsbColors.ochre
                                              .withValues(alpha: 0.06)
                                          : palette.body,
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: isHere
                                            ? AsbColors.ochre
                                                .withValues(alpha: 0.48)
                                            : palette.border,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: palette.surfaceAlt,
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            border: Border.all(
                                              color: palette.border,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: SvgPicture.string(
                                            _platformBrandSvg(
                                              dev.platform,
                                              isDark: isDark,
                                            ),
                                            width: 21,
                                            height: 21,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    dev.label,
                                                    style: TextStyle(
                                                      fontFamily: AsbFonts.ui,
                                                      fontSize: 13.6,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: palette.textPrimary,
                                                    ),
                                                  ),
                                                  if (isHere)
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 1.5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: AsbColors.ochre
                                                            .withValues(
                                                          alpha: 0.16,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                        border: Border.all(
                                                          color: AsbColors.ochre
                                                              .withValues(
                                                            alpha: 0.36,
                                                          ),
                                                        ),
                                                      ),
                                                      child: const Text(
                                                        'این دستگاه',
                                                        style: TextStyle(
                                                          fontFamily:
                                                              AsbFonts.ui,
                                                          fontSize: 10.6,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              AsbColors.ochre,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              if (timeText.isNotEmpty) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  timeText,
                                                  style: TextStyle(
                                                    fontFamily: AsbFonts.ui,
                                                    fontSize: 11.6,
                                                    color: palette.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (!isHere) ...[
                                          const SizedBox(width: 8),
                                          OutlinedButton(
                                            onPressed: _busy
                                                ? null
                                                : () => _handleRevokeOne(dev.id),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  widget.isLimitGate
                                                      ? AsbColors.ochre
                                                      : palette.textPrimary,
                                              backgroundColor:
                                                  widget.isLimitGate
                                                      ? AsbColors.ochre
                                                          .withValues(
                                                          alpha: 0.12,
                                                        )
                                                      : Colors.transparent,
                                              side: BorderSide(
                                                color: widget.isLimitGate
                                                    ? AsbColors.ochre
                                                        .withValues(alpha: 0.42)
                                                    : palette.border,
                                              ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 13,
                                                vertical: 8,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                            ),
                                            child: const Text(
                                              'خروج',
                                              style: TextStyle(
                                                fontFamily: AsbFonts.ui,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
              ),
              if (widget.isLimitGate) ...[
                Divider(height: 1, color: palette.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  child: Text(
                    'پس از خروج یکی از دستگاه‌ها، بلافاصله وارد حساب می‌شوید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ] else if (hasOthers) ...[
                Divider(height: 1, color: palette.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  child: OutlinedButton(
                    onPressed: _busy ? null : _handleRevokeOthers,
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          isDark ? const Color(0xFFFF7B7F) : const Color(0xFFC9343A),
                      backgroundColor:
                          const Color(0xFFE5484D).withValues(alpha: 0.11),
                      side: BorderSide(
                        color: const Color(0xFFE5484D).withValues(alpha: 0.42),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: const Text(
                      'خروج از همه‌ی دستگاه‌های دیگر',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
