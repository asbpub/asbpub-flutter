import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'video_quote_engine.dart';

/// Downloads and caches curated `.m4a` ambient tracks under app support storage.
abstract final class VideoQuoteAudioCache {
  static const List<String> _baseUrls = [
    'https://www.asbpub.org/audio/quote/',
    'https://www.asbpub.ir/audio/quote/',
  ];

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 25),
      responseType: ResponseType.bytes,
    ),
  );

  static Future<Directory> _cacheDir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory(p.join(root.path, 'quote_audio'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<File> ensureTrackFile(VideoQuoteTrack track) async {
    if (track.isSilent) {
      throw ArgumentError('Silent track has no audio file');
    }
    final dir = await _cacheDir();
    final target = File(p.join(dir.path, track.file));
    if (await target.exists() && await target.length() > 1024) {
      return target;
    }

    final tmp = File('${target.path}.tmp');
    Object? lastError;
    for (final base in _baseUrls) {
      try {
        final res = await _dio.get<List<int>>('$base${track.file}');
        final bytes = res.data;
        if (bytes == null || bytes.length < 1024) {
          throw StateError('Empty audio payload for ${track.file}');
        }
        await tmp.writeAsBytes(bytes, flush: true);
        if (await target.exists()) {
          await target.delete();
        }
        await tmp.rename(target.path);
        return target;
      } catch (e) {
        lastError = e;
        if (await tmp.exists()) {
          try {
            await tmp.delete();
          } catch (_) {}
        }
      }
    }
    throw lastError ?? StateError('Failed to download ${track.file}');
  }
}

/// Native OS bridge (`MediaCodec`/`MediaMuxer`, Media Foundation, `AVAssetWriter`)
/// for audio preview and zero-FFmpeg MP4 export on `ir.asbpub.app/video_quote`.
abstract final class VideoQuoteNativeBridge {
  static const MethodChannel _channel =
      MethodChannel('ir.asbpub.app/video_quote');

  static Future<void> audioPlay({
    required String path,
    int positionMs = 0,
    bool loop = true,
    double volume = 0.85,
  }) async {
    try {
      await _channel.invokeMethod<void>('audioPlay', {
        'path': path,
        'positionMs': positionMs,
        'loop': loop,
        'volume': volume,
      });
    } on MissingPluginException {
      // Ignored in tests or unsupported platforms
    } on PlatformException {
      // Ignored for non-fatal preview failures
    }
  }

  static Future<void> audioPause() async {
    try {
      await _channel.invokeMethod<void>('audioPause');
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  static Future<void> audioStop() async {
    try {
      await _channel.invokeMethod<void>('audioStop');
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  static Future<void> encoderStart({
    required String outputPath,
    required int width,
    required int height,
    required int fps,
    required int bitrate,
    required int durationMs,
    String? audioPath,
  }) async {
    await _channel.invokeMethod<void>('encoderStart', {
      'outputPath': outputPath,
      'width': width,
      'height': height,
      'fps': fps,
      'bitrate': bitrate,
      'durationMs': durationMs,
      if (audioPath != null && audioPath.isNotEmpty) 'audioPath': audioPath,
    });
  }

  static Future<void> encoderAddFrame({
    required Uint8List rgba,
    required int ptsUs,
  }) async {
    await _channel.invokeMethod<void>('encoderAddFrame', {
      'rgba': rgba,
      'ptsUs': ptsUs,
    });
  }

  static Future<String> encoderFinish() async {
    final path = await _channel.invokeMethod<String>('encoderFinish');
    if (path == null || path.isEmpty) {
      throw StateError('Native encoder returned an empty output path');
    }
    return path;
  }

  static Future<void> encoderCancel() async {
    try {
      await _channel.invokeMethod<void>('encoderCancel');
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  static Future<bool> saveVideoToGallery({
    required String path,
    required String filename,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('saveVideoToGallery', {
        'path': path,
        'filename': filename,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
