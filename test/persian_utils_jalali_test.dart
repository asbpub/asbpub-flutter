import 'package:asbpub_app/core/utils/persian_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PersianUtils Jalali calendar', () {
    test('converts Gregorian dates to accurate Jalali dates', () {
      expect(
        PersianUtils.toJalali(DateTime(2026, 7, 11)),
        const JalaliDate(1405, 4, 20),
      );
      expect(
        PersianUtils.formatJalaliDate(DateTime(2026, 7, 11)),
        '۲۰ تیر ۱۴۰۵',
      );
      expect(
        PersianUtils.toJalali(DateTime(2026, 12, 10)),
        const JalaliDate(1405, 9, 19),
      );
      expect(
        PersianUtils.formatJalaliDate(DateTime(2026, 12, 10)),
        '۱۹ آذر ۱۴۰۵',
      );
      expect(
        PersianUtils.formatJalaliMonthYear(1405, 9),
        'آذر ۱۴۰۵',
      );
    });

    test('parses UTC ISO timestamps in Tehran timezone (+03:30)', () {
      // 2026-07-10 21:00 UTC == 2026-07-11 00:30 Tehran (20 Tir 1405)
      expect(
        PersianUtils.formatJalaliIso('2026-07-10T21:00:00Z'),
        '۲۰ تیر ۱۴۰۵',
      );
    });

    test('round-trips jalaliToGregorian cleanly across months and leap years', () {
      for (final sample in [
        DateTime(2024, 3, 20), // Esfand 30, 1402
        DateTime(2025, 3, 20), // Esfand 30, 1403 (leap year)
        DateTime(2026, 3, 21), // Farvardin 1, 1405
        DateTime(2026, 12, 10),
      ]) {
        final j = PersianUtils.toJalali(sample);
        final g = PersianUtils.jalaliToGregorian(j.year, j.month, j.day);
        expect(g, sample);
      }
      expect(PersianUtils.isJalaliLeap(1403), isTrue);
      expect(PersianUtils.isJalaliLeap(1405), isFalse);
      expect(PersianUtils.jalaliMonthLength(1403, 12), 30);
      expect(PersianUtils.jalaliMonthLength(1405, 12), 29);
    });

    test('computes Saturday=0..Friday=6 weekday index accurately', () {
      // 2026-12-10 is Thursday -> index 5 (پ)
      final j = PersianUtils.toJalali(DateTime(2026, 12, 10));
      expect(PersianUtils.jalaliWeekdayIndex(j.year, j.month, j.day), 5);
    });
  });
}
