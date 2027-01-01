import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:asbpub_app/features/work/work_share_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _makeSyntheticImage({
  required int width,
  required int height,
  required Color leftColor,
  Color? rightColor,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  if (rightColor == null) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = leftColor,
    );
  } else {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
      Paint()..color = leftColor,
    );
    canvas.drawRect(
      Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
      Paint()..color = rightColor,
    );
  }
  final pic = recorder.endRecording();
  final img = await pic.toImage(width, height);
  pic.dispose();
  return img;
}

Future<ui.Image> _decodePng(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('free work share sentence includes «رایگان» and caption appends URL, author, and translator', () {
    expect(
      buildWorkShareSentence(title: 'خودتنهاپندار', isPremium: false),
      '«خودتنهاپندار» را در نشر اسب رایگان بخوانید:',
    );
    expect(
      buildWorkShareCaption(
        title: 'خودتنهاپندار',
        isPremium: false,
        canonicalUrl: 'https://www.asbpub.ir/flash-fiction/fredric-brown/solipsist',
        author: 'فردریک براون',
        translator: 'امیرمحمد شیرازیان',
      ),
      '«خودتنهاپندار» را در نشر اسب رایگان بخوانید:\n'
      'https://www.asbpub.ir/flash-fiction/fredric-brown/solipsist\n'
      'نوشته‌ی فردریک براون\n'
      'ترجمه‌ی امیرمحمد شیرازیان',
    );
    expect(
      buildWorkShareLinkText(
        title: 'خودتنهاپندار',
        isPremium: false,
        author: 'فردریک براون',
        translator: 'امیرمحمد شیرازیان',
      ),
      '«خودتنهاپندار» را در نشر اسب رایگان بخوانید:\n'
      'نوشته‌ی فردریک براون\n'
      'ترجمه‌ی امیرمحمد شیرازیان',
    );
  });

  test('paid work share sentence omits «رایگان» and omits translator when non-translated', () {
    expect(
      buildWorkShareSentence(title: 'خروجی غربی', isPremium: true),
      '«خروجی غربی» را در نشر اسب بخوانید:',
    );
    expect(
      buildWorkShareCaption(
        title: 'خروجی غربی',
        isPremium: true,
        canonicalUrl: 'https://www.asbpub.org/novel/mohsin-hamid/exit-west',
        author: 'محسن حامد',
      ),
      '«خروجی غربی» را در نشر اسب بخوانید:\n'
      'https://www.asbpub.org/novel/mohsin-hamid/exit-west\n'
      'نوشته‌ی محسن حامد',
    );
    expect(
      workShareFilename('exit-west'),
      'asbpub-exit-west.png',
    );
  });

  test('dominantCoverColor quantizes dominant hue and falls back to gold on 50/50 tie', () async {
    final solid = await _makeSyntheticImage(
      width: 128,
      height: 128,
      leftColor: const Color.fromARGB(255, 224, 160, 10),
    );
    try {
      final sampled = await dominantCoverColor(solid);
      // 224~/32=7 => 7*32+16=240; 160~/32=5 => 5*32+16=176; 10~/32=0 => 16
      expect(sampled, const Color.fromARGB(255, 240, 176, 16));
    } finally {
      solid.dispose();
    }

    final tie = await _makeSyntheticImage(
      width: 128,
      height: 128,
      leftColor: const Color.fromARGB(255, 220, 40, 40),
      rightColor: const Color.fromARGB(255, 40, 120, 220),
    );
    try {
      final fallback = await dominantCoverColor(tie);
      expect(fallback, const Color(0xFFD49A00));
    } finally {
      tie.dispose();
    }
  });

  test('WorkShareCardRenderer renders 1080x1080 story card with gold footer band', () async {
    final cover = await _makeSyntheticImage(
      width: 500,
      height: 707,
      leftColor: const Color.fromARGB(255, 224, 160, 10),
    );
    try {
      final bytes = await WorkShareCardRenderer.renderPng(
        title: 'خودتنهاپندار',
        author: 'فردریک براون',
        translator: 'امیرمحمد شیرازیان',
        isMagazine: false,
        coverImage: cover,
      );
      expect(bytes, isNotNull);
      expect(bytes!.length, greaterThan(2000));

      final decoded = await _decodePng(bytes);
      try {
        expect(decoded.width, 1080);
        expect(decoded.height, 1080);

        final rgba = await decoded.toByteData(format: ui.ImageByteFormat.rawRgba);
        expect(rgba, isNotNull);
        final raw = rgba!.buffer.asUint8List();

        // Top-left corner sits in #151515 / radial vignette dark region.
        expect(raw[0], lessThan(35));
        expect(raw[1], lessThan(35));
        expect(raw[2], lessThan(35));

        // Center of gold footer band (x=540, y=1030) must be #D49A00 (212, 154, 0).
        const footIdx = (1030 * 1080 + 540) * 4;
        expect(raw[footIdx], inInclusiveRange(208, 216));
        expect(raw[footIdx + 1], inInclusiveRange(150, 158));
        expect(raw[footIdx + 2], inInclusiveRange(0, 6));
      } finally {
        decoded.dispose();
      }
    } finally {
      cover.dispose();
    }
  });

  test('WorkShareCardRenderer renders magazine and coverless fallback 1080x1080 cards', () async {
    final magHero = await _makeSyntheticImage(
      width: 800,
      height: 600,
      leftColor: const Color.fromARGB(255, 160, 80, 50),
    );
    try {
      final magBytes = await WorkShareCardRenderer.renderPng(
        title: 'پادکتابخانه',
        author: 'امیرمحمد شیرازیان',
        isMagazine: true,
        coverImage: magHero,
      );
      expect(magBytes, isNotNull);
      final magImg = await _decodePng(magBytes!);
      magImg.dispose();
    } finally {
      magHero.dispose();
    }

    final fallbackBytes = await WorkShareCardRenderer.renderPng(
      title: 'خودتنهاپندار',
      author: 'فردریک براون',
      isMagazine: false,
      coverImage: null,
    );
    expect(fallbackBytes, isNotNull);
    final fallbackImg = await _decodePng(fallbackBytes!);
    expect(fallbackImg.width, 1080);
    expect(fallbackImg.height, 1080);
    fallbackImg.dispose();
  });
}
