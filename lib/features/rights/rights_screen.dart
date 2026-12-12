import 'dart:math' as math;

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
import '../../core/country.dart';

/// محتوى كل دولة في ملف JSON بنفس البنية (assets/rights/<رمز الدولة>.json).
final rightsProvider = FutureProvider.family<RightsPack, String>((ref, country) async {
  return RightsPack.parse(await rootBundle.loadString(countryByCode(country).rightsAsset));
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
    final pack = ref.watch(rightsProvider(activeCountry.code));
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
                Text('غيّر الدولة من الإعدادات', style: TextStyle(fontSize: 12, color: p.muted)),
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
  double _night = 0, _rest = 0, _unpaid = 0, _noticeDays = 30, _probMonths = 6;
  int _probCase = 0;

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
              '${money(r.due)} ${activeCountry.currency}',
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
            _result('إجازتك السنوية', '$days يومًا', note: 'أجرها ${money(wage / 30 * days)} ${activeCountry.currency} يُدفع مقدمًا · مدة الخدمة ${years.toStringAsFixed(1)} سنة'),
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
              '${money(s.pay)} ${activeCountry.currency}',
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
            _result('التعويض التقديري', '${money(comp)} ${activeCountry.currency}',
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
              '${money(overtimePay(hours: _hours, fullWage: wage, basicWage: basic, dailyHours: salary?.dailyHours ?? 8))} ${activeCountry.currency}',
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
      'ae_eos' => () {
          final r = endOfServiceUae(basic: basic, start: start, end: _end, unpaidDays: _unpaid.round());
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NumField(label: 'الأجر الأساسي الأخير', value: basic, onChanged: (v) => setState(() => _basic = v)),
            dates(),
            SliderRow(
              label: 'أيام غياب دون أجر (تُستبعد)',
              value: _unpaid,
              min: 0,
              max: 180,
              divisions: 180,
              display: '${_unpaid.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _unpaid = v),
            ),
            _result(
              'المكافأة التقديرية',
              '${money(r.due)} ${activeCountry.currency}',
              note: r.years < 1
                  ? 'لا تُستحق المكافأة قبل إتمام سنة خدمة متصلة.'
                  : 'مدة الخدمة ${r.years.toStringAsFixed(2)} سنة · 21 يومًا من الأساسي عن كل سنة من الخمس الأولى و30 بعدها، وبحد أقصى أجر سنتين.',
            ),
          ]);
        },
      'ae_annual' => () {
          final days = annualLeaveDaysUae(years);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NumField(label: 'الأجر الأساسي', value: basic, onChanged: (v) => setState(() => _basic = v)),
            dates(),
            _result('إجازتك السنوية', days == 0 ? 'لا تستحق بعد' : '$days يومًا',
                note: days == 0
                    ? 'تبدأ بعد إتمام 6 أشهر: يومان عن كل شهر حتى إتمام السنة.'
                    : 'مدة الخدمة ${years.toStringAsFixed(1)} سنة · بدل الأيام غير المستخدمة عند انتهاء الخدمة يُحسب على الأساسي: ${money(basic / 30 * days)} ${activeCountry.currency}'),
          ]);
        },
      'ae_sick' => () {
          final s = sickPayUae(_sickDays.round(), wage);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            SliderRow(
              label: 'أيام الإجازة المرضية خلال السنة (بعد التجربة)',
              value: _sickDays,
              min: 1,
              max: 120,
              divisions: 119,
              display: '${_sickDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _sickDays = v),
            ),
            _result(
              'أجرك عن هذه الأيام',
              '${money(s.pay)} ${activeCountry.currency}',
              note: '${s.fullDays} بأجر كامل · ${s.threeQuarterDays} بنصف الأجر · ${s.unpaidDays} دون أجر'
                  '${s.beyondDays > 0 ? ' · ${s.beyondDays} يومًا تتجاوز 90 يومًا' : ''}',
            ),
          ]);
        },
      'ae_notice' => () {
          final last = _end.add(Duration(days: _noticeDays.round()));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SliderRow(
              label: 'مدة الإشعار في عقدك',
              value: _noticeDays,
              min: 30,
              max: 90,
              divisions: 60,
              display: '${_noticeDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _noticeDays = v),
            ),
            OutlinedButton(
              onPressed: () async {
                final d = await _pick(_end);
                if (d != null) setState(() => _end = d);
              },
              child: Text('تاريخ الإشعار: ${dayMonth(_end)} ${_end.year}'),
            ),
            _result('آخر يوم عمل تقريبًا', '${fullDate(last)} ${last.year}',
                note: 'الإشعار بين 30 و90 يومًا، ومن لا يلتزم به يدفع للطرف الآخر بدل مدة الإشعار على آخر أجر.'),
            const SizedBox(height: 12),
            wageField,
            _result('بدل الإشعار إن لم يُلتزم به', '${money(wage / 30 * _noticeDays.round())} ${activeCountry.currency}'),
          ]);
        },
      'ae_overtime' => () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NumField(label: 'الأجر الأساسي', value: basic, onChanged: (v) => setState(() => _basic = v)),
            SliderRow(
              label: 'ساعات إضافية عادية',
              value: _hours,
              min: 0,
              max: 100,
              divisions: 100,
              display: '${_hours.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _hours = v),
            ),
            SliderRow(
              label: 'منها بين 10 مساءً و4 فجرًا (لغير المناوبات)',
              value: math.min(_night, _hours),
              min: 0,
              max: 100,
              divisions: 100,
              display: '${math.min(_night, _hours).round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _night = v),
            ),
            SliderRow(
              label: 'ساعات في يوم الراحة (دون يوم بديل)',
              value: _rest,
              min: 0,
              max: 60,
              divisions: 60,
              display: '${_rest.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _rest = v),
            ),
            _result(
              'أجر العمل الإضافي',
              '${money(overtimePayUae(basicWage: basic, dayHours: _hours - math.min(_night, _hours), nightHours: math.min(_night, _hours), restDayHours: _rest, dailyHours: salary?.dailyHours ?? 8))} ${activeCountry.currency}',
              note: 'أجر الساعة الأساسي (الأساسي ÷ 30 ÷ ${trimNum(salary?.dailyHours ?? 8)}) + 25%، والليلي ويوم الراحة + 50%.',
            ),
          ]),
      'ae_probation' => () {
          final end = probationEndUae(start, _probMonths.round());
          const notes = [
            'إنهاء صاحب العمل أثناء التجربة: إشعار كتابي قبل 14 يومًا.',
            'الانتقال لصاحب عمل آخر في الدولة: إشعار كتابي قبل شهر على الأقل.',
            'الاستقالة لمغادرة الدولة: إشعار كتابي قبل 14 يومًا.',
          ];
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
              value: _probMonths,
              min: 1,
              max: 6,
              divisions: 5,
              display: '${_probMonths.round()} ${_probMonths.round() <= 2 ? 'شهر' : 'أشهر'}',
              color: AppColors.green,
              onChanged: (v) => setState(() => _probMonths = v),
            ),
            _result('تنتهي التجربة في', '${fullDate(end)} ${end.year}', note: 'لا تزيد على 6 أشهر ولا تُمدّد.'),
            const SizedBox(height: 10),
            Segmented(labels: const ['إنهاء', 'انتقال', 'مغادرة'], index: _probCase, onChanged: (i) => setState(() => _probCase = i)),
            const SizedBox(height: 8),
            Text(notes[_probCase], style: TextStyle(fontSize: 13, color: context.pal.sub, height: 1.6)),
          ]);
        },
      'qa_eos' => () {
          final r = endOfServiceQatar(basic: basic, start: start, end: _end);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NumField(label: 'الأجر الأساسي الأخير', value: basic, onChanged: (v) => setState(() => _basic = v)),
            dates(),
            _result(
              'المكافأة (الحد الأدنى)',
              '${money(r.due)} ${activeCountry.currency}',
              note: r.years < 1
                  ? 'لا تُستحق المكافأة قبل إتمام سنة خدمة كاملة.'
                  : 'مدة الخدمة ${r.years.toStringAsFixed(2)} سنة · أجر 3 أسابيع من آخر أساسي عن كل سنة، وأجزاء السنة بنسبتها. عقدك قد يمنح أكثر.',
            ),
          ]);
        },
      'qa_annual' => () {
          final w = annualLeaveWeeksQatar(years);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NumField(label: 'الأجر الأساسي', value: basic, onChanged: (v) => setState(() => _basic = v)),
            dates(),
            _result('إجازتك السنوية (الحد الأدنى)', w == 0 ? 'لا تستحق بعد' : '$w أسابيع',
                note: w == 0
                    ? 'تُستحق بعد إتمام سنة خدمة كاملة.'
                    : 'مدة الخدمة ${years.toStringAsFixed(1)} سنة · 3 أسابيع لأقل من 5 سنوات و4 بعدها. بدل الإجازة غير المستخدمة يُحسب على الأساسي: ${money(basic / 30 * 7 * w)} ${activeCountry.currency}'),
          ]);
        },
      'qa_sick' => () {
          final s = sickPayQatar(_sickDays.round(), wage);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            SliderRow(
              label: 'أيام الإجازة المرضية (بعد 3 أشهر خدمة)',
              value: _sickDays,
              min: 1,
              max: 120,
              divisions: 119,
              display: '${_sickDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _sickDays = v),
            ),
            _result(
              'أجرك عن هذه الأيام',
              '${money(s.pay)} ${activeCountry.currency}',
              note: '${s.fullDays} بأجر كامل · ${s.threeQuarterDays} بنصف الأجر · ${s.unpaidDays} دون أجر'
                  '${s.beyondDays > 0 ? ' · ${s.beyondDays} يومًا بعد الأسبوع 12 (يجوز إنهاء العقد)' : ''}',
            ),
          ]);
        },
      'qa_notice' => () {
          final m = noticeMonthsQatar(years);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            dates(),
            NumField(label: 'الأجر الأساسي', value: basic, onChanged: (v) => setState(() => _basic = v)),
            _result('مهلة الإشعار', m == 1 ? 'شهر واحد' : 'شهران',
                note: 'بعد انتهاء التجربة: شهر خلال أول سنتين، وشهران بعدهما (المادة 49). '
                    'من ينهي العقد دون إشعار يدفع للطرف الآخر الأجر الأساسي عن المهلة أو ما تبقى منها: ${money(basic * m)} ${activeCountry.currency}'),
          ]);
        },
      'qa_overtime' => () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NumField(label: 'الأجر الأساسي', value: basic, onChanged: (v) => setState(() => _basic = v)),
            SliderRow(
              label: 'ساعات إضافية عادية',
              value: _hours,
              min: 0,
              max: 100,
              divisions: 100,
              display: '${_hours.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _hours = v),
            ),
            SliderRow(
              label: 'منها بين 9 مساءً و3 فجرًا (لغير المناوبات)',
              value: math.min(_night, _hours),
              min: 0,
              max: 100,
              divisions: 100,
              display: '${math.min(_night, _hours).round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _night = v),
            ),
            SliderRow(
              label: 'ساعات يوم الجمعة (دون يوم بديل)',
              value: _rest,
              min: 0,
              max: 60,
              divisions: 60,
              display: '${_rest.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _rest = v),
            ),
            _result(
              'أجر العمل الإضافي (الحد الأدنى)',
              '${money(overtimePayQatar(basicWage: basic, dayHours: _hours - math.min(_night, _hours), nightHours: math.min(_night, _hours), restDayHours: _rest, dailyHours: salary?.dailyHours ?? 8))} ${activeCountry.currency}',
              note: 'أجر الساعة الأساسي (الأساسي ÷ 30 ÷ ${trimNum(salary?.dailyHours ?? 8)}) + 25%، والليلي + 50%، ويوم الراحة الأساسي + 150%.',
            ),
          ]),
      'qa_probation' => () {
          final end = probationEndUae(start, _probMonths.round());
          const notes = [
            'إنهاء صاحب العمل لعدم صلاحية العامل: إشعار قبل شهر على الأقل.',
            'الانتقال لصاحب عمل آخر: إشعار كتابي قبل شهر على الأقل.',
            'الاستقالة لمغادرة الدولة: المهلة المتفق عليها، بحد أقصى شهرين.',
          ];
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
              value: _probMonths,
              min: 1,
              max: 6,
              divisions: 5,
              display: '${_probMonths.round()} ${_probMonths.round() <= 2 ? 'شهر' : 'أشهر'}',
              color: AppColors.green,
              onChanged: (v) => setState(() => _probMonths = v),
            ),
            _result('تنتهي التجربة في', '${fullDate(end)} ${end.year}', note: 'لا تزيد على 6 أشهر، ولا يجوز تعيين العامل تحت التجربة أكثر من مرة لدى نفس صاحب العمل.'),
            const SizedBox(height: 10),
            Segmented(labels: const ['إنهاء', 'انتقال', 'مغادرة'], index: _probCase, onChanged: (i) => setState(() => _probCase = i)),
            const SizedBox(height: 8),
            Text(notes[_probCase], style: TextStyle(fontSize: 13, color: context.pal.sub, height: 1.6)),
          ]);
        },
      'bh_eos' => () {
          final r = endOfServiceBahrain(wage: wage, start: start, end: _end);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            dates(),
            _result(
              'المكافأة التقديرية',
              '${money(r.due)} ${activeCountry.currency}',
              note: 'مدة الخدمة ${r.years.toStringAsFixed(2)} سنة · أجر نصف شهر عن كل سنة من الثلاث الأولى، وشهر عن كل سنة بعدها، وأجزاء السنة بنسبتها. '
                  'للوافدين: ما بعد 1 مارس 2024 تصرفه الهيئة العامة للتأمين الاجتماعي، وما قبله يدفعه صاحب العمل.',
            ),
          ]);
        },
      'bh_annual' => () {
          final d = annualLeaveDaysBahrain(years);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            dates(),
            _result('إجازتك السنوية', d == 0 ? 'لا تستحق بعد' : '${trimNum(d)} يومًا',
                note: years >= 1
                    ? 'مدة الخدمة ${years.toStringAsFixed(1)} سنة · 30 يومًا على الأقل. قيمة الإجازة كاملة على أجرك: ${money(wage / 30 * d)} ${activeCountry.currency}'
                    : 'قبل إتمام السنة: يومان ونصف عن كل شهر خدمة.'),
          ]);
        },
      'bh_sick' => () {
          final s = sickPayBahrain(_sickDays.round(), wage);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            SliderRow(
              label: 'أيام الإجازة المرضية خلال السنة (بعد 3 أشهر خدمة)',
              value: _sickDays,
              min: 1,
              max: 120,
              divisions: 119,
              display: '${_sickDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _sickDays = v),
            ),
            _result(
              'أجرك عن هذه الأيام',
              '${money(s.pay)} ${activeCountry.currency}',
              note: '${s.fullDays} بأجر كامل · ${s.threeQuarterDays} بنصف الأجر · ${s.unpaidDays} دون أجر'
                  '${s.beyondDays > 0 ? ' · ${s.beyondDays} يومًا تتجاوز 55 يومًا' : ''}',
            ),
          ]);
        },
      'bh_notice' => () {
          final last = _end.add(Duration(days: _noticeDays.round()));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SliderRow(
              label: 'مدة الإشعار في عقدك',
              value: _noticeDays,
              min: 30,
              max: 90,
              divisions: 60,
              display: '${_noticeDays.round()} يوم',
              color: AppColors.green,
              onChanged: (v) => setState(() => _noticeDays = v),
            ),
            OutlinedButton(
              onPressed: () async {
                final d = await _pick(_end);
                if (d != null) setState(() => _end = d);
              },
              child: Text('تاريخ الإشعار: ${dayMonth(_end)} ${_end.year}'),
            ),
            _result('آخر يوم عمل تقريبًا', '${fullDate(last)} ${last.year}',
                note: 'الإشعار 30 يومًا على الأقل (المادة 99)، ومن لا يلتزم به يدفع للطرف الآخر أجر مدة الإشعار أو ما تبقى منها. '
                    'وأثناء إشعار صاحب العمل لك يوم كامل أو 8 ساعات أسبوعيًا بأجر للبحث عن عمل.'),
            const SizedBox(height: 12),
            wageField,
            _result('بدل الإشعار إن لم يُلتزم به', '${money(wage / 30 * _noticeDays.round())} ${activeCountry.currency}'),
          ]);
        },
      'bh_overtime' => () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            wageField,
            SliderRow(
              label: 'ساعات إضافية عادية',
              value: _hours,
              min: 0,
              max: 100,
              divisions: 100,
              display: '${_hours.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _hours = v),
            ),
            SliderRow(
              label: 'منها بين 7 مساءً و7 صباحًا',
              value: math.min(_night, _hours),
              min: 0,
              max: 100,
              divisions: 100,
              display: '${math.min(_night, _hours).round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _night = v),
            ),
            SliderRow(
              label: 'ساعات يوم الراحة (دون يوم بديل)',
              value: _rest,
              min: 0,
              max: 60,
              divisions: 60,
              display: '${_rest.round()} ساعة',
              color: AppColors.green,
              onChanged: (v) => setState(() => _rest = v),
            ),
            _result(
              'أجر العمل الإضافي (الحد الأدنى)',
              '${money(overtimePayBahrain(wage: wage, dayHours: _hours - math.min(_night, _hours), nightHours: math.min(_night, _hours), restDayHours: _rest, dailyHours: salary?.dailyHours ?? 8))} ${activeCountry.currency}',
              note: 'أجر الساعة (الأجر ÷ 30 ÷ ${trimNum(salary?.dailyHours ?? 8)}) + 25% نهارًا و+ 50% ليلًا، ويوم الراحة + 150%.',
            ),
          ]),
      'bh_probation' => () {
          final end = probationEndBahrain(start, _probMonths.round());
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
              value: _probMonths,
              min: 1,
              max: 6,
              divisions: 5,
              display: '${_probMonths.round()} ${_probMonths.round() <= 2 ? 'شهر' : 'أشهر'}',
              color: AppColors.green,
              onChanged: (v) => setState(() => _probMonths = v),
            ),
            _result('تنتهي التجربة في', '${fullDate(end)} ${end.year}',
                note: _probMonths.round() > 3
                    ? 'أكثر من 3 أشهر مسموح فقط للمهن التي يحددها الوزير، وبحد أقصى 6 أشهر.'
                    : 'لا تزيد على 3 أشهر (6 لمهن يحددها الوزير)، ومرة واحدة لدى صاحب العمل نفسه. لكل طرف الإنهاء أثناءها بإخطار قبل يوم على الأقل.'),
          ]);
        },
      _ => () => const SizedBox.shrink(),
    };

    return GlassCard(child: body());
  }
}
