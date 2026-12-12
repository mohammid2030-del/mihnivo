import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/payroll.dart';
import '../../domain/rights.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';

/// المحتوى المتاح حاليًا. إضافة دولة = ملف JSON جديد بنفس البنية.
const rightsCountries = {'SA': 'assets/rights/sa.json'};

final rightsProvider = FutureProvider.family<RightsPack, String>((ref, country) async {
  return RightsPack.parse(await rootBundle.loadString(rightsCountries[country]!));
});

IconData _icon(String name) => switch (name) {
      'schedule' => Icons.schedule,
      'nightlight' => Icons.nightlight_outlined,
      'more_time' => Icons.more_time,
      'beach_access' => Icons.beach_access_outlined,
      'healing' => Icons.healing_outlined,
      'family_restroom' => Icons.family_restroom,
      'hourglass_bottom' => Icons.hourglass_bottom,
      'assignment_late' => Icons.assignment_late_outlined,
      'logout' => Icons.logout,
      'workspace_premium' => Icons.workspace_premium_outlined,
      'payments' => Icons.payments_outlined,
      'celebration' => Icons.celebration_outlined,
      _ => Icons.gavel_outlined,
    };

Future<void> openSource(BuildContext context, String url) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) toast(context, 'تعذّر فتح المصدر');
}

class RightsScreen extends ConsumerWidget {
  const RightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final pack = ref.watch(rightsProvider('SA'));
    return Scaffold(
      body: SafeArea(
        child: pack.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Text('تعذّر تحميل المحتوى. لن نعرض معلومات قانونية غير مكتملة المصدر.', style: TextStyle(color: p.red)),
          ),
          data: (r) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const ScreenHeader(title: 'حقوقي الوظيفية', subtitle: 'من المصادر الحكومية الرسمية'),
              const SizedBox(height: 12),
              Row(children: [
                Pill(r.countryName, color: AppColors.green),
                const SizedBox(width: 8),
                Text('دول أخرى قريبًا', style: TextStyle(fontSize: 12, color: p.muted)),
              ]),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.verified_outlined, size: 18, color: p.greenSoft),
                    const SizedBox(width: 6),
                    Text('آخر تحقق: ${dayMonth(r.verifiedAt)} ${r.verifiedAt.year}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 6),
                  Text(r.law, style: TextStyle(fontSize: 12.5, color: p.sub, height: 1.6)),
                  const SizedBox(height: 6),
                  Text(r.scope, style: TextStyle(fontSize: 12, color: p.muted, height: 1.6)),
                ]),
              ),
              const SizedBox(height: 16),
              for (final t in r.topics)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RightTopicScreen(pack: r, topic: t))),
                    child: Row(children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: AppColors.green.withAlpha(36), borderRadius: BorderRadius.circular(12)),
                        child: Icon(_icon(t.icon), size: 20, color: p.greenSoft),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(t.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                      if (t.calc.isNotEmpty) Pill('حاسبة', color: AppColors.blue),
                      const SizedBox(width: 6),
                      Icon(Icons.chevron_left, color: p.muted),
                    ]),
                  ),
                ),
              const SizedBox(height: 8),
              Text(r.disclaimer, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.7)),
            ],
          ),
        ),
      ),
    );
  }
}

class RightTopicScreen extends StatelessWidget {
  const RightTopicScreen({super.key, required this.pack, required this.topic});
  final RightsPack pack;
  final RightTopic topic;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final used = <String>{for (final x in topic.points) x.src};
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            ScreenHeader(title: topic.title, subtitle: 'آخر تحقق ${dayMonth(pack.verifiedAt)} ${pack.verifiedAt.year}'),
            const SizedBox(height: 14),
            for (final pt in topic.points)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(pt.text, style: const TextStyle(fontSize: 14.5, height: 1.75)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if (pt.ref.isNotEmpty) Pill(pt.ref, color: AppColors.violet),
                      InkWell(
                        onTap: () => openSource(context, pack.sources[pt.src]!.url),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.link, size: 15, color: p.blueSoft),
                          const SizedBox(width: 3),
                          Text('المصدر: ${pack.sources[pt.src]!.publisher}', style: TextStyle(fontSize: 12, color: p.blueSoft)),
                        ]),
                      ),
                    ]),
                    if (pt.pending != null) ...[
                      const SizedBox(height: 8),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.info_outline, size: 16, color: AppColors.amber),
                        const SizedBox(width: 6),
                        Expanded(child: Text(pt.pending!, style: const TextStyle(fontSize: 12, color: AppColors.amber, height: 1.6))),
                      ]),
                    ],
                  ]),
                ),
              ),
            if (topic.calc.isNotEmpty) ...[
              const SizedBox(height: 6),
              const SectionLabel('احسب'),
              RightsCalculator(kind: topic.calc),
            ],
            const SizedBox(height: 16),
            const SectionLabel('المصادر'),
            for (final id in used)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.account_balance_outlined, color: p.muted),
                title: Text(pack.sources[id]!.title, style: const TextStyle(fontSize: 13.5)),
                subtitle: Text(pack.sources[id]!.publisher, style: TextStyle(fontSize: 12, color: p.muted)),
                trailing: Icon(Icons.open_in_new, size: 18, color: p.blueSoft),
                onTap: () => openSource(context, pack.sources[id]!.url),
              ),
            const SizedBox(height: 8),
            Text(pack.disclaimer, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.7)),
          ],
        ),
      ),
    );
  }
}

class RightsCalculator extends ConsumerStatefulWidget {
  const RightsCalculator({super.key, required this.kind});
  final String kind;
  @override
  ConsumerState<RightsCalculator> createState() => _RightsCalculatorState();
}

class _RightsCalculatorState extends ConsumerState<RightsCalculator> {
  double? _wage, _basic;
  DateTime? _start;
  DateTime _end = dateOnly(DateTime.now());
  bool _resign = false, _byEmployer = true, _monthly = true;
  double _hours = 10, _sickDays = 40, _probDays = 90, _excluded = 0;

  Future<DateTime?> _pick(DateTime init, {DateTime? first}) => showDatePicker(
        context: context,
        initialDate: init,
        firstDate: first ?? DateTime(1980),
        lastDate: DateTime(DateTime.now().year + 5),
      );

  Widget _result(String label, String value, {String? note}) {
    final p = context.pal;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.green.withAlpha(30), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 12.5, color: p.sub)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        if (note != null) ...[const SizedBox(height: 4), Text(note, style: TextStyle(fontSize: 12, color: p.sub, height: 1.5))],
        const SizedBox(height: 6),
        Text('تقديري للتوعية، وليس مستحقًا مؤكدًا.', style: TextStyle(fontSize: 11, color: p.muted)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final wage = _wage ?? salary?.gross ?? 0;
    final basic = _basic ?? salary?.basic ?? 0;
    final start = _start ?? DateTime(_end.year - 3, _end.month, _end.day);
    final years = _end.difference(start).inDays / 365;

    Widget dates() => Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final d = await _pick(start);
                if (d != null) setState(() => _start = d);
              },
              child: Text('من ${dayMonth(start)} ${start.year}', style: const TextStyle(fontSize: 13)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final d = await _pick(_end, first: start);
                if (d != null) setState(() => _end = d);
              },
              child: Text('إلى ${dayMonth(_end)} ${_end.year}', style: const TextStyle(fontSize: 13)),
            ),
          ),
        ]);

    final wageField = NumField(label: 'الأجر الشهري الكامل (الأخير)', value: wage, onChanged: (v) => setState(() => _wage = v));

    final body = switch (widget.kind) {
      'eos' => () {
          final r = endOfService(wage: wage, start: start, end: _end, resignation: _resign);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            dates(),
            const SizedBox(height: 10),
            Segmented(labels: const ['انتهاء أو إنهاء', 'استقالة'], index: _resign ? 1 : 0, onChanged: (i) => setState(() => _resign = i == 1)),
            _result(
              'المكافأة التقديرية',
              '${money(r.due)} ر.س',
              note: 'مدة الخدمة ${r.years.toStringAsFixed(2)} سنة · المكافأة الكاملة ${money(r.full)}'
                  '${_resign ? ' · نسبة الاستحقاق عند الاستقالة ${r.factor == 0 ? 'لا شيء (أقل من سنتين)' : r.factor == 1 ? 'كاملة' : r.factor < 0.5 ? 'الثلث' : 'الثلثان'}' : ''}',
            ),
          ]);
        },
      'annual' => () {
          final days = annualLeaveDays(years);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            dates(),
            _result('إجازتك السنوية', '$days يومًا', note: 'أجرها ${money(wage / 30 * days)} ر.س يُدفع مقدمًا · مدة الخدمة ${years.toStringAsFixed(1)} سنة'),
          ]);
        },
      'sick' => () {
          final s = sickPay(_sickDays.round(), wage);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            SliderRow(
              label: 'أيام الإجازة المرضية خلال السنة',
              value: _sickDays,
              min: 1,
              max: 150,
              divisions: 149,
              display: '${_sickDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _sickDays = v),
            ),
            _result(
              'أجرك عن هذه الأيام',
              '${money(s.pay)} ر.س',
              note: '${s.fullDays} بأجر كامل · ${s.threeQuarterDays} بثلاثة أرباع · ${s.unpaidDays} دون أجر'
                  '${s.beyondDays > 0 ? ' · ${s.beyondDays} يومًا تتجاوز ما ينص عليه النظام' : ''}',
            ),
          ]);
        },
      'notice' => () {
          final days = noticeDays(byEmployer: _byEmployer, monthlyWage: _monthly);
          final last = _end.add(Duration(days: days));
          final comp = unfairTerminationComp(wage: wage, serviceYears: years, fixedTerm: false);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Segmented(labels: const ['من صاحب العمل', 'من العامل'], index: _byEmployer ? 0 : 1, onChanged: (i) => setState(() => _byEmployer = i == 0)),
            const SizedBox(height: 8),
            Segmented(labels: const ['أجر شهري', 'غير شهري'], index: _monthly ? 0 : 1, onChanged: (i) => setState(() => _monthly = i == 0)),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () async {
                final d = await _pick(_end);
                if (d != null) setState(() => _end = d);
              },
              child: Text('تاريخ الإشعار: ${dayMonth(_end)} ${_end.year}'),
            ),
            _result('مدة الإشعار (عقد غير محدد المدة)', '$days يومًا على الأقل', note: 'أقرب تاريخ لانتهاء العلاقة: ${dayMonth(last)} ${last.year}'),
            const SizedBox(height: 14),
            Text('تعويض الإنهاء لسبب غير مشروع (عقد غير محدد المدة)', style: TextStyle(fontSize: 13, color: context.pal.sub)),
            const SizedBox(height: 8),
            wageField,
            OutlinedButton(
              onPressed: () async {
                final d = await _pick(start);
                if (d != null) setState(() => _start = d);
              },
              child: Text('بداية الخدمة: ${dayMonth(start)} ${start.year}'),
            ),
            _result('التعويض التقديري', '${money(comp)} ر.س',
                note: '15 يومًا عن كل سنة (${years.toStringAsFixed(1)} سنة) وبحد أدنى أجر شهرين، ما لم يحدد العقد تعويضًا آخر.'),
          ]);
        },
      'overtime' => () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            NumField(label: 'الأجر الأساسي', value: basic, onChanged: (v) => setState(() => _basic = v)),
            SliderRow(
              label: 'ساعات العمل الإضافي',
              value: _hours,
              min: 1,
              max: 100,
              divisions: 99,
              display: '${_hours.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _hours = v),
            ),
            _result(
              'أجر العمل الإضافي',
              '${money(overtimePay(hours: _hours, fullWage: wage, basicWage: basic, dailyHours: salary?.dailyHours ?? 8))} ر.س',
              note: 'أجر الساعة (الأجر ÷ 30 ÷ ${trimNum(salary?.dailyHours ?? 8)}) + 50% من أجر الساعة الأساسي.',
            ),
          ]),
      'probation' => () {
          final end = probationEnd(start, _probDays.round(), excludedDays: _excluded.round());
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton(
              onPressed: () async {
                final d = await _pick(start);
                if (d != null) setState(() => _start = d);
              },
              child: Text('بداية العمل: ${dayMonth(start)} ${start.year}'),
            ),
            SliderRow(
              label: 'مدة التجربة في عقدك',
              value: _probDays,
              min: 1,
              max: 180,
              divisions: 179,
              display: '${_probDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _probDays = v),
            ),
            SliderRow(
              label: 'أيام إجازات مستثناة (العيدان، الوطني، التأسيس، المرضية)',
              value: _excluded,
              min: 0,
              max: 30,
              divisions: 30,
              display: '${_excluded.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _excluded = v),
            ),
            _result('تنتهي التجربة تقريبًا في', '${fullDate(end)} ${end.year}'),
          ]);
        },
      _ => () => const SizedBox.shrink(),
    };

    return GlassCard(child: body());
  }
}
