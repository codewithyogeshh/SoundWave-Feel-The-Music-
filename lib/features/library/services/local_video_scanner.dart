import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:soundwave/features/library/models/video_item.dart';
import 'package:soundwave/features/permissions/services/permission_service.dart';

class LocalVideoScanner {
  static const Set<String> videoExtensions = {
    '.mp4',
    '.mkv',
    '.mov',
    '.avi',
    '.webm',
    '.m4v',
  };

  /// Returns true when [path] ends with one of the supported video extensions.
  static bool isVideoPath(String path) {
    final lower = path.toLowerCase();
    return videoExtensions.any((ext) => lower.endsWith(ext));
  }

  /// Directories scanned on Android. Kept as a list so tests can reference it.
  static const List<String> directoriesToScan = [
    '/storage/emulated/0/Movies',
    '/storage/emulated/0/Download',
    '/storage/emulated/0/DCIM',
    '/storage/emulated/0/Videos',
    '/storage/emulated/0/Pictures',
    '/sdcard/Movies',
    '/sdcard/Download',
    '/sdcard/DCIM',
    '/sdcard/Videos',
    '/sdcard/Pictures',
  ];

  Future<List<VideoItem>> scanLocalVideos() async {
    final results = <VideoItem>[];
    final seenPaths = <String>{};

    if (kIsWeb) return results;

    try {
      await PermissionService.requestVideoPermission();
    } catch (e) {
      debugPrint('Permission request note: $e');
    }

    for (final dirPath in directoriesToScan) {
      try {
        final dir = Directory(dirPath);
        if (!await dir.exists()) continue;
        final entities = dir.listSync(recursive: true, followLinks: false);
        for (final entity in entities) {
          if (entity is! File) continue;
          final filePath = entity.path;
          if (!isVideoPath(filePath)) continue;
          if (seenPaths.contains(filePath)) continue;
          // Skip SoundWave's own download folder to avoid duplicates.
          if (filePath.contains('/SoundWave/')) continue;

          final rawName = filePath.split(Platform.pathSeparator).last;
          final dotIndex = rawName.lastIndexOf('.');
          final nameWithoutExt = dotIndex > 0
              ? rawName.substring(0, dotIndex)
              : rawName;
          final cleanTitle = nameWithoutExt
              .replaceAll('_', ' ')
              .replaceAll('-', ' ')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();

          DateTime? dateAdded;
          int? fileSize;
          try {
            dateAdded = entity.lastModifiedSync();
            fileSize = entity.lengthSync();
          } catch (_) {}

          seenPaths.add(filePath);
          results.add(
            VideoItem(
              id: 'local_video_${filePath.hashCode.abs()}',
              title: cleanTitle.isNotEmpty ? cleanTitle : 'Video',
              path: filePath,
              duration: Duration.zero,
              fileSize: fileSize,
              dateAdded: dateAdded,
            ),
          );
        }
      } catch (e) {
        debugPrint('Note scanning dir $dirPath: $e');
      }
    }

    // Sort by date added desc, then title.
    results.sort((a, b) {
      final da = a.dateAdded;
      final db = b.dateAdded;
      if (da != null && db != null) {
        final cmp = db.compareTo(da);
        if (cmp != 0) return cmp;
      }
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

    return results;
  }
}