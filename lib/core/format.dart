/// تنسيقات عربية للوقت والتاريخ بدون مكتبات خارجية.
const arabicWeekdays = [
  'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد',
];
const arabicMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

/// أسماء الأيام المختصرة بترتيب يبدأ من الأحد.
const shortDaysFromSunday = ['ح', 'ن', 'ث', 'ر', 'خ', 'ج', 'س'];

String weekdayName(DateTime d) => arabicWeekdays[d.weekday - 1];

String dayMonth(DateTime d) => '${d.day} ${arabicMonths[d.month - 1]}';

String fullDate(DateTime d) => '${weekdayName(d)}، ${dayMonth(d)}';

/// دقائق منذ منتصف الليل إلى "7:00 ص".
String minutesToLabel(int minutes) {
  final m = minutes % (24 * 60);
  final h = m ~/ 60;
  final mm = m % 60;
  final h12 = ((h + 11) % 12) + 1;
  return '$h12:${mm.toString().padLeft(2, '0')} ${h < 12 ? 'ص' : 'م'}';
}

String timeLabel(DateTime d) => minutesToLabel(d.hour * 60 + d.minute);

String two(int n) => n.toString().padLeft(2, '0');

/// مدة إلى "02:14:36".
String hms(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${two(s ~/ 3600)}:${two((s % 3600) ~/ 60)}:${two(s % 60)}';
}

/// مدة طويلة بشكل مختصر: "3 أيام" أو "05:20:11".
String countdown(Duration d) {
  if (d.inHours >= 48) return '${d.inDays} أيام';
  if (d.inHours >= 24) return 'يوم و${d.inHours - 24} س';
  return hms(d);
}

/// ساعات عشرية مثل 38.5
String hoursLabel(Duration d) {
  final h = d.inMinutes / 60.0;
  return h == h.roundToDouble() ? h.toStringAsFixed(0) : h.toStringAsFixed(1);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// فرق الأيام بين تاريخين بدون تأثر بالتوقيت الصيفي.
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;

/// مدة بالساعات والدقائق: «ساعة و10 د».
String durationAr(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  final hs = switch (h) { 0 => '', 1 => 'ساعة', 2 => 'ساعتان', _ => '$h ساعات' };
  if (h == 0) return '$m د';
  return m == 0 ? hs : '$hs و$m د';
}

