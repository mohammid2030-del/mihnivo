import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';

/// تصدير فيديو MP4 على الجهاز: نرسم كل إطار في Flutter ونرسله لمرمّز الجهاز (Android MediaCodec).
/// لا خدمات خارجية ولا مكتبات مدفوعة. غير متاح حاليًا على iOS.
class VideoExport {
  static const _ch = MethodChannel('mihnivo/video');

  static bool get supported => Platform.isAndroid;

  /// أبعاد المرمّز: العرض 720 والارتفاع من مضاعفات 16 (يتطلبها كثير من المرمّزات).
  static (int, int) encoderSize(double ratio) {
    const w = 720;
    final h = ((w / ratio) / 16).round() * 16;
    return (w, h);
  }

  /// [setProgress] يضبط حالة الحركة (0..1) ويعيد الرسم، ثم نلتقط الإطار من [key].
  static Future<File?> render({
    required GlobalKey key,
    required double ratio,
    required Future<void> Function(double t) setProgress,
    required void Function(double done) onProgress,
    required bool Function() cancelled,
    int fps = 30,
    Duration animation = const Duration(milliseconds: 3600),
    Duration hold = const Duration(milliseconds: 1400),
  }) async {
    final (w, h) = encoderSize(ratio);
    final path = pth.join((await getTemporaryDirectory()).path, 'mihnivo_card_${DateTime.now().millisecondsSinceEpoch}.mp4');
    final animFrames = (animation.inMilliseconds * fps / 1000).round();
    final holdFrames = (hold.inMilliseconds * fps / 1000).round();
    final total = animFrames + holdFrames;
    await _ch.invokeMethod('start', {'path': path, 'width': w, 'height': h, 'fps': fps, 'bitrate': 6000000});
    try {
      Uint8List? last;
      int lw = 0, lh = 0;
      for (var i = 0; i < total; i++) {
        if (cancelled()) {
          await _ch.invokeMethod('cancel');
          return null;
        }
        if (i <= animFrames || last == null) {
          await setProgress(i >= animFrames ? 1 : i / animFrames);
          await WidgetsBinding.instance.endOfFrame;
          final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await b.toImage(pixelRatio: w / b.size.width);
          final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          lw = img.width;
          lh = img.height;
          img.dispose();
          last = data!.buffer.asUint8List();
        }
        await _ch.invokeMethod('frame', {'rgba': last, 'w': lw, 'h': lh});
        onProgress((i + 1) / total);
      }
      final frames = await _ch.invokeMethod<int>('finish');
      if ((frames ?? 0) == 0) return null;
      return File(path);
    } catch (_) {
      try {
        await _ch.invokeMethod('cancel');
      } catch (_) {}
      rethrow;
    }
  }
}
