import 'dart:io';

import 'package:flutter/material.dart' show BuildContext;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../domain/journey.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/country.dart';

/// تقرير الفترة PDF: ملخص الحضور والساعات والإضافي والإجازات والدخل (المسجّل والتقديري)، مع جدول السجلات.
Future<File> buildPeriodReport({
  required String name,
  required DateTime from,
  required DateTime to,
  required JourneyStats st,
  required List<AttendanceRecord> records,
  required WorkPattern pattern,
  required bool hideMoney,
}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  final rows = records.where((r) => !r.checkIn.isBefore(from) && r.checkIn.isBefore(to)).toList()..sort((a, b) => a.checkIn.compareTo(b.checkIn));
  String m(double v) => hideMoney ? '••••' : '${money(v)} ${activeCountry.currency}';
  final singleMonth = to.difference(from).inDays <= 31;
  final title = singleMonth ? 'تقرير ${arabicMonths[from.month - 1]} ${from.year}' : 'تقرير ${from.year}';

  final doc = pw.Document(title: title, author: name, creator: 'Mihnivo');
  doc.addPage(pw.MultiPage(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    textDirection: pw.TextDirection.rtl,
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (_) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('$title${name.isEmpty ? '' : ' — $name'}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
      pw.Text('مهنيفو', style: const pw.TextStyle(color: PdfColors.grey600, fontSize: 10)),
    ]),
    footer: (c) => pw.Align(
      alignment: pw.Alignment.center,
      child: pw.Text('${c.pageNumber} / ${c.pagesCount} · أُنشئ من بياناتك المسجلة في التطبيق', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
    ),
    build: (_) => [
      pw.SizedBox(height: 10),
      pw.Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (k, v) in [
          ('أيام الحضور', '${st.workDays}'),
          ('ساعات العمل', hoursLabel(st.hours)),
          ('العمل الإضافي', hoursLabel(st.overtime)),
          ('أيام الإجازة', '${st.leaveDays}'),
          ('أيام الراحة (من الجدول)', '${st.restDays}'),
          ('أيام مجدولة بلا تسجيل', '${st.unrecordedDays}'),
          if (st.monthsRecorded > 0) ('الدخل المسجّل', m(st.incomeRecorded)),
          if (st.monthsEstimated > 0) ('الدخل التقديري', m(st.incomeEstimated)),
        ])
          pw.Container(
            width: 160,
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300, width: 0.6), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6))),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(k, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              pw.Text(v, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
      ]),
      pw.SizedBox(height: 6),
      pw.Text('الدخل التقديري محسوب من إعداد راتبك للأشهر التي لم تُدخل مستلمها، وليس مبلغًا مؤكدًا.',
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
      pw.SizedBox(height: 14),
      if (rows.isEmpty)
        pw.Text('لا توجد سجلات حضور في هذه الفترة.')
      else
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellAlignment: pw.Alignment.centerRight,
          headers: ['التاريخ', 'المناوبة', 'الحضور', 'الانصراف', 'الاستراحات', 'الصافي'],
          data: [
            for (final r in rows)
              [
                '${weekdayName(r.checkIn)} ${dayMonth(r.checkIn)}',
                shiftForRecord(pattern, r)?.kind.label ?? 'خارج الجدول',
                timeLabel(r.checkIn),
                r.checkOut == null ? 'مفتوح' : timeLabel(r.checkOut!),
                r.breaks == Duration.zero ? '—' : hoursLabel(r.breaks),
                r.checkOut == null ? '—' : hoursLabel(r.workedUntil(r.checkOut!)),
              ],
          ],
        ),
    ],
  ));
  final f = File(pth.join((await getTemporaryDirectory()).path, 'mihnivo_report.pdf'));
  await f.writeAsBytes(await doc.save(), flush: true);
  return f;
}

Future<void> shareMonthlyReport(BuildContext context, WidgetRef ref, DateTime from, DateTime to) async {
  try {
    final pattern = ref.read(profileProvider).valueOrNull?.pattern;
    if (pattern == null) return;
    final records = ref.read(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final salary = ref.read(salaryProvider).valueOrNull;
    final st = journeyStats(
      pattern: pattern,
      records: records,
      periodStart: from,
      periodEnd: to,
      now: DateTime.now(),
      leaves: ref.read(leavesProvider).valueOrNull ?? const LeavesState(),
      salary: salary?.config,
      received: salary?.received ?? const {},
    );
    final f = await buildPeriodReport(
      name: ref.read(profileProvider).valueOrNull?.name ?? '',
      from: from,
      to: to,
      st: st,
      records: records,
      pattern: pattern,
      hideMoney: ref.read(prefsProvider).valueOrNull?.hideHome ?? false,
    );
    await Share.shareXFiles([XFile(f.path, mimeType: 'application/pdf')], text: 'تقريري من مهنيفو');
  } catch (_) {
    if (context.mounted) toast(context, 'تعذّر إنشاء التقرير');
  }
}
