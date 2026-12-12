import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../domain/lab.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import 'lab_screen.dart';

const _medicalLabels = ['لا يوجد', 'أساسي', 'شامل'];

String criterionValue(Criterion c, double v) => switch (c) {
      Criterion.basic || Criterion.allowances || Criterion.bonus || Criterion.commute => money(v),
      Criterion.weeklyHours => '${trimNum(v)} ساعة',
      Criterion.workDays => '${trimNum(v)} أيام',
      Criterion.leaveDays => '${trimNum(v)} يوم',
      Criterion.medical => _medicalLabels[v.round().clamp(0, 2)],
      Criterion.distance => '${trimNum(v)} كم',
      Criterion.growth || Criterion.balance => '${v.round()} من 5',
    };

class OffersScreen extends ConsumerStatefulWidget {
  const OffersScreen({super.key});
  @override
  ConsumerState<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends ConsumerState<OffersScreen> {
  bool _showWeights = false;

  JobOffer _fromSalary() {
    final c = ref.read(salaryProvider).valueOrNull?.config;
    return JobOffer('وظيفتي الحالية', {
      Criterion.basic: c?.basic ?? 0,
      Criterion.allowances: c?.allowances ?? 0,
      Criterion.weeklyHours: (c?.dailyHours ?? 8) * 5,
      Criterion.workDays: 5,
      Criterion.leaveDays: 21,
      Criterion.medical: 1,
      Criterion.growth: 3,
      Criterion.balance: 3,
    });
  }

  Future<void> _edit(LabState lab, int? index) async {
    final offers = lab.offers;
    final initial = index == null
        ? (offers.isEmpty ? _fromSalary() : JobOffer('عرض ${offers.length + 1}', {...offers.first.values}))
        : offers[index];
    final r = await showModalBottomSheet<JobOffer>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _OfferSheet(initial: initial),
    );
    if (r == null) return;
    final list = [...offers];
    if (index == null) {
      list.add(r);
    } else {
      list[index] = r;
    }
    await ref.read(labProvider.notifier).save(lab.copyWith(offers: list));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final lab = ref.watch(labProvider).valueOrNull ?? const LabState();
    final results = compareOffers(lab.offers, lab.weights)..sort((a, b) => b.score.compareTo(a.score));
    final best = results.length >= 2 ? results.first : null;
    final tie = results.length >= 2 && (results[0].score - results[1].score).abs() < 0.5;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'مقارنة العروض الوظيفية'),
            const SizedBox(height: 14),
            if (lab.offers.length < 2)
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(lab.offers.isEmpty ? 'أضف وظيفتك الحالية والعرض الجديد' : 'أضف عرضًا آخر للمقارنة',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('قارن بالراتب والبدلات والمكافآت والساعات والإجازات والتأمين والمواصلات والمسافة والتطور والتوازن، '
                      'وحدد أهمية كل معيار لك.', style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                ]),
              )
            else ...[
              // التقرير
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tie ? 'العرضان متقاربان جدًا حسب أولوياتك' : 'الأنسب لك حسب أولوياتك',
                      style: TextStyle(fontSize: 13, color: p.muted)),
                  const SizedBox(height: 4),
                  Text(tie ? '${results[0].offer.name} و${results[1].offer.name}' : best!.offer.name,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  for (final r in results) ...[
                    Row(children: [
                      Expanded(child: Text(r.offer.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                      Text('${r.score.round()} / 100', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: r.score / 100,
                        minHeight: 8,
                        backgroundColor: p.track,
                        valueColor: AlwaysStoppedAnimation(r == best ? AppColors.violet : AppColors.violet.withAlpha(110)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${sar(r.offer.monthlyNet)} شهريًا بعد المواصلات · ${sar(r.offer.hourlyValue)} للساعة',
                        style: TextStyle(fontSize: 11.5, color: p.muted)),
                    const SizedBox(height: 12),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              for (final r in results) ...[
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.offer.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    if (r.strengths.isNotEmpty) _chips(context, 'نقاط القوة', r.strengths, r.offer, p.greenSoft),
                    if (r.weaknesses.isNotEmpty) _chips(context, 'نقاط الضعف', r.weaknesses, r.offer, p.red),
                    if (r.strengths.isEmpty && r.weaknesses.isEmpty)
                      Text('في المنتصف بين العروض في كل المعايير.', style: TextStyle(fontSize: 12.5, color: p.muted)),
                  ]),
                ),
                const SizedBox(height: 10),
              ],
            ],
            const SizedBox(height: 8),
            Row(children: [
              const Expanded(child: SectionLabel('العروض')),
              if (lab.offers.length < 4)
                TextButton.icon(onPressed: () => _edit(lab, null), icon: const Icon(Icons.add, size: 18), label: const Text('إضافة')),
            ]),
            if (lab.offers.isNotEmpty)
              CardList(children: [
                for (var i = 0; i < lab.offers.length; i++)
                  Dismissible(
                    key: ValueKey('offer$i${lab.offers[i].name}'),
                    direction: DismissDirection.endToStart,
                    background: Container(color: p.red.withAlpha(40)),
                    onDismissed: (_) => ref.read(labProvider.notifier).save(lab.copyWith(offers: [...lab.offers]..removeAt(i))),
                    child: ListRow(
                      label: lab.offers[i].name,
                      value: sar(lab.offers[i].v(Criterion.basic) + lab.offers[i].v(Criterion.allowances)),
                      onTap: () => _edit(lab, i),
                      last: i == lab.offers.length - 1,
                    ),
                  ),
              ]),
            const SizedBox(height: 14),
            InkWell(
              onTap: () => setState(() => _showWeights = !_showWeights),
              child: Row(children: [
                const Expanded(child: SectionLabel('أهمية كل معيار بالنسبة لك')),
                Icon(_showWeights ? Icons.expand_less : Icons.expand_more, color: p.muted),
              ]),
            ),
            if (_showWeights)
              GlassCard(
                child: Column(children: [
                  for (final c in Criterion.values)
                    SliderRow(
                      label: c.label,
                      value: (lab.weights[c] ?? 0).toDouble(),
                      min: 0,
                      max: 5,
                      divisions: 5,
                      display: (lab.weights[c] ?? 0) == 0 ? 'غير مهم' : '${lab.weights[c]} من 5',
                      color: AppColors.violet,
                      onChanged: (v) =>
                          ref.read(labProvider.notifier).save(lab.copyWith(weights: {...lab.weights, c: v.round()})),
                    ),
                ]),
              ),
            const EstimateNote('كل معيار يُقارن بين أفضل وأسوأ عرض ثم يُضرب في أهميته عندك. «قيمة الساعة» = (الأساسي + البدلات + المكافأة÷12 − المواصلات) '
                '÷ ساعات الشهر. التقييم أداة مساعدة للقرار وليس توصية.'),
          ],
        ),
      ),
    );
  }

  Widget _chips(BuildContext context, String title, List<Criterion> cs, JobOffer o, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in cs) Pill('${c.label}: ${criterionValue(c, o.v(c))}', color: color),
          ]),
        ]),
      );
}

class _OfferSheet extends StatefulWidget {
  const _OfferSheet({required this.initial});
  final JobOffer initial;
  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final Map<Criterion, double> _v = {...widget.initial.values};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  double _g(Criterion c) => _v[c] ?? 0;
  void _s(Criterion c, double v) => setState(() => _v[c] = v);

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الوظيفة أو الجهة')),
            const SizedBox(height: 10),
            NumField(label: 'الراتب الأساسي الشهري', value: _g(Criterion.basic), onChanged: (v) => _s(Criterion.basic, v)),
            NumField(label: 'البدلات الشهرية', value: _g(Criterion.allowances), onChanged: (v) => _s(Criterion.allowances, v)),
            NumField(label: 'المكافآت السنوية', value: _g(Criterion.bonus), onChanged: (v) => _s(Criterion.bonus, v)),
            NumField(label: 'مصاريف المواصلات الشهرية', value: _g(Criterion.commute), onChanged: (v) => _s(Criterion.commute, v)),
            Row(children: [
              Expanded(
                child: NumField(label: 'ساعات أسبوعيًا', suffix: 'س', value: _g(Criterion.weeklyHours), onChanged: (v) => _s(Criterion.weeklyHours, v)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NumField(label: 'أيام العمل', suffix: null, decimal: false, value: _g(Criterion.workDays), onChanged: (v) => _s(Criterion.workDays, v)),
              ),
            ]),
            Row(children: [
              Expanded(
                child: NumField(label: 'الإجازة السنوية', suffix: 'يوم', decimal: false, value: _g(Criterion.leaveDays), onChanged: (v) => _s(Criterion.leaveDays, v)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NumField(label: 'المسافة', suffix: 'كم', value: _g(Criterion.distance), onChanged: (v) => _s(Criterion.distance, v)),
              ),
            ]),
            const Text('التأمين الطبي', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 6),
            Segmented(labels: _medicalLabels, index: _g(Criterion.medical).round().clamp(0, 2), onChanged: (i) => _s(Criterion.medical, i.toDouble())),
            const SizedBox(height: 10),
            SliderRow(
              label: 'فرص التطور المهني (تقديرك)',
              value: _g(Criterion.growth).clamp(1, 5),
              min: 1,
              max: 5,
              divisions: 4,
              display: '${_g(Criterion.growth).clamp(1, 5).round()} من 5',
              color: AppColors.violet,
              onChanged: (v) => _s(Criterion.growth, v),
            ),
            SliderRow(
              label: 'التوازن بين العمل والحياة (تقديرك)',
              value: _g(Criterion.balance).clamp(1, 5),
              min: 1,
              max: 5,
              divisions: 4,
              display: '${_g(Criterion.balance).clamp(1, 5).round()} من 5',
              color: AppColors.violet,
              onChanged: (v) => _s(Criterion.balance, v),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                _v[Criterion.growth] = _g(Criterion.growth).clamp(1, 5);
                _v[Criterion.balance] = _g(Criterion.balance).clamp(1, 5);
                Navigator.pop(context, JobOffer(_name.text.trim().isEmpty ? 'عرض' : _name.text.trim(), _v));
              },
              child: const Text('حفظ'),
            ),
          ]),
        ),
      );
}
