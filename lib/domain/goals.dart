import '../core/format.dart';

/// أهدافي المهنية والشخصية.

enum GoalType {
  promotion('الحصول على ترقية', 0xFF3D8BFF),
  salary('الوصول إلى راتب معين', 0xFF34D399),
  certificate('شهادة مهنية', 0xFF8B7CF6),
  course('دورة تدريبية', 0xFF5AB0FF),
  skill('مهارة جديدة', 0xFFF5A623),
  saving('هدف ادخاري', 0xFF2BB673),
  job('وظيفة أفضل', 0xFFEC6A9C),
  balance('توازن أفضل', 0xFFB98A5E),
  other('هدف آخر', 0xFF9AA6B8);

  final String label;
  final int color;
  const GoalType(this.label, this.color);

  /// الأهداف التي يُحسب تقدمها تلقائيًا من بيانات التطبيق.
  bool get linked => this == salary || this == saving || this == balance;
}

class Milestone {
  final String title;
  final bool done;
  final DateTime? doneAt;
  const Milestone(this.title, {this.done = false, this.doneAt});
  Map<String, dynamic> toJson() => {'t': title, 'd': done, if (doneAt != null) 'a': doneAt!.millisecondsSinceEpoch};
  factory Milestone.fromJson(Map<String, dynamic> j) => Milestone(
        j['t'] as String? ?? '',
        done: j['d'] as bool? ?? false,
        doneAt: j['a'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['a'] as num).toInt()),
      );
}

class Goal {
  final String id;
  final String title;
  final GoalType type;
  final DateTime created;
  final DateTime? target;
  final double? targetValue; // للراتب والادخار والتوازن
  final double? startValue; // القيمة عند إنشاء الهدف
  final List<Milestone> milestones;
  final DateTime? achievedAt;
  final bool remind;
  const Goal({
    required this.id,
    required this.title,
    required this.type,
    required this.created,
    this.target,
    this.targetValue,
    this.startValue,
    this.milestones = const [],
    this.achievedAt,
    this.remind = true,
  });

  bool get achieved => achievedAt != null;

  Goal copyWith({
    String? title,
    GoalType? type,
    DateTime? target,
    bool clearTarget = false,
    double? targetValue,
    double? startValue,
    List<Milestone>? milestones,
    DateTime? achievedAt,
    bool clearAchieved = false,
    bool? remind,
  }) =>
      Goal(
        id: id,
        title: title ?? this.title,
        type: type ?? this.type,
        created: created,
        target: clearTarget ? null : (target ?? this.target),
        targetValue: targetValue ?? this.targetValue,
        startValue: startValue ?? this.startValue,
        milestones: milestones ?? this.milestones,
        achievedAt: clearAchieved ? null : (achievedAt ?? this.achievedAt),
        remind: remind ?? this.remind,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        't': title,
        'y': type.name,
        'c': created.millisecondsSinceEpoch,
        if (target != null) 'g': target!.millisecondsSinceEpoch,
        if (targetValue != null) 'tv': targetValue,
        if (startValue != null) 'sv': startValue,
        'm': milestones.map((e) => e.toJson()).toList(),
        if (achievedAt != null) 'a': achievedAt!.millisecondsSinceEpoch,
        'r': remind,
      };
  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        id: j['id'] as String,
        title: j['t'] as String? ?? '',
        type: GoalType.values.asNameMap()[j['y']] ?? GoalType.other,
        created: DateTime.fromMillisecondsSinceEpoch((j['c'] as num).toInt()),
        target: j['g'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['g'] as num).toInt()),
        targetValue: (j['tv'] as num?)?.toDouble(),
        startValue: (j['sv'] as num?)?.toDouble(),
        milestones: (j['m'] as List? ?? []).map((e) => Milestone.fromJson(e as Map<String, dynamic>)).toList(),
        achievedAt: j['a'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['a'] as num).toInt()),
        remind: j['r'] as bool? ?? true,
      );
}

class GoalsState {
  final List<Goal> goals;
  const GoalsState({this.goals = const []});
  Map<String, dynamic> toJson() => {'g': goals.map((e) => e.toJson()).toList()};
  factory GoalsState.fromJson(Map<String, dynamic> j) =>
      GoalsState(goals: (j['g'] as List? ?? []).map((e) => Goal.fromJson(e as Map<String, dynamic>)).toList());
}

/// القيم الحالية من التطبيق لحساب تقدم الأهداف المرتبطة.
class GoalMetrics {
  final double? gross; // الراتب الإجمالي الحالي
  final double? saved; // المدّخر (من مخطط الراتب)
  final int? balance; // مؤشر التوازن
  const GoalMetrics({this.gross, this.saved, this.balance});

  double? of(GoalType t) => switch (t) {
        GoalType.salary => gross,
        GoalType.saving => saved,
        GoalType.balance => balance?.toDouble(),
        _ => null,
      };
}

/// التقدم من 0 إلى 1: للأهداف المرتبطة من (الحالي − البداية) ÷ (الهدف − البداية)،
/// ولغيرها من المراحل المنجزة. الهدف المحقق = 1.
double goalProgress(Goal g, GoalMetrics m) {
  if (g.achieved) return 1;
  final cur = m.of(g.type);
  if (g.type.linked && g.targetValue != null && cur != null) {
    final start = g.startValue ?? 0;
    final span = g.targetValue! - start;
    if (span <= 0) return cur >= g.targetValue! ? 1 : 0;
    return ((cur - start) / span).clamp(0.0, 1.0);
  }
  if (g.milestones.isEmpty) return 0;
  return g.milestones.where((e) => e.done).length / g.milestones.length;
}

/// أيام متبقية على الموعد المستهدف (سالب = متأخر).
int? daysLeft(Goal g, DateTime now) => g.target == null ? null : daysBetween(dateOnly(now), dateOnly(g.target!));

/// هل التقدم أبطأ من الوقت المنقضي؟ (مثلًا مضى 70% من المدة والتقدم 30%)
bool behindSchedule(Goal g, GoalMetrics m, DateTime now) {
  if (g.achieved || g.target == null) return false;
  final total = g.target!.difference(g.created).inHours;
  if (total <= 0) return false;
  final elapsed = (now.difference(g.created).inHours / total).clamp(0.0, 1.0);
  return elapsed - goalProgress(g, m) > 0.25;
}
