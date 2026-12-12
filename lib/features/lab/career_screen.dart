import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../domain/lab.dart';
import '../../state/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import 'lab_screen.dart';

const scenarioColors = [AppColors.blue, AppColors.green, AppColors.amber];
const _horizons = [1, 5, 10, 20];

class CareerScreen extends ConsumerStatefulWidget {
  const CareerScreen({super.key});
  @override
  ConsumerState<CareerScreen> createState() => _CareerScreenState();
}

class _CareerScreenState extends ConsumerState<CareerScreen> {
  int _h = 2; // 10 سنوات
  int _edit = 0;

  List<CareerScenario> _scenarios(LabState lab) {
    if (lab.scenarios.isNotEmpty) return lab.scenarios;
    final c = ref.read(salaryProvider).valueOrNull?.config;
    return [
      CareerScenario(
        name: 'المسار الحالي',
        basic: c?.basic ?? 0,
        allowances: c?.allowances ?? 0,
        raisePct: 3,
        promotionEvery: 4,
        promotionPct: 10,
      ),
    ];
  }

  void _save(LabState lab, List<CareerScenario> list) => ref.read(labProvider.notifier).save(lab.copyWith(scenarios: list));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final lab = ref.watch(labProvider).valueOrNull ?? const LabState();
    final list = _scenarios(lab);
    final years = _horizons[_h];
    final proj = [for (final s in list) projectCareer(s, years)];
    if (_edit >= list.length) _edit = list.length - 1;
    final cur = list[_edit];
    void update(CareerScenario s) => _save(lab, [...list]..[_edit] = s);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'محاكي المستقبل الوظيفي'),
            const SizedBox(height: 14),
            Segmented(labels: const ['سنة', '5 سنوات', '10 سنوات', '20 سنة'], index: _h, onChanged: (i) => setState(() => _h = i)),
            const SizedBox(height: 12),
            if (list.first.basic <= 0)
              GlassCard(child: Text('أدخل راتبك الأساسي في السيناريو بالأسفل لبدء المحاكاة.', style: TextStyle(color: p.sub)))
            else
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('الراتب الشهري الإجمالي', style: TextStyle(fontSize: 13, color: p.muted)),
                  const SizedBox(height: 8),
                  InteractiveLineChart(
                    series: [for (var i = 0; i < list.length; i++) ChartSeries(list[i].name, scenarioColors[i], [for (final y in proj[i]) y.monthly])],
                    xLabel: (i) => i == 0 ? 'الآن' : 'بعد ${yearsAr(i)}',
                    format: sar,
                    markers: {for (final y in proj[0]) if (y.promoted) y.year},
                  ),
                  if (proj[0].any((y) => y.promoted)) const EstimateNote('النقاط الذهبية: سنوات الترقية في السيناريو الأول.'),
                ]),
              ),
            const SizedBox(height: 12),
            for (var i = 0; i < list.length; i++) ...[
              GlassCard(
                borderColor: i == _edit ? scenarioColors[i].withAlpha(120) : null,
                onTap: () => setState(() => _edit = i),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: scenarioColors[i], shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(list[i].name, style: const TextStyle(fontWeight: FontWeight.w700))),
                    if (i == _edit) Text('قيد التعديل', style: TextStyle(fontSize: 11, color: p.muted)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: _kv(context, 'الراتب بعد ${yearsAr(years)}',
                          sar(proj[i].last.monthly)),
                    ),
                    Expanded(child: _kv(context, 'إجمالي الدخل خلال المدة', compactSar(proj[i].skip(1).fold(0.0, (a, y) => a + y.annualIncome)))),
                  ]),
                  if (list[i].basic > 0 && list.length > 1 && i > 0) ...[
                    const SizedBox(height: 6),
                    Builder(builder: (_) {
                      final d = proj[i].skip(1).fold(0.0, (a, y) => a + y.annualIncome) - proj[0].skip(1).fold(0.0, (a, y) => a + y.annualIncome);
                      return Text('${d >= 0 ? '+' : '−'}${compactSar(d.abs())} مقارنة بـ«${list[0].name}»',
                          style: TextStyle(fontSize: 12, color: d >= 0 ? p.greenSoft : p.red));
                    }),
                  ],
                ]),
              ),
              const SizedBox(height: 10),
            ],
            if (list.length < 3)
              OutlinedButton.icon(
                onPressed: () {
                  _save(lab, [...list, cur.copyWith(name: 'سيناريو ${list.length + 1}', raisePct: cur.raisePct + 2)]);
                  setState(() => _edit = list.length);
                },
                icon: const Icon(Icons.add),
                label: const Text('أضف سيناريو للمقارنة'),
              ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: SectionLabel('تعديل «${cur.name}»')),
              if (list.length > 1)
                TextButton(
                  onPressed: () {
                    _save(lab, [...list]..removeAt(_edit));
                    setState(() => _edit = 0);
                  },
                  child: Text('حذف', style: TextStyle(color: p.red)),
                ),
            ]),
            TextFormField(
              key: ValueKey('name$_edit'),
              initialValue: cur.name,
              decoration: const InputDecoration(labelText: 'اسم السيناريو'),
              onChanged: (v) => update(cur.copyWith(name: v)),
            ),
            const SizedBox(height: 10),
            NumField(key: ValueKey('b$_edit'), label: 'الراتب الأساسي الآن', value: cur.basic, onChanged: (v) => update(cur.copyWith(basic: v))),
            NumField(key: ValueKey('a$_edit'), label: 'البدلات الشهرية الآن', value: cur.allowances, onChanged: (v) => update(cur.copyWith(allowances: v))),
            GlassCard(
              child: Column(children: [
                SliderRow(
                  label: 'الزيادة السنوية على الأساسي',
                  value: cur.raisePct,
                  min: 0,
                  max: 15,
                  divisions: 30,
                  display: '${cur.raisePct.toStringAsFixed(1)}%',
                  color: scenarioColors[_edit],
                  onChanged: (v) => update(cur.copyWith(raisePct: v)),
                ),
                SliderRow(
                  label: 'ترقية كل',
                  value: cur.promotionEvery.toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  display: cur.promotionEvery == 0 ? 'بدون ترقيات' : yearsAr(cur.promotionEvery),
                  color: scenarioColors[_edit],
                  onChanged: (v) => update(cur.copyWith(promotionEvery: v.round())),
                ),
                if (cur.promotionEvery > 0)
                  SliderRow(
                    label: 'زيادة الأساسي عند الترقية',
                    value: cur.promotionPct,
                    min: 0,
                    max: 40,
                    divisions: 40,
                    display: '${cur.promotionPct.toStringAsFixed(0)}%',
                    color: scenarioColors[_edit],
                    onChanged: (v) => update(cur.copyWith(promotionPct: v)),
                  ),
                SliderRow(
                  label: 'تغيّر البدلات سنويًا',
                  value: cur.allowanceGrowthPct,
                  min: -5,
                  max: 10,
                  divisions: 30,
                  display: '${cur.allowanceGrowthPct.toStringAsFixed(1)}%',
                  color: scenarioColors[_edit],
                  onChanged: (v) => update(cur.copyWith(allowanceGrowthPct: v)),
                ),
              ]),
            ),
            const EstimateNote('تُطبَّق الزيادة السنوية في بداية كل سنة ثم الترقية إن حان موعدها. لا تشمل المحاكاة العمل الإضافي ولا الخصومات. '
                '$labDisclaimer'),
          ],
        ),
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    final p = context.pal;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(k, style: TextStyle(fontSize: 11.5, color: p.muted)),
      const SizedBox(height: 3),
      Text(v, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
    ]);
  }
}
