import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

/// Temporary files: the network-image disk cache, picked-file copies and other
/// junk in the app cache directory. User data (accounts, settings, drafts,
/// stored image urls) lives outside this directory and is never touched here.
class CacheService {
  const CacheService._();

  /// Total size of the app cache directory in bytes.
  static Future<int> size() async {
    final Directory dir = await getTemporaryDirectory();
    if (!await dir.exists()) return 0;
    int total = 0;
    await for (final FileSystemEntity entity
        in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// Empties the cache directory and the decoded-image memory cache. Returns
  /// the freed size in bytes.
  static Future<int> clear() async {
    final int freed = await size();
    // Let the image cache manager drop its own records first so its database
    // stays consistent, then sweep whatever it no longer tracks.
    try {
      await DefaultCacheManager().emptyCache();
    } catch (_) {
      // Best effort: the sweep below still removes the files.
    }
    final Directory dir = await getTemporaryDirectory();
    if (await dir.exists()) {
      await for (final FileSystemEntity entity
          in dir.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // Still in use; skip it.
        }
      }
    }
    final ImageCache images = PaintingBinding.instance.imageCache;
    images.clear();
    images.clearLiveImages();
    return freed;
  }

  static String formatSize(int bytes) {
    if (bytes <= 0) return '0 MB';
    final double mb = bytes / 1024 / 1024;
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
}
