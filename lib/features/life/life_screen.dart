import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/country.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../domain/assistant.dart';
import '../../domain/life.dart';
import '../../domain/deposits.dart';
import '../../domain/occasions.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class LifeScreen extends ConsumerStatefulWidget {
  const LifeScreen({super.key});
  @override
  ConsumerState<LifeScreen> createState() => _LifeScreenState();
}

class _LifeScreenState extends ConsumerState<LifeScreen> {
  int _days = 14;

  Future<void> _edit([PersonalEvent? e, DateTime? start, EventKind? kind]) async {
    final r = await showModalBottomSheet<PersonalEvent>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EventSheet(event: e, start: start, kind: kind),
    );
    if (r != null) await ref.read(lifeProvider.notifier).upsert(r);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final today = dateOnly(now);
    final events = ref.watch(lifeProvider).valueOrNull?.events ?? const <PersonalEvent>[];
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final isOff = leaveDayChecker(ref.watch(leavesProvider).valueOrNull ?? const LeavesState());
    final conf = pattern == null ? const <EventConflict>[] : conflicts(pattern, events, now, days: _days, isOff: isOff);
    final conflictIds = {for (final c in conf) c.event.id};
    final slots = pattern == null ? const <FreeSlot>[] : freeSlots(pattern, events, now).take(4).toList();
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final occKinds = {for (final k in OccasionKind.values) if (!prefs.hiddenOccasions.contains(k.name)) k};
    final occ = [
      ...occasionsBetween(today, today.add(Duration(days: _days)), kinds: occKinds, country: activeCountry.code),
      if (occKinds.contains(OccasionKind.deposit))
        ...depositOccasions((ref.watch(depositsProvider).valueOrNull ?? const DepositsPrefs()).active(activeCountry.code), today,
            today.add(Duration(days: _days)), country: activeCountry.code),
    ]..sort((a, b) => a.start.compareTo(b.start));
    final tasks = events.where((e) => e.kind == EventKind.task && !e.done && !e.spanEnd.isBefore(today)).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('إضافة'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          children: [
            const ScreenHeader(title: 'حياتك خارج الدوام', subtitle: 'مواعيدك ومناسباتك ومهامك مع جدول دوامك'),
            const SizedBox(height: 14),
            if (conf.isNotEmpty) ...[
              GlassCard(
                borderColor: p.red.withAlpha(110),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.warning_amber_rounded, color: p.red, size: 20),
                    const SizedBox(width: 8),
                    Text('${conf.length == 1 ? 'تعارض واحد' : '${conf.length} تعارضات'} مع الدوام',
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.red)),
                  ]),
                  const SizedBox(height: 8),
                  for (final c in conf.take(3))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '«${c.event.title}» ${fullDate(c.event.spanStart)} — مناوبة ${c.shift.kind.label} '
                        '${timeLabel(c.shift.start)}–${timeLabel(c.shift.end)}',
                        style: TextStyle(fontSize: 13, color: p.sub, height: 1.5),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            if (slots.isNotEmpty) ...[
              const SectionLabel('أوقات مناسبة لأنشطتك'),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: slots.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final s = slots[i];
                    return GlassCard(
                      padding: const EdgeInsets.all(12),
                      onTap: () => _edit(null, s.start, EventKind.free),
                      child: SizedBox(
                        width: 150,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(dateOnly(s.start) == today ? 'اليوم' : (daysBetween(today, s.start) == 1 ? 'غدًا' : fullDate(s.start)),
                              style: TextStyle(fontSize: 12, color: p.muted)),
                          const SizedBox(height: 4),
                          Text('${timeLabel(s.start)} – ${timeLabel(s.end)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('${durationAr(s.length.inMinutes)} متاحة', style: TextStyle(fontSize: 11.5, color: p.greenSoft)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('بين 9 صباحًا و10 مساءً، مع ساعة قبل الدوام وبعده للطريق والراحة.',
                    style: TextStyle(fontSize: 11, color: p.muted)),
              ),
              const SizedBox(height: 16),
            ],
            if (tasks.isNotEmpty) ...[
              const SectionLabel('مهامك'),
              CardList(children: [
                for (var i = 0; i < tasks.length; i++)
                  _TaskRow(task: tasks[i], last: i == tasks.length - 1, onEdit: () => _edit(tasks[i])),
              ]),
              const SizedBox(height: 16),
            ],
            Row(children: [
              const Expanded(child: SectionLabel('جدولك الموحّد')),
              TextButton(
                onPressed: () => setState(() => _days = _days == 14 ? 30 : 14),
                child: Text(_days == 14 ? 'عرض 30 يومًا' : 'عرض 14 يومًا'),
              ),
            ]),
            for (var i = 0; i < _days; i++)
              _DayRow(
                day: today.add(Duration(days: i)),
                today: today,
                pattern: pattern,
                onLeave: isOff(today.add(Duration(days: i))),
                events: events.where((e) => e.coversDay(today.add(Duration(days: i))) && e.kind != EventKind.task).toList(),
                conflictIds: conflictIds,
                occasions: occasionsOn(occ, today.add(Duration(days: i))),
                onTap: _edit,
                onAdd: (d) => _edit(null, d.add(const Duration(hours: 17))),
              ),
            const SizedBox(height: 12),
            Text('الاستيراد من تقويم الجهاز غير متاح في هذا الإصدار، وسيُضاف لاحقًا بعد طلب إذنك. كل المواعيد محفوظة على جهازك فقط.',
                style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.6)),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({required this.task, required this.last, required this.onEdit});
  final PersonalEvent task;
  final bool last;
  final VoidCallback onEdit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    return InkWell(
      onTap: onEdit,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.divider))),
        child: Row(children: [
          Checkbox(
            value: task.done,
            onChanged: (v) => ref.read(lifeProvider.notifier).upsert(task.copyWith(done: v ?? false)),
          ),
          Expanded(child: Text(task.title)),
          Text(dayMonth(task.start), style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(width: 8),
        ]),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.today,
    required this.pattern,
    required this.onLeave,
    required this.events,
    required this.conflictIds,
    required this.occasions,
    required this.onTap,
    required this.onAdd,
  });
  final List<Occasion> occasions;
  final DateTime day, today;
  final WorkPattern? pattern;
  final bool onLeave;
  final List<PersonalEvent> events;
  final Set<String> conflictIds;
  final void Function(PersonalEvent) onTap;
  final void Function(DateTime) onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shift = pattern == null ? null : instanceOn(pattern!, day);
    final isToday = day == today;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 52,
          child: Column(children: [
            Text(weekdayName(day).replaceFirst('ال', ''), style: TextStyle(fontSize: 11, color: isToday ? p.blueSoft : p.muted)),
            Text('${day.day}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: isToday ? p.blueSoft : null)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isToday ? p.blueSoft.withAlpha(110) : p.border),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: onLeave ? AppColors.green : (shift?.kind.color ?? ShiftKind.off.color),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    onLeave
                        ? 'إجازة'
                        : shift == null
                            ? 'راحة'
                            : '${shift.kind.label} · ${timeLabel(shift.start)}–${timeLabel(shift.end)}',
                    style: TextStyle(fontSize: 13, color: p.sub),
                  ),
                ),
                InkWell(
                  onTap: () => onAdd(day),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.add_circle_outline, size: 20, color: p.muted, semanticLabel: 'إضافة موعد في ${fullDate(day)}'),
                  ),
                ),
              ]),
              for (final o in occasions)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Icon(o.isHoliday ? Icons.celebration_outlined : Icons.event_available_outlined, size: 14, color: Color(o.kind.color)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(o.title, style: TextStyle(fontSize: 12.5, color: Color(o.kind.color), fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              for (final e in events)
                InkWell(
                  onTap: () => onTap(e),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(e.kind.color), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(e.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                      if (conflictIds.contains(e.id) && shift != null && !onLeave) Icon(Icons.warning_amber_rounded, size: 16, color: p.red),
                      const SizedBox(width: 4),
                      Text(e.allDay ? 'طوال اليوم' : timeLabel(e.start), style: TextStyle(fontSize: 12, color: p.muted)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class EventSheet extends ConsumerStatefulWidget {
  const EventSheet({super.key, this.event, this.start, this.kind});
  final PersonalEvent? event;
  final DateTime? start;
  final EventKind? kind;
  @override
  ConsumerState<EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends ConsumerState<EventSheet> {
  late final _title = TextEditingController(text: widget.event?.title ?? '');
  late EventKind _kind = widget.event?.kind ?? widget.kind ?? EventKind.appointment;
  late DateTime _start = widget.event?.start ?? widget.start ?? _roundHour(DateTime.now().add(const Duration(hours: 1)));
  late Duration _len = widget.event == null ? const Duration(hours: 1) : widget.event!.end.difference(widget.event!.start);
  late bool _allDay = widget.event?.allDay ?? false;
  late int _days = widget.event == null ? 1 : daysBetween(widget.event!.start, widget.event!.end) + 1;
  late int _remind = widget.event?.remindBefore ?? 60;

  static DateTime _roundHour(DateTime d) => DateTime(d.year, d.month, d.day, d.hour);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  PersonalEvent _build() {
    final id = widget.event?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final start = _allDay ? dateOnly(_start) : _start;
    final end = _allDay ? dateOnly(_start).add(Duration(days: _days - 1)) : _start.add(_len);
    return PersonalEvent(
      id: id,
      title: _title.text.trim().isEmpty ? _kind.label : _title.text.trim(),
      kind: _kind,
      start: start,
      end: end,
      allDay: _allDay,
      done: widget.event?.done ?? false,
      remindBefore: _remind,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final preview = _build();
    final conflict = pattern == null ? null : conflicts(pattern, [preview], preview.spanStart.subtract(const Duration(seconds: 1)), days: 400);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.event == null ? 'إضافة' : 'تعديل', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in EventKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: k == _kind,
                selectedColor: Color(k.color).withAlpha(70),
                onSelected: (_) => setState(() {
                  _kind = k;
                  if (k == EventKind.vacation || k == EventKind.family) _allDay = k == EventKind.vacation || _allDay;
                }),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان')),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('طوال اليوم'),
            value: _allDay,
            onChanged: (v) => setState(() => _allDay = v),
          ),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(fullDate(_start)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _start,
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                  );
                  if (d != null) setState(() => _start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute));
                },
              ),
            ),
            if (!_allDay) ...[
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
                  if (t != null) setState(() => _start = DateTime(_start.year, _start.month, _start.day, t.hour, t.minute));
                },
                child: Text(timeLabel(_start)),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          if (_allDay)
            _stepper('عدد الأيام', '$_days', _days > 1 ? () => setState(() => _days--) : null, _days < 60 ? () => setState(() => _days++) : null)
          else
            _stepper('المدة', durationAr(_len.inMinutes), _len.inMinutes > 15 ? () => setState(() => _len -= const Duration(minutes: 15)) : null,
                _len.inHours < 24 ? () => setState(() => _len += const Duration(minutes: 15)) : null),
          const SizedBox(height: 6),
          Text('التذكير', style: TextStyle(fontSize: 13, color: p.sub)),
          const SizedBox(height: 6),
          Segmented(
            labels: const ['بدون', '15 د', 'ساعة', 'يوم'],
            index: const [0, 15, 60, 1440].indexOf(_remind).clamp(0, 3),
            onChanged: (i) => setState(() => _remind = const [0, 15, 60, 1440][i]),
          ),
          if (conflict != null && conflict.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              Icon(Icons.warning_amber_rounded, color: p.red, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'يتعارض مع مناوبة ${conflict.first.shift.kind.label} (${timeLabel(conflict.first.shift.start)}–${timeLabel(conflict.first.shift.end)}).',
                  style: TextStyle(color: p.red, fontSize: 13),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 16),
          Row(children: [
            if (widget.event != null)
              TextButton(
                onPressed: () {
                  ref.read(lifeProvider.notifier).remove(widget.event!.id);
                  Navigator.pop(context);
                },
                child: Text('حذف', style: TextStyle(color: p.red)),
              ),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(context, _build()), child: const Text('حفظ')),
          ]),
        ]),
      ),
    );
  }

  Widget _stepper(String label, String value, VoidCallback? dec, VoidCallback? inc) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(tooltip: 'إنقاص', onPressed: dec, icon: const Icon(Icons.remove_circle_outline)),
        SizedBox(width: 90, child: Text(value, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
        IconButton(tooltip: 'زيادة', onPressed: inc, icon: const Icon(Icons.add_circle_outline)),
      ]);
}
