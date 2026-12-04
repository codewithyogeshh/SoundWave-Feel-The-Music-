import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:soundwave/features/permissions/services/permission_service.dart';
import 'package:soundwave/features/player/models/video_item.dart';

class LocalVideoScanner {
  static const Set<String> videoExtensions = {
    '.mp4',
    '.mkv',
    '.mov',
    '.avi',
    '.webm',
    '.m4v',
    '.3gp',
  };

  /// Returns true when [path] ends with one of the supported video extensions.
  static bool isVideoPath(String path) {
    final lower = path.toLowerCase();
    return videoExtensions.any((ext) => lower.endsWith(ext));
  }

  Future<List<VideoItem>> scanLocalVideos() async {
    final results = <VideoItem>[];
    final seenPaths = <String>{};

    try {
      final hasPermission = await PermissionService.requestVideoPermission();
      if (!hasPermission) {
        debugPrint('Media permission not granted for video scanning.');
      }

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final directoriesToScan = [
          '/storage/emulated/0/Movies',
          '/storage/emulated/0/DCIM',
          '/storage/emulated/0/Pictures',
          '/storage/emulated/0/Download',
          '/storage/emulated/0/Videos',
          '/sdcard/Movies',
          '/sdcard/DCIM',
          '/sdcard/Download',
          '/sdcard/Videos',
        ];

        const supportedExts = {
          '.mp4',
          '.mkv',
          '.mov',
          '.avi',
          '.webm',
          '.m4v',
          '.3gp',
        };

        for (final dirPath in directoriesToScan) {
          try {
            final dir = Directory(dirPath);
            if (await dir.exists()) {
              final entities = dir.listSync(recursive: true, followLinks: false);
              for (final entity in entities) {
                if (entity is! File) continue;
                final filePath = entity.path;
                final lower = filePath.toLowerCase();
                final isVideo = supportedExts.any((ext) => lower.endsWith(ext));
                if (!isVideo) continue;
                if (seenPaths.contains(filePath)) continue;
                // Skip SoundWave's own download folder to avoid duplicates.
                if (filePath.contains('/SoundWave/')) continue;

                final rawName = filePath.split(Platform.pathSeparator).last;
                final dotIndex = rawName.lastIndexOf('.');
                final nameWithoutExt = dotIndex > 0 ? rawName.substring(0, dotIndex) : rawName;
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
                    dateAdded: dateAdded,
                    fileSize: fileSize,
                  ),
                );
              }
            }
          } catch (e) {
            debugPrint('Note scanning video dir $dirPath: $e');
          }
        }
      }

      results.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return results;
    } catch (e) {
      debugPrint('Error scanning local videos: $e');
      return results;
    }
  }
}
