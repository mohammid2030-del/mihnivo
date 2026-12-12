import '../data/models.dart';
import 'schedule.dart';

/// إعدادات الراتب.
class SalaryConfig {
  final double basic;
  final double housing;
  final double transport;
  final double otherAllowances;
  final double otherDeductions;

  /// 0 غير مشترك (غير سعودي)، 1 النظام التقليدي 9.75%، 2 النظام الجديد 10.75%.
  final int gosiMode;
  final int payday; // يوم الصرف من الشهر
  final double dailyHours;

  const SalaryConfig({
    required this.basic,
    this.housing = 0,
    this.transport = 0,
    this.otherAllowances = 0,
    this.otherDeductions = 0,
    this.gosiMode = 1,
    this.payday = 27,
    this.dailyHours = 8,
  });

  double get allowances => housing + transport + otherAllowances;
  double get gross => basic + allowances;

  static const gosiRates = [0.0, 0.0975, 0.1075];
  static const gosiLabels = ['غير مشترك', 'تقليدي 9.75%', 'جديد 10.75%'];

  /// خصم التأمينات على (الأساسي + السكن) بحد أعلى 45,000 ريال.
  double get gosi {
    final base = (basic + housing).clamp(0, 45000).toDouble();
    return base * gosiRates[gosiMode.clamp(0, 2)];
  }

  /// أجر الساعة الفعلي = الأجر الشهري كاملًا ÷ 30 ÷ ساعات اليوم.
  double get hourlyActual => gross / 30 / dailyHours;
  double get hourlyBasic => basic / 30 / dailyHours;

  /// المادة 107: أجر الساعة الإضافية = أجر الساعة الفعلي + 50% من أجر الساعة الأساسي.
  double get overtimeHourly => hourlyActual + 0.5 * hourlyBasic;

  Map<String, dynamic> toJson() => {
        'basic': basic,
        'housing': housing,
        'transport': transport,
        'other': otherAllowances,
        'ded': otherDeductions,
        'gosi': gosiMode,
        'payday': payday,
        'hours': dailyHours,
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

/// العمل الإضافي في فترة: ما بعد نهاية المناوبة + العمل في أيام الراحة.
Duration overtimeIn(WorkPattern p, List<AttendanceRecord> records, DateTime from, DateTime to) {
  var total = Duration.zero;
  for (final r in records) {
    if (r.checkOut == null) continue;
    if (r.checkIn.isBefore(from) || !r.checkIn.isBefore(to)) continue;
    final s = scheduledFor(p, r.checkIn);
    if (s == null) {
      total += r.checkOut!.difference(r.checkIn);
    } else if (r.checkOut!.isAfter(s.end)) {
      total += r.checkOut!.difference(s.end);
    }
  }
  return total;
}

Payslip payslip(SalaryConfig c, Duration overtime) {
  final hours = overtime.inMinutes / 60.0;
  return Payslip(c.gross, overtime, hours * c.overtimeHourly, c.gosi, c.otherDeductions);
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
