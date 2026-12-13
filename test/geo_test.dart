import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/geo.dart';
import 'package:mihnivo/domain/live.dart';
import 'package:mihnivo/domain/payroll.dart';

void main() {
  final p = WorkPattern.fixedDefault(); // الأحد–الخميس 8 ص – 4 م
  final sun = DateTime(2026, 1, 4);
  DateTime t(int h, [int m = 0, int s = 0]) => sun.add(Duration(hours: h, minutes: m, seconds: s));
  final ws = shiftWindows(p, sun.subtract(const Duration(days: 1)), sun.add(const Duration(days: 2)));
  const grace = Duration(minutes: 45);
  AttendanceRecord rec(int id, DateTime a, [DateTime? b, bool extra = false]) => AttendanceRecord(id: id, checkIn: a, checkOut: b, extra: extra);

  GeoDecision go(GeoEventType type, DateTime at, {GeoState st = const GeoState(), AttendanceRecord? open, DateTime? ref}) =>
      decideGeo(e: GeoEvent(type, at, ref: ref), st: st, open: open, windows: ws, grace: grace);

  group('الحدود', () {
    const c = GeoPoint(24.7136, 46.6753);
    final sq = Workplace.square(c, 100);
    test('المربع ومساحته', () {
      expect(sq.polygon.length, 4);
      expect(areaM2(sq.polygon), closeTo(10000, 150));
      expect(sq.contains(c), isTrue);
      expect(sq.triggerRadiusM, greaterThanOrEqualTo(120));
    });
    test('خارج الحدود مع سماحية GPS', () {
      // 70 م شرق المركز = 20 م خارج الضلع
      final out20 = GeoPoint(c.lat, c.lng + 70 / (111320 * 0.9114));
      expect(insidePolygon(out20, sq.polygon), isFalse);
      expect(distanceToEdgeM(out20, sq.polygon), closeTo(20, 3));
      expect(sq.contains(out20), isTrue); // ضمن 40 م
      expect(sq.contains(out20, toleranceM: 10), isFalse);
      expect(distanceM(c, out20), closeTo(70, 2));
    });
  });

  group('الوصول', () {
    test('ضمن وقت الدوام → حضور بوقت الوصول الفعلي', () {
      final d = go(GeoEventType.enter, t(7, 52));
      expect(d.ops.single, isA<OpCheckIn>());
      expect((d.ops.single as OpCheckIn).at, t(7, 52));
      expect((d.ops.single as OpCheckIn).extra, isFalse);
    });

    test('قبل الدوام بأكثر من ساعتين أو بعده → لا حضور، سؤال عن الإضافي', () {
      final d = go(GeoEventType.enter, t(19));
      expect(d.ops, isEmpty);
      expect(d.state.pendingAsk, t(19));
      // نعم: يبدأ الإضافي من وقت الوصول وليس وقت الرد
      final y = go(GeoEventType.otYes, t(19, 10), st: d.state, ref: t(19));
      expect((y.ops.single as OpCheckIn).at, t(19));
      expect((y.ops.single as OpCheckIn).extra, isTrue);
      expect(y.state.pendingAsk, isNull);
      // لا: لا شيء
      final n = go(GeoEventType.otNo, t(19, 5), st: d.state);
      expect(n.ops, isEmpty);
      expect(n.state.pendingAsk, isNull);
    });

    test('يوم الراحة (الجمعة) → سؤال عن الإضافي', () {
      final fri = DateTime(2026, 1, 9, 10);
      final ws2 = shiftWindows(p, fri.subtract(const Duration(days: 1)), fri.add(const Duration(days: 1)));
      final d = decideGeo(e: GeoEvent(GeoEventType.enter, fri), st: const GeoState(), open: null, windows: ws2, grace: grace);
      expect(d.ops, isEmpty);
      expect(d.state.pendingAsk, fri);
    });

    test('زيارة فقط → تراجع يحذف الحضور', () {
      final open = rec(5, t(9));
      final d = go(GeoEventType.undoIn, t(9, 3), open: open, ref: t(9));
      expect(d.ops.single, isA<OpDelete>());
    });
  });

  group('الخروج المؤقت', () {
    final open = rec(7, t(8));
    test('خروج منتصف الدوام → انتظار، ثم عودة = استراحة', () {
      final e = go(GeoEventType.exit, t(12, 30), open: open);
      expect(e.ops, isEmpty);
      expect(e.state.pendingExit, t(12, 30));
      final back = go(GeoEventType.enter, t(12, 52), st: e.state, open: open);
      final b = back.ops.single as OpBreak;
      expect([b.from, b.to], [t(12, 30), t(12, 52)]);
      expect(back.state.pendingExit, isNull);
    });

    test('لم يعد خلال المهلة → انصراف بوقت الخروج الفعلي', () {
      final e = go(GeoEventType.exit, t(12, 30), open: open);
      expect(go(GeoEventType.tick, t(13, 10), st: e.state, open: open).ops, isEmpty);
      final out = go(GeoEventType.tick, t(13, 16), st: e.state, open: open);
      expect((out.ops.single as OpCheckOut).at, t(12, 30));
      expect(out.state.lastOutId, 7);
    });

    test('أكّد أنها استراحة → المهلة حتى نهاية الدوام', () {
      final e = go(GeoEventType.exit, t(12, 30), open: open);
      final b = go(GeoEventType.onBreak, t(12, 31), st: e.state, open: open);
      expect(go(GeoEventType.tick, t(14), st: b.state, open: open).ops, isEmpty);
      expect((go(GeoEventType.tick, t(16, 1), st: b.state, open: open).ops.single as OpCheckOut).at, t(12, 30));
    });

    test('أكّد أنه انصرف', () {
      final e = go(GeoEventType.exit, t(12, 30), open: open);
      expect((go(GeoEventType.left, t(12, 35), st: e.state, open: open).ops.single as OpCheckOut).at, t(12, 30));
    });

    test('عاد في نفس الدوام بعد تسجيل انصرافه → نكمل نفس السجل', () {
      const st = GeoState(lastOutId: 7, lastOutAt: null);
      final st2 = st.copyWith(lastOutId: 7, lastOutAt: t(12, 30));
      final d = go(GeoEventType.enter, t(14), st: st2);
      final r = d.ops.single as OpReopen;
      expect([r.id, r.breakFrom, r.breakTo], [7, t(12, 30), t(14)]);
    });
  });

  group('نهاية الدوام', () {
    test('المغادرة قبل النهاية بأقل من نصف ساعة → انصراف فوري، ويمكن التراجع', () {
      final open = rec(9, t(8));
      final d = go(GeoEventType.exit, t(15, 45), open: open);
      expect((d.ops.single as OpCheckOut).at, t(15, 45));
      final u = go(GeoEventType.undoOut, t(15, 47), st: d.state);
      expect((u.ops.single as OpReopen).id, 9);
      expect((u.ops.single as OpReopen).breakFrom, isNull);
    });

    test('العمل الإضافي المكلّف به ينتهي عند المغادرة', () {
      final open = rec(11, t(19), null, true);
      expect((go(GeoEventType.exit, t(21, 30), open: open).ops.single as OpCheckOut).at, t(21, 30));
    });
  });

  group('حساب الإضافي بالثانية', () {
    const cfg = SalaryConfig(basic: 7200, housing: 0, gosiMode: 0); // أجر الساعة 30، الإضافي 45
    test('الإضافي المكلّف به كله إضافي، حتى في يوم دوام', () {
      final r = [rec(1, t(8), t(16)), rec(2, t(19), t(20, 30), true)];
      expect(overtimeIn(p, r, sun, sun.add(const Duration(days: 1))), const Duration(hours: 1, minutes: 30));
    });

    test('الخروج والعودة في نفس المناوبة لا يُنقص الإضافي', () {
      // 8–12 ثم 13–17:30 = 8.5 ساعة عمل في مناوبة 8 ساعات → 30 دقيقة إضافي
      final r = [rec(1, t(8), t(12)), rec(2, t(13), t(17, 30))];
      expect(overtimeIn(p, r, sun, sun.add(const Duration(days: 1))), const Duration(minutes: 30));
    });

    test('أجر الإضافي بدقة الثانية', () {
      expect(cfg.overtimeHourly, closeTo(45, 1e-9));
      final pay = payslip(cfg, const Duration(minutes: 1, seconds: 30)).overtimePay;
      expect(pay, closeTo(45 * 90 / 3600, 1e-9)); // 1.125 ر.س
    });

    test('الدوام المباشر يحتسب ما عمله قبل خروجه في نفس المناوبة', () {
      final first = rec(1, t(8), t(12));
      final second = rec(2, t(13));
      final s = liveState(second, p, cfg, t(17, 30), records: [first, second]);
      expect(s.worked, const Duration(hours: 4, minutes: 30));
      expect(s.overtime, const Duration(minutes: 30));
      // الإضافي المكلّف به: كله إضافي
      final ex = rec(3, t(19), null, true);
      expect(liveState(ex, p, cfg, t(19, 0, 45), records: [first, ex]).overtime, const Duration(seconds: 45));
    });
  });

  group('الفحص المباشر للموقع', () {
    final place = Workplace.square(const GeoPoint(24.7136, 46.6753), 100);
    const inPos = GeoPoint(24.7136, 46.6753);
    const outPos = GeoPoint(24.7236, 46.6753); // ~1.1 كم
    final now = DateTime(2026, 12, 13, 8, 54);
    final win = [ShiftWindow(DateTime(2026, 12, 13, 5), DateTime(2026, 12, 13, 7), DateTime(2026, 12, 13, 15))];
    GeoEvent? probe(GeoPoint pos, {GeoState st = const GeoState(), AttendanceRecord? open, List<AttendanceRecord> recs = const [], double acc = 15}) =>
        probeEvent(place: place, pos: pos, accuracyM: acc, now: now, st: st, open: open, records: recs, windows: win);

    test('داخل الحدود وقت الدوام بلا حضور → دخول (حتى لو لم يُبلغ النظام)', () {
      final e = probe(inPos);
      expect(e?.type, GeoEventType.enter);
      final d = decideGeo(e: e!, st: const GeoState(), open: null, windows: win, grace: const Duration(minutes: 45));
      expect(d.ops.single, isA<OpCheckIn>());
    });

    test('لا يعيد الحضور بعد انصراف يدوي في نفس الدوام، ولا بعد «زيارة فقط»', () {
      final done = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 13, 7), checkOut: DateTime(2026, 12, 13, 8));
      expect(probe(inPos, recs: [done]), isNull);
      expect(probe(inPos, st: GeoState(quietUntil: DateTime(2026, 12, 13, 15))), isNull);
      expect(probe(inPos, st: GeoState(pendingAsk: DateTime(2026, 12, 13, 8))), isNull);
    });

    test('قراءة غير دقيقة تُتجاهل', () {
      expect(probe(inPos, acc: 500), isNull);
    });

    test('خارج الحدود مع حضور بالموقع → خروج، ومع حضور يدوي لا شيء', () {
      final geoOpen = AttendanceRecord(id: 2, checkIn: DateTime(2026, 12, 13, 7), source: 'geo');
      expect(probe(outPos, open: geoOpen)?.type, GeoEventType.exit);
      final manual = AttendanceRecord(id: 3, checkIn: DateTime(2026, 12, 13, 7));
      expect(probe(outPos, open: manual), isNull);
      expect(probe(outPos), isNull);
    });

    test('العودة أثناء الخروج المؤقت → دخول', () {
      final geoOpen = AttendanceRecord(id: 2, checkIn: DateTime(2026, 12, 13, 7), source: 'geo');
      expect(probe(inPos, open: geoOpen, st: GeoState(pendingExit: DateTime(2026, 12, 13, 8, 30)))?.type, GeoEventType.enter);
      expect(probe(inPos, open: geoOpen), isNull);
    });

    test('«تراجع: زيارة فقط» يوقف الحضور التلقائي حتى نهاية الدوام', () {
      final open = AttendanceRecord(id: 4, checkIn: DateTime(2026, 12, 13, 8, 50), source: 'geo');
      final d = decideGeo(e: GeoEvent(GeoEventType.undoIn, now), st: const GeoState(), open: open, windows: win, grace: const Duration(minutes: 45));
      expect(d.state.quietUntil, DateTime(2026, 12, 13, 15));
      expect(GeoState.fromJson(d.state.toJson()).quietUntil, DateTime(2026, 12, 13, 15));
    });

    test('مهلة الفحص في الخلفية بعد انصراف يدوي = نهاية الدوام', () {
      final done = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 13, 7), checkOut: DateTime(2026, 12, 13, 8));
      expect(probeSkipUntil(now: now, st: const GeoState(), open: null, records: [done], windows: win), DateTime(2026, 12, 13, 15));
      expect(probeSkipUntil(now: now, st: const GeoState(), open: null, records: const [], windows: win), isNull);
    });
  });
}
