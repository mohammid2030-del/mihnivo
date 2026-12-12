import '../data/models.dart';

class SleepStats {
  final List<Duration> perDay; // آخر 7 أيام، الأقدم أولًا (اليوم = يوم الاستيقاظ)
  final Duration average; // متوسط الأيام المسجلة فقط
  final int loggedDays;
  final int belowTarget;
  const SleepStats(this.perDay, this.average, this.loggedDays, this.belowTarget);
}

/// إحصائيات النوم: يُنسب النوم ليوم الاستيقاظ. لا نخترع أرقامًا للأيام غير المسجلة.
SleepStats sleepStats(List<SleepRecord> records, DateTime now, Duration target, {int days = 7}) {
  final today = DateTime(now.year, now.month, now.day);
  final perDay = List<Duration>.filled(days, Duration.zero);
  final logged = List<bool>.filled(days, false);
  for (final r in records) {
    final wakeDay = DateTime(r.end.year, r.end.month, r.end.day);
    final idx = days - 1 - DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(wakeDay.year, wakeDay.month, wakeDay.day))
        .inDays;
    if (idx < 0 || idx >= days) continue;
    perDay[idx] += r.length;
    logged[idx] = true;
  }
  final count = logged.where((x) => x).length;
  var total = Duration.zero;
  var below = 0;
  for (var i = 0; i < days; i++) {
    if (!logged[i]) continue;
    total += perDay[i];
    if (perDay[i] < target) below++;
  }
  return SleepStats(perDay, count == 0 ? Duration.zero : Duration(seconds: total.inSeconds ~/ count), count, below);
}
