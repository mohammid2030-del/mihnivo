import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/prayer.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class PrayerScreen extends ConsumerWidget {
  const PrayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = watchNow(ref);
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final city = prefs.city;
    final today = prayersFor(dateOnly(now), city);
    final next = nextPrayer(now, city);
    final shift = pattern == null ? null : (currentShift(pattern, now) ?? instanceOn(pattern, now));

    String statusOf(DateTime t) {
      if (shift == null) return 'لا دوام';
      if (t.isBefore(shift.start)) return 'قبل الدوام';
      if (t.isAfter(shift.end)) return 'بعد الدوام';
      return 'أثناء الدوام';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('الصلاة والدوام')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Text('${city.name} · تقويم أم القرى · يُحسب على جهازك', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          GlassCard(
            color: const Color(0x1A34D399),
            borderColor: const Color(0x4734D399),
            child: Row(children: [
              const Icon(Icons.mosque_outlined, color: AppColors.greenSoft, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('الصلاة القادمة', style: TextStyle(fontSize: 12, color: Color(0xFFA7F3D0))),
                  Text('${next.prayer.label} · ${timeLabel(next.time)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(statusOf(next.time), style: const TextStyle(fontSize: 12, color: Color(0xFFC9D3E2))),
                ]),
              ),
              Text(
                hms(next.time.difference(now)),
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.greenSoft),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          if (shift != null)
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  'مناوبة ${shift.kind.label} · ${timeLabel(shift.start)} – ${timeLabel(shift.end)}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Builder(builder: (_) {
                  final inside = prayersBetween(shift.start, shift.end, city);
                  return Text(
                    inside.isEmpty
                        ? 'لا توجد صلاة داخل هذه المناوبة'
                        : 'داخل دوامك: ${inside.map((p) => '${p.prayer.label} ${timeLabel(p.time)}').join('، ')}',
                    style: const TextStyle(fontSize: 13, color: AppColors.greenSoft, height: 1.6),
                  );
                }),
              ]),
            ),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              _row('الشروق', timeLabel(today.sunrise), null),
              for (final p in today.prayers) _row(p.prayer.label, timeLabel(p.time), statusOf(p.time)),
            ]),
          ),
          const SizedBox(height: 10),
          const Text(
            'غيّر المدينة وتذكيرات الصلاة من الإعدادات.',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _row(String name, String time, String? status) {
    final inside = status == 'أثناء الدوام';
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
      child: Row(children: [
        Expanded(child: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        if (status != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: inside ? const Color(0x2434D399) : AppColors.card,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(status, style: TextStyle(fontSize: 11, color: inside ? AppColors.greenSoft : AppColors.muted)),
          ),
        const SizedBox(width: 10),
        SizedBox(width: 64, child: Text(time, textAlign: TextAlign.left, style: const TextStyle(fontSize: 14))),
      ]),
    );
  }
}
