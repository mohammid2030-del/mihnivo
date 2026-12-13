import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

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

  /// حالة المراقبة لدى النظام (للتشخيص).
  static Future<Map<String, dynamic>> status() async {
    if (!supported) return const {};
    try {
      return Map<String, dynamic>.from(jsonDecode(await _ch.invokeMethod<String>('status') ?? '{}') as Map);
    } catch (_) {
      return const {};
    }
  }
}

/// آخر فحص مباشر للموقع (يظهر في شاشة الحضور الذكي).
class GeoProbe {
  final DateTime at;
  final bool inside;
  final double distanceM; // 0 داخل الحدود
  final double accuracyM;
  final String? error;
  const GeoProbe(this.at, {this.inside = false, this.distanceM = 0, this.accuracyM = 0, this.error});
}

final geoProbeProvider = StateProvider<GeoProbe?>((ref) => null);

bool _processing = false;
DateTime? _lastProbe;
(GeoPoint, double)? _probe;

Future<Position?> _currentPosition() async {
  final perm = await Geolocator.checkPermission();
  if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return null;
  if (!await Geolocator.isLocationServiceEnabled()) throw StateError('off');
  return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
}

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

    // فحص مباشر للموقع الآن (كل 3 دقائق كحد أقصى أثناء استخدام التطبيق)
    final place0 = settings.place;
    if (settings.enabled && place0 != null && place0.valid && (_lastProbe == null || now.difference(_lastProbe!).inSeconds >= 55)) {
      _lastProbe = now;
      try {
        final pos = await _currentPosition();
        if (pos != null) {
          final g = GeoPoint(pos.latitude, pos.longitude);
          final inside = place0.contains(g, toleranceM: pos.accuracy.clamp(40, 150).toDouble());
          ref.read(geoProbeProvider.notifier).state = GeoProbe(DateTime.now(),
              inside: inside, distanceM: inside ? 0 : distanceToEdgeM(g, place0.polygon), accuracyM: pos.accuracy);
          all.add(GeoEvent(GeoEventType.tick, now, ref: DateTime.fromMillisecondsSinceEpoch(0))); // علامة: يُقيَّم الفحص بعد الأحداث
          _probe = (g, pos.accuracy);
        }
      } on StateError {
        ref.read(geoProbeProvider.notifier).state = GeoProbe(DateTime.now(), error: 'خدمة الموقع مغلقة في الجهاز');
      } catch (_) {
        ref.read(geoProbeProvider.notifier).state = GeoProbe(DateTime.now(), error: 'تعذّر تحديد موقعك الآن');
      }
    }

    for (var i = 0; i < all.length; i++) {
      var e = all[i];
      await ref.read(attendanceProvider.future);
      if (e.type == GeoEventType.tick && e.ref?.millisecondsSinceEpoch == 0) {
        // تقييم الفحص المباشر بعد معالجة كل ما سبقه
        final pr = _probe;
        _probe = null;
        if (pr == null || place0 == null) continue;
        final ws0 = shiftWindows(pattern, now.subtract(const Duration(days: 1)), now.add(const Duration(days: 1)), early: early, isOff: isOff);
        final pe = probeEvent(
            place: place0,
            pos: pr.$1,
            accuracyM: pr.$2,
            now: now,
            st: st,
            open: att.openRecord,
            records: ref.read(attendanceProvider).valueOrNull ?? const [],
            windows: ws0);
        if (pe == null) continue;
        e = pe;
      }
      final open = att.openRecord;
      final ws = shiftWindows(pattern, e.at.subtract(const Duration(days: 1)), e.at.add(const Duration(days: 1)), early: early, isOff: isOff);
      final d = decideGeo(e: e, st: st, open: open, windows: ws, grace: grace);
      for (final op in d.ops) {
        switch (op) {
          case OpCheckIn():
            await att.checkInAt(op.at, extra: op.extra, source: 'geo');
          case OpCheckOut():
            await att.checkOutAt(op.id, op.at, via: 'geo');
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
      final skip = probeSkipUntil(now: now, st: st, open: open, records: ref.read(attendanceProvider).valueOrNull ?? const [], windows: ws);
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
        'openGeo': open?.source == 'geo',
        'skipUntil': skip?.millisecondsSinceEpoch ?? 0,
        'askAt': st.pendingAsk?.millisecondsSinceEpoch ?? 0,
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
  final l = AppLifecycleListener(onResume: () {
    _lastProbe = null; // عند فتح التطبيق: موقعك الآن مباشرة
    run();
  });
  ref.listen(geoSettingsProvider, (_, __) => run());
  ref.onDispose(() {
    t.cancel();
    l.dispose();
  });
});

/// لتشغيل المعالجة من الواجهة (بعد الحفظ أو منح الإذن).
final geoRunProvider = Provider<Future<String?> Function()>((ref) => () {
      _lastProbe = null; // فحص فوري للموقع
      return processGeo(ref);
    });

/// هل السجل المفتوح الآن خارج موقع العمل مؤقتًا؟
DateTime? pendingExitOf(GeoState s, AttendanceRecord? open) => open == null ? null : s.pendingExit;
