import 'package:flutter/services.dart';

import '../../core/utils/persian_utils.dart';

/// Converts Latin (`0-9`) and Arabic-Indic (`٠-٩`) digits to Persian (`۰-۹`)
/// in-place while preserving cursor selection offsets.
class PersianDigitsInputFormatter extends TextInputFormatter {
  const PersianDigitsInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final normalized = PersianUtils.toPersianDigits(
      PersianUtils.toLatinDigits(newValue.text),
    );
    if (normalized == newValue.text) return newValue;
    return newValue.copyWith(text: normalized);
  }
}
