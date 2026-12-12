import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/extra_models.dart';
import '../data/models.dart';
import '../domain/assistant.dart' show leaveDayChecker;
import '../domain/geo.dart';
import '../state/providers.dart';

/// جسر الحضور بالموقع مع نظام أندرويد (المراقبة تعمل حتى والتطبيق مغلق).
class GeoBridge {
  static const _ch = MethodChannel('mihnivo/geo');
  static bool get supported => Platform.isAndroid;

  static Future<String> configure(Map<String, dynamic> cfg) async {
    if (!supported) return 'unsupported';
    try {
      return await _ch.invokeMethod<String>('configure', jsonEncode(cfg)) ?? 'error';
    } catch (_) {
      return 'error';
    }
  }

  static Future<List<GeoEvent>> drain() async {
    if (!supported) return const [];
    try {
      final s = await _ch.invokeMethod<String>('drain') ?? '[]';
      return [for (final e in jsonDecode(s) as List) GeoEvent.fromJson(Map<String, dynamic>.from(e as Map))].whereType<GeoEvent>().toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<({bool fine, bool background})> permissions() async {
    if (!supported) return (fine: false, background: false);
    try {
      final m = await _ch.invokeMapMethod<String, bool>('permissions') ?? const {};
      return (fine: m['fine'] ?? false, background: m['background'] ?? false);
    } catch (_) {
      return (fine: false, background: false);
    }
  }

  static Future<void> requestBackground() async {
    if (supported) await _ch.invokeMethod('requestBackground');
  }
}

bool _processing = false;

/// يعالج أحداث الموقع المتراكمة بالترتيب الزمني، ويطبّق القرارات على السجل، ثم يحدّث إعداد المراقبة.
Future<String?> processGeo(Ref ref) async {
  if (_processing) return null;
  _processing = true;
  String? lastMsg;
  try {
    final settings = await ref.read(geoSettingsProvider.future);
    final pattern = (await ref.read(profileProvider.future)).pattern;
    final events = await GeoBridge.drain();
    final now = DateTime.now();
    if (pattern == null) return null;
    final leaves = ref.read(leavesProvider).valueOrNull ?? const LeavesState();
    final isOff = leaveDayChecker(leaves);
    final early = Duration(minutes: settings.earlyMinutes);
    final grace = Duration(minutes: settings.graceMinutes);

    var st = await ref.read(geoStateProvider.future);
    var log = await ref.read(geoLogProvider.future);
    final att = ref.read(attendanceProvider.notifier);

    final all = [...events, if (settings.enabled) GeoEvent(GeoEventType.tick, now)]..sort((a, b) => a.at.compareTo(b.at));
    for (final e in all) {
      await ref.read(attendanceProvider.future);
      final open = att.openRecord;
      final ws = shiftWindows(pattern, e.at.subtract(const Duration(days: 1)), e.at.add(const Duration(days: 1)), early: early, isOff: isOff);
      final d = decideGeo(e: e, st: st, open: open, windows: ws, grace: grace);
      for (final op in d.ops) {
        switch (op) {
          case OpCheckIn():
            await att.checkInAt(op.at, extra: op.extra, source: 'geo');
          case OpCheckOut():
            await att.checkOutAt(op.id, op.at);
          case OpBreak():
            await att.addBreakRange(op.id, op.from, op.to);
          case OpReopen():
            await att.reopen(op.id, breakFrom: op.breakFrom, breakTo: op.breakTo);
          case OpDelete():
            await att.remove(op.id);
        }
      }
      st = d.state;
      if (d.message != null && (e.type != GeoEventType.tick || d.ops.isNotEmpty)) {
        log = log.add(e.type == GeoEventType.tick ? now : e.at, d.message!);
        lastMsg = d.message;
      }
    }
    await ref.read(geoStateProvider.notifier).save(st);
    await ref.read(geoLogProvider.notifier).save(log);

    // تحديث إعداد المراقبة لدى النظام (نوافذ 14 يومًا + حالة الحضور الحالية لصياغة الإشعارات)
    await ref.read(attendanceProvider.future);
    final open = att.openRecord;
    final place = settings.place;
    if (place != null && place.valid) {
      final ws = shiftWindows(pattern, now.subtract(const Duration(days: 1)), now.add(const Duration(days: 14)), early: early, isOff: isOff);
      await GeoBridge.configure({
        'enabled': settings.enabled,
        'lat': place.center.lat,
        'lng': place.center.lng,
        'radius': place.triggerRadiusM,
        'poly': [for (final p in place.polygon) p.toJson()],
        'windows': [for (final w in ws) w.toJson()],
        'grace': settings.graceMinutes,
        'dwellMs': settings.dwellMinutes * 60000,
        'open': open != null,
        'openExtra': open?.extra ?? false,
        'openAt': open?.checkIn.millisecondsSinceEpoch ?? 0,
        'pendingExit': st.pendingExit?.millisecondsSinceEpoch ?? 0,
      });
    } else {
      await GeoBridge.configure({'enabled': false});
    }
  } finally {
    _processing = false;
  }
  return lastMsg;
}

/// يشغّل المعالجة عند فتح التطبيق، وعند العودة إليه، وكل دقيقة أثناء استخدامه.
final geoAgentProvider = Provider<void>((ref) {
  if (!GeoBridge.supported) return;
  Future<void> run() async {
    try {
      await processGeo(ref);
    } catch (_) {}
  }

  unawaited(run());
  final t = Timer.periodic(const Duration(minutes: 1), (_) => run());
  final l = AppLifecycleListener(onResume: run);
  ref.listen(geoSettingsProvider, (_, __) => run());
  ref.onDispose(() {
    t.cancel();
    l.dispose();
  });
});

/// لتشغيل المعالجة من الواجهة (بعد الحفظ أو منح الإذن).
final geoRunProvider = Provider<Future<String?> Function()>((ref) => () => processGeo(ref));

/// هل السجل المفتوح الآن خارج موقع العمل مؤقتًا؟
DateTime? pendingExitOf(GeoState s, AttendanceRecord? open) => open == null ? null : s.pendingExit;
