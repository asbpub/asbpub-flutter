"""
direction_patch.py — the fix for footnotes that begin with a Latin word.

THE PROBLEM
build.py sets dir="auto" on every footnote and source item. HTML's "auto"
decides direction from the FIRST strong character and nothing else, so

    Leni Riefenstahl: کارگردان و سیحساب من آلمانی که در خدمت…

is judged left-to-right because of the L. A sentence that is nine tenths
Persian then lays out backwards: the full stop lands on the wrong side and the
list marker prints a Latin 1. instead of ۱.

THE RULE THAT ACTUALLY FITS
A note that CONTAINS Persian is a Persian note, wherever it happens to begin.
Only a note with no Persian in it at all - "Alois Hitler", "Moline" - is a
Latin one.

HOW TO APPLY IT

1. Put this file next to build.py.

2. Add this import at the top of build.py:

       from direction_patch import text_direction

3. Find these TWO lines in build.py and change each one.

   In the footnotes block:

       for li in fn_items:
           li['dir'] = 'auto'                                   # ← old

       for li in fn_items:
           li['dir'] = text_direction(li.get_text())            # ← new

   In the sources block:

       for li in wrapper.find_all('li'):
           li['dir'] = 'auto'                                   # ← old

       for li in wrapper.find_all('li'):
           li['dir'] = text_direction(li.get_text())            # ← new

No CSS changes are needed. The stylesheet already keys off :dir(rtl) and
:dir(ltr); it was simply being told the wrong answer.
"""

import re

# Arabic block, Arabic Supplement, Arabic Extended-A and the presentation
# forms - between them, every Persian letter and digit.
RTL_CHARS = re.compile(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]')


def text_direction(text):
    """
    'rtl' when the text contains any Persian, 'ltr' otherwise.

    @param text  the plain text of the item, e.g. li.get_text()
    @returns 'rtl' or 'ltr'
    """
    return 'rtl' if RTL_CHARS.search(str(text or '')) else 'ltr'


if __name__ == '__main__':
    samples = [
        'Leni Riefenstahl: کارگردان و سیحساب من آلمانی که در خدمت پروپاگاندای آلمان نازی بود.',
        'Bavaria: ایالتی در جنوب آلمان (بایرن).',
        'Alois Hitler',
        'Moline',
        'احمد اخوت، تا روشنایی بنویس، ص ۱۶۱.',
        'The Telegraph',
    ]
    for sample in samples:
        print(f"{text_direction(sample):4}  {sample[:60]}")
