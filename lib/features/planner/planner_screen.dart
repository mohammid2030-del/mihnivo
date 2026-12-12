import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/country.dart';

Future<double?> askNumber(BuildContext context, String title, {double? initial, String? suffix}) async {
  suffix ??= activeCountry.currency;
  final c = TextEditingController(text: initial == null || initial == 0 ? '' : initial.toStringAsFixed(0));
  final v = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        decoration: InputDecoration(suffixText: suffix),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(ctx, double.tryParse(c.text) ?? 0), child: const Text('حفظ')),
      ],
    ),
  );
  c.dispose();
  return v;
}

class PlannerScreen extends ConsumerWidget {
  const PlannerScreen({super.key});

  Future<void> _editCommitments(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CommitmentsSheet(),
    );
  }

  Future<void> _editEmergency(BuildContext context, WidgetRef ref, PlannerState s) async {
    final goal = await askNumber(context, 'هدف صندوق الطوارئ', initial: s.emergencyGoal);
    if (goal == null || !context.mounted) return;
    final saved = await askNumber(context, 'المبلغ المدّخر حتى الآن', initial: s.emergencySaved);
    if (saved == null) return;
    await ref.read(plannerProvider.notifier).save(s.copyWith(emergencyGoal: goal, emergencySaved: saved));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final plan = ref.watch(plannerProvider).valueOrNull ?? const PlannerState();
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final n = ref.read(plannerProvider.notifier);

    if (salary == null || pattern == null) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const ScreenHeader(title: 'مخطط الراتب'),
              const Spacer(),
              Text('أدخل راتبك أولًا من تبويب الراتب.', style: TextStyle(color: p.sub)),
              const Spacer(),
            ]),
          ),
        ),
      );
    }

    final net = payslipFor(salary, pattern, records, DateTime(now.year, now.month), DateTime(now.year, now.month + 1)).net;
    final payday = nextPayday(now, salary.payday);
    final following = nextPayday(payday.add(const Duration(days: 1)), salary.payday);
    final cycleDays = daysBetween(payday, following).clamp(1, 62);
    final save = net * plan.savingsPct / 100;
    final free = net - plan.commitmentsTotal - plan.monthlyExpenses - save;
    final daily = free / cycleDays;

    final parts = [
      ('الالتزامات (إيجار، قسط، فواتير)', plan.commitmentsTotal, AppColors.violet),
      ('المصاريف الشهرية (بقالة، وقود)', plan.monthlyExpenses, AppColors.amber),
      ('الادخار', save, AppColors.green),
      ('المتبقي للصرف الحر', free < 0 ? 0.0 : free, AppColors.blue),
    ];

    // فاتورة تستحق قبل الراتب
    Commitment? alert;
    int? alertGap;
    for (final c in plan.commitments) {
      var due = DateTime(now.year, now.month, c.dueDay.clamp(1, 28));
      if (due.isBefore(dateOnly(now))) due = DateTime(now.year, now.month + 1, c.dueDay.clamp(1, 28));
      if (due.isBefore(payday)) {
        final gap = daysBetween(due, payday);
        if (alertGap == null || gap > alertGap) {
          alert = c;
          alertGap = gap;
        }
      }
    }

    final emergencyPct = plan.emergencyGoal <= 0 ? 0.0 : (plan.emergencySaved / plan.emergencyGoal).clamp(0.0, 1.0).toDouble();

    return Scaffold(
      body: GlowBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              ScreenHeader(title: 'مخطط الراتب', subtitle: 'راتب ${dayMonth(payday)} · حتى الراتب القادم'),
              const SizedBox(height: 14),
              GlassCard(
                radius: 24,
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('مصروفك اليومي الآمن', style: TextStyle(fontSize: 12, color: p.muted)),
                        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                          Text(money(daily < 0 ? 0 : daily), style: TextStyle(fontSize: 36, fontWeight: FontWeight.w700, color: daily < 0 ? p.red : p.text)),
                          const SizedBox(width: 6),
                          Text('${activeCountry.currency} / يوم', style: TextStyle(fontSize: 13, color: p.sub)),
                        ]),
                      ]),
                    ),
                    Text('لمدة $cycleDays يوم', style: TextStyle(fontSize: 11, color: p.muted)),
                  ]),
                  if (daily < 0)
                    Text('مصاريفك والتزاماتك أكبر من راتبك. خفّض نسبة الادخار أو المصاريف.', style: TextStyle(fontSize: 12, color: p.red)),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: SizedBox(
                      height: 14,
                      child: Row(children: [
                        for (final (_, v, c) in parts)
                          if (v > 0 && net > 0) Expanded(flex: (v / net * 1000).round().clamp(1, 1000), child: Container(color: c)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final (name, v, c) in parts)
                    InkWell(
                      onTap: switch (name) {
                        'الادخار' => null,
                        'المتبقي للصرف الحر' => null,
                        'المصاريف الشهرية (بقالة، وقود)' => () async {
                            final x = await askNumber(context, 'المصاريف الشهرية المتوقعة', initial: plan.monthlyExpenses);
                            if (x != null) await n.save(plan.copyWith(monthlyExpenses: x));
                          },
                        _ => () => _editCommitments(context, ref),
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
                          const SizedBox(width: 10),
                          Expanded(child: Text(name, style: TextStyle(fontSize: 13, color: p.sub))),
                          Text(money(v), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          if (name.startsWith('الالتزامات') || name.startsWith('المصاريف')) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.edit_outlined, size: 14, color: p.muted),
                          ],
                        ]),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                radius: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Expanded(child: Text('نسبة الادخار', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    Text('${money(save)} ${activeCountry.currency}', style: TextStyle(fontSize: 12, color: p.greenSoft)),
                  ]),
                  const SizedBox(height: 10),
                  Segmented(
                    labels: const ['10%', '20%', '30%'],
                    index: [10, 20, 30].indexOf(plan.savingsPct).clamp(0, 2),
                    accent: AppColors.green,
                    onChanged: (i) => n.save(plan.copyWith(savingsPct: const [10, 20, 30][i])),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => _editEmergency(context, ref, plan),
                    child: Column(children: [
                      Row(children: [
                        Expanded(child: Text('صندوق الطوارئ', style: TextStyle(fontSize: 12, color: p.sub))),
                        Text(
                          plan.emergencyGoal <= 0 ? 'حدّد هدفك' : '${(emergencyPct * 100).round()}% مكتمل',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(value: emergencyPct, minHeight: 6, backgroundColor: p.track, color: AppColors.green),
                      ),
                    ]),
                  ),
                ]),
              ),
              if (alert != null) ...[
                const SizedBox(height: 12),
                GlassCard(
                  radius: 20,
                  color: AppColors.amber.withAlpha(26),
                  borderColor: AppColors.amber.withAlpha(77),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.warning_amber_rounded, color: AppColors.amber, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${alert.name} يستحق يوم ${alert.dueDay}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        Text('قبل نزول الراتب ${alertGap == 1 ? 'بيوم' : alertGap == 2 ? 'بيومين' : 'بـ $alertGap أيام'}، تأكد من رصيدك',
                            style: TextStyle(fontSize: 12, color: p.amberSoft)),
                      ]),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  await n.save(plan.copyWith(approved: true));
                  if (context.mounted) toast(context, 'اعتمدت الخطة. مصروفك اليومي ${money(daily < 0 ? 0 : daily)} ${activeCountry.currency}');
                },
                child: Text(plan.approved ? 'تحديث الخطة' : 'اعتماد الخطة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommitmentsSheet extends ConsumerWidget {
  const _CommitmentsSheet();

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final amount = TextEditingController();
    var day = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('التزام شهري'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم (إيجار، قسط السيارة ...)')),
            const SizedBox(height: 10),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'المبلغ', suffixText: activeCountry.currency),
            ),
            const SizedBox(height: 10),
            Row(children: [
              const Expanded(child: Text('يوم الاستحقاق')),
              IconButton(tooltip: 'إنقاص', onPressed: day > 1 ? () => set(() => day--) : null, icon: const Icon(Icons.remove)),
              Text('$day'),
              IconButton(tooltip: 'زيادة', onPressed: day < 28 ? () => set(() => day++) : null, icon: const Icon(Icons.add)),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    final a = double.tryParse(amount.text) ?? 0;
    if (ok == true && name.text.trim().isNotEmpty && a > 0) {
      final s = ref.read(plannerProvider.notifier).current;
      await ref.read(plannerProvider.notifier).save(s.copyWith(commitments: [...s.commitments, Commitment(name.text.trim(), a, day)]));
    }
    name.dispose();
    amount.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final plan = ref.watch(plannerProvider).valueOrNull ?? const PlannerState();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('الالتزامات الشهرية', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (plan.commitments.isEmpty) Text('لا توجد التزامات بعد.', style: TextStyle(color: p.muted)),
          for (var i = 0; i < plan.commitments.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(plan.commitments[i].name),
              subtitle: Text('يستحق يوم ${plan.commitments[i].dueDay}', style: TextStyle(color: p.muted, fontSize: 12)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(money(plan.commitments[i].amount)),
                IconButton(
                  tooltip: 'حذف',
                  icon: Icon(Icons.delete_outline, color: p.red),
                  onPressed: () {
                    final list = [...plan.commitments]..removeAt(i);
                    ref.read(plannerProvider.notifier).save(plan.copyWith(commitments: list));
                  },
                ),
              ]),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () => _add(context, ref), icon: const Icon(Icons.add), label: const Text('إضافة التزام')),
        ]),
      ),
    );
  }
}
