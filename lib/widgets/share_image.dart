import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// يلتقط ما داخل RepaintBoundary بالمفتاح [key] كصورة ويفتح نافذة المشاركة.
Future<bool> shareBoundary(GlobalKey key, String fileName, String text) async {
  try {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(pth.join((await getTemporaryDirectory()).path, fileName));
    await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
    await Share.shareXFiles([XFile(file.path)], text: text);
    return true;
  } catch (_) {
    return false;
  }
}
