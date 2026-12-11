import '../core/format.dart';
import '../data/models.dart';

/// نوع المناوبة في يوم معين حسب النمط.
ShiftKind kindOn(WorkPattern p, DateTime day) {
  if (p.type == PatternType.fixed) {
    return p.workdays.contains(day.weekday) ? ShiftKind.work : ShiftKind.off;
  }
  if (p.cycle.isEmpty) return ShiftKind.off;
  final diff = daysBetween(p.anchor, day);
  final idx = ((diff % p.cycle.length) + p.cycle.length) % p.cycle.length;
  return p.cycle[idx];
}

/// المناوبة التي تبدأ في هذا اليوم (قد تنتهي في اليوم التالي).
ShiftInstance? instanceOn(WorkPattern p, DateTime day) {
  final d = dateOnly(day);
  final kind = kindOn(p, d);
  if (!kind.isWork) return null;
  final t = p.times[kind];
  if (t == null) return null;
  final start = d.add(Duration(minutes: t.start));
  final end = start.add(Duration(minutes: t.lengthMinutes));
  return ShiftInstance(d, start, end, kind);
}

/// المناوبة الجارية الآن (تشمل مناوبة الأمس الليلية الممتدة لليوم).
ShiftInstance? currentShift(WorkPattern p, DateTime now) {
  final today = dateOnly(now);
  for (final d in [today.subtract(const Duration(days: 1)), today]) {
    final s = instanceOn(p, d);
    if (s != null && !now.isBefore(s.start) && now.isBefore(s.end)) return s;
  }
  return null;
}

/// أول مناوبة تبدأ بعد الآن خلال 30 يومًا.
ShiftInstance? nextShift(WorkPattern p, DateTime now) {
  final today = dateOnly(now);
  for (var i = 0; i < 30; i++) {
    final s = instanceOn(p, today.add(Duration(days: i)));
    if (s != null && s.start.isAfter(now)) return s;
  }
  return null;
}

/// أول يوم راحة قادم.
DateTime? nextOffDay(WorkPattern p, DateTime now) {
  final today = dateOnly(now);
  for (var i = 1; i < 30; i++) {
    final d = today.add(Duration(days: i));
    if (!kindOn(p, d).isWork) return d;
  }
  return null;
}

/// المناوبة المجدولة الأقرب لوقت حضور معين (لحساب التأخير).
ShiftInstance? scheduledFor(WorkPattern p, DateTime checkIn) {
  ShiftInstance? best;
  Duration? bestGap;
  final d = dateOnly(checkIn);
  for (final day in [d.subtract(const Duration(days: 1)), d, d.add(const Duration(days: 1))]) {
    final s = instanceOn(p, day);
    if (s == null) continue;
    final gap = checkIn.difference(s.start).abs();
    if (gap <= const Duration(hours: 6) && (bestGap == null || gap < bestGap)) {
      best = s;
      bestGap = gap;
    }
  }
  return best;
}

/// إجمالي الساعات المجدولة بين تاريخين (شامل البداية، غير شامل النهاية).
Duration scheduledBetween(WorkPattern p, DateTime from, DateTime to) {
  var total = Duration.zero;
  for (var d = dateOnly(from); d.isBefore(to); d = d.add(const Duration(days: 1))) {
    final s = instanceOn(p, d);
    if (s != null) total += s.length;
  }
  return total;
}

/// بداية الأسبوع (الأحد).
DateTime weekStart(DateTime now) {
  final d = dateOnly(now);
  return d.subtract(Duration(days: d.weekday % 7));
}
