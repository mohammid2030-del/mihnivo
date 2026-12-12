import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/domain/occasions.dart';

void main() {
  // تواريخ مرجعية لعام 1447هـ حسب تقويم أم القرى والإعلانات الرسمية
  test('التحويل الهجري يطابق أم القرى', () {
    expect(fromHijri(1447, 9, 1), DateTime(2026, 2, 18)); // غرة رمضان
    expect(fromHijri(1447, 10, 1), DateTime(2026, 3, 20)); // غرة شوال
    expect(fromHijri(1447, 12, 9), DateTime(2026, 5, 26)); // يوم عرفة
    expect(fromHijri(1447, 1, 1), DateTime(2025, 6, 26)); // رأس السنة
  });

  test('إجازة عيد الفطر تبدأ اليوم التالي للتاسع والعشرين من رمضان ومدتها 4 أيام', () {
    final o = occasionsBetween(DateTime(2026, 3, 1), DateTime(2026, 4, 1)).firstWhere((o) => o.title == 'إجازة عيد الفطر');
    expect(o.start, DateTime(2026, 3, 19));
    expect(o.days, 4);
    expect(o.end, DateTime(2026, 3, 22));
    expect(o.isHoliday, isTrue);
    expect(o.hijri, isTrue);
  });

  test('إجازة عيد الأضحى من يوم عرفة 4 أيام', () {
    final all = occasionsBetween(DateTime(2026, 5, 1), DateTime(2026, 6, 10));
    final o = all.firstWhere((o) => o.title.startsWith('إجازة عيد الأضحى'));
    expect(o.start, DateTime(2026, 5, 26));
    expect(o.end, DateTime(2026, 5, 29));
    expect(isOfficialHoliday(all, DateTime(2026, 5, 28)), isTrue);
    expect(isOfficialHoliday(all, DateTime(2026, 5, 30)), isFalse);
  });

  test('رمضان فترة كاملة، ويظهر عنوانه في يومه الأول فقط', () {
    final all = occasionsBetween(DateTime(2026, 2, 1), DateTime(2026, 4, 1));
    final r = all.firstWhere((o) => o.title == 'شهر رمضان');
    expect(r.start, DateTime(2026, 2, 18));
    expect(r.days, 30);
    expect(inRamadan(all, DateTime(2026, 3, 5)), isTrue);
    expect(occasionsOn(all, DateTime(2026, 3, 5)).any((o) => o.title == 'شهر رمضان'), isFalse);
    expect(occasionsOn(all, DateTime(2026, 2, 18)).any((o) => o.title == 'شهر رمضان'), isTrue);
  });

  test('المناسبات الوطنية والدولية والتصفية', () {
    final all = occasionsBetween(DateTime(2026, 1, 1), DateTime(2027, 1, 1));
    expect(occasionsOn(all, DateTime(2026, 9, 23)).single.title, 'اليوم الوطني السعودي');
    expect(occasionsOn(all, DateTime(2026, 2, 22)).single.isHoliday, isTrue);
    expect(occasionsOn(all, DateTime(2026, 12, 10)).single.title, 'اليوم العالمي لحقوق الإنسان');
    expect(occasionsOn(all, DateTime(2026, 3, 21)).any((o) => o.title == 'يوم الأم'), isTrue);
    final noIntl = occasionsBetween(DateTime(2026, 1, 1), DateTime(2027, 1, 1), kinds: {OccasionKind.holiday});
    expect(noIntl.every((o) => o.isHoliday), isTrue);
    expect(noIntl.length, 4); // التأسيس، الفطر، الأضحى، الوطني
  });

  test('صياغة التاريخ الهجري', () {
    expect(hijriLabel(DateTime(2026, 2, 18)), '1 رمضان 1447هـ');
  });
}
