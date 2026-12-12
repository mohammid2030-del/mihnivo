import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/lab.dart';
import '../../domain/payroll.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import 'career_screen.dart';
import 'offers_screen.dart';
import '../../core/country.dart';

const labDisclaimer = 'جميع نتائج المحاكاة تقديرية وليست ضمانات مالية أو استشارات استثمارية.';

String sar(double v) => '${money(v)} ${activeCountry.currency}';

/// اختصار المبالغ الكبيرة في المحاور والملخصات.
String compactSar(double v) {
  final a = v.abs();
  if (a >= 1e6) return '${(v / 1e6).toStringAsFixed(a >= 1e7 ? 0 : 1)} مليون';
  if (a >= 1e3) return '${(v / 1e3).toStringAsFixed(a >= 1e5 ? 0 : 1)} ألف';
  return v.toStringAsFixed(0);
}

String yearsAr(int y) => switch (y) {
      1 => 'سنة',
      2 => 'سنتين',
      >= 3 && <= 10 => '$y سنوات',
      _ => '$y سنة',
    };

String monthsAr(int m) => switch (m) {
      1 => 'شهر',
      2 => 'شهرين',
      >= 3 && <= 10 => '$m أشهر',
      _ => '$m شهرًا',
    };

String monthsLabel(int months) {
  final y = months ~/ 12, m = months % 12;
  if (y == 0) return monthsAr(m);
  if (m == 0) return yearsAr(y);
  return '${yearsAr(y)} و${monthsAr(m)}';
}

class LabScreen extends StatelessWidget {
  const LabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final tools = [
      ('محاكي المستقبل الوظيفي', 'راتبك بعد سنة وخمس وعشر وعشرين سنة', Icons.trending_up, AppColors.blue, () => const CareerScreen()),
      ('مقارنة العروض الوظيفية', 'أي عرض أنسب لك حسب أولوياتك', Icons.compare_arrows, AppColors.violet, () => const OffersScreen()),
      ('محاكي الادخار', 'متى تصل لهدفك المالي', Icons.savings_outlined, AppColors.green, () => const SavingsScreen()),
      ('محاكي العمل الإضافي', 'العائد مقابل وقتك وراحتك', Icons.more_time, AppColors.amber, () => const OvertimeScreen()),
      ('محاكي التقاعد', 'سيناريوهات تقديرية بافتراضات واضحة', Icons.beach_access_outlined, Color(0xFFEC6A9C), () => const RetirementScreen()),
    ];
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'مختبر مهنيفو', subtitle: 'محاكاة مالية ووظيفية على جهازك'),
            const SizedBox(height: 16),
            for (final (title, sub, icon, color, page) in tools) ...[
              GlassCard(
                padding: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page())),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: color.withAlpha(40), borderRadius: BorderRadius.circular(14)),
                        child: Icon(icon, color: color),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 3),
                          Text(sub, style: TextStyle(fontSize: 12.5, color: p.muted)),
                        ]),
                      ),
                      Icon(Icons.chevron_left, color: p.muted),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            const EstimateNote('$labDisclaimer الحسابات تتم بالكامل على جهازك دون إرسال أي بيانات.'),
          ],
        ),
      ),
    );
  }
}

// ======================= الادخار =======================

class SavingsScreen extends ConsumerStatefulWidget {
  const SavingsScreen({super.key});
  @override
  ConsumerState<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends ConsumerState<SavingsScreen> {
  double? _goal, _current, _monthly;
  double _raise = 0, _cut = 0, _ret = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final plan = ref.watch(plannerProvider).valueOrNull;
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final goal = _goal ?? ((plan?.emergencyGoal ?? 0) > 0 ? plan!.emergencyGoal : 50000);
    final current = _current ?? plan?.emergencySaved ?? 0;
    final suggested = salary == null ? 1000.0 : (salary.gross * 0.1 / 50).round() * 50.0;
    final monthly = _monthly ?? suggested;

    final input = SavingsInput(goal: goal, current: current, monthly: monthly, raisePct: _raise, expenseCut: _cut, returnPct: _ret);
    final res = simulateSavings(input);
    final base = simulateSavings(SavingsInput(goal: goal, current: current, monthly: monthly));
    final reach = res.months == null ? null : DateTime(now.year, now.month + res.months!);
    final saved = base.months != null && res.months != null ? base.months! - res.months! : null;

    // نقاط الرسم: شهرية حتى 3 سنوات، ثم كل 3 أشهر
    final step = res.balances.length > 37 ? 3 : 1;
    final pts = [for (var i = 0; i < res.balances.length; i += step) i];
    if (pts.last != res.balances.length - 1) pts.add(res.balances.length - 1);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'محاكي الادخار'),
            const SizedBox(height: 14),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('تصل إلى هدفك خلال', style: TextStyle(fontSize: 13, color: p.muted)),
                const SizedBox(height: 4),
                Text(
                  res.months == null ? 'أكثر من 50 سنة' : (res.months == 0 ? 'وصلت بالفعل 🎉' : monthsLabel(res.months!)),
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: res.months == null ? p.red : null),
                ),
                if (reach != null && res.months! > 0)
                  Text('تقريبًا في ${arabicMonths[reach.month - 1]} ${reach.year}', style: TextStyle(fontSize: 13, color: p.sub)),
                if (saved != null && saved > 0) ...[
                  const SizedBox(height: 8),
                  Pill('أسرع بـ ${monthsLabel(saved)} بفضل الزيادة والتخفيض والعائد', color: AppColors.green),
                ],
                const SizedBox(height: 14),
                if (res.balances.length > 1)
                  InteractiveLineChart(
                    series: [ChartSeries('الرصيد', AppColors.green, [for (final i in pts) res.balances[i]])],
                    xLabel: (i) {
                      final m = pts[i];
                      final d = DateTime(now.year, now.month + m);
                      return m == 0 ? 'الآن' : '${arabicMonths[d.month - 1]} ${d.year}';
                    },
                    format: sar,
                  ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: StatTile(label: 'ستدّخر فعليًا', value: compactSar(res.contributed))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'عائد مفترض',
                      value: compactSar(math.max(0, res.balances.last - current - res.contributed)),
                      sub: _ret == 0 ? 'بدون عائد' : '${_ret.toStringAsFixed(1)}% سنويًا',
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 18),
            const SectionLabel('هدفك'),
            NumField(label: 'الهدف المالي', value: goal, onChanged: (v) => setState(() => _goal = v)),
            NumField(label: 'المدّخر حاليًا', value: current, onChanged: (v) => setState(() => _current = v)),
            NumField(label: 'الادخار الشهري', value: monthly, onChanged: (v) => setState(() => _monthly = v)),
            const SizedBox(height: 6),
            const SectionLabel('جرّب'),
            GlassCard(
              child: Column(children: [
                SliderRow(
                  label: 'زيادة الادخار سنويًا مع زيادة الراتب',
                  value: _raise,
                  min: 0,
                  max: 15,
                  divisions: 30,
                  display: '${_raise.toStringAsFixed(1)}%',
                  color: AppColors.green,
                  onChanged: (v) => setState(() => _raise = v),
                ),
                SliderRow(
                  label: 'تخفيض المصاريف (يُضاف للادخار شهريًا)',
                  value: _cut,
                  min: 0,
                  max: 3000,
                  divisions: 60,
                  display: sar(_cut),
                  color: AppColors.green,
                  onChanged: (v) => setState(() => _cut = v),
                ),
                SliderRow(
                  label: 'عائد سنوي مفترض',
                  value: _ret,
                  min: 0,
                  max: 8,
                  divisions: 16,
                  display: _ret == 0 ? 'بدون' : '${_ret.toStringAsFixed(1)}%',
                  color: AppColors.green,
                  onChanged: (v) => setState(() => _ret = v),
                ),
              ]),
            ),
            const EstimateNote('العائد افتراض للمقارنة فقط وليس مضمونًا، والوضع الافتراضي بدون عائد. $labDisclaimer'),
          ],
        ),
      ),
    );
  }
}

// ======================= العمل الإضافي =======================

class OvertimeScreen extends ConsumerStatefulWidget {
  const OvertimeScreen({super.key});
  @override
  ConsumerState<OvertimeScreen> createState() => _OvertimeScreenState();
}

class _OvertimeScreenState extends ConsumerState<OvertimeScreen> {
  double _hours = 10, _cost = 0;
  double? _rate, _sleep;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final commuteMin = ref.watch(workCostProvider).valueOrNull?.commuteMinutes ?? 0;
    final ready = ref.watch(readyProvider).valueOrNull;

    // متوسط ساعات العمل وأيامه أسبوعيًا من الجدول للأسابيع الأربعة القادمة
    var weekly = 40.0, days = 5.0;
    if (pattern != null) {
      final from = dateOnly(now), to = from.add(const Duration(days: 28));
      weekly = scheduledBetween(pattern, from, to).inMinutes / 60 / 4;
      var n = 0;
      for (var d = from; d.isBefore(to); d = d.add(const Duration(days: 1))) {
        if (instanceOn(pattern, d) != null) n++;
      }
      days = n / 4;
    }
    final rate = _rate ?? salary?.overtimeHourly ?? 0;
    final sleep = _sleep ?? (ready == null ? 7.0 : ready.sleep / 60);
    final r = simulateOvertime(OvertimeInput(
      hoursPerMonth: _hours,
      hourlyRate: rate,
      costPerHour: _cost,
      regularWeeklyHours: weekly,
      sleepHoursPerDay: sleep,
      commuteHoursPerWeek: commuteMin / 60 * days,
    ));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'محاكي العمل الإضافي'),
            const SizedBox(height: 14),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SliderRow(
                  label: 'ساعات إضافية في الشهر',
                  value: _hours,
                  min: 0,
                  max: 80,
                  divisions: 80,
                  display: '${_hours.round()} ساعة',
                  color: AppColors.amber,
                  onChanged: (v) => setState(() => _hours = v),
                ),
                const SizedBox(height: 6),
                Text('صافي العائد الشهري', style: TextStyle(fontSize: 13, color: p.muted)),
                Text(sar(r.net), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: r.net < 0 ? p.red : null)),
                Text('${sar(r.netPerHour)} صافي لكل ساعة · ${sar(r.net * 12)} سنويًا', style: TextStyle(fontSize: 12.5, color: p.sub)),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: StatTile(label: 'الإجمالي', value: compactSar(r.gross))),
              const SizedBox(width: 10),
              Expanded(child: StatTile(label: 'المصاريف', value: compactSar(r.costs))),
              const SizedBox(width: 10),
              Expanded(child: StatTile(label: 'وقتك أسبوعيًا', value: '${r.weeklyExtraHours.toStringAsFixed(1)} س')),
            ]),
            const SizedBox(height: 18),
            const SectionLabel('أثره على وقتك الشخصي'),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _bar(context, 'وقت حر أسبوعيًا الآن', r.freeHoursBefore, r.freeHoursBefore, AppColors.green),
                const SizedBox(height: 12),
                _bar(context, 'بعد العمل الإضافي', r.freeHoursAfter, r.freeHoursBefore, AppColors.amber),
                const SizedBox(height: 10),
                Text(
                  r.weeklyExtraHours == 0
                      ? 'لا تأثير.'
                      : 'ستخسر ${r.freeLossPct.toStringAsFixed(0)}% من وقتك الحر. كل ساعة منه تساوي ${sar(r.netPerHour)} صافيًا.',
                  style: TextStyle(fontSize: 13, color: p.sub, height: 1.6),
                ),
                if (r.exceeds48) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    Icon(Icons.warning_amber_rounded, size: 18, color: p.red),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('مجموع عملك سيصل إلى ${(weekly + r.weeklyExtraHours).toStringAsFixed(1)} ساعة أسبوعيًا (أكثر من 48).',
                          style: TextStyle(fontSize: 12.5, color: p.red)),
                    ),
                  ]),
                ],
              ]),
            ),
            const SizedBox(height: 18),
            const SectionLabel('الافتراضات'),
            NumField(
              label: salary == null ? 'أجر الساعة الإضافية' : 'أجر الساعة الإضافية (محسوب من راتبك)',
              value: rate,
              onChanged: (v) => setState(() => _rate = v),
            ),
            NumField(label: 'مصاريف مرتبطة بكل ساعة (وجبة، مواصلات...)', value: _cost, onChanged: (v) => setState(() => _cost = v)),
            GlassCard(
              child: SliderRow(
                label: 'ساعات النوم يوميًا',
                value: sleep,
                min: 4,
                max: 10,
                divisions: 12,
                display: '${sleep.toStringAsFixed(1)} ساعة',
                onChanged: (v) => setState(() => _sleep = v),
              ),
            ),
            EstimateNote('ساعات عملك الأسبوعية: ${weekly.toStringAsFixed(1)} من جدولك'
                '${commuteMin > 0 ? '، والتنقل ${(commuteMin / 60 * days).toStringAsFixed(1)} ساعة من «التكلفة الحقيقية للدوام»' : ''}. '
                'أجر الساعة الإضافية = أجر الساعة الفعلي + 50% من أجر الساعة الأساسي. $labDisclaimer'),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, String label, double v, double max, Color color) {
    final p = context.pal;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        Text('${v.toStringAsFixed(1)} ساعة', style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: LinearProgressIndicator(
          value: max <= 0 ? 0 : v / max,
          minHeight: 8,
          backgroundColor: p.track,
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    ]);
  }
}

// ======================= التقاعد =======================

class RetirementScreen extends ConsumerStatefulWidget {
  const RetirementScreen({super.key});
  @override
  ConsumerState<RetirementScreen> createState() => _RetirementScreenState();
}

class _RetirementScreenState extends ConsumerState<RetirementScreen> {
  double _age = 30, _retire = 60, _savings = 0, _growth = 2, _infl = 2;
  double? _monthly;
  int _sel = 1;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final monthly = _monthly ?? (salary == null ? 1000.0 : (salary.gross * 0.1 / 50).round() * 50.0);
    if (_retire <= _age) _retire = _age + 1;
    final input = RetirementInput(
      age: _age.round(),
      retireAge: _retire.round(),
      savings: _savings,
      monthly: monthly,
      monthlyGrowthPct: _growth,
      inflationPct: _infl,
    );
    final sc = simulateRetirement(input);
    final chosen = sc[_sel];
    const colors = [Color(0xFF9AA6B8), AppColors.blue, AppColors.green];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'محاكي التقاعد'),
            const SizedBox(height: 14),
            Segmented(
              labels: [for (final s in sc) '${s.label} ${s.returnPct.toStringAsFixed(0)}%'],
              index: _sel,
              onChanged: (i) => setState(() => _sel = i),
            ),
            const SizedBox(height: 12),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('عند عمر ${input.retireAge} (بعد ${input.years} سنة)', style: TextStyle(fontSize: 13, color: p.muted)),
                const SizedBox(height: 4),
                Text(sar(chosen.nominal), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                Text('تعادل ${sar(chosen.real)} بقيمة اليوم بعد تضخم ${_infl.toStringAsFixed(1)}%',
                    style: TextStyle(fontSize: 12.5, color: p.sub)),
                const SizedBox(height: 14),
                InteractiveLineChart(
                  series: [
                    ChartSeries(chosen.label, colors[_sel], chosen.yearly),
                    for (var i = 0; i < sc.length; i++)
                      if (i != _sel) ChartSeries(sc[i].label, colors[i], sc[i].yearly),
                  ],
                  xLabel: (i) => 'عمر ${input.age + i}',
                  format: compactSar,
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: StatTile(label: 'مجموع ما ستدّخره', value: compactSar(chosen.contributed))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(label: 'دخل شهري تقديري', value: compactSar(chosen.monthlyAt4pct), sub: 'بقاعدة سحب 4% سنويًا'),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 18),
            const SectionLabel('بياناتك'),
            GlassCard(
              child: Column(children: [
                SliderRow(
                  label: 'عمرك الحالي',
                  value: _age,
                  min: 18,
                  max: 64,
                  divisions: 46,
                  display: '${_age.round()} سنة',
                  onChanged: (v) => setState(() => _age = v),
                ),
                SliderRow(
                  label: 'العمر المستهدف للتقاعد',
                  value: _retire,
                  min: 40,
                  max: 70,
                  divisions: 30,
                  display: '${_retire.round()} سنة',
                  onChanged: (v) => setState(() => _retire = v),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            NumField(label: 'مدخراتك الحالية', value: _savings, onChanged: (v) => setState(() => _savings = v)),
            NumField(label: 'ادخارك الشهري', value: monthly, onChanged: (v) => setState(() => _monthly = v)),
            const SizedBox(height: 6),
            const SectionLabel('الافتراضات المستخدمة'),
            GlassCard(
              child: Column(children: [
                SliderRow(
                  label: 'زيادة الادخار الشهري سنويًا',
                  value: _growth,
                  min: 0,
                  max: 10,
                  divisions: 20,
                  display: '${_growth.toStringAsFixed(1)}%',
                  onChanged: (v) => setState(() => _growth = v),
                ),
                SliderRow(
                  label: 'التضخم السنوي',
                  value: _infl,
                  min: 0,
                  max: 6,
                  divisions: 12,
                  display: '${_infl.toStringAsFixed(1)}%',
                  onChanged: (v) => setState(() => _infl = v),
                ),
              ]),
            ),
            const EstimateNote('السيناريوهات: بدون عائد (0%)، متحفظ (3%)، متوسط (6%) سنويًا تُضاف شهريًا. العوائد افتراضات للمقارنة وليست متوقعة '
                'أو مضمونة. لا تشمل المحاكاة معاش التأمينات الاجتماعية ولا مكافأة نهاية الخدمة. قاعدة الـ 4% مرجع شائع وليست ضمانًا. '
                '$labDisclaimer'),
          ],
        ),
      ),
    );
  }
}
