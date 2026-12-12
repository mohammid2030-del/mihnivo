import 'dart:math' as math;

import '../core/format.dart';
import '../data/models.dart';
import 'life.dart';
import 'payroll.dart';
import 'schedule.dart';
import 'sleep_stats.dart';

/// مؤشر التوازن بين العمل والحياة (من 100). أداة توعوية مبنية على بياناتك المسجلة فقط،
/// وليس تشخيصًا طبيًا أو تقييمًا رسميًا.

class BalanceComponent {
  final String id;
  final String label;
  final String value; // القيمة المقروءة
  final double points;
  final double max;
  final String rule; // طريقة الاحتساب
  const BalanceComponent(this.id, this.label, this.value, this.points, this.max, this.rule);
  double get ratio => max == 0 ? 0 : points / max;
}

class BalanceReport {
  final int score;
  final List<BalanceComponent> components;
  final List<String> excluded; // مكونات لم تُحسب لعدم توفر بيانات
  final Duration weeklyAvg;
  final Duration overtime;
  final int maxStreak;
  final int shortRest;
  final int nights;
  final int restDays;
  final bool hoursFromSchedule; // لا يوجد حضور مسجل فاستُخدم الجدول
  const BalanceReport(this.score, this.components, this.excluded, this.weeklyAvg, this.overtime, this.maxStreak, this.shortRest,
      this.nights, this.restDays, this.hoursFromSchedule);

  String get band => score >= 80 ? 'متوازن' : (score >= 60 ? 'مقبول' : (score >= 40 ? 'يحتاج انتباهًا' : 'مرهق'));
}

/// نقاط خطية: كاملة عند [good] أو أفضل، وصفر عند [bad] أو أسوأ.
double linear(double v, double good, double bad, double max) {
  if (good < bad) {
    if (v <= good) return max;
    if (v >= bad) return 0;
    return max * (bad - v) / (bad - good);
  }
  if (v >= good) return max;
  if (v <= bad) return 0;
  return max * (v - bad) / (good - bad);
}

bool isNightShift(ShiftInstance s) =>
    s.kind == ShiftKind.night || (s.end.day != s.start.day && s.end.difference(dateOnly(s.end)) >= const Duration(hours: 3));

/// أطول سلسلة أيام عمل متتالية بين تاريخين، مع استثناء أيام الإجازة.
int maxWorkStreak(WorkPattern p, DateTime from, DateTime to, {bool Function(DateTime)? isOff}) {
  var best = 0, cur = 0;
  for (var d = dateOnly(from); d.isBefore(to); d = d.add(const Duration(days: 1))) {
    final work = instanceOn(p, d) != null && !(isOff?.call(d) ?? false);
    cur = work ? cur + 1 : 0;
    best = math.max(best, cur);
  }
  return best;
}

/// سلسلة أيام العمل المتتالية التي تشمل [day] (للخلف وللأمام).
int streakAround(WorkPattern p, DateTime day, {bool Function(DateTime)? isOff}) {
  bool work(DateTime d) => instanceOn(p, d) != null && !(isOff?.call(d) ?? false);
  final d0 = dateOnly(day);
  if (!work(d0)) return 0;
  var n = 1;
  for (var d = d0.subtract(const Duration(days: 1)); work(d) && n < 60; d = d.subtract(const Duration(days: 1))) {
    n++;
  }
  for (var d = d0.add(const Duration(days: 1)); work(d) && n < 60; d = d.add(const Duration(days: 1))) {
    n++;
  }
  return n;
}

BalanceReport balanceReport({
  required WorkPattern pattern,
  required List<AttendanceRecord> records,
  required List<SleepRecord> sleep,
  required DateTime now,
  Duration sleepTarget = const Duration(hours: 7),
  int minGapHours = 11,
  bool Function(DateTime day)? isOff,
}) {
  final today = dateOnly(now);
  final from = today.subtract(const Duration(days: 28));
  final comps = <BalanceComponent>[];
  final excluded = <String>[];

  // 1) ساعات العمل الأسبوعية
  var worked = Duration.zero;
  var anyRecord = false;
  for (final r in records) {
    if (r.checkIn.isBefore(from) || !r.checkIn.isBefore(today)) continue;
    anyRecord = true;
    worked += r.workedUntil(r.checkOut ?? now);
  }
  final fromSchedule = !anyRecord;
  if (fromSchedule) worked = scheduledBetween(pattern, from, today);
  final weekly = worked ~/ 4;
  final wh = weekly.inMinutes / 60;
  comps.add(BalanceComponent('hours', 'ساعات العمل الأسبوعية', '${wh.toStringAsFixed(1)} ساعة${fromSchedule ? ' (من الجدول)' : ''}',
      linear(wh, 40, 60, 25), 25, 'كاملة حتى 40 ساعة أسبوعيًا، وتنخفض تدريجيًا حتى 60 ساعة.'));

  // 2) العمل الإضافي
  final ot = anyRecord ? overtimeIn(pattern, records, from, today) : Duration.zero;
  final oth = ot.inMinutes / 60;
  comps.add(BalanceComponent('overtime', 'العمل الإضافي (آخر 4 أسابيع)', '${oth.toStringAsFixed(1)} ساعة', linear(oth, 0, 40, 15), 15,
      'كاملة بدون عمل إضافي، وتصل للصفر عند 40 ساعة خلال 4 أسابيع.'));

  // 3) أيام العمل المتواصلة (الماضي 4 أسابيع والقادم أسبوعين)
  final streak = maxWorkStreak(pattern, from, today.add(const Duration(days: 14)), isOff: isOff);
  comps.add(BalanceComponent('streak', 'أطول أيام عمل متواصلة', '$streak ${streak <= 10 && streak > 2 ? 'أيام' : 'يوم'}',
      linear(streak.toDouble(), 5, 10, 15), 15, 'كاملة حتى 5 أيام متتالية، وتصل للصفر عند 10 أيام.'));

  // 4) فترات الراحة القصيرة بين المناوبات
  final shifts = shiftsBetween(pattern, from, today.add(const Duration(days: 14)))..sort((a, b) => a.start.compareTo(b.start));
  var shortRest = 0;
  for (var i = 1; i < shifts.length; i++) {
    if (isOff?.call(shifts[i].day) ?? false) continue;
    if (shifts[i].start.difference(shifts[i - 1].end) < Duration(hours: minGapHours)) shortRest++;
  }
  comps.add(BalanceComponent('gaps', 'راحة أقل من $minGapHours ساعة بين مناوبتين', '$shortRest مرة',
      math.max(0, 15 - 5.0 * shortRest), 15, 'تُخصم 5 نقاط عن كل مرة خلال الأسابيع الأربعة الماضية والأسبوعين القادمين.'));

  // 5) المناوبات الليلية
  final nights = shiftsBetween(pattern, from, today).where((s) => isNightShift(s) && !(isOff?.call(s.day) ?? false)).length;
  comps.add(BalanceComponent('nights', 'المناوبات الليلية (آخر 4 أسابيع)', '$nights', linear(nights.toDouble(), 4, 12, 10), 10,
      'كاملة حتى 4 مناوبات ليلية، وتصل للصفر عند 12.'));

  // 6) النوم: يُحسب فقط إذا سجّلت 3 ليالٍ على الأقل في آخر 7 أيام
  final st = sleepStats(sleep, now, sleepTarget);
  if (st.loggedDays >= 3) {
    final sh = st.average.inMinutes / 60;
    final target = sleepTarget.inMinutes / 60;
    comps.add(BalanceComponent('sleep', 'متوسط النوم المسجّل', '${sh.toStringAsFixed(1)} ساعة (${st.loggedDays} ليالٍ)',
        linear(sh, target, target - 2, 20), 20, 'كاملة عند هدف نومك (${target.toStringAsFixed(1)} ساعة)، وتصل للصفر عند نقصه بساعتين.'));
  } else {
    excluded.add('النوم: سجّل 3 ليالٍ على الأقل خلال أسبوع ليدخل في المؤشر.');
  }

  var restDays = 0;
  for (var d = from; d.isBefore(today); d = d.add(const Duration(days: 1))) {
    if (instanceOn(pattern, d) == null || (isOff?.call(d) ?? false)) restDays++;
  }

  final pts = comps.fold<double>(0, (a, c) => a + c.points);
  final max = comps.fold<double>(0, (a, c) => a + c.max);
  return BalanceReport((pts / max * 100).round(), comps, excluded, weekly, ot, streak, shortRest, nights, restDays, fromSchedule);
}
