import '../data/models.dart';
import 'payroll.dart';

/// حالة الدوام المباشر محسوبة من سجل الحضور المفتوح.
/// تعمل حتى لو سجّل الموظف حضوره خارج الجدول أو في يوم راحة.
class LiveState {
  final AttendanceRecord record;
  final ShiftInstance? shift; // المناوبة المجدولة المرتبطة (إن وُجدت)
  final DateTime expectedEnd; // نهاية الدوام المتوقعة
  final Duration expectedLength; // طول الدوام المتوقع (بدون استراحات)
  final Duration worked; // ساعات العمل الفعلية حتى الآن
  final Duration breaks; // وقت الاستراحات حتى الآن
  final Duration overtime; // ما زاد عن الطول المتوقع
  final double? income; // الدخل التقديري حتى الآن (إن أُدخل الراتب)
  final bool unscheduled; // حضور في يوم راحة أو بدون مناوبة
  final Duration remaining; // حتى النهاية المتوقعة (تتأخر بمقدار الاستراحات)

  const LiveState({
    required this.record,
    required this.shift,
    required this.expectedEnd,
    required this.expectedLength,
    required this.worked,
    required this.breaks,
    required this.overtime,
    required this.income,
    required this.unscheduled,
    required this.remaining,
  });

  Duration remainingAt(DateTime now) => remaining;

  double get progress =>
      expectedLength.inSeconds == 0 ? 0 : (1 - remaining.inSeconds / expectedLength.inSeconds).clamp(0.0, 1.0).toDouble();
  bool get finished => remaining == Duration.zero;

  /// نسي تسجيل الانصراف: مرّت 4 ساعات بعد النهاية المتوقعة (مع احتساب الاستراحات).
  bool forgotCheckout(DateTime now) => now.isAfter(expectedEnd.add(breaks).add(const Duration(hours: 4)));
}

LiveState liveState(AttendanceRecord r, WorkPattern pattern, SalaryConfig? salary, DateTime now, {List<AttendanceRecord> records = const []}) {
  final shift = r.extra ? null : shiftForRecord(pattern, r, now: now);
  final earlier = earlierOnShift(pattern, records, r, now: now);
  // إذا كان الحضور ضمن المناوبة (أو قريبًا منها) فالنهاية هي نهاية المناوبة،
  // وإلا (يوم راحة أو مناوبة مختلفة) نحسب طول دوام يوم كامل من لحظة الحضور.
  final dailyLength = shift?.length ?? Duration(minutes: ((salary?.dailyHours ?? 8) * 60).round());
  ShiftInstance? matched;
  if (!r.extra &&
      shift != null &&
      r.checkIn.isBefore(shift.end) &&
      r.checkIn.isAfter(shift.start.subtract(const Duration(hours: 3)))) {
    matched = shift;
  }
  final Duration expectedLength;
  final DateTime expectedEnd;
  if (matched != null) {
    final from = r.checkIn.isBefore(matched.start) ? matched.start : r.checkIn;
    expectedLength = matched.end.difference(from);
    expectedEnd = matched.end;
  } else {
    expectedLength = dailyLength;
    expectedEnd = r.checkIn.add(dailyLength);
  }

  final worked = r.workedUntil(now);
  final breaks = r.breaksUntil(now);
  // نفس قاعدة الرواتب: الإضافي ما زاد عن طول المناوبة، وفي يوم الراحة كل الساعات.
  final Duration overtime;
  if (shift == null) {
    overtime = worked;
  } else {
    // ما زاد عن المناوبة بعد احتساب ما عمله فيها قبل الخروج والعودة
    final before = earlier > shift.length ? earlier - shift.length : Duration.zero;
    final total = earlier + worked;
    final after = total > shift.length ? total - shift.length : Duration.zero;
    overtime = after - before;
  }

  double? income;
  if (salary != null) {
    final normal = worked - overtime;
    income = normal.inSeconds / 3600 * salary.hourlyActual + overtime.inSeconds / 3600 * salary.overtimeHourly;
  }

  return LiveState(
    record: r,
    shift: matched,
    expectedEnd: expectedEnd,
    expectedLength: expectedLength,
    worked: worked,
    breaks: breaks,
    overtime: overtime,
    income: income,
    unscheduled: shift == null,
    remaining: () {
      final d = expectedEnd.add(breaks).difference(now);
      return d.isNegative ? Duration.zero : d;
    }(),
  );
}
