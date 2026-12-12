import '../core/format.dart';
import '../data/extra_models.dart';
import '../data/models.dart';
import 'assistant.dart' show leaveDayChecker;
import 'goals.dart';
import 'journal.dart';
import 'payroll.dart';
import 'schedule.dart';

/// إحصائيات رحلتك لفترة (شهر أو سنة). القاعدة: لا نخترع بيانات.
/// - تبدأ الفترة من أول تسجيل لك في التطبيق إن كان بعد بدايتها.
/// - أيام الراحة «المؤكدة» = أيام الراحة في جدولك فقط، وليست كل يوم بلا تسجيل.
/// - الأيام المجدولة بلا حضور ولا إجازة تُعرض كـ«بلا تسجيل» ولا تُحسب راحة ولا عملًا.
/// - الدخل المسجّل = ما أدخلته كمستلم فعليًا، والتقديري = المحسوب لأشهر لم تُدخل مستلمها.
class JourneyStats {
  final DateTime from; // بداية الاحتساب الفعلية
  final DateTime to; // نهاية الاحتساب (غير شاملة)
  final int workDays;
  final Duration hours;
  final Duration overtime;
  final int leaveDays;
  final int restDays;
  final int unrecordedDays;
  final double incomeRecorded;
  final double incomeEstimated;
  final int monthsRecorded;
  final int monthsEstimated;
  final int bestOnTimeStreak;
  final Duration longestShift;
  final DateTime? longestShiftDay;
  final int nights;
  final List<Goal> goalsAchieved;
  final List<JournalEntry> achievements;
  final int journalCount;
  final bool hasData;
  const JourneyStats({
    required this.from,
    required this.to,
    required this.workDays,
    required this.hours,
    required this.overtime,
    required this.leaveDays,
    required this.restDays,
    required this.unrecordedDays,
    required this.incomeRecorded,
    required this.incomeEstimated,
    required this.monthsRecorded,
    required this.monthsEstimated,
    required this.bestOnTimeStreak,
    required this.longestShift,
    required this.longestShiftDay,
    required this.nights,
    required this.goalsAchieved,
    required this.achievements,
    required this.journalCount,
    required this.hasData,
  });

  List<Goal> get promotions => goalsAchieved.where((g) => g.type == GoalType.promotion).toList();
}

JourneyStats journeyStats({
  required WorkPattern pattern,
  required List<AttendanceRecord> records,
  required DateTime periodStart,
  required DateTime periodEnd, // غير شاملة
  required DateTime now,
  LeavesState leaves = const LeavesState(),
  SalaryConfig? salary,
  Map<String, double> received = const {},
  List<Goal> goals = const [],
  List<JournalEntry> journal = const [],
}) {
  final today = dateOnly(now);
  DateTime? firstUse;
  for (final r in records) {
    if (firstUse == null || r.checkIn.isBefore(firstUse)) firstUse = r.checkIn;
  }
  final from = firstUse == null || dateOnly(firstUse).isBefore(periodStart) ? periodStart : dateOnly(firstUse);
  // لا نحتسب المستقبل
  final end = periodEnd.isAfter(today.add(const Duration(days: 1))) ? today.add(const Duration(days: 1)) : periodEnd;

  final inPeriod = records.where((r) => !r.checkIn.isBefore(from) && r.checkIn.isBefore(end)).toList()
    ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
  final attended = {for (final r in inPeriod) dateOnly(r.checkIn)};
  final isOff = leaveDayChecker(leaves);

  var hours = Duration.zero, longest = Duration.zero;
  DateTime? longestDay;
  var nights = 0;
  for (final r in inPeriod) {
    final w = r.workedUntil(r.checkOut ?? now);
    hours += w;
    if (w > longest) {
      longest = w;
      longestDay = dateOnly(r.checkIn);
    }
    final s = shiftForRecord(pattern, r, now: now);
    if (s != null && s.kind == ShiftKind.night) nights++;
  }

  var leaveDays = 0, rest = 0, unrecorded = 0;
  if (firstUse != null) {
    // الأيام المكتملة فقط (حتى أمس)، واليوم يُحسب إن سُجّل فيه حضور
    for (var d = from; d.isBefore(end); d = d.add(const Duration(days: 1))) {
      if (attended.contains(d)) continue;
      if (isOff(d)) {
        leaveDays++;
      } else if (instanceOn(pattern, d) == null) {
        if (d.isBefore(today)) rest++;
      } else if (d.isBefore(today)) {
        unrecorded++;
      }
    }
  }

  // أفضل سلسلة حضور في الموعد (±5 دقائق)
  var streak = 0, best = 0;
  for (final r in inPeriod) {
    final s = scheduledFor(pattern, r.checkIn);
    if (s == null) continue;
    if (r.checkIn.difference(s.start) <= const Duration(minutes: 5)) {
      streak++;
      if (streak > best) best = streak;
    } else {
      streak = 0;
    }
  }

  // الدخل: لكل شهر مكتمل ضمن الفترة
  var incRec = 0.0, incEst = 0.0;
  var mRec = 0, mEst = 0;
  if (firstUse != null) {
    for (var m = DateTime(from.year, from.month); m.isBefore(end); m = DateTime(m.year, m.month + 1)) {
      final key = '${m.year}-${two(m.month)}';
      final rec = received[key];
      if (rec != null) {
        incRec += rec;
        mRec++;
      } else if (salary != null && DateTime(m.year, m.month + 1).isBefore(today.add(const Duration(days: 1)))) {
        incEst += payslip(salary, overtimeIn(pattern, records, m, DateTime(m.year, m.month + 1))).net;
        mEst++;
      }
    }
  }

  bool inRange(DateTime d) => !d.isBefore(periodStart) && d.isBefore(end);
  final achieved = goals.where((g) => g.achievedAt != null && inRange(g.achievedAt!)).toList()
    ..sort((a, b) => a.achievedAt!.compareTo(b.achievedAt!));
  final jr = journal.where((e) => inRange(e.day)).toList();
  final ach = jr.where((e) => e.category == JournalCategory.achievement).toList()..sort((a, b) => b.day.compareTo(a.day));

  return JourneyStats(
    from: from,
    to: end,
    workDays: attended.length,
    hours: hours,
    overtime: firstUse == null ? Duration.zero : overtimeIn(pattern, records, from, end),
    leaveDays: leaveDays,
    restDays: rest,
    unrecordedDays: unrecorded,
    incomeRecorded: incRec,
    incomeEstimated: incEst,
    monthsRecorded: mRec,
    monthsEstimated: mEst,
    bestOnTimeStreak: best,
    longestShift: longest,
    longestShiftDay: longestDay,
    nights: nights,
    goalsAchieved: achieved,
    achievements: ach,
    journalCount: jr.length,
    hasData: inPeriod.isNotEmpty || achieved.isNotEmpty || jr.isNotEmpty,
  );
}
