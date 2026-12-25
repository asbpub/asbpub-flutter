import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/services/push_notification_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/asb_toast.dart';
import '../profile/profile_service.dart';

const String kAsbWelcomedPrefsKey = 'asb_welcomed';

const String _kWelcomeLeadCopy =
    'خوش‌حالیم که به جمع خوانندگان نشر اسب پیوسته‌اید. برای شروع، می‌توانید یکی از آثار رایگان زیر را باز کنید و با حال‌وهوای آثار ما آشنا شوید.';

const Color _kBrandHorseLight = Color(0xFF1A1A1A);
const Color _kBrandHorseDark = Color(0xFFF3EFE3);

/// Tracks whether Name/Welcome onboarding dialogs are open.
final asbOnboardingBusyProvider = StateProvider<bool>((ref) => false);

/// Increments once onboarding dialogs finish (or immediately for named users).
final asbOnboardingReadyTickProvider = StateProvider<int>((ref) => 0);

/// Returns `true` when [metadata] already carries a non-empty user name.
bool asbHasDisplayName(Map<String, dynamic>? metadata) {
  if (metadata == null) return false;
  final full =
      (metadata['full_name'] ?? metadata['name'] ?? metadata['first_name'] ?? '')
          .toString()
          .trim();
  return full.isNotEmpty;
}

/// Formats the personalized Welcome heading using only the reader's first name.
String asbWelcomeGreeting(String? fullName) {
  final clean = (fullName ?? '').trim();
  if (clean.isEmpty) return 'به نشر اسب خوش آمدید';
  final first = clean.split(RegExp(r'\s+')).first;
  return '$first جان، به نشر اسب خوش آمدید';
}

/// Joins author and translator with a Persian comma (`، ترجمه‌ی ...`).
String asbFormatAuthorTranslator(WorkSummary work) {
  final author =
      (work.authorsPlain.trim().isNotEmpty ? work.authorsPlain : work.author)
          .trim();
  final translator = work.translator.trim();
  if (author.isNotEmpty && translator.isNotEmpty) {
    return '$author، ترجمه‌ی $translator';
  }
  return author.isNotEmpty ? author : translator;
}

class _WelcomeCategorySpec {
  const _WelcomeCategorySpec({
    required this.key,
    required this.prefix,
    required this.label,
    required this.tagline,
    required this.cta,
    required this.route,
    required this.iconSvg,
  });

  final String key;
  final String prefix;
  final String label;
  final String tagline;
  final String cta;
  final String route;
  final String iconSvg;
}

const List<_WelcomeCategorySpec> _kWelcomeCategories = [
  _WelcomeCategorySpec(
    key: 'flash',
    prefix: 'flash-fiction',
    label: 'داستان برق‌آسا',
    tagline: 'داستان برق‌آسا: جهانی بزرگ در کلماتی اندک',
    cta: 'مشاهده‌ی داستان‌های برق‌آسا',
    route: '/flash-fiction',
    iconSvg: AsbIcons.flashFiction,
  ),
  _WelcomeCategorySpec(
    key: 'short',
    prefix: 'short-story',
    label: 'داستان کوتاه',
    tagline: 'داستان کوتاه: لمس جهان در مجالی کوتاه',
    cta: 'مشاهده‌ی داستان‌های کوتاه',
    route: '/short-story',
    iconSvg: AsbIcons.shortStory,
  ),
  _WelcomeCategorySpec(
    key: 'essay',
    prefix: 'non-fiction',
    label: 'ناداستان',
    tagline: 'ناداستان: کشف جهان واقعی از دریچه‌ی روایت',
    cta: 'مشاهده‌ی آثار ناداستان',
    route: '/non-fiction',
    iconSvg: AsbIcons.nonFiction,
  ),
  _WelcomeCategorySpec(
    key: 'magazine',
    prefix: 'magazine',
    label: 'مجله‌ی اسب',
    tagline: 'مجله‌ی اسب: تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
    cta: 'ورود به مجله‌ی اسب',
    route: '/magazine',
    iconSvg: AsbIcons.magazine,
  ),
];

/// Filters [books] to free, published items matching [categoryKey], shuffles
/// with Fisher-Yates using [random], and returns at most [limit] entries.
List<WorkSummary> pickRandomWelcomeWorks(
  List<WorkSummary> books,
  String categoryKey, {
  int limit = 3,
  math.Random? random,
}) {
  final spec = _kWelcomeCategories.firstWhere(
    (c) => c.key == categoryKey,
    orElse: () => _kWelcomeCategories.first,
  );
  final pool = books.where((b) {
    if (b.isPremium || b.price > 0 || b.isUpcoming) return false;
    return b.category.toLowerCase().startsWith(spec.prefix);
  }).toList();
  final rng = random ?? math.Random();
  for (var i = pool.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = pool[i];
    pool[i] = pool[j];
    pool[j] = tmp;
  }
  if (pool.length <= limit) return pool;
  return pool.sublist(0, limit);
}

String _safeCurrentLocation(BuildContext context, String? explicitLocation) {
  if (explicitLocation != null && explicitLocation.trim().isNotEmpty) {
    return explicitLocation.trim();
  }
  try {
    return GoRouterState.of(context).uri.path;
  } catch (_) {}
  try {
    return GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
  } catch (_) {}
  return '/';
}

/// First-time name dialog shown over the current page (no forced redirect to
/// `/profile`) when an account still has no `full_name`. Can be dismissed with
/// the close icon; saving immediately opens [showAsbWelcomeModal].
Future<bool> showFirstRunNameModal(
  BuildContext context,
  WidgetRef ref, {
  ScaffoldMessengerState? messenger,
  String? currentLocation,
}) async {
  final rootNav = Navigator.of(context, rootNavigator: true);
  final savedLocation = _safeCurrentLocation(context, currentLocation);
  final savedName = await showGeneralDialog<String>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'بستن',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) {
      final inner = SafeArea(
        top: true,
        bottom: false,
        child: Center(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              MediaQuery.viewInsetsOf(ctx).bottom + 16,
            ),
            child: _FirstRunNameDialogBox(ref: ref),
          ),
        ),
      );
      return isDesktopNative
          ? inner
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
              child: inner,
            );
    },
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
      child: child,
    ),
  );
  if (savedName == null || savedName.trim().isEmpty) return false;

  if (messenger != null) {
    showAsbToastWithMessenger(messenger, 'نام شما ذخیره شد.');
  }
  final hostCtx = rootNav.context;
  if (hostCtx.mounted) {
    await showAsbWelcomeModal(
      hostCtx,
      displayName: savedName.trim(),
      currentLocation: savedLocation,
      forceShow: true,
    );
  }
  return true;
}

class _FirstRunNameDialogBox extends StatefulWidget {
  const _FirstRunNameDialogBox({required this.ref});

  final WidgetRef ref;

  @override
  State<_FirstRunNameDialogBox> createState() => _FirstRunNameDialogBoxState();
}

class _FirstRunNameDialogBoxState extends State<_FirstRunNameDialogBox> {
  final _ctrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final clean = _ctrl.text.trim();
    if (clean.isEmpty) {
      setState(() => _error = 'نام و نام خانوادگی خود را بنویسید.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final ok = await widget.ref
          .read(profileServiceProvider)
          .updateDisplayName(clean);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(clean);
      } else {
        setState(() {
          _saving = false;
          _error = 'خطا در ذخیره‌ی اطلاعات.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'خطا در ذخیره‌ی اطلاعات.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _WelcomeGoldRule(),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'بستن',
                        style: IconButton.styleFrom(
                          minimumSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                        ),
                        icon: AsbSvgIcon(
                          AsbIcons.close,
                          size: 19,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                    Text(
                      'نام شما در نشر اسب',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 19.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'نام و نام خانوادگی',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _ctrl,
                      autofocus: true,
                      contextMenuBuilder: buildAsbTextContextMenu,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 15,
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'نام و نام خانوادگی خود را بنویسید.',
                        hintStyle: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.5,
                          color: palette.textMuted,
                        ),
                        filled: true,
                        fillColor: palette.body,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: const BorderSide(color: AsbColors.ochre),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          color: AsbColors.danger,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: _kBrandHorseLight,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _kBrandHorseLight,
                              ),
                            )
                          : const Text(
                              'ذخیره',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the redesigned Welcome Modal (shared design across web, Android,
/// Windows, and macOS). Guarded by `asb_welcomed` unless [forceShow] is true.
Future<void> showAsbWelcomeModal(
  BuildContext context, {
  String? displayName,
  String? currentLocation,
  bool forceShow = false,
}) async {
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    if (!forceShow && prefs.getBool(kAsbWelcomedPrefsKey) == true) return;
    await prefs.setBool(kAsbWelcomedPrefsKey, true);
  } catch (_) {}

  if (!context.mounted) return;
  final resolvedLocation = _safeCurrentLocation(context, currentLocation);
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'بستن',
    barrierColor: Colors.black.withValues(alpha: 0.56),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (ctx, _, _) {
      final scrollCtrl = ScrollController();
      final dialogBody = SafeArea(
        top: true,
        bottom: true,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 560,
                maxHeight: MediaQuery.sizeOf(ctx).height - 40,
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: isDesktopNative
                    ? Scrollbar(
                        controller: scrollCtrl,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: scrollCtrl,
                          physics: const ClampingScrollPhysics(),
                          child: AsbWelcomeDialogBox(
                            displayName: displayName,
                            currentLocation: resolvedLocation,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        controller: scrollCtrl,
                        physics: const ClampingScrollPhysics(),
                        child: AsbWelcomeDialogBox(
                          displayName: displayName,
                          currentLocation: resolvedLocation,
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
      return isDesktopNative
          ? dialogBody
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
              child: dialogBody,
            );
    },
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
      child: child,
    ),
  );
}

class _WelcomeGoldRule extends StatelessWidget {
  const _WelcomeGoldRule();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 3,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            AsbColors.ochre,
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

class AsbWelcomeDialogBox extends ConsumerStatefulWidget {
  const AsbWelcomeDialogBox({
    super.key,
    this.displayName,
    this.currentLocation = '/',
    this.randomSeed,
  });

  final String? displayName;
  final String currentLocation;
  final int? randomSeed;

  @override
  ConsumerState<AsbWelcomeDialogBox> createState() =>
      _AsbWelcomeDialogBoxState();
}

class _AsbWelcomeDialogBoxState extends ConsumerState<AsbWelcomeDialogBox> {
  String _activeKey = 'flash';
  late final int _sessionSeed;
  final Map<String, List<WorkSummary>> _pickedCache = {};
  int _lastCatalogLength = -1;

  @override
  void initState() {
    super.initState();
    _sessionSeed = widget.randomSeed ?? math.Random().nextInt(1 << 30);
  }

  List<WorkSummary> _worksFor(List<WorkSummary> books, String key) {
    if (books.length != _lastCatalogLength) {
      _pickedCache.clear();
      _lastCatalogLength = books.length;
    }
    return _pickedCache.putIfAbsent(
      key,
      () => pickRandomWelcomeWorks(
        books,
        key,
        limit: 3,
        random: math.Random(_sessionSeed ^ key.hashCode),
      ),
    );
  }

  void _dismiss() {
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  void _go(String route) {
    _dismiss();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(route);
    }
  }

  void _openWork(WorkSummary work) {
    _dismiss();
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final target = work.url.trim().isNotEmpty ? work.url.trim() : '/work/${work.slug}';
    router.push(target);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final brandColor = isDark ? _kBrandHorseDark : _kBrandHorseLight;
    final ochreInk = isDark ? const Color(0xFFF0C24A) : const Color(0xFF8A6400);
    final surfaceSoft = isDark ? const Color(0xFF272727) : const Color(0xFFEFE9D8);
    final catalogBooks = ref.watch(catalogProvider).books;
    final activeSpec = _kWelcomeCategories.firstWhere(
      (c) => c.key == _activeKey,
      orElse: () => _kWelcomeCategories.first,
    );
    final works = _worksFor(catalogBooks, activeSpec.key);
    final normalizedLoc = widget.currentLocation.trim().replaceAll(RegExp(r'/+$'), '');
    final onHomeOrProfile = normalizedLoc.isEmpty ||
        normalizedLoc == '/' ||
        normalizedLoc == '/profile';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 460;
              final hPad = isWide ? 28.0 : 18.0;
              return Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _WelcomeGoldRule(),
                      Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: SvgPicture.asset(
                                'assets/images/favicon.svg',
                                width: 44,
                                height: 44,
                                colorFilter: ColorFilter.mode(
                                  brandColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              asbWelcomeGreeting(widget.displayName),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: isWide ? 19.5 : 17.5,
                                fontWeight: FontWeight.w800,
                                height: 1.5,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _kWelcomeLeadCopy,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.8,
                                height: 1.85,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Text(
                              'از کجا شروع می‌کنید؟',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.8,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              activeSpec.tagline,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.6,
                                height: 1.6,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _buildCategoryTabs(
                              palette: palette,
                              isWide: isWide,
                              surfaceSoft: surfaceSoft,
                              ochreInk: ochreInk,
                            ),
                            const SizedBox(height: 12),
                            if (works.isNotEmpty) ...[
                              for (var i = 0; i < works.length; i++) ...[
                                _WelcomePickCard(
                                  work: works[i],
                                  palette: palette,
                                  surfaceSoft: surfaceSoft,
                                  onTap: () => _openWork(works[i]),
                                ),
                                if (i != works.length - 1)
                                  const SizedBox(height: 9),
                              ],
                            ],
                            const SizedBox(height: 18),
                            _buildActionButtons(
                              isWide: isWide,
                              palette: palette,
                              primaryLabel: activeSpec.cta,
                              onPrimary: () => _go(activeSpec.route),
                              secondaryLabel: onHomeOrProfile
                                  ? 'همه‌ی آثار'
                                  : 'ادامه در همین صفحه',
                              onSecondary: onHomeOrProfile
                                  ? () => _go('/latest')
                                  : _dismiss,
                            ),
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.only(top: 16),
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: palette.border),
                                ),
                              ),
                              child: Column(
                                children: [
                                  SvgPicture.asset(
                                    'assets/images/typo_part1.svg',
                                    height: 26,
                                    colorFilter: ColorFilter.mode(
                                      brandColor,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SvgPicture.asset(
                                    'assets/images/typo_part2.svg',
                                    height: 14,
                                    colorFilter: ColorFilter.mode(
                                      palette.textMuted,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  PositionedDirectional(
                    top: 14,
                    end: 14,
                    child: Material(
                      color: palette.surface,
                      shape: CircleBorder(
                        side: BorderSide(color: palette.border),
                      ),
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        customBorder: const CircleBorder(),
                        onTap: _dismiss,
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Center(
                            child: AsbSvgIcon(
                              AsbIcons.close,
                              size: 18,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryTabs({
    required AsbPalette palette,
    required bool isWide,
    required Color surfaceSoft,
    required Color ochreInk,
  }) {
    Widget tabTile(_WelcomeCategorySpec spec) {
      final active = spec.key == _activeKey;
      final fg = active ? ochreInk : palette.textSecondary;
      return Expanded(
        child: Material(
          color: active ? palette.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(10),
            hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
            onTap: () => setState(() => _activeKey = spec.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: active ? AsbColors.ochre : Colors.transparent,
                ),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AsbSvgIcon(spec.iconSvg, size: 14, color: fg),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    spec.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: isWide ? 11.6 : 12.2,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: isWide
          ? Row(
              children: [
                tabTile(_kWelcomeCategories[0]),
                const SizedBox(width: 4),
                tabTile(_kWelcomeCategories[1]),
                const SizedBox(width: 4),
                tabTile(_kWelcomeCategories[2]),
                const SizedBox(width: 4),
                tabTile(_kWelcomeCategories[3]),
              ],
            )
          : Column(
              children: [
                Row(
                  children: [
                    tabTile(_kWelcomeCategories[0]),
                    const SizedBox(width: 4),
                    tabTile(_kWelcomeCategories[1]),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    tabTile(_kWelcomeCategories[2]),
                    const SizedBox(width: 4),
                    tabTile(_kWelcomeCategories[3]),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildActionButtons({
    required bool isWide,
    required AsbPalette palette,
    required String primaryLabel,
    required VoidCallback onPrimary,
    required String secondaryLabel,
    required VoidCallback onSecondary,
  }) {
    final primaryBtn = FilledButton(
      onPressed: onPrimary,
      style: FilledButton.styleFrom(
        backgroundColor: AsbColors.ochre,
        foregroundColor: _kBrandHorseLight,
        minimumSize: const Size.fromHeight(46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Text(
        primaryLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    final secondaryBtn = OutlinedButton(
      onPressed: onSecondary,
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.textPrimary,
        side: BorderSide(color: palette.border),
        minimumSize: const Size.fromHeight(46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Text(
        secondaryLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(child: primaryBtn),
          const SizedBox(width: 9),
          Expanded(child: secondaryBtn),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        primaryBtn,
        const SizedBox(height: 8),
        secondaryBtn,
      ],
    );
  }
}

class _WelcomePickCard extends ConsumerWidget {
  const _WelcomePickCard({
    required this.work,
    required this.palette,
    required this.surfaceSoft,
    required this.onTap,
  });

  final WorkSummary work;
  final AsbPalette palette;
  final Color surfaceSoft;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final byLine = asbFormatAuthorTranslator(work);
    final readingTime = work.readingTime.trim().isNotEmpty
        ? work.readingTime.trim()
        : (ref.watch(workSnippetProvider(work.slug)).valueOrNull?.readingTime ??
                '')
            .trim();
    final coverUrl = work.fullCoverUrl;

    return Material(
      color: palette.body,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        hoverColor: surfaceSoft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 48,
                  height: 68,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF3C3528), Color(0xFF1A1712)],
                    ),
                  ),
                  child: coverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: coverUrl,
                          fit: BoxFit.cover,
                          width: 48,
                          height: 68,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      work.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (byLine.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        byLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.1,
                          height: 1.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    if (readingTime.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        readingTime,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.7,
                          fontWeight: FontWeight.w500,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 1:1 mirror of the notification opt-in card in `asbpub/js/src/48-app-push.js:53-95`
/// and `49-web-push-card.js:24-45`: asks gently in Persian first, and triggers
/// Android's runtime `POST_NOTIFICATIONS` permission + FCM registration only on opt-in.
Future<void> showAsbPushPromptDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final push = ref.read(pushNotificationServiceProvider);
  await push.markFirstRunPromptShown();
  if (!context.mounted) return;

  final yes = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    builder: (ctx) {
      final palette = ctx.asb;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: palette.surface,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'با روشن کردن اعلان‌های اسب، خبرهای نشر را زودتر به شما می‌رسانیم. 💛',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14.8,
                      fontWeight: FontWeight.w500,
                      height: 1.85,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: _kBrandHorseLight,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'بله، روشن کن',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.textSecondary,
                            side: BorderSide(color: palette.border),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'خیر',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (yes == true) {
    unawaited(push.subscribe());
  }
}
