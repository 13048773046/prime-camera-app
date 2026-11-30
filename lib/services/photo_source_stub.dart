import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Web / 无照片环境下的占位；真机上由 photo_source_io.dart 覆盖。
Widget buildPhotoImage(String? path, {BoxFit fit = BoxFit.cover}) {
  return Image.asset('assets/demo/scene.jpg', fit: fit);
}

DateTime? photoModified(String path) => null;

String liveMovieFor(String photoPath) => '';

bool hasLiveMovie(String photoPath) => false;

Widget buildFilterPreview(
  String? path, {
  BoxFit fit = BoxFit.cover,
  int cacheWidth = 240,
}) {
  return Image.asset('assets/demo/scene.jpg', fit: fit, cacheWidth: cacheWidth);
}

Future<String?> writePreviewFrame(Uint8List bytes) async => null;
