import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import 'salary_setup_screen.dart';

class SalaryScreen extends ConsumerStatefulWidget {
  const SalaryScreen({super.key});
  @override
  ConsumerState<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends ConsumerState<SalaryScreen> {
  bool _hidden = false;

  String _m(double v) => _hidden ? '••••' : money(v);

  Future<void> _enterReceived(String key, double? current) async {
    final c = TextEditingController(text: current == null ? '' : current.toStringAsFixed(2));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('المبلغ المستلم فعليًا'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: const InputDecoration(suffixText: 'ر.س'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, double.tryParse(c.text)), child: const Text('حفظ')),
        ],
      ),
    );
    c.dispose();
    if (v != null) await ref.read(salaryProvider.notifier).setReceived(key, v);
  }

  @override
  Widget build(BuildContext context) {
    final now = watchNow(ref);
    final salary = ref.watch(salaryProvider).valueOrNull;
    final config = salary?.config;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];

    if (config == null || pattern == null) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.account_balance_wallet_outlined, size: 56, color: AppColors.blueSoft),
            const SizedBox(height: 16),
            const Text('احسب راتبك بدقة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              'أدخل راتبك وبدلاتك مرة وحدة، ومهنيفو يحسب العمل الإضافي والتأمينات والصافي كل شهر من حضورك الفعلي.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.7, color: Color(0xFFB7C2D3)),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SalarySetupScreen())),
              child: const Text('إدخال بيانات الراتب'),
            ),
          ]),
        ),
      );
    }

    final payday = nextPayday(now, config.payday);
    final daysLeft = daysBetween(now, payday);
    final monthStart = DateTime(now.year, now.month);
    final monthEnd = DateTime(now.year, now.month + 1);
    final ot = overtimeIn(pattern, records, monthStart, monthEnd);
    final slip = payslip(config, ot);
    final key = '${now.year}-${two(now.month)}';
    final received = salary!.received[key];
    final diff = received == null ? 0.0 : received - slip.net;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(children: [
            const Expanded(child: Text('الراتب', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
            IconButton(
              tooltip: _hidden ? 'إظهار المبالغ' : 'إخفاء المبالغ',
              onPressed: () => setState(() => _hidden = !_hidden),
              style: IconButton.styleFrom(backgroundColor: AppColors.card, minimumSize: const Size(44, 44)),
              icon: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'تعديل بيانات الراتب',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SalarySetupScreen())),
              style: IconButton.styleFrom(backgroundColor: AppColors.card, minimumSize: const Size(44, 44)),
              icon: const Icon(Icons.edit_outlined),
            ),
          ]),
          const SizedBox(height: 14),
          GlassCard(
            padding: const EdgeInsets.all(20),
            color: const Color(0x2B3D8BFF),
            borderColor: const Color(0x4D8DB8FF),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('صافي الراتب المتوقع · ${arabicMonths[now.month - 1]}', style: const TextStyle(fontSize: 13, color: Color(0xFFC9D8F2))),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(_m(slip.net), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
                const SizedBox(width: 6),
                const Text('ر.س', style: TextStyle(fontSize: 15, color: AppColors.titanium)),
              ]),
              const SizedBox(height: 6),
              Text(
                daysLeft == 0 ? 'ينزل اليوم' : 'ينزل ${dayMonth(payday)} · بعد $daysLeft يوم',
                style: const TextStyle(fontSize: 12, color: Color(0xFFC9D8F2)),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              _line('الراتب الأساسي', _m(config.basic)),
              if (config.housing > 0) _line('بدل السكن', _m(config.housing)),
              if (config.transport > 0) _line('بدل النقل', _m(config.transport)),
              if (config.otherAllowances > 0) _line('بدلات أخرى', _m(config.otherAllowances)),
              _line('عمل إضافي (${hoursLabel(ot)} ساعة)', '+${_m(slip.overtimePay)}', color: AppColors.greenSoft),
              if (slip.gosi > 0) _line('التأمينات الاجتماعية', '−${_m(slip.gosi)}', color: AppColors.red),
              if (slip.otherDeductions > 0) _line('خصومات أخرى', '−${_m(slip.otherDeductions)}', color: AppColors.red),
              _line('الصافي', _m(slip.net), bold: true, last: true),
            ]),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('مقارنة بالمستلم فعليًا', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    received == null
                        ? 'لم تسجّل المبلغ المستلم لهذا الشهر'
                        : diff.abs() < 1
                            ? 'مطابق للمتوقع'
                            : diff > 0
                                ? 'استلمت أكثر بـ ${_m(diff)} ر.س'
                                : 'ينقص ${_m(-diff)} ر.س عن المتوقع، راجع مسير الراتب',
                    style: TextStyle(
                      fontSize: 12,
                      color: received == null
                          ? AppColors.muted
                          : (diff.abs() < 1 || diff > 0 ? AppColors.greenSoft : AppColors.amber),
                    ),
                  ),
                ]),
              ),
              TextButton(onPressed: () => _enterReceived(key, received), child: Text(received == null ? 'تسجيل' : 'تعديل')),
            ]),
          ),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('كيف حسبنا العمل الإضافي؟', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(
                'أجر الساعة الفعلي ${_m(config.hourlyActual)} + 50% من أجر الساعة الأساسي ${_m(config.hourlyBasic)} '
                '= ${_m(config.overtimeHourly)} ر.س للساعة (المادة 107 من نظام العمل). '
                'الساعات من حضورك: ما بعد نهاية المناوبة والعمل في أيام الراحة.',
                style: const TextStyle(fontSize: 12, height: 1.7, color: AppColors.muted),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          const Text('الأرقام تقديرية للمساعدة وليست مستندًا رسميًا.', style: TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    );
  }

  Widget _line(String label, String value, {Color? color, bool bold = false, bool last = false}) => Container(
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: AppColors.divider))),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400))),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color ?? AppColors.text),
          ),
        ]),
      );
}
