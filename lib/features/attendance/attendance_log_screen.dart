import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class AttendanceLogScreen extends ConsumerWidget {
  const AttendanceLogScreen({super.key});

  Future<DateTime?> _pickDateTime(BuildContext context, DateTime initial) async {
    final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (d == null || !context.mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, {AttendanceRecord? record}) async {
    var checkIn = record?.checkIn ?? DateTime.now().subtract(const Duration(hours: 9));
    DateTime? checkOut = record == null ? DateTime.now().subtract(const Duration(hours: 1)) : record.checkOut;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final p = ctx.pal;
        final valid = checkOut == null || checkOut!.isAfter(checkIn);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(record == null ? 'إضافة سجل يدوي' : 'تعديل السجل', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الحضور'),
                trailing: Text('${dayMonth(checkIn)} · ${timeLabel(checkIn)}', style: TextStyle(color: p.blueSoft)),
                onTap: () async {
                  final v = await _pickDateTime(ctx, checkIn);
                  if (v != null) set(() => checkIn = v);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الانصراف'),
                trailing: Text(checkOut == null ? 'لم يسجَّل' : '${dayMonth(checkOut!)} · ${timeLabel(checkOut!)}',
                    style: TextStyle(color: p.blueSoft)),
                onTap: () async {
                  final v = await _pickDateTime(ctx, checkOut ?? checkIn.add(const Duration(hours: 8)));
                  if (v != null) set(() => checkOut = v);
                },
              ),
              if (!valid) Text('الانصراف لازم يكون بعد الحضور', style: TextStyle(color: p.red, fontSize: 12)),
              const SizedBox(height: 12),
              FilledButton(onPressed: valid ? () => Navigator.pop(ctx, true) : null, child: const Text('حفظ')),
              if (record != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () async {
                    Navigator.pop(ctx, false);
                    await ref.read(attendanceProvider.notifier).remove(record.id);
                  },
                  child: Text('حذف السجل', style: TextStyle(color: p.red)),
                ),
              ],
            ]),
          ),
        );
      }),
    );
    if (ok != true) return;
    final n = ref.read(attendanceProvider.notifier);
    if (record == null) {
      await n.addManual(checkIn, checkOut!);
    } else {
      await n.edit(record.id, checkIn, checkOut);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final byDay = <DateTime, List<AttendanceRecord>>{};
    for (final r in records) {
      byDay.putIfAbsent(dateOnly(r.checkIn), () => []).add(r);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('سجل يدوي', style: TextStyle(fontFamily: kFont)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
          children: [
            ScreenHeader(
              title: 'سجل الحضور',
              subtitle: 'اضغط أي سجل لتعديله',
              trailing: SquareButton(icon: Icons.history, label: 'سجل التعديلات', onTap: () => showAuditLog(context)),
            ),
            const SizedBox(height: 12),
            if (days.isEmpty)
              GlassCard(child: Text('لا توجد سجلات بعد. سجّل حضورك من الرئيسية أو أضف سجلًا يدويًا.', style: TextStyle(color: p.muted, height: 1.6))),
            for (final d in days) ...[
              SectionLabel(fullDate(d)),
              CardList(children: [
                for (var i = 0; i < byDay[d]!.length; i++)
                  Builder(builder: (_) {
                    final r = byDay[d]![i];
                    return ListRow(
                      icon: r.isOpen ? Icons.timelapse : Icons.check_circle_outline,
                      color: r.isOpen ? AppColors.green : null,
                      label: '${timeLabel(r.checkIn)} ← ${r.checkOut == null ? 'جارٍ' : timeLabel(r.checkOut!)}',
                      value: '${hoursLabel(r.workedUntil(now))} س${r.breaks > Duration.zero ? ' · استراحة ${r.breaks.inMinutes} د' : ''}',
                      last: i == byDay[d]!.length - 1,
                      onTap: () => _edit(context, ref, record: r),
                    );
                  }),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}


/// سجل التعديلات: كل حضور وانصراف وتراجع وتعديل يدوي بوقته.
Future<void> showAuditLog(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (ctx, sc) => Consumer(builder: (ctx, ref, _) {
          final p = ctx.pal;
          final items = ref.watch(attendanceAuditProvider).valueOrNull?.items ?? const [];
          IconData icon(String a) => switch (a) {
                'in' => Icons.login,
                'out' => Icons.logout,
                'early' => Icons.schedule,
                'undo' => Icons.undo,
                'resume' => Icons.restart_alt,
                'edit' => Icons.edit_outlined,
                'add' => Icons.add_circle_outline,
                'delete' => Icons.delete_outline,
                'geo' => Icons.location_on_outlined,
                _ => Icons.circle_outlined,
              };
          return ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            const Text('سجل التعديلات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('كل تسجيل وتراجع وتعديل يدوي على حضورك، مع وقت حدوثه. يُحفظ على جهازك فقط.',
                style: TextStyle(fontSize: 13, color: p.muted, height: 1.5)),
            const SizedBox(height: 12),
            if (items.isEmpty) Text('لا توجد عمليات مسجلة بعد.', style: TextStyle(color: p.muted)),
            for (final e in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon(e.action), size: 20, color: e.action == 'delete' || e.action == 'early' ? AppColors.amber : p.sub),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.text, style: const TextStyle(height: 1.5)),
                      Text('${dayMonth(e.at)} · ${timeLabel(e.at)}', style: TextStyle(fontSize: 12, color: p.muted)),
                    ]),
                  ),
                ]),
              ),
          ]);
        }),
      ),
    );
