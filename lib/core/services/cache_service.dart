import 'dart:io';

import 'package:file/file.dart' as file_system;
import 'package:file/local.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

/// App cache files: the network-image disk cache and other temporary data.
/// User data (accounts, settings, drafts, stored image urls) lives outside
/// this directory and is never touched here.
class CacheService {
  const CacheService._();

  static const String _imageCacheKey = 'gqekImageCache';

  /// Shared disk cache for every network image, kept inside the app cache
  /// directory. The default flutter_cache_manager cache writes to
  /// `getTemporaryDirectory()`, which on Windows is the user's shared %TEMP%.
  static final CacheManager imageCache = CacheManager(
    Config(_imageCacheKey, fileSystem: _AppCacheFileSystem()),
  );

  /// App-owned cache directory; never the shared system temp folder.
  static Future<Directory> directory() => getApplicationCacheDirectory();

  /// Total size of the app cache directory in bytes.
  static Future<int> size() async {
    final Directory dir = await directory();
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
      await imageCache.emptyCache();
    } catch (_) {
      // Best effort: the sweep below still removes the files.
    }
    final Directory dir = await directory();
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

/// File system adapter pointing flutter_cache_manager at the app cache
/// directory instead of the shared temporary directory.
class _AppCacheFileSystem implements FileSystem {
  @override
  Future<file_system.File> createFile(String name) async {
    final Directory dir = await CacheService.directory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return const LocalFileSystem().file('${dir.path}/$name');
  }
}
