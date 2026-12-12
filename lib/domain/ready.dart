import '../data/models.dart';
import 'schedule.dart';

/// إعدادات «استعد لدوامك» (بالدقائق).
class ReadyConfig {
  final int sleep;
  final int prep;
  final int breakfast;
  final int commute;
  final int buffer;
  final int minGapHours; // أقل فترة مقبولة بين مناوبتين
  final bool notify;
  const ReadyConfig({
    this.sleep = 7 * 60,
    this.prep = 30,
    this.breakfast = 20,
    this.commute = 30,
    this.buffer = 10,
    this.minGapHours = 11,
    this.notify = true,
  });

  ReadyConfig copyWith({int? sleep, int? prep, int? breakfast, int? commute, int? buffer, int? minGapHours, bool? notify}) => ReadyConfig(
        sleep: sleep ?? this.sleep,
        prep: prep ?? this.prep,
        breakfast: breakfast ?? this.breakfast,
        commute: commute ?? this.commute,
        buffer: buffer ?? this.buffer,
        minGapHours: minGapHours ?? this.minGapHours,
        notify: notify ?? this.notify,
      );

  Map<String, dynamic> toJson() =>
      {'s': sleep, 'p': prep, 'b': breakfast, 'c': commute, 'x': buffer, 'g': minGapHours, 'n': notify};
  factory ReadyConfig.fromJson(Map<String, dynamic> j) => ReadyConfig(
        sleep: j['s'] as int? ?? 420,
        prep: j['p'] as int? ?? 30,
        breakfast: j['b'] as int? ?? 20,
        commute: j['c'] as int? ?? 30,
        buffer: j['x'] as int? ?? 10,
        minGapHours: j['g'] as int? ?? 11,
        notify: j['n'] as bool? ?? true,
      );
}

enum ReadyStep { sleep, wake, prep, breakfast, leave, arrive, shiftStart }

extension ReadyStepX on ReadyStep {
  String get label => switch (this) {
        ReadyStep.sleep => 'موعد النوم',
        ReadyStep.wake => 'الاستيقاظ',
        ReadyStep.prep => 'بدء الاستعداد',
        ReadyStep.breakfast => 'الإفطار',
        ReadyStep.leave => 'الخروج من المنزل',
        ReadyStep.arrive => 'الوصول المتوقع',
        ReadyStep.shiftStart => 'بداية الدوام',
      };
}

class ReadyPlan {
  final ShiftInstance shift;
  final Map<ReadyStep, DateTime> times;
  final Duration? restBefore; // الوقت المتاح بين نهاية المناوبة السابقة والنوم
  final bool sleepCut; // النوم المطلوب لا يتسع بعد المناوبة السابقة
  const ReadyPlan(this.shift, this.times, this.restBefore, this.sleepCut);

  /// المرحلة الحالية (أول مرحلة لم يأتِ وقتها بعد).
  ReadyStep? nextStep(DateTime now) {
    for (final s in ReadyStep.values) {
      if (times[s]!.isAfter(now)) return s;
    }
    return null;
  }
}

/// يحسب الخطة عكسيًا من بداية المناوبة:
/// الوصول = البداية − الاحتياطي، الخروج = الوصول − الطريق،
/// الإفطار = الخروج − مدة الإفطار، الاستيقاظ = الإفطار − الاستعداد، النوم = الاستيقاظ − مدة النوم.
ReadyPlan readyPlan(ShiftInstance shift, ReadyConfig c, {ShiftInstance? previous}) {
  final arrive = shift.start.subtract(Duration(minutes: c.buffer));
  final leave = arrive.subtract(Duration(minutes: c.commute));
  final breakfast = leave.subtract(Duration(minutes: c.breakfast));
  final prep = breakfast.subtract(Duration(minutes: c.prep));
  // الافتراضي: تصحى وقت بدء الاستعداد، وتنام قبله بمدة النوم.
  var wake = prep;
  var sleep = wake.subtract(Duration(minutes: c.sleep));
  // للمناوبات النهارية والمسائية: إذا وقع النوم المحسوب في النهار (2 ص – 8 م)
  // نقترح نومًا ليليًا طبيعيًا يبدأ 11 م وينتهي قبل موعد الاستعداد.
  final isNight = shift.kind == ShiftKind.night || shift.start.hour >= 19 || shift.start.hour < 4;
  if (!isNight && sleep.hour >= 2 && sleep.hour < 20) {
    final nightStart = DateTime(prep.year, prep.month, prep.day).subtract(const Duration(hours: 1));
    final nightEnd = nightStart.add(Duration(minutes: c.sleep));
    if (!nightEnd.isAfter(prep)) {
      sleep = nightStart;
      wake = nightEnd;
    }
  }
  Duration? restBefore;
  var cut = false;
  if (previous != null) {
    // الوقت من نهاية المناوبة السابقة + الطريق حتى الاستيقاظ
    final home = previous.end.add(Duration(minutes: c.commute));
    restBefore = wake.difference(home);
    cut = home.isAfter(sleep);
  }
  return ReadyPlan(shift, {
    ReadyStep.sleep: sleep,
    ReadyStep.wake: wake,
    ReadyStep.prep: prep,
    ReadyStep.breakfast: breakfast,
    ReadyStep.leave: leave,
    ReadyStep.arrive: arrive,
    ReadyStep.shiftStart: shift.start,
  }, restBefore, cut);
}

/// المناوبة السابقة لمناوبة معيّنة (خلال 3 أيام قبلها).
ShiftInstance? previousShift(WorkPattern p, ShiftInstance s) {
  for (var i = 1; i <= 3; i++) {
    final cand = instanceOn(p, s.day.subtract(Duration(days: i)));
    if (cand == null) continue;
    if (!cand.end.isAfter(s.start)) return cand;
  }
  return null;
}

/// خطة المناوبة القادمة (التي لم تبدأ بعد).
ReadyPlan? nextReadyPlan(WorkPattern p, ReadyConfig c, DateTime now) {
  final next = nextShift(p, now);
  if (next == null) return null;
  return readyPlan(next, c, previous: previousShift(p, next));
}

class ShiftGap {
  final ShiftInstance from;
  final ShiftInstance to;
  const ShiftGap(this.from, this.to);
  Duration get gap => to.start.difference(from.end);
}

/// الفترات القصيرة بين المناوبات خلال الأيام القادمة.
List<ShiftGap> shortGaps(WorkPattern p, DateTime from, int minGapHours, {int days = 21}) {
  final shifts = <ShiftInstance>[];
  for (var i = -1; i < days; i++) {
    final s = instanceOn(p, DateTime(from.year, from.month, from.day).add(Duration(days: i)));
    if (s != null) shifts.add(s);
  }
  final out = <ShiftGap>[];
  for (var i = 1; i < shifts.length; i++) {
    final g = ShiftGap(shifts[i - 1], shifts[i]);
    if (g.gap < Duration(hours: minGapHours) && shifts[i].start.isAfter(from)) out.add(g);
  }
  return out;
}
