import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../registry.dart';
import 'salary_setup_screen.dart';
import '../../core/country.dart';

String monthKey(DateTime d) => '${d.year}-${two(d.month)}';

/// صافي شهر معيّن: المستلم إن سُجّل، والمتوقع للشهر الحالي، ولا شيء للأشهر بدون بيانات.
double? netForMonth(SalaryState s, WorkPattern p, List<AttendanceRecord> recs, DateTime month, DateTime now) {
  final rec = s.received[monthKey(month)];
  if (rec != null) return rec;
  if (month.year != now.year || month.month != now.month) return null;
  return payslipFor(s.config!, p, recs, DateTime(month.year, month.month), DateTime(month.year, month.month + 1)).net;
}

Future<void> askReceived(BuildContext context, WidgetRef ref, DateTime month) async {
  final key = monthKey(month);
  final cur = ref.read(salaryProvider).valueOrNull?.received[key];
  final c = TextEditingController(text: cur == null ? '' : cur.toStringAsFixed(2));
  final v = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('المستلم فعليًا · ${arabicMonths[month.month - 1]}'),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        decoration: InputDecoration(suffixText: activeCountry.currency, hintText: 'المبلغ في مسير الراتب'),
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

class SalaryScreen extends ConsumerStatefulWidget {
  const SalaryScreen({super.key, this.standalone = false});
  final bool standalone;
  @override
  ConsumerState<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends ConsumerState<SalaryScreen> {
  bool? _hiddenOverride;
  bool get _hidden => _hiddenOverride ?? (ref.read(prefsProvider).valueOrNull?.hideHome ?? false);
  String _m(double v) => _hidden ? '••••' : money(v);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final salary = ref.watch(salaryProvider).valueOrNull;
    final config = salary?.config;
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];

    if (config == null || pattern == null) {
      final empty = SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 110),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.account_balance_wallet_outlined, size: 56, color: p.blueSoft),
            const SizedBox(height: 16),
            const Text('احسب راتبك بدقة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'أدخل راتبك وبدلاتك مرة وحدة، ومهنيفو يحسب العمل الإضافي والتأمينات والصافي كل شهر من حضورك الفعلي.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.7, color: p.sub),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SalarySetupScreen())),
              child: const Text('إدخال بيانات الراتب'),
            ),
          ]),
        ),
      );
      return widget.standalone ? Scaffold(appBar: AppBar(), body: empty) : empty;
    }

    final payday = nextPayday(now, config.payday);
    final daysLeft = daysBetween(now, payday);
    final slip = payslipFor(config, pattern, records, DateTime(now.year, now.month), DateTime(now.year, now.month + 1));
    final ot = slip.overtime;

    // مقارنة بالشهر الماضي
    final lastMonth = DateTime(now.year, now.month - 1);
    final lastRec = salary!.received[monthKey(lastMonth)];
    final lastExpected = payslipFor(config, pattern, records, lastMonth, DateTime(now.year, now.month)).net;
    final lastDiff = lastRec == null ? null : lastRec - lastExpected;

    // آخر 6 أشهر
    final months = [for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)];
    final values = [for (final m in months) netForMonth(salary, pattern, records, m, now)];
    final known = values.whereType<double>().toList();
    final maxV = known.fold<double>(1, (a, b) => b > a ? b : a);
    final minV = known.fold<double>(maxV, (a, b) => b < a ? b : a);
    final firstKnown = values.indexWhere((v) => v != null);
    final growth = known.length < 2 || known.first == 0 ? null : (known.last - known.first) / known.first * 100;

    final (chipText, chipColor) = lastDiff == null
        ? ('سجّل مسير ${arabicMonths[lastMonth.month - 1]}', p.sub)
        : lastDiff.abs() < 1
            ? ('مطابق لمسير ${arabicMonths[lastMonth.month - 1]}', AppColors.green)
            : lastDiff > 0
                ? ('أكثر بـ ${_m(lastDiff)} في ${arabicMonths[lastMonth.month - 1]}', AppColors.green)
                : ('ناقص ${_m(-lastDiff)} في ${arabicMonths[lastMonth.month - 1]}', AppColors.amber);

    final page = GlowBackground(
      color: const Color(0xFFC9CED6),
      top: 40,
      left: -140,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, widget.standalone ? 32 : 110),
          children: [
            Row(children: [
              if (widget.standalone) ...[
                SquareButton(icon: Icons.arrow_back, label: 'رجوع', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 12),
              ],
              Expanded(child: Text(widget.standalone ? 'الراتب' : 'مالي', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
              SquareButton(
                icon: _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                label: _hidden ? 'إظهار المبالغ' : 'إخفاء المبالغ',
                onTap: () => setState(() => _hiddenOverride = !_hidden),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [AppColors.blue.withAlpha(p.dark ? 56 : 40), p.card],
                ),
                border: Border.all(color: p.blueSoft.withAlpha(77)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('صافي الراتب المتوقع · ${arabicMonths[now.month - 1]}', style: TextStyle(fontSize: 13, color: p.sub)),
                const SizedBox(height: 6),
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(_m(slip.net), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                  const SizedBox(width: 8),
                  Text('${activeCountry.currency}', style: TextStyle(fontSize: 15, color: p.sub)),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Text(daysLeft == 0 ? 'ينزل اليوم' : 'ينزل ${dayMonth(payday)} · بعد $daysLeft يوم',
                        style: TextStyle(fontSize: 12, color: p.sub)),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => askReceived(context, ref, lastMonth),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: chipColor.withAlpha(30), borderRadius: BorderRadius.circular(8)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(lastDiff != null && lastDiff >= -1 ? Icons.check : Icons.edit_note, size: 13, color: chipColor),
                        const SizedBox(width: 4),
                        Text(chipText, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: chipColor)),
                      ]),
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            GlassCard(
              radius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(children: [
                _line(context, 'الراتب الأساسي', _m(config.basic)),
                if (config.housing > 0) _line(context, 'بدل السكن', _m(config.housing)),
                if (config.transport > 0) _line(context, 'بدل النقل', _m(config.transport)),
                if (config.otherAllowances > 0) _line(context, 'بدلات أخرى', _m(config.otherAllowances)),
                _line(context, 'عمل إضافي (${hoursLabel(ot)} ساعة)', '+${_m(slip.overtimePay)}', color: p.greenSoft),
                if (slip.gosi > 0) _line(context, config.rules.pensionName, '−${_m(slip.gosi)}', color: p.red),
                if (slip.otherDeductions > 0) _line(context, 'خصومات أخرى', '−${_m(slip.otherDeductions)}', color: p.red),
                _line(context, 'الصافي', _m(slip.net), bold: true, last: true),
              ]),
            ),
            const SizedBox(height: 12),
            GlassCard(
              radius: 20,
              child: Column(children: [
                Row(children: [
                  const Expanded(child: Text('آخر 6 أشهر', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                  Text(
                    growth == null
                        ? 'سجّل مسيراتك لتظهر المقارنة'
                        : '${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}% منذ ${arabicMonths[months[firstKnown].month - 1]}',
                    style: TextStyle(fontSize: 12, color: growth == null ? p.muted : (growth >= 0 ? p.greenSoft : p.red)),
                  ),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  height: 96,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < 6; i++)
                      Expanded(
                        child: Tooltip(
                          message: '${arabicMonths[months[i].month - 1]}: ${values[i] == null ? 'لا بيانات' : _m(values[i]!)}',
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            Container(
                              width: 30,
                              height: values[i] == null ? 6 : (maxV == minV ? 50 : 20 + (values[i]! - minV) / (maxV - minV) * 50),
                              decoration: BoxDecoration(
                                color: values[i] == null ? p.track : (i == 5 ? AppColors.blue : p.barIdle),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(arabicMonths[months[i].month - 1].substring(0, 3), style: TextStyle(fontSize: 11, color: p.muted)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            if (!widget.standalone) ...[
              FeatureGrid(items: [for (final id in const ['workcost', 'lab', 'planner', 'markets']) featureById(id)]),
              const SizedBox(height: 12),
            ],
            CardList(children: [
              ListRow(
                icon: Icons.receipt_long_outlined,
                label: 'تسجيل المستلم لهذا الشهر',
                value: salary.received[monthKey(now)] == null ? null : _m(salary.received[monthKey(now)]!),
                onTap: () => askReceived(context, ref, now),
              ),
              ListRow(
                icon: Icons.edit_outlined,
                label: 'تعديل الراتب والبدلات',
                last: true,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SalarySetupScreen())),
              ),
            ]),
            const SizedBox(height: 10),
            Text(
              'العمل الإضافي ${config.rules.overtimeNote} أجر ساعتك الإضافية ${_m(config.overtimeHourly)} ${activeCountry.currency}'
              '${config.offDayHourly != config.overtimeHourly ? '، وفي يوم الراحة ${_m(config.offDayHourly)} ${activeCountry.currency}' : ''}. الأرقام تقديرية.',
              style: TextStyle(fontSize: 11, height: 1.6, color: p.muted),
            ),
          ],
        ),
      ),
    );
    return widget.standalone ? Scaffold(body: page) : page;
  }

  Widget _line(BuildContext context, String label, String value, {Color? color, bool bold = false, bool last = false}) {
    final p = context.pal;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.divider))),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400, color: bold ? p.text : p.sub))),
        Text(value,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color ?? p.text)),
      ]),
    );
  }
}
