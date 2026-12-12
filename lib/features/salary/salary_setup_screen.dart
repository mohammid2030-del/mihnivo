import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/country.dart';

class SalarySetupScreen extends ConsumerStatefulWidget {
  const SalarySetupScreen({super.key});
  @override
  ConsumerState<SalarySetupScreen> createState() => _SalarySetupScreenState();
}

class _SalarySetupScreenState extends ConsumerState<SalarySetupScreen> {
  final _basic = TextEditingController();
  final _housing = TextEditingController();
  final _transport = TextEditingController();
  final _other = TextEditingController();
  final _deductions = TextEditingController();
  int _gosi = activeCountry.code == 'SA' ? 1 : 0;
  int _payday = 27;
  double _hours = 8;

  @override
  void initState() {
    super.initState();
    final c = ref.read(salaryProvider).valueOrNull?.config;
    if (c != null) {
      String f(double v) => v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());
      _basic.text = f(c.basic);
      _housing.text = f(c.housing);
      _transport.text = f(c.transport);
      _other.text = f(c.otherAllowances);
      _deductions.text = f(c.otherDeductions);
      _gosi = c.country == activeCountry.code ? c.gosiMode : 0;
      _payday = c.payday;
      _hours = c.dailyHours;
    }
  }

  @override
  void dispose() {
    for (final c in [_basic, _housing, _transport, _other, _deductions]) {
      c.dispose();
    }
    super.dispose();
  }

  double _v(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  Future<void> _save() async {
    await ref.read(salaryProvider.notifier).saveConfig(SalaryConfig(
          basic: _v(_basic),
          housing: _v(_housing),
          transport: _v(_transport),
          otherAllowances: _v(_other),
          otherDeductions: _v(_deductions),
          gosiMode: _gosi,
          payday: _payday,
          dailyHours: _hours,
          country: activeCountry.code,
        ));
    if (mounted) Navigator.of(context).pop();
  }

  Widget _field(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, suffixText: activeCountry.currency),
        ),
      );

  Widget _stepper(String label, String value, VoidCallback? dec, VoidCallback? inc) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(tooltip: 'إنقاص', onPressed: dec, icon: const Icon(Icons.remove_circle_outline)),
        SizedBox(width: 34, child: Text(value, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        IconButton(tooltip: 'زيادة', onPressed: inc, icon: const Icon(Icons.add_circle_outline)),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'الراتب والبدلات'),
            const SectionLabel('شهريًا'),
            _field('الراتب الأساسي', _basic),
            _field('بدل السكن', _housing),
            _field('بدل النقل', _transport),
            _field('بدلات أخرى', _other),
            SectionLabel(activeCountry.pensionName),
            Segmented(labels: activeCountry.pensionLabels, index: _gosi, onChanged: (i) => setState(() => _gosi = i)),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                  activeCountry.code == 'AE'
                      ? 'للمواطنين فقط: 5% لمن انضم قبل 31 أكتوبر 2023، و11% لمن انضم بعده، وتُحسب على راتب حساب الاشتراك. '
                          'العاملون في أبوظبي يتبعون صندوق أبوظبي للمعاشات بنسب مختلفة. الوافدون غير مشتركين ولهم مكافأة نهاية الخدمة.'
                      : activeCountry.code == 'BH'
                          ? 'المواطن: 7% تقاعد + 1% تعطل من الأجر. الوافد: 1% تعطل، ومكافأة نهاية خدمته يدفعها صاحب العمل شهريًا للهيئة منذ مارس 2024.'
                      : activeCountry.code == 'QA'
                          ? 'للمواطنين القطريين فقط: 7% من راتبك و14% على صاحب العمل، بحد أعلى 100,000 ريال للراتب. '
                              'الوافدون غير مشتركين ولهم مكافأة نهاية الخدمة.'
                          : 'النظام الجديد لمن بدأ الاشتراك بعد 3 يوليو 2024. تأكد من نظامك في تطبيق تأميناتي.',
                  style: TextStyle(fontSize: 11, color: p.muted, height: 1.5)),
            ),
            const SectionLabel('خصومات ثابتة'),
            _field('خصومات (سلفة، قسط ...)', _deductions),
            const SectionLabel('الصرف والدوام'),
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(children: [
                _stepper('يوم نزول الراتب', '$_payday', _payday > 1 ? () => setState(() => _payday--) : null,
                    _payday < 31 ? () => setState(() => _payday++) : null),
                _stepper('ساعات الدوام اليومية', _hours.toStringAsFixed(0), _hours > 4 ? () => setState(() => _hours--) : null,
                    _hours < 12 ? () => setState(() => _hours++) : null),
              ]),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _v(_basic) > 0 ? _save : null, child: const Text('حفظ')),
            const SizedBox(height: 10),
            Text('تُحفظ مشفّرة على جهازك فقط.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: p.muted)),
          ],
        ),
      ),
    );
  }
}
