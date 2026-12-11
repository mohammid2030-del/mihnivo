import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/schedule.dart';

void main() {
  final p = WorkPattern.rotating8h(DateTime(2026, 12, 11)); // 11 ديسمبر = أول صباحي

  test('دورة المناوبات تتكرر كل 8 أيام', () {
    expect(kindOn(p, DateTime(2026, 12, 11)), ShiftKind.morning);
    expect(kindOn(p, DateTime(2026, 12, 13)), ShiftKind.evening);
    expect(kindOn(p, DateTime(2026, 12, 15)), ShiftKind.night);
    expect(kindOn(p, DateTime(2026, 12, 17)), ShiftKind.off);
    expect(kindOn(p, DateTime(2026, 12, 19)), ShiftKind.morning);
    expect(kindOn(p, DateTime(2026, 12, 3)), ShiftKind.morning); // قبل تاريخ البداية
  });

  test('المناوبة الليلية تتجاوز منتصف الليل', () {
    final s = instanceOn(p, DateTime(2026, 12, 15))!;
    expect(s.start, DateTime(2026, 12, 15, 23));
    expect(s.end, DateTime(2026, 12, 16, 7));
    // الساعة 2 فجرًا يوم 16 ما زالت ضمن مناوبة ليلة 15
    expect(currentShift(p, DateTime(2026, 12, 16, 2))?.start, s.start);
  });

  test('المناوبة القادمة', () {
    final n = nextShift(p, DateTime(2026, 12, 12, 16))!;
    expect(n.kind, ShiftKind.evening);
    expect(n.start, DateTime(2026, 12, 13, 15));
  });

  test('الدوام الثابت من الأحد إلى الخميس', () {
    final f = WorkPattern.fixedDefault();
    expect(kindOn(f, DateTime(2026, 12, 13)), ShiftKind.work); // أحد
    expect(kindOn(f, DateTime(2026, 12, 18)), ShiftKind.off); // جمعة
  });
}
