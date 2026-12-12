import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/extra_models.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/assistant.dart';
import 'package:mihnivo/domain/balance.dart';
import 'package:mihnivo/domain/goals.dart';
import 'package:mihnivo/domain/journal.dart';
import 'package:mihnivo/domain/life.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/services/notifications.dart';

void main() {
  // الأحد 4 يناير 2026، دوام ثابت الأحد–الخميس 8–4
  final fixed = WorkPattern.fixedDefault();
  final sun = DateTime(2026, 1, 4);
  // نمط 8 ساعات: صباحي يومين، مسائي يومين، ليلي يومين، راحة يومين، يبدأ الأحد
  final rot = WorkPattern.rotating8h(sun);

  PersonalEvent ev(String id, DateTime s, Duration len, {EventKind k = EventKind.appointment, bool allDay = false}) =>
      PersonalEvent(id: id, title: id, kind: k, start: s, end: allDay ? s : s.add(len), allDay: allDay);

  group('حياتك خارج الدوام', () {
    test('التعارض مع الدوام', () {
      final events = [
        ev('في الدوام', sun.add(const Duration(hours: 10)), const Duration(hours: 1)),
        ev('بعد الدوام', sun.add(const Duration(hours: 17)), const Duration(hours: 1)),
        ev('يوم الجمعة', DateTime(2026, 1, 9, 10), const Duration(hours: 1)),
        ev('عطلة', DateTime(2026, 1, 6), Duration.zero, k: EventKind.vacation, allDay: true),
        ev('وقت حر', sun.add(const Duration(hours: 9)), const Duration(hours: 1), k: EventKind.free),
        ev('مهمة', sun.add(const Duration(hours: 9)), const Duration(hours: 1), k: EventKind.task),
      ];
      final c = conflicts(fixed, events, sun, days: 14);
      expect(c.map((e) => e.event.id).toList(), ['في الدوام', 'عطلة']);
    });

    test('الإجازة المسجلة تلغي التعارض', () {
      final events = [ev('في الدوام', sun.add(const Duration(hours: 10)), const Duration(hours: 1))];
      expect(conflicts(fixed, events, sun, isOff: (d) => d == sun), isEmpty);
    });

    test('المناوبة الليلية الممتدة لليوم التالي', () {
      // ليلية تبدأ الخميس 8 يناير 11 مساءً وتنتهي الجمعة 7 صباحًا
      final events = [ev('فجر الجمعة', DateTime(2026, 1, 9, 5), const Duration(hours: 1))];
      final c = conflicts(rot, events, sun, days: 14);
      expect(c.length, 1);
      expect(c.first.shift.kind, ShiftKind.night);
    });

    test('أوقات مقترحة تتجنب الدوام والمواعيد', () {
      final now = sun.add(const Duration(hours: 6));
      final slots = freeSlots(fixed, [ev('عشاء', sun.add(const Duration(hours: 19)), const Duration(hours: 1))], now, days: 1);
      // اليقظة 9–22، الدوام 8–4 مع ساعة هامش → متاح 5–7 مساءً و8–10 مساءً
      expect(slots.map((s) => '${s.start.hour}-${s.end.hour}').toList(), ['17-19', '20-22']);
    });

    test('يوم الراحة كامل', () {
      final fri = DateTime(2026, 1, 9);
      final slots = freeSlots(fixed, const [], fri, days: 1);
      expect(slots.single.length, const Duration(hours: 13));
    });

    test('الحفظ والاستعادة', () {
      final s = LifeState(events: [ev('a', sun, Duration.zero, allDay: true, k: EventKind.family)]);
      final b = LifeState.fromJson(s.toJson());
      expect(b.events.single.kind, EventKind.family);
      expect(b.events.single.allDay, isTrue);
      expect(b.events.single.coversDay(sun), isTrue);
      expect(b.events.single.coversDay(sun.add(const Duration(days: 1))), isFalse);
    });
  });

  group('مؤشر التوازن', () {
    test('دوام ثابت 40 ساعة بلا إضافي ولا ليل = متوازن، والنوم لا يُفترض', () {
      final r = balanceReport(pattern: fixed, records: const [], sleep: const [], now: DateTime(2026, 2, 1, 12));
      expect(r.hoursFromSchedule, isTrue);
      expect(r.weeklyAvg, const Duration(hours: 40));
      expect(r.maxStreak, 5);
      expect(r.nights, 0);
      expect(r.score, 100);
      expect(r.components.any((c) => c.id == 'sleep'), isFalse);
      expect(r.excluded, isNotEmpty);
    });

    test('المناوبات الدوارة: الليل والراحة القصيرة تخفض المؤشر', () {
      final r = balanceReport(pattern: rot, records: const [], sleep: const [], now: DateTime(2026, 2, 1, 12));
      expect(r.nights, 6); // 28 يومًا = 3.5 دورة، والنصف الأخير صباحي ومسائي
      expect(r.maxStreak, 6);
      // من الصباحي (ينتهي 3 م) إلى المسائي (يبدأ 3 م اليوم التالي) = 24 ساعة؛ من المسائي (11 م) إلى الليلي (11 م التالي) = 24؛ لا راحة قصيرة
      expect(r.shortRest, 0);
      expect(r.score, lessThan(100));
    });

    test('النوم يدخل عند تسجيل 3 ليالٍ', () {
      final now = DateTime(2026, 2, 1, 12);
      final sleep = [
        for (var i = 1; i <= 3; i++)
          SleepRecord(id: i, start: now.subtract(Duration(days: i, hours: 4)), end: now.subtract(Duration(days: i - 1, hours: 23))),
      ];
      final r = balanceReport(pattern: fixed, records: const [], sleep: sleep, now: now);
      final c = r.components.firstWhere((c) => c.id == 'sleep');
      expect(c.max, 20);
      expect(c.points, 0); // 5 ساعات = هدف 7 − 2
    });

    test('الخطية', () {
      expect(linear(40, 40, 60, 25), 25);
      expect(linear(50, 40, 60, 25), 12.5);
      expect(linear(70, 40, 60, 25), 0);
      expect(linear(6, 7, 5, 20), 10);
    });
  });

  group('الأهداف', () {
    final created = DateTime(2026, 1, 1);
    test('تقدم المراحل', () {
      final g = Goal(id: '1', title: 't', type: GoalType.course, created: created, milestones: const [
        Milestone('a', done: true),
        Milestone('b'),
        Milestone('c'),
        Milestone('d', done: true),
      ]);
      expect(goalProgress(g, const GoalMetrics()), 0.5);
      expect(goalProgress(g.copyWith(achievedAt: created), const GoalMetrics()), 1);
    });

    test('تقدم الأهداف المرتبطة من نقطة البداية', () {
      final g = Goal(id: '1', title: 't', type: GoalType.saving, created: created, targetValue: 20000, startValue: 5000);
      expect(goalProgress(g, const GoalMetrics(saved: 12500)), 0.5);
      expect(goalProgress(g, const GoalMetrics(saved: 25000)), 1);
      expect(goalProgress(g, const GoalMetrics(saved: 1000)), 0);
      expect(goalProgress(g, const GoalMetrics()), 0);
    });

    test('التأخر عن الجدول والأيام المتبقية', () {
      final g = Goal(id: '1', title: 't', type: GoalType.skill, created: created, target: DateTime(2026, 1, 11), milestones: const [Milestone('a')]);
      final now = DateTime(2026, 1, 9);
      expect(daysLeft(g, now), 2);
      expect(behindSchedule(g, const GoalMetrics(), now), isTrue);
    });

    test('الحفظ والاستعادة', () {
      final g = Goal(id: '1', title: 't', type: GoalType.salary, created: created, target: DateTime(2027), targetValue: 20000, startValue: 15000,
          milestones: [Milestone('x', done: true, doneAt: created)]);
      final b = GoalsState.fromJson(GoalsState(goals: [g]).toJson()).goals.single;
      expect(b.type, GoalType.salary);
      expect(b.targetValue, 20000);
      expect(b.milestones.single.doneAt, created);
      expect(b.achieved, isFalse);
    });
  });

  group('اليوميات', () {
    final entries = [
      JournalEntry(id: 1, day: DateTime(2026, 1, 5), category: JournalCategory.meeting, title: 'اجتماع الإدارة', body: 'مناقشة الميزانية'),
      JournalEntry(id: 2, day: DateTime(2026, 1, 10), category: JournalCategory.achievement, title: 'إنجاز', body: 'إنهاء المشروع قبل موعده'),
      JournalEntry(id: 3, day: DateTime(2026, 2, 1), category: JournalCategory.idea, title: 'فكرة', body: 'أتمتة التقارير'),
    ];

    test('البحث يتجاهل الهمزات والتاء المربوطة والتشكيل', () {
      expect(filterJournal(entries, query: 'الاداره').map((e) => e.id), [1]);
      expect(filterJournal(entries, query: 'مَوْعِده').map((e) => e.id), [2]);
      expect(filterJournal(entries, query: 'فكرة أو').map((e) => e.id), [3]); // يطابق اسم التصنيف
    });

    test('التصفية بالتصنيف والتاريخ والترتيب الأحدث أولًا', () {
      expect(filterJournal(entries).map((e) => e.id), [3, 2, 1]);
      expect(filterJournal(entries, categories: {JournalCategory.meeting, JournalCategory.idea}).map((e) => e.id), [3, 1]);
      expect(filterJournal(entries, from: DateTime(2026, 1, 6), to: DateTime(2026, 1, 31)).map((e) => e.id), [2]);
    });

    test('صف قاعدة البيانات', () {
      final e = JournalEntry(day: DateTime(2026, 3, 1, 15), category: JournalCategory.event, title: 'ت', body: 'ب', mood: 4,
          attachments: const [JournalAttachment('x', 'صورة.jpg', 'jpg')]);
      final row = e.toRow();
      expect(row.containsKey('id'), isFalse);
      final b = JournalEntry.fromRow({...row, 'id': 7});
      expect(b.id, 7);
      expect(b.day, DateTime(2026, 3, 1));
      expect(b.attachments.single.isImage, isTrue);
      expect(b.mood, 4);
    });
  });

  group('المساعد الذكي', () {
    final now = DateTime(2026, 1, 15, 9); // خميس

    test('تعارض موعد وفرق راتب واقتراب العقد', () {
      final ins = buildInsights(AssistantInput(
        now: now,
        pattern: fixed,
        salary: const SalaryConfig(basic: 10000, housing: 2500, gosiMode: 1),
        received: const {'2025-12': 10000},
        events: [ev('موعد', DateTime(2026, 1, 18, 10), const Duration(hours: 1))],
        contractEnd: DateTime(2026, 2, 20),
      ));
      final keys = ins.map((i) => i.key.split(':').first).toList();
      expect(keys, containsAll(['conflict', 'diff', 'contract']));
      // الأولوية: التعارض أولًا
      expect(keys.first, 'conflict');
    });

    test('لا مقارنة بالشهر الماضي إذا كان سجل حضوره ناقصًا', () {
      // حضور كامل هذا الشهر بساعتين إضافيتين يوميًا، ويوم واحد فقط مسجل في الشهر الماضي
      final recs = [
        AttendanceRecord(id: 1, checkIn: DateTime(2025, 12, 1, 8), checkOut: DateTime(2025, 12, 1, 16)),
        for (var d = 1; d <= 14; d++)
          if (fixed.workdays.contains(DateTime(2026, 1, d).weekday))
            AttendanceRecord(id: 10 + d, checkIn: DateTime(2026, 1, d, 8), checkOut: DateTime(2026, 1, d, 18)),
      ];
      final ins = buildInsights(AssistantInput(now: now, pattern: fixed, records: recs));
      expect(ins.any((i) => i.key.startsWith('otup:')), isFalse);
      // بعد استكمال سجل ديسمبر تظهر المقارنة
      final full = [
        for (var d = 1; d <= 31; d++)
          if (fixed.workdays.contains(DateTime(2025, 12, d).weekday))
            AttendanceRecord(id: 100 + d, checkIn: DateTime(2025, 12, d, 8), checkOut: DateTime(2025, 12, d, 16)),
        ...recs.skip(1),
      ];
      expect(buildInsights(AssistantInput(now: now, pattern: fixed, records: full)).any((i) => i.key.startsWith('otup:')), isTrue);
    });

    test('أيام عمل متواصلة', () {
      final ins = buildInsights(AssistantInput(now: DateTime(2026, 1, 6, 9), pattern: rot));
      expect(ins.any((i) => i.key.startsWith('streak:')), isTrue);
    });

    test('هدف ادخاري قريب', () {
      final ins = buildInsights(AssistantInput(
        now: now,
        pattern: null,
        goals: [Goal(id: 'g', title: 'ادخار', type: GoalType.saving, created: DateTime(2025), targetValue: 10000, startValue: 0)],
        metrics: const GoalMetrics(saved: 8500),
      ));
      expect(ins.single.key, 'goalnear:g:8');
    });

    test('الإخفاء يمنع التكرار ويعود بعد أسبوعين أو بتغير المحتوى', () {
      const i = Insight('diff:2025-12:-500', InsightKind.salary, 70, 't', 'b');
      const changed = Insight('diff:2025-12:-800', InsightKind.salary, 70, 't', 'b');
      var st = const AssistantState().dismiss(i.key, now);
      expect(st.hidden(i, now.add(const Duration(days: 3))), isTrue);
      expect(st.hidden(changed, now), isFalse);
      expect(st.hidden(i, now.add(const Duration(days: 15))), isFalse);
      st = st.toggle(InsightKind.salary, false);
      expect(st.hidden(changed, now), isTrue);
      final back = AssistantState.fromJson(st.toJson());
      expect(back.disabled, {InsightKind.salary});
      expect(back.dismissed[i.key], now.millisecondsSinceEpoch);
    });

    test('أيام الإجازة', () {
      final off = leaveDayChecker(LeavesState(leaves: [Leave(id: 1, type: LeaveType.annual, start: DateTime(2026, 1, 5), days: 3)]));
      expect(off(DateTime(2026, 1, 7, 13)), isTrue);
      expect(off(DateTime(2026, 1, 8)), isFalse);
    });
  });

  test('تذكيرات المواعيد والأهداف', () {
    final now = DateTime(2026, 1, 1, 8);
    final r = personalReminders(
      LifeState(events: [
        ev('موعد', DateTime(2026, 1, 3, 10), const Duration(hours: 1)),
        ev('بعيد', DateTime(2026, 3, 1, 10), const Duration(hours: 1)),
        ev('منتهي', DateTime(2025, 12, 1, 10), const Duration(hours: 1)),
      ]),
      GoalsState(goals: [Goal(id: 'g', title: 'هدف', type: GoalType.skill, created: DateTime(2025), target: DateTime(2026, 1, 20))]),
      now,
    );
    expect(r.map((e) => e.$1).toList(), [DateTime(2026, 1, 3, 9), DateTime(2026, 1, 13, 10), DateTime(2026, 1, 20, 10)]);
  });
}
