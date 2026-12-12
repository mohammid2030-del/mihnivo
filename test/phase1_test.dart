import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/database.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/live.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/ready.dart';
import 'package:mihnivo/domain/schedule.dart';
import 'package:mihnivo/domain/sleep_stats.dart';

void main() {
  // 11 ديسمبر أول صباحي: 11-12 صباحي 7-15، 13-14 مسائي 15-23، 15-16 ليلي 23-07، 17-18 راحة
  final p8 = WorkPattern.rotating8h(DateTime(2026, 12, 11));
  const salary = SalaryConfig(basic: 4800, gosiMode: 0); // ساعة فعلية 20، أساسي 20، إضافي 30

  group('ترحيل قاعدة البيانات', () {
    test('كل إصدار له خطوات ولا فجوات', () {
      for (var v = 1; v <= schemaVersion; v++) {
        expect(migrations[v], isNotNull, reason: 'v$v');
        expect(migrations[v], isNotEmpty);
      }
      expect(migrations.keys.reduce((a, b) => a > b ? a : b), schemaVersion);
    });

    test('الترحيل لا يحذف أو يعدّل جداول قائمة', () {
      for (final sqls in migrations.values) {
        for (final s in sqls) {
          expect(s.toUpperCase().contains('DROP'), isFalse, reason: s);
          expect(s.toUpperCase().contains('DELETE'), isFalse, reason: s);
        }
      }
    });
  });

  group('الاستراحات', () {
    test('ساعات العمل = الحضور − الاستراحات', () {
      final r = AttendanceRecord(
        id: 1,
        checkIn: DateTime(2026, 12, 11, 7),
        checkOut: DateTime(2026, 12, 11, 16),
        breaks: const Duration(hours: 1),
      );
      expect(r.workedUntil(r.checkOut!), const Duration(hours: 8));
      // 9 ساعات حضور − ساعة استراحة = 8 = طول المناوبة ⇒ لا إضافي
      expect(overtimeIn(p8, [r], DateTime(2026, 12), DateTime(2027)), Duration.zero);
    });

    test('الاستراحة الجارية تُخصم لحظيًا', () {
      final r = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 11, 7), openBreak: DateTime(2026, 12, 11, 12));
      final now = DateTime(2026, 12, 11, 12, 30);
      expect(r.onBreak, isTrue);
      expect(r.breaksUntil(now), const Duration(minutes: 30));
      expect(r.workedUntil(now), const Duration(hours: 5));
    });
  });

  group('الدوام المباشر', () {
    test('داخل المناوبة: المتبقي والنسبة والدخل', () {
      final r = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 11, 7));
      final s = liveState(r, p8, salary, DateTime(2026, 12, 11, 11));
      expect(s.shift?.kind, ShiftKind.morning);
      expect(s.expectedEnd, DateTime(2026, 12, 11, 15));
      expect(s.remainingAt(DateTime(2026, 12, 11, 11)), const Duration(hours: 4));
      expect(s.progress, closeTo(0.5, 0.001));
      expect(s.income, closeTo(4 * 20, 0.001));
      expect(s.overtime, Duration.zero);
    });

    test('بعد نهاية المناوبة: إضافي ودخل بالسعر الإضافي', () {
      final r = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 11, 7));
      final s = liveState(r, p8, salary, DateTime(2026, 12, 11, 17));
      expect(s.finished, isTrue);
      expect(s.overtime, const Duration(hours: 2));
      expect(s.income, closeTo(8 * 20 + 2 * 30, 0.001));
    });

    test('حضور خارج الجدول (يوم راحة): عدّاد يوم كامل وكله إضافي', () {
      final r = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 17, 10));
      final s = liveState(r, p8, salary, DateTime(2026, 12, 17, 12));
      expect(s.unscheduled, isTrue);
      expect(s.expectedEnd, DateTime(2026, 12, 17, 18));
      expect(s.overtime, const Duration(hours: 2));
    });

    test('المناوبة الليلية بعد منتصف الليل', () {
      final r = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 15, 22, 55));
      final s = liveState(r, p8, salary, DateTime(2026, 12, 16, 3));
      expect(s.shift?.kind, ShiftKind.night);
      expect(s.expectedEnd, DateTime(2026, 12, 16, 7));
      expect(s.remainingAt(DateTime(2026, 12, 16, 3)), const Duration(hours: 4));
    });

    test('نسيان الانصراف بعد 4 ساعات من النهاية', () {
      final r = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 11, 7));
      expect(liveState(r, p8, salary, DateTime(2026, 12, 11, 18)).forgotCheckout(DateTime(2026, 12, 11, 18)), isFalse);
      expect(liveState(r, p8, salary, DateTime(2026, 12, 11, 20)).forgotCheckout(DateTime(2026, 12, 11, 20)), isTrue);
    });
  });

  group('استعد لدوامك', () {
    test('الخطة العكسية من بداية المناوبة', () {
      const c = ReadyConfig(sleep: 420, prep: 30, breakfast: 20, commute: 30, buffer: 10);
      final s = instanceOn(p8, DateTime(2026, 12, 12))!; // 7:00
      final plan = readyPlan(s, c);
      expect(plan.times[ReadyStep.arrive], DateTime(2026, 12, 12, 6, 50));
      expect(plan.times[ReadyStep.leave], DateTime(2026, 12, 12, 6, 20));
      expect(plan.times[ReadyStep.breakfast], DateTime(2026, 12, 12, 6));
      expect(plan.times[ReadyStep.prep], DateTime(2026, 12, 12, 5, 30));
      expect(plan.times[ReadyStep.wake], DateTime(2026, 12, 12, 5, 30));
      expect(plan.times[ReadyStep.sleep], DateTime(2026, 12, 11, 22, 30));
    });

    test('المناوبة المسائية لا تقترح النوم في النهار', () {
      final s = instanceOn(p8, DateTime(2026, 12, 13))!; // مسائي 3 م
      final plan = readyPlan(s, const ReadyConfig());
      expect(plan.times[ReadyStep.prep], DateTime(2026, 12, 13, 13, 30));
      expect(plan.times[ReadyStep.sleep], DateTime(2026, 12, 12, 23));
      expect(plan.times[ReadyStep.wake], DateTime(2026, 12, 13, 6));
      // الترتيب الزمني محفوظ
      final t = [for (final st in ReadyStep.values) plan.times[st]!];
      for (var i = 1; i < t.length; i++) {
        expect(t[i].isBefore(t[i - 1]), isFalse);
      }
    });

    test('المناوبة الليلية يُقترح فيها نوم نهاري', () {
      final s = instanceOn(p8, DateTime(2026, 12, 15))!; // ليلي 11 م
      final plan = readyPlan(s, const ReadyConfig());
      expect(plan.times[ReadyStep.prep], DateTime(2026, 12, 15, 21, 30));
      expect(plan.times[ReadyStep.sleep], DateTime(2026, 12, 15, 14, 30));
    });

    test('تنبيه عندما لا يتسع النوم بعد المناوبة السابقة', () {
      // المسائية 14 ديسمبر تنتهي 23:00، والليلية 15 ديسمبر تبدأ 23:00 ⇒ متسع
      // الليلية 16 ديسمبر تنتهي 07:00 يوم 17 ثم راحة ⇒ لا مشكلة
      final p12 = WorkPattern.rotating12h(DateTime(2026, 12, 11)); // نهاري 7-19 ×2 ثم ليلي 19-7 ×2
      final night = instanceOn(p12, DateTime(2026, 12, 13))!; // 19:00
      final prev = previousShift(p12, night)!; // نهاري 12 ديسمبر 7-19
      expect(prev.start, DateTime(2026, 12, 12, 7));
      final plan = readyPlan(night, const ReadyConfig(), previous: prev);
      expect(plan.sleepCut, isFalse); // من 19:30 أمس حتى 17:40 اليوم وقت كافٍ
      final second = instanceOn(p12, DateTime(2026, 12, 12))!; // نهاري ثاني يبدأ 7 بعد نهاري ينتهي 19
      final plan2 = readyPlan(second, const ReadyConfig(sleep: 660), previous: previousShift(p12, second));
      expect(plan2.sleepCut, isTrue); // 11 ساعة نوم لا تتسع بين العودة 19:30 والاستيقاظ 5:30
    });

    test('الفترات القصيرة بين المناوبات', () {
      // مسائي 14 ينتهي 23:00 وليلي 15 يبدأ 23:00 ⇒ فجوة 24 س
      // صباحي 12 ينتهي 15:00 ومسائي 13 يبدأ 15:00 ⇒ فجوة 24 س
      // ليلي 16 ينتهي 07:00 يوم 17 … لا قصيرة في نمط 8 ساعات بحد 11
      expect(shortGaps(p8, DateTime(2026, 12, 11), 11), isEmpty);
      // نمط 12 ساعة: نهاري 12 ينتهي 19 والنهاري التالي يبدأ 7 ⇒ 12 س (ليست أقل من 11)، والحد 13 يكشفها
      final p12 = WorkPattern.rotating12h(DateTime(2026, 12, 11));
      expect(shortGaps(p12, DateTime(2026, 12, 11), 13), isNotEmpty);
    });
  });

  group('النوم', () {
    test('الإحصائيات لا تخترع أيامًا غير مسجلة', () {
      final now = DateTime(2026, 12, 12, 9);
      final recs = [
        SleepRecord(id: 1, start: DateTime(2026, 12, 11, 23), end: DateTime(2026, 12, 12, 6)), // 7 س اليوم
        SleepRecord(id: 2, start: DateTime(2026, 12, 10, 0), end: DateTime(2026, 12, 10, 5)), // 5 س قبل يومين
      ];
      final s = sleepStats(recs, now, const Duration(hours: 7));
      expect(s.loggedDays, 2);
      expect(s.perDay[6], const Duration(hours: 7));
      expect(s.perDay[4], const Duration(hours: 5));
      expect(s.perDay[5], Duration.zero);
      expect(s.average, const Duration(hours: 6));
      expect(s.belowTarget, 1);
    });
  });
}
