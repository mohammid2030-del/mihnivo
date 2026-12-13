import 'occasions.dart';

/// مواعيد الإيداعات الشهرية (حساب المواطن، الضمان، المعاشات، وإيداعات يضيفها المستخدم).
/// المواعيد محسوبة من الجدول المعتاد لكل جهة؛ المعتمد دائمًا إعلانها الرسمي.

/// ماذا يحدث إن وافق يوم الإيداع عطلة نهاية الأسبوع (الجمعة والسبت).
enum WeekendShift {
  /// الجمعة → الخميس، والسبت → الأحد.
  nearest,

  /// يُقدَّم إلى آخر يوم عمل قبله (الخميس).
  before,
}

class DepositProgram {
  final String id;
  final String name;
  final int day; // يوم الشهر الميلادي
  final WeekendShift shift;
  final String? source; // الجهة
  final bool builtIn;
  const DepositProgram(this.id, this.name, this.day, this.shift, {this.source, this.builtIn = true});

  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'd': day, 's': shift.name};
  factory DepositProgram.fromJson(Map<String, dynamic> j) => DepositProgram(
        j['id'] as String,
        j['n'] as String,
        ((j['d'] as num?)?.toInt() ?? 1).clamp(1, 31),
        WeekendShift.values.firstWhere((s) => s.name == j['s'], orElse: () => WeekendShift.before),
        builtIn: false,
      );
}

/// برامج المملكة العربية السعودية.
const saudiPrograms = [
  DepositProgram('citizen', 'حساب المواطن', 10, WeekendShift.nearest, source: 'برنامج حساب المواطن'),
  DepositProgram('social', 'الضمان الاجتماعي المطور', 1, WeekendShift.nearest, source: 'وزارة الموارد البشرية والتنمية الاجتماعية'),
  DepositProgram('pension', 'معاش التقاعد والتأمينات', 1, WeekendShift.before, source: 'المؤسسة العامة للتأمينات الاجتماعية'),
];

/// يوم الإيداع الفعلي لشهر معيّن بعد تعديل عطلة نهاية الأسبوع.
DateTime depositInMonth(DepositProgram p, int year, int month) {
  final last = DateTime(year, month + 1, 0).day;
  final d = DateTime(year, month, p.day > last ? last : p.day);
  switch (d.weekday) {
    case DateTime.friday:
      return d.subtract(const Duration(days: 1));
    case DateTime.saturday:
      return p.shift == WeekendShift.nearest ? d.add(const Duration(days: 1)) : d.subtract(const Duration(days: 2));
    default:
      return d;
  }
}

/// الإيداع القادم (اليوم نفسه إن كان يوم الإيداع).
DateTime nextDeposit(DepositProgram p, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  for (var i = -1; i <= 2; i++) {
    final d = depositInMonth(p, now.year, now.month + i);
    if (!d.isBefore(today)) return d;
  }
  return depositInMonth(p, now.year, now.month + 3);
}

/// إيداعات الفترة كمناسبات للتقويم.
List<Occasion> depositOccasions(List<DepositProgram> programs, DateTime from, DateTime to) {
  final out = <Occasion>[];
  for (final p in programs) {
    for (var m = DateTime(from.year, from.month - 1); m.isBefore(DateTime(to.year, to.month + 2)); m = DateTime(m.year, m.month + 1)) {
      final d = depositInMonth(p, m.year, m.month);
      if (!d.isBefore(DateTime(from.year, from.month, from.day)) && d.isBefore(to)) {
        out.add(Occasion(d, 'إيداع ${p.name}', OccasionKind.deposit,
            note: p.builtIn ? 'حسب الجدول المعتاد لـ${p.source}، والمعتمد إعلانها الرسمي.' : 'إيداع أضفته بنفسك.'));
      }
    }
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

/// إعداداتك: البرامج المفعّلة والإيداعات المخصصة.
class DepositsPrefs {
  final Set<String> enabled;
  final List<DepositProgram> custom;
  const DepositsPrefs({this.enabled = const {}, this.custom = const []});

  List<DepositProgram> active(String country) => [
        if (country == 'SA') ...saudiPrograms.where((p) => enabled.contains(p.id)),
        ...custom,
      ];

  DepositsPrefs toggle(String id) =>
      DepositsPrefs(enabled: enabled.contains(id) ? ({...enabled}..remove(id)) : {...enabled, id}, custom: custom);
  DepositsPrefs addCustom(DepositProgram p) => DepositsPrefs(enabled: enabled, custom: [...custom, p]);
  DepositsPrefs removeCustom(String id) => DepositsPrefs(enabled: enabled, custom: custom.where((p) => p.id != id).toList());

  Map<String, dynamic> toJson() => {'e': enabled.toList(), 'c': [for (final p in custom) p.toJson()]};
  factory DepositsPrefs.fromJson(Map<String, dynamic> j) => DepositsPrefs(
        enabled: {for (final e in (j['e'] as List? ?? const [])) e as String},
        custom: [for (final c in (j['c'] as List? ?? const [])) DepositProgram.fromJson(Map<String, dynamic>.from(c as Map))],
      );
}
