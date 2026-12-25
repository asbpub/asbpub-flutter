import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/desktop_window_controls.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_notifications_inbox.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../search/search_screen.dart';

/// Supplies the height of the overlaid desktop header so scrollable pages
/// inside [ShellRoute] reserve matching top padding without triggering a page
/// relayout when the header collapses on scroll.
class AsbDesktopHeaderInset extends InheritedWidget {
  const AsbDesktopHeaderInset({
    super.key,
    required this.topInset,
    required super.child,
  });

  final double topInset;

  static double of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<AsbDesktopHeaderInset>()
            ?.topInset ??
        0.0;
  }

  @override
  bool updateShouldNotify(AsbDesktopHeaderInset oldWidget) =>
      oldWidget.topInset != topInset;
}

double asbDesktopHeaderTopInset(BuildContext context) =>
    AsbDesktopHeaderInset.of(context);

/// Returns top content padding matching website `.page-shell` / `.library-container`
/// (`margin-top: 40px` below the desktop header, compact on mobile).
double asbPageTopPadding(
  BuildContext context, {
  double mobile = 18.0,
  double desktop = 40.0,
}) {
  final topInset = asbDesktopHeaderTopInset(context);
  return (topInset > 0 ? desktop : mobile) + topInset;
}

/// Height of the frameless branded desktop title strip (`[Horse] [نشر اسب] [— □ ×]`).
const double kAsbDesktopTitleStripHeight = 44.0;

/// Height of desktop header Band 1 (Back + Search + Account + Theme) when the
/// brand lives inside [AsbDesktopTitleStrip].
const double kAsbDesktopHeaderBand1Height = 72.0;

/// Height of desktop header Band 2 (9 direct section links).
const double kAsbDesktopHeaderBand2Height = 56.0;

/// Combined height of all 3 desktop header bands (`44 + 72 + 56 = 172`).
const double kAsbDesktopTotalHeaderHeight = kAsbDesktopTitleStripHeight +
    kAsbDesktopHeaderBand1Height +
    kAsbDesktopHeaderBand2Height;

/// Returns `true` when focus currently sits inside an [EditableText] (including
/// any `TextField` / `TextFormField`), so desktop `Backspace` navigation never
/// steals keystrokes while the user is typing.
bool isAsbTextInputFocused() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  return ctx.widget is EditableText ||
      ctx.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Reusable 44px frameless branded window title strip for desktop native
/// windows (Windows, Linux, macOS).
///
/// Uses a symmetrical physical-LTR 3-layer stack so `typo_part1.svg` stays
/// mathematically dead-center, the Asb horse silhouette anchors to the physical
/// left on Windows/Linux (opposite flat native-style `— □ ×` controls flush
/// against the physical top-right corner) and to the physical right on macOS
/// (opposite native top-left traffic lights).
class AsbDesktopTitleStrip extends StatefulWidget {
  const AsbDesktopTitleStrip({
    super.key,
    required this.isDark,
    this.onBrandTap,
    this.onRequestClose,
    this.backgroundColor,
    this.borderColor,
    this.foregroundColor,
    this.controlColor,
  });

  final bool isDark;
  final VoidCallback? onBrandTap;
  final VoidCallback? onRequestClose;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? foregroundColor;
  final Color? controlColor;

  @override
  State<AsbDesktopTitleStrip> createState() => _AsbDesktopTitleStripState();
}

class _AsbDesktopTitleStripState extends State<AsbDesktopTitleStrip> {
  bool _isMaximized = false;
  bool _horseHovered = false;
  bool _wordmarkHovered = false;

  @override
  void initState() {
    super.initState();
    if (isDesktopNative) {
      unawaited(_syncMaximizedState());
    }
  }

  Future<void> _syncMaximizedState() async {
    final maximized = await DesktopWindowControls.isMaximized();
    if (mounted && maximized != _isMaximized) {
      setState(() => _isMaximized = maximized);
    }
  }

  Future<void> _handleToggleMaximize() async {
    final next = await DesktopWindowControls.toggleMaximize();
    if (mounted) {
      setState(() => _isMaximized = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.backgroundColor ??
        (widget.isDark ? const Color(0xFF171717) : const Color(0xFFEAE4D4));
    final border = widget.borderColor ??
        (widget.isDark ? const Color(0xFF2B2B2B) : const Color(0xFFDCD3BC));
    final fg = widget.foregroundColor ??
        (widget.isDark ? const Color(0xFFF3EFE3) : const Color(0xFF1A1A1A));
    final ctrl = widget.controlColor ??
        (widget.isDark ? const Color(0xFFA8A296) : const Color(0xFF544F45));
    final hoverBg =
        widget.isDark ? const Color(0x17FFFFFF) : const Color(0x141A1A1A);
    final showWindowsControls = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    final reserveMacTrafficLights =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final closeAction =
        widget.onRequestClose ?? () => unawaited(DesktopWindowControls.close());

    final horseSvg = SvgPicture.asset(
      'assets/images/favicon.svg',
      width: 24,
      height: 24,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
    );

    final wordmarkSvg = Semantics(
      label: 'نشر اسب',
      container: true,
      child: SvgPicture.asset(
        'assets/images/typo_part1.svg',
        width: 78,
        height: 22,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
      ),
    );

    final isCustomSurface = widget.backgroundColor != null;
    final stripDecoration = BoxDecoration(
      color: isCustomSurface ? bg : null,
      gradient: isCustomSurface
          ? null
          : LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: widget.isDark
                  ? const [Color(0xFF121212), Color(0xFF171717)]
                  : const [Color(0xFFE7E0CE), Color(0xFFECE6D6)],
            ),
      border: Border(
        bottom: BorderSide(color: border, width: 1),
      ),
    );
    final horseIdleBg =
        widget.isDark ? const Color(0x0DFFFFFF) : const Color(0x0A1A1A1A);
    final horseIdleBorder =
        widget.isDark ? const Color(0x18FFFFFF) : const Color(0x181A1A1A);

    return Container(
      height: kAsbDesktopTitleStripHeight,
      decoration: stripDecoration,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Layer 0: Full-strip drag & double-click maximize
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => unawaited(DesktopWindowControls.startDrag()),
                onDoubleTap: () => unawaited(_handleToggleMaximize()),
              ),
            ),

            // Subtle golden-ochre center hairline glow along bottom edge on main shell
            if (!isCustomSurface)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 1,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          AsbColors.ochre
                              .withValues(alpha: widget.isDark ? 0.34 : 0.42),
                          Colors.transparent,
                        ],
                        stops: const [0.18, 0.5, 0.82],
                      ),
                    ),
                  ),
                ),
              ),

            // Layer 1: Asb horse emblem — physical left on Windows/Linux
            // (opposite right-hand controls), physical right on macOS
            // (opposite native top-left traffic lights).
            Align(
              alignment: reserveMacTrafficLights
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Padding(
                padding: reserveMacTrafficLights
                    ? const EdgeInsets.only(right: 12)
                    : const EdgeInsets.only(left: 12),
                child: widget.onBrandTap != null
                    ? Tooltip(
                        message: 'نشر اسب — خانه',
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) => setState(() => _horseHovered = true),
                          onExit: (_) => setState(() => _horseHovered = false),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onBrandTap,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: _horseHovered
                                    ? AsbColors.ochre.withValues(
                                        alpha: widget.isDark ? 0.16 : 0.14,
                                      )
                                    : horseIdleBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _horseHovered
                                      ? AsbColors.ochre.withValues(alpha: 0.45)
                                      : horseIdleBorder,
                                ),
                              ),
                              child: Center(child: horseSvg),
                            ),
                          ),
                        ),
                      )
                    : IgnorePointer(
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: Center(child: horseSvg),
                        ),
                      ),
              ),
            ),

            // Layer 2: Mathematically dead-center real wordmark SVG (optically nudged +5px)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 5.0),
                child: widget.onBrandTap != null
                    ? MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) => setState(() => _wordmarkHovered = true),
                        onExit: (_) => setState(() => _wordmarkHovered = false),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onBrandTap,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 130),
                            opacity: _wordmarkHovered ? 0.76 : 1.0,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              child: wordmarkSvg,
                            ),
                          ),
                        ),
                      )
                    : IgnorePointer(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          child: wordmarkSvg,
                        ),
                      ),
              ),
            ),

            // Layer 3: Physical right — flat native Windows/Linux controls
            if (showWindowsControls)
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _WindowControlButton(
                      textColor: ctrl,
                      hoverBg: hoverBg,
                      hoverForegroundColor: fg,
                      tooltip: 'کوچک‌نمایی',
                      onTap: () => unawaited(DesktopWindowControls.minimize()),
                      icon: _WindowControlIcon.minimize,
                    ),
                    _WindowControlButton(
                      textColor: ctrl,
                      hoverBg: hoverBg,
                      hoverForegroundColor: fg,
                      tooltip: _isMaximized ? 'بازگردانی' : 'بزرگ‌نمایی',
                      onTap: () => unawaited(_handleToggleMaximize()),
                      icon: _isMaximized
                          ? _WindowControlIcon.restore
                          : _WindowControlIcon.maximize,
                    ),
                    _WindowControlButton(
                      textColor: ctrl,
                      hoverBg: hoverBg,
                      hoverForegroundColor: fg,
                      isClose: true,
                      tooltip: 'بستن',
                      onTap: closeAction,
                      icon: _WindowControlIcon.close,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Three-band desktop header mirroring `asbpub.org` (`_header.html`,
/// `01-tokens.css`, `03-header-nav.css`, `05-search.css`,
/// `46-header-footer-fit.css`) on Windows & macOS:
///
/// - 44px branded frameless strip (`AsbDesktopTitleStrip`) on desktop native
///   with centered `typo_part1.svg`, horse on physical left opposite flat
///   `— □ ×` controls on Windows/Linux, and horse on physical right opposite
///   native top-left traffic lights on macOS.
/// - Band 1 (`.header-top`): Non-circular rounded-rect `→ بازگشت` button in a
///   permanent fixed slot + inline smart search box with anchored results
///   dropdown + Account button + Theme toggle (retains inline brand logo on
///   wide tablets without a desktop window strip).
/// - Band 2 (`.desktop-nav-wrapper`): Full row of 9 direct section links with
///   icons matching the website (`خانه · داستان برق‌آسا · داستان کوتاه · داستان
///   بلند · رمان · ناداستان · مجله‌ی اسب · کتاب‌خانه · حمایت`).
class AsbDesktopTopBar extends ConsumerStatefulWidget {
  const AsbDesktopTopBar({
    super.key,
    required this.location,
    required this.isLoggedIn,
    required this.isDark,
    required this.onBackTap,
    required this.onHomeTap,
    required this.onNavigateRoute,
    required this.onLibraryTap,
    required this.onProfileTap,
    required this.onToggleTheme,
    required this.onOpenWork,
    this.searchFocusNode,
    this.onRequestClose,
    this.hideHeaderBands = false,
  });

  final String location;
  final bool isLoggedIn;
  final bool isDark;
  final VoidCallback onBackTap;
  final VoidCallback onHomeTap;
  final ValueChanged<String> onNavigateRoute;
  final VoidCallback onLibraryTap;
  final VoidCallback onProfileTap;
  final VoidCallback onToggleTheme;
  final ValueChanged<WorkSummary> onOpenWork;
  final FocusNode? searchFocusNode;
  final VoidCallback? onRequestClose;
  final bool hideHeaderBands;

  @override
  ConsumerState<AsbDesktopTopBar> createState() => _AsbDesktopTopBarState();
}

class _AsbHeaderPalette {
  const _AsbHeaderPalette({
    required this.bg,
    required this.surfaceHover,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.logo,
  });

  final Color bg;
  final Color surfaceHover;
  final Color border;
  final Color text;
  final Color textMuted;
  final Color logo;

  static _AsbHeaderPalette resolve({required bool isDark}) => isDark
      ? const _AsbHeaderPalette(
          bg: Color(0xFF1A1A1A),
          surfaceHover: Color(0xFF2A2A2A),
          border: Color(0xFF333333),
          text: Color(0xFFFFFFFF),
          textMuted: Color(0xFFB0B0B0),
          logo: Color(0xFFF3EFE3),
        )
      : const _AsbHeaderPalette(
          bg: Color(0xFFF3EFE3),
          surfaceHover: Color(0xFFEDE6D3),
          border: Color(0xFFDCD3BC),
          text: Color(0xFF1A1A1A),
          textMuted: Color(0xFF555555),
          logo: Color(0xFF1A1A1A),
        );
}

class _AsbDesktopTopBarState extends ConsumerState<AsbDesktopTopBar> {
  static const Object _kSearchTapRegionGroup = Object();

  final TextEditingController _searchController = TextEditingController();
  final LayerLink _searchLayerLink = LayerLink();
  final GlobalKey _searchFieldKey = GlobalKey();
  FocusNode? _ownedFocusNode;
  OverlayEntry? _searchOverlay;
  String _query = '';
  bool _searchFocused = false;

  FocusNode get _focusNode => widget.searchFocusNode ?? _ownedFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.searchFocusNode == null) {
      _ownedFocusNode = FocusNode();
    }
    _focusNode.addListener(_onSearchFocusChanged);
  }

  @override
  void didUpdateWidget(covariant AsbDesktopTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchFocusNode != widget.searchFocusNode) {
      final oldNode = oldWidget.searchFocusNode ?? _ownedFocusNode;
      oldNode?.removeListener(_onSearchFocusChanged);
      if (widget.searchFocusNode == null) {
        _ownedFocusNode ??= FocusNode();
      } else {
        _ownedFocusNode?.dispose();
        _ownedFocusNode = null;
      }
      _focusNode.addListener(_onSearchFocusChanged);
      _searchFocused = _focusNode.hasFocus;
    }
    if (oldWidget.location != widget.location) {
      _dismissSearchDropdown(unfocus: false);
    } else if (widget.hideHeaderBands && !oldWidget.hideHeaderBands) {
      _removeSearchOverlay();
    } else if (oldWidget.isDark != widget.isDark) {
      _searchOverlay?.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _removeSearchOverlay();
    _focusNode.removeListener(_onSearchFocusChanged);
    _ownedFocusNode?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    final hasFocus = _focusNode.hasFocus;
    if (!mounted) return;
    if (_searchFocused != hasFocus) {
      setState(() => _searchFocused = hasFocus);
    }
    if (hasFocus && _query.trim().isNotEmpty) {
      _showOrUpdateSearchOverlay();
    } else if (!hasFocus) {
      _removeSearchOverlay();
    }
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    if (value.trim().isEmpty) {
      _removeSearchOverlay();
    } else {
      _showOrUpdateSearchOverlay();
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
    _removeSearchOverlay();
  }

  void _dismissSearchDropdown({bool unfocus = true}) {
    _removeSearchOverlay();
    if (unfocus && _focusNode.hasFocus) {
      _focusNode.unfocus();
    }
  }

  void _showOrUpdateSearchOverlay() {
    if (!mounted) return;
    if (_searchOverlay != null) {
      _searchOverlay!.markNeedsBuild();
      return;
    }
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _searchOverlay = OverlayEntry(
      builder: (overlayCtx) => _buildSearchOverlayEntry(overlayCtx),
    );
    overlay.insert(_searchOverlay!);
  }

  void _removeSearchOverlay() {
    _searchOverlay?.remove();
    _searchOverlay?.dispose();
    _searchOverlay = null;
  }

  Widget _buildSearchOverlayEntry(BuildContext overlayCtx) {
    final fieldBox =
        _searchFieldKey.currentContext?.findRenderObject() as RenderBox?;
    final fieldWidth = fieldBox != null && fieldBox.hasSize
        ? fieldBox.size.width
        : 480.0;
    final palette = overlayCtx.asb;
    final books = ref.read(catalogProvider).books;
    final results = filterWorksByQuery(books, _query);

    return Positioned(
      width: fieldWidth,
      child: CompositedTransformFollower(
        link: _searchLayerLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.bottomLeft,
        followerAnchor: Alignment.topLeft,
        offset: const Offset(0, 4),
        child: TapRegion(
          groupId: _kSearchTapRegionGroup,
          onTapOutside: (_) => _dismissSearchDropdown(unfocus: true),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Material(
              color: palette.surface,
              elevation: 10,
              shadowColor: const Color(0x2E000000),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 350),
                child: AsbRoundedScrollbarScope(
                  radius: 10,
                  crossAxisMargin: 3.5,
                  child: results.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                          child: Text(
                            'متأسفانه نتیجه‌ای یافت نشد.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              color: palette.textSecondary,
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: results.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            thickness: 1,
                            color: palette.border,
                          ),
                          itemBuilder: (_, index) {
                            final work = results[index];
                            return _DesktopSearchResultRow(
                              work: work,
                              onTap: () {
                                _searchController.clear();
                                setState(() => _query = '');
                                _dismissSearchDropdown(unfocus: true);
                                widget.onOpenWork(work);
                              },
                            );
                          },
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _isActive(String key) {
    final path = widget.location.isEmpty ? '/' : widget.location;
    switch (key) {
      case 'home':
        return path == '/';
      case 'flash-fiction':
        return path.contains('flash-fiction');
      case 'short-story':
        return path.contains('short-story');
      case 'novelette':
        return path.contains('novelette');
      case 'novel':
        return path == '/novel' ||
            path.startsWith('/novel/') ||
            path.startsWith('/category/novel');
      case 'non-fiction':
        return path.contains('non-fiction');
      case 'magazine':
        return path.contains('magazine');
      case 'library':
        return path.startsWith('/library');
      case 'support':
        return path.startsWith('/support');
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep overlay results fresh when catalog updates while dropdown is open.
    ref.listen(catalogProvider, (_, _) {
      if (_searchOverlay != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchOverlay?.markNeedsBuild();
        });
      }
    });

    final hp = _AsbHeaderPalette.resolve(isDark: widget.isDark);
    final width = MediaQuery.sizeOf(context).width;
    final showDesktopStrip = isDesktopNative;
    final canGoBack = widget.location != '/' && widget.location.isNotEmpty;
    final closeAction =
        widget.onRequestClose ?? () => unawaited(DesktopWindowControls.close());
    final compactNav = width < 1080;

    final searchBoxField = TapRegion(
      groupId: _kSearchTapRegionGroup,
      child: CompositedTransformTarget(
        link: _searchLayerLink,
        child: SizedBox(
          key: _searchFieldKey,
          height: showDesktopStrip ? 46 : 48,
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(
                LogicalKeyboardKey.escape,
              ): () => _dismissSearchDropdown(unfocus: true),
            },
            child: TextField(
              controller: _searchController,
              focusNode: _focusNode,
              groupId: _kSearchTapRegionGroup,
              onTapOutside: (_) {},
              contextMenuBuilder: buildAsbTextContextMenu,
              onChanged: _onQueryChanged,
              onTap: () {
                if (_query.trim().isNotEmpty) {
                  _showOrUpdateSearchOverlay();
                }
              },
              onSubmitted: (value) {
                final trimmed = value.trim();
                if (trimmed.isEmpty) return;
                final books = ref.read(catalogProvider).books;
                final results = filterWorksByQuery(books, trimmed);
                if (results.isEmpty) return;
                final first = results.first;
                _searchController.clear();
                setState(() => _query = '');
                _dismissSearchDropdown(unfocus: true);
                widget.onOpenWork(first);
              },
              textInputAction: TextInputAction.search,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 15.2,
                color: hp.text,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'جست‌وجو در نشر اسب…',
                hintStyle: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 15.2,
                  color: hp.textMuted,
                ),
                filled: true,
                fillColor: _searchFocused ? hp.bg : hp.surfaceHover,
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  16,
                  12,
                  12,
                  12,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_query.isNotEmpty)
                      IconButton(
                        tooltip: 'پاک کردن',
                        splashRadius: 16,
                        onPressed: _clearSearch,
                        icon: AsbSvgIcon(
                          AsbIcons.close,
                          size: 18,
                          color: hp.textMuted,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: 16,
                        start: 4,
                      ),
                      child: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: hp.textMuted,
                      ),
                    ),
                  ],
                ),
                suffixIconConstraints: const BoxConstraints(
                  minHeight: 44,
                  minWidth: 44,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: hp.border,
                    width: 1.5,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: hp.border,
                    width: 1.5,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AsbColors.ochre,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final headerTopRow = SizedBox(
      height: showDesktopStrip ? kAsbDesktopHeaderBand1Height : 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showDesktopStrip)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => unawaited(DesktopWindowControls.startDrag()),
                onDoubleTap: () =>
                    unawaited(DesktopWindowControls.toggleMaximize()),
              ),
            ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1300),
              child: Padding(
                padding: showDesktopStrip
                    ? const EdgeInsets.symmetric(horizontal: 20, vertical: 12)
                    : const EdgeInsetsDirectional.only(
                        start: 20,
                        end: 20,
                        top: 14,
                        bottom: 14,
                      ),
                child: Row(
                  children: [
                    if (showDesktopStrip) ...[
                      // Permanent fixed-slot Back button beside search so search never shifts.
                      _HeaderBackButton(
                        hp: hp,
                        enabled: canGoBack,
                        onTap: widget.onBackTap,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: searchBoxField),
                      const SizedBox(width: 14),
                    ] else ...[
                      // Wide tablet / web retains brand logo inside Band 1.
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          mouseCursor: SystemMouseCursors.click,
                          borderRadius: BorderRadius.circular(10),
                          hoverColor: hp.surfaceHover,
                          onTap: widget.onHomeTap,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Semantics(
                              label: 'نشر اسب',
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SvgPicture.string(
                                    AsbIcons.brandHorse,
                                    width: 35,
                                    height: 40,
                                    fit: BoxFit.contain,
                                    colorFilter: ColorFilter.mode(
                                      hp.logo,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SvgPicture.asset(
                                    'assets/images/typo_part1.svg',
                                    width: 90,
                                    height: 25,
                                    fit: BoxFit.contain,
                                    colorFilter: ColorFilter.mode(
                                      hp.logo,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (canGoBack) ...[
                        const SizedBox(width: 12),
                        _HeaderBackButton(
                          hp: hp,
                          enabled: true,
                          onTap: widget.onBackTap,
                        ),
                      ],
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: searchBoxField,
                        ),
                      ),
                    ],

                    // Far left (RTL end): Account + Notifications Bell + Theme toggle (`.header-actions`)
                    _AccountPillButton(
                      hp: hp,
                      isLoggedIn: widget.isLoggedIn,
                      selected: widget.location.startsWith('/profile'),
                      onTap: widget.onProfileTap,
                    ),
                    if (widget.isLoggedIn) ...[
                      const SizedBox(width: 8),
                      AsbNotificationBellButton(
                        isDesktop: true,
                        iconColor: hp.text,
                        hoverColor: hp.surfaceHover,
                      ),
                    ],
                    const SizedBox(width: 8),
                    _TopBarIconButton(
                      tooltip: widget.isDark ? 'حالت روشن' : 'حالت تاریک',
                      hoverColor: hp.surfaceHover,
                      onTap: widget.onToggleTheme,
                      child: AsbSvgIcon(
                        widget.isDark ? AsbIcons.sun : AsbIcons.moon,
                        size: 21,
                        color: hp.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final navGap = compactNav ? 14.0 : 30.0;
    final navItems = <Widget>[
      _WebsiteNavLink(
        label: 'خانه',
        svgIcon: AsbIcons.homeOutline,
        active: _isActive('home'),
        hp: hp,
        compact: compactNav,
        onTap: widget.onHomeTap,
      ),
      _WebsiteNavLink(
        label: 'داستان برق‌آسا',
        svgIcon: AsbIcons.flashFiction,
        active: _isActive('flash-fiction'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/category/flash-fiction'),
      ),
      _WebsiteNavLink(
        label: 'داستان کوتاه',
        svgIcon: AsbIcons.shortStory,
        active: _isActive('short-story'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/category/short-story'),
      ),
      _WebsiteNavLink(
        label: 'داستان بلند',
        svgIcon: AsbIcons.novelette,
        active: _isActive('novelette'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/category/novelette'),
      ),
      _WebsiteNavLink(
        label: 'رمان',
        svgIcon: AsbIcons.novel,
        active: _isActive('novel'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/category/novel'),
      ),
      _WebsiteNavLink(
        label: 'ناداستان',
        svgIcon: AsbIcons.nonFiction,
        active: _isActive('non-fiction'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/category/non-fiction'),
      ),
      _WebsiteNavLink(
        label: 'مجله‌ی اسب',
        svgIcon: AsbIcons.magazine,
        active: _isActive('magazine'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/category/magazine'),
      ),
      _WebsiteNavLink(
        label: 'کتاب‌خانه',
        svgIcon: AsbIcons.libraryBooks,
        active: _isActive('library'),
        hp: hp,
        compact: compactNav,
        onTap: widget.onLibraryTap,
      ),
      _WebsiteNavLink(
        label: 'حمایت',
        svgIcon: AsbIcons.heart,
        isSupport: true,
        active: _isActive('support'),
        hp: hp,
        compact: compactNav,
        onTap: () => widget.onNavigateRoute('/support'),
      ),
    ];

    final navBarBand = Container(
      height: 56,
      decoration: BoxDecoration(
        color: hp.bg,
        border: Border(
          top: BorderSide(color: hp.border, width: 1),
          bottom: BorderSide(color: hp.border, width: 1),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1300),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < navItems.length; i++) ...[
                  if (i > 0) SizedBox(width: navGap),
                  navItems[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.92,
      maxScaleFactor: 1.08,
      child: ColoredBox(
        color: hp.bg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDesktopStrip)
              AsbDesktopTitleStrip(
                isDark: widget.isDark,
                onBrandTap: widget.onHomeTap,
                onRequestClose: closeAction,
              ),
            ClipRect(
              child: AnimatedAlign(
                alignment: Alignment.bottomCenter,
                heightFactor: widget.hideHeaderBands ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: widget.hideHeaderBands ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 220),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headerTopRow,
                      navBarBand,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebsiteNavLink extends StatefulWidget {
  const _WebsiteNavLink({
    required this.label,
    required this.svgIcon,
    required this.active,
    required this.hp,
    required this.compact,
    required this.onTap,
    this.isSupport = false,
  });

  final String label;
  final String svgIcon;
  final bool active;
  final _AsbHeaderPalette hp;
  final bool compact;
  final VoidCallback onTap;
  final bool isSupport;

  @override
  State<_WebsiteNavLink> createState() => _WebsiteNavLinkState();
}

class _WebsiteNavLinkState extends State<_WebsiteNavLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final highlighted = widget.isSupport || widget.active || _hovered;
    final fg = highlighted ? AsbColors.ochre : widget.hp.textMuted;
    final iconSize = widget.compact ? 16.0 : 18.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.isSupport)
                AsbSupportHeartIcon(size: iconSize, color: fg)
              else
                AsbSvgIcon(widget.svgIcon, size: iconSize, color: fg),
              SizedBox(width: widget.compact ? 4 : 6),
              Text(
                widget.label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: widget.compact ? 13.0 : 14.0,
                  fontWeight:
                      widget.active ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSearchResultRow extends StatefulWidget {
  const _DesktopSearchResultRow({
    required this.work,
    required this.onTap,
  });

  final WorkSummary work;
  final VoidCallback onTap;

  @override
  State<_DesktopSearchResultRow> createState() =>
      _DesktopSearchResultRowState();
}

class _DesktopSearchResultRowState extends State<_DesktopSearchResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final categoryLabel =
        PersianUtils.categoryLabel(widget.work.category).trim();
    final meta = [widget.work.author.trim(), categoryLabel]
        .where((s) => s.isNotEmpty)
        .join(' • ');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered ? palette.surfaceHover : Colors.transparent,
            border: BorderDirectional(
              start: BorderSide(
                color: _hovered ? AsbColors.ochre : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.work.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _hovered ? AsbColors.ochre : palette.textPrimary,
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textSecondary,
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

class _AccountPillButton extends StatefulWidget {
  const _AccountPillButton({
    required this.hp,
    required this.isLoggedIn,
    required this.selected,
    required this.onTap,
  });

  final _AsbHeaderPalette hp;
  final bool isLoggedIn;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AccountPillButton> createState() => _AccountPillButtonState();
}

class _AccountPillButtonState extends State<_AccountPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected || _hovered;
    final fg = active ? AsbColors.ochre : widget.hp.text;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
            border: Border.all(
              color: active ? AsbColors.ochre : widget.hp.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbSvgIcon(
                widget.selected
                    ? AsbIcons.profileFilled
                    : AsbIcons.profileOutline,
                size: 18,
                color: fg,
              ),
              const SizedBox(width: 8),
              Text(
                widget.isLoggedIn ? 'حساب من' : 'ورود | ثبت‌نام',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14.4,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBarIconButton extends StatelessWidget {
  const _TopBarIconButton({
    required this.tooltip,
    required this.hoverColor,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final Color hoverColor;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          customBorder: const CircleBorder(),
          hoverColor: hoverColor,
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _HeaderBackButton extends StatefulWidget {
  const _HeaderBackButton({
    required this.hp,
    required this.enabled,
    required this.onTap,
  });

  final _AsbHeaderPalette hp;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_HeaderBackButton> createState() => _HeaderBackButtonState();
}

class _HeaderBackButtonState extends State<_HeaderBackButton> {
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant _HeaderBackButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _hovered) {
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeHover = widget.enabled && _hovered;
    final fg = !widget.enabled
        ? widget.hp.textMuted
        : (activeHover
            ? AsbColors.ochre
            : widget.hp.text.withValues(alpha: 0.85));
    final borderColor = !widget.enabled
        ? widget.hp.border.withValues(alpha: 0.40)
        : (activeHover
            ? AsbColors.ochre
            : widget.hp.border.withValues(alpha: 0.75));

    final button = AnimatedOpacity(
      opacity: widget.enabled ? 1.0 : 0.14,
      duration: const Duration(milliseconds: 150),
      child: IgnorePointer(
        ignoring: !widget.enabled,
        child: MouseRegion(
          cursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) {
            if (widget.enabled) setState(() => _hovered = true);
          },
          onExit: (_) {
            if (_hovered) setState(() => _hovered = false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? widget.onTap : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: activeHover
                    ? AsbColors.ochre.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                border: Border.all(
                  color: borderColor,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AsbSvgIcon(
                    AsbIcons.backArrow,
                    size: 17,
                    color: fg,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'بازگشت',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14.0,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.enabled) {
      return Tooltip(message: 'بازگشت', child: button);
    }
    return button;
  }
}

enum _WindowControlIcon {
  minimize,
  maximize,
  restore,
  close,
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.onTap,
    required this.icon,
    required this.textColor,
    required this.hoverBg,
    required this.hoverForegroundColor,
    this.isClose = false,
    this.tooltip,
  });

  final VoidCallback onTap;
  final _WindowControlIcon icon;
  final Color textColor;
  final Color hoverBg;
  final Color hoverForegroundColor;
  final bool isClose;
  final String? tooltip;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (widget.isClose ? const Color(0xFFC42B1C) : widget.hoverBg)
        : Colors.transparent;
    final fg = _hovered
        ? (widget.isClose ? Colors.white : widget.hoverForegroundColor)
        : widget.textColor;

    final btn = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 46,
          height: kAsbDesktopTitleStripHeight - 1,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.zero,
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(10.5, 10.5),
              painter: _WindowControlGlyphPainter(
                icon: widget.icon,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: btn);
    }
    return btn;
  }
}

class _WindowControlGlyphPainter extends CustomPainter {
  const _WindowControlGlyphPainter({
    required this.icon,
    required this.color,
  });

  final _WindowControlIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;

    switch (icon) {
      case _WindowControlIcon.minimize:
        canvas.drawLine(
          Offset(0.5, size.height * 0.52),
          Offset(size.width - 0.5, size.height * 0.52),
          paint,
        );
      case _WindowControlIcon.maximize:
        canvas.drawRect(
          Rect.fromLTWH(0.8, 0.8, size.width - 1.6, size.height - 1.6),
          paint,
        );
      case _WindowControlIcon.restore:
        canvas.drawRect(
          Rect.fromLTWH(0.6, 2.6, size.width - 3.2, size.height - 3.2),
          paint,
        );
        final backPath = Path()
          ..moveTo(2.6, 2.6)
          ..lineTo(2.6, 0.6)
          ..lineTo(size.width - 0.6, 0.6)
          ..lineTo(size.width - 0.6, size.height - 2.6)
          ..lineTo(size.width - 2.6, size.height - 2.6);
        canvas.drawPath(backPath, paint);
      case _WindowControlIcon.close:
        canvas.drawLine(
          const Offset(1.0, 1.0),
          Offset(size.width - 1.0, size.height - 1.0),
          paint,
        );
        canvas.drawLine(
          Offset(size.width - 1.0, 1.0),
          Offset(1.0, size.height - 1.0),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _WindowControlGlyphPainter oldDelegate) {
    return oldDelegate.icon != icon || oldDelegate.color != color;
  }
}
