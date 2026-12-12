import '../core/country.dart';
import '../data/models.dart';
import 'schedule.dart';

/// إعدادات الراتب.
class SalaryConfig {
  final double basic;
  final double housing;
  final double transport;
  final double otherAllowances;
  final double otherDeductions;

  /// نوع الاشتراك حسب الدولة: السعودية 0 غير مشترك، 1 تقليدي 9.75%، 2 جديد 10.75%.
  /// الإمارات: 0 غير مشترك (وافد)، 1 مواطن 5%، 2 مواطن 11% (من انضم منذ 31 أكتوبر 2023).
  final int gosiMode;
  final int payday; // يوم الصرف من الشهر
  final double dailyHours;
  final String country; // الدولة التي تُطبَّق قواعدها على هذا الراتب

  const SalaryConfig({
    required this.basic,
    this.housing = 0,
    this.transport = 0,
    this.otherAllowances = 0,
    this.otherDeductions = 0,
    this.gosiMode = 1,
    this.payday = 27,
    this.dailyHours = 8,
    this.country = 'SA',
  });

  Country get rules => countryByCode(country);

  SalaryConfig withCountry(String code) => code == country
      ? this
      : SalaryConfig(
          basic: basic,
          housing: housing,
          transport: transport,
          otherAllowances: otherAllowances,
          otherDeductions: otherDeductions,
          gosiMode: 0,
          payday: payday,
          dailyHours: dailyHours,
          country: code,
        );

  double get allowances => housing + transport + otherAllowances;
  double get gross => basic + allowances;

  List<String> get gosiLabels => rules.pensionLabels;

  /// السعودية: التأمينات على (الأساسي + السكن) بحد أعلى 45,000 ريال.
  /// الإمارات: اشتراك المعاشات على راتب حساب الاشتراك (الأساسي والبدلات حسب العقد) للمواطنين فقط.
  double get gosi {
    final c = rules;
    final rate = c.pensionRates[gosiMode.clamp(0, c.pensionRates.length - 1)];
    if (c.code == 'AE' || c.code == 'BH') return gross * rate;
    if (c.code == 'QA') return (gross.clamp(0, 100000)).toDouble() * rate; // بحد أعلى 100,000 ريال شهريًا
    final base = (basic + housing).clamp(0, 45000).toDouble();
    return base * rate;
  }

  /// أجر الساعة الفعلي = الأجر الشهري كاملًا ÷ 30 ÷ ساعات اليوم.
  double get hourlyActual => gross / 30 / dailyHours;
  double get hourlyBasic => basic / 30 / dailyHours;

  /// أجر ساعة العمل الإضافي حسب نظام الدولة.
  double get overtimeHourly => switch (rules.overtime) {
        OvertimeRule.saudi => hourlyActual + 0.5 * hourlyBasic,
        OvertimeRule.uae || OvertimeRule.qatar => hourlyBasic * 1.25,
        OvertimeRule.bahrain => hourlyActual * 1.25,
      };

  /// أجر الساعة في يوم الراحة (الإمارات: الأساسي + 50%، السعودية: كالعمل الإضافي).
  double get offDayHourly => switch (rules.overtime) {
        OvertimeRule.saudi => overtimeHourly,
        OvertimeRule.uae => hourlyBasic * 1.5,
        OvertimeRule.qatar => hourlyBasic * 2.5,
        OvertimeRule.bahrain => hourlyActual * 2.5,
      };

  Map<String, dynamic> toJson() => {
        'basic': basic,
        'housing': housing,
        'transport': transport,
        'other': otherAllowances,
        'ded': otherDeductions,
        'gosi': gosiMode,
        'payday': payday,
        'hours': dailyHours,
        'cc': country,
      };

  factory SalaryConfig.fromJson(Map<String, dynamic> j) => SalaryConfig(
        basic: (j['basic'] as num).toDouble(),
        housing: (j['housing'] as num? ?? 0).toDouble(),
        transport: (j['transport'] as num? ?? 0).toDouble(),
        otherAllowances: (j['other'] as num? ?? 0).toDouble(),
        otherDeductions: (j['ded'] as num? ?? 0).toDouble(),
        gosiMode: j['gosi'] as int? ?? 1,
        payday: j['payday'] as int? ?? 27,
        dailyHours: (j['hours'] as num? ?? 8).toDouble(),
        country: j['cc'] as String? ?? 'SA',
      );
}

class Payslip {
  final double gross;
  final Duration overtime;
  final double overtimePay;
  final double gosi;
  final double otherDeductions;
  const Payslip(this.gross, this.overtime, this.overtimePay, this.gosi, this.otherDeductions);

  double get net => gross + overtimePay - gosi - otherDeductions;
}

/// المناوبة المجدولة التي يخص هذا السجلَّ: المتداخلة معه زمنيًا، وإلا مناوبة نفس اليوم (تبديل مناوبة).
ShiftInstance? shiftForRecord(WorkPattern p, AttendanceRecord r, {DateTime? now}) {
  var out = r.checkOut ?? now ?? r.checkIn.add(const Duration(minutes: 1));
  if (!out.isAfter(r.checkIn)) out = r.checkIn.add(const Duration(minutes: 1));
  final day = DateTime(r.checkIn.year, r.checkIn.month, r.checkIn.day);
  ShiftInstance? best;
  var bestOverlap = Duration.zero;
  for (final d in [day.subtract(const Duration(days: 1)), day]) {
    final s = instanceOn(p, d);
    if (s == null) continue;
    final start = r.checkIn.isAfter(s.start) ? r.checkIn : s.start;
    final end = out.isBefore(s.end) ? out : s.end;
    final overlap = end.difference(start);
    if (overlap > bestOverlap) {
      best = s;
      bestOverlap = overlap;
    }
  }
  return best ?? instanceOn(p, day);
}

class OvertimeSplit {
  final Duration total;
  final Duration offDay; // جزء منها في أيام بلا مناوبة (يوم الراحة)
  const OvertimeSplit(this.total, this.offDay);
}

/// العمل الإضافي في فترة (بدقة الثانية):
/// - عمل إضافي مكلّف به (خارج الدوام): كل وقته.
/// - يوم راحة: كل ساعات العمل.
/// - يوم فيه مناوبة: ما زاد مجموع سجلاتها (إن خرج وعاد) عن طول المناوبة.
OvertimeSplit overtimeSplitIn(WorkPattern p, List<AttendanceRecord> records, DateTime from, DateTime to) {
  var total = Duration.zero, off = Duration.zero;
  final perShift = <DateTime, Duration>{};
  final lengths = <DateTime, Duration>{};
  for (final r in records) {
    if (r.checkOut == null) continue;
    if (r.checkIn.isBefore(from) || !r.checkIn.isBefore(to)) continue;
    final worked = r.workedUntil(r.checkOut!);
    final s = shiftForRecord(p, r);
    if (r.extra || s == null) {
      total += worked;
      if (s == null) off += worked;
      continue;
    }
    perShift[s.start] = (perShift[s.start] ?? Duration.zero) + worked;
    lengths[s.start] = s.length;
  }
  for (final e in perShift.entries) {
    final len = lengths[e.key]!;
    if (e.value > len) total += e.value - len;
  }
  return OvertimeSplit(total, off);
}

Duration overtimeIn(WorkPattern p, List<AttendanceRecord> records, DateTime from, DateTime to) =>
    overtimeSplitIn(p, records, from, to).total;

/// ما عمله في نفس المناوبة قبل هذا السجل (سجلات مغلقة غير إضافية).
Duration earlierOnShift(WorkPattern p, List<AttendanceRecord> records, AttendanceRecord r, {DateTime? now}) {
  if (r.extra) return Duration.zero;
  final s = shiftForRecord(p, r, now: now);
  if (s == null) return Duration.zero;
  var d = Duration.zero;
  for (final o in records) {
    if (o.id == r.id || o.extra || o.checkOut == null || !o.checkIn.isBefore(r.checkIn)) continue;
    final os = shiftForRecord(p, o);
    if (os != null && os.start == s.start) d += o.workedUntil(o.checkOut!);
  }
  return d;
}

Payslip payslip(SalaryConfig c, Duration overtime, {Duration offDay = Duration.zero}) {
  double h(Duration d) => d.inMicroseconds / Duration.microsecondsPerHour;
  final off = offDay > overtime ? overtime : offDay;
  final pay = h(overtime - off) * c.overtimeHourly + h(off) * c.offDayHourly;
  return Payslip(c.gross, overtime, pay, c.gosi, c.otherDeductions);
}

/// قسيمة راتب فترة من سجلات الحضور (تفصل يوم الراحة حيث يختلف أجره).
Payslip payslipFor(SalaryConfig c, WorkPattern p, List<AttendanceRecord> records, DateTime from, DateTime to) {
  final s = overtimeSplitIn(p, records, from, to);
  return payslip(c, s.total, offDay: s.offDay);
}

/// يوم الصرف في شهر معيّن (إذا كان أكبر من أيام الشهر يُصرف آخر يوم).
DateTime paydayInMonth(int year, int month, int payday) {
  final first = DateTime(year, month);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, payday > last ? last : payday);
}

/// موعد الراتب القادم (اليوم نفسه إن كان يوم الصرف).
DateTime nextPayday(DateTime now, int payday) {
  final today = DateTime(now.year, now.month, now.day);
  final thisMonth = paydayInMonth(now.year, now.month, payday);
  return thisMonth.isBefore(today) ? paydayInMonth(now.year, now.month + 1, payday) : thisMonth;
}

/// آخر راتب نزل قبل اليوم.
DateTime previousPayday(DateTime now, int payday) {
  final next = nextPayday(now, payday);
  return paydayInMonth(next.year, next.month - 1, payday);
}

String money(double v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final intPart = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${neg ? '-' : ''}$intPart.${parts[1]}';
}
