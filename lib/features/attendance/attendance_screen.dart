import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class AttendanceScreen extends ConsumerWidget {
  const AttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    if (pattern == null) return const SizedBox.shrink();

    final monthStart = DateTime(now.year, now.month);
    final monthRecords = records.where((r) => !r.checkIn.isBefore(monthStart)).toList();
    final actual = monthRecords.fold(Duration.zero, (a, r) => a + r.workedUntil(now));
    final scheduled = scheduledBetween(pattern, monthStart, dateOnly(now).add(const Duration(days: 1)));

    var lateCount = 0;
    var lateTotal = Duration.zero;
    var overtime = Duration.zero;
    for (final r in monthRecords) {
      final s = scheduledFor(pattern, r.checkIn);
      if (s == null) {
        if (!r.isOpen) overtime += r.workedUntil(now); // عمل في يوم راحة
        continue;
      }
      final late = r.checkIn.difference(s.start);
      if (late > const Duration(minutes: 5)) {
        lateCount++;
        lateTotal += late;
      }
      if (r.checkOut != null && r.checkOut!.isAfter(s.end)) {
        overtime += r.checkOut!.difference(s.end);
      }
    }
    final commitment = scheduled.inMinutes == 0
        ? 100
        : (actual.inMinutes / scheduled.inMinutes * 100).clamp(0, 100).round();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const Text('الحضور والانصراف', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          Text('${arabicMonths[now.month - 1]} ${now.year}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 14),
          GlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('الساعات الفعلية مقابل المجدولة', style: TextStyle(fontSize: 13, color: AppColors.muted))),
                Text('$commitment%', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.blueSoft)),
              ]),
              const SizedBox(height: 6),
              Text(
                '${hoursLabel(actual)} / ${hoursLabel(scheduled)} ساعة',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: commitment / 100,
                  minHeight: 8,
                  backgroundColor: const Color(0x14FFFFFF),
                  color: AppColors.blue,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Mini(label: 'مرات التأخير', value: '$lateCount', sub: lateCount == 0 ? 'ممتاز' : '${lateTotal.inMinutes} دقيقة')),
            const SizedBox(width: 12),
            Expanded(child: _Mini(label: 'عمل إضافي', value: hoursLabel(overtime), sub: 'ساعة')),
          ]),
          const SectionLabel('السجل'),
          if (records.isEmpty)
            const GlassCard(
              child: Text(
                'لا توجد سجلات بعد. سجّل حضورك من الرئيسية.',
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                for (final r in records.take(40))
                  Dismissible(
                    key: ValueKey(r.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: AlignmentDirectional.centerEnd,
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: const Icon(Icons.delete_outline, color: AppColors.red),
                    ),
                    onDismissed: (_) => ref.read(attendanceProvider.notifier).remove(r.id),
                    child: _RecordRow(record: r, now: now),
                  ),
              ]),
            ),
        ],
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.record, required this.now});
  final AttendanceRecord record;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final r = record;
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(fullDate(r.checkIn), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            Text(
              '${timeLabel(r.checkIn)} ← ${r.checkOut == null ? 'جارٍ' : timeLabel(r.checkOut!)}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ]),
        ),
        r.isOpen
            ? const Pill('جارٍ', color: AppColors.green, dot: true)
            : Text('${hoursLabel(r.workedUntil(now))} س', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.value, required this.sub});
  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) => GlassCard(
        padding: const EdgeInsets.all(14),
        radius: 18,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          Text(sub, style: const TextStyle(fontSize: 11, color: AppColors.titanium)),
        ]),
      );
}
