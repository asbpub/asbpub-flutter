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

  static const String seriesStack =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M2 16V4a2 2 0 0 1 2-2h11"/>'
      '<path d="M5 14H4a2 2 0 1 0 0 4h1"/>'
      '<path d="M22 18H11a2 2 0 1 0 0 4h10.5a.5.5 0 0 0 .5-.5v-15a.5.5 0 0 0-.5-.5H11a2 2 0 0 0-2 2v12"/>'
      '</svg>';

  static const String continueReading =
      '<svg viewBox="0 0 512 512" fill="currentColor">'
      '<path d="M314 1.5c-22.7 5.1-42.4 24-48 46-4 15.7-1.8 33.9 5.6 47.4 5.2 9.3 17.9 21.6 26.8 25.9 11.1 5.4 21.3 7.6 32.6 6.9 16.8-1 30.1-6.9 42-18.9 12-12 18.3-27.4 18.3-44.8 0-23.5-12.1-44.2-32.6-55.9-12.2-6.9-31.1-9.7-44.7-6.6z"/>'
      '<path d="M68.6 57.9c-9 25.7-9.7 28.1-8.4 30 .9 1.2 21.9 24 46.9 50.8s46 49.5 46.7 50.5c1.1 1.5 1 3-.4 8.8-4 16.7 2.9 33.5 16.8 40.6 12.2 6.2 46.5 12.4 69.3 12.4 18.2 0 40-2.6 59-7.1 4.4-1 8.3-1.9 8.7-1.9 1.1 0 14.3 24.7 19.4 36.2 7.8 17.5 18.5 50 17 51.5-.5.6-19.8-17-40.7-37.3-7.5-7.2-15.8-14.6-18.4-16.4-16.1-11.1-37.7-9.9-53.5 2.9-6 4.9-8.5 7.7-19.3 22.8-5.1 7-17.7 24-28 37.7-25 33-38.4 53-48.7 72.3l-4.3 8.1-47.1.4c-46 .5-47.2.5-53.4 2.8-19.5 7-31 27.4-28.1 49.9 2.1 17 12 30.2 27.2 36.5l5.2 2.1 206.4.3c233.2.3 210.5 1.1 229.7-8.3 20.5-10.1 32.6-25.2 38-47.4 3.2-13 1.3-70.1-3.6-108.1-8.4-64.3-26.9-121.8-55-170.5-7.7-13.3-12.1-19.4-19.1-26.2-12.9-12.3-26.6-18.2-44.9-19-23.6-1.1-45.6 7.2-63.3 24-4.7 4.5-7.4 6.1-14.5 8.7-24.9 9-42.2 12.3-65.7 12.3-14.9 0-20.5-.5-32.7-2.9-2.6-.5-2.7-.7-1.3-2.7 1.4-2.2-1-4.9-63.5-71.7-35.7-38.2-65.2-69.6-65.7-69.7-.4-.2-5.2 12.3-10.7 27.6zm71.9 50.7c31.7 33.9 57.5 61.8 57.3 62-.3.2-3.4.1-7-.3l-6.7-.6-48.7-52.3-48.7-52.3-7.5 7c-4.1 3.8-7.6 6.8-7.8 6.6C71 78.3 82.1 47 82.6 47c.2 0 26.2 27.7 57.9 61.6zM286 401.4c11 9.8 20.3 18.2 20.6 18.7s-14.7.9-34.1.9c-30.5 0-34.6-.2-34.3-1.5.4-2.2 26-36.6 27-36.3.4.2 9.8 8.3 20.8 18.2z"/>'
      '</svg>';

  static const String myBooks =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/>'
      '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>'
      '</svg>';

  static const String novel =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M5 3.5h12.5A2.5 2.5 0 0 1 20 6v13.5a1.5 1.5 0 0 1-1.5 1.5H6a2 2 0 0 1-2-2V5.5a2 2 0 0 1 1-2z"/>'
      '<path d="M8.5 3.5V17.5"/>'
      '<path d="M4 17.5h16"/>'
      '<line x1="4" y1="8" x2="8.5" y2="8"/>'
      '<line x1="4" y1="13" x2="8.5" y2="13"/>'
      '<line x1="11.5" y1="9" x2="16.5" y2="9"/>'
      '<line x1="12.5" y1="12.5" x2="15.5" y2="12.5"/>'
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

  static const String topicsCompass =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="10"/>'
      '<polygon points="16.24 7.76 14.12 14.12 7.76 16.24 9.88 9.88 16.24 7.76"/>'
      '</svg>';

  static const String heart =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z"/>'
      '</svg>';

  static const String heartFilled =
      '<svg viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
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
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="4" y="11" width="16" height="10" rx="2.5"/>'
      '<path d="M8 11V7.5a4 4 0 0 1 8 0V11"/>'
      '<circle cx="12" cy="16" r="1.2" fill="currentColor" stroke="none"/>'
      '</svg>';

  static const String check =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="20 6 9 17 4 12"/>'
      '</svg>';

  static const String chevronUp =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="18 15 12 9 6 15"/>'
      '</svg>';

  static const String close =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<line x1="18" y1="6" x2="6" y2="18"/>'
      '<line x1="6" y1="6" x2="18" y2="18"/>'
      '</svg>';

  static const String telegram =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M9.78 18.65l.28-4.23 7.68-6.92c.34-.31-.07-.46-.52-.19L7.74 13.3 3.64 12c-.88-.25-.89-.86.2-1.3l15.97-6.16c.73-.33 1.43.18 1.15 1.3l-2.72 12.81c-.19.91-.74 1.13-1.5.71l-4.14-3.05-2 1.92c-.23.23-.42.42-.83.42z"/>'
      '</svg>';

  static const String whatsapp =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M20.52 3.48A11.86 11.86 0 0 0 12.06 0C5.47 0 .1 5.36.1 11.96c0 2.11.55 4.17 1.6 5.99L0 24l6.2-1.62a11.92 11.92 0 0 0 5.85 1.5h.01c6.59 0 11.95-5.36 11.95-11.96 0-3.19-1.24-6.19-3.49-8.44ZM12.06 21.86h-.01a9.9 9.9 0 0 1-5.05-1.38l-.36-.22-3.68.96.98-3.59-.24-.37a9.89 9.89 0 0 1-1.52-5.3c0-5.48 4.46-9.94 9.94-9.94 2.65 0 5.15 1.04 7.03 2.91a9.88 9.88 0 0 1 2.9 7.03c0 5.48-4.46 9.94-9.94 9.94Zm5.45-7.45c-.3-.15-1.77-.87-2.04-.97-.27-.1-.47-.15-.67.15-.2.3-.77.97-.94 1.17-.17.2-.35.22-.65.07-.3-.15-1.26-.46-2.4-1.48-.89-.79-1.48-1.77-1.66-2.07-.17-.3-.02-.46.13-.61.13-.13.3-.35.45-.52.15-.17.2-.3.3-.5.1-.2.05-.37-.02-.52-.07-.15-.67-1.62-.92-2.22-.24-.58-.49-.5-.67-.51-.17-.01-.37-.01-.57-.01-.2 0-.52.07-.8.37-.27.3-1.04 1.02-1.04 2.49s1.07 2.89 1.22 3.09c.15.2 2.1 3.21 5.09 4.5.71.31 1.27.49 1.7.63.71.23 1.36.2 1.87.12.57-.09 1.77-.72 2.02-1.42.25-.7.25-1.29.17-1.42-.07-.12-.27-.2-.57-.35Z"/>'
      '</svg>';

  static const String xTwitter =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M18.9 2H22l-7.6 8.7L23.3 22h-7l-5.5-7.2L4.5 22H1.4l8.1-9.3L1 2h7.2l5 6.6L18.9 2zm-1.2 18h1.7L7.4 3.9H5.6L17.7 20z"/>'
      '</svg>';

  static const String instagram =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M12 2.163c3.204 0 3.584.012 4.85.07 3.252.148 4.771 1.691 4.919 4.919.058 1.265.069 1.645.069 4.849 0 3.205-.012 3.584-.069 4.849-.149 3.225-1.664 4.771-4.919 4.919-1.266.058-1.644.07-4.85.07-3.204 0-3.584-.012-4.849-.07-3.26-.149-4.771-1.699-4.919-4.92-.058-1.265-.07-1.644-.07-4.849 0-3.204.013-3.583.07-4.849.149-3.227 1.664-4.771 4.919-4.919 1.266-.057 1.645-.069 4.849-.069zm0-2.163c-3.259 0-3.667.014-4.947.072-4.358.2-6.78 2.618-6.98 6.98-.059 1.281-.073 1.689-.073 4.948 0 3.259.014 3.668.072 4.948.2 4.358 2.618 6.78 6.98 6.98 1.281.058 1.689.072 4.948.072 3.259 0 3.668-.014 4.948-.072 4.354-.2 6.782-2.618 6.979-6.98.059-1.28.073-1.689.073-4.948 0-3.259-.014-3.667-.072-4.947-.196-4.354-2.617-6.78-6.979-6.98-1.281-.059-1.69-.073-4.949-.073zm0 5.838c-3.403 0-6.162 2.759-6.162 6.162s2.759 6.163 6.162 6.163 6.162-2.759 6.162-6.163c0-3.403-2.759-6.162-6.162-6.162zm0 10.162c-2.209 0-4-1.79-4-4 0-2.209 1.791-4 4-4s4 1.791 4 4c0 2.21-1.791 4-4 4zm6.406-11.845c-.796 0-1.441.645-1.441 1.44s.645 1.44 1.441 1.44c.795 0 1.439-.645 1.439-1.44s-.644-1.44-1.439-1.44z"/>'
      '</svg>';

  static const String glasses =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="5.6" cy="14.6" r="3.2"/>'
      '<circle cx="18.4" cy="14.6" r="3.2"/>'
      '<path d="M8.8 14.6h6.4M2.4 14.6 1.4 10M21.6 14.6 22.6 10"/>'
      '</svg>';

  static const String unlock =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="11" width="18" height="11" rx="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 9.9-1"/>'
      '</svg>';

  static const String bookmarkPlus =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M2 5h6a3 3 0 0 1 3 3v12a2.5 2.5 0 0 0-2.5-2.5H2z"/>'
      '<path d="M13 8a3 3 0 0 1 3-3h1"/>'
      '<path d="M13 20V8"/>'
      '<path d="M19 5v6M16 8h6"/>'
      '<path d="M22 13v4.5H15.5A2.5 2.5 0 0 0 13 20"/>'
      '</svg>';

  static const String libraryBooks =
      '<svg viewBox="0 0 64 64" fill="currentColor">'
      '<path d="M62.9994125,39.4741516h-1.9568176c-2.3530006-5.0440025-2.3532982-9.9673023,0-15.0459023h1.9568176c0.5526848,0,1-0.4477997,1-1c0-0.5522995-0.4473152-1-1-1H25.8977966v-0.7432003h31.9053001c0.5527,0,1-0.4476986,1-1c0-0.5521984-0.4473-1-1-1h-1.9568024c-2.3532982-5.0436993-2.3522987-9.9664993,0.0003014-15.0463991h1.956501c0.5527,0,1-0.4477,1-1c0-0.5521998-0.4473-1-1-1H5.2444973c-0.3632998,0-0.6981997,0.1973-0.875,0.5152001C0.7366974,9.70895,0.7522975,15.7949495,4.414412,21.2431507c0.1855855,0.2763996,0.4970856,0.4418983,0.8300853,0.4418983h10.1299143v0.7432003h-4.9336147c-0.3632994,0-0.6981993,0.1972008-0.875,0.5151005C5.9319973,29.4980507,5.9475975,35.58395,9.6106968,41.0322495c0.1856003,0.2763023,0.4971008,0.4419022,0.8301001,0.4419022h52.5586166c0.5526848,0,1-0.4478035,1-1C63.9994125,39.9218483,63.5520973,39.4741516,62.9994125,39.4741516z M17.3744125,11.6435499h6.5233841v17.3358994l-2.8486004-1.2915001c-0.2636986-0.1191006-0.5625-0.1191006-0.8261986,0l-2.8485851,1.2915001V11.6435499z M5.7874975,19.6850491c-2.875-4.5765991-2.8574002-9.5087986,0.0537-15.0463991h47.8217964c-2.0849991,5.0116997-2.0861969,10.0642004-0.0029984,15.0463991H25.8977966v-8.0414991h16.0458984c0.552803,0,1-0.4476995,1-1c0-0.5522003-0.447197-1-1-1H12.1126976c-0.5528002,0-1,0.4477997-1,1c0,0.5523005,0.4471998,1,1,1h3.261714v8.0414991H5.7874975z M11.0374975,24.4282494h4.3369141v6.1025009c0,0.3398991,0.1727858,0.6562996,0.4580002,0.8402996c0.2860861,0.1846008,0.6464853,0.2115002,0.9550848,0.0704002l3.8486004-1.7446995l3.8486004,1.7446995c0.1318989,0.0599995,0.2724991,0.0893002,0.4130993,0.0893002c0.1895008,0,0.3780003-0.0536995,0.5419998-0.1597004c0.2852001-0.184,0.4580002-0.5004005,0.4580002-0.8402996v-6.1025009h32.9612007c-2.085701,5.0107002-2.0862007,10.0629997-0.0023994,15.0459023H10.9827976C8.1077976,34.8974495,8.125412,29.9658508,11.0374975,24.4282494z"/>'
      '<path d="M54.1919975,44.3154488h1.9567986c0.5527,0,1-0.4477997,1-1c0-0.5522995-0.4473-1-1-1H3.5901973c-0.3632998,0-0.6982,0.1972008-0.875,0.5151024c-3.6346998,6.5546989-3.6190999,12.6405983,0.0449002,18.0888977c0.1866,0.2764015,0.4970999,0.4419022,0.8300998,0.4419022h52.5585976c0.5527,0,1-0.4477997,1-1c0-0.5522995-0.4473-1-1-1h-1.9567986C51.8389969,54.3168488,51.8387947,49.3940506,54.1919975,44.3154488z M4.1321974,59.361351c-2.8759999-4.5767021-2.8583999-9.5088005,0.0546999-15.0459023h47.8215141c-2.0857162,5.0107002-2.0859146,10.0627022-0.0024147,15.0459023H4.1321974z"/>'
      '</svg>';

  static const String shelfBooks =
      '<svg viewBox="0 0 50 50" fill="currentColor">'
      '<path d="M7.8125 3C7.335938 3.089844 6.992188 3.511719 7 4L7 31L3 31C2.96875 31 2.9375 31 2.90625 31C2.390625 31.046875 1.996094 31.480469 2 32L2 36C2 36.550781 2.449219 37 3 37L6 37L6 44.5C6 45.867188 7.132813 47 8.5 47C9.867188 47 11 45.867188 11 44.5L11 37L39 37L39 44.5C39 45.867188 40.132813 47 41.5 47C42.867188 47 44 45.867188 44 44.5L44 37L47 37C47.550781 37 48 36.550781 48 36L48 32C48 31.449219 47.550781 31 47 31L43.875 31C43.902344 30.867188 43.902344 30.726563 43.875 30.59375L38.8125 9.1875C38.703125 8.671875 38.210938 8.328125 37.6875 8.40625C37.667969 8.414063 37.644531 8.425781 37.625 8.4375L32.75 9.59375C32.378906 9.679688 32.085938 9.972656 32 10.34375L32 10C32 9.449219 31.550781 9 31 9L25 9L25 4C25 3.449219 24.550781 3 24 3L16.0625 3C16.042969 3 16.019531 3 16 3L8 3C7.96875 3 7.9375 3 7.90625 3C7.875 3 7.84375 3 7.8125 3 Z M 9 5L15 5L15 31L9 31 Z M 17 5L23 5L23 9.90625C23 9.9375 23 9.96875 23 10L23 31L17 31 Z M 10.71875 7C10.167969 7.078125 9.78125 7.589844 9.859375 8.140625C9.9375 8.691406 10.449219 9.078125 11 9L13 9C13.359375 9.003906 13.695313 8.816406 13.878906 8.503906C14.058594 8.191406 14.058594 7.808594 13.878906 7.496094C13.695313 7.183594 13.359375 6.996094 13 7L11 7C10.96875 7 10.9375 7 10.90625 7C10.875 7 10.84375 7 10.8125 7C10.78125 7 10.75 7 10.71875 7 Z M 18.71875 7C18.167969 7.078125 17.78125 7.589844 17.859375 8.140625C17.9375 8.691406 18.449219 9.078125 19 9L21 9C21.359375 9.003906 21.695313 8.816406 21.878906 8.503906C22.058594 8.191406 22.058594 7.808594 21.878906 7.496094C21.695313 7.183594 21.359375 6.996094 21 7L19 7C18.96875 7 18.9375 7 18.90625 7C18.875 7 18.84375 7 18.8125 7C18.78125 7 18.75 7 18.71875 7 Z M 37.09375 10.59375L37.71875 13.28125C37.507813 12.902344 37.082031 12.703125 36.65625 12.78125C36.625 12.789063 36.59375 12.800781 36.5625 12.8125L35.59375 13.03125C35.1875 13.101563 34.867188 13.410156 34.78125 13.8125L34.1875 11.28125 Z M 32 10.78125L36.78125 31L32 31 Z M 25 11L30 11L30 31L25 31 Z M 26.71875 13C26.167969 13.078125 25.78125 13.589844 25.859375 14.140625C25.9375 14.691406 26.449219 15.078125 27 15L28 15C28.359375 15.003906 28.695313 14.816406 28.878906 14.503906C29.058594 14.191406 29.058594 13.808594 28.878906 13.496094C28.695313 13.183594 28.359375 12.996094 28 13L27 13C26.96875 13 26.9375 13 26.90625 13C26.875 13 26.84375 13 26.8125 13C26.78125 13 26.75 13 26.71875 13 Z M 37.84375 13.84375L40.875 26.6875C40.652344 26.445313 40.324219 26.332031 40 26.375C39.945313 26.382813 39.894531 26.390625 39.84375 26.40625C39.824219 26.414063 39.800781 26.425781 39.78125 26.4375L38.8125 26.65625C38.40625 26.726563 38.085938 27.035156 38 27.4375L35 14.6875C35.265625 14.984375 35.683594 15.09375 36.0625 14.96875L37.03125 14.75C37.476563 14.664063 37.808594 14.292969 37.84375 13.84375 Z M 10.71875 27C10.167969 27.078125 9.78125 27.589844 9.859375 28.140625C9.9375 28.691406 10.449219 29.078125 11 29L13 29C13.359375 29.003906 13.695313 28.816406 13.878906 28.503906C14.058594 28.191406 14.058594 27.808594 13.878906 27.496094C13.695313 27.183594 13.359375 26.996094 13 27L11 27C10.96875 27 10.9375 27 10.90625 27C10.875 27 10.84375 27 10.8125 27C10.78125 27 10.75 27 10.71875 27 Z M 18.71875 27C18.167969 27.078125 17.78125 27.589844 17.859375 28.140625C17.9375 28.691406 18.449219 29.078125 19 29L21 29C21.359375 29.003906 21.695313 28.816406 21.878906 28.503906C22.058594 28.191406 22.058594 27.808594 21.878906 27.496094C21.695313 27.183594 21.359375 26.996094 21 27L19 27C18.96875 27 18.9375 27 18.90625 27C18.875 27 18.84375 27 18.8125 27C18.78125 27 18.75 27 18.71875 27 Z M 26.71875 27C26.167969 27.078125 25.78125 27.589844 25.859375 28.140625C25.9375 28.691406 26.449219 29.078125 27 29L28 29C28.359375 29.003906 28.695313 28.816406 28.878906 28.503906C29.058594 28.191406 29.058594 27.808594 28.878906 27.496094C28.695313 27.183594 28.359375 26.996094 28 27L27 27C26.96875 27 26.9375 27 26.90625 27C26.875 27 26.84375 27 26.8125 27C26.78125 27 26.75 27 26.71875 27 Z M 41.09375 27.625L41.6875 30.0625L38.78125 30.75L38.21875 28.3125C38.484375 28.609375 38.902344 28.71875 39.28125 28.59375L40.25 28.375C40.65625 28.320313 40.992188 28.023438 41.09375 27.625 Z M 4 33L46 33L46 35L4 35 Z M 8 37L9 37L9 44.5C9 44.785156 8.785156 45 8.5 45C8.214844 45 8 44.785156 8 44.5 Z M 41 37L42 37L42 44.5C42 44.785156 41.785156 45 41.5 45C41.214844 45 41 44.785156 41 44.5Z"/>'
      '</svg>';

  static const String share =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="18" cy="5" r="3"/>'
      '<circle cx="6" cy="12" r="3"/>'
      '<circle cx="18" cy="19" r="3"/>'
      '<line x1="8.59" y1="13.51" x2="15.42" y2="17.49"/>'
      '<line x1="15.41" y1="6.51" x2="8.59" y2="10.49"/>'
      '</svg>';

  static const String commentBubble =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>'
      '</svg>';

  static const String calendar =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="5" width="18" height="16" rx="2"/>'
      '<path d="M3 10h18M8 3v4M16 3v4"/>'
      '</svg>';

  static const String clock =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="9"/>'
      '<path d="M12 7v5l3 3"/>'
      '</svg>';

  static const String eye =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7-10-7-10-7z"/>'
      '<circle cx="12" cy="12" r="3"/>'
      '</svg>';

  static const String likeHeart =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 21s-7-4.4-9.5-9C.6 8.1 3 4 7 4c2 0 3.6 1.1 5 3 1.4-1.9 3-3 5-3 4 0 6.4 4.1 4.5 8-2.5 4.6-9.5 9-9.5 9z"/>'
      '</svg>';

  static const String likeHeartFilled =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M12 21s-7-4.4-9.5-9C.6 8.1 3 4 7 4c2 0 3.6 1.1 5 3 1.4-1.9 3-3 5-3 4 0 6.4 4.1 4.5 8-2.5 4.6-9.5 9-9.5 9z"/>'
      '</svg>';

  static const String gift = libTileGifts;

  static const String notebook =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M2 6h4"/>'
      '<path d="M2 10h4"/>'
      '<path d="M2 14h4"/>'
      '<path d="M2 18h4"/>'
      '<rect width="16" height="20" x="4" y="2" rx="2"/>'
      '<path d="M9.5 8h5"/>'
      '<path d="M9.5 12H16"/>'
      '<path d="M9.5 16H14"/>'
      '</svg>';

  static const String notePage =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M16 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8Z"/>'
      '<path d="M15 3v4a2 2 0 0 0 2 2h4"/>'
      '<path d="M8 13h8"/>'
      '<path d="M8 17h5"/>'
      '</svg>';

  static const String newsletterMail =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M21.2 8.4c.5.38.8.97.8 1.6v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V10a2 2 0 0 1 .8-1.6l8-6a2 2 0 0 1 2.4 0l8 6Z"/>'
      '<path d="m22 10-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 10"/>'
      '</svg>';

  static const String receipt =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 2v20l2-1 2 1 2-1 2 1 2-1 2 1 2-1 2 1V2l-2 1-2-1-2 1-2-1-2 1-2-1-2 1Z"/>'
      '<path d="M8 7h8"/>'
      '<path d="M8 11h8"/>'
      '<path d="M8 15h5"/>'
      '</svg>';

  static const String sortLines =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 6h18"/>'
      '<path d="M7 12h10"/>'
      '<path d="M10 18h4"/>'
      '</svg>';

  static const String categoryGridRounded =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="3" width="7" height="7" rx="1"/>'
      '<rect x="14" y="3" width="7" height="7" rx="1"/>'
      '<rect x="3" y="14" width="7" height="7" rx="1"/>'
      '<rect x="14" y="14" width="7" height="7" rx="1"/>'
      '</svg>';

  static const String latestClock =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="10"/>'
      '<polyline points="12 6 12 12 16 14"/>'
      '</svg>';

  static const String checkCircle =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="9"/>'
      '<path d="M8 12.5l2.7 2.7L16 9.8"/>'
      '</svg>';

  static const String chevronRight =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 4 L17 12 L9 20"/>'
      '</svg>';

  static const String chevronLeft =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M15 4 L7 12 L15 20"/>'
      '</svg>';

  static const String chevronDown =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M6 9 L12 15 L18 9"/>'
      '</svg>';

  static const String replyArrow =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 14 4 9l5-5"/>'
      '<path d="M20 20v-7a4 4 0 0 0-4-4H4"/>'
      '</svg>';

  static const String pencil =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 20h9"/>'
      '<path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>'
      '</svg>';

  static const String linkedin =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433c-1.144 0-2.063-.926-2.065-2.065 0-1.138.920-2.063 2.063-2.063 1.14 0 2.064.925 2.064 2.063 0 1.139-.925 2.065-2.064 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z"/>'
      '</svg>';

  static const String linkChain =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 15l6-6M8 12l-3 3a3 3 0 1 0 4 4l3-3M16 12l3-3a3 3 0 1 0-4-4l-3 3"/>'
      '</svg>';

  static const String globe =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="10"/>'
      '<line x1="2" y1="12" x2="22" y2="12"/>'
      '<path d="M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/>'
      '</svg>';

  static const String facebook =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M9.101 23.691v-7.98H6.627v-3.667h2.474v-1.58c0-4.085 1.848-5.978 5.858-5.978.401 0 .955.042 1.468.103a8.68 8.68 0 0 1 1.141.195v3.325a8.623 8.623 0 0 0-.653-.036 26.805 26.805 0 0 0-.733-.009c-.707 0-1.259.096-1.675.309a1.686 1.686 0 0 0-.679.622c-.258.42-.374.995-.374 1.752v1.297h3.919l-.386 2.103-.287 1.564h-3.246v8.245C19.396 23.238 24 18.179 24 12.044c0-6.627-5.373-12-12-12s-12 5.373-12 12c0 5.628 3.874 10.35 9.101 11.647Z"/>'
      '</svg>';

  static const String goodreads =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M11.43 23.995c-3.608-.208-6.274-2.077-6.448-5.078.695.007 1.375-.013 2.07-.006.224 1.342 1.065 2.43 2.683 3.026 1.583.496 3.737.46 5.082-.174 1.351-.636 2.145-1.822 2.503-3.577.212-1.042.236-1.734.231-2.92l-.005-1.631h-.059c-1.245 2.564-3.315 3.53-5.59 3.475-5.74-.054-7.68-4.534-7.528-8.606.01-5.241 3.22-8.537 7.557-8.495 2.354-.14 4.605 1.362 5.554 3.37l.059.002.002-2.918 2.099.004-.002 15.717c-.193 7.04-4.376 7.89-8.209 7.811zm6.1-15.633c-.096-3.26-1.601-6.62-5.503-6.645-3.954-.017-5.625 3.592-5.604 6.85-.013 3.439 1.643 6.305 4.703 6.762 4.532.591 6.551-3.411 6.404-6.967z"/>'
      '</svg>';

  static const String collabHandshake =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="m11 17 2 2a1 1 0 1 0 3-3"/>'
      '<path d="m14 14 2.5 2.5a1 1 0 1 0 3-3l-3.88-3.88a3 3 0 0 0-4.24 0l-.88.88a1 1 0 1 1-3-3l2.81-2.81a5.79 5.79 0 0 1 7.06-.87l.47.28a2 2 0 0 0 1.42.25L21 4"/>'
      '<path d="m21 3 1 11h-2"/>'
      '<path d="M3 3 2 14l6.5 6.5a1 1 0 1 0 3-3"/>'
      '<path d="M3 4h8"/>'
      '</svg>';

  static const String collabDoc =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/>'
      '<polyline points="14 2 14 8 20 8"/>'
      '<line x1="16" y1="13" x2="8" y2="13"/>'
      '<line x1="16" y1="17" x2="8" y2="17"/>'
      '<polyline points="10 9 9 9 8 9"/>'
      '</svg>';

  static const String externalLink =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>'
      '<polyline points="15 3 21 3 21 9"/>'
      '<line x1="10" y1="14" x2="21" y2="3"/>'
      '</svg>';

  static const String privacyShield =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 3l7 3v5c0 4.4-2.9 7.8-7 9.8C7.9 18.8 5 15.4 5 11V6z"/>'
      '<circle cx="12" cy="11" r="2.1"/>'
      '<path d="M12 13.1V16"/>'
      '</svg>';

  static const String privacyIdCard =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="5" width="18" height="14" rx="2"/>'
      '<circle cx="8.5" cy="11" r="2"/>'
      '<path d="M5.5 16c.5-1.5 1.6-2.2 3-2.2s2.5.7 3 2.2"/>'
      '<path d="M14 10h4"/>'
      '<path d="M14 13.5h3"/>'
      '</svg>';

  static const String privacyHelpCircle =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="9"/>'
      '<path d="M9.4 9.2a2.7 2.7 0 1 1 3.9 2.4c-.8.4-1.1 1-1.1 1.8"/>'
      '<path d="M12 16.6h.01"/>'
      '</svg>';

  static const String privacyUsersAccess =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="9" cy="8" r="3.1"/>'
      '<path d="M3.5 19c.5-3 2.5-4.5 5.5-4.5s5 1.5 5.5 4.5"/>'
      '<path d="M15.7 5.6a3 3 0 0 1 0 5.6"/>'
      '<path d="M17 14.8c2 .4 3.3 1.8 3.6 4.2"/>'
      '</svg>';

  static const String privacyClock =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="9"/>'
      '<path d="M12 7v5l3 2"/>'
      '</svg>';

  static const String privacyCreditCard =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="5" width="18" height="14" rx="2"/>'
      '<path d="M3 10h18"/>'
      '<path d="M7 15h4"/>'
      '</svg>';

  static const String privacyCommentGift =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M21 15a2 2 0 0 1-2 2H9l-4 4V5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2z"/>'
      '<rect x="13" y="8" width="5" height="5"/>'
      '<path d="M13 10.5h5"/>'
      '<path d="M15.5 8c-.9-1.4-2.6-1.1-2.6 0 0 .8 1 1.2 2.6 1.2"/>'
      '<path d="M15.5 8c.9-1.4 2.6-1.1 2.6 0 0 .8-1 1.2-2.6 1.2"/>'
      '</svg>';

  static const String privacyTrash =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 7h16"/>'
      '<path d="M6 7v12a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2V7"/>'
      '<path d="M9 7V5a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2"/>'
      '<path d="M10 11v6"/>'
      '<path d="M14 11v6"/>'
      '</svg>';

  static const String privacyPhoneDevice =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="7" y="2.5" width="10" height="19" rx="2"/>'
      '<path d="M11 18.5h2"/>'
      '</svg>';

  static const String privacyEnvelope =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="5" width="18" height="14" rx="2"/>'
      '<path d="M3.5 7l8.5 6 8.5-6"/>'
      '</svg>';

  static const String aboutCake =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20 21v-8a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8"/>'
      '<path d="M4 16s.5-1 2-1 2.5 2 4 2 2.5-2 4-2 2.5 2 4-2 2 1 2 1"/>'
      '<path d="M2 21h20"/>'
      '<path d="M7 8v3"/>'
      '<path d="M12 8v3"/>'
      '<path d="M17 8v3"/>'
      '<path d="M7 4h.01"/>'
      '<path d="M12 4h.01"/>'
      '<path d="M17 4h.01"/>'
      '</svg>';

  static const String contactHeadset =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 18v-6a9 9 0 0 1 18 0v6"/>'
      '<path d="M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3z"/>'
      '<path d="M3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z"/>'
      '</svg>';

  static const String contactTelegramSend = telegram;

  static const String contactMail =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="m22 7-8.991 5.727a2 2 0 0 1-2.009 0L2 7"/>'
      '<rect x="2" y="4" width="20" height="16" rx="2"/>'
      '</svg>';

  // Exact library tile & account icons from `templates/library_template.html`
  // and `templates/profile_template.html`.
  static const String libTileBooks =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3.5" y="4" width="4" height="16" rx="1"/>'
      '<rect x="9.5" y="4" width="4" height="16" rx="1"/>'
      '<path d="M15.6 5.3l3.4-.9 3.6 14.4-3.4.9z"/>'
      '</svg>';

  static const String libTileStats =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<line x1="18" y1="20" x2="18" y2="10"/>'
      '<line x1="12" y1="20" x2="12" y2="4"/>'
      '<line x1="6" y1="20" x2="6" y2="14"/>'
      '</svg>';

  static const String libTileGifts =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="20 12 20 20 4 20 4 12"/>'
      '<rect x="2" y="7" width="20" height="5"/>'
      '<line x1="12" y1="22" x2="12" y2="7"/>'
      '<path d="M12 7H4V4.5a2 2 0 0 1 3.5-1.3L12 7z"/>'
      '<path d="M12 7h8V4.5a2 2 0 0 0-3.5-1.3L12 7z"/>'
      '</svg>';

  static const String libTileOffline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="8 17 12 21 16 17"/>'
      '<line x1="12" y1="12" x2="12" y2="21"/>'
      '<path d="M20.88 18.09A5 5 0 0 0 18 9h-1.26A8 8 0 1 0 3 16.29"/>'
      '</svg>';

  static const String libTileRead =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/>'
      '<polyline points="22 4 12 14.01 9 11.01"/>'
      '</svg>';

  static const String shelfBookmark =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/>'
      '</svg>';

  static const String purchasedBag =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M6 2L3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4z"/>'
      '<line x1="3" y1="6" x2="21" y2="6"/>'
      '<path d="M16 10a4 4 0 0 1-8 0"/>'
      '</svg>';

  static const String accountPhone =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z"/>'
      '</svg>';

  static const String accountBell =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/>'
      '<path d="M13.73 21a2 2 0 0 1-3.46 0"/>'
      '</svg>';

  static const String accountFilterLines =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<line x1="4" y1="6" x2="20" y2="6"/>'
      '<line x1="4" y1="12" x2="20" y2="12"/>'
      '<line x1="4" y1="18" x2="20" y2="18"/>'
      '<circle cx="9" cy="6" r="2"/>'
      '<circle cx="15" cy="12" r="2"/>'
      '<circle cx="8" cy="18" r="2"/>'
      '</svg>';

  static const String accountLogout =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/>'
      '<polyline points="16 17 21 12 16 7"/>'
      '<line x1="21" y1="12" x2="9" y2="12"/>'
      '</svg>';

  static const String giftCardOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="2" y="5" width="20" height="14" rx="2"/>'
      '<line x1="2" y1="10" x2="22" y2="10"/>'
      '</svg>';

  static const String streakFlame =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M8.5 14.5A2.5 2.5 0 0 0 11 12c0-1.38-.5-2-1-3-1.072-2.143-.224-4.054 2-6 .5 2.5 2 4.9 4 6.5 2 1.6 3 3.5 3 5.5a7 7 0 1 1-14 0c0-1.153.433-2.294 1-3a2.5 2.5 0 0 0 2.5 2.5z"/>'
      '</svg>';

  static const String sparkle =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 3l2.2 5.8L20 11l-5.8 2.2L12 19l-2.2-5.8L4 11l5.8-2.2z"/>'
      '</svg>';

  static const String promoTag =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20.59 13.41l-7.17 7.17a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/>'
      '<line x1="7" y1="7" x2="7.01" y2="7"/>'
      '</svg>';

  static const String copy =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="9" y="9" width="13" height="13" rx="2" ry="2"/>'
      '<path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>'
      '</svg>';

  static const String hourglass =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M5 22h14"/>'
      '<path d="M5 2h14"/>'
      '<path d="M17 22v-4.172a2 2 0 0 0-.586-1.414L12 12l-4.414 4.414A2 2 0 0 0 7 17.828V22"/>'
      '<path d="M7 2v4.172a2 2 0 0 0 .586 1.414L12 12l4.414-4.414A2 2 0 0 0 17 6.172V2"/>'
      '</svg>';

  static const String libGiftBody =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="20 12 20 20 4 20 4 12"/>'
      '<line x1="12" y1="22" x2="12" y2="12"/>'
      '</svg>';

  static const String libGiftLid =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="2" y="7" width="20" height="5"/>'
      '<line x1="12" y1="12" x2="12" y2="7"/>'
      '<path d="M12 7H4V4.5a2 2 0 0 1 3.5-1.3L12 7z"/>'
      '<path d="M12 7h8V4.5a2 2 0 0 0-3.5-1.3L12 7z"/>'
      '</svg>';

  static const String viewAllArrow =
      '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M10.2 3.2C8.4 5.2 6.8 6.6 5.2 8c1.6 1.4 3.2 2.8 5 4.8"/>'
      '</svg>';

  static const String flag =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 15s1-1 4-1 5 2 8 2 4-1 4-1V3s-1 1-4 1-5-2-8-2-4 1-4 1z"/>'
      '<line x1="4" y1="22" x2="4" y2="15"/>'
      '</svg>';

  /// Custom backref arrow matching `css/src/25-footnotes.css:205` (flipped in RTL).
  static const String footnoteBackref =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M18 5v7a4 4 0 0 1-4 4H6m0 0 3-3m-3 3 3 3"/>'
      '</svg>';

  /// Brand horse emblem matching `templates/_header.html` `.site-preloader-horse`.
  static const String brandHorse =
      '<svg viewBox="236 171 563 647" fill="currentColor">'
      '<path d="M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1"/>'
      '</svg>';

  static const String termsDocument =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/>'
      '<path d="M14 2v6h6"/>'
      '<path d="M8 13h8"/>'
      '<path d="M8 17h6"/>'
      '</svg>';

  static const String mapPin =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/>'
      '<circle cx="12" cy="10" r="3"/>'
      '</svg>';

  static const String refundRotate =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/>'
      '<path d="M3 3v5h5"/>'
      '</svg>';

  static const String shieldCheck =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 3l7 3v5c0 4.4-2.9 7.8-7 9.8C7.9 18.8 5 15.4 5 11V6z"/>'
      '<path d="m9 12 2 2 4-4"/>'
      '</svg>';

  static const String bookOpenSimple =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/>'
      '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>'
      '</svg>';

  static const String devices =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="2" y="3" width="20" height="14" rx="2"/>'
      '<line x1="8" y1="21" x2="16" y2="21"/>'
      '<line x1="12" y1="17" x2="12" y2="21"/>'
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

  static final Map<String, String> _resolvedCache = {};

  @override
  Widget build(BuildContext context) {
    final String resolved;
    if (color == null) {
      resolved = svg;
    } else {
      final argb = color!.toARGB32();
      final key = '${identityHashCode(svg)}:$argb';
      resolved = _resolvedCache.putIfAbsent(
        key,
        () => svg.replaceAll(
          'currentColor',
          '#${argb.toRadixString(16).padLeft(8, '0').substring(2)}',
        ),
      );
    }
    return SvgPicture.string(
      resolved,
      width: size,
      height: size,
    );
  }
}
