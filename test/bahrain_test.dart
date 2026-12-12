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
  group('البحرين', () {
    test('العملة وأيام العمل والمصادر الرسمية', () {
      expect(countryByCode('BH').currency, 'د.ب');
      expect(bahrain.usdPeg, 0.376);
      expect(bahrain.defaultWorkdays, {7, 1, 2, 3, 4});
      expect(bahrain.isOfficialHost('www.lloc.gov.bh'), isTrue);
      expect(bahrain.isOfficialHost('www.bahrain.bh'), isTrue);
      expect(bahrain.isOfficialHost('www.gdnonline.com'), isFalse);
      expect(qatar.isOfficialHost('www.lloc.gov.bh'), isFalse);
      expect(cities.where((c) => c.country == 'BH').length, greaterThanOrEqualTo(5));
    });
  });

  group('راتب البحرين', () {
    const c = SalaryConfig(basic: 600, housing: 150, gosiMode: 0, country: 'BH');

    test('الإضافي على الأجر + 25%، ويوم الراحة + 150%', () {
      final h = 750 / 30 / 8;
      expect(c.overtimeHourly, closeTo(h * 1.25, 1e-9));
      expect(c.offDayHourly, closeTo(h * 2.5, 1e-9));
    });

    test('التأمين: الوافد 1% والمواطن 8%', () {
      expect(c.gosi, closeTo(7.5, 1e-9));
      expect(const SalaryConfig(basic: 600, housing: 150, gosiMode: 1, country: 'BH').gosi, closeTo(60, 1e-9));
    });
  });

  group('حاسبات حقوقي (البحرين)', () {
    test('المكافأة: نصف شهر لأول 3 سنوات ثم شهر', () {
      final s = DateTime(2020, 1, 1);
      expect(endOfServiceBahrain(wage: 800, start: s, end: s.add(const Duration(days: 365 * 2))).due, closeTo(800, 1e-6));
      expect(endOfServiceBahrain(wage: 800, start: s, end: s.add(const Duration(days: 365 * 5))).due, closeTo(1200 + 1600, 1e-6));
    });

    test('السنوية والمرضية والإضافي والتجربة', () {
      expect(annualLeaveDaysBahrain(2), 30);
      expect(annualLeaveDaysBahrain(0.5), 15);
      final s = sickPayBahrain(60, 600);
      expect([s.fullDays, s.threeQuarterDays, s.unpaidDays, s.beyondDays], [15, 20, 20, 5]);
      expect(s.pay, closeTo(15 * 20 + 20 * 10, 1e-9));
      expect(overtimePayBahrain(wage: 600, nightHours: 2, restDayHours: 4), closeTo(2.5 * (1.5 * 2 + 2.5 * 4), 1e-9));
      expect(probationEndBahrain(DateTime(2027, 1, 1), 3), DateTime(2027, 3, 31));
    });

    test('محتوى حقوقي للبحرين من مصادر حكومية فقط', () {
      final pack = RightsPack.parse(File('assets/rights/bh.json').readAsStringSync());
      expect(pack.country, 'BH');
      for (final t in pack.topics) {
        for (final p in t.points) {
          expect(bahrain.isOfficialHost(Uri.parse(pack.sources[p.src]!.url).host), isTrue, reason: p.text);
        }
      }
      final calcs = {for (final t in pack.topics) t.calc}..remove('');
      expect(calcs, {'bh_eos', 'bh_annual', 'bh_sick', 'bh_notice', 'bh_overtime', 'bh_probation'});
    });

    test('يُرفض محتوى البحرين إذا كان مصدره غير حكومي', () {
      final j = jsonDecode(File('assets/rights/bh.json').readAsStringSync()) as Map<String, dynamic>;
      (j['sources'] as Map<String, dynamic>)['law']['url'] = 'https://www.gdnonline.com/x';
      expect(() => RightsPack.parse(jsonEncode(j)), throwsFormatException);
    });
  });

  group('العطل الرسمية في البحرين', () {
    final all = occasionsBetween(DateTime(2027, 1, 1), DateTime(2028, 1, 1), country: 'BH');
    List<Occasion> holidays() => all.where((o) => o.isHoliday).toList();

    test('الميلادية والوطنية', () {
      expect(isOfficialHoliday(all, DateTime(2027, 1, 1)), isTrue);
      expect(isOfficialHoliday(all, DateTime(2027, 5, 1)), isTrue);
      expect(isOfficialHoliday(all, DateTime(2027, 12, 17)), isTrue);
      expect(all.where((o) => o.start == DateTime(2027, 5, 1)).length, 1);
    });

    test('الهجرية حسب قرار مجلس الوزراء 1 لسنة 2013', () {
      final ashura = holidays().firstWhere((o) => o.title == 'عاشوراء');
      expect(ashura.days, 2);
      expect(holidays().any((o) => o.title == 'المولد النبوي الشريف'), isTrue);
      expect(holidays().any((o) => o.title.startsWith('رأس السنة الهجرية')), isTrue);
      final fitr = holidays().firstWhere((o) => o.title == 'إجازة عيد الفطر');
      expect(fitr.start, fromHijri(1448, 10, 1));
      expect(fitr.days, 3);
      final adha = holidays().firstWhere((o) => o.title == 'إجازة عيد الأضحى');
      expect(adha.start, fromHijri(1448, 12, 10));
      expect(all.any((o) => o.title == 'يوم عرفة' && !o.isHoliday), isTrue);
    });
  });

  group('فعاليات البحرين', () {
    test('الملف صالح وكل فعالية لها مصدر', () {
      final pack = EventsPack.parse(File('assets/events/bh.json').readAsStringSync());
      expect(pack.country, 'BH');
      expect(pack.rejected, 0);
      expect(pack.byId('bahrain-gp-2027')!.start, DateTime(2027, 3, 12));
      expect(eventsRemoteFor('BH'), endsWith('/assets/events/bh.json'));
    });
  });

  group('مواقيت الصلاة في البحرين', () {
    test('تُحسب بتقويم أم القرى على الجهاز', () {
      final manama = cities.firstWhere((c) => c.name == 'المنامة');
      final d = prayersFor(DateTime(2026, 12, 12), manama);
      expect(d.available, isTrue);
      expect(d.official, isFalse);
      expect(prayerSourceLabel(manama), contains('أم القرى'));
      for (var i = 1; i < d.prayers.length; i++) {
        expect(d.prayers[i - 1].time.isBefore(d.prayers[i].time), isTrue);
      }
    });
  });
}
