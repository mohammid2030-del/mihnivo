import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/extra_models.dart';
import '../../domain/leave_optimizer.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/country.dart';

class LeavesScreen extends ConsumerWidget {
  const LeavesScreen({super.key});

  Future<void> _register(BuildContext context, WidgetRef ref) async {
    var type = LeaveType.annual;
    var start = dateOnly(DateTime.now());
    var days = 1;
    var hours = 1.0;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final p = ctx.pal;
        final isPerm = type == LeaveType.permission;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('تسجيل إجازة أو استئذان', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Segmented(
                labels: [for (final t in LeaveType.values) t.label],
                index: type.index,
                onChanged: (i) => set(() => type = LeaveType.values[i]),
              ),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isPerm ? 'اليوم' : 'تبدأ من'),
                trailing: Text(fullDate(start), style: TextStyle(color: p.blueSoft)),
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: start, firstDate: DateTime(2020), lastDate: DateTime(2035));
                  if (d != null) set(() => start = dateOnly(d));
                },
              ),
              Row(children: [
                Expanded(child: Text(isPerm ? 'عدد الساعات' : 'عدد الأيام')),
                IconButton(
                  tooltip: 'إنقاص',
                  onPressed: () => set(() => isPerm ? (hours > 0.5 ? hours -= 0.5 : null) : (days > 1 ? days-- : null)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(isPerm ? hoursText(hours) : '$days', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                IconButton(
                  tooltip: 'زيادة',
                  onPressed: () => set(() => isPerm ? (hours < 8 ? hours += 0.5 : null) : (days < 60 ? days++ : null)),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ]),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل')),
            ]),
          ),
        );
      }),
    );
    if (ok == true) {
      await ref.read(leavesProvider.notifier).add(type, start,
          days: type == LeaveType.permission ? 0 : days, hours: type == LeaveType.permission ? hours : 0);
    }
  }

  static String hoursText(double h) => h == h.roundToDouble() ? h.toStringAsFixed(0) : h.toStringAsFixed(1);

  Future<void> _editEntitlement(BuildContext context, WidgetRef ref, int current) async {
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('رصيد الإجازة السنوية'),
        children: [
          for (final d in activeCountry.code == 'QA' ? const [21, 28, 30, 45] : const [21, 30, 36, 45])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, d),
              child: Text(
                  activeCountry.code == 'AE' || activeCountry.code == 'BH'
                      ? '$d يوم${d == 30 ? ' (الحد الأدنى بعد سنة خدمة)' : ''}'
                      : activeCountry.code == 'QA'
                      ? '$d يوم${d == 21 ? ' (3 أسابيع: أقل من 5 سنوات)' : d == 28 ? ' (4 أسابيع: 5 سنوات فأكثر)' : ''}'
                      : '$d يوم${d == 21 ? ' (أقل من 5 سنوات خدمة)' : d == 30 ? ' (5 سنوات فأكثر)' : ''}',
                  style: TextStyle(fontWeight: d == current ? FontWeight.w700 : FontWeight.w400)),
            ),
        ],
      ),
    );
    if (v != null) await ref.read(leavesProvider.notifier).setEntitlement(v);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = DateTime.now();
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final s = ref.watch(leavesProvider).valueOrNull ?? const LeavesState();
    final n = ref.read(leavesProvider.notifier);
    final used = s.usedAnnual(now.year);
    final remaining = (s.annualEntitlement - used).clamp(0, 999);
    final usedFrac = s.annualEntitlement == 0 ? 0.0 : (used / s.annualEntitlement).clamp(0.0, 1.0).toDouble();

    final upcoming = s.leaves.where((l) => l.type != LeaveType.permission && l.start.isAfter(dateOnly(now))).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final nextLeave = upcoming.isEmpty ? null : upcoming.first;

    final ideas = pattern == null ? const <LeaveIdea>[] : bestLeaveIdeas(pattern, now, alreadyOff: s.isOnLeave);

    bool ideaAdded(LeaveIdea i) => i.leaveDates.every(s.isOnLeave);

    return Scaffold(
      body: GlowBackground(
        color: AppColors.green,
        left: -100,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const ScreenHeader(title: 'الإجازات'),
              const SizedBox(height: 14),
              GlassCard(
                radius: 24,
                padding: const EdgeInsets.all(18),
                onTap: () => _editEntitlement(context, ref, s.annualEntitlement),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('رصيد الإجازة السنوية', style: TextStyle(fontSize: 13, color: p.muted)),
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text('$remaining', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, height: 1.1)),
                    const SizedBox(width: 6),
                    Text('يوم متبقي من ${s.annualEntitlement}', style: TextStyle(fontSize: 14, color: p.sub)),
                  ]),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: SizedBox(
                      height: 10,
                      child: Row(children: [
                        if (usedFrac > 0) Expanded(flex: (usedFrac * 1000).round(), child: Container(color: p.barIdle)),
                        if (usedFrac < 1) Expanded(flex: ((1 - usedFrac) * 1000).round(), child: Container(color: AppColors.green)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    _mini(context, 'مستهلك', '$used يوم'),
                    _mini(context, 'مرضية', '${s.usedSick(now.year)} أيام'),
                    _mini(context, 'استئذانات', '${hoursText(s.permissionHours(now.year))} ساعات'),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              if (nextLeave != null)
                GlassCard(
                  radius: 20,
                  color: AppColors.green.withAlpha(26),
                  borderColor: AppColors.green.withAlpha(72),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(color: AppColors.green.withAlpha(41), borderRadius: BorderRadius.circular(16)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('${daysBetween(now, nextLeave.start)}',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1, color: p.greenSoft)),
                        Text('أيام', style: TextStyle(fontSize: 10, color: p.greenSoft)),
                      ]),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('إجازتك القادمة', style: TextStyle(fontSize: 12, color: p.greenSoft)),
                        Text(
                          '${dayMonth(nextLeave.start)}${nextLeave.days > 1 ? ' – ${dayMonth(nextLeave.end)}' : ''} · ${nextLeave.type.label}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ]),
                    ),
                  ]),
                ),
              const SizedBox(height: 14),
              Row(children: [
                const Expanded(child: Text('أفضل مواعيد الإجازة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                Text('حسب جدولك', style: TextStyle(fontSize: 11, color: p.muted)),
              ]),
              const SizedBox(height: 8),
              if (ideas.isEmpty)
                Text('لا توجد اقتراحات حاليًا.', style: TextStyle(color: p.muted)),
              for (final i in ideas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    radius: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${dayMonth(i.blockStart)} – ${dayMonth(i.blockEnd)}',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text.rich(TextSpan(style: TextStyle(fontSize: 12, color: p.sub), children: [
                            TextSpan(text: '${i.leaveDays == 1 ? 'يوم' : '${i.leaveDays} أيام'} إجازة ← '),
                            TextSpan(
                              text: '${i.restDays} أيام راحة متصلة',
                              style: TextStyle(color: p.greenSoft, fontWeight: FontWeight.w600),
                            ),
                          ])),
                        ]),
                      ),
                      Builder(builder: (_) {
                        final added = ideaAdded(i);
                        return SizedBox(
                          height: 40,
                          child: added
                              ? OutlinedButton(
                                  onPressed: () async {
                                    for (final l in s.leaves.where((l) => i.leaveDates.contains(l.start))) {
                                      await n.remove(l.id);
                                    }
                                  },
                                  child: Text('مُضافة', style: TextStyle(color: p.greenSoft)),
                                )
                              : FilledButton(
                                  style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
                                  onPressed: remaining < i.leaveDays
                                      ? null
                                      : () async {
                                          for (final d in i.leaveDates) {
                                            await n.add(LeaveType.annual, d, days: 1);
                                          }
                                        },
                                  child: const Text('أضف'),
                                ),
                        );
                      }),
                    ]),
                  ),
                ),
              const SizedBox(height: 6),
              FilledButton(onPressed: () => _register(context, ref), child: const Text('تسجيل إجازة أو استئذان')),
              if (s.leaves.isNotEmpty) ...[
                const SectionLabel('السجل'),
                CardList(children: [
                  for (final (idx, l) in (([...s.leaves]..sort((a, b) => b.start.compareTo(a.start))).indexed))
                    if (idx < 20)
                      ListRow(
                        label: '${l.type.label} · ${dayMonth(l.start)}',
                        value: l.type == LeaveType.permission ? '${hoursText(l.hours)} س' : '${l.days} يوم',
                        last: idx == s.leaves.length - 1 || idx == 19,
                        trailing: IconButton(
                          tooltip: 'حذف',
                          icon: Icon(Icons.close, size: 18, color: p.muted),
                          onPressed: () => n.remove(l.id),
                        ),
                      ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _mini(BuildContext context, String label, String value) {
    final p = context.pal;
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 11, color: p.muted)),
        Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
