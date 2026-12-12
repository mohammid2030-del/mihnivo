import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/ready.dart';
import '../../domain/sleep_stats.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../ready/ready_screen.dart';

class SleepScreen extends ConsumerWidget {
  const SleepScreen({super.key});

  Future<DateTime?> _pick(BuildContext context, DateTime initial) async {
    final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime.now().subtract(const Duration(days: 60)), lastDate: DateTime.now());
    if (d == null || !context.mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _log(BuildContext context, WidgetRef ref) async {
    final today = dateOnly(DateTime.now());
    var start = today.subtract(const Duration(hours: 1)); // 11 م أمس
    var end = today.add(const Duration(hours: 6, minutes: 30));
    if (end.isAfter(DateTime.now())) end = DateTime.now();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final p = ctx.pal;
        final valid = end.isAfter(start) && end.difference(start) < const Duration(hours: 20);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('تسجيل نوم', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('نمت'),
                trailing: Text('${dayMonth(start)} · ${timeLabel(start)}', style: TextStyle(color: p.blueSoft)),
                onTap: () async {
                  final v = await _pick(ctx, start);
                  if (v != null) set(() => start = v);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('صحيت'),
                trailing: Text('${dayMonth(end)} · ${timeLabel(end)}', style: TextStyle(color: p.blueSoft)),
                onTap: () async {
                  final v = await _pick(ctx, end);
                  if (v != null) set(() => end = v);
                },
              ),
              Text(valid ? 'المدة: ${hoursLabel(end.difference(start))} ساعة' : 'تأكد من الأوقات', style: TextStyle(color: valid ? p.sub : p.red)),
              const SizedBox(height: 12),
              FilledButton(onPressed: valid ? () => Navigator.pop(ctx, true) : null, child: const Text('حفظ')),
            ]),
          ),
        );
      }),
    );
    if (ok == true) await ref.read(sleepProvider.notifier).add(start, end);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final c = ref.watch(readyProvider).valueOrNull ?? const ReadyConfig();
    final records = ref.watch(sleepProvider).valueOrNull ?? const <SleepRecord>[];
    final target = Duration(minutes: c.sleep);
    final stats = sleepStats(records, now, target);
    final plan = pattern == null ? null : nextReadyPlan(pattern, c, now);
    final gaps = pattern == null ? const <ShiftGap>[] : shortGaps(pattern, now, c.minGapHours);
    final maxBar = stats.perDay.fold<Duration>(target, (a, b) => b > a ? b : a);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _log(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('تسجيل نوم', style: TextStyle(fontFamily: kFont)),
      ),
      body: GlowBackground(
        color: AppColors.violet,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
            children: [
              const ScreenHeader(title: 'النوم والمناوبات'),
              const SizedBox(height: 14),
              if (plan != null)
                GlassCard(
                  radius: 24,
                  color: AppColors.violet.withAlpha(30),
                  borderColor: AppColors.violet.withAlpha(80),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReadyScreen())),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('قبل مناوبة ${weekdayName(plan.shift.start)} ${plan.shift.kind.label} ${timeLabel(plan.shift.start)}',
                        style: TextStyle(fontSize: 12, color: p.sub)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: _Big(label: 'نم الساعة', value: timeLabel(plan.times[ReadyStep.sleep]!))),
                      Expanded(child: _Big(label: 'اصحَ الساعة', value: timeLabel(plan.times[ReadyStep.wake]!))),
                    ]),
                    if (plan.sleepCut)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('الوقت بعد مناوبتك السابقة لا يكفي لنوم كامل. جرّب قيلولة قصيرة قبل الدوام.',
                            style: TextStyle(fontSize: 12, color: p.amberSoft, height: 1.5)),
                      ),
                  ]),
                ),
              const SizedBox(height: 12),
              GlassCard(
                radius: 22,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Expanded(child: Text('آخر 7 أيام', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    Text(stats.loggedDays == 0 ? 'لا تسجيلات' : 'المتوسط ${hoursLabel(stats.average)} س',
                        style: TextStyle(fontSize: 12, color: p.muted)),
                  ]),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 90,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            if (stats.perDay[i] > Duration.zero)
                              Text(hoursLabel(stats.perDay[i]), style: TextStyle(fontSize: 10, color: p.muted)),
                            Container(
                              width: 22,
                              height: stats.perDay[i] == Duration.zero ? 4 : 6 + stats.perDay[i].inMinutes / maxBar.inMinutes * 50,
                              decoration: BoxDecoration(
                                color: stats.perDay[i] == Duration.zero
                                    ? p.track
                                    : (stats.perDay[i] < target ? AppColors.amber : AppColors.violet),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(shortDaysFromSunday[now.subtract(Duration(days: 6 - i)).weekday % 7],
                                style: TextStyle(fontSize: 11, color: p.muted)),
                          ]),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    stats.loggedDays == 0
                        ? 'سجّل نومك يدويًا لتظهر الإحصائيات.'
                        : '${stats.belowTarget} من ${stats.loggedDays} أيام مسجلة أقل من هدفك (${hoursLabel(target)} س).',
                    style: TextStyle(fontSize: 12, color: p.sub),
                  ),
                ]),
              ),
              const SectionLabel('فترات قصيرة بين المناوبات'),
              if (gaps.isEmpty)
                GlassCard(child: Text('لا توجد فترات أقل من ${c.minGapHours} ساعة خلال الأسابيع الثلاثة القادمة.', style: TextStyle(color: p.sub, fontSize: 13)))
              else
                CardList(children: [
                  for (var i = 0; i < gaps.length; i++)
                    ListRow(
                      icon: Icons.warning_amber_rounded,
                      color: AppColors.amber,
                      label: '${weekdayName(gaps[i].from.start)} ${gaps[i].from.kind.label} ← ${weekdayName(gaps[i].to.start)} ${gaps[i].to.kind.label}',
                      value: '${hoursLabel(gaps[i].gap)} س',
                      last: i == gaps.length - 1,
                    ),
                ]),
              const SizedBox(height: 8),
              CardList(children: [
                ListRow(
                  label: 'أقل فترة مقبولة بين مناوبتين',
                  last: true,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'إنقاص',
                      onPressed: c.minGapHours > 6 ? () => ref.read(readyProvider.notifier).save(c.copyWith(minGapHours: c.minGapHours - 1)) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text('${c.minGapHours} س'),
                    IconButton(
                      tooltip: 'زيادة',
                      onPressed: c.minGapHours < 16 ? () => ref.read(readyProvider.notifier).save(c.copyWith(minGapHours: c.minGapHours + 1)) : null,
                      icon: const Icon(Icons.add),
                    ),
                  ]),
                ),
              ]),
              if (records.isNotEmpty) ...[
                const SectionLabel('السجل'),
                CardList(children: [
                  for (var i = 0; i < records.length && i < 14; i++)
                    ListRow(
                      label: '${dayMonth(records[i].end)} · ${timeLabel(records[i].start)} ← ${timeLabel(records[i].end)}',
                      value: '${hoursLabel(records[i].length)} س',
                      last: i == records.length - 1 || i == 13,
                      trailing: IconButton(
                        tooltip: 'حذف',
                        icon: Icon(Icons.close, size: 18, color: p.muted),
                        onPressed: () => ref.read(sleepProvider.notifier).remove(records[i].id),
                      ),
                    ),
                ]),
              ],
              const SizedBox(height: 10),
              Text('هذه أداة تنظيم شخصية وليست تشخيصًا أو نصيحة طبية.', style: TextStyle(fontSize: 11, color: p.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 12, color: context.pal.muted)),
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
      ]);
}
