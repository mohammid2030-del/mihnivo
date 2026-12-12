import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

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
  int _gosi = 1;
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
      _gosi = c.gosiMode;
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
        ));
    if (mounted) Navigator.of(context).pop();
  }

  Widget _field(String label, TextEditingController c, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, hintText: hint, suffixText: 'ر.س'),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final basicOk = _v(_basic) > 0;
    return Scaffold(
      appBar: AppBar(title: const Text('بيانات الراتب')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          const SectionLabel('الراتب والبدلات (شهريًا)'),
          _field('الراتب الأساسي', _basic),
          _field('بدل السكن', _housing),
          _field('بدل النقل', _transport),
          _field('بدلات أخرى', _other),
          const SectionLabel('التأمينات الاجتماعية'),
          Segmented(labels: SalaryConfig.gosiLabels, index: _gosi, onChanged: (i) => setState(() => _gosi = i)),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'النظام الجديد لمن بدأ الاشتراك بعد 3 يوليو 2024. تأكد من نظامك في تطبيق تأميناتي.',
              style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.5),
            ),
          ),
          const SectionLabel('خصومات أخرى ثابتة'),
          _field('خصومات (سلفة، قسط ...)', _deductions),
          const SectionLabel('الصرف والدوام'),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(children: [
              Row(children: [
                const Expanded(child: Text('يوم نزول الراتب')),
                IconButton(
                  tooltip: 'إنقاص',
                  onPressed: _payday > 1 ? () => setState(() => _payday--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(width: 32, child: Text('$_payday', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                IconButton(
                  tooltip: 'زيادة',
                  onPressed: _payday < 31 ? () => setState(() => _payday++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ]),
              Row(children: [
                const Expanded(child: Text('ساعات الدوام اليومية')),
                IconButton(
                  tooltip: 'إنقاص',
                  onPressed: _hours > 4 ? () => setState(() => _hours--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(width: 32, child: Text(_hours.toStringAsFixed(0), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                IconButton(
                  tooltip: 'زيادة',
                  onPressed: _hours < 12 ? () => setState(() => _hours++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: basicOk ? _save : null, child: const Text('حفظ')),
          const SizedBox(height: 10),
          const Text(
            'تُحفظ مشفّرة على جهازك فقط.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
