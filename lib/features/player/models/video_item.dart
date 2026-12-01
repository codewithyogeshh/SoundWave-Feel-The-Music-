class VideoItem {
  final String id;
  final String title;
  final String path;
  final Duration duration;
  final int? fileSize;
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
    if (mb >= 1.0) return '${mb.toStringAsFixed(1)} MB';
    final kb = fileSize! / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}
