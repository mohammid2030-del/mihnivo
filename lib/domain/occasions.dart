import 'package:hijri/hijri_calendar.dart';

import '../core/format.dart';

/// المناسبات في التقويم: الإجازات الرسمية في نظام العمل، والمناسبات الإسلامية (حسب تقويم أم القرى)،
/// والأيام الوطنية والدولية. التواريخ الهجرية تقديرية حتى الإعلان الرسمي برؤية الهلال.

enum OccasionKind {
  holiday('إجازة رسمية', 0xFF14A06F),
  islamic('مناسبة إسلامية', 0xFF8B7CF6),
  national('مناسبة وطنية', 0xFF2BB673),
  international('يوم عالمي', 0xFF5AB0FF),
  deposit('موعد إيداع', 0xFFE3B341);

  final String label;
  final int color;
  const OccasionKind(this.label, this.color);
}

class Occasion {
  final DateTime start;
  final int days; // مدة المناسبة (للإجازات وشهر رمضان)
  final String title;
  final OccasionKind kind;
  final bool hijri; // تاريخها هجري فيُعدّ تقديريًا
  final String? note;
  const Occasion(this.start, this.title, this.kind, {this.days = 1, this.hijri = false, this.note});

  DateTime get end => start.add(Duration(days: days - 1));
  bool covers(DateTime d) {
    final x = dateOnly(d);
    return !x.isBefore(start) && !x.isAfter(end);
  }

  bool get isHoliday => kind == OccasionKind.holiday;
}

/// تحويل تاريخ هجري (أم القرى) إلى ميلادي. يعيد null خارج نطاق الجدول.
DateTime? fromHijri(int y, int m, int d) {
  try {
    final g = HijriCalendar().hijriToGregorian(y, m, d);
    return DateTime(g.year, g.month, g.day);
  } catch (_) {
    return null;
  }
}

int hijriYearOf(DateTime d) => HijriCalendar.fromDate(d).hYear;

/// عدد أيام الشهر الهجري حسب أم القرى.
int hijriMonthLength(int y, int m) {
  final a = fromHijri(y, m, 1);
  final b = m == 12 ? fromHijri(y + 1, 1, 1) : fromHijri(y, m + 1, 1);
  if (a == null || b == null) return 30;
  return b.difference(a).inDays;
}

List<Occasion> _hijriOccasions(int y, String cc) {
  final ae = cc == 'AE';
  final qa = cc == 'QA';
  final bh = cc == 'BH';
  final out = <Occasion>[];
  void add(int m, int d, String t, OccasionKind k, {int days = 1, String? note}) {
    final g = fromHijri(y, m, d);
    if (g != null) out.add(Occasion(g, t, k, days: days, hijri: true, note: note));
  }

  add(1, 1, 'رأس السنة الهجرية $y', ae || bh ? OccasionKind.holiday : OccasionKind.islamic,
      note: ae || bh ? 'إجازة رسمية يوم واحد.' : null);
  if (bh) {
    add(1, 9, 'عاشوراء', OccasionKind.holiday, days: 2, note: 'إجازة رسمية يومان: 9 و10 محرم.');
  } else {
    add(1, 10, 'يوم عاشوراء', OccasionKind.islamic);
  }
  if (bh) add(3, 12, 'المولد النبوي الشريف', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.');
  if (ae) add(3, 12, 'المولد النبوي الشريف', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.');
  add(9, 1, 'شهر رمضان', OccasionKind.islamic,
      days: hijriMonthLength(y, 9),
      note: ae
          ? 'تُخفّض ساعات العمل في القطاع الخاص ساعتين يوميًا.'
          : qa
              ? 'ساعات العمل 6 يوميًا و36 أسبوعيًا (المادة 73 من قانون العمل القطري).'
              : bh
              ? 'ساعات العمل للمسلمين 6 يوميًا و36 أسبوعيًا (المادة 51).'
              : 'تُخفّض ساعات العمل الفعلية للمسلمين إلى 6 ساعات يوميًا أو 36 ساعة أسبوعيًا.');
  add(9, 21, 'العشر الأواخر من رمضان', OccasionKind.islamic);
  // إجازة الفطر: 4 أيام من اليوم التالي للتاسع والعشرين من رمضان
  final r29 = fromHijri(y, 9, 29);
  final s3 = fromHijri(y, 10, 3);
  if (ae && r29 != null && s3 != null) {
    // الإمارات: من 29 رمضان إلى 3 شوال، ويُضاف 30 رمضان إن اكتمل الشهر
    out.add(Occasion(r29, 'إجازة عيد الفطر', OccasionKind.holiday,
        days: s3.difference(r29).inDays + 1,
        hijri: true,
        note: 'من 29 رمضان إلى 3 شوال، ويُضاف 30 رمضان إن اكتمل الشهر. الموعد النهائي يعلنه الإعلان الرسمي.'));
  } else if (qa) {
    add(10, 1, 'إجازة عيد الفطر', OccasionKind.holiday,
        days: 3, note: 'ثلاثة أيام على الأقل بأجر كامل (المادة 78)، وقد تُمدَّد بإعلان رسمي.');
  } else if (bh) {
    add(10, 1, 'إجازة عيد الفطر', OccasionKind.holiday,
        days: 3, note: '1 إلى 3 شوال بأجر كامل. إن وافق يوم منها الجمعة أو عطلة أخرى يُعوَّض العامل بيوم آخر.');
  } else if (r29 != null) {
    out.add(Occasion(r29.add(const Duration(days: 1)), 'إجازة عيد الفطر', OccasionKind.holiday,
        days: 4, hijri: true, note: 'تبدأ من اليوم التالي للتاسع والعشرين من رمضان حسب نظام العمل، والموعد النهائي يعلنه الإعلان الرسمي.'));
  }
  add(12, 1, 'العشر الأوائل من ذي الحجة', OccasionKind.islamic);
  add(12, 8, 'يوم التروية', OccasionKind.islamic);
  if (qa || bh) {
    add(12, 9, 'يوم عرفة', OccasionKind.islamic);
    add(12, 10, 'إجازة عيد الأضحى', OccasionKind.holiday,
        days: 3,
        note: qa
            ? 'ثلاثة أيام على الأقل بأجر كامل (المادة 78)، وقد تُمدَّد بإعلان رسمي.'
            : '10 إلى 12 ذو الحجة بأجر كامل. إن وافق يوم منها الجمعة أو عطلة أخرى يُعوَّض العامل بيوم آخر.');
  } else {
    add(12, 9, 'إجازة عيد الأضحى (من يوم عرفة)', OccasionKind.holiday,
        days: 4, note: 'تبدأ من يوم الوقوف بعرفة حسب نظام العمل، والموعد النهائي يعلنه الإعلان الرسمي.');
  }
  return out;
}

List<Occasion> _gregorianOccasions(int y, String cc) => [
      if (cc == 'AE') ...[
        Occasion(DateTime(y, 1, 1), 'رأس السنة الميلادية', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.'),
        Occasion(DateTime(y, 12, 2), 'عيد الاتحاد (اليوم الوطني)', OccasionKind.holiday, days: 2, note: 'إجازة رسمية يومان: 2 و3 ديسمبر.'),
        Occasion(DateTime(y, 3, 15), 'يوم الطفل الإماراتي', OccasionKind.national),
        Occasion(DateTime(y, 8, 28), 'يوم المرأة الإماراتية', OccasionKind.national),
        Occasion(DateTime(y, 11, 3), 'يوم العلم الإماراتي', OccasionKind.national),
        Occasion(DateTime(y, 11, 30), 'يوم الشهيد', OccasionKind.national),
      ] else if (cc == 'BH') ...[
        Occasion(DateTime(y, 1, 1), 'رأس السنة الميلادية', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.'),
        Occasion(DateTime(y, 5, 1), 'يوم العمال', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.'),
        Occasion(DateTime(y, 12, 16), 'العيد الوطني وعيد الجلوس', OccasionKind.holiday, days: 2, note: 'إجازة رسمية يومان: 16 و17 ديسمبر.'),
      ] else if (cc == 'QA') ...[
        Occasion(DateTime(y, 12, 18), 'اليوم الوطني لدولة قطر', OccasionKind.holiday, note: 'إجازة رسمية بأجر كامل (المادة 78).'),
        Occasion(_nthWeekday(y, 2, DateTime.tuesday, 2), 'اليوم الرياضي للدولة', OccasionKind.holiday,
            note: 'الثلاثاء الثاني من فبراير، إجازة رسمية تعلنها الجهات المختصة كل عام.'),
      ] else ...[
        Occasion(DateTime(y, 2, 22), 'يوم التأسيس', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.'),
        Occasion(DateTime(y, 9, 23), 'اليوم الوطني السعودي', OccasionKind.holiday, note: 'إجازة رسمية يوم واحد.'),
        Occasion(DateTime(y, 3, 11), 'يوم العلم السعودي', OccasionKind.national),
      ],
      Occasion(DateTime(y, 3, 8), 'اليوم العالمي للمرأة', OccasionKind.international),
      Occasion(DateTime(y, 3, 21), 'يوم الأم', OccasionKind.international, note: 'يُحتفل به في 21 مارس في معظم الدول العربية.'),
      Occasion(DateTime(y, 4, 7), 'يوم الصحة العالمي', OccasionKind.international),
      Occasion(DateTime(y, 4, 23), 'اليوم العالمي للكتاب', OccasionKind.international),
      Occasion(DateTime(y, 4, 28), 'اليوم العالمي للسلامة والصحة في العمل', OccasionKind.international),
      if (cc != 'BH') Occasion(DateTime(y, 5, 1), 'يوم العمال العالمي', OccasionKind.international),
      Occasion(DateTime(y, 6, 5), 'يوم البيئة العالمي', OccasionKind.international),
      Occasion(DateTime(y, 8, 12), 'اليوم الدولي للشباب', OccasionKind.international),
      Occasion(DateTime(y, 10, 5), 'اليوم العالمي للمعلم', OccasionKind.international),
      Occasion(DateTime(y, 10, 10), 'اليوم العالمي للصحة النفسية', OccasionKind.international),
      Occasion(DateTime(y, 10, 16), 'يوم الأغذية العالمي', OccasionKind.international),
      Occasion(DateTime(y, 12, 3), 'اليوم الدولي للأشخاص ذوي الإعاقة', OccasionKind.international),
      Occasion(DateTime(y, 12, 5), 'اليوم الدولي للمتطوعين', OccasionKind.international),
      Occasion(DateTime(y, 12, 10), 'اليوم العالمي لحقوق الإنسان', OccasionKind.international),
      Occasion(DateTime(y, 12, 18), 'اليوم العالمي للغة العربية', OccasionKind.international),
    ];

DateTime _nthWeekday(int y, int m, int weekday, int n) {
  var d = DateTime(y, m, 1);
  while (d.weekday != weekday) {
    d = d.add(const Duration(days: 1));
  }
  return d.add(Duration(days: 7 * (n - 1)));
}

/// كل المناسبات التي تتقاطع مع الفترة [from, to).
List<Occasion> occasionsBetween(DateTime from, DateTime to,
    {Set<OccasionKind> kinds = const {...OccasionKind.values}, String country = 'SA'}) {
  final out = <Occasion>[];
  for (var y = from.year; y <= to.year; y++) {
    out.addAll(_gregorianOccasions(y, country));
  }
  final hy1 = hijriYearOf(from) - 1, hy2 = hijriYearOf(to);
  for (var y = hy1; y <= hy2; y++) {
    out.addAll(_hijriOccasions(y, country));
  }
  final f = dateOnly(from), t = dateOnly(to);
  return out.where((o) => kinds.contains(o.kind) && !o.end.isBefore(f) && o.start.isBefore(t)).toList()
    ..sort((a, b) => a.start.compareTo(b.start) != 0 ? a.start.compareTo(b.start) : a.kind.index.compareTo(b.kind.index));
}

/// مناسبات يوم معيّن (بدون فترة رمضان الممتدة إلا في يومه الأول، حتى لا تزدحم الأيام).
List<Occasion> occasionsOn(List<Occasion> all, DateTime day) =>
    all.where((o) => o.covers(day) && (o.days == 1 || o.isHoliday || dateOnly(day) == o.start)).toList();

bool isOfficialHoliday(List<Occasion> all, DateTime day) => all.any((o) => o.isHoliday && o.covers(day));

bool inRamadan(List<Occasion> all, DateTime day) => all.any((o) => o.title == 'شهر رمضان' && o.covers(day));

String hijriLabel(DateTime d) {
  final h = HijriCalendar.fromDate(d);
  const months = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'];
  return '${h.hDay} ${months[h.hMonth - 1]} ${h.hYear}هـ';
}
