import 'dart:io';

import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/utils/persian_utils.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kCurrentAppVersionCode matches pubspec.yaml build number', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([^\s+]+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull);
    final versionName = match!.group(1)!;
    final buildNumber = int.parse(match.group(2)!);
    expect(kCurrentAppVersionCode, buildNumber);
    expect(kCurrentAppVersionName, versionName);
    expect(kCurrentAppVersionLabel, PersianUtils.toPersianDigits(versionName));
  });

  test('LibrarySnapshot.allLibrarySlugs matches website by excluding raw offlineWorks', () {
    final snapshot = LibrarySnapshot(
      ownedSlugs: const ['owned-paid'],
      savedSlugs: const ['saved-free'],
      wantSlugs: const ['want-work'],
      customShelves: const [
        ReadingShelf(
          id: 'shelf-1',
          name: 'قفسه‌ی من',
          bookSlugs: ['shelf-work'],
        ),
      ],
      offlineWorks: [
        OfflineWork(
          slug: 'just-opened-offline',
          bookId: '',
          title: 'Just Opened',
          author: '',
          translator: '',
          cover: '',
          category: 'short-story/single',
          isPremium: false,
          contentHtml: '<p>Hi</p>',
          metadataJson: '{}',
          downloadedAt: DateTime.utc(2026, 12, 18),
        ),
      ],
      progressItems: const [
        LibraryProgressItem(
          slug: 'just-opened-offline',
          percentage: 35,
          isCompleted: false,
          updatedAt: '2026-12-18T12:00:00Z',
        ),
        LibraryProgressItem(
          slug: 'finished-offline-first',
          percentage: 100,
          isCompleted: true,
          updatedAt: '2026-12-18T13:00:00Z',
        ),
      ],
    );

    final slugs = snapshot.allLibrarySlugs;
    expect(slugs, isNot(contains('just-opened-offline')));
    expect(
      slugs,
      containsAll(<String>[
        'owned-paid',
        'saved-free',
        'finished-offline-first',
        'want-work',
        'shelf-work',
      ]),
    );
  });
}
