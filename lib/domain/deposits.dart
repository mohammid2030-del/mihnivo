import 'occasions.dart';

/// مواعيد الإيداعات الشهرية (حساب المواطن، الضمان، المعاشات، وإيداعات يضيفها المستخدم).
/// المواعيد محسوبة من الجدول المعتاد لكل جهة؛ المعتمد دائمًا إعلانها الرسمي.

/// ماذا يحدث إن وافق يوم الإيداع عطلة نهاية الأسبوع.
enum WeekendShift {
  /// أول يوم عطلة يُقدَّم ليوم العمل قبله، وثاني يوم يُؤخَّر ليوم العمل بعده (في السعودية: الجمعة → الخميس، السبت → الأحد).
  nearest,

  /// يُقدَّم إلى آخر يوم عمل قبله.
  before,

  /// لا تعديل (الجهة تذكر «ابتداءً من» هذا اليوم).
  none,
}

/// أيام عطلة نهاية الأسبوع لكل دولة.
List<int> weekendOf(String country) => country == 'AE' ? const [DateTime.saturday, DateTime.sunday] : const [DateTime.friday, DateTime.saturday];

class DepositProgram {
  final String id;
  final String name;
  final int day; // يوم الشهر الميلادي
  final WeekendShift shift;
  final String? source; // الجهة
  final bool builtIn;
  final String country;

  /// جدول معلن بتواريخ محددة (بدل القاعدة الشهرية)، مثل معاشات الإمارات.
  final List<DateTime>? schedule;
  const DepositProgram(this.id, this.name, this.day, this.shift,
      {this.source, this.builtIn = true, this.country = 'SA', this.schedule});

  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'd': day, 's': shift.name, 'cc': country};
  factory DepositProgram.fromJson(Map<String, dynamic> j) => DepositProgram(
        j['id'] as String,
        j['n'] as String,
        ((j['d'] as num?)?.toInt() ?? 1).clamp(1, 31),
        WeekendShift.values.firstWhere((s) => s.name == j['s'], orElse: () => WeekendShift.before),
        builtIn: false,
        country: j['cc'] as String? ?? 'SA',
      );
}

/// برامج المملكة العربية السعودية.
const saudiPrograms = <DepositProgram>[
  DepositProgram('citizen', 'حساب المواطن', 10, WeekendShift.nearest, source: 'برنامج حساب المواطن'),
  DepositProgram('social', 'الضمان الاجتماعي المطور', 1, WeekendShift.nearest, source: 'وزارة الموارد البشرية والتنمية الاجتماعية'),
  DepositProgram('pension', 'معاش التقاعد والتأمينات', 1, WeekendShift.before, source: 'المؤسسة العامة للتأمينات الاجتماعية'),
];

/// الإمارات: معاشات الهيئة العامة للمعاشات والتأمينات الاجتماعية — جدول 2026 المعلن.
/// جدول 2027 يُضاف عند إعلانه (لا نخمّن مواعيد غير معلنة).
final uaePrograms = <DepositProgram>[
  DepositProgram('ae_pension', 'معاش الهيئة العامة للمعاشات', 0, WeekendShift.none,
      source: 'الهيئة العامة للمعاشات والتأمينات الاجتماعية',
      country: 'AE',
      schedule: [
        for (final (m, d) in const [(1, 26), (2, 25), (3, 19), (4, 24), (5, 22), (6, 26), (7, 27), (8, 27), (9, 25), (10, 27), (11, 26), (12, 25)])
          DateTime(2026, m, d),
      ]),
];

/// البحرين: علاوة الغلاء — تُصرف ابتداءً من 15 كل شهر (وزارة التنمية الاجتماعية).
const bahrainPrograms = <DepositProgram>[
  DepositProgram('bh_cola', 'علاوة الغلاء', 15, WeekendShift.none, source: 'وزارة التنمية الاجتماعية', country: 'BH'),
];

/// البرامج المتاحة لكل دولة.
List<DepositProgram> programsFor(String country) => switch (country) {
      'SA' => saudiPrograms,
      'AE' => uaePrograms,
      'BH' => bahrainPrograms,
      _ => const [],
    };

/// يوم الإيداع الفعلي لشهر معيّن بعد تعديل عطلة نهاية الأسبوع (null إن لم يُعلن بعد).
DateTime? depositInMonth(DepositProgram p, int year, int month, {String? country}) {
  final sch = p.schedule;
  if (sch != null) {
    final m = DateTime(year, month);
    for (final d in sch) {
      if (d.year == m.year && d.month == m.month) return d;
    }
    return null;
  }
  final last = DateTime(year, month + 1, 0).day;
  var d = DateTime(year, month, p.day > last ? last : p.day);
  if (p.shift == WeekendShift.none) return d;
  final we = weekendOf(country ?? p.country);
  if (!we.contains(d.weekday)) return d;
  final firstDay = d.weekday == we.first;
  if (p.shift == WeekendShift.nearest && !firstDay) {
    while (we.contains(d.weekday)) {
      d = d.add(const Duration(days: 1));
    }
    return d;
  }
  while (we.contains(d.weekday)) {
    d = d.subtract(const Duration(days: 1));
  }
  return d;
}

/// الإيداع القادم (اليوم نفسه إن كان يوم الإيداع)، أو null إن لم يُعلن موعده بعد.
DateTime? nextDeposit(DepositProgram p, DateTime now, {String? country}) {
  final today = DateTime(now.year, now.month, now.day);
  for (var i = -1; i <= 3; i++) {
    final d = depositInMonth(p, now.year, now.month + i, country: country);
    if (d != null && !d.isBefore(today)) return d;
  }
  return null;
}

/// إيداعات الفترة كمناسبات للتقويم.
List<Occasion> depositOccasions(List<DepositProgram> programs, DateTime from, DateTime to, {String? country}) {
  final out = <Occasion>[];
  for (final p in programs) {
    for (var m = DateTime(from.year, from.month - 1); m.isBefore(DateTime(to.year, to.month + 2)); m = DateTime(m.year, m.month + 1)) {
      final d = depositInMonth(p, m.year, m.month, country: country);
      if (d != null && !d.isBefore(DateTime(from.year, from.month, from.day)) && d.isBefore(to)) {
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
        ...programsFor(country).where((p) => enabled.contains(p.id)),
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
