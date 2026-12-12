import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/country.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/events.dart';
import '../../domain/occasions.dart';
import '../../services/events_service.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../rights/rights_screen.dart' show openSource;

/// المؤتمرات والمعارض في المملكة: المواعيد الرسمية، والحالة، والتعارض مع دوامك.
class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});
  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  int _filter = 0; // 0 الكل، 1 أتابعها، 2 بلا تعارض
  final _sectors = <EventSector>{};
  bool _busy = false;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    final r = await ref.read(eventsRefreshProvider)();
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final view = ref.watch(eventsProvider);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final leaves = ref.watch(leavesProvider).valueOrNull;
    return Scaffold(
      body: SafeArea(
        child: view.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Text('تعذّر تحميل قائمة الفعاليات.', style: TextStyle(color: p.red)),
          ),
          data: (v) {
            final now = DateTime.now();
            List<EventConflict> conf(SaEvent e) =>
                pattern == null ? const [] : conflictsWith(e, pattern, onLeave: (d) => leaves?.isOnLeave(d) ?? false);
            bool keep(SaEvent e) {
              if (_sectors.isNotEmpty && !_sectors.contains(e.sector)) return false;
              if (_filter == 1 && !v.followed(e.id)) return false;
              if (_filter == 2 && (!e.hasDate || conf(e).isNotEmpty)) return false;
              return true;
            }

            final list = v.pack.events.where(keep).toList();
            final ongoing = <SaEvent>[], upcoming = <SaEvent>[], off = <SaEvent>[], ended = <SaEvent>[];
            for (final e in list) {
              final t = timingOf(e, now);
              switch (t.phase) {
                case EventPhase.ongoing:
                  ongoing.add(e);
                case EventPhase.upcoming:
                  upcoming.add(e);
                case EventPhase.postponed || EventPhase.cancelled:
                  off.add(e);
                case EventPhase.ended:
                  if (now.difference(e.end).inDays <= 45) ended.add(e);
              }
            }
            final sectorsPresent = {for (final e in v.pack.events) e.sector}.toList()..sort((a, b) => a.index.compareTo(b.index));

            Widget section(String title, List<SaEvent> items) => items.isEmpty
                ? const SizedBox.shrink()
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionLabel(title),
                    for (final e in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: EventTile(event: e, followed: v.followed(e.id), conflicts: conf(e), pattern: pattern),
                      ),
                  ]);

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                ScreenHeader(title: 'المؤتمرات والفعاليات', subtitle: 'في ${activeCountry.name}، بمواعيدها ومصادرها'),
                const SizedBox(height: 12),
                if (!v.prefs.changesSeen && v.prefs.changes.isNotEmpty) ...[
                  _ChangesCard(changes: v.prefs.changes),
                  const SizedBox(height: 10),
                ],
                _UpdateCard(view: v, busy: _busy, onRefresh: _refresh),
                const SizedBox(height: 12),
                Segmented(labels: const ['الكل', 'أتابعها', 'بلا تعارض'], index: _filter, onChanged: (i) => setState(() => _filter = i)),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final s in sectorsPresent)
                    FilterChip(
                      label: Text(s.label, style: const TextStyle(fontSize: 12)),
                      selected: _sectors.contains(s),
                      selectedColor: Color(s.color).withAlpha(60),
                      visualDensity: VisualDensity.compact,
                      onSelected: (on) => setState(() => on ? _sectors.add(s) : _sectors.remove(s)),
                    ),
                ]),
                if (_filter == 2 && pattern == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('حدّد جدول دوامك أولًا لمعرفة التعارض.', style: TextStyle(fontSize: 12, color: p.muted)),
                  ),
                const SizedBox(height: 6),
                section('قائمة الآن', ongoing),
                section('القادمة', upcoming),
                section('تأجلت أو أُلغيت', off),
                section('انتهت مؤخرًا', ended),
                if (ongoing.isEmpty && upcoming.isEmpty && off.isEmpty && ended.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      _filter == 1 ? 'لم تتابع أي فعالية بعد. اضغط النجمة لتتابع فعالية وتصلك تذكيراتها.' : 'لا توجد فعاليات تطابق التصفية.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  'لا نعرض أي فعالية دون مصدر. «رسمي» يعني موقع الجهة المنظمة أو موقعًا حكوميًا، و«خبر» يعني تقريرًا صحفيًا ينقل الإعلان. '
                  'المواعيد قد تتغيّر، فارجع إلى المصدر قبل الحضور.',
                  style: TextStyle(fontSize: 11, color: p.muted, height: 1.6),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _UpdateCard extends ConsumerWidget {
  const _UpdateCard({required this.view, required this.busy, required this.onRefresh});
  final EventsView view;
  final bool busy;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final u = view.pack.updatedAt;
    return GlassCard(
      radius: 20,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.verified_outlined, size: 18, color: p.greenSoft),
          const SizedBox(width: 6),
          Expanded(
            child: Text('القائمة محدّثة حتى ${dayMonth(u)} ${u.year}', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Pill(view.fromNetwork ? 'من الإنترنت' : 'مرفقة بالتطبيق', color: view.fromNetwork ? AppColors.blue : AppColors.green),
        ]),
        const SizedBox(height: 4),
        Text(fetchedLabel(view.prefs), style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('تحديث تلقائي من الإنترنت', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text('مرة يوميًا كحد أقصى. يُنزّل ملف القائمة فقط، ولا يُرسل أي بيانات عنك.',
                  style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.5)),
            ]),
          ),
          AppSwitch(
            label: 'تحديث تلقائي',
            value: view.prefs.auto,
            onChanged: (on) async {
              final n = ref.read(eventsPrefsProvider.notifier);
              await n.save(n.current.copyWith(auto: on));
              if (on) onRefresh();
            },
          ),
        ]),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: busy ? null : onRefresh,
            icon: busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh, size: 18),
            label: Text(busy ? 'جارٍ التحديث…' : 'تحديث الآن'),
          ),
        ),
      ]),
    );
  }
}

class _ChangesCard extends ConsumerWidget {
  const _ChangesCard({required this.changes});
  final List<EventChange> changes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    return GlassCard(
      radius: 20,
      color: AppColors.amber.withAlpha(26),
      borderColor: AppColors.amber.withAlpha(110),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.update, size: 18, color: p.amberSoft),
          const SizedBox(width: 6),
          const Expanded(child: Text('تغييرات في آخر تحديث', style: TextStyle(fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () {
              final n = ref.read(eventsPrefsProvider.notifier);
              n.save(n.current.copyWith(changesSeen: true));
            },
            child: const Text('تم'),
          ),
        ]),
        for (final c in changes.take(8))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '${c.title}: ', style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(text: c.type == ChangeType.added ? 'أُضيفت · ${c.detail}' : c.detail, style: TextStyle(color: p.sub)),
            ]), style: const TextStyle(fontSize: 12.5, height: 1.5)),
          ),
      ]),
    );
  }
}

Color phaseColor(BuildContext context, EventTiming t) => switch (t.phase) {
      EventPhase.ongoing => AppColors.green,
      EventPhase.upcoming => AppColors.blue,
      EventPhase.postponed => AppColors.amber,
      EventPhase.cancelled => context.pal.red,
      EventPhase.ended => context.pal.muted,
    };

String conflictLabel(SaEvent e, List<EventConflict> c) {
  if (c.isEmpty) return 'لا تعارض مع دوامك';
  if (c.length == e.days) return 'كل أيامها فيها دوام';
  return '${daysWord(c.length)} فيها دوام من أصل ${daysWord(e.days)}';
}

class EventTile extends ConsumerWidget {
  const EventTile({super.key, required this.event, required this.followed, required this.conflicts, required this.pattern});
  final SaEvent event;
  final bool followed;
  final List<EventConflict> conflicts;
  final WorkPattern? pattern;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final e = event;
    final t = timingOf(e, DateTime.now());
    final c = Color(e.sector.color);
    final muted = !e.hasDate || t.phase == EventPhase.ended;
    return GlassCard(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      onTap: () => showEventDetails(context, e),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 50,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: c.withAlpha(muted ? 18 : 36), borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Text(e.hasDate ? '${e.start.day}' : '—', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: muted ? p.muted : c)),
            Text(e.hasDate ? arabicMonths[e.start.month - 1] : e.status.label, style: TextStyle(fontSize: 9.5, color: p.sub), textAlign: TextAlign.center),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  decoration: e.status == EventStatus.cancelled ? TextDecoration.lineThrough : null,
                )),
            const SizedBox(height: 2),
            Text(
              [e.kind.label, if (e.hasDate) '${e.dateRange} · ${daysWord(e.days)}', e.venue ?? e.city].join(' · '),
              style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.4),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(t.label(e), color: phaseColor(context, t), dot: t.phase == EventPhase.ongoing),
              if (e.status == EventStatus.rescheduled) Pill('تغيّر الموعد', color: AppColors.amber),
              if (pattern != null && e.hasDate && t.phase != EventPhase.ended)
                Pill(conflictLabel(e, conflicts), color: conflicts.isEmpty ? AppColors.green : AppColors.amber),
            ]),
          ]),
        ),
        IconButton(
          tooltip: followed ? 'إلغاء المتابعة' : 'تابع وذكّرني',
          onPressed: () => ref.read(eventsPrefsProvider.notifier).toggleFollow(e.id),
          icon: Icon(followed ? Icons.star_rounded : Icons.star_outline_rounded, color: followed ? AppColors.amber : p.muted),
        ),
      ]),
    );
  }
}

Future<void> showEventDetails(BuildContext context, SaEvent e) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _EventSheet(event: e),
    );

class _EventSheet extends ConsumerWidget {
  const _EventSheet({required this.event});
  final SaEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final e = event;
    final followed = ref.watch(eventsPrefsProvider).valueOrNull?.followed.contains(e.id) ?? false;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final leaves = ref.watch(leavesProvider).valueOrNull;
    final conflicts = pattern == null ? const <EventConflict>[] : conflictsWith(e, pattern, onLeave: (d) => leaves?.isOnLeave(d) ?? false);
    final t = timingOf(e, DateTime.now());

    Widget row(IconData icon, String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: p.blueSoft),
            const SizedBox(width: 10),
            SizedBox(width: 92, child: Text(label, style: TextStyle(fontSize: 12.5, color: p.muted))),
            Expanded(child: Text(value, style: TextStyle(fontSize: 13.5, height: 1.5, color: color))),
          ]),
        );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (_, scroll) => SafeArea(
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(e.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.4)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(t.label(e), color: phaseColor(context, t), dot: t.phase == EventPhase.ongoing),
              Pill('${e.kind.label} · ${e.sector.label}', color: Color(e.sector.color)),
              if (e.status != EventStatus.scheduled) Pill(e.status.label, color: e.status == EventStatus.cancelled ? p.red : AppColors.amber),
            ]),
            const SizedBox(height: 10),
            if (e.hasDate) ...[
              row(Icons.event, 'التاريخ', '${fullDate(e.start)}${e.days > 1 ? '\nإلى ${fullDate(e.end)} ${e.end.year}' : ' ${e.start.year}'}'),
              row(Icons.brightness_3_outlined, 'بالهجري', e.days > 1 ? '${hijriLabel(e.start)} – ${hijriLabel(e.end)}' : hijriLabel(e.start)),
              row(Icons.date_range, 'المدة', daysWord(e.days)),
            ] else
              row(Icons.event_busy, 'الموعد', e.status == EventStatus.cancelled ? 'أُلغيت الفعالية' : 'مؤجلة، والموعد الجديد لم يُعلن بعد',
                  color: AppColors.amber),
            if (e.prevStart != null)
              row(Icons.history, 'الموعد السابق', rangeLabel(e.prevStart!, e.prevEnd ?? e.prevStart!), color: p.muted),
            row(Icons.schedule, 'الأوقات', e.hours?.label ?? 'لم تُعلن رسميًا بعد', color: e.hours == null ? p.muted : null),
            row(Icons.place_outlined, 'المكان', [if (e.venue != null) e.venue!, e.city].join('، ')),
            if (e.organizer != null) row(Icons.apartment, 'الجهة المنظمة', e.organizer!),
            if (e.note != null) ...[
              const SizedBox(height: 4),
              Text(e.note!, style: TextStyle(fontSize: 12.5, color: p.sub, height: 1.6)),
            ],
            if (pattern != null && e.hasDate && t.phase != EventPhase.ended) ...[
              const SizedBox(height: 12),
              GlassCard(
                radius: 16,
                padding: const EdgeInsets.all(12),
                color: (conflicts.isEmpty ? AppColors.green : AppColors.amber).withAlpha(22),
                borderColor: (conflicts.isEmpty ? AppColors.green : AppColors.amber).withAlpha(90),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('مع جدول دوامك', style: TextStyle(fontWeight: FontWeight.w700, color: conflicts.isEmpty ? p.greenSoft : p.amberSoft)),
                  const SizedBox(height: 4),
                  Text(
                    conflicts.isEmpty
                        ? 'كل أيامها بلا دوام أو في إجازة، تقدر تحضرها.'
                        : '${conflictLabel(e, conflicts)}. ${freeDays(e, conflicts) > 0 ? 'تقدر تحضر في ${daysWord(freeDays(e, conflicts))} بلا دوام.' : 'تحتاج إجازة أو تبديل مناوبة للحضور.'}',
                    style: TextStyle(fontSize: 12.5, color: p.sub, height: 1.5),
                  ),
                  for (final c in conflicts)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '• ${fullDate(c.day)}: ${c.shift.kind.label} ${timeLabel(c.shift.start)}–${timeLabel(c.shift.end)}'
                        '${c.overlapsHours ? ' (يتقاطع مع أوقات الدخول)' : e.hours != null ? ' (لا يتقاطع مع أوقات الدخول)' : ''}',
                        style: TextStyle(fontSize: 12, color: p.sub),
                      ),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => ref.read(eventsPrefsProvider.notifier).toggleFollow(e.id),
              icon: Icon(followed ? Icons.star_rounded : Icons.star_outline_rounded),
              label: Text(followed ? 'تتابعها · إلغاء المتابعة' : 'تابع وذكّرني قبلها بيوم'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openSource(context, e.source.url),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text('المصدر: ${e.source.label}', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Pill(e.source.official ? 'مصدر رسمي' : 'خبر صحفي', color: e.source.official ? AppColors.green : AppColors.amber),
              const SizedBox(width: 8),
              Text('آخر تحقق: ${dayMonth(e.verifiedAt)} ${e.verifiedAt.year}', style: TextStyle(fontSize: 11.5, color: p.muted)),
            ]),
          ],
        ),
      ),
    );
  }
}
