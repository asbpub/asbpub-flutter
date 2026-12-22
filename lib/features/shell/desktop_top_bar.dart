import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/desktop_window_controls.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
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

/// Two-band desktop header mirroring `asbpub.org` (`_header.html`,
/// `01-tokens.css`, `03-header-nav.css`, `05-search.css`,
/// `46-header-footer-fit.css`) 1:1 on Windows & macOS:
///
/// - Optional native-style 32px frameless caption strip on Windows/Linux with
///   `— □ ×` strictly pinned to the physical top-right corner.
/// - Band 1 (`.header-top`): Brand logo + inline centered smart search box with
///   anchored results dropdown + Account button + Theme toggle.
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
    this.isFullscreen = false,
    this.onToggleFullscreen,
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
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;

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
  bool _isMaximized = false;
  bool _isFullscreen = false;
  bool _searchFocused = false;

  FocusNode get _focusNode => widget.searchFocusNode ?? _ownedFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.searchFocusNode == null) {
      _ownedFocusNode = FocusNode();
    }
    _focusNode.addListener(_onSearchFocusChanged);
    if (isDesktopNative) {
      unawaited(_syncMaximizedState());
    }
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
    if (oldWidget.isFullscreen != widget.isFullscreen) {
      _isFullscreen = widget.isFullscreen;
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
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 350),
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
    );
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

  Future<void> _handleToggleFullscreen() async {
    if (widget.onToggleFullscreen != null) {
      widget.onToggleFullscreen!();
      return;
    }
    final next = await DesktopWindowControls.toggleFullscreen();
    if (mounted) {
      setState(() => _isFullscreen = next);
    }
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
    final showWindowsControls = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    final reserveMacTrafficLights =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final canGoBack = widget.location != '/' && widget.location.isNotEmpty;
    final closeAction =
        widget.onRequestClose ?? () => unawaited(DesktopWindowControls.close());
    final compactNav = width < 1080;

    final headerTopRow = SizedBox(
      height: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => unawaited(DesktopWindowControls.startDrag()),
              onDoubleTap: () => unawaited(_handleToggleMaximize()),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1300),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: 20,
                  end: reserveMacTrafficLights ? 76 : 20,
                  top: 14,
                  bottom: 14,
                ),
                child: Row(
                  children: [
                    if (canGoBack) ...[
                      _TitlebarBackPill(
                        hp: hp,
                        isDark: widget.isDark,
                        onTap: widget.onBackTap,
                      ),
                      const SizedBox(width: 12),
                    ],
                    // Brand logo (`.brand` — exact website 64px emblem & 94×26 wordmark)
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
                                SvgPicture.asset(
                                  'assets/images/favicon.svg',
                                  width: 56,
                                  height: 64,
                                  fit: BoxFit.contain,
                                  colorFilter: ColorFilter.mode(
                                    hp.logo,
                                    BlendMode.srcIn,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                SvgPicture.asset(
                                  'assets/images/typo_part1.svg',
                                  width: 94,
                                  height: 26,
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

                    // Center inline smart search (`.search-container` — full flex width like website)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: TapRegion(
                          groupId: _kSearchTapRegionGroup,
                          child: CompositedTransformTarget(
                            link: _searchLayerLink,
                            child: SizedBox(
                              key: _searchFieldKey,
                              height: 48,
                              child: CallbackShortcuts(
                                bindings: <ShortcutActivator, VoidCallback>{
                                  const SingleActivator(
                                    LogicalKeyboardKey.escape,
                                  ): () =>
                                      _dismissSearchDropdown(unfocus: true),
                                },
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _focusNode,
                                  contextMenuBuilder:
                                      buildAsbTextContextMenu,
                                  onChanged: _onQueryChanged,
                                  onTap: () {
                                    if (_query.trim().isNotEmpty) {
                                      _showOrUpdateSearchOverlay();
                                    }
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
                                    fillColor: _searchFocused
                                        ? hp.bg
                                        : hp.surfaceHover,
                                    contentPadding:
                                        const EdgeInsetsDirectional.fromSTEB(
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
                                          padding:
                                              const EdgeInsetsDirectional.only(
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
                                    suffixIconConstraints:
                                        const BoxConstraints(
                                      minHeight: 44,
                                      minWidth: 44,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius:
                                          BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: hp.border,
                                        width: 1.5,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius:
                                          BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: hp.border,
                                        width: 1.5,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius:
                                          BorderRadius.circular(12),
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
                        ),
                      ),
                    ),

                    // Far left (RTL end): Account + Theme toggle (`.header-actions`)
                    _AccountPillButton(
                      hp: hp,
                      isLoggedIn: widget.isLoggedIn,
                      selected: widget.location.startsWith('/profile'),
                      onTap: widget.onProfileTap,
                    ),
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

    return ColoredBox(
      color: hp.bg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showWindowsControls)
            SizedBox(
              height: 36,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (_) =>
                          unawaited(DesktopWindowControls.startDrag()),
                      onDoubleTap: () => unawaited(_handleToggleMaximize()),
                    ),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Container(
                            height: 28,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: widget.isDark
                                  ? const Color(0xFF222222)
                                  : const Color(0xFFFBF8F0),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: hp.border, width: 1),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x10000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _WindowControlButton(
                                  isDark: widget.isDark,
                                  textColor: hp.textMuted,
                                  isClose: true,
                                  onTap: closeAction,
                                  icon: _WindowControlIcon.close,
                                ),
                                Container(
                                  width: 1,
                                  height: 12,
                                  color: hp.border.withValues(alpha: 0.7),
                                ),
                                _WindowControlButton(
                                  isDark: widget.isDark,
                                  textColor: hp.textMuted,
                                  tooltip: 'نمای تمام‌صفحه (\u2066F11\u2069)',
                                  onTap: () =>
                                      unawaited(_handleToggleFullscreen()),
                                  icon: (widget.onToggleFullscreen != null
                                          ? widget.isFullscreen
                                          : _isFullscreen)
                                      ? _WindowControlIcon.exitFullscreen
                                      : _WindowControlIcon.fullscreen,
                                ),
                                Container(
                                  width: 1,
                                  height: 12,
                                  color: hp.border.withValues(alpha: 0.7),
                                ),
                                _WindowControlButton(
                                  isDark: widget.isDark,
                                  textColor: hp.textMuted,
                                  onTap: () =>
                                      unawaited(_handleToggleMaximize()),
                                  icon: _isMaximized
                                      ? _WindowControlIcon.restore
                                      : _WindowControlIcon.maximize,
                                ),
                                Container(
                                  width: 1,
                                  height: 12,
                                  color: hp.border.withValues(alpha: 0.7),
                                ),
                                _WindowControlButton(
                                  isDark: widget.isDark,
                                  textColor: hp.textMuted,
                                  onTap: () => unawaited(
                                    DesktopWindowControls.minimize(),
                                  ),
                                  icon: _WindowControlIcon.minimize,
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (canGoBack && widget.hideHeaderBands)
                            _TitlebarBackPill(
                              hp: hp,
                              isDark: widget.isDark,
                              onTap: widget.onBackTap,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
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

class _TitlebarBackPill extends StatefulWidget {
  const _TitlebarBackPill({
    required this.hp,
    required this.isDark,
    required this.onTap,
  });

  final _AsbHeaderPalette hp;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_TitlebarBackPill> createState() => _TitlebarBackPillState();
}

class _TitlebarBackPillState extends State<_TitlebarBackPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fg = _hovered ? AsbColors.ochre : widget.hp.text;
    final capsuleBg = widget.isDark
        ? const Color(0xFF222222)
        : const Color(0xFFFBF8F0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: _hovered
                  ? AsbColors.ochre.withValues(alpha: 0.14)
                  : capsuleBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _hovered
                    ? AsbColors.ochre.withValues(alpha: 0.55)
                    : widget.hp.border,
                width: 1,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x10000000),
                  blurRadius: 6,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AsbSvgIcon(
                  AsbIcons.backArrow,
                  size: 15,
                  color: fg,
                ),
                const SizedBox(width: 6),
                Text(
                  'بازگشت',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _WindowControlIcon {
  minimize,
  maximize,
  restore,
  fullscreen,
  exitFullscreen,
  close,
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.onTap,
    required this.icon,
    required this.isDark,
    required this.textColor,
    this.isClose = false,
    this.tooltip,
  });

  final VoidCallback onTap;
  final _WindowControlIcon icon;
  final bool isDark;
  final Color textColor;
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
        ? (widget.isClose
            ? const Color(0xFFC93B3B)
            : AsbColors.ochre.withValues(alpha: 0.16))
        : Colors.transparent;
    final fg = _hovered
        ? (widget.isClose ? Colors.white : AsbColors.ochre)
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
          width: 36,
          height: 24,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(12.5, 12.5),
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
      ..strokeWidth = 1.45
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (icon) {
      case _WindowControlIcon.minimize:
        canvas.drawLine(
          Offset(1.0, size.height * 0.56),
          Offset(size.width - 1.0, size.height * 0.56),
          paint,
        );
      case _WindowControlIcon.maximize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1.0, 1.0, size.width - 2.0, size.height - 2.0),
            const Radius.circular(2.2),
          ),
          paint,
        );
      case _WindowControlIcon.restore:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.8, 3.0, size.width - 3.8, size.height - 3.8),
            const Radius.circular(1.8),
          ),
          paint,
        );
        final backPath = Path()
          ..moveTo(3.0, 2.8)
          ..lineTo(3.0, 1.0)
          ..lineTo(size.width - 1.0, 1.0)
          ..lineTo(size.width - 1.0, size.height - 3.0)
          ..lineTo(size.width - 2.8, size.height - 3.0);
        canvas.drawPath(backPath, paint);
      case _WindowControlIcon.fullscreen:
        final w = size.width;
        final h = size.height;
        const c = 3.2;
        canvas.drawPath(
          Path()
            ..moveTo(1.0, 1.0 + c)
            ..lineTo(1.0, 1.0)
            ..lineTo(1.0 + c, 1.0)
            ..moveTo(w - 1.0 - c, 1.0)
            ..lineTo(w - 1.0, 1.0)
            ..lineTo(w - 1.0, 1.0 + c)
            ..moveTo(1.0, h - 1.0 - c)
            ..lineTo(1.0, h - 1.0)
            ..lineTo(1.0 + c, h - 1.0)
            ..moveTo(w - 1.0 - c, h - 1.0)
            ..lineTo(w - 1.0, h - 1.0)
            ..lineTo(w - 1.0, h - 1.0 - c),
          paint,
        );
      case _WindowControlIcon.exitFullscreen:
        final w = size.width;
        final h = size.height;
        const d = 4.2;
        canvas.drawPath(
          Path()
            ..moveTo(1.0, d)
            ..lineTo(d, d)
            ..lineTo(d, 1.0)
            ..moveTo(w - d, 1.0)
            ..lineTo(w - d, d)
            ..lineTo(w - 1.0, d)
            ..moveTo(1.0, h - d)
            ..lineTo(d, h - d)
            ..lineTo(d, h - 1.0)
            ..moveTo(w - d, h - 1.0)
            ..lineTo(w - d, h - d)
            ..lineTo(w - 1.0, h - d),
          paint,
        );
      case _WindowControlIcon.close:
        canvas.drawLine(
          const Offset(1.5, 1.5),
          Offset(size.width - 1.5, size.height - 1.5),
          paint,
        );
        canvas.drawLine(
          Offset(size.width - 1.5, 1.5),
          Offset(1.5, size.height - 1.5),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _WindowControlGlyphPainter oldDelegate) {
    return oldDelegate.icon != icon || oldDelegate.color != color;
  }
}
