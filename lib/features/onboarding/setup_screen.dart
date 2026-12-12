import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/country.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

/// إعداد الاسم ونمط الدوام. يُستخدم أول مرة ومن الإعدادات للتعديل.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key, this.editing = false});
  final bool editing;

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _name = TextEditingController();
  int _mode = 0; // 0 ثابت، 1 مناوبات 8 ساعات، 2 مناوبات 12 ساعة
  WorkPattern _fixed = WorkPattern.fixedDefault();
  DateTime _anchor = dateOnly(DateTime.now());
  bool _saving = false;
  String _cc = activeCountry.code;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider).valueOrNull;
    _fixed = _fixed.copyWith(workdays: activeCountry.defaultWorkdays);
    if (p != null) {
      _name.text = p.name;
      final pat = p.pattern;
      if (pat != null) {
        if (pat.type == PatternType.fixed) {
          _mode = 0;
          _fixed = pat;
        } else {
          _mode = pat.cycle.length == 8 && pat.cycle[2] == ShiftKind.night ? 2 : 1;
          _anchor = pat.anchor;
        }
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  WorkPattern get _pattern => switch (_mode) {
        0 => _fixed,
        1 => WorkPattern.rotating8h(_anchor),
        _ => WorkPattern.rotating12h(_anchor),
      };

  Future<void> _pickTime(bool start) async {
    final t = _fixed.times[ShiftKind.work]!;
    final cur = start ? t.start : t.end;
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (picked == null) return;
    final m = picked.hour * 60 + picked.minute;
    setState(() => _fixed = _fixed.copyWith(times: {ShiftKind.work: start ? ShiftTimes(m, t.end) : ShiftTimes(t.start, m)}));
  }

  Future<void> _pickAnchor() async {
    final picked = await showDatePicker(context: context, initialDate: _anchor, firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (picked != null) setState(() => _anchor = dateOnly(picked));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    if (_cc != activeCountry.code) await changeCountry(ref, _cc);
    await ref.read(profileProvider.notifier).saveProfile(_name.text.trim(), _pattern);
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = _fixed.times[ShiftKind.work]!;
    const days = [7, 1, 2, 3, 4, 5, 6]; // من الأحد
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            ScreenHeader(title: widget.editing ? 'نمط الدوام' : 'لنجهّز مهنيفو لك'),
            const SectionLabel('اسمك'),
            TextField(controller: _name, decoration: const InputDecoration(hintText: 'مثال: محمد')),
            const SectionLabel('دولة العمل'),
            Segmented(
              labels: [for (final c in countries) c.name],
              index: countries.indexWhere((c) => c.code == _cc),
              onChanged: (i) => setState(() {
                _cc = countries[i].code;
                if (_mode == 0) _fixed = _fixed.copyWith(workdays: countryByCode(_cc).defaultWorkdays);
              }),
            ),
            const SectionLabel('نوع دوامك'),
            Segmented(labels: const ['ثابت', 'مناوبات 8س', 'مناوبات 12س'], index: _mode, onChanged: (i) => setState(() => _mode = i)),
            const SizedBox(height: 14),
            if (_mode == 0)
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('أيام العمل', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    for (var i = 0; i < 7; i++)
                      _DayChip(
                        label: shortDaysFromSunday[i],
                        on: _fixed.workdays.contains(days[i]),
                        onTap: () => setState(() {
                          final s = {..._fixed.workdays};
                          if (!s.remove(days[i])) s.add(days[i]);
                          _fixed = _fixed.copyWith(workdays: s);
                        }),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: _TimeBox(label: 'يبدأ', value: minutesToLabel(t.start), onTap: () => _pickTime(true))),
                    const SizedBox(width: 10),
                    Expanded(child: _TimeBox(label: 'ينتهي', value: minutesToLabel(t.end), onTap: () => _pickTime(false))),
                  ]),
                ]),
              )
            else
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_mode == 1 ? 'صباحي 2 · مسائي 2 · ليلي 2 · راحة 2' : 'نهاري 2 · ليلي 2 · راحة 4',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final k in _pattern.cycle)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: k.color.withAlpha(45), borderRadius: BorderRadius.circular(8)),
                        child: Text(k.label, style: const TextStyle(fontSize: 12)),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  for (final e in _pattern.times.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('${e.key.label}: ${minutesToLabel(e.value.start)} – ${minutesToLabel(e.value.end)}',
                          style: TextStyle(fontSize: 13, color: p.muted)),
                    ),
                  const SizedBox(height: 12),
                  _TimeBox(label: 'أول يوم في الدورة (أول صباحي)', value: fullDate(_anchor), onTap: _pickAnchor),
                ]),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving || (_mode == 0 && _fixed.workdays.isEmpty) ? null : _save,
              child: Text(widget.editing ? 'حفظ' : 'ابدأ'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 40,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? AppColors.blue : p.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? AppColors.blue : p.border),
        ),
        child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: on ? Colors.white : p.sub)),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}
