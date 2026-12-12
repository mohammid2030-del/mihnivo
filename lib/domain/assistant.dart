import '../core/format.dart';
import '../data/extra_models.dart';
import '../data/models.dart';
import 'balance.dart';
import 'goals.dart';
import 'leave_optimizer.dart';
import 'life.dart';
import 'payroll.dart';
import 'ready.dart';
import 'schedule.dart';
import 'work_cost.dart';
import '../core/country.dart';

/// المساعد الذكي المحلي: قواعد تحليل واضحة تعمل على بياناتك داخل الجهاز.
/// كل توصية لها مفتاح ثابت يتضمن «بصمة» محتواها؛ إذا أخفاها المستخدم لا تعود حتى يتغير المحتوى أو تنتهي مدة الإخفاء.

enum InsightKind {
  salary('الراتب', 0xFF3D8BFF),
  leave('الإجازات والراحة', 0xFF34D399),
  cost('المصاريف', 0xFFF5A623),
  schedule('الدوام والمواعيد', 0xFF8B7CF6),
  goals('الأهداف', 0xFFEC6A9C),
  rest('الراحة والنوم', 0xFF5AB0FF),
  documents('المستندات', 0xFFC9CED6);

  final String label;
  final int color;
  const InsightKind(this.label, this.color);
}

class Insight {
  final String key; // نوع + بصمة المحتوى
  final InsightKind kind;
  final int priority; // أعلى = أهم
  final String title;
  final String body;
  final String? featureId; // للانتقال إلى الميزة المرتبطة
  const Insight(this.key, this.kind, this.priority, this.title, this.body, {this.featureId});
}

class AssistantInput {
  final DateTime now;
  final WorkPattern? pattern;
  final List<AttendanceRecord> records;
  final List<SleepRecord> sleep;
  final SalaryConfig? salary;
  final Map<String, double> received; // 'YYYY-MM'
  final LeavesState leaves;
  final WorkCostState workCost;
  final List<PersonalEvent> events;
  final List<Goal> goals;
  final GoalMetrics metrics;
  final ReadyConfig ready;
  final List<VaultDoc> docs;
  final DateTime? contractEnd;
  const AssistantInput({
    required this.now,
    required this.pattern,
    this.records = const [],
    this.sleep = const [],
    this.salary,
    this.received = const {},
    this.leaves = const LeavesState(),
    this.workCost = const WorkCostState(),
    this.events = const [],
    this.goals = const [],
    this.metrics = const GoalMetrics(),
    this.ready = const ReadyConfig(),
    this.docs = const [],
    this.contractEnd,
  });
}

String _mk(DateTime d) => '${d.year}-${two(d.month)}';

bool Function(DateTime) leaveDayChecker(LeavesState s) {
  final days = <DateTime>{};
  for (final l in s.leaves) {
    if (l.days <= 0) continue;
    for (var i = 0; i < l.days; i++) {
      days.add(dateOnly(l.start).add(Duration(days: i)));
    }
  }
  return (d) => days.contains(dateOnly(d));
}

List<Insight> buildInsights(AssistantInput a) {
  final out = <Insight>[];
  final p = a.pattern;
  final now = a.now;
  final today = dateOnly(now);
  final isOff = leaveDayChecker(a.leaves);

  if (p != null) {
    // 1) تعارض موعد شخصي مع مناوبة قادمة
    for (final c in conflicts(p, a.events, now, days: 21, isOff: isOff).take(2)) {
      out.add(Insight(
        'conflict:${c.event.id}:${c.shift.start.millisecondsSinceEpoch}',
        InsightKind.schedule,
        95,
        'تعارض مع دوامك',
        '«${c.event.title}» يوم ${weekdayName(c.event.spanStart)} ${dayMonth(c.event.spanStart)} يتعارض مع مناوبة '
            '${c.shift.kind.label} (${timeLabel(c.shift.start)}–${timeLabel(c.shift.end)}). فكّر في تبديل المناوبة أو استئذان.',
        featureId: 'life',
      ));
    }

    // 2) أيام عمل متواصلة كثيرة حول اليوم
    final streak = streakAround(p, today, isOff: isOff);
    if (streak >= 6) {
      out.add(Insight('streak:${weekStart(today).millisecondsSinceEpoch}:$streak', InsightKind.rest, 80, 'أيام عمل متواصلة',
          'أنت ضمن $streak أيام عمل متتالية. حاول تخصيص وقت كافٍ للراحة في أقرب يوم راحة.',
          featureId: 'balance'));
    }

    // 3) مناوبة الغد مبكرة → موعد النوم الليلة
    final plan = nextReadyPlan(p, a.ready, now);
    if (plan != null) {
      final bed = plan.times[ReadyStep.sleep]!;
      final startsTomorrowEarly = daysBetween(today, plan.shift.start) <= 1 && plan.shift.start.hour < 8;
      if (startsTomorrowEarly && bed.isAfter(now) && bed.difference(now) < const Duration(hours: 16)) {
        out.add(Insight('early:${plan.shift.start.millisecondsSinceEpoch}', InsightKind.rest, 85, 'مناوبتك القادمة مبكرة',
            'تبدأ ${timeLabel(plan.shift.start)}. لتنام ${durationAr(a.ready.sleep)} نم الساعة ${timeLabel(bed)}.',
            featureId: 'ready'));
      }
      if (plan.sleepCut) {
        out.add(Insight('cut:${plan.shift.start.millisecondsSinceEpoch}', InsightKind.rest, 75, 'وقت النوم لا يكفي',
            'الفترة بين مناوبتك السابقة والقادمة لا تتسع لساعات نومك المستهدفة.', featureId: 'sleep'));
      }
    }

    // 4) فرصة إجازة طويلة بدمج أيام الراحة
    final ideas = bestLeaveIdeas(p, now, horizonDays: 60, alreadyOff: isOff);
    if (ideas.isNotEmpty) {
      final i = ideas.first;
      if (i.restDays >= i.leaveDays + 3) {
        out.add(Insight('leave:${i.leaveStart.millisecondsSinceEpoch}', InsightKind.leave, 50, 'عطلة أطول بإجازة أقصر',
            'إجازة ${i.leaveDays == 1 ? 'يوم واحد' : '${i.leaveDays} أيام'} من ${dayMonth(i.leaveStart)} تمنحك ${i.restDays} أيام راحة متصلة '
                '(${dayMonth(i.blockStart)}–${dayMonth(i.blockEnd)}).',
            featureId: 'leaves'));
      }
    }

    // هل سجل حضور الشهر الماضي مكتمل بما يكفي للمقارنة؟ (نصف أيام الجدول على الأقل)
    final lm0 = DateTime(now.year, now.month - 1);
    final attendedLast = {
      for (final r in a.records)
        if (r.checkIn.year == lm0.year && r.checkIn.month == lm0.month) dateOnly(r.checkIn),
    }.length;
    var scheduledLast = 0;
    for (var d = lm0; d.isBefore(DateTime(now.year, now.month)); d = d.add(const Duration(days: 1))) {
      if (instanceOn(p, d) != null && !isOff(d)) scheduledLast++;
    }
    final lastComplete = scheduledLast > 0 && attendedLast >= scheduledLast / 2;

    // 5) العمل الإضافي هذا الشهر مقارنة بالشهر الماضي (حتى نفس اليوم من الشهر)
    if (a.records.isNotEmpty && lastComplete) {
      final thisStart = DateTime(now.year, now.month);
      final lastStart = DateTime(now.year, now.month - 1);
      final otNow = overtimeIn(p, a.records, thisStart, now);
      final lastDayEquivalent = DateTime(lastStart.year, lastStart.month, now.day.clamp(1, DateTime(now.year, now.month, 0).day), now.hour);
      final otLast = overtimeIn(p, a.records, lastStart, lastDayEquivalent);
      final diff = otNow - otLast;
      if (diff >= const Duration(hours: 4)) {
        out.add(Insight('otup:${_mk(now)}:${diff.inHours}', InsightKind.rest, 60, 'العمل الإضافي في ازدياد',
            'عملت ${hoursLabel(otNow)} إضافية هذا الشهر مقابل ${hoursLabel(otLast)} في نفس الفترة من الشهر الماضي.',
            featureId: 'balance'));
      }

      // 6) الراتب المتوقع مقارنة بالشهر الماضي
      if (a.salary != null) {
        final expected = payslipFor(a.salary!, p, a.records, thisStart, DateTime(now.year, now.month + 1)).net;
        final last = a.received[_mk(lastStart)] ?? payslipFor(a.salary!, p, a.records, lastStart, thisStart).net;
        final d = expected - last;
        if (d.abs() >= 100 && now.day >= 10) {
          out.add(Insight(
            'salary:${_mk(now)}:${(d / 100).round()}',
            InsightKind.salary,
            55,
            d > 0 ? 'راتبك المتوقع أعلى' : 'راتبك المتوقع أقل',
            'المتوقع هذا الشهر ${money(expected)} ${activeCountry.currency}، ${d > 0 ? 'أعلى' : 'أقل'} بـ ${money(d.abs())} من الشهر الماضي'
                '${otNow > otLast ? ' بسبب العمل الإضافي' : ''}.',
            featureId: 'salary',
          ));
        }
      }
    }

    // 7) ارتفاع مصاريف الدوام
    if (a.workCost.items.isNotEmpty || a.workCost.entries.isNotEmpty) {
      final mNow = workCostForMonth(a.workCost, workInMonth(p, a.records, now.year, now.month, now), 0, now.year, now.month);
      final lm = DateTime(now.year, now.month - 1);
      if (lastComplete) {
        final mLast = workCostForMonth(a.workCost, workInMonth(p, a.records, lm.year, lm.month, now), 0, lm.year, lm.month);
        if (mLast.monthly > 0 && mNow.monthly > mLast.monthly * 1.15) {
          final pct = ((mNow.monthly / mLast.monthly - 1) * 100).round();
          out.add(Insight('cost:${_mk(now)}:${pct ~/ 10}', InsightKind.cost, 45, 'ارتفعت مصاريف الدوام',
              'تكلفة الذهاب للعمل هذا الشهر ${money(mNow.monthly)} ${activeCountry.currency}، أعلى بـ $pct% من الشهر الماضي.',
              featureId: 'workcost'));
        }
      }
    }
  }

  // 8) فرق بين المتوقع والمستلم (آخر شهر مسجل)
  if (a.salary != null && p != null) {
    final lm = DateTime(now.year, now.month - 1);
    final rec = a.received[_mk(lm)];
    if (rec != null) {
      final exp = payslipFor(a.salary!, p, a.records, lm, DateTime(now.year, now.month)).net;
      final d = rec - exp;
      if (d.abs() >= 50 && d.abs() >= exp * 0.01) {
        out.add(Insight('diff:${_mk(lm)}:${d.round()}', InsightKind.salary, 70, 'فرق في راتب ${arabicMonths[lm.month - 1]}',
            'استلمت ${money(rec)} والمتوقع ${money(exp)} (${d > 0 ? '+' : '−'}${money(d.abs())}). راجع مسير الراتب أو خصوماتك.',
            featureId: 'salary'));
      }
    }
  }

  // 9) اقتراب انتهاء عقد العمل
  if (a.contractEnd != null) {
    final left = daysBetween(today, dateOnly(a.contractEnd!));
    if (left >= 0 && left <= 90) {
      out.add(Insight('contract:${a.contractEnd!.millisecondsSinceEpoch}:${left ~/ 30}', InsightKind.documents, 90, 'اقترب انتهاء عقدك',
          'ينتهي عقد العمل بعد ${left == 0 ? 'اليوم' : '$left يومًا'} (${dayMonth(a.contractEnd!)} ${a.contractEnd!.year}). '
              'ابدأ مبكرًا بمناقشة التجديد واحتفظ بنسخة العقد في الخزنة.',
          featureId: 'vault'));
    }
  }

  // 10) الأهداف: اقتراب التحقيق، أو موعد قريب مع تأخر
  for (final g in a.goals) {
    if (g.achieved) continue;
    final pr = goalProgress(g, a.metrics);
    if (pr >= 0.8 && pr < 1) {
      out.add(Insight('goalnear:${g.id}:${(pr * 10).floor()}', InsightKind.goals, 65, 'اقتربت من هدفك',
          'وصلت إلى ${(pr * 100).round()}% من «${g.title}».', featureId: 'goals'));
    } else if (pr >= 1 && g.type.linked) {
      out.add(Insight('goaldone:${g.id}', InsightKind.goals, 88, 'حققت هدفك 🎉', 'وصلت إلى «${g.title}». علّمه كمحقق للاحتفال.',
          featureId: 'goals'));
    }
    final left = daysLeft(g, now);
    if (left != null && left >= 0 && left <= 14 && behindSchedule(g, a.metrics, now)) {
      out.add(Insight('goaldue:${g.id}:${left ~/ 7}', InsightKind.goals, 58, 'موعد هدفك يقترب',
          'باقي $left يومًا على «${g.title}» والتقدم ${(pr * 100).round()}%.', featureId: 'goals'));
    }
  }

  out.sort((x, y) => y.priority.compareTo(x.priority));
  return out;
}

/// حالة المساعد: ما أخفاه المستخدم ومتى، والأنواع المعطلة.
class AssistantState {
  final Map<String, int> dismissed; // key → وقت الإخفاء (ms)
  final Set<InsightKind> disabled;
  const AssistantState({this.dismissed = const {}, this.disabled = const {}});

  static const snooze = Duration(days: 14);

  bool hidden(Insight i, DateTime now) {
    if (disabled.contains(i.kind)) return true;
    final t = dismissed[i.key];
    return t != null && now.difference(DateTime.fromMillisecondsSinceEpoch(t)) < snooze;
  }

  AssistantState dismiss(String key, DateTime now) {
    // تنظيف القديم حتى لا يكبر الملف
    final m = {
      for (final e in dismissed.entries)
        if (now.difference(DateTime.fromMillisecondsSinceEpoch(e.value)) < snooze) e.key: e.value,
      key: now.millisecondsSinceEpoch,
    };
    return AssistantState(dismissed: m, disabled: disabled);
  }

  AssistantState toggle(InsightKind k, bool on) =>
      AssistantState(dismissed: dismissed, disabled: on ? ({...disabled}..remove(k)) : {...disabled, k});

  Map<String, dynamic> toJson() => {'d': dismissed, 'x': disabled.map((e) => e.name).toList()};
  factory AssistantState.fromJson(Map<String, dynamic> j) => AssistantState(
        dismissed: (j['d'] as Map? ?? {}).map((k, v) => MapEntry(k as String, (v as num).toInt())),
        disabled: {for (final n in (j['x'] as List? ?? [])) if (InsightKind.values.asNameMap()[n] != null) InsightKind.values.byName(n as String)},
      );
}

List<Insight> visibleInsights(List<Insight> all, AssistantState s, DateTime now) => all.where((i) => !s.hidden(i, now)).toList();
