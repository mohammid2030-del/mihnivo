import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../domain/leave_optimizer.dart';
import '../../domain/live.dart';
import '../../domain/payroll.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../assistant/assistant_screen.dart';
import '../geo/geo_banner.dart';
import '../leaves/leaves_screen.dart';
import '../live/live_screen.dart';
import '../../core/country.dart';

// الاقتراحات تُحسب مرة لكل يوم/تغيير بدل كل ثانية.
Object? _ideasKey;
List<LeaveIdea> _ideas = const [];
List<LeaveIdea> _cachedIdeas(WorkPattern p, DateTime now, LeavesState? leaves) {
  final key = (p, dateOnly(now), leaves);
  if (key != _ideasKey) {
    _ideasKey = key;
    _ideas = bestLeaveIdeas(p, now, alreadyOff: leaves?.isOnLeave, horizonDays: 60);
  }
  return _ideas;
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final profile = ref.watch(profileProvider).valueOrNull;
    final pattern = profile?.pattern;
    if (pattern == null) return const SizedBox.shrink();
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final open = ref.read(attendanceProvider.notifier).openRecord;
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final leaves = ref.watch(leavesProvider).valueOrNull;
    final hide = prefs.hideHome;

    final cur = currentShift(pattern, now);
    final next = nextShift(pattern, now);
    final shown = cur ?? next;

    // الحالة
    final (statusText, statusColor) = open != null
        ? ('في الدوام الآن', AppColors.green)
        : cur != null
            ? ('وقت دوامك الآن', AppColors.amber)
            : ('خارج الدوام', p.sub);

    // الحلقة
    final live = open == null ? null : liveState(open, pattern, salary, now, records: records);
    String ringLabel = 'لا يوجد دوام', ringValue = '—';
    double progress = 0;
    if (live != null) {
      ringLabel = open!.onBreak ? 'استراحة' : (live.finished ? 'إضافي' : 'متبقي');
      ringValue = live.finished ? hms(live.overtime) : hms(live.remainingAt(now));
      progress = live.progress;
    } else if (cur != null) {
      ringLabel = 'متبقي';
      ringValue = hms(cur.end.difference(now));
      progress = now.difference(cur.start).inSeconds / cur.length.inSeconds;
    } else if (next != null) {
      ringLabel = 'يبدأ بعد';
      ringValue = countdown(next.start.difference(now));
    }

    // الراتب
    final payday = salary == null ? null : nextPayday(now, salary.payday);
    final prevPayday = salary == null ? null : previousPayday(now, salary.payday);
    final cycleProgress = payday == null || prevPayday == null
        ? 0.0
        : (daysBetween(prevPayday, now) / daysBetween(prevPayday, payday).clamp(1, 62)).clamp(0.0, 1.0).toDouble();
    var todayWorked = Duration.zero;
    for (final r in records) {
      if (dateOnly(r.checkIn) == dateOnly(now)) todayWorked += r.workedUntil(now);
    }
    final todayIncome = salary == null ? null : todayWorked.inSeconds / 3600 * salary.hourlyActual;

    // ساعات الأسبوع
    final ws = weekStart(now);
    final perDay = List<Duration>.filled(7, Duration.zero);
    for (final r in records) {
      final i = daysBetween(ws, r.checkIn);
      if (i >= 0 && i < 7) perDay[i] += r.workedUntil(now);
    }
    final weekTotal = perDay.fold(Duration.zero, (a, b) => a + b);
    final weekScheduled = scheduledBetween(pattern, ws, ws.add(const Duration(days: 7)));
    final todayIdx = daysBetween(ws, now);

    // اقتراح ذكي
    final insights = ref.watch(insightsProvider);
    final ideas = _cachedIdeas(pattern, now, leaves);
    final String tip;
    if (weekTotal > const Duration(hours: 48)) {
      tip = 'تجاوزت 48 ساعة هذا الأسبوع. خذ قسطًا كافيًا من الراحة.';
    } else if (ideas.isNotEmpty) {
      final i = ideas.first;
      tip = 'اقتراح: إجازة ${i.leaveDays == 1 ? 'يوم واحد' : '${i.leaveDays} أيام'} (${dayMonth(i.leaveStart)}) تمنحك ${i.restDays} أيام راحة متصلة.';
    } else {
      tip = 'استمر، أنت ملتزم هذا الأسبوع.';
    }

    final name = profile!.name;
    final greeting = name.isEmpty ? 'أهلًا' : 'أهلًا، $name';

    final sections = <String, Widget? Function()>{
      'pay': () =>
            Row(children: [
              Expanded(
                child: GlassCard(
                  radius: 20,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  onTap: () => onOpenTab(2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('نزول الراتب بعد', style: TextStyle(fontSize: 12, color: p.muted)),
                    const SizedBox(height: 4),
                    Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Text(payday == null ? '—' : '${daysBetween(now, payday)}',
                          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Text('يوم', style: TextStyle(fontSize: 13, color: p.sub)),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(value: cycleProgress, minHeight: 6, backgroundColor: p.track, color: p.sub),
                    ),
                  ]),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassCard(
                  radius: 20,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  onTap: () => onOpenTab(2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('دخلك اليوم (تقديري)', style: TextStyle(fontSize: 12, color: p.muted)),
                    const SizedBox(height: 4),
                    Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            todayIncome == null ? '—' : (hide ? '••••' : money(todayIncome)),
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('${activeCountry.currency}', style: TextStyle(fontSize: 13, color: p.sub)),
                    ]),
                    Text(salary == null ? 'أضف راتبك من تبويب الراتب' : 'يزيد مع كل دقيقة عمل',
                        style: TextStyle(fontSize: 11, color: p.greenSoft)),
                  ]),
                ),
              ),
            ]),
      'next': () => next == null
          ? null
          :
              GlassCard(
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                onTap: () => onOpenTab(1),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: next.kind.color.withAlpha(36), borderRadius: BorderRadius.circular(14)),
                    child: Icon(next.kind == ShiftKind.night ? Icons.nightlight_round : Icons.wb_sunny_outlined,
                        color: next.kind.color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('المناوبة القادمة · ${weekdayName(next.start)}', style: TextStyle(fontSize: 12, color: p.muted)),
                      Text('${next.kind.label} ${timeLabel(next.start)} – ${timeLabel(next.end)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(8)),
                    child: Text('بعد ${next.start.difference(now).inHours} س', style: TextStyle(fontSize: 11, color: p.sub)),
                  ),
                ]),
              ),
      'week': () =>
            GlassCard(
              radius: 20,
              child: Column(children: [
                Row(children: [
                  const Expanded(child: Text('ساعات هذا الأسبوع', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                  Text('${hoursLabel(weekTotal)} من ${hoursLabel(weekScheduled)} ساعة', style: TextStyle(fontSize: 12, color: p.muted)),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  height: 72,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            width: 26,
                            height: (4 + perDay[i].inMinutes / 60 / 12 * 46).clamp(4, 50).toDouble(),
                            decoration: BoxDecoration(
                              color: i == todayIdx ? AppColors.blue : (perDay[i] > const Duration(hours: 8) ? p.sub : p.barIdle),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(shortDaysFromSunday[i], style: TextStyle(fontSize: 11, color: p.muted)),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
      'tip': () =>
            GlassCard(
              radius: 20,
              color: AppColors.blue.withAlpha(26),
              borderColor: AppColors.blue.withAlpha(72),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => insights.isEmpty ? const LeavesScreen() : const AssistantScreen())),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.auto_awesome, size: 20, color: p.blueSoft),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (insights.isNotEmpty)
                      Text(insights.first.title,
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.dark ? Colors.white : const Color(0xFF13284F))),
                    Text(insights.isEmpty ? tip : insights.first.body,
                        style: TextStyle(fontSize: 13, height: 1.6, color: p.dark ? const Color(0xFFD6E4FF) : const Color(0xFF1E3A6E))),
                    if (insights.length > 1)
                      Text('+${insights.length - 1} ${insights.length == 2 ? 'توصية أخرى' : 'توصيات أخرى'}',
                          style: TextStyle(fontSize: 12, color: p.blueSoft, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
    };
    final hidden = prefs.homeHidden.toSet();
    final ordered = [
      for (final id in prefs.homeOrder)
        if (!hidden.contains(id)) sections[id]?.call(),
    ].whereType<Widget>().toList();

    return GlowBackground(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(fullDate(now), style: TextStyle(fontSize: 13, color: p.muted)),
                  Text(greeting, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                ]),
              ),
              Pill(statusText, color: statusColor, dot: true),
            ]),
            const GeoBanner(),
            if (live != null && live.forgotCheckout(now)) ...[
              const SizedBox(height: 12),
              GlassCard(
                radius: 20,
                color: AppColors.amber.withAlpha(26),
                borderColor: AppColors.amber.withAlpha(90),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LiveScreen())),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('يبدو أنك نسيت تسجيل الانصراف (${fullDate(open!.checkIn)}). اضغط للتصحيح.',
                        style: TextStyle(fontSize: 13, color: p.amberSoft, height: 1.5)),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 14),

            // بطاقة الدوام (تفتح الدوام المباشر)
            GlassCard(
              padding: const EdgeInsets.all(18),
              radius: 24,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LiveScreen())),
              child: Row(children: [
                ProgressRing(
                  progress: progress,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(ringLabel, style: TextStyle(fontSize: 11, color: p.muted)),
                    Text(ringValue,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (shown != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: shown.kind.color.withAlpha(40), borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          cur != null ? 'مناوبة ${shown.kind.label}' : 'القادمة: ${shown.kind.label}',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.blueSoft),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('${timeLabel(shown.start)} – ${timeLabel(shown.end)}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ],
                    const SizedBox(height: 4),
                    Text(open != null ? 'سجّلت الحضور ${timeLabel(open.checkIn)}' : 'لم تسجّل الحضور بعد',
                        style: TextStyle(fontSize: 12, color: p.muted)),
                    const SizedBox(height: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        backgroundColor: open != null ? (p.dark ? const Color(0xFF1E2C4A) : const Color(0xFF0E1A33)) : AppColors.blue,
                      ),
                      onPressed: () => checkInOrOut(context, ref),
                      child: Text(open != null ? 'تسجيل الانصراف' : 'تسجيل الحضور', style: const TextStyle(fontSize: 14)),
                    ),
                  ]),
                ),
              ]),
            ),
            for (final w in ordered) ...[const SizedBox(height: 12), w],
          ],
        ),
      ),
    );
  }
}
