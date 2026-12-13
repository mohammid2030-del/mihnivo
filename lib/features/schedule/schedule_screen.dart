import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/country.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/events.dart';
import '../../domain/deposits.dart';
import '../../domain/occasions.dart';
import '../../services/events_service.dart';
import '../events/events_screen.dart' show showEventDetails;
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../onboarding/setup_screen.dart';
import '../geo/geo_banner.dart';
import '../live/live_mini_card.dart';
import '../paywall/paywall_screen.dart';
import '../registry.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key, this.standalone = false});
  final bool standalone;
  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  int _view = 1; // 0 أسبوع، 1 شهر، 2 سنة
  late DateTime _anchor; // أول يوم من الفترة المعروضة
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _anchor = DateTime(today.year, today.month);
    _selected = today;
  }

  void _setView(int v) {
    setState(() {
      _view = v;
      _anchor = switch (v) {
        0 => weekStart(_selected),
        1 => DateTime(_selected.year, _selected.month),
        _ => DateTime(_selected.year),
      };
    });
  }

  void _move(int delta) => setState(() {
        _anchor = switch (_view) {
          0 => _anchor.add(Duration(days: 7 * delta)),
          1 => DateTime(_anchor.year, _anchor.month + delta),
          _ => DateTime(_anchor.year + delta),
        };
      });

  String get _title => switch (_view) {
        0 => '${dayMonth(_anchor)} – ${dayMonth(_anchor.add(const Duration(days: 6)))}',
        1 => '${arabicMonths[_anchor.month - 1]} ${_anchor.year}',
        _ => '${_anchor.year}',
      };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final leaves = ref.watch(leavesProvider).valueOrNull;
    if (pattern == null) return const SizedBox.shrink();
    final today = dateOnly(DateTime.now());
    final sel = instanceOn(pattern, _selected);
    final selKind = kindOn(pattern, _selected);
    final onLeave = leaves?.isOnLeave(_selected) ?? false;
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final kinds = {for (final k in OccasionKind.values) if (!prefs.hiddenOccasions.contains(k.name)) k};
    final occFrom = _anchor.subtract(const Duration(days: 7));
    final occTo = DateTime(_anchor.year + (_view == 2 ? 1 : 0), _anchor.month + (_view == 2 ? 0 : 2));
    final deposits = ref.watch(depositsProvider).valueOrNull ?? const DepositsPrefs();
    final occ = [
      ...occasionsBetween(occFrom, occTo, kinds: kinds, country: activeCountry.code),
      if (kinds.contains(OccasionKind.deposit)) ...depositOccasions(deposits.active(activeCountry.code), occFrom, occTo, country: activeCountry.code),
    ]..sort((a, b) => a.start.compareTo(b.start));
    final selOcc = occasionsOn(occ, _selected);
    final evs = ref.watch(eventsProvider).valueOrNull?.pack.events ?? const <SaEvent>[];
    final selEv = eventsOn(evs, _selected);
    final periodEnd = switch (_view) {
      0 => _anchor.add(const Duration(days: 7)),
      1 => DateTime(_anchor.year, _anchor.month + 1),
      _ => DateTime(_anchor.year + 1),
    };
    final periodOcc = occ.where((o) => !o.end.isBefore(_anchor) && o.start.isBefore(periodEnd)).toList();

    final usedKinds = <ShiftKind>{
      ...(pattern.type == PatternType.fixed ? [ShiftKind.work] : pattern.cycle),
      ShiftKind.off,
    };

    Widget dayCell(DateTime day, {double height = 46}) {
      final kind = kindOn(pattern, day);
      final isSel = day == _selected;
      final isToday = day == today;
      final leave = leaves?.isOnLeave(day) ?? false;
      final dayOcc = occasionsOn(occ, day);
      final holiday = isOfficialHoliday(occ, day);
      final dayEv = eventsOn(evs, day);
      return Semantics(
        button: true,
        selected: isSel,
        label: '${dayMonth(day)}، ${leave ? 'إجازة' : kind.label}${dayOcc.isEmpty ? '' : '، ${dayOcc.map((o) => o.title).join('، ')}'}${dayEv.isEmpty ? '' : '، ${dayEv.map((e) => e.title).join('، ')}'}',
        child: InkWell(
          onTap: () => setState(() => _selected = day),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: isSel ? AppColors.blue.withAlpha(51) : (p.dark ? const Color(0x08FFFFFF) : const Color(0x080E1A33)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                width: 1.5,
                color: isSel ? AppColors.blue : (isToday ? p.sub.withAlpha(153) : Colors.transparent),
              ),
            ),
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${day.day}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: holiday ? Color(OccasionKind.holiday.color) : null)),
                  const SizedBox(height: 4),
                  Container(
                    width: 18,
                    height: 4,
                    decoration: BoxDecoration(color: leave ? AppColors.green : kind.color, borderRadius: BorderRadius.circular(2)),
                  ),
                ]),
              ),
              if (dayOcc.isNotEmpty)
                PositionedDirectional(
                  top: 4,
                  end: 4,
                  child: Container(width: 6, height: 6, decoration: BoxDecoration(color: Color(dayOcc.first.kind.color), shape: BoxShape.circle)),
                ),
              if (dayEv.isNotEmpty)
                PositionedDirectional(
                  top: 4,
                  start: 4,
                  child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: AppColors.violet, shape: BoxShape.circle)),
                ),
            ]),
          ),
        ),
      );
    }

    Widget body;
    if (_view == 0) {
      body = Column(children: [
        for (var i = 0; i < 7; i++)
          Builder(builder: (_) {
            final d = _anchor.add(Duration(days: i));
            final s = instanceOn(pattern, d);
            final leave = leaves?.isOnLeave(d) ?? false;
            final isSel = d == _selected;
            return InkWell(
              onTap: () => setState(() => _selected = d),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: isSel ? AppColors.blue.withAlpha(30) : null,
                  border: Border(bottom: BorderSide(color: p.divider)),
                ),
                child: Row(children: [
                  Container(width: 6, height: 30, decoration: BoxDecoration(color: leave ? AppColors.green : kindOn(pattern, d).color, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 10),
                  SizedBox(width: 90, child: Text('${weekdayName(d)} ${d.day}', style: TextStyle(fontWeight: d == today ? FontWeight.w700 : FontWeight.w500))),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(
                        leave ? 'إجازة' : (s == null ? 'راحة' : '${s.kind.label} · ${timeLabel(s.start)} – ${timeLabel(s.end)}'),
                        style: TextStyle(fontSize: 13, color: p.sub),
                      ),
                      for (final o in occasionsOn(occ, d))
                        Text(o.title, style: TextStyle(fontSize: 11.5, color: Color(o.kind.color), fontWeight: FontWeight.w600)),
                      for (final e in eventsOn(evs, d))
                        Text('• ${e.title}', style: const TextStyle(fontSize: 11.5, color: AppColors.violet, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ]),
              ),
            );
          }),
      ]);
    } else if (_view == 1) {
      final daysInMonth = DateTime(_anchor.year, _anchor.month + 1, 0).day;
      final leading = _anchor.weekday % 7;
      body = Column(children: [
        Row(children: [
          for (final d in shortDaysFromSunday)
            Expanded(child: Text(d, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: p.muted))),
        ]),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: leading + daysInMonth,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7, mainAxisSpacing: 5, crossAxisSpacing: 5, mainAxisExtent: 46),
          itemBuilder: (_, i) => i < leading
              ? const SizedBox.shrink()
              : dayCell(DateTime(_anchor.year, _anchor.month, i - leading + 1)),
        ),
      ]);
    } else {
      body = GridView.count(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.15,
        children: [
          for (var m = 1; m <= 12; m++)
            Builder(builder: (_) {
              final first = DateTime(_anchor.year, m);
              final days = DateTime(_anchor.year, m + 1, 0).day;
              var work = 0;
              for (var d = 1; d <= days; d++) {
                if (instanceOn(pattern, DateTime(_anchor.year, m, d)) != null) work++;
              }
              final isCur = first.year == today.year && first.month == today.month;
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() {
                  _view = 1;
                  _anchor = first;
                }),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: p.dark ? const Color(0x08FFFFFF) : const Color(0x080E1A33),
                    border: Border.all(color: isCur ? AppColors.blue : Colors.transparent, width: 1.5),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(arabicMonths[m - 1], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text('$work يوم عمل', style: TextStyle(fontSize: 11, color: p.muted)),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(value: work / days, minHeight: 4, backgroundColor: p.track, color: AppColors.blue),
                    ),
                  ]),
                ),
              );
            }),
        ],
      );
    }

    final page = GlowBackground(
      left: -120,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, widget.standalone ? 32 : 110),
          children: [
            ScreenHeader(
              title: widget.standalone ? 'جدول الدوام' : 'دوامي',
              back: widget.standalone,
              trailing: SquareButton(
                icon: Icons.edit_calendar_outlined,
                label: 'تعديل نمط الدوام',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupScreen(editing: true))),
              ),
            ),
            const SizedBox(height: 12),
            if (!widget.standalone) ...[
              const GeoBanner(),
              const LiveMiniCard(),
              const SizedBox(height: 10),
              FeatureGrid(items: [for (final id in const ['attendance', 'geo', 'leaves', 'events', 'rights', 'prayer', 'ready', 'life']) featureById(id)]),
              const SizedBox(height: 14),
            ],
            Segmented(labels: const ['أسبوع', 'شهر', 'سنة'], index: _view, onChanged: _setView),
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.all(14),
              radius: 24,
              child: Column(children: [
                Row(children: [
                  IconButton(
                    tooltip: 'السابق',
                    onPressed: () => _move(-1),
                    style: IconButton.styleFrom(backgroundColor: p.card, minimumSize: const Size(40, 40)),
                    icon: Icon(Icons.chevron_left, color: p.sub),
                  ),
                  Expanded(child: Text(_title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  IconButton(
                    tooltip: 'التالي',
                    onPressed: () => _move(1),
                    style: IconButton.styleFrom(backgroundColor: p.card, minimumSize: const Size(40, 40)),
                    icon: Icon(Icons.chevron_right, color: p.sub),
                  ),
                ]),
                const SizedBox(height: 10),
                body,
              ]),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 14, runSpacing: 6, children: [
              for (final k in usedKinds) _legend(context, k.color, k.label),
              _legend(context, AppColors.green, 'إجازة'),
              _legend(context, Color(OccasionKind.holiday.color), 'مناسبة'),
              _legend(context, AppColors.violet, 'مؤتمر أو معرض'),
            ]),
            const SizedBox(height: 12),
            GlassCard(
              radius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(width: 6, decoration: BoxDecoration(color: onLeave ? AppColors.green : selKind.color, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${fullDate(_selected)}${_selected == today ? ' · اليوم' : ''} · ${hijriLabel(_selected)}', style: TextStyle(fontSize: 12, color: p.muted)),
                      Text(onLeave ? 'إجازة' : (sel == null ? 'يوم راحة' : 'مناوبة ${sel.kind.label}'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      Text(
                        onLeave || sel == null
                            ? 'استمتع بيومك'
                            : '${timeLabel(sel.start)} – ${timeLabel(sel.end)}${sel.end.day != sel.start.day ? ' (اليوم التالي)' : ''}',
                        style: TextStyle(fontSize: 13, color: p.sub),
                      ),
                      for (final o in selOcc) ...[
                        const SizedBox(height: 6),
                        Text('${o.isHoliday ? '🎉 ' : ''}${o.title}${o.hijri ? ' (تقديري)' : ''}',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(o.kind.color))),
                        if (o.note != null) Text(o.note!, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.5)),
                      ],
                      for (final e in selEv) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => showEventDetails(context, e),
                          child: Text('• ${e.title} · ${e.hours?.label ?? e.kind.label}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.violet, decoration: TextDecoration.underline)),
                        ),
                      ],
                    ]),
                  ),
                  if (sel != null && !onLeave)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(8)),
                        child: Text('${hoursLabel(sel.length)} ساعات', style: TextStyle(fontSize: 12, color: p.sub)),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            OccasionsCard(occasions: periodOcc, prefs: prefs, title: _view == 2 ? 'مناسبات ${_anchor.year}' : 'مناسبات $_title'),
            const SizedBox(height: 12),
            GlassCard(
              radius: 20,
              color: AppColors.blue.withAlpha(26),
              borderColor: AppColors.blue.withAlpha(110),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaywallScreen(feature: 'استيراد الجدول من صورة'))),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: AppColors.blue.withAlpha(46), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.image_outlined, color: p.blueSoft, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('استيراد الجدول من صورة', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    Text('يُقرأ على جهازك فقط، بدون رفع', style: TextStyle(fontSize: 11, color: p.muted)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: p.sub, borderRadius: BorderRadius.circular(6)),
                  child: Text('PRO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: p.bg)),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
    return widget.standalone ? Scaffold(body: page) : page;
  }

  Widget _legend(BuildContext context, Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12, color: context.pal.sub)),
      ]);
}

/// قائمة مناسبات الفترة مع تصفية الأنواع.
class OccasionsCard extends ConsumerWidget {
  const OccasionsCard({super.key, required this.occasions, required this.prefs, required this.title});
  final List<Occasion> occasions;
  final Prefs prefs;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    return GlassCard(
      radius: 20,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in OccasionKind.values)
            FilterChip(
              label: Text(k.label, style: const TextStyle(fontSize: 12)),
              selected: !prefs.hiddenOccasions.contains(k.name),
              selectedColor: Color(k.color).withAlpha(60),
              visualDensity: VisualDensity.compact,
              onSelected: (v) {
                final h = {...prefs.hiddenOccasions};
                v ? h.remove(k.name) : h.add(k.name);
                ref.read(prefsProvider.notifier).save(prefs.copyWith(hiddenOccasions: h.toList()));
              },
            ),
        ]),
        const SizedBox(height: 8),
        if (occasions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('لا توجد مناسبات في هذه الفترة.', style: TextStyle(fontSize: 13, color: p.muted)),
          ),
        for (final o in occasions)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(color: Color(o.kind.color).withAlpha(36), borderRadius: BorderRadius.circular(10)),
                child: Column(children: [
                  Text('${o.start.day}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(o.kind.color))),
                  Text(arabicMonths[o.start.month - 1], style: TextStyle(fontSize: 9.5, color: p.sub)),
                ]),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(
                    [
                      o.kind.label,
                      if (o.days > 1) '${o.days} ${o.days <= 10 ? 'أيام' : 'يومًا'} حتى ${dayMonth(o.end)}',
                      if (o.hijri) 'تقديري حسب أم القرى',
                    ].join(' · '),
                    style: TextStyle(fontSize: 11.5, color: p.muted),
                  ),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 4),
        Text('التواريخ الهجرية محسوبة بتقويم أم القرى، والموعد النهائي للعيدين ورمضان يحدده الإعلان الرسمي.',
            style: TextStyle(fontSize: 11, color: p.muted, height: 1.5)),
      ]),
    );
  }
}
