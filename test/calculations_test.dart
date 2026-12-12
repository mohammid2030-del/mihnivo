import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/core/format.dart';
import 'package:mihnivo/data/cities.dart';
import 'package:mihnivo/data/extra_models.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/leave_optimizer.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/prayer.dart';
import 'package:mihnivo/domain/schedule.dart';
import 'package:mihnivo/services/markets.dart';
import 'package:mihnivo/services/secure_files.dart';
import 'package:mihnivo/state/providers.dart';

AttendanceRecord rec(int id, DateTime a, [DateTime? b]) => AttendanceRecord(id: id, checkIn: a, checkOut: b);

void main() {
  // 11 ديسمبر 2026 أول يوم صباحي: 11-12 صباحي، 13-14 مسائي، 15-16 ليلي، 17-18 راحة
  final p8 = WorkPattern.rotating8h(DateTime(2026, 12, 11));

  group('العمل الإضافي', () {
    test('بعد نهاية المناوبة', () {
      final r = [rec(1, DateTime(2026, 12, 11, 7), DateTime(2026, 12, 11, 17))];
      expect(overtimeIn(p8, r, DateTime(2026, 12), DateTime(2027)), const Duration(hours: 2));
      // الحضور المبكر يُحسب ضمن الساعات: 6:30 إلى 15:30 = 9 ساعات ⇒ ساعة إضافية
      final r2 = [rec(1, DateTime(2026, 12, 11, 6, 30), DateTime(2026, 12, 11, 15, 30))];
      expect(overtimeIn(p8, r2, DateTime(2026, 12), DateTime(2027)), const Duration(hours: 1));
    });

    test('العمل في يوم راحة يُحسب كله إضافيًا', () {
      final r = [rec(1, DateTime(2026, 12, 17, 9), DateTime(2026, 12, 17, 14))];
      expect(overtimeIn(p8, r, DateTime(2026, 12), DateTime(2027)), const Duration(hours: 5));
    });

    test('المناوبة الليلية تتجاوز منتصف الليل', () {
      final r = [rec(1, DateTime(2026, 12, 15, 23), DateTime(2026, 12, 16, 8, 30))];
      expect(overtimeIn(p8, r, DateTime(2026, 12), DateTime(2027)), const Duration(minutes: 90));
    });

    test('الانصراف المبكر لا يعطي إضافيًا سالبًا، والسجل المفتوح لا يُحسب', () {
      final r = [
        rec(1, DateTime(2026, 12, 12, 7), DateTime(2026, 12, 12, 13)),
        rec(2, DateTime(2026, 12, 13, 15)),
      ];
      expect(overtimeIn(p8, r, DateTime(2026, 12), DateTime(2027)), Duration.zero);
    });

    test('تبديل مناوبة (صباحي مجدول وعمل مسائي) لا يُحسب كله إضافيًا', () {
      final r = [rec(1, DateTime(2026, 12, 12, 15), DateTime(2026, 12, 12, 23))];
      expect(overtimeIn(p8, r, DateTime(2026, 12), DateTime(2027)), Duration.zero);
    });

    test('مناوبة 12 ساعة: لا إضافي داخل الـ12', () {
      final p12 = WorkPattern.rotating12h(DateTime(2026, 12, 11));
      final r = [rec(1, DateTime(2026, 12, 11, 7), DateTime(2026, 12, 11, 19, 30))];
      expect(overtimeIn(p12, r, DateTime(2026, 12), DateTime(2027)), const Duration(minutes: 30));
    });

    test('خارج الفترة لا يُحسب', () {
      final r = [rec(1, DateTime(2026, 11, 30, 7), DateTime(2026, 11, 30, 20))];
      expect(overtimeIn(p8, r, DateTime(2026, 12), DateTime(2027)), Duration.zero);
    });
  });

  group('الراتب', () {
    test('أجر الساعة الإضافية — مثال المادة 107', () {
      // أساسي 4000 وإجمالي 5400 ⇒ 22.5 + 50% × 16.67 = 30.83
      const c = SalaryConfig(basic: 4000, housing: 1400, gosiMode: 0);
      expect(c.hourlyBasic, closeTo(16.667, 0.001));
      expect(c.hourlyActual, closeTo(22.5, 0.001));
      expect(c.overtimeHourly, closeTo(30.833, 0.001));
    });

    test('ساعات الدوام اليومية تغيّر أجر الساعة', () {
      const c = SalaryConfig(basic: 6000, dailyHours: 12, gosiMode: 0);
      expect(c.hourlyActual, closeTo(6000 / 30 / 12, 0.0001));
    });

    test('التأمينات على الأساسي + السكن فقط، بحد أعلى 45,000', () {
      const a = SalaryConfig(basic: 10000, housing: 2500, transport: 1000, gosiMode: 1);
      expect(a.gosi, closeTo(12500 * 0.0975, 0.001));
      const b = SalaryConfig(basic: 50000, housing: 10000, gosiMode: 2);
      expect(b.gosi, closeTo(45000 * 0.1075, 0.001));
      const c = SalaryConfig(basic: 8000, gosiMode: 0);
      expect(c.gosi, 0);
    });

    test('الصافي = الإجمالي + الإضافي − التأمينات − الخصومات', () {
      const c = SalaryConfig(basic: 11000, housing: 2750, transport: 1100, otherDeductions: 500, gosiMode: 1);
      final s = payslip(c, const Duration(hours: 12));
      final expected = 14850 + 12 * c.overtimeHourly - 13750 * 0.0975 - 500;
      expect(s.net, closeTo(expected, 0.001));
    });

    test('مواعيد الراتب', () {
      expect(nextPayday(DateTime(2026, 12, 12), 27), DateTime(2026, 12, 27));
      expect(nextPayday(DateTime(2026, 12, 27, 15), 27), DateTime(2026, 12, 27));
      expect(nextPayday(DateTime(2026, 12, 28), 27), DateTime(2027, 1, 27));
      expect(nextPayday(DateTime(2027, 2, 1), 31), DateTime(2027, 2, 28));
      expect(previousPayday(DateTime(2026, 12, 12), 27), DateTime(2026, 11, 27));
      expect(previousPayday(DateTime(2027, 3, 5), 31), DateTime(2027, 2, 28));
      expect(previousPayday(DateTime(2027, 1, 10), 27), DateTime(2026, 12, 27));
    });

    test('تنسيق المبالغ', () {
      expect(money(14334.37), '14,334.37');
      expect(money(950), '950.00');
      expect(money(-1234.5), '-1,234.50');
      expect(money(1000000), '1,000,000.00');
    });
  });

  group('الجدول', () {
    test('اليوم الحالي والتالي للمناوبة', () {
      expect(currentShift(p8, DateTime(2026, 12, 12, 10))?.kind, ShiftKind.morning);
      expect(currentShift(p8, DateTime(2026, 12, 12, 16)), isNull);
      expect(nextShift(p8, DateTime(2026, 12, 16, 8))?.start, DateTime(2026, 12, 16, 23));
      expect(nextShift(p8, DateTime(2026, 12, 17, 8))?.start, DateTime(2026, 12, 19, 7));
      expect(nextOffDay(p8, DateTime(2026, 12, 12)), DateTime(2026, 12, 17));
    });

    test('الساعات المجدولة لأسبوع', () {
      // 13-19 ديسمبر: مسائي×2، ليلي×2، راحة×2، صباحي×1 = 5 مناوبات × 8 = 40
      expect(scheduledBetween(p8, DateTime(2026, 12, 13), DateTime(2026, 12, 20)), const Duration(hours: 40));
    });

    test('بداية الأسبوع الأحد', () {
      expect(weekStart(DateTime(2026, 12, 12)), DateTime(2026, 12, 6));
      expect(weekStart(DateTime(2026, 12, 13)), DateTime(2026, 12, 13));
    });

    test('حفظ واسترجاع النمط', () {
      final back = WorkPattern.fromJson(jsonDecode(jsonEncode(p8.toJson())) as Map<String, dynamic>);
      expect(back.cycle, p8.cycle);
      expect(kindOn(back, DateTime(2027, 3, 1)), kindOn(p8, DateTime(2027, 3, 1)));
    });
  });

  group('الإجازات', () {
    test('الاقتراحات صحيحة ولا تتداخل', () {
      final ideas = bestLeaveIdeas(p8, DateTime(2026, 12, 12));
      expect(ideas, isNotEmpty);
      for (final i in ideas) {
        for (final d in i.leaveDates) {
          expect(kindOn(p8, d).isWork, isTrue, reason: 'يوم الإجازة لازم يكون يوم عمل');
        }
        expect(i.restDays, greaterThanOrEqualTo(i.leaveDays + 2));
        // كل يوم في الكتلة إما راحة أو إجازة
        for (var d = i.blockStart; !d.isAfter(i.blockEnd); d = d.add(const Duration(days: 1))) {
          expect(!kindOn(p8, d).isWork || i.leaveDates.contains(d), isTrue);
        }
      }
      for (var a = 0; a < ideas.length; a++) {
        for (var b = a + 1; b < ideas.length; b++) {
          final x = ideas[a], y = ideas[b];
          expect(x.blockEnd.isBefore(y.blockStart) || y.blockEnd.isBefore(x.blockStart), isTrue);
        }
      }
    });

    test('الرصيد والمستهلك', () {
      final s = LeavesState(annualEntitlement: 21, leaves: [
        Leave(id: 1, type: LeaveType.annual, start: DateTime(2026, 3, 1), days: 5),
        Leave(id: 2, type: LeaveType.annual, start: DateTime(2025, 3, 1), days: 7),
        Leave(id: 3, type: LeaveType.sick, start: DateTime(2026, 4, 10), days: 2),
        Leave(id: 4, type: LeaveType.permission, start: DateTime(2026, 4, 2), hours: 1.5),
      ]);
      expect(s.usedAnnual(2026), 5);
      expect(s.usedSick(2026), 2);
      expect(s.permissionHours(2026), 1.5);
      expect(s.isOnLeave(DateTime(2026, 3, 5)), isTrue);
      expect(s.isOnLeave(DateTime(2026, 3, 6)), isFalse);
      expect(s.isOnLeave(DateTime(2026, 4, 2)), isFalse); // الاستئذان ليس يوم إجازة
      final back = LeavesState.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(back.usedAnnual(2026), 5);
    });
  });

  group('الأسواق', () {
    final tasi = markets.firstWhere((m) => m.code == 'TASI');
    final nyse = markets.firstWhere((m) => m.code == 'NYSE');
    final dfm = markets.firstWhere((m) => m.code == 'DFM');

    test('السوق السعودي', () {
      // الأحد 13 ديسمبر 11:00 الرياض = 08:00 UTC
      expect(marketStatus(tasi, DateTime.utc(2026, 12, 13, 8)).open, isTrue);
      // الجمعة مغلق، يفتح الأحد 10:00 الرياض = 07:00 UTC
      final fri = marketStatus(tasi, DateTime.utc(2026, 12, 18, 8));
      expect(fri.open, isFalse);
      expect(fri.nextChange.isAtSameMomentAs(DateTime.utc(2026, 12, 20, 7)), isTrue);
      expect(tasi.days.contains(DateTime.sunday), isTrue);
      expect(marketStatus(tasi, DateTime.utc(2026, 12, 13, 8)).hoursLocal, '10:00–15:00');
    });

    test('سوق دبي بتوقيت الإمارات', () {
      // الإثنين 14 ديسمبر 10:30 دبي = 06:30 UTC
      expect(marketStatus(dfm, DateTime.utc(2026, 12, 14, 6, 30)).open, isTrue);
      expect(marketStatus(dfm, DateTime.utc(2026, 12, 13, 7)).open, isFalse); // الأحد
      expect(marketStatus(dfm, DateTime.utc(2026, 12, 14, 7)).hoursLocal, '09:00–13:45');
    });

    test('السوق الأمريكي مع التوقيت الصيفي', () {
      // شتاء: الإثنين 14 ديسمبر 10:00 نيويورك = 15:00 UTC
      final w = marketStatus(nyse, DateTime.utc(2026, 12, 14, 15));
      expect(w.open, isTrue);
      expect(w.hoursLocal, '17:30–00:00');
      // صيف: الإثنين 13 يوليو 10:00 نيويورك = 14:00 UTC
      final s = marketStatus(nyse, DateTime.utc(2026, 7, 13, 14));
      expect(s.open, isTrue);
      expect(s.hoursLocal, '16:30–23:00');
      // قبل الافتتاح بساعة في الشتاء
      expect(marketStatus(nyse, DateTime.utc(2026, 12, 14, 13, 30)).open, isFalse);
    });
  });

  group('الصلاة', () {
    test('جدة متأخرة عن الرياض بحوالي نصف ساعة', () {
      final r = prayersFor(DateTime(2026, 12, 12), cities.firstWhere((c) => c.name == 'الرياض'));
      final j = prayersFor(DateTime(2026, 12, 12), cities.firstWhere((c) => c.name == 'جدة'));
      final diff = j.prayers[1].time.difference(r.prayers[1].time).inMinutes;
      expect(diff, inInclusiveRange(28, 32));
    });

    test('ترتيب الصلوات صحيح في كل المدن', () {
      for (final c in cities.where((c) => !OfficialTimetable.officialOnly.contains(c.country))) {
        final d = prayersFor(DateTime(2027, 6, 21), c);
        final t = d.prayers.map((x) => x.time).toList();
        expect(t[0].isBefore(d.sunrise), isTrue, reason: c.name);
        for (var i = 1; i < t.length; i++) {
          expect(t[i - 1].isBefore(t[i]), isTrue, reason: '${c.name} ${d.prayers[i].prayer}');
        }
      }
    });

    test('الصلوات داخل المناوبة', () {
      final riyadh = cities.first;
      final s = instanceOn(p8, DateTime(2026, 12, 12))!; // 7 ص – 3 م
      final inside = prayersBetween(s.start, s.end, riyadh).map((x) => x.prayer).toList();
      expect(inside, [Prayer.dhuhr, Prayer.asr]);
      final night = instanceOn(p8, DateTime(2026, 12, 15))!; // 11 م – 7 ص
      expect(prayersBetween(night.start, night.end, riyadh).map((x) => x.prayer).toList(), [Prayer.fajr]);
    });
  });

  group('التخزين والتشفير', () {
    test('النسخة الاحتياطية تُفك بنفس كلمة المرور فقط', () {
      final data = SecureFiles.encryptWithPassword('سر123', '{"a":1}');
      expect(SecureFiles.decryptWithPassword('سر123', data), '{"a":1}');
      String? wrong;
      try {
        wrong = SecureFiles.decryptWithPassword('خطأ', data);
      } catch (_) {}
      expect(wrong, isNot('{"a":1}'));
    });

    test('التفضيلات والمخطط', () {
      const pr = Prefs(cityIndex: 3, themeMode: 1, hideHome: true, bioLock: true, notifyPrayer: false);
      final back = Prefs.fromJson(jsonDecode(jsonEncode(pr.toJson())) as Map<String, dynamic>);
      expect(back.cityIndex, 3);
      expect(back.themeMode, 1);
      expect(back.hideHome, isTrue);
      expect(back.notifyPrayer, isFalse);
      const plan = PlannerState(commitments: [Commitment('إيجار', 3500, 1)], monthlyExpenses: 3000, savingsPct: 30);
      final pb = PlannerState.fromJson(jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>);
      expect(pb.commitmentsTotal, 3500);
      expect(pb.savingsPct, 30);
    });
  });

  test('تنسيق الوقت والمدة', () {
    expect(minutesToLabel(0), '12:00 ص');
    expect(minutesToLabel(12 * 60), '12:00 م');
    expect(minutesToLabel(23 * 60 + 5), '11:05 م');
    expect(hms(const Duration(hours: 2, minutes: 14, seconds: 36)), '02:14:36');
    expect(hoursLabel(const Duration(minutes: 90)), '1.5');
    expect(daysBetween(DateTime(2026, 12, 31), DateTime(2027, 1, 2)), 2);
  });
}
