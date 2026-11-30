import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../theme.dart';

/// 真机：直接读沙盒里的成片。
Widget buildPhotoImage(String? path, {BoxFit fit = BoxFit.cover}) {
  if (path == null || path.isEmpty) {
    return Container(
      color: PrimeColor.darkLift,
      alignment: Alignment.center,
      child: const Icon(Icons.photo_camera_back_outlined, color: Colors.white24, size: 42),
    );
  }
  return Image.file(
    File(path),
    fit: fit,
    gaplessPlayback: true,
    errorBuilder: (context, error, stack) => Container(
      color: PrimeColor.darkLift,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Colors.white24, size: 32),
          SizedBox(height: 6),
          Text(
            '照片已失效',
            style: TextStyle(fontSize: 9, color: Colors.white38),
          ),
        ],
      ),
    ),
  );
}

DateTime? photoModified(String path) {
  try {
    return File(path).lastModifiedSync();
  } catch (_) {
    return null;
  }
}

/// 原生把实况的动态片段留在 `PRIME/LIVE/<同名>.mov`，成片与相册据此判断。
String liveMovieFor(String photoPath) {
  final slash = photoPath.lastIndexOf('/');
  if (slash < 0) return '';
  final dir = photoPath.substring(0, slash);
  final name = photoPath.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  return '$dir/LIVE/$base.mov';
}

bool hasLiveMovie(String photoPath) {
  if (photoPath.isEmpty) return false;
  try {
    return File(liveMovieFor(photoPath)).existsSync();
  } catch (_) {
    return false;
  }
}

/// 滤镜预览：优先用最近一次送给 AI 的原帧，没有才退回示例图。
Widget buildFilterPreview(
  String? path, {
  BoxFit fit = BoxFit.cover,
  int cacheWidth = 240,
}) {
  if (path == null || path.isEmpty) {
    return Image.asset('assets/demo/scene.jpg', fit: fit, cacheWidth: cacheWidth);
  }
  return Image.file(
    File(path),
    fit: fit,
    cacheWidth: cacheWidth,
    gaplessPlayback: true,
    errorBuilder: (context, error, stack) =>
        Image.asset('assets/demo/scene.jpg', fit: fit, cacheWidth: cacheWidth),
  );
}

/// 把刚抓的扫描帧落到临时目录，供滤镜缩略图复用；保留最近一张。
Future<String?> writePreviewFrame(Uint8List bytes) async {
  try {
    final dir = Directory('${Directory.systemTemp.path}/prime_preview');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final path =
        '${dir.path}/frame-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(path).writeAsBytes(bytes, flush: true);
    for (final entity in dir.listSync()) {
      if (entity.path != path && entity is File) {
        try {
          entity.deleteSync();
        } catch (_) {}
      }
    }
    return path;
  } catch (_) {
    return null;
  }
}
