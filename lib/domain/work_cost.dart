import '../core/format.dart';
import '../data/models.dart';
import 'schedule.dart';

/// التكلفة الحقيقية للدوام: مصاريف متكررة يحددها المستخدم + مصاريف فعلية يسجلها بتاريخها.

enum CostCategory {
  fuel('الوقود', 0xFFF5A623),
  transport('المواصلات', 0xFF3D8BFF),
  meals('الوجبات', 0xFF34D399),
  coffee('القهوة والمشروبات', 0xFFB98A5E),
  parking('المواقف', 0xFF8B7CF6),
  clothes('ملابس العمل', 0xFFEC6A9C),
  other('أخرى', 0xFF9AA6B8);

  final String label;
  final int color;
  const CostCategory(this.label, this.color);
}

enum CostFrequency {
  perWorkDay('لكل يوم دوام'),
  perWeek('أسبوعيًا'),
  perMonth('شهريًا'),
  perYear('سنويًا');

  final String label;
  const CostFrequency(this.label);
}

class RecurringCost {
  final String id;
  final String name;
  final CostCategory category;
  final double amount;
  final CostFrequency frequency;
  const RecurringCost(this.id, this.name, this.category, this.amount, this.frequency);

  /// المبلغ في شهر فيه [workDays] يوم دوام.
  double monthly(int workDays) => switch (frequency) {
        CostFrequency.perWorkDay => amount * workDays,
        CostFrequency.perWeek => amount * 52 / 12,
        CostFrequency.perMonth => amount,
        CostFrequency.perYear => amount / 12,
      };

  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'c': category.name, 'a': amount, 'f': frequency.name};
  factory RecurringCost.fromJson(Map<String, dynamic> j) => RecurringCost(
        j['id'] as String,
        j['n'] as String? ?? '',
        CostCategory.values.asNameMap()[j['c']] ?? CostCategory.other,
        (j['a'] as num? ?? 0).toDouble(),
        CostFrequency.values.asNameMap()[j['f']] ?? CostFrequency.perMonth,
      );
}

/// مصروف فعلي مرة واحدة (مثلًا: صيانة سيارة بسبب المشوار، زي عمل جديد).
class CostEntry {
  final String id;
  final DateTime date;
  final CostCategory category;
  final double amount;
  final String note;
  const CostEntry(this.id, this.date, this.category, this.amount, [this.note = '']);

  Map<String, dynamic> toJson() => {'id': id, 'd': date.millisecondsSinceEpoch, 'c': category.name, 'a': amount, 'n': note};
  factory CostEntry.fromJson(Map<String, dynamic> j) => CostEntry(
        j['id'] as String,
        DateTime.fromMillisecondsSinceEpoch((j['d'] as num).toInt()),
        CostCategory.values.asNameMap()[j['c']] ?? CostCategory.other,
        (j['a'] as num? ?? 0).toDouble(),
        j['n'] as String? ?? '',
      );
}

class WorkCostState {
  final List<RecurringCost> items;
  final List<CostEntry> entries;
  final int commuteMinutes; // ذهابًا وإيابًا في يوم الدوام
  const WorkCostState({this.items = const [], this.entries = const [], this.commuteMinutes = 0});

  WorkCostState copyWith({List<RecurringCost>? items, List<CostEntry>? entries, int? commuteMinutes}) =>
      WorkCostState(items: items ?? this.items, entries: entries ?? this.entries, commuteMinutes: commuteMinutes ?? this.commuteMinutes);

  bool get isEmpty => items.isEmpty && entries.isEmpty && commuteMinutes == 0;

  Map<String, dynamic> toJson() =>
      {'i': items.map((e) => e.toJson()).toList(), 'e': entries.map((e) => e.toJson()).toList(), 'cm': commuteMinutes};
  factory WorkCostState.fromJson(Map<String, dynamic> j) => WorkCostState(
        items: (j['i'] as List? ?? []).map((e) => RecurringCost.fromJson(e as Map<String, dynamic>)).toList(),
        entries: (j['e'] as List? ?? []).map((e) => CostEntry.fromJson(e as Map<String, dynamic>)).toList(),
        commuteMinutes: (j['cm'] as num? ?? 0).toInt(),
      );
}

/// أيام وساعات الدوام في شهر: للأيام الماضية من سجل الحضور الفعلي، وللقادمة من الجدول.
class MonthWork {
  final int days;
  final Duration hours;
  const MonthWork(this.days, this.hours);
}

MonthWork workInMonth(WorkPattern p, List<AttendanceRecord> records, int year, int month, DateTime now) {
  final first = DateTime(year, month), next = DateTime(year, month + 1);
  final today = dateOnly(now);
  final attendedDays = <DateTime>{};
  var hours = Duration.zero;
  for (final r in records) {
    if (r.checkOut == null) continue;
    final d = dateOnly(r.checkIn);
    if (d.isBefore(first) || !d.isBefore(next) || !d.isBefore(today)) continue;
    attendedDays.add(d);
    hours += r.workedUntil(r.checkOut!);
  }
  var days = attendedDays.length;
  for (var d = today.isAfter(first) ? today : first; d.isBefore(next); d = d.add(const Duration(days: 1))) {
    final s = instanceOn(p, d);
    if (s != null) {
      days++;
      hours += s.length;
    }
  }
  return MonthWork(days, hours);
}

class WorkCostReport {
  final int workDays;
  final Duration workHours;
  final double monthly;
  final Map<CostCategory, double> byCategory;
  final double netSalary;
  final int commuteMinutes;
  const WorkCostReport(this.workDays, this.workHours, this.monthly, this.byCategory, this.netSalary, this.commuteMinutes);

  double get daily => workDays == 0 ? 0 : monthly / workDays;
  double get weekly => monthly * 12 / 52;
  double get yearly => monthly * 12;
  double get netAfterCosts => netSalary - monthly;
  double get costShare => netSalary <= 0 ? 0 : monthly / netSalary;
  double get commuteHours => workDays * commuteMinutes / 60;
  double get hourlyNominal => workHours.inMinutes == 0 ? 0 : netSalary / (workHours.inMinutes / 60);
  double get hourlyAfterCosts => workHours.inMinutes == 0 ? 0 : netAfterCosts / (workHours.inMinutes / 60);
  double get hourlyWithCommute {
    final h = workHours.inMinutes / 60 + commuteHours;
    return h <= 0 ? 0 : netAfterCosts / h;
  }

  /// الفئات مرتبة من الأكثر تأثيرًا.
  List<MapEntry<CostCategory, double>> get ranked =>
      byCategory.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
}

WorkCostReport workCostForMonth(WorkCostState s, MonthWork w, double netSalary, int year, int month) {
  final by = <CostCategory, double>{};
  for (final i in s.items) {
    by[i.category] = (by[i.category] ?? 0) + i.monthly(w.days);
  }
  for (final e in s.entries) {
    if (e.date.year == year && e.date.month == month) by[e.category] = (by[e.category] ?? 0) + e.amount;
  }
  final total = by.values.fold<double>(0, (a, b) => a + b);
  return WorkCostReport(w.days, w.hours, total, by, netSalary, s.commuteMinutes);
}
