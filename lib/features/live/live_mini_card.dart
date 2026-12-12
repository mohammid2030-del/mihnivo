import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/live.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import 'live_screen.dart';

/// بطاقة مختصرة للدوام المباشر تفتح الشاشة الكاملة.
class LiveMiniCard extends ConsumerWidget {
  const LiveMiniCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const [];
    final open = ref.read(attendanceProvider.notifier).openRecord;
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    if (pattern == null) return const SizedBox.shrink();
    final s = open == null ? null : liveState(open, pattern, salary, now, records: records);

    return GlassCard(
      radius: 22,
      color: AppColors.blue.withAlpha(s == null ? 18 : 34),
      borderColor: AppColors.blue.withAlpha(90),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LiveScreen())),
      child: Row(children: [
        SizedBox(
          width: 56,
          height: 56,
          child: ProgressRing(
            progress: s?.progress ?? 0,
            size: 56,
            child: Icon(s == null ? Icons.play_arrow_rounded : (s.record.onBreak ? Icons.pause : Icons.timer_outlined), color: p.blueSoft, size: 22),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('الدوام المباشر', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text(
              s == null
                  ? 'سجّل حضورك وتابع دوامك لحظة بلحظة'
                  : (s.finished ? 'اكتمل دوامك · إضافي ${hms(s.overtime)}' : 'متبقي ${hms(s.remainingAt(now))} · ${(s.progress * 100).round()}%'),
              style: TextStyle(fontSize: 12, color: p.sub),
            ),
          ]),
        ),
        Icon(Icons.chevron_right, color: p.muted),
      ]),
    );
  }
}
