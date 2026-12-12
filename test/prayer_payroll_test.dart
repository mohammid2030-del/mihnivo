import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/cities.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/prayer.dart';

void main() {
  test('أوقات الصلاة في الرياض 12 ديسمبر 2026 قريبة من المرجع', () {
    final riyadh = cities.first;
    final d = prayersFor(DateTime(2026, 12, 12), riyadh);
    int m(DateTime t) => t.hour * 60 + t.minute;
    // المرجع: الشروق 06:28، الظهر 11:47، العصر 14:46، المغرب 17:06
    expect((m(d.sunrise) - (6 * 60 + 28)).abs() <= 2, isTrue);
    expect((m(d.prayers[1].time) - (11 * 60 + 47)).abs() <= 2, isTrue);
    expect((m(d.prayers[2].time) - (14 * 60 + 46)).abs() <= 2, isTrue);
    expect((m(d.prayers[3].time) - (17 * 60 + 6)).abs() <= 2, isTrue);
    expect(d.prayers[4].time.difference(d.prayers[3].time), const Duration(minutes: 90));
  });

  test('أجر الساعة الإضافية حسب المادة 107', () {
    // مثال: أساسي 2400 وبدلات 1800 و8 ساعات ⇒ 17.50 + 5 = 22.50
    const c = SalaryConfig(basic: 2400, housing: 1800, gosiMode: 0);
    expect(c.overtimeHourly, closeTo(22.5, 0.001));
  });

  test('صافي الراتب مع التأمينات', () {
    const c = SalaryConfig(basic: 10000, housing: 2500, transport: 1000, gosiMode: 1);
    final s = payslip(c, const Duration(hours: 2));
    expect(c.gosi, closeTo(12500 * 0.0975, 0.001));
    expect(s.net, closeTo(13500 + 2 * c.overtimeHourly - 12500 * 0.0975, 0.001));
  });

  test('موعد الراتب القادم', () {
    expect(nextPayday(DateTime(2026, 12, 12), 27), DateTime(2026, 12, 27));
    expect(nextPayday(DateTime(2026, 12, 28), 27), DateTime(2027, 1, 27));
    expect(nextPayday(DateTime(2027, 2, 1), 31), DateTime(2027, 2, 28));
  });

  test('تنسيق المبالغ', () {
    expect(money(14334.37), '14,334.37');
    expect(money(950), '950.00');
  });
}
