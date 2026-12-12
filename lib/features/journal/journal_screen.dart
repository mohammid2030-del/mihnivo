import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/journal.dart';
import '../../services/secure_files.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import 'journal_pdf.dart';

const _moods = ['😣', '🙁', '😐', '🙂', '😄'];

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});
  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> with WidgetsBindingObserver {
  bool? _unlocked;
  String _q = '';
  final Set<JournalCategory> _cats = {};
  DateTimeRange? _range;
  final Set<int> _selected = {};
  bool _selecting = false;
  DateTime? _bgAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkLock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SecureFiles.instance.clearTemp();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lock = ref.read(prefsProvider).valueOrNull?.journalLock ?? false;
    if (!lock) return;
    if (state == AppLifecycleState.paused) _bgAt = DateTime.now();
    if (state == AppLifecycleState.resumed && _bgAt != null && DateTime.now().difference(_bgAt!) > const Duration(minutes: 2)) {
      setState(() => _unlocked = false);
      _checkLock();
    }
  }

  Future<void> _checkLock() async {
    final prefs = await ref.read(prefsProvider.future);
    if (!prefs.journalLock) {
      if (mounted) setState(() => _unlocked = true);
      return;
    }
    final ok = await BioAuth.authenticate('افتح يومياتك');
    if (mounted) setState(() => _unlocked = ok);
  }

  Future<void> _edit([JournalEntry? e]) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => JournalEditor(entry: e)));
  }

  Future<void> _export(List<JournalEntry> list) async {
    if (list.isEmpty) return;
    try {
      final name = ref.read(profileProvider).valueOrNull?.name ?? '';
      final f = await exportJournalPdf(list, owner: name);
      await Share.shareXFiles([XFile(f.path, mimeType: 'application/pdf')], text: 'يومياتي الوظيفية');
      setState(() {
        _selecting = false;
        _selected.clear();
      });
    } catch (_) {
      if (mounted) toast(context, 'تعذّر إنشاء ملف PDF');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (_unlocked != true) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const ScreenHeader(title: 'يومياتي الوظيفية'),
              const Spacer(),
              Icon(Icons.lock_outline, size: 48, color: p.muted),
              const SizedBox(height: 12),
              const Text('اليوميات مقفلة'),
              const SizedBox(height: 12),
              if (_unlocked == false) FilledButton(onPressed: _checkLock, child: const Text('فتح بالبصمة')),
              const Spacer(),
            ]),
          ),
        ),
      );
    }

    final all = ref.watch(journalProvider).valueOrNull ?? const <JournalEntry>[];
    final list = filterJournal(all, query: _q, categories: _cats, from: _range?.start, to: _range?.end);

    // تجميع حسب الشهر (خط زمني)
    final groups = <String, List<JournalEntry>>{};
    for (final e in list) {
      groups.putIfAbsent('${arabicMonths[e.day.month - 1]} ${e.day.year}', () => []).add(e);
    }
    final filtered = _q.isNotEmpty || _cats.isNotEmpty || _range != null;

    return Scaffold(
      floatingActionButton: _selecting
          ? FloatingActionButton.extended(
              onPressed: _selected.isEmpty ? null : () => _export(list.where((e) => _selected.contains(e.id)).toList()),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text('تصدير ${_selected.length}'),
            )
          : FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.edit_outlined), label: const Text('تدوين')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          children: [
            ScreenHeader(
              title: 'يومياتي الوظيفية',
              subtitle: '${all.length} سجل · مشفّر على جهازك',
              trailing: all.isEmpty
                  ? null
                  : SquareButton(
                      icon: _selecting ? Icons.close : Icons.picture_as_pdf_outlined,
                      label: _selecting ? 'إلغاء التحديد' : 'تصدير PDF',
                      onTap: () => setState(() {
                        _selecting = !_selecting;
                        _selected.clear();
                      }),
                    ),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث في سجلك'),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ActionChip(
                    avatar: const Icon(Icons.date_range, size: 16),
                    label: Text(_range == null ? 'كل التواريخ' : '${dayMonth(_range!.start)} – ${dayMonth(_range!.end)}'),
                    onPressed: () async {
                      if (_range != null) {
                        setState(() => _range = null);
                        return;
                      }
                      final now = DateTime.now();
                      final r = await showDateRangePicker(context: context, firstDate: DateTime(now.year - 5), lastDate: now);
                      if (r != null) setState(() => _range = r);
                    },
                  ),
                ),
                for (final c in JournalCategory.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: FilterChip(
                      label: Text(c.label),
                      selected: _cats.contains(c),
                      selectedColor: Color(c.color).withAlpha(70),
                      onSelected: (v) => setState(() => v ? _cats.add(c) : _cats.remove(c)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (_selecting)
              Row(children: [
                Expanded(child: Text('اختر السجلات لتصديرها', style: TextStyle(color: p.sub))),
                TextButton(
                  onPressed: () => setState(() => _selected
                    ..clear()
                    ..addAll(list.map((e) => e.id!))),
                  child: Text('تحديد ${filtered ? 'النتائج' : 'الكل'} (${list.length})'),
                ),
              ]),
            if (all.isEmpty)
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('سجلك الوظيفي الخاص', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('دوّن ملاحظاتك، مهامك المنجزة، اجتماعاتك، إنجازاتك، الأحداث المهمة وأفكارك. '
                      'مفيد في التقييم السنوي وطلب الترقية. كل شيء مشفّر على جهازك ولا يُرسل لأي جهة.',
                      style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                ]),
              )
            else if (list.isEmpty)
              Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('لا نتائج', style: TextStyle(color: p.muted)))),
            for (final g in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: Text(g.key, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted)),
              ),
              for (var i = 0; i < g.value.length; i++)
                _TimelineItem(
                  e: g.value[i],
                  last: i == g.value.length - 1,
                  selecting: _selecting,
                  selected: _selected.contains(g.value[i].id),
                  onTap: () {
                    if (_selecting) {
                      setState(() => _selected.contains(g.value[i].id) ? _selected.remove(g.value[i].id) : _selected.add(g.value[i].id!));
                    } else {
                      _edit(g.value[i]);
                    }
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.e, required this.last, required this.selecting, required this.selected, required this.onTap});
  final JournalEntry e;
  final bool last, selecting, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = Color(e.category.color);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 40,
          child: Column(children: [
            Text('${e.day.day}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text(weekdayName(e.day).replaceFirst('ال', ''), style: TextStyle(fontSize: 10, color: p.muted)),
            const SizedBox(height: 4),
            if (!last) Expanded(child: Container(width: 2, color: p.divider)),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              padding: const EdgeInsets.all(12),
              borderColor: selected ? AppColors.blue : null,
              onTap: onTap,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(e.category.label, style: TextStyle(fontSize: 11.5, color: p.muted)),
                      if (e.mood > 0) ...[const SizedBox(width: 6), Text(_moods[e.mood - 1], style: const TextStyle(fontSize: 13))],
                      if (e.attachments.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.attach_file, size: 14, color: p.muted),
                        Text('${e.attachments.length}', style: TextStyle(fontSize: 11, color: p.muted)),
                      ],
                    ]),
                    if (e.title.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(e.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                    ],
                    if (e.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(e.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.sub, height: 1.5)),
                    ],
                  ]),
                ),
                if (selecting) Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked, color: selected ? AppColors.blue : p.muted),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class JournalEditor extends ConsumerStatefulWidget {
  const JournalEditor({super.key, this.entry});
  final JournalEntry? entry;
  @override
  ConsumerState<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends ConsumerState<JournalEditor> {
  late final _title = TextEditingController(text: widget.entry?.title ?? '');
  late final _body = TextEditingController(text: widget.entry?.body ?? '');
  late JournalCategory _cat = widget.entry?.category ?? JournalCategory.note;
  late DateTime _day = widget.entry?.day ?? dateOnly(DateTime.now());
  late int _mood = widget.entry?.mood ?? 0;
  late List<JournalAttachment> _att = [...?widget.entry?.attachments];
  final List<String> _addedThisSession = [];
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _attach() async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    final f = res?.files.single;
    if (f == null || f.bytes == null) return;
    setState(() => _busy = true);
    try {
      final id = 'j${DateTime.now().microsecondsSinceEpoch}';
      await SecureFiles.instance.store(id, f.bytes!);
      _addedThisSession.add(id);
      setState(() => _att = [..._att, JournalAttachment(id, f.name, (f.extension ?? '').toLowerCase())]);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر إرفاق الملف');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(JournalAttachment a) async {
    try {
      final f = await SecureFiles.instance.openTemp(a.id, a.name);
      await OpenFilex.open(f.path);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر فتح الملف');
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty && _body.text.trim().isEmpty && _att.isEmpty) {
      Navigator.pop(context);
      return;
    }
    // حذف المرفقات التي أُزيلت من سجل محفوظ
    final removed = (widget.entry?.attachments ?? const []).where((a) => !_att.any((b) => b.id == a.id));
    for (final a in removed) {
      unawaited(SecureFiles.instance.delete(a.id));
    }
    await ref.read(journalProvider.notifier).put(JournalEntry(
          id: widget.entry?.id,
          day: _day,
          category: _cat,
          title: _title.text.trim(),
          body: _body.text.trim(),
          mood: _mood,
          attachments: _att,
        ));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف السجل؟'),
        content: const Text('سيُحذف السجل ومرفقاته نهائيًا.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    for (final a in widget.entry!.attachments) {
      unawaited(SecureFiles.instance.delete(a.id));
    }
    await ref.read(journalProvider.notifier).remove(widget.entry!.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // مرفقات أُضيفت ثم أُغلق المحرر بدون حفظ
        if (didPop && widget.entry == null && _title.text.isEmpty && _body.text.isEmpty) {
          for (final id in _addedThisSession) {
            unawaited(SecureFiles.instance.delete(id));
          }
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              ScreenHeader(
                title: widget.entry == null ? 'تدوين جديد' : 'تعديل السجل',
                trailing: widget.entry == null ? null : SquareButton(icon: Icons.delete_outline, label: 'حذف', onTap: _delete),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in JournalCategory.values)
                  ChoiceChip(
                    label: Text(c.label),
                    selected: c == _cat,
                    selectedColor: Color(c.color).withAlpha(70),
                    onSelected: (_) => setState(() => _cat = c),
                  ),
              ]),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text('${fullDate(_day)} ${_day.year}'),
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2000), lastDate: DateTime.now());
                  if (d != null) setState(() => _day = d);
                },
              ),
              const SizedBox(height: 12),
              TextField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان')),
              const SizedBox(height: 10),
              TextField(
                controller: _body,
                minLines: 6,
                maxLines: 20,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(labelText: 'التفاصيل', alignLabelWithHint: true),
              ),
              const SizedBox(height: 14),
              Text('تقييمك لليوم', style: TextStyle(fontSize: 13, color: p.sub)),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (var i = 1; i <= 5; i++)
                  Semantics(
                    button: true,
                    selected: _mood == i,
                    label: 'تقييم $i من 5',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _mood = _mood == i ? 0 : i),
                      child: Container(
                        width: 54,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _mood == i ? AppColors.blue.withAlpha(50) : p.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _mood == i ? AppColors.blue : p.border),
                        ),
                        child: Text(_moods[i - 1], style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: Text('المرفقات (مشفّرة في الخزنة)', style: TextStyle(fontSize: 13, color: p.sub))),
                TextButton.icon(
                  onPressed: _busy ? null : _attach,
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: const Text('إرفاق صورة أو مستند'),
                ),
              ]),
              for (final a in _att)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(a.isImage ? Icons.image_outlined : Icons.description_outlined, color: p.blueSoft),
                  title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => _open(a),
                  trailing: IconButton(
                    tooltip: 'إزالة المرفق',
                    icon: Icon(Icons.close, size: 18, color: p.muted),
                    onPressed: () => setState(() => _att = _att.where((x) => x.id != a.id).toList()),
                  ),
                ),
              const SizedBox(height: 18),
              FilledButton(onPressed: _busy ? null : _save, child: const Text('حفظ')),
            ],
          ),
        ),
      ),
    );
  }
}
