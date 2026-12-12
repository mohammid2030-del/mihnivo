import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/cities.dart';
import '../../data/models.dart';
import '../../domain/prayer.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class PrayerScreen extends ConsumerStatefulWidget {
  const PrayerScreen({super.key});
  @override
  ConsumerState<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends ConsumerState<PrayerScreen> {
  int _day = 0; // 0 اليوم، 1 الغد

  Future<void> _pickCity(Prefs prefs) async {
    final i = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Builder(builder: (_) {
          // مدن دولة العمل أولًا
          final order = [for (var k = 0; k < cities.length; k++) k]
            ..sort((a, b) => (cities[a].country == prefs.country ? 0 : 1).compareTo(cities[b].country == prefs.country ? 0 : 1));
          return ListView.builder(
            itemCount: order.length,
            itemBuilder: (_, j) {
              final i = order[j];
              return ListTile(
                title: Text(cities[i].name),
                trailing: i == prefs.cityIndex ? const Icon(Icons.check, color: AppColors.blue) : null,
                onTap: () => Navigator.pop(c, i),
              );
            },
          );
        }),
      ),
    );
    if (i != null) await ref.read(prefsProvider.notifier).save(prefs.copyWith(cityIndex: i));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final city = prefs.city;
    final next = nextPrayer(now, city);
    final day = dateOnly(now).add(Duration(days: _day));
    final dayPrayers = prayersFor(day, city);
    final shift = pattern == null
        ? null
        : (_day == 0 ? (currentShift(pattern, now) ?? instanceOn(pattern, day)) : instanceOn(pattern, day));
    final inside = shift == null ? const <PrayerTime>[] : prayersBetween(shift.start, shift.end, city);

    String statusOf(DateTime t) {
      if (shift == null) return 'لا دوام';
      if (t.isBefore(shift.start)) return 'قبل الدوام';
      if (t.isAfter(shift.end)) return 'بعد الدوام';
      return 'أثناء الدوام';
    }

    final nextInShift = next != null && shift != null && !next.time.isBefore(shift.start) && !next.time.isAfter(shift.end);
    final untilEnd = shift == null || next == null ? null : shift.end.difference(next.time);
    final official = OfficialTimetable.of(city.country);
    final lastOfficial = official?.lastDay(city);

    return Scaffold(
      body: GlowBackground(
        color: AppColors.green,
        left: 20,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Row(children: [
                SquareButton(icon: Icons.arrow_back, label: 'رجوع', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: () => _pickCity(prefs),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('الصلاة والدوام', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                      Row(children: [
                        Flexible(
                          child: Text('${city.name} · ${prayerSourceLabel(city)}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.muted)),
                        ),
                        Icon(Icons.expand_more, size: 14, color: p.muted),
                      ]),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              GlassCard(
                radius: 22,
                color: AppColors.green.withAlpha(26),
                borderColor: AppColors.green.withAlpha(72),
                child: Row(children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(color: AppColors.green.withAlpha(41), borderRadius: BorderRadius.circular(16)),
                    child: Icon(Icons.mosque_outlined, color: p.greenSoft, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('الصلاة القادمة', style: TextStyle(fontSize: 12, color: p.greenSoft)),
                      if (next == null)
                        Text(official == null ? 'لا يتوفر جدول رسمي بعد' : 'لا يتوفر جدول رسمي لهذا التاريخ بعد',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))
                      else ...[
                        Text('${next.prayer.label} · ${timeLabel(next.time)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        Text(
                          nextInShift && untilEnd != null && untilEnd < const Duration(minutes: 30)
                              ? 'قبل نهاية دوامك بـ ${untilEnd.inMinutes} دقيقة'
                              : statusOf(next.time),
                          style: TextStyle(fontSize: 12, color: p.sub),
                        ),
                      ],
                    ]),
                  ),
                  if (next != null)
                    Text(hms(next.time.difference(now)),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.greenSoft)),
                ]),
              ),
              const SizedBox(height: 12),
              Segmented(labels: const ['مناوبة اليوم', 'مناوبة الغد'], index: _day, onChanged: (i) => setState(() => _day = i)),
              const SizedBox(height: 12),
              GlassCard(
                radius: 22,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        shift == null ? 'يوم راحة' : 'مناوبة ${shift.kind.label} · ${timeLabel(shift.start)} – ${timeLabel(shift.end)}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      inside.isEmpty ? 'لا صلاة داخل الدوام' : inside.length == 1 ? 'صلاة واحدة داخل دوامك' : inside.length == 2 ? 'صلاتان داخل دوامك' : '${inside.length} صلوات داخل دوامك',
                      style: TextStyle(fontSize: 12, color: p.greenSoft),
                    ),
                  ]),
                  if (shift != null) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 64,
                      child: LayoutBuilder(builder: (_, c) {
                        final w = c.maxWidth;
                        final total = shift.length.inSeconds;
                        return Stack(clipBehavior: Clip.none, children: [
                          Positioned(
                            top: 14,
                            left: 0,
                            right: 0,
                            child: Container(
                              height: 10,
                              decoration: BoxDecoration(color: shift.kind.color.withAlpha(140), borderRadius: BorderRadius.circular(5)),
                            ),
                          ),
                          for (final pt in inside)
                            PositionedDirectional(
                              top: 6,
                              start: (pt.time.difference(shift.start).inSeconds / total * w).clamp(35.0, w - 35) - 35,
                              child: SizedBox(
                                width: 70,
                                child: Column(children: [
                                  Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: p.bg,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.green, width: 3),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text('${pt.prayer.label} ${timeLabel(pt.time)}',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.greenSoft)),
                                ]),
                              ),
                            ),
                        ]);
                      }),
                    ),
                    Row(children: [
                      Text(timeLabel(shift.start), style: TextStyle(fontSize: 11, color: p.muted)),
                      const Spacer(),
                      Text(timeLabel(shift.end), style: TextStyle(fontSize: 11, color: p.muted)),
                    ]),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                radius: 22,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  if (!dayPrayers.available)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                          official == null
                              ? 'لم يُضَف الجدول الرسمي لهذه الدولة بعد. لا نعرض أوقاتًا محسوبة بدلًا منه.'
                              : 'لم يُنشر الجدول الرسمي لهذا التاريخ بعد. لا نعرض أوقاتًا محسوبة بدلًا منه.',
                          style: TextStyle(fontSize: 13, color: p.muted, height: 1.6)),
                    ),
                  for (var i = 0; i < dayPrayers.prayers.length; i++)
                    Builder(builder: (_) {
                      final pt = dayPrayers.prayers[i];
                      final st = statusOf(pt.time);
                      final during = st == 'أثناء الدوام';
                      return Container(
                        constraints: const BoxConstraints(minHeight: 46),
                        decoration: BoxDecoration(border: i == 4 ? null : Border(bottom: BorderSide(color: p.divider))),
                        child: Row(children: [
                          Expanded(child: Text(pt.prayer.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: during ? AppColors.green.withAlpha(36) : p.card,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(st, style: TextStyle(fontSize: 11, color: during ? p.greenSoft : p.muted)),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(width: 60, child: Text(timeLabel(pt.time), textAlign: TextAlign.left, style: const TextStyle(fontSize: 14))),
                        ]),
                      );
                    }),
                ]),
              ),
              if (official != null && official.covers(city)) ...[
                const SizedBox(height: 8),
                Text(
                  'المواقيت كما نشرتها ${official.source} لمنطقة ${official.cities[city.name]!.area}، دون أي حساب. '
                  'الجدول متوفر حتى ${dayMonth(lastOfficial!)} ${lastOfficial.year}، ويُحدَّث مع التطبيق.',
                  style: TextStyle(fontSize: 11, color: p.muted, height: 1.6),
                ),
              ],
              const SizedBox(height: 12),
              GlassCard(
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('تذكير قبل الصلاة أثناء الدوام', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      Text('قبلها بـ10 دقائق، بإشعار هادئ', style: TextStyle(fontSize: 11, color: p.muted)),
                    ]),
                  ),
                  AppSwitch(
                    label: 'تذكير قبل الصلاة',
                    value: prefs.notifyPrayer,
                    onChanged: (v) => ref.read(prefsProvider.notifier).save(prefs.copyWith(notifyPrayer: v)),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
