import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/ready.dart';
import '../../domain/sleep_stats.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../registry.dart';

/// حياتي: الاستعداد والنوم والرحلة.
class LifeHub extends ConsumerWidget {
  const LifeHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final c = ref.watch(readyProvider).valueOrNull ?? const ReadyConfig();
    final sleep = ref.watch(sleepProvider).valueOrNull ?? const <SleepRecord>[];
    final plan = pattern == null ? null : nextReadyPlan(pattern, c, now);
    final stats = sleepStats(sleep, now, Duration(minutes: c.sleep));
    final gaps = pattern == null ? const <ShiftGap>[] : shortGaps(pattern, now, c.minGapHours, days: 7);
    final step = plan?.nextStep(now);

    return GlowBackground(
      color: AppColors.violet,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
          children: [
            const ScreenHeader(title: 'حياتي', subtitle: 'قبل الدوام وبعده', back: false),
            const SizedBox(height: 14),
            if (plan != null && step != null)
              GlassCard(
                radius: 24,
                onTap: () => openFeature(context, ref, featureById('ready')),
                child: Row(children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(color: AppColors.amber.withAlpha(36), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.alarm, color: AppColors.amber),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('الخطوة القادمة', style: TextStyle(fontSize: 12, color: p.muted)),
                      Text('${step.label} · ${timeLabel(plan.times[step]!)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text('اخرج الساعة ${timeLabel(plan.times[ReadyStep.leave]!)} لمناوبة ${timeLabel(plan.shift.start)}',
                          style: TextStyle(fontSize: 12, color: p.sub)),
                    ]),
                  ),
                ]),
              ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: GlassCard(
                  radius: 20,
                  onTap: () => openFeature(context, ref, featureById('sleep')),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('متوسط نومك', style: TextStyle(fontSize: 12, color: p.muted)),
                    Text(stats.loggedDays == 0 ? '—' : '${hoursLabel(stats.average)} س', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                    Text(stats.loggedDays == 0 ? 'سجّل نومك' : 'آخر 7 أيام', style: TextStyle(fontSize: 11, color: p.sub)),
                  ]),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassCard(
                  radius: 20,
                  onTap: () => openFeature(context, ref, featureById('sleep')),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('فترات قصيرة', style: TextStyle(fontSize: 12, color: p.muted)),
                    Text('${gaps.length}', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: gaps.isEmpty ? p.text : AppColors.amber)),
                    Text('بين المناوبات هذا الأسبوع', style: TextStyle(fontSize: 11, color: p.sub)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            FeatureGrid(items: [for (final f in features) if (f.hub == Hub.life) f]),
          ],
        ),
      ),
    );
  }
}
