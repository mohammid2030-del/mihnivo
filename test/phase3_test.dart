import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/lab.dart';
import 'package:mihnivo/domain/work_cost.dart';
import 'package:mihnivo/widgets/inputs.dart';

void main() {
  group('محاكي المستقبل الوظيفي', () {
    test('الزيادة السنوية المركبة', () {
      final y = projectCareer(const CareerScenario(name: 'a', basic: 10000, allowances: 2000, raisePct: 10), 2);
      expect(y.length, 3);
      expect(y[0].monthly, 12000);
      expect(y[1].basic, closeTo(11000, 1e-6));
      expect(y[2].basic, closeTo(12100, 1e-6));
      expect(y[2].allowances, 2000);
      expect(y[2].cumulative, closeTo((12000 + 13000 + 14100) * 12, 1e-6));
    });

    test('الترقية تُطبّق بعد الزيادة في سنتها فقط', () {
      final y = projectCareer(const CareerScenario(name: 'a', basic: 10000, allowances: 0, raisePct: 0, promotionEvery: 2, promotionPct: 20), 4);
      expect([for (final e in y) e.promoted], [false, false, true, false, true]);
      expect(y[1].basic, 10000);
      expect(y[2].basic, closeTo(12000, 1e-6));
      expect(y[4].basic, closeTo(14400, 1e-6));
    });

    test('تغير البدلات بالسالب', () {
      final y = projectCareer(const CareerScenario(name: 'a', basic: 0, allowances: 1000, raisePct: 0, allowanceGrowthPct: -10), 1);
      expect(y[1].allowances, closeTo(900, 1e-6));
    });
  });

  group('مقارنة العروض', () {
    const a = JobOffer('أ', {Criterion.basic: 10000, Criterion.weeklyHours: 40, Criterion.commute: 500});
    const b = JobOffer('ب', {Criterion.basic: 12000, Criterion.weeklyHours: 48, Criterion.commute: 500});

    test('الأفضل في كل معيار يأخذ وزنه كاملًا، والمعايير المتساوية لا تميّز', () {
      final r = compareOffers([a, b], {Criterion.basic: 1, Criterion.weeklyHours: 1, Criterion.commute: 1});
      // أ: الساعات 1، الراتب 0، المواصلات متساوية 1 → 2/3
      expect(r[0].score, closeTo(200 / 3, 1e-6));
      expect(r[1].score, closeTo(200 / 3, 1e-6));
      expect(r[0].strengths, [Criterion.weeklyHours]);
      expect(r[0].weaknesses, [Criterion.basic]);
      expect(r[1].strengths, [Criterion.basic]);
    });

    test('الأوزان تغيّر النتيجة', () {
      final r = compareOffers([a, b], {Criterion.basic: 5, Criterion.weeklyHours: 1});
      expect(r[1].score > r[0].score, isTrue);
      final r2 = compareOffers([a, b], {Criterion.basic: 1, Criterion.weeklyHours: 5});
      expect(r2[0].score > r2[1].score, isTrue);
    });

    test('بدون أوزان النتيجة صفر، وقيمة الساعة صحيحة', () {
      expect(compareOffers([a, b], {}).every((r) => r.score == 0), isTrue);
      // (10000 - 500) ÷ (40 × 52 ÷ 12)
      expect(a.hourlyValue, closeTo(9500 / (40 * 52 / 12), 1e-9));
    });

    test('الحفظ والاستعادة', () {
      final s = LabState(offers: [a, b], weights: {...LabState.defaultWeights, Criterion.bonus: 0});
      final back = LabState.fromJson(s.toJson());
      expect(back.offers[1].v(Criterion.basic), 12000);
      expect(back.weights[Criterion.bonus], 0);
      expect(back.weights[Criterion.growth], 4);
    });
  });

  group('محاكي الادخار', () {
    test('بدون عائد ولا زيادة: قسمة بسيطة', () {
      final r = simulateSavings(const SavingsInput(goal: 12000, monthly: 1000));
      expect(r.months, 12);
      expect(r.contributed, 12000);
    });

    test('المبلغ الحالي والتخفيض يقصّران المدة', () {
      expect(simulateSavings(const SavingsInput(goal: 12000, current: 6000, monthly: 1000)).months, 6);
      expect(simulateSavings(const SavingsInput(goal: 12000, monthly: 1000, expenseCut: 1000)).months, 6);
    });

    test('الزيادة السنوية تبدأ من السنة الثانية', () {
      final r = simulateSavings(const SavingsInput(goal: 24000, monthly: 1000, raisePct: 100));
      // 12 شهر × 1000 = 12000، ثم 2000 شهريًا → 6 أشهر
      expect(r.months, 18);
    });

    test('العائد الشهري المركب', () {
      final r = simulateSavings(const SavingsInput(goal: 1e9, monthly: 100, returnPct: 12), maxMonths: 2);
      expect(r.balances[1], closeTo(100, 1e-9));
      expect(r.balances[2], closeTo(100 * 1.01 + 100, 1e-9));
    });

    test('هدف مستحيل أو محقق', () {
      expect(simulateSavings(const SavingsInput(goal: 1000, monthly: 0)).months, isNull);
      expect(simulateSavings(const SavingsInput(goal: 1000, current: 1000, monthly: 0)).months, 0);
    });
  });

  group('محاكي العمل الإضافي', () {
    test('العائد والوقت', () {
      final r = simulateOvertime(const OvertimeInput(
          hoursPerMonth: 52, hourlyRate: 100, costPerHour: 10, regularWeeklyHours: 40, sleepHoursPerDay: 8, commuteHoursPerWeek: 4));
      expect(r.gross, 5200);
      expect(r.costs, 520);
      expect(r.net, 4680);
      expect(r.netPerHour, 90);
      expect(r.weeklyExtraHours, closeTo(12, 1e-9));
      expect(r.freeHoursBefore, 168 - 40 - 56 - 4);
      expect(r.freeHoursAfter, closeTo(68 - 12, 1e-9));
      expect(r.exceeds48, isTrue);
    });
  });

  group('محاكي التقاعد', () {
    test('بدون عائد = مجموع الادخار', () {
      final s = simulateRetirement(const RetirementInput(age: 30, retireAge: 32, savings: 1000, monthly: 100, monthlyGrowthPct: 0, inflationPct: 0));
      expect(s[0].yearly, [1000, 2200, 3400]);
      expect(s[0].contributed, 2400);
      expect(s[0].real, 3400);
      expect(s[2].nominal > s[1].nominal && s[1].nominal > s[0].nominal, isTrue);
    });

    test('التضخم يخفض القيمة الحقيقية', () {
      final s = simulateRetirement(const RetirementInput(age: 30, retireAge: 31, monthly: 100, monthlyGrowthPct: 0, inflationPct: 10));
      expect(s[0].real, closeTo(1200 / 1.1, 1e-9));
      expect(s[0].monthlyAt4pct, closeTo(1200 * 0.04 / 12, 1e-9));
    });
  });

  test('صياغة المدة', () {
    expect(durationAr(70), 'ساعة و10 د');
    expect(durationAr(120), 'ساعتان');
    expect(durationAr(45), '45 د');
    expect(durationAr(195), '3 ساعات و15 د');
    expect(parseNum('1,250.5'), 1250.5);
  });

  group('التكلفة الحقيقية للدوام', () {
    // دوام ثابت: الأحد–الخميس من 8 إلى 4
    final pattern = WorkPattern.fixedDefault();

    test('تحويل التكرار إلى شهري', () {
      expect(const RecurringCost('1', '', CostCategory.fuel, 20, CostFrequency.perWorkDay).monthly(22), 440);
      expect(const RecurringCost('1', '', CostCategory.coffee, 12, CostFrequency.perWeek).monthly(0), closeTo(52, 1e-9));
      expect(const RecurringCost('1', '', CostCategory.clothes, 1200, CostFrequency.perYear).monthly(0), 100);
    });

    test('أيام الدوام: الماضي من الحضور الفعلي والقادم من الجدول', () {
      final now = DateTime(2026, 2, 15, 12); // أحد
      final recs = [
        AttendanceRecord(id: 1, checkIn: DateTime(2026, 2, 2, 7), checkOut: DateTime(2026, 2, 2, 15)),
        AttendanceRecord(id: 2, checkIn: DateTime(2026, 2, 3, 7), checkOut: DateTime(2026, 2, 3, 13)),
        AttendanceRecord(id: 3, checkIn: DateTime(2026, 1, 30, 7), checkOut: DateTime(2026, 1, 30, 15)), // شهر آخر
      ];
      final w = workInMonth(pattern, recs, 2026, 2, now);
      // من 15 إلى 28 فبراير: أيام الأحد–الخميس = 15..19 و22..26 = 10 أيام
      expect(w.days, 2 + 10);
      expect(w.hours, const Duration(hours: 8 + 6 + 80));
    });

    test('التقرير: الحصص وقيمة الساعة', () {
      final s = WorkCostState(
        items: const [
          RecurringCost('1', 'بنزين', CostCategory.fuel, 25, CostFrequency.perWorkDay),
          RecurringCost('2', 'موقف', CostCategory.parking, 300, CostFrequency.perMonth),
        ],
        entries: [
          CostEntry('3', DateTime(2026, 3, 5), CostCategory.clothes, 200),
          CostEntry('4', DateTime(2026, 4, 5), CostCategory.clothes, 999), // شهر آخر
        ],
        commuteMinutes: 60,
      );
      final r = workCostForMonth(s, const MonthWork(20, Duration(hours: 160)), 10000, 2026, 3);
      expect(r.monthly, 500 + 300 + 200);
      expect(r.daily, 50);
      expect(r.yearly, 12000);
      expect(r.netAfterCosts, 9000);
      expect(r.costShare, 0.1);
      expect(r.hourlyAfterCosts, 9000 / 160);
      expect(r.hourlyWithCommute, 9000 / 180);
      expect(r.ranked.first.key, CostCategory.fuel);
      final back = WorkCostState.fromJson(s.toJson());
      expect(back.items.length, 2);
      expect(back.entries[0].date, DateTime(2026, 3, 5));
      expect(back.commuteMinutes, 60);
    });
  });
}
