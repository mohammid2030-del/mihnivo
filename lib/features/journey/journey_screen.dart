import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/extra_models.dart';
import '../../domain/journey.dart';
import '../../domain/payroll.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import 'cinematic_journey.dart';
import 'report_pdf.dart';

class _Badge {
  final IconData icon;
  final String label;
  final Color color;
  final bool earned;
  const _Badge(this.icon, this.label, this.color, this.earned);
}

class JourneyScreen extends ConsumerStatefulWidget {
  const JourneyScreen({super.key, this.standalone = false});
  final bool standalone;
  @override
  ConsumerState<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends ConsumerState<JourneyScreen> {
  final _shotKey = GlobalKey();
  bool _yearly = true;
  bool _sharing = false;

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File(pth.join((await getTemporaryDirectory()).path, 'mihnivo_journey.png'));
      await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
      await Share.shareXFiles([XFile(file.path)], text: 'رحلتي مع مهنيفو');
    } catch (e) {
      if (mounted) toast(context, 'تعذّرت المشاركة');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = DateTime.now();
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
    final leaves = ref.watch(leavesProvider).valueOrNull;
    if (pattern == null) return const SizedBox.shrink();

    final from = _yearly ? DateTime(now.year) : DateTime(now.year, now.month);
    final to = dateOnly(now).add(const Duration(days: 1));
    final inPeriod = records.where((r) => !r.checkIn.isBefore(from) && r.checkIn.isBefore(to)).toList();

    final total = inPeriod.fold(Duration.zero, (a, r) => a + r.workedUntil(now));
    final workDays = inPeriod.map((r) => dateOnly(r.checkIn)).toSet().length;
    // الأيام تُحسب من بداية الفترة أو من أول استخدام لمهنيفو (أيهما أحدث)
    DateTime? firstUse;
    for (final r in records) {
      if (firstUse == null || r.checkIn.isBefore(firstUse)) firstUse = r.checkIn;
    }
    final countFrom = firstUse == null || dateOnly(firstUse).isBefore(from) ? from : dateOnly(firstUse);
    // أيام الراحة المؤكدة من الجدول فقط (الأيام غير المسجلة لا تُحسب راحة)
    final restDays = journeyStats(
      pattern: pattern,
      records: records,
      periodStart: from,
      periodEnd: to,
      now: now,
      leaves: leaves ?? const LeavesState(),
    ).restDays;
    final ot = overtimeIn(pattern, records, from, to);
    final leaveDays = (leaves?.leaves ?? const [])
        .where((l) => l.days > 0 && !l.start.isBefore(from) && l.start.isBefore(to))
        .fold(0, (a, l) => a + l.days);
    final scheduled = scheduledBetween(pattern, countFrom, to);
    final commitment = scheduled.inMinutes == 0 ? 0 : (total.inMinutes / scheduled.inMinutes * 100).clamp(0, 100).round();

    // الأوسمة
    var onTimeStreak = 0, bestStreak = 0;
    final sorted = [...records]..sort((a, b) => a.checkIn.compareTo(b.checkIn));
    for (final r in sorted) {
      final s = scheduledFor(pattern, r.checkIn);
      if (s == null) continue;
      if (r.checkIn.difference(s.start) <= const Duration(minutes: 5)) {
        onTimeStreak++;
        if (onTimeStreak > bestStreak) bestStreak = onTimeStreak;
      } else {
        onTimeStreak = 0;
      }
    }
    final allHours = records.fold(Duration.zero, (a, r) => a + r.workedUntil(now)).inHours;
    final span = sorted.isEmpty ? 0 : daysBetween(sorted.first.checkIn, now);
    final badges = [
      _Badge(Icons.workspace_premium_outlined, 'سنة كاملة', p.sub, span >= 365),
      _Badge(Icons.timer_outlined, '${bestStreak >= 30 ? 30 : 7} يوم بلا تأخير', p.blueSoft, bestStreak >= 7),
      _Badge(Icons.trending_up, '100 ساعة عمل', AppColors.amber, allHours >= 100),
      _Badge(Icons.flag_outlined, 'أول حضور', AppColors.green, records.isNotEmpty),
    ]..sort((a, b) => (b.earned ? 1 : 0) - (a.earned ? 1 : 0));

    final segments = _yearly ? now.month / 12 : now.day / DateTime(now.year, now.month + 1, 0).day;

    final card = Container(
      color: p.bg,
      child: Stack(children: [
        Positioned(top: -80, right: -100, child: Glow(color: AppColors.blue, size: 420)),
        Positioned(bottom: -120, left: -160, child: Glow(color: AppColors.violet, size: 400)),
        Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          for (var i = 0; i < 5; i++)
            Expanded(
              child: Container(
                height: 3,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: (i + 1) / 5 <= segments + 0.0001 ? p.text : p.text.withAlpha(64),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('رحلتك مع مهنيفو', style: TextStyle(fontSize: 13, color: p.blueSoft)),
              Text(_yearly ? '${now.year}' : arabicMonths[now.month - 1],
                  style: TextStyle(fontSize: 52, height: 1.1, fontWeight: FontWeight.w700, color: p.sub)),
            ]),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _yearly = !_yearly),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
              child: Text(_yearly ? 'سنوي' : 'شهري', style: TextStyle(fontSize: 12, color: p.muted)),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Text(_fmtInt(total.inHours), style: const TextStyle(fontSize: 68, height: 1.05, fontWeight: FontWeight.w700)),
        Text(_yearly ? 'ساعة عمل هذا العام' : 'ساعة عمل هذا الشهر', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        Text(
          total.inHours < 24 ? 'كل ساعة تحسب، استمر' : 'ما يعادل قرابة ${(total.inHours / 24).round()} يومًا متواصلًا من العطاء',
          style: TextStyle(fontSize: 13, color: p.blueSoft),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.2,
          children: [
            _stat(context, 'أيام العمل', '$workDays', 'يوم'),
            _stat(context, 'أيام الراحة', '$restDays', 'يوم'),
            _stat(context, 'عمل إضافي', '${ot.inHours}', 'ساعة'),
            _stat(context, 'إجازات', '$leaveDays', 'يوم'),
          ],
        ),
        const SizedBox(height: 10),
        GlassCard(
          radius: 18,
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            Row(children: [
              const Expanded(child: Text('مستوى الالتزام', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
              Text('$commitment%', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.blueSoft)),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: commitment / 100, minHeight: 8, backgroundColor: p.track, color: AppColors.blue),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          for (final b in badges.take(3))
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
                child: Opacity(
                  opacity: b.earned ? 1 : 0.35,
                  child: Column(children: [
                    Icon(b.icon, size: 28, color: b.color),
                    const SizedBox(height: 6),
                    Text(b.label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: p.sub)),
                  ]),
                ),
              ),
            ),
        ]),
      ]),
        ),
      ]),
    );

    final page = Stack(children: [
      SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: widget.standalone ? 32 : 110),
          children: [
            if (widget.standalone)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SquareButton(icon: Icons.arrow_back, label: 'رجوع', onTap: () => Navigator.of(context).maybePop()),
                ),
              ),
            RepaintBoundary(key: _shotKey, child: card),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: p.text, foregroundColor: p.bg),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CinematicJourney(yearly: _yearly))),
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('شاهد رحلتك'),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _sharing ? null : _share,
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: const Text('مشاركة البطاقة'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => shareMonthlyReport(context, ref, from, _yearly ? DateTime(now.year + 1) : DateTime(now.year, now.month + 1)),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('تقرير PDF'),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    ]);
    return widget.standalone ? Scaffold(body: page) : page;
  }

  static String _fmtInt(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  Widget _stat(BuildContext context, String label, String value, String unit) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(width: 4),
          Text(unit, style: TextStyle(fontSize: 13, color: p.sub)),
        ]),
      ]),
    );
  }
}
