import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/domain/deposits.dart';
import 'package:mihnivo/domain/occasions.dart';

void main() {
  final citizen = saudiPrograms.firstWhere((p) => p.id == 'citizen');
  final social = saudiPrograms.firstWhere((p) => p.id == 'social');
  final pension = saudiPrograms.firstWhere((p) => p.id == 'pension');

  group('تعديل عطلة نهاية الأسبوع', () {
    test('حساب المواطن: السبت يُؤخَّر للأحد، والجمعة تُقدَّم للخميس', () {
      expect(depositInMonth(citizen, 2026, 10), DateTime(2026, 10, 11)); // 10 أكتوبر 2026 سبت
      expect(depositInMonth(citizen, 2026, 1), DateTime(2026, 1, 11)); // 10 يناير 2026 سبت
      expect(depositInMonth(citizen, 2026, 7), DateTime(2026, 7, 9)); // 10 يوليو 2026 جمعة
      expect(depositInMonth(citizen, 2026, 11), DateTime(2026, 11, 10)); // ثلاثاء
    });

    test('المعاشات: تُقدَّم لآخر يوم عمل قبل العطلة', () {
      expect(depositInMonth(pension, 2026, 8), DateTime(2026, 7, 30)); // 1 أغسطس 2026 سبت
      expect(depositInMonth(pension, 2027, 1), DateTime(2026, 12, 31)); // 1 يناير 2027 جمعة
      expect(depositInMonth(pension, 2027, 5), DateTime(2027, 4, 29)); // 1 مايو 2027 سبت
    });

    test('الضمان: السبت يُؤخَّر للأحد', () {
      expect(depositInMonth(social, 2026, 8), DateTime(2026, 8, 2));
    });
  });

  group('الإيداع القادم', () {
    test('يلتقط الإيداع المقدَّم إلى الشهر الحالي', () {
      expect(nextDeposit(pension, DateTime(2026, 12, 13)), DateTime(2026, 12, 31));
      expect(nextDeposit(citizen, DateTime(2026, 12, 13)), DateTime(2027, 1, 10)); // 10 يناير 2027 أحد
      expect(nextDeposit(citizen, DateTime(2026, 12, 10, 18)), DateTime(2026, 12, 10)); // اليوم نفسه
    });

    test('يوم 31 في شهر أقصر يصبح آخر الشهر', () {
      const c = DepositProgram('x', 'بدل', 31, WeekendShift.before, builtIn: false);
      expect(depositInMonth(c, 2027, 2), DateTime(2027, 2, 28)); // 28 فبراير 2027 أحد
    });
  });

  group('التقويم والإعدادات', () {
    test('المناسبات للبرامج المفعّلة فقط وفي الفترة', () {
      final prefs = const DepositsPrefs(enabled: {'citizen'});
      final occ = depositOccasions(prefs.active('SA'), DateTime(2026, 12, 1), DateTime(2027, 2, 1));
      expect(occ.map((o) => o.start), [DateTime(2026, 12, 10), DateTime(2027, 1, 10)]);
      expect(occ.every((o) => o.kind == OccasionKind.deposit), isTrue);
      expect(prefs.active('AE'), isEmpty); // برامج السعودية لا تظهر في دولة أخرى
    });

    test('حفظ واسترجاع الإيداعات المخصصة', () {
      var p = const DepositsPrefs().toggle('social').addCustom(const DepositProgram('c1', 'إيجار', 5, WeekendShift.nearest, builtIn: false));
      final back = DepositsPrefs.fromJson(p.toJson());
      expect(back.enabled, {'social'});
      expect(back.custom.single.name, 'إيجار');
      expect(back.custom.single.shift, WeekendShift.nearest);
      p = back.removeCustom('c1').toggle('social');
      expect(p.active('SA'), isEmpty);
    });
  });

  group('باقي الدول', () {
    test('الإمارات: جدول معاشات 2026 المعلن، ولا تخمين لما بعده', () {
      final ae = programsFor('AE').single;
      expect(nextDeposit(ae, DateTime(2026, 12, 13)), DateTime(2026, 12, 25));
      expect(nextDeposit(ae, DateTime(2026, 3, 1)), DateTime(2026, 3, 19)); // قُدّم قبل عيد الفطر
      expect(nextDeposit(ae, DateTime(2026, 12, 26)), isNull); // جدول 2027 لم يُعلن
    });

    test('البحرين: علاوة الغلاء يوم 15 دون تعديل', () {
      final bh = programsFor('BH').single;
      expect(depositInMonth(bh, 2027, 1), DateTime(2027, 1, 15)); // جمعة: «ابتداءً من 15»
    });

    test('قطر: لا برامج بمواعيد تقديرية', () {
      expect(programsFor('QA'), isEmpty);
    });

    test('إيداع مخصص في الإمارات يتبع عطلة السبت والأحد', () {
      const before = DepositProgram('c', 'بدل', 2, WeekendShift.before, builtIn: false, country: 'AE');
      const nearest = DepositProgram('c', 'بدل', 3, WeekendShift.nearest, builtIn: false, country: 'AE');
      expect(depositInMonth(before, 2027, 1), DateTime(2027, 1, 1)); // 2 يناير 2027 سبت → الجمعة
      expect(depositInMonth(nearest, 2027, 1), DateTime(2027, 1, 4)); // 3 يناير أحد → الاثنين
      final back = DepositProgram.fromJson(nearest.toJson());
      expect(back.country, 'AE');
    });

    test('البرامج المفعّلة تتبع دولة العمل', () {
      const p = DepositsPrefs(enabled: {'citizen', 'bh_cola'});
      expect(p.active('SA').map((e) => e.id), ['citizen']);
      expect(p.active('BH').map((e) => e.id), ['bh_cola']);
    });
  });
}
