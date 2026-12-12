import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/core/country.dart';
import 'package:mihnivo/data/cities.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/events.dart';
import 'package:mihnivo/domain/occasions.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/prayer.dart';
import 'package:mihnivo/domain/rights.dart';
import 'package:mihnivo/services/events_service.dart';

AttendanceRecord rec(int id, DateTime a, DateTime b) => AttendanceRecord(id: id, checkIn: a, checkOut: b);

void main() {
  group('الدول', () {
    test('العملة وأيام العمل والمصادر الرسمية', () {
      expect(countryByCode('AE').currency, 'د.إ');
      expect(countryByCode('XX').code, 'SA');
      expect(uae.defaultWorkdays, {1, 2, 3, 4, 5});
      expect(uae.isOfficialHost('u.ae'), isTrue);
      expect(uae.isOfficialHost('mohre.gov.ae'), isTrue);
      expect(uae.isOfficialHost('gulfnews.com'), isFalse);
      expect(saudiArabia.isOfficialHost('hrsd.gov.sa'), isTrue);
      expect(saudiArabia.isOfficialHost('u.ae'), isFalse);
      expect(cities.where((c) => c.country == 'AE').length, greaterThanOrEqualTo(8));
    });
  });

  group('راتب الإمارات', () {
    const c = SalaryConfig(basic: 6000, housing: 3000, gosiMode: 0, country: 'AE');

    test('العمل الإضافي على الأساسي + 25%، ويوم الراحة + 50%', () {
      expect(c.overtimeHourly, closeTo(31.25, 1e-9));
      expect(c.offDayHourly, closeTo(37.5, 1e-9));
      final slip = payslip(c, const Duration(hours: 10), offDay: const Duration(hours: 4));
      expect(slip.overtimePay, closeTo(6 * 31.25 + 4 * 37.5, 1e-9));
    });

    test('اشتراك المعاشات للمواطن فقط', () {
      expect(c.gosi, 0);
      expect(const SalaryConfig(basic: 6000, housing: 3000, gosiMode: 2, country: 'AE').gosi, closeTo(9000 * 0.11, 1e-9));
      expect(const SalaryConfig(basic: 6000, housing: 3000, gosiMode: 1, country: 'AE').gosi, closeTo(9000 * 0.05, 1e-9));
      // السعودية لم تتغير
      expect(const SalaryConfig(basic: 6000, housing: 3000, gosiMode: 1).gosi, closeTo(9000 * 0.0975, 1e-9));
    });

    test('تحويل الراتب لدولة أخرى يصفّر نوع الاشتراك ويحفظ الدولة', () {
      final s = const SalaryConfig(basic: 6000, gosiMode: 2).withCountry('AE');
      expect(s.country, 'AE');
      expect(s.gosiMode, 0);
      final back = SalaryConfig.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(back.country, 'AE');
      expect(SalaryConfig.fromJson(const {'basic': 1000}).country, 'SA');
    });

    test('فصل ساعات يوم الراحة عن العمل الإضافي العادي', () {
      final p = WorkPattern.fixedDefault().copyWith(workdays: uae.defaultWorkdays); // 8–4 من الإثنين للجمعة
      final records = [
        rec(1, DateTime(2027, 1, 11, 8), DateTime(2027, 1, 11, 18)), // الإثنين: ساعتان إضافيتان
        rec(2, DateTime(2027, 1, 16, 9), DateTime(2027, 1, 16, 14)), // السبت (راحة): 5 ساعات
      ];
      final s = overtimeSplitIn(p, records, DateTime(2027, 1, 1), DateTime(2027, 2, 1));
      expect(s.total, const Duration(hours: 7));
      expect(s.offDay, const Duration(hours: 5));
      final slip = payslipFor(c, p, records, DateTime(2027, 1, 1), DateTime(2027, 2, 1));
      expect(slip.overtimePay, closeTo(2 * 31.25 + 5 * 37.5, 1e-9));
    });
  });

  group('حاسبات حقوقي (الإمارات)', () {
    test('مكافأة نهاية الخدمة', () {
      // مثال: أساسي 9,000 وخدمة 8 سنوات = 31,500 + 27,000
      final r = endOfServiceUae(basic: 9000, start: DateTime(2018, 1, 1), end: DateTime(2018, 1, 1).add(const Duration(days: 365 * 8)));
      expect(r.due, closeTo(58500, 1));
      expect(endOfServiceUae(basic: 9000, start: DateTime(2026, 1, 1), end: DateTime(2026, 11, 1)).due, 0);
      final capped = endOfServiceUae(basic: 9000, start: DateTime(1990, 1, 1), end: DateTime(1990, 1, 1).add(const Duration(days: 365 * 30)));
      expect(capped.due, closeTo(9000 * 24, 1));
      // الغياب دون أجر يُستبعد: سنة وشهر مع 40 يوم غياب = أقل من سنة
      expect(endOfServiceUae(basic: 9000, start: DateTime(2025, 1, 1), end: DateTime(2026, 2, 1), unpaidDays: 40).due, 0);
    });

    test('الإجازة السنوية والمرضية والتجربة والإضافي', () {
      expect(annualLeaveDaysUae(0.4), 0);
      expect(annualLeaveDaysUae(0.75), 18);
      expect(annualLeaveDaysUae(1.2), 30);
      final s = sickPayUae(50, 3000);
      expect([s.fullDays, s.threeQuarterDays, s.unpaidDays, s.beyondDays], [15, 30, 5, 0]);
      expect(s.pay, closeTo(15 * 100 + 30 * 50, 1e-9));
      expect(sickPayUae(100, 3000).beyondDays, 10);
      expect(probationEndUae(DateTime(2027, 1, 10), 6), DateTime(2027, 7, 9));
      expect(probationEndUae(DateTime(2027, 1, 10), 9), DateTime(2027, 7, 9)); // لا تزيد على 6 أشهر
      expect(overtimePayUae(basicWage: 6000, dayHours: 10), closeTo(312.5, 1e-9));
      expect(overtimePayUae(basicWage: 6000, nightHours: 2, restDayHours: 4), closeTo(25 * 1.5 * 6, 1e-9));
    });

    test('محتوى حقوقي للإمارات من مصادر حكومية فقط', () {
      final pack = RightsPack.parse(File('assets/rights/ae.json').readAsStringSync());
      expect(pack.country, 'AE');
      for (final t in pack.topics) {
        for (final p in t.points) {
          expect(uae.isOfficialHost(Uri.parse(pack.sources[p.src]!.url).host), isTrue, reason: p.text);
        }
      }
      final calcs = {for (final t in pack.topics) t.calc}..remove('');
      expect(calcs, {'ae_eos', 'ae_annual', 'ae_sick', 'ae_notice', 'ae_overtime', 'ae_probation'});
    });

    test('يُرفض محتوى الإمارات إذا كان مصدره غير حكومي', () {
      final j = jsonDecode(File('assets/rights/ae.json').readAsStringSync()) as Map<String, dynamic>;
      (j['sources'] as Map<String, dynamic>)['hours']['url'] = 'https://gulfnews.com/x';
      expect(() => RightsPack.parse(jsonEncode(j)), throwsFormatException);
    });
  });

  group('العطل الرسمية في الإمارات', () {
    final all = occasionsBetween(DateTime(2027, 1, 1), DateTime(2028, 1, 1), country: 'AE');
    List<Occasion> holidays() => all.where((o) => o.isHoliday).toList();

    test('الميلادية والوطنية', () {
      expect(isOfficialHoliday(all, DateTime(2027, 1, 1)), isTrue);
      final etihad = holidays().firstWhere((o) => o.title.contains('عيد الاتحاد'));
      expect(etihad.start, DateTime(2027, 12, 2));
      expect(etihad.days, 2);
      expect(all.any((o) => o.title.contains('السعودي') || o.title == 'يوم التأسيس'), isFalse);
      expect(all.any((o) => o.title == 'يوم العلم الإماراتي' && !o.isHoliday), isTrue);
    });

    test('عيد الفطر من 29 رمضان إلى 3 شوال، والمولد ورأس السنة الهجرية', () {
      final fitr = holidays().firstWhere((o) => o.title == 'إجازة عيد الفطر');
      expect(fitr.start, fromHijri(1448, 9, 29));
      expect(fitr.end, fromHijri(1448, 10, 3));
      expect(fitr.days, inInclusiveRange(4, 5));
      final adha = holidays().firstWhere((o) => o.title.contains('الأضحى'));
      expect(adha.start, fromHijri(1448, 12, 9));
      expect(adha.days, 4);
      expect(holidays().any((o) => o.title == 'المولد النبوي الشريف'), isTrue);
      expect(holidays().any((o) => o.title.startsWith('رأس السنة الهجرية')), isTrue);
      final ramadan = all.firstWhere((o) => o.title == 'شهر رمضان');
      expect(ramadan.note, contains('ساعتين'));
    });

    test('السعودية بقيت كما هي', () {
      final sa = occasionsBetween(DateTime(2027, 1, 1), DateTime(2028, 1, 1));
      expect(isOfficialHoliday(sa, DateTime(2027, 9, 23)), isTrue);
      expect(isOfficialHoliday(sa, DateTime(2027, 1, 1)), isFalse);
      expect(sa.any((o) => o.title == 'المولد النبوي الشريف'), isFalse);
    });
  });

  group('فعاليات الإمارات', () {
    final pack = EventsPack.parse(File('assets/events/ae.json').readAsStringSync());

    test('الملف صالح وكل فعالية لها مصدر', () {
      expect(pack.country, 'AE');
      expect(pack.rejected, 0);
      expect(pack.events.length, greaterThanOrEqualTo(5));
      final idex = pack.byId('idex-2027')!;
      expect(idex.status, EventStatus.rescheduled);
      expect(idex.prevStart, DateTime(2027, 1, 21));
      expect(idex.start, DateTime(2027, 1, 25));
      expect(idex.hours!.label, isNotEmpty);
      expect(eventsRemoteFor('AE'), endsWith('/assets/events/ae.json'));
    });

    test('لا تُعتمد نسخة محفوظة من دولة أخرى', () {
      final saRaw = File('assets/events/sa.json').readAsStringSync();
      final v = chooseEvents(pack, EventsPrefs(cache: saRaw));
      expect(v.fromNetwork, isFalse);
      expect(v.pack.country, 'AE');
    });
  });

  group('مواقيت الصلاة في الإمارات (الجدول الرسمي)', () {
    final dubai = cities.firstWhere((c) => c.name == 'دبي');
    final abuDhabi = cities.firstWhere((c) => c.name == 'أبوظبي');

    test('بدون جدول لا يُعرض أي وقت محسوب', () {
      OfficialTimetable.ae = null;
      expect(prayersFor(DateTime(2026, 12, 11), dubai).available, isFalse);
      expect(nextPrayer(DateTime(2026, 12, 11, 9), dubai), isNull);
      // السعودية تبقى محسوبة
      expect(prayersFor(DateTime(2026, 12, 11), cities.first).available, isTrue);
    });

    test('أبوظبي تطابق ما نشرته الهيئة بالدقيقة', () {
      OfficialTimetable.ae = OfficialTimetable.parse(File('assets/prayer/ae.json').readAsStringSync());
      String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      final d = prayersFor(DateTime(2026, 12, 11), abuDhabi);
      expect(d.official, isTrue);
      expect([for (final p in d.prayers) hm(p.time)], ['05:34', '12:18', '15:16', '17:38', '18:57']);
      expect(hm(d.sunrise), '06:52');
      final o = prayersFor(DateTime(2026, 10, 25), abuDhabi);
      expect([for (final p in o.prayers) hm(p.time)], ['05:08', '12:09', '15:23', '17:50', '19:04']);
    });

    test('كل مدن الإمارات في الجدول، وخارج الجدول لا أوقات', () {
      final tt = OfficialTimetable.parse(File('assets/prayer/ae.json').readAsStringSync());
      OfficialTimetable.ae = tt;
      for (final c in cities.where((c) => c.country == 'AE')) {
        expect(tt.covers(c), isTrue, reason: c.name);
        final last = tt.lastDay(c)!;
        expect(prayersFor(last, c).available, isTrue);
        expect(prayersFor(last.add(const Duration(days: 1)), c).available, isFalse);
        final t = prayersFor(DateTime(2027, 3, 1), c);
        for (var i = 1; i < t.prayers.length; i++) {
          expect(t.prayers[i - 1].time.isBefore(t.prayers[i].time), isTrue, reason: c.name);
        }
      }
      expect(nextPrayer(DateTime(2026, 12, 11, 13), abuDhabi)!.prayer, Prayer.asr);
      expect(prayerSourceLabel(dubai), contains('الهيئة'));
    });
  });
}
