import 'dart:convert';

class VideoItem {
  final String id;
  final String title;
  final String path;
  final Duration duration;
  final int? fileSize; // in bytes
  final DateTime? dateAdded;

  const VideoItem({
    required this.id,
    required this.title,
    required this.path,
    this.duration = Duration.zero,
    this.fileSize,
    this.dateAdded,
  });

  String get fileSizeFormatted {
    if (fileSize == null || fileSize! <= 0) return '';
    final mb = fileSize! / (1024 * 1024);
    if (mb >= 1.0) {
      return '${mb.toStringAsFixed(1)} MB';
    }
    final kb = fileSize! / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }

  VideoItem copyWith({
    String? id,
    String? title,
    String? path,
    Duration? duration,
    int? fileSize,
    DateTime? dateAdded,
  }) {
    return VideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      path: path ?? this.path,
      duration: duration ?? this.duration,
      fileSize: fileSize ?? this.fileSize,
      dateAdded: dateAdded ?? this.dateAdded,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'path': path,
      'durationMs': duration.inMilliseconds,
      'fileSize': fileSize,
      'dateAddedMs': dateAdded?.millisecondsSinceEpoch,
    };
  }

  factory VideoItem.fromMap(Map<String, dynamic> map) {
    return VideoItem(
      id: map['id'] as String,
      title: map['title'] as String,
      path: map['path'] as String,
      duration: Duration(milliseconds: (map['durationMs'] as int?) ?? 0),
      fileSize: map['fileSize'] as int?,
      dateAdded: map['dateAddedMs'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['dateAddedMs'] as int)
          : null,
    );
  }

  String toJson() => json.encode(toMap());

  factory VideoItem.fromJson(String source) =>
      VideoItem.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}