import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/payroll.dart';
import '../../domain/work_cost.dart';
import '../../state/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import '../salary/salary_screen.dart' show monthKey;
import '../salary/salary_setup_screen.dart';
import '../../core/country.dart';

class WorkCostScreen extends ConsumerStatefulWidget {
  const WorkCostScreen({super.key});
  @override
  ConsumerState<WorkCostScreen> createState() => _WorkCostScreenState();
}

class _WorkCostScreenState extends ConsumerState<WorkCostScreen> {
  int _offset = 0; // 0 = الشهر الحالي، -1 = الماضي...

  String _id() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> _editItem(WorkCostState s, [RecurringCost? item]) async {
    final r = await showModalBottomSheet<RecurringCost>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ItemSheet(item: item, id: item?.id ?? _id()),
    );
    if (r == null) return;
    final items = [...s.items];
    final i = items.indexWhere((e) => e.id == r.id);
    if (i >= 0) {
      items[i] = r;
    } else {
      items.add(r);
    }
    await ref.read(workCostProvider.notifier).save(s.copyWith(items: items));
  }

  Future<void> _addEntry(WorkCostState s, DateTime month) async {
    final r = await showModalBottomSheet<CostEntry>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EntrySheet(id: _id(), month: month),
    );
    if (r == null) return;
    await ref.read(workCostProvider.notifier).save(s.copyWith(entries: [...s.entries, r]));
  }

  Future<void> _remove(WorkCostState s, {String? itemId, String? entryId}) => ref.read(workCostProvider.notifier).save(s.copyWith(
        items: s.items.where((e) => e.id != itemId).toList(),
        entries: s.entries.where((e) => e.id != entryId).toList(),
      ));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final s = ref.watch(workCostProvider).valueOrNull ?? const WorkCostState();
    final salary = ref.watch(salaryProvider).valueOrNull;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final hide = ref.watch(prefsProvider).valueOrNull?.hideHome ?? false;
    String m(double v) => hide ? '•••• ${activeCountry.currency}' : '${money(v)} ${activeCountry.currency}';

    final month = DateTime(now.year, now.month + _offset);

    double netFor(DateTime mo) {
      final c = salary?.config;
      final rec = salary?.received[monthKey(mo)];
      if (rec != null) return rec;
      if (c == null || pattern == null) return 0;
      return payslipFor(c, pattern, records, DateTime(mo.year, mo.month), DateTime(mo.year, mo.month + 1)).net;
    }

    WorkCostReport reportFor(DateTime mo) {
      final w = pattern == null ? const MonthWork(0, Duration.zero) : workInMonth(pattern, records, mo.year, mo.month, now);
      return workCostForMonth(s, w, netFor(mo), mo.year, mo.month);
    }

    final rep = reportFor(month);

    // مقارنة الأشهر: من أول شهر فيه بيانات فعلية (حضور أو مصروف) وحتى 6 أشهر للخلف.
    DateTime earliest = DateTime(now.year, now.month);
    for (final r in records) {
      final d = DateTime(r.checkIn.year, r.checkIn.month);
      if (d.isBefore(earliest)) earliest = d;
    }
    for (final e in s.entries) {
      final d = DateTime(e.date.year, e.date.month);
      if (d.isBefore(earliest)) earliest = d;
    }
    final months = [
      for (var i = 5; i >= 0; i--)
        if (!DateTime(now.year, now.month - i).isBefore(earliest)) DateTime(now.year, now.month - i),
    ];
    final monthTotals = [for (final mo in months) reportFor(mo).monthly];

    final monthEntries = s.entries.where((e) => e.date.year == month.year && e.date.month == month.month).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          children: [
            const ScreenHeader(title: 'التكلفة الحقيقية للدوام', subtitle: 'كم يكلّفك عملك فعلًا'),
            const SizedBox(height: 12),
            Row(children: [
              IconButton(
                tooltip: 'الشهر السابق',
                onPressed: _offset > -11 ? () => setState(() => _offset--) : null,
                icon: const Icon(Icons.chevron_right),
              ),
              Expanded(
                child: Text('${arabicMonths[month.month - 1]} ${month.year}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'الشهر التالي',
                onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
                icon: const Icon(Icons.chevron_left),
              ),
            ]),
            if (salary?.config == null) ...[
              GlassCard(
                child: Row(children: [
                  Icon(Icons.info_outline, color: p.blueSoft),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('أدخل راتبك لحساب صافي دخلك وقيمة ساعتك بعد المصاريف.')),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SalarySetupScreen())),
                    child: const Text('إدخال'),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            if (s.isEmpty)
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('ابدأ بإضافة مصاريف دوامك', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('الوقود، المواصلات، الوجبات، القهوة، المواقف، ملابس العمل... وحدّد مدة التنقل يوميًا. '
                      'تُحسب أيام الدوام من سجل حضورك للأيام الماضية ومن جدولك للأيام القادمة.',
                      style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                  const SizedBox(height: 12),
                  FilledButton.icon(onPressed: () => _editItem(s), icon: const Icon(Icons.add), label: const Text('إضافة مصروف متكرر')),
                ]),
              )
            else ...[
              // الملخص
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('تكلفة الدوام هذا الشهر', style: TextStyle(fontSize: 13, color: p.muted)),
                  const SizedBox(height: 4),
                  Text(m(rep.monthly), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    '${rep.workDays} يوم دوام'
                    '${rep.netSalary > 0 ? ' · ${(rep.costShare * 100).toStringAsFixed(1)}% من صافي راتبك' : ''}',
                    style: TextStyle(fontSize: 12.5, color: p.sub),
                  ),
                  if (rep.netSalary > 0) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: rep.costShare.clamp(0, 1),
                        minHeight: 8,
                        backgroundColor: p.track,
                        valueColor: const AlwaysStoppedAnimation(AppColors.amber),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: Text('صافي الراتب', style: TextStyle(fontSize: 12, color: p.muted))),
                      Text(m(rep.netSalary), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Expanded(child: Text('صافيك بعد مصاريف الدوام', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                      Text(m(rep.netAfterCosts),
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: rep.netAfterCosts < 0 ? p.red : p.greenSoft)),
                    ]),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.25,
                children: [
                  StatTile(label: 'لكل يوم دوام', value: hide ? '••••' : money(rep.daily)),
                  StatTile(label: 'أسبوعيًا', value: hide ? '••••' : money(rep.weekly)),
                  StatTile(label: 'سنويًا', value: hide ? '••••' : money(rep.yearly)),
                ],
              ),
              if (rep.workHours > Duration.zero && rep.netSalary > 0) ...[
                const SizedBox(height: 18),
                const SectionLabel('القيمة الفعلية لساعة عملك'),
                CardList(children: [
                  ListRow(label: 'قبل المصاريف', value: m(rep.hourlyNominal)),
                  ListRow(label: 'بعد مصاريف الدوام', value: m(rep.hourlyAfterCosts)),
                  ListRow(
                    label: 'مع احتساب وقت التنقل',
                    value: s.commuteMinutes == 0 ? 'حدّد مدة التنقل' : m(rep.hourlyWithCommute),
                    color: AppColors.amber,
                    last: true,
                  ),
                ]),
                EstimateNote('ساعات العمل: ${hoursLabel(rep.workHours)} '
                    '${s.commuteMinutes > 0 ? '+ ${rep.commuteHours.toStringAsFixed(1)} ساعة تنقل ' : ''}'
                    'في هذا الشهر (فعلية للأيام الماضية ومجدولة للقادمة).'),
              ],
              if (rep.ranked.isNotEmpty) ...[
                const SizedBox(height: 18),
                const SectionLabel('أكثر المصاريف تأثيرًا'),
                GlassCard(
                  child: ShareBars(
                    items: [for (final e in rep.ranked) (e.key.label, e.value, Color(e.key.color))],
                    format: (v) => hide ? '••••' : money(v),
                  ),
                ),
              ],
              if (months.length >= 2) ...[
                const SizedBox(height: 18),
                const SectionLabel('مقارنة الأشهر'),
                GlassCard(
                  child: Column(children: [
                    TapBarChart(
                      values: monthTotals,
                      labels: [for (final mo in months) arabicMonths[mo.month - 1]],
                      format: (v) => hide ? '••••' : '${money(v)} ${activeCountry.currency}',
                      color: AppColors.amber,
                    ),
                    const EstimateNote('المصاريف المتكررة للأشهر السابقة تُقدَّر بعدد أيام حضورك الفعلية، وتُضاف المصاريف المسجلة بتاريخها.'),
                  ]),
                ),
              ],
            ],
            const SizedBox(height: 18),
            const SectionLabel('وقت التنقل'),
            GlassCard(
              child: SliderRow(
                label: 'ذهابًا وإيابًا في يوم الدوام',
                value: s.commuteMinutes.toDouble(),
                min: 0,
                max: 240,
                divisions: 48,
                display: s.commuteMinutes == 0 ? 'لم يُحدد' : durationAr(s.commuteMinutes),
                color: AppColors.amber,
                onChanged: (v) => ref.read(workCostProvider.notifier).save(s.copyWith(commuteMinutes: v.round())),
              ),
            ),
            const SizedBox(height: 18),
            Row(children: [
              const Expanded(child: SectionLabel('المصاريف المتكررة')),
              TextButton.icon(onPressed: () => _editItem(s), icon: const Icon(Icons.add, size: 18), label: const Text('إضافة')),
            ]),
            if (s.items.isEmpty)
              Text('لا توجد مصاريف متكررة بعد.', style: TextStyle(color: p.muted, fontSize: 13))
            else
              CardList(children: [
                for (var i = 0; i < s.items.length; i++)
                  _Dismiss(
                    key: ValueKey(s.items[i].id),
                    onDelete: () => _remove(s, itemId: s.items[i].id),
                    child: ListRow(
                      label: s.items[i].name.isEmpty ? s.items[i].category.label : s.items[i].name,
                      value: '${hide ? '••••' : money(s.items[i].amount)} · ${s.items[i].frequency.label}',
                      icon: Icons.circle,
                      iconColor: Color(s.items[i].category.color),
                      onTap: () => _editItem(s, s.items[i]),
                      last: i == s.items.length - 1,
                    ),
                  ),
              ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: SectionLabel('مصاريف ${arabicMonths[month.month - 1]}')),
              TextButton.icon(onPressed: () => _addEntry(s, month), icon: const Icon(Icons.add, size: 18), label: const Text('تسجيل')),
            ]),
            if (monthEntries.isEmpty)
              Text('سجّل هنا أي مصروف فعلي لمرة واحدة (صيانة، زي جديد، رسوم...).', style: TextStyle(color: p.muted, fontSize: 13))
            else
              CardList(children: [
                for (var i = 0; i < monthEntries.length; i++)
                  _Dismiss(
                    key: ValueKey(monthEntries[i].id),
                    onDelete: () => _remove(s, entryId: monthEntries[i].id),
                    child: ListRow(
                      label: '${monthEntries[i].note.isEmpty ? monthEntries[i].category.label : monthEntries[i].note} · '
                          '${monthEntries[i].date.day} ${arabicMonths[monthEntries[i].date.month - 1]}',
                      value: hide ? '••••' : money(monthEntries[i].amount),
                      icon: Icons.circle,
                      iconColor: Color(monthEntries[i].category.color),
                      last: i == monthEntries.length - 1,
                    ),
                  ),
              ]),
            const SizedBox(height: 8),
            const EstimateNote('اسحب أي عنصر لحذفه. كل البيانات محفوظة على جهازك فقط.'),
          ],
        ),
      ),
    );
  }
}

class _Dismiss extends StatelessWidget {
  const _Dismiss({super.key, required this.child, required this.onDelete});
  final Widget child;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) => Dismissible(
        key: key!,
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: AlignmentDirectional.centerEnd,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          color: context.pal.red.withAlpha(40),
          child: Icon(Icons.delete_outline, color: context.pal.red),
        ),
        onDismissed: (_) => onDelete(),
        child: child,
      );
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.value, required this.onChanged});
  final CostCategory value;
  final ValueChanged<CostCategory> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in CostCategory.values)
          ChoiceChip(
            label: Text(c.label),
            selected: c == value,
            selectedColor: Color(c.color).withAlpha(70),
            onSelected: (_) => onChanged(c),
          ),
      ]);
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.item, required this.id});
  final RecurringCost? item;
  final String id;
  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late CostCategory _cat = widget.item?.category ?? CostCategory.fuel;
  late double _amount = widget.item?.amount ?? 0;
  late CostFrequency _freq = widget.item?.frequency ?? CostFrequency.perWorkDay;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.item == null ? 'مصروف متكرر جديد' : 'تعديل المصروف',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            _CategoryChips(value: _cat, onChanged: (c) => setState(() => _cat = c)),
            const SizedBox(height: 14),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم (اختياري)')),
            const SizedBox(height: 10),
            NumField(label: 'المبلغ', value: _amount, onChanged: (v) => setState(() => _amount = v)),
            Segmented(
              labels: [for (final f in CostFrequency.values) f.label],
              index: _freq.index,
              onChanged: (i) => setState(() => _freq = CostFrequency.values[i]),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _amount <= 0
                  ? null
                  : () => Navigator.pop(context, RecurringCost(widget.id, _name.text.trim(), _cat, _amount, _freq)),
              child: const Text('حفظ'),
            ),
          ]),
        ),
      );
}

class _EntrySheet extends StatefulWidget {
  const _EntrySheet({required this.id, required this.month});
  final String id;
  final DateTime month;
  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  final _note = TextEditingController();
  CostCategory _cat = CostCategory.other;
  double _amount = 0;
  late DateTime _date = () {
    final now = DateTime.now();
    return now.year == widget.month.year && now.month == widget.month.month ? dateOnly(now) : widget.month;
  }();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('تسجيل مصروف', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            _CategoryChips(value: _cat, onChanged: (c) => setState(() => _cat = c)),
            const SizedBox(height: 14),
            NumField(label: 'المبلغ', value: _amount, onChanged: (v) => setState(() => _amount = v)),
            TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_outlined),
              label: Text('${_date.day} ${arabicMonths[_date.month - 1]} ${_date.year}'),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(DateTime.now().year - 2),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _amount <= 0 ? null : () => Navigator.pop(context, CostEntry(widget.id, _date, _cat, _amount, _note.text.trim())),
              child: const Text('حفظ'),
            ),
          ]),
        ),
      );
}
