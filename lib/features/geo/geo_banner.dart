import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/geo.dart';
import '../../services/geo_service.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

/// يظهر عندما يكون المستخدم خارج موقع العمل مؤقتًا أثناء الدوام، أو وصل خارج وقت الدوام.
class GeoBanner extends ConsumerWidget {
  const GeoBanner({super.key});

  Future<void> _act(WidgetRef ref, GeoEventType t, DateTime ref0) async {
    if ((await ref.read(profileProvider.future)).pattern == null) return;
    await _apply(ref, GeoEvent(t, DateTime.now(), ref: ref0));
  }

  Future<void> _apply(WidgetRef ref, GeoEvent e) async {
    final s = await ref.read(geoSettingsProvider.future);
    final pattern = (await ref.read(profileProvider.future)).pattern!;
    final att = ref.read(attendanceProvider.notifier);
    await ref.read(attendanceProvider.future);
    final ws = shiftWindows(pattern, e.at.subtract(const Duration(days: 1)), e.at.add(const Duration(days: 1)), early: Duration(minutes: s.earlyMinutes));
    final st = await ref.read(geoStateProvider.future);
    final d = decideGeo(e: e, st: st, open: att.openRecord, windows: ws, grace: Duration(minutes: s.graceMinutes));
    for (final op in d.ops) {
      switch (op) {
        case OpCheckIn():
          await att.checkInAt(op.at, extra: op.extra, source: 'geo');
        case OpCheckOut():
          await att.checkOutAt(op.id, op.at, via: 'geo');
        case OpBreak():
          await att.addBreakRange(op.id, op.from, op.to);
        case OpReopen():
          await att.reopen(op.id, breakFrom: op.breakFrom, breakTo: op.breakTo);
        case OpDelete():
          await att.remove(op.id);
      }
    }
    await ref.read(geoStateProvider.notifier).save(d.state);
    if (d.message != null) {
      final log = await ref.read(geoLogProvider.future);
      await ref.read(geoLogProvider.notifier).save(log.add(DateTime.now(), d.message!));
    }
    await ref.read(geoRunProvider)();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final s = ref.watch(geoSettingsProvider).valueOrNull;
    final st = ref.watch(geoStateProvider).valueOrNull;
    ref.watch(attendanceProvider);
    final open = ref.read(attendanceProvider.notifier).openRecord;
    if (s == null || !s.enabled || st == null) return const SizedBox.shrink();

    if (open != null && st.pendingExit != null) {
      final since = st.pendingExit!;
      final deadline = since.add(Duration(minutes: s.graceMinutes));
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: GlassCard(
          color: AppColors.amber.withAlpha(30),
          borderColor: AppColors.amber.withAlpha(120),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.directions_walk, color: AppColors.amber),
              const SizedBox(width: 8),
              Expanded(child: Text('خارج موقع العمل منذ ${timeLabel(since)}', style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 4),
            Text(
              st.breakConfirmed
                  ? 'استراحة — عند عودتك تُحسب فترة الغياب استراحة.'
                  : 'إن لم تعد قبل ${timeLabel(deadline)} يُسجّل انصرافك ${timeLabel(since)}.',
              style: TextStyle(fontSize: 12.5, color: p.sub),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _act(ref, GeoEventType.left, since), child: const Text('انصرفت'))),
              const SizedBox(width: 8),
              if (!st.breakConfirmed)
                Expanded(child: FilledButton(onPressed: () => _act(ref, GeoEventType.onBreak, since), child: const Text('استراحة وسأعود'))),
            ]),
          ]),
        ),
      );
    }

    if (open == null && st.pendingAsk != null) {
      final at = st.pendingAsk!;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: GlassCard(
          color: AppColors.violet.withAlpha(30),
          borderColor: AppColors.violet.withAlpha(120),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('وصلت موقع العمل ${timeLabel(at)} خارج وقت دوامك', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('هل تم تكليفك بعمل إضافي اليوم؟', style: TextStyle(fontSize: 13, color: p.sub)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _act(ref, GeoEventType.otNo, at), child: const Text('لا، زيارة فقط'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: () => _act(ref, GeoEventType.otYes, at), child: const Text('نعم، احسب الإضافي'))),
            ]),
          ]),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
