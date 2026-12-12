import '../core/format.dart';
import '../data/models.dart';
import 'schedule.dart';

/// اقتراح إجازة: تأخذ [leaveDays] يوم عمل وتحصل على [restDays] يوم راحة متصلة.
class LeaveIdea {
  final DateTime leaveStart; // أول يوم إجازة
  final List<DateTime> leaveDates; // أيام العمل التي ستأخذها إجازة
  final DateTime blockStart;
  final DateTime blockEnd;
  const LeaveIdea(this.leaveStart, this.leaveDates, this.blockStart, this.blockEnd);

  int get leaveDays => leaveDates.length;
  int get restDays => daysBetween(blockStart, blockEnd) + 1;
}

/// يبحث عن أفضل 3 مواعيد إجازة خلال الأشهر القادمة حسب جدولك.
List<LeaveIdea> bestLeaveIdeas(
  WorkPattern p,
  DateTime from, {
  int horizonDays = 120,
  int maxLeave = 3,
  bool Function(DateTime day)? alreadyOff,
}) {
  bool off(DateTime d) => !kindOn(p, d).isWork || (alreadyOff?.call(d) ?? false);
  final start = dateOnly(from).add(const Duration(days: 1));
  final ideas = <LeaveIdea>[];

  for (var i = 0; i < horizonDays; i++) {
    final d = start.add(Duration(days: i));
    if (off(d)) continue;
    for (var k = 1; k <= maxLeave; k++) {
      // اجمع k أيام عمل متتالية (مع أيام الراحة بينها)
      final taken = <DateTime>[];
      var cur = d;
      while (taken.length < k) {
        if (!off(cur)) taken.add(cur);
        cur = cur.add(const Duration(days: 1));
        if (daysBetween(d, cur) > 20) break;
      }
      if (taken.length < k) continue;
      var blockStart = d;
      while (off(blockStart.subtract(const Duration(days: 1))) && daysBetween(blockStart, d) < 14) {
        blockStart = blockStart.subtract(const Duration(days: 1));
      }
      var blockEnd = taken.last;
      while (off(blockEnd.add(const Duration(days: 1))) && daysBetween(taken.last, blockEnd) < 14) {
        blockEnd = blockEnd.add(const Duration(days: 1));
      }
      if (blockStart.isBefore(start)) continue;
      ideas.add(LeaveIdea(d, taken, blockStart, blockEnd));
    }
  }

  ideas.sort((a, b) {
    final ea = a.restDays / a.leaveDays, eb = b.restDays / b.leaveDays;
    if (eb != ea) return eb.compareTo(ea);
    if (b.restDays != a.restDays) return b.restDays.compareTo(a.restDays);
    return a.leaveStart.compareTo(b.leaveStart);
  });

  final picked = <LeaveIdea>[];
  for (final idea in ideas) {
    final overlaps = picked.any((x) => !(idea.blockEnd.isBefore(x.blockStart) || idea.blockStart.isAfter(x.blockEnd)));
    if (!overlaps && idea.restDays >= idea.leaveDays + 2) picked.add(idea);
    if (picked.length == 3) break;
  }
  picked.sort((a, b) => a.leaveStart.compareTo(b.leaveStart));
  return picked;
}
