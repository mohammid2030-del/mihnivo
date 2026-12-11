import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});
  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _month = DateTime(today.year, today.month);
    _selected = today;
  }

  void _shiftMonth(int delta) => setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    if (pattern == null) return const SizedBox.shrink();
    final today = dateOnly(DateTime.now());
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = DateTime(_month.year, _month.month, 1).weekday % 7; // الأحد = 0
    final sel = instanceOn(pattern, _selected);
    final selKind = kindOn(pattern, _selected);

    // ملخص الشهر
    var workDays = 0;
    var total = Duration.zero;
    for (var d = 1; d <= daysInMonth; d++) {
      final s = instanceOn(pattern, DateTime(_month.year, _month.month, d));
      if (s != null) {
        workDays++;
        total += s.length;
      }
    }

    final usedKinds = <ShiftKind>{
      ...(pattern.type == PatternType.fixed ? [ShiftKind.work] : pattern.cycle),
      ShiftKind.off,
    };

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const Text('جدول الدوام', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          GlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              Row(children: [
                _NavBtn(icon: Icons.chevron_left, label: 'الشهر السابق', onTap: () => _shiftMonth(-1)),
                Expanded(
                  child: Text(
                    '${arabicMonths[_month.month - 1]} ${_month.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                _NavBtn(icon: Icons.chevron_right, label: 'الشهر التالي', onTap: () => _shiftMonth(1)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                for (final d in shortDaysFromSunday)
                  Expanded(child: Text(d, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: AppColors.muted))),
              ]),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: leading + daysInMonth,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 5,
                  crossAxisSpacing: 5,
                  mainAxisExtent: 46,
                ),
                itemBuilder: (_, i) {
                  if (i < leading) return const SizedBox.shrink();
                  final day = DateTime(_month.year, _month.month, i - leading + 1);
                  final kind = kindOn(pattern, day);
                  final isSel = day == _selected;
                  final isToday = day == today;
                  return Semantics(
                    button: true,
                    label: '${dayMonth(day)}، ${kind.label}',
                    child: InkWell(
                      onTap: () => setState(() => _selected = day),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSel ? const Color(0x333D8BFF) : const Color(0x08FFFFFF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            width: 1.5,
                            color: isSel ? AppColors.blue : (isToday ? const Color(0x99C9CED6) : Colors.transparent),
                          ),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('${day.day}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Container(
                            width: 18,
                            height: 4,
                            decoration: BoxDecoration(color: kind.color, borderRadius: BorderRadius.circular(2)),
                          ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 14, runSpacing: 6, children: [
            for (final k in usedKinds)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: k.color, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 5),
                Text(k.label, style: const TextStyle(fontSize: 12, color: AppColors.titanium)),
              ]),
          ]),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(width: 6, decoration: BoxDecoration(color: selKind.color, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      fullDate(_selected) + (_selected == today ? ' · اليوم' : ''),
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                    Text(sel == null ? 'يوم راحة' : 'مناوبة ${sel.kind.label}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    Text(
                      sel == null
                          ? 'استمتع بيومك'
                          : '${timeLabel(sel.start)} – ${timeLabel(sel.end)}${sel.end.day != sel.start.day ? ' (اليوم التالي)' : ''}',
                      style: const TextStyle(fontSize: 13, color: AppColors.titanium),
                    ),
                  ]),
                ),
                if (sel != null)
                  Center(child: Text('${hoursLabel(sel.length)} ساعات', style: const TextStyle(fontSize: 12, color: AppColors.titanium))),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Stat(label: 'أيام العمل هذا الشهر', value: '$workDays')),
            const SizedBox(width: 12),
            Expanded(child: _Stat(label: 'الساعات المجدولة', value: hoursLabel(total))),
          ]),
        ],
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  const _NavBtn({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(backgroundColor: AppColors.card, minimumSize: const Size(44, 44)),
        icon: Icon(icon, color: AppColors.titanium),
      );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => GlassCard(
        padding: const EdgeInsets.all(14),
        radius: 18,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        ]),
      );
}
