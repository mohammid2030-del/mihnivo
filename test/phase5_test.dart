import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/extra_models.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/goals.dart';
import 'package:mihnivo/domain/journey.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/rights.dart';

void main() {
  group('محتوى حقوقي', () {
    final pack = RightsPack.parse(File('assets/rights/sa.json').readAsStringSync());

    test('كل نقطة لها مصدر حكومي رسمي، وتاريخ التحقق موجود', () {
      expect(pack.topics.length, greaterThanOrEqualTo(12));
      for (final t in pack.topics) {
        expect(t.points, isNotEmpty, reason: t.id);
        for (final p in t.points) {
          final s = pack.sources[p.src]!;
          expect(Uri.parse(s.url).host.endsWith('.gov.sa'), isTrue, reason: s.url);
          expect(Uri.parse(s.url).scheme, 'https');
        }
      }
      expect(pack.verifiedAt, DateTime(2026, 12, 12));
    });

    test('يغطي كل الموضوعات المطلوبة', () {
      final ids = pack.topics.map((t) => t.id).toSet();
      expect(ids, containsAll(['hours', 'overtime', 'annual', 'sick', 'probation', 'termination', 'resignation', 'eos', 'wages', 'holidays', 'ramadan']));
    });

    test('يرفض المحتوى بلا مصدر أو بمصدر غير حكومي', () {
      expect(() => RightsPack.parse('{"country":"SA","countryName":"x","version":1,"verifiedAt":"2026-01-01","law":"","scope":"","disclaimer":"",'
          '"sources":{"a":{"title":"t","publisher":"p","url":"https://example.com/x"}},"topics":[{"id":"x","title":"x","points":[{"text":"t","src":"a"}]}]}'),
          throwsFormatException);
      expect(() => RightsPack.parse('{"country":"SA","countryName":"x","version":1,"verifiedAt":"2026-01-01","law":"","scope":"","disclaimer":"",'
          '"sources":{},"topics":[{"id":"x","title":"x","points":[{"text":"t","src":"missing"}]}]}'), throwsFormatException);
    });

    test('العطلات: أيام العيدين واليوم الوطني والتأسيس من اللائحة الرسمية', () {
      final h = pack.topics.firstWhere((t) => t.id == 'holidays');
      expect(h.points.every((p) => p.pending == null), isTrue);
      final all = h.points.map((p) => p.text).join(' ');
      expect(all, contains('عيد الفطر 4 أيام'));
      expect(all, contains('عيد الأضحى 4 أيام'));
      expect(all, contains('23 سبتمبر'));
      expect(all, contains('22 فبراير'));
    });

    test('أرقام المواد المعروضة فقط للنقاط المتحقق منها', () {
      final refs = [for (final t in pack.topics) for (final p in t.points) if (p.ref.isNotEmpty) p.ref];
      expect(refs.length, greaterThanOrEqualTo(25));
      final wages = pack.topics.firstWhere((t) => t.id == 'wages');
      expect(wages.points.every((p) => p.ref.isEmpty), isTrue); // أرقامها غير مؤكدة في المصدر
    });
  });

  group('حاسبات الحقوق', () {
    test('مكافأة نهاية الخدمة', () {
      // 8 سنوات بأجر 10,000: 5 × 5,000 + 3 × 10,000 = 55,000
      final e = endOfService(wage: 10000, start: DateTime(2018, 1, 1), end: DateTime(2018, 1, 1).add(const Duration(days: 365 * 8)), resignation: false);
      expect(e.full, closeTo(55000, 0.01));
      expect(e.due, closeTo(55000, 0.01));
      final r = endOfService(wage: 10000, start: DateTime(2018, 1, 1), end: DateTime(2018, 1, 1).add(const Duration(days: 365 * 8)), resignation: true);
      expect(r.factor, closeTo(2 / 3, 1e-9));
    });

    test('نسب الاستقالة عند الحدود', () {
      EosResult at(int years) =>
          endOfService(wage: 6000, start: DateTime(2000), end: DateTime(2000).add(Duration(days: 365 * years)), resignation: true);
      expect(at(1).factor, 0);
      expect(at(2).factor, closeTo(1 / 3, 1e-9));
      expect(at(5).factor, closeTo(1 / 3, 1e-9));
      expect(at(6).factor, closeTo(2 / 3, 1e-9));
      expect(at(10).factor, 1);
      // أجزاء السنة: سنة ونصف = 0.75 شهر
      final half = endOfService(wage: 6000, start: DateTime(2000), end: DateTime(2000).add(const Duration(days: 365 + 182)), resignation: false);
      expect(half.full, closeTo(6000 / 2 * (547 / 365), 0.01));
    });

    test('الإجازة السنوية والمرضية', () {
      expect(annualLeaveDays(4.9), 21);
      expect(annualLeaveDays(5), 30);
      final s = sickPay(130, 9000);
      expect([s.fullDays, s.threeQuarterDays, s.unpaidDays, s.beyondDays], [30, 60, 30, 10]);
      expect(s.pay, closeTo(300 * 30 + 300 * 0.75 * 60, 1e-9));
    });

    test('الإشعار والتعويض', () {
      expect(noticeDays(byEmployer: true, monthlyWage: true), 60);
      expect(noticeDays(byEmployer: false, monthlyWage: true), 30);
      expect(noticeDays(byEmployer: true, monthlyWage: false), 30);
      expect(unfairTerminationComp(wage: 10000, serviceYears: 2, fixedTerm: false), 20000); // الحد الأدنى شهران
      expect(unfairTerminationComp(wage: 10000, serviceYears: 10, fixedTerm: false), 50000);
      expect(unfairTerminationComp(wage: 10000, serviceYears: 1, fixedTerm: true, remainingMonths: 7), 70000);
    });

    test('العمل الإضافي ونهاية التجربة', () {
      expect(overtimePay(hours: 10, fullWage: 12000, basicWage: 9600), closeTo(10 * (50 + 20), 1e-9));
      expect(probationEnd(DateTime(2026, 1, 1), 90), DateTime(2026, 3, 31));
      expect(probationEnd(DateTime(2026, 1, 1), 400), DateTime(2026, 1, 1).add(const Duration(days: 179)));
      expect(probationEnd(DateTime(2026, 1, 1), 90, excludedDays: 4), DateTime(2026, 4, 4));
    });
  });

  group('إحصائيات الرحلة', () {
    final p = WorkPattern.fixedDefault(); // الأحد–الخميس 8–4
    AttendanceRecord rec(int id, DateTime d, {int h = 8}) =>
        AttendanceRecord(id: id, checkIn: d.add(const Duration(hours: 8)), checkOut: d.add(Duration(hours: 8 + h)));

    test('لا تُحسب الأيام قبل الانضمام، والأيام غير المسجلة ليست راحة', () {
      // يناير 2026: أول استخدام الأحد 11 يناير. حضور 11 و12 فقط، والآن 20 يناير
      final records = [rec(1, DateTime(2026, 1, 11)), rec(2, DateTime(2026, 1, 12), h: 10)];
      final st = journeyStats(pattern: p, records: records, periodStart: DateTime(2026, 1), periodEnd: DateTime(2026, 2), now: DateTime(2026, 1, 20, 12));
      expect(st.from, DateTime(2026, 1, 11));
      expect(st.workDays, 2);
      expect(st.hours, const Duration(hours: 18));
      expect(st.overtime, const Duration(hours: 2));
      // من 13 إلى 19 يناير: الثلاثاء–الخميس 13–15 و18–19 بلا تسجيل = 5، والجمعة والسبت 16–17 راحة = 2
      expect(st.unrecordedDays, 5);
      expect(st.restDays, 2);
    });

    test('الإجازة المسجلة تُحسب إجازة لا عملًا غير مسجل', () {
      final records = [rec(1, DateTime(2026, 1, 11))];
      final st = journeyStats(
        pattern: p,
        records: records,
        periodStart: DateTime(2026, 1),
        periodEnd: DateTime(2026, 2),
        now: DateTime(2026, 1, 16, 12),
        leaves: LeavesState(leaves: [Leave(id: 1, type: LeaveType.annual, start: DateTime(2026, 1, 12), days: 3)]),
      );
      expect(st.leaveDays, 3);
      expect(st.unrecordedDays, 1); // الخميس 15
    });

    test('الدخل المسجل والتقديري منفصلان، والشهر الجاري لا يُقدَّر', () {
      final records = [rec(1, DateTime(2025, 11, 2))];
      final st = journeyStats(
        pattern: p,
        records: records,
        periodStart: DateTime(2025, 1),
        periodEnd: DateTime(2026, 1),
        now: DateTime(2025, 12, 15),
        salary: const SalaryConfig(basic: 10000, gosiMode: 0),
        received: const {'2025-11': 9500},
      );
      expect(st.incomeRecorded, 9500);
      expect(st.monthsRecorded, 1);
      expect(st.monthsEstimated, 0); // ديسمبر لم يكتمل
    });

    test('الأهداف المحققة داخل الفترة فقط', () {
      final st = journeyStats(
        pattern: p,
        records: const [],
        periodStart: DateTime(2026),
        periodEnd: DateTime(2027),
        now: DateTime(2026, 6, 1),
        goals: [
          Goal(id: 'a', title: 'ترقية', type: GoalType.promotion, created: DateTime(2025), achievedAt: DateTime(2026, 3, 1)),
          Goal(id: 'b', title: 'قديم', type: GoalType.skill, created: DateTime(2024), achievedAt: DateTime(2025, 3, 1)),
        ],
      );
      expect(st.goalsAchieved.map((g) => g.id), ['a']);
      expect(st.promotions.length, 1);
      expect(st.hasData, isTrue);
      expect(st.restDays, 0); // بلا أي حضور لا نحسب أيامًا
    });
  });
}
