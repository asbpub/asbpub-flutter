import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Verbatim inline SVG paths copied from `asbpub/templates/_header.html`,
/// `_footer.html`, and `home_template.html` so every icon in the native app
/// matches the website pixel-for-pixel.
abstract final class AsbIcons {
  static const String moon =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>'
      '</svg>';

  static const String sun =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="5"/>'
      '<line x1="12" y1="1" x2="12" y2="3"/>'
      '<line x1="12" y1="21" x2="12" y2="23"/>'
      '<line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/>'
      '<line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/>'
      '<line x1="1" y1="12" x2="3" y2="12"/>'
      '<line x1="21" y1="12" x2="23" y2="12"/>'
      '<line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/>'
      '<line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/>'
      '</svg>';

  static const String backArrow =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<line x1="5" y1="12" x2="19" y2="12"/>'
      '<polyline points="12 5 19 12 12 19"/>'
      '</svg>';

  static const String homeOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>'
      '<polyline points="9 22 9 12 15 12 15 22"/>'
      '</svg>';

  static const String homeFilled =
      '<svg viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>'
      '<polyline points="9 22 9 12 15 12 15 22" fill="none"/>'
      '</svg>';

  static const String categoriesOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="3" width="7" height="7"/>'
      '<rect x="14" y="3" width="7" height="7"/>'
      '<rect x="14" y="14" width="7" height="7"/>'
      '<rect x="3" y="14" width="7" height="7"/>'
      '</svg>';

  static const String categoriesFilled =
      '<svg viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="3" width="7" height="7"/>'
      '<rect x="14" y="3" width="7" height="7"/>'
      '<rect x="14" y="14" width="7" height="7"/>'
      '<rect x="3" y="14" width="7" height="7"/>'
      '</svg>';

  static const String profileOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/>'
      '<circle cx="12" cy="7" r="4"/>'
      '</svg>';

  static const String profileFilled =
      '<svg viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/>'
      '<circle cx="12" cy="7" r="4"/>'
      '</svg>';

  static const String flashFiction =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/>'
      '</svg>';

  static const String shortStory =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 7v14"/>'
      '<path d="M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z"/>'
      '</svg>';

  static const String novelette =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/>'
      '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>'
      '<polyline points="10 2 10 10 13 7 16 10 16 2"/>'
      '</svg>';

  static const String novel =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/>'
      '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>'
      '</svg>';

  static const String nonFiction =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20.24 12.24a6 6 0 0 0-8.49-8.49L5 10.5V19h8.5z"/>'
      '<line x1="16" y1="8" x2="2" y2="22"/>'
      '<line x1="17.5" y1="15" x2="9" y2="15"/>'
      '</svg>';

  static const String magazine =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 22h16a2 2 0 0 0 2-2V4a2 2 0 0 0-2-2H8a2 2 0 0 0-2 2v16a2 2 0 0 1-2 2Zm0 0a2 2 0 0 1-2-2v-9c0-1.1.9-2 2-2h2"/>'
      '<path d="M18 14h-8"/>'
      '<path d="M15 18h-5"/>'
      '<path d="M10 6h8v4h-8V6Z"/>'
      '</svg>';

  static const String heart =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z"/>'
      '</svg>';

  static const String continueReader =
      '<svg viewBox="0 0 512 512" fill="currentColor">'
      '<path d="M314 1.5c-22.7 5.1-42.4 24-48 46-4 15.7-1.8 33.9 5.6 47.4 5.2 9.3 17.9 21.6 26.8 25.9 11.1 5.4 21.3 7.6 32.6 6.9 16.8-1 30.1-6.9 42-18.9 12-12 18.3-27.4 18.3-44.8 0-23.5-12.1-44.2-32.6-55.9-12.2-6.9-31.1-9.7-44.7-6.6z"/>'
      '<path d="M68.6 57.9c-9 25.7-9.7 28.1-8.4 30 .9 1.2 21.9 24 46.9 50.8s46 49.5 46.7 50.5c1.1 1.5 1 3-.4 8.8-4 16.7 2.9 33.5 16.8 40.6 12.2 6.2 46.5 12.4 69.3 12.4 18.2 0 40-2.6 59-7.1 4.4-1 8.3-1.9 8.7-1.9 1.1 0 14.3 24.7 19.4 36.2 7.8 17.5 18.5 50 17 51.5-.5.6-19.8-17-40.7-37.3-7.5-7.2-15.8-14.6-18.4-16.4-16.1-11.1-37.7-9.9-53.5 2.9-6 4.9-8.5 7.7-19.3 22.8-5.1 7-17.7 24-28 37.7-25 33-38.4 53-48.7 72.3l-4.3 8.1-47.1.4c-46 .5-47.2.5-53.4 2.8-19.5 7-31 27.4-28.1 49.9 2.1 17 12 30.2 27.2 36.5l5.2 2.1 206.4.3c233.2.3 210.5 1.1 229.7-8.3 20.5-10.1 32.6-25.2 38-47.4 3.2-13 1.3-70.1-3.6-108.1-8.4-64.3-26.9-121.8-55-170.5-7.7-13.3-12.1-19.4-19.1-26.2-12.9-12.3-26.6-18.2-44.9-19-23.6-1.1-45.6 7.2-63.3 24-4.7 4.5-7.4 6.1-14.5 8.7-24.9 9-42.2 12.3-65.7 12.3-14.9 0-20.5-.5-32.7-2.9-2.6-.5-2.7-.7-1.3-2.7 1.4-2.2-1-4.9-63.5-71.7-35.7-38.2-65.2-69.6-65.7-69.7-.4-.2-5.2 12.3-10.7 27.6zm71.9 50.7c31.7 33.9 57.5 61.8 57.3 62-.3.2-3.4.1-7-.3l-6.7-.6-48.7-52.3-48.7-52.3-7.5 7c-4.1 3.8-7.6 6.8-7.8 6.6C71 78.3 82.1 47 82.6 47c.2 0 26.2 27.7 57.9 61.6zM286 401.4c11 9.8 20.3 18.2 20.6 18.7s-14.7.9-34.1.9c-30.5 0-34.6-.2-34.3-1.5.4-2.2 26-36.6 27-36.3.4.2 9.8 8.3 20.8 18.2z"/>'
      '</svg>';

  static const String creators =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/>'
      '<circle cx="9" cy="7" r="4"/>'
      '<path d="M23 21v-2a4 4 0 0 0-3-3.87"/>'
      '<path d="M16 3.13a4 4 0 0 1 0 7.75"/>'
      '</svg>';

  static const String lock =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="11" width="18" height="11" rx="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 10 0v4"/>'
      '</svg>';

  static const String check =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="20 6 9 17 4 12"/>'
      '</svg>';

  static const String chevronUp =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="18 15 12 9 6 15"/>'
      '</svg>';
}

class AsbSvgIcon extends StatelessWidget {
  const AsbSvgIcon(
    this.svg, {
    super.key,
    this.size = 24,
    this.color,
  });

  final String svg;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color != null
        ? svg.replaceAll(
            'currentColor',
            '#${color!.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
          )
        : svg;
    return SvgPicture.string(
      resolved,
      width: size,
      height: size,
    );
  }
}
