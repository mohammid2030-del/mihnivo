import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/goals.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import '../../widgets/share_image.dart';
import '../live/live_screen.dart' show Confetti;
import '../../core/country.dart';

class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});
  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  Future<void> _edit([Goal? g]) async {
    final metrics = ref.read(goalMetricsProvider);
    final r = await showModalBottomSheet<Goal>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GoalSheet(goal: g, metrics: metrics),
    );
    if (r != null) await ref.read(goalsProvider.notifier).upsert(r);
  }

  Future<void> _achieve(Goal g) async {
    final done = g.copyWith(achievedAt: DateTime.now());
    await ref.read(goalsProvider.notifier).upsert(done);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoalShareScreen(goal: done, celebrate: true)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final goals = ref.watch(goalsProvider).valueOrNull?.goals ?? const <Goal>[];
    final m = ref.watch(goalMetricsProvider);
    final active = goals.where((g) => !g.achieved).toList()
      ..sort((a, b) => (a.target ?? DateTime(9999)).compareTo(b.target ?? DateTime(9999)));
    final done = goals.where((g) => g.achieved).toList()..sort((a, b) => b.achievedAt!.compareTo(a.achievedAt!));

    return Scaffold(
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('هدف جديد')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              const ScreenHeader(title: 'أهدافي', subtitle: 'المهنية والشخصية'),
              const SizedBox(height: 14),
              if (goals.isEmpty)
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('حدّد هدفك الأول', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('ترقية، راتب معين، شهادة، دورة، مهارة، ادخار، وظيفة أفضل، أو توازن أفضل. '
                        'أهداف الراتب والادخار والتوازن يُحسب تقدمها تلقائيًا من بياناتك.',
                        style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                  ]),
                ),
              for (final g in active) ...[
                _GoalCard(goal: g, metrics: m, now: now, onTap: () => _edit(g), onAchieve: () => _achieve(g)),
                const SizedBox(height: 10),
              ],
              if (done.isNotEmpty) ...[
                const SizedBox(height: 10),
                const SectionLabel('خط الإنجازات'),
                for (var i = 0; i < done.length; i++)
                  IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(
                        width: 24,
                        child: Column(children: [
                          Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsets.only(top: 4),
                            decoration: BoxDecoration(color: Color(done[i].type.color), shape: BoxShape.circle),
                          ),
                          if (i < done.length - 1) Expanded(child: Container(width: 2, color: p.divider)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoalShareScreen(goal: done[i]))),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(done[i].title, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text('${done[i].type.label} · ${dayMonth(done[i].achievedAt!)} ${done[i].achievedAt!.year}',
                                  style: TextStyle(fontSize: 12, color: p.muted)),
                            ]),
                          ),
                        ),
                      ),
                      Icon(Icons.ios_share, size: 18, color: p.muted),
                    ]),
                  ),
              ],
            ],
          ),
        ),
      );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal, required this.metrics, required this.now, required this.onTap, required this.onAchieve});
  final Goal goal;
  final GoalMetrics metrics;
  final DateTime now;
  final VoidCallback onTap, onAchieve;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final pr = goalProgress(goal, metrics);
    final color = Color(goal.type.color);
    final left = daysLeft(goal, now);
    final behind = behindSchedule(goal, metrics, now);
    final cur = metrics.of(goal.type);
    return GlassCard(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(goal.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
          Text('${(pr * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ]),
        const SizedBox(height: 4),
        Text(
          [
            goal.type.label,
            if (left != null) left < 0 ? 'متأخر ${-left} يومًا' : (left == 0 ? 'الموعد اليوم' : 'باقي $left يومًا'),
            if (goal.type.linked && goal.targetValue != null && cur != null)
              goal.type == GoalType.balance ? 'المؤشر ${cur.round()} من ${goal.targetValue!.round()}' : '${money(cur)} من ${money(goal.targetValue!)}',
          ].join(' · '),
          style: TextStyle(fontSize: 12, color: behind ? p.red : p.muted),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(value: pr, minHeight: 8, backgroundColor: p.track, valueColor: AlwaysStoppedAnimation(color)),
        ),
        if (goal.milestones.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (var i = 0; i < goal.milestones.length; i++)
            InkWell(
              onTap: () {
                final ms = [...goal.milestones];
                final x = ms[i];
                ms[i] = Milestone(x.title, done: !x.done, doneAt: x.done ? null : DateTime.now());
                ref.read(goalsProvider.notifier).upsert(goal.copyWith(milestones: ms));
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Icon(goal.milestones[i].done ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 20, color: goal.milestones[i].done ? color : p.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(goal.milestones[i].title,
                        style: TextStyle(
                          fontSize: 13.5,
                          decoration: goal.milestones[i].done ? TextDecoration.lineThrough : null,
                          color: goal.milestones[i].done ? p.muted : null,
                        )),
                  ),
                ]),
              ),
            ),
        ],
        if (pr >= 1 || (goal.milestones.isEmpty && !goal.type.linked)) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: onAchieve,
            icon: const Icon(Icons.emoji_events_outlined),
            label: Text(pr >= 1 ? 'تحقق! علّمه كمنجز' : 'تحقق الهدف'),
          ),
        ],
      ]),
    );
  }
}

class _GoalSheet extends ConsumerStatefulWidget {
  const _GoalSheet({required this.goal, required this.metrics});
  final Goal? goal;
  final GoalMetrics metrics;
  @override
  ConsumerState<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<_GoalSheet> {
  late final _title = TextEditingController(text: widget.goal?.title ?? '');
  late final _ms = TextEditingController();
  late GoalType _type = widget.goal?.type ?? GoalType.promotion;
  late DateTime? _target = widget.goal?.target;
  late double _value = widget.goal?.targetValue ?? 0;
  late List<Milestone> _milestones = [...?widget.goal?.milestones];
  late bool _remind = widget.goal?.remind ?? true;

  @override
  void dispose() {
    _title.dispose();
    _ms.dispose();
    super.dispose();
  }

  void _addMs() {
    final t = _ms.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _milestones = [..._milestones, Milestone(t)];
      _ms.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cur = widget.metrics.of(_type);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.goal == null ? 'هدف جديد' : 'تعديل الهدف', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in GoalType.values)
              ChoiceChip(
                label: Text(t.label),
                selected: t == _type,
                selectedColor: Color(t.color).withAlpha(70),
                onSelected: widget.goal != null ? null : (_) => setState(() => _type = t),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: InputDecoration(labelText: 'العنوان', hintText: _type.label)),
          const SizedBox(height: 10),
          if (_type.linked) ...[
            NumField(
              label: _type == GoalType.balance ? 'المؤشر المستهدف (من 100)' : (_type == GoalType.salary ? 'الراتب الإجمالي المستهدف' : 'المبلغ المستهدف'),
              suffix: _type == GoalType.balance ? null : '${activeCountry.currency}',
              value: _value,
              onChanged: (v) => setState(() => _value = v),
            ),
            Text(
              cur == null
                  ? (_type == GoalType.saving ? 'يُقرأ المدّخر من «مخطط الراتب» (صندوق الطوارئ).' : 'أدخل بيانات ${_type == GoalType.salary ? 'الراتب' : 'الجدول'} ليُحسب التقدم.')
                  : 'القيمة الحالية: ${_type == GoalType.balance ? cur.round() : money(cur)} · يُحسب التقدم تلقائيًا.',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            icon: const Icon(Icons.flag_outlined, size: 18),
            label: Text(_target == null ? 'موعد مستهدف (اختياري)' : 'الموعد: ${dayMonth(_target!)} ${_target!.year}'),
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _target ?? DateTime(now.year, now.month + 3, now.day),
                firstDate: DateTime(now.year - 1),
                lastDate: DateTime(now.year + 15),
              );
              if (d != null) setState(() => _target = d);
            },
          ),
          if (_target != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('ذكّرني قبل الموعد بأسبوع وفي يومه'),
              value: _remind,
              onChanged: (v) => setState(() => _remind = v),
            ),
          const SizedBox(height: 10),
          Text('المراحل الفرعية', style: TextStyle(fontSize: 13, color: p.sub)),
          for (var i = 0; i < _milestones.length; i++)
            Row(children: [
              Icon(_milestones[i].done ? Icons.check_circle : Icons.radio_button_unchecked, size: 18, color: p.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(_milestones[i].title)),
              IconButton(
                tooltip: 'حذف المرحلة',
                icon: Icon(Icons.close, size: 18, color: p.muted),
                onPressed: () => setState(() => _milestones = [..._milestones]..removeAt(i)),
              ),
            ]),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _ms,
                decoration: const InputDecoration(hintText: 'أضف مرحلة'),
                onSubmitted: (_) => _addMs(),
              ),
            ),
            IconButton(tooltip: 'إضافة مرحلة', onPressed: _addMs, icon: const Icon(Icons.add_circle_outline)),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            if (widget.goal != null)
              TextButton(
                onPressed: () {
                  ref.read(goalsProvider.notifier).remove(widget.goal!.id);
                  Navigator.pop(context);
                },
                child: Text('حذف', style: TextStyle(color: p.red)),
              ),
            if (widget.goal?.achieved ?? false)
              TextButton(
                onPressed: () => Navigator.pop(context, widget.goal!.copyWith(clearAchieved: true)),
                child: const Text('إلغاء التحقق'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () {
                _addMs();
                final g = widget.goal;
                Navigator.pop(
                  context,
                  Goal(
                    id: g?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                    title: _title.text.trim().isEmpty ? _type.label : _title.text.trim(),
                    type: _type,
                    created: g?.created ?? DateTime.now(),
                    target: _target,
                    targetValue: _type.linked && _value > 0 ? _value : null,
                    startValue: g?.startValue ?? (_type.linked ? (cur ?? 0) : null),
                    milestones: _milestones,
                    achievedAt: g?.achievedAt,
                    remind: _remind,
                  ),
                );
              },
              child: const Text('حفظ'),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// بطاقة إنجاز قابلة للمشاركة.
class GoalShareScreen extends StatefulWidget {
  const GoalShareScreen({super.key, required this.goal, this.celebrate = false});
  final Goal goal;
  final bool celebrate;
  @override
  State<GoalShareScreen> createState() => _GoalShareScreenState();
}

class _GoalShareScreenState extends State<GoalShareScreen> {
  final _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final g = widget.goal;
    final color = Color(g.type.color);
    final at = g.achievedAt ?? DateTime.now();
    final party = widget.celebrate && !MediaQuery.of(context).disableAnimations;
    return Stack(children: [
      Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'بطاقة الإنجاز'),
            const SizedBox(height: 16),
            RepaintBoundary(
              key: _key,
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [const Color(0xFF0B1220), Color.lerp(const Color(0xFF0B1220), color, 0.45)!],
                  ),
                ),
                child: Column(children: [
                  Icon(Icons.emoji_events, size: 64, color: color),
                  const SizedBox(height: 14),
                  const Text('حققت هدفي', style: TextStyle(fontSize: 15, color: Color(0xFFB8C4D6))),
                  const SizedBox(height: 8),
                  Text(g.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, height: 1.4)),
                  const SizedBox(height: 10),
                  Text('${g.type.label} · ${dayMonth(at)} ${at.year}', style: const TextStyle(fontSize: 13, color: Color(0xFFB8C4D6))),
                  if (g.milestones.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text('${g.milestones.length} مراحل أنجزتها', style: const TextStyle(fontSize: 13, color: Color(0xFFB8C4D6))),
                  ],
                  const SizedBox(height: 24),
                  const Text('مهنيفو | Mihnivo', style: TextStyle(fontSize: 12, color: Color(0xFF8A97AB), letterSpacing: 1)),
                ]),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () async {
                final ok = await shareBoundary(_key, 'mihnivo_goal.png', 'حققت هدفي: ${g.title}');
                if (!ok && context.mounted) toast(context, 'تعذّرت المشاركة');
              },
              icon: const Icon(Icons.ios_share),
              label: const Text('مشاركة'),
            ),
          ],
        ),
      ),
    ),
      if (party) const Positioned.fill(child: IgnorePointer(child: Confetti())),
    ]);
  }
}
