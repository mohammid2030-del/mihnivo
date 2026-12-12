import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../domain/journal.dart';

/// يصدّر السجلات المختارة إلى ملف PDF عربي (من اليمين لليسار) بالخط المضمّن في التطبيق.
Future<File> exportJournalPdf(List<JournalEntry> entries, {String owner = ''}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  final sorted = [...entries]..sort((a, b) => a.day.compareTo(b.day));
  final doc = pw.Document(title: 'يومياتي الوظيفية', author: owner, creator: 'Mihnivo');

  doc.addPage(
    pw.MultiPage(
      theme: theme,
      textDirection: pw.TextDirection.rtl,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.5))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('يومياتي الوظيفية${owner.isEmpty ? '' : ' — $owner'}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
          pw.Text('مهنيفو', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
        ]),
      ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.center,
        child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      ),
      build: (ctx) => [
        pw.Text(
          sorted.isEmpty ? '' : 'من ${dayMonth(sorted.first.day)} ${sorted.first.day.year} إلى ${dayMonth(sorted.last.day)} ${sorted.last.day.year} · ${sorted.length} سجل',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 14),
        for (final e in sorted)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Row(children: [
                pw.Container(width: 6, height: 6, decoration: pw.BoxDecoration(color: PdfColor.fromInt(e.category.color), shape: pw.BoxShape.circle)),
                pw.SizedBox(width: 6),
                pw.Text('${fullDate(e.day)} ${e.day.year} · ${e.category.label}${e.mood > 0 ? ' · تقييم اليوم ${e.mood}/5' : ''}',
                    style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              ]),
              if (e.title.isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(e.title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12.5)),
              ],
              if (e.body.isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(e.body, style: const pw.TextStyle(fontSize: 11, lineSpacing: 3)),
              ],
              if (e.attachments.isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text('مرفقات: ${e.attachments.map((a) => a.name).join('، ')}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
              ],
            ]),
          ),
      ],
    ),
  );

  final f = File(pth.join((await getTemporaryDirectory()).path, 'mihnivo_journal.pdf'));
  await f.writeAsBytes(await doc.save(), flush: true);
  return f;
}
