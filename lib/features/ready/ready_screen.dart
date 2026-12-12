import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/ready.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class ReadyScreen extends ConsumerWidget {
  const ReadyScreen({super.key});

  static const _icons = {
    ReadyStep.sleep: Icons.bedtime_outlined,
    ReadyStep.wake: Icons.alarm,
    ReadyStep.prep: Icons.checkroom_outlined,
    ReadyStep.breakfast: Icons.free_breakfast_outlined,
    ReadyStep.leave: Icons.directions_car_outlined,
    ReadyStep.arrive: Icons.location_on_outlined,
    ReadyStep.shiftStart: Icons.work_outline,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final c = ref.watch(readyProvider).valueOrNull ?? const ReadyConfig();
    final n = ref.read(readyProvider.notifier);
    final plan = pattern == null ? null : nextReadyPlan(pattern, c, now);
    final current = plan?.nextStep(now);

    Widget stepper(String label, int value, int min, int max, int step, String Function(int) fmt, ReadyConfig Function(int) apply) => Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          IconButton(tooltip: 'إنقاص', onPressed: value > min ? () => n.save(apply(value - step)) : null, icon: const Icon(Icons.remove_circle_outline)),
          SizedBox(width: 64, child: Text(fmt(value), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
          IconButton(tooltip: 'زيادة', onPressed: value < max ? () => n.save(apply(value + step)) : null, icon: const Icon(Icons.add_circle_outline)),
        ]);
    String mins(int m) => '$m د';
    String hrs(int m) => '${hoursLabel(Duration(minutes: m))} س';

    return Scaffold(
      body: GlowBackground(
        color: AppColors.amber,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              ScreenHeader(
                title: 'استعد لدوامك',
                subtitle: plan == null ? null : 'لمناوبة ${weekdayName(plan.shift.start)} ${plan.shift.kind.label} ${timeLabel(plan.shift.start)}',
              ),
              const SizedBox(height: 14),
              if (plan == null)
                GlassCard(child: Text('لا توجد مناوبة قادمة خلال الشهر.', style: TextStyle(color: p.muted)))
              else ...[
                if (plan.sleepCut)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassCard(
                      radius: 18,
                      color: AppColors.amber.withAlpha(26),
                      borderColor: AppColors.amber.withAlpha(90),
                      child: Text(
                        'الفترة بعد مناوبتك السابقة لا تكفي لـ ${hoursLabel(Duration(minutes: c.sleep))} ساعات نوم. '
                        'المتاح تقريبًا ${hoursLabel(plan.restBefore!)} ساعة حتى موعد الاستيقاظ.',
                        style: TextStyle(fontSize: 13, height: 1.6, color: p.amberSoft),
                      ),
                    ),
                  ),
                GlassCard(
                  radius: 24,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(children: [
                    for (var i = 0; i < ReadyStep.values.length; i++)
                      Builder(builder: (_) {
                        final step = ReadyStep.values[i];
                        final t = plan.times[step]!;
                        final done = !t.isAfter(now);
                        final isCur = step == current;
                        final color = isCur ? AppColors.amber : (done ? p.muted : AppColors.blue);
                        return IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            SizedBox(
                              width: 36,
                              child: Column(children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 400),
                                  width: isCur ? 34 : 28,
                                  height: isCur ? 34 : 28,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: color.withAlpha(isCur ? 60 : 36),
                                    border: Border.all(color: color, width: isCur ? 2 : 1),
                                  ),
                                  child: Icon(done ? Icons.check : _icons[step], size: 15, color: color),
                                ),
                                if (i < ReadyStep.values.length - 1)
                                  Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: p.track)),
                              ]),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4, bottom: 16),
                                child: Row(children: [
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(step.label,
                                          style: TextStyle(fontSize: 14, fontWeight: isCur ? FontWeight.w700 : FontWeight.w500, color: done ? p.muted : p.text)),
                                      if (isCur)
                                        Text('بعد ${countdown(t.difference(now))}', style: TextStyle(fontSize: 11, color: p.amberSoft)),
                                    ]),
                                  ),
                                  Text('${weekdayName(t) == weekdayName(plan.shift.start) ? '' : '${weekdayName(t)} '}${timeLabel(t)}',
                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: done ? p.muted : p.text)),
                                ]),
                              ),
                            ),
                          ]),
                        );
                      }),
                  ]),
                ),
              ],
              const SectionLabel('أوقاتك'),
              GlassCard(
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Column(children: [
                  stepper('مدة النوم', c.sleep, 240, 600, 30, hrs, (v) => c.copyWith(sleep: v)),
                  stepper('الاستعداد الشخصي', c.prep, 0, 120, 5, mins, (v) => c.copyWith(prep: v)),
                  stepper('الإفطار', c.breakfast, 0, 90, 5, mins, (v) => c.copyWith(breakfast: v)),
                  stepper('الطريق إلى العمل', c.commute, 0, 180, 5, mins, (v) => c.copyWith(commute: v)),
                  stepper('وقت احتياطي', c.buffer, 0, 60, 5, mins, (v) => c.copyWith(buffer: v)),
                ]),
              ),
              const SizedBox(height: 10),
              CardList(children: [
                ListRow(
                  label: 'تنبيه النوم والاستيقاظ والخروج',
                  last: true,
                  trailing: AppSwitch(label: 'تنبيهات الاستعداد', value: c.notify, onChanged: (v) => n.save(c.copyWith(notify: v))),
                ),
              ]),
              const SizedBox(height: 8),
              Text('مدة الطريق تحددها أنت، بدون أي خدمة خرائط. تتغير الخطة تلقائيًا مع مناوبتك القادمة.',
                  style: TextStyle(fontSize: 11, color: p.muted, height: 1.6)),
            ],
          ),
        ),
      ),
    );
  }
}
