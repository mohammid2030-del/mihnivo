import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/core/country.dart';
import 'package:mihnivo/data/cities.dart';
import 'package:mihnivo/domain/events.dart';
import 'package:mihnivo/domain/occasions.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/prayer.dart';
import 'package:mihnivo/domain/rights.dart';
import 'package:mihnivo/services/events_service.dart';

void main() {
  group('قطر', () {
    test('العملة وأيام العمل والمصادر الرسمية', () {
      expect(countryByCode('QA').currency, 'ر.ق');
      expect(qatar.usdPeg, 3.64);
      expect(qatar.defaultWorkdays, {7, 1, 2, 3, 4});
      expect(qatar.isOfficialHost('www.almeezan.qa'), isTrue);
      expect(qatar.isOfficialHost('www.grsia.gov.qa'), isTrue);
      expect(qatar.isOfficialHost('www.qatarliving.com'), isFalse);
      expect(uae.isOfficialHost('www.almeezan.qa'), isFalse);
      expect(cities.firstWhere((c) => c.name == qatar.defaultCity).country, 'QA');
    });
  });

  group('راتب قطر', () {
    const c = SalaryConfig(basic: 6000, housing: 3000, gosiMode: 0, country: 'QA');

    test('الإضافي على الأساسي + 25%، ويوم الراحة الأساسي + 150%', () {
      expect(c.overtimeHourly, closeTo(31.25, 1e-9));
      expect(c.offDayHourly, closeTo(62.5, 1e-9));
      final slip = payslip(c, const Duration(hours: 10), offDay: const Duration(hours: 4));
      expect(slip.overtimePay, closeTo(6 * 31.25 + 4 * 62.5, 1e-9));
    });

    test('التأمينات للمواطن 7% بحد أعلى 100 ألف', () {
      expect(c.gosi, 0);
      expect(const SalaryConfig(basic: 6000, housing: 3000, gosiMode: 1, country: 'QA').gosi, closeTo(9000 * 0.07, 1e-9));
      expect(const SalaryConfig(basic: 150000, gosiMode: 1, country: 'QA').gosi, closeTo(7000, 1e-9));
    });
  });

  group('حاسبات حقوقي (قطر)', () {
    test('مكافأة نهاية الخدمة 3 أسابيع عن كل سنة', () {
      expect(endOfServiceQatar(basic: 6000, start: DateTime(2026, 1, 1), end: DateTime(2026, 10, 1)).due, 0);
      final r = endOfServiceQatar(basic: 6000, start: DateTime(2020, 1, 1), end: DateTime(2020, 1, 1).add(const Duration(days: 365 * 4)));
      expect(r.due, closeTo(200 * 21 * 4, 1e-6));
    });

    test('الإجازة والمرضية والإشعار والإضافي', () {
      expect(annualLeaveWeeksQatar(0.8), 0);
      expect(annualLeaveWeeksQatar(3), 3);
      expect(annualLeaveWeeksQatar(5), 4);
      final s = sickPayQatar(50, 6000);
      expect([s.fullDays, s.threeQuarterDays, s.unpaidDays], [14, 28, 8]);
      expect(s.pay, closeTo(14 * 200 + 28 * 100, 1e-9));
      expect(sickPayQatar(90, 6000).beyondDays, 6);
      expect(noticeMonthsQatar(1.5), 1);
      expect(noticeMonthsQatar(3), 2);
      expect(overtimePayQatar(basicWage: 6000, dayHours: 10), closeTo(312.5, 1e-9));
      expect(overtimePayQatar(basicWage: 6000, nightHours: 2, restDayHours: 4), closeTo(25 * (1.5 * 2 + 2.5 * 4), 1e-9));
    });

    test('محتوى حقوقي لقطر من مصادر حكومية فقط', () {
      final pack = RightsPack.parse(File('assets/rights/qa.json').readAsStringSync());
      expect(pack.country, 'QA');
      for (final t in pack.topics) {
        for (final p in t.points) {
          expect(qatar.isOfficialHost(Uri.parse(pack.sources[p.src]!.url).host), isTrue, reason: p.text);
        }
      }
      final calcs = {for (final t in pack.topics) t.calc}..remove('');
      expect(calcs, {'qa_eos', 'qa_annual', 'qa_sick', 'qa_notice', 'qa_overtime', 'qa_probation'});
    });

    test('يُرفض محتوى قطر إذا كان مصدره غير حكومي', () {
      final j = jsonDecode(File('assets/rights/qa.json').readAsStringSync()) as Map<String, dynamic>;
      (j['sources'] as Map<String, dynamic>)['law']['url'] = 'https://www.qatarliving.com/x';
      expect(() => RightsPack.parse(jsonEncode(j)), throwsFormatException);
    });
  });

  group('العطل الرسمية في قطر', () {
    final all = occasionsBetween(DateTime(2027, 1, 1), DateTime(2028, 1, 1), country: 'QA');
    List<Occasion> holidays() => all.where((o) => o.isHoliday).toList();

    test('اليوم الوطني واليوم الرياضي', () {
      expect(isOfficialHoliday(all, DateTime(2027, 12, 18)), isTrue);
      expect(isOfficialHoliday(all, DateTime(2027, 2, 9)), isTrue); // الثلاثاء الثاني من فبراير 2027
      expect(isOfficialHoliday(all, DateTime(2027, 2, 2)), isFalse);
      expect(all.any((o) => o.title.contains('السعودي') || o.title.contains('الاتحاد')), isFalse);
    });

    test('العيدان 3 أيام لكل منهما', () {
      final fitr = holidays().firstWhere((o) => o.title == 'إجازة عيد الفطر');
      expect(fitr.start, fromHijri(1448, 10, 1));
      expect(fitr.days, 3);
      final adha = holidays().firstWhere((o) => o.title == 'إجازة عيد الأضحى');
      expect(adha.start, fromHijri(1448, 12, 10));
      expect(adha.days, 3);
      expect(all.firstWhere((o) => o.title == 'شهر رمضان').note, contains('36'));
    });
  });

  group('فعاليات قطر', () {
    final pack = EventsPack.parse(File('assets/events/qa.json').readAsStringSync());

    test('الملف صالح وكل فعالية لها مصدر', () {
      expect(pack.country, 'QA');
      expect(pack.rejected, 0);
      expect(pack.events.length, greaterThanOrEqualTo(4));
      expect(pack.byId('web-summit-qatar-2027')!.start, DateTime(2027, 1, 31));
      expect(eventsRemoteFor('QA'), endsWith('/assets/events/qa.json'));
    });
  });

  group('مواقيت الصلاة في قطر (جدول وزارة الأوقاف)', () {
    final doha = cities.firstWhere((c) => c.name == 'الدوحة');

    test('بدون جدول لا يُعرض أي وقت محسوب', () {
      OfficialTimetable.qa = null;
      expect(prayersFor(DateTime(2026, 12, 11), doha).available, isFalse);
      expect(nextPrayer(DateTime(2026, 12, 11, 9), doha), isNull);
    });

    test('الدوحة تطابق الجدول الرسمي بالدقيقة', () {
      final f = File('assets/prayer/qa.json');
      if (!f.existsSync()) fail('assets/prayer/qa.json غير موجود');
      OfficialTimetable.qa = OfficialTimetable.parse(f.readAsStringSync());
      String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      final d = prayersFor(DateTime(2026, 11, 21), doha);
      expect(d.official, isTrue);
      expect([for (final p in d.prayers) hm(p.time)], ['04:34', '11:20', '14:23', '16:46', '18:16']);
      expect(hm(d.sunrise), '05:55');
      expect(prayerSourceLabel(doha), contains('الأوقاف'));
    });
  });
}
