import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/payroll.dart';
import '../../domain/prayer.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../prayer/prayer_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = watchNow(ref);
    final profile = ref.watch(profileProvider).valueOrNull;
    final pattern = profile?.pattern;
    if (pattern == null) return const SizedBox.shrink();
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final open = ref.read(attendanceProvider.notifier).openRecord;

    final cur = currentShift(pattern, now);
    final next = nextShift(pattern, now);
    final greeting = now.hour < 12 ? 'صباح الخير' : 'مساء الخير';
    final name = profile!.name.isEmpty ? '' : '، ${profile.name}';

    // ---- الحالة ----
    final (statusText, statusColor) = open != null
        ? ('في الدوام الآن', AppColors.green)
        : cur != null
            ? ('وقت دوامك الآن', AppColors.amber)
            : ('خارج الدوام', AppColors.titanium);

    // ---- الحلقة ----
    String ringLabel;
    String ringValue;
    double progress;
    if (cur != null) {
      ringLabel = 'متبقي';
      ringValue = hms(cur.end.difference(now));
      progress = now.difference(cur.start).inSeconds / cur.length.inSeconds;
    } else if (next != null) {
      ringLabel = 'يبدأ بعد';
      ringValue = countdown(next.start.difference(now));
      progress = 0;
    } else {
      ringLabel = 'لا يوجد دوام';
      ringValue = '—';
      progress = 0;
    }
    final shownShift = cur ?? next;

    // ---- ساعات الأسبوع ----
    final ws = weekStart(now);
    final perDay = List<Duration>.filled(7, Duration.zero);
    for (final r in records) {
      final i = daysBetween(ws, r.checkIn);
      if (i >= 0 && i < 7) perDay[i] += r.workedUntil(now);
    }
    final weekTotal = perDay.fold(Duration.zero, (a, b) => a + b);
    final weekScheduled = scheduledBetween(pattern, ws, ws.add(const Duration(days: 7)));
    final todayIdx = daysBetween(ws, now);
    final offDay = nextOffDay(pattern, now);

    // ---- الصلاة والراتب ----
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final np = nextPrayer(now, prefs.city);
    final prayerShift = cur ?? next;
    final prayerInShift = prayerShift != null && !np.time.isBefore(prayerShift.start) && !np.time.isAfter(prayerShift.end);
    final salaryCfg = ref.watch(salaryProvider).valueOrNull?.config;
    final payday = salaryCfg == null ? null : nextPayday(now, salaryCfg.payday);

    return Stack(children: [
      const Positioned(top: -140, left: -90, child: Glow(color: Color(0x4D3D8BFF))),
      SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(fullDate(now), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                  Text('$greeting$name', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                ]),
              ),
              Pill(statusText, color: statusColor, dot: true),
            ]),
            const SizedBox(height: 14),

            // ---- بطاقة الدوام ----
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                ProgressRing(
                  progress: progress,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(ringLabel, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                    Text(
                      ringValue,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (shownShift != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: shownShift.kind.color.withAlpha(40), borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          cur != null ? 'مناوبة ${shownShift.kind.label}' : 'القادمة: ${shownShift.kind.label}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.blueSoft),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${timeLabel(shownShift.start)} – ${timeLabel(shownShift.end)}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      open != null ? 'سجّلت الحضور ${timeLabel(open.checkIn)}' : 'لم تسجّل الحضور بعد',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 44,
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          backgroundColor: open != null ? const Color(0xFF1E2C4A) : AppColors.blue,
                        ),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          ref.read(attendanceProvider.notifier).toggle();
                        },
                        child: Text(open != null ? 'تسجيل الانصراف' : 'تسجيل الحضور', style: const TextStyle(fontSize: 14)),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),

            // ---- المناوبة القادمة ----
            if (next != null)
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: next.kind.color.withAlpha(36), borderRadius: BorderRadius.circular(14)),
                    child: Icon(
                      next.kind == ShiftKind.night ? Icons.nightlight_round : Icons.wb_sunny_outlined,
                      color: next.kind.color,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('المناوبة القادمة', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      Text(
                        '${weekdayName(next.start)} · ${timeLabel(next.start)} – ${timeLabel(next.end)}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                  Text(
                    'بعد ${next.start.difference(now).inHours} س',
                    style: const TextStyle(fontSize: 11, color: AppColors.titanium),
                  ),
                ]),
              ),
            const SizedBox(height: 12),

            // ---- الصلاة القادمة + الراتب ----
            Row(children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrayerScreen())),
                  child: GlassCard(
                    radius: 20,
                    padding: const EdgeInsets.all(14),
                    color: const Color(0x1434D399),
                    borderColor: const Color(0x3D34D399),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('صلاة ${np.prayer.label}', style: const TextStyle(fontSize: 12, color: Color(0xFFA7F3D0))),
                      const SizedBox(height: 4),
                      Text(timeLabel(np.time), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                      Text(
                        prayerInShift ? 'أثناء دوامك' : 'بعد ${countdown(np.time.difference(now))}',
                        style: const TextStyle(fontSize: 11, color: AppColors.greenSoft),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassCard(
                  radius: 20,
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('نزول الراتب', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      payday == null ? '—' : '${daysBetween(now, payday)} يوم',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      payday == null ? 'أضف راتبك من تبويب الراتب' : dayMonth(payday),
                      style: const TextStyle(fontSize: 11, color: AppColors.titanium),
                    ),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 12),

            // ---- ساعات الأسبوع ----
            GlassCard(
              child: Column(children: [
                Row(children: [
                  const Expanded(child: Text('ساعات هذا الأسبوع', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                  Text(
                    '${hoursLabel(weekTotal)} / ${hoursLabel(weekScheduled)} س',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  height: 70,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Container(
                            width: 24,
                            height: (4 + perDay[i].inMinutes / 60 / 12 * 44).clamp(4, 48).toDouble(),
                            decoration: BoxDecoration(
                              color: i == todayIdx ? AppColors.blue : const Color(0x73C9CED6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(shortDaysFromSunday[i], style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),

            // ---- تنبيه ذكي ----
            GlassCard(
              color: const Color(0x1A3D8BFF),
              borderColor: const Color(0x473D8BFF),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.auto_awesome, size: 20, color: AppColors.blueSoft),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    weekTotal > const Duration(hours: 48)
                        ? 'تجاوزت 48 ساعة هذا الأسبوع. خذ قسطًا كافيًا من الراحة.'
                        : offDay != null
                            ? 'يوم راحتك القادم: ${fullDate(offDay)}.'
                            : 'استمر، أنت ملتزم هذا الأسبوع.',
                    style: const TextStyle(fontSize: 13, height: 1.6, color: Color(0xFFD6E4FF)),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    ]);
  }
}
