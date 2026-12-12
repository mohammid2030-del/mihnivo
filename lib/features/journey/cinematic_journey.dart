import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../data/extra_models.dart';
import '../../domain/journey.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../share/share_cards.dart';
import 'report_pdf.dart';
import '../../core/country.dart';

/// رحلتك السينمائية: مشاهد متتابعة بعدادات متحركة. المس للتقدم، واسحب للرجوع.
class CinematicJourney extends ConsumerStatefulWidget {
  const CinematicJourney({super.key, this.yearly = false});
  final bool yearly;
  @override
  ConsumerState<CinematicJourney> createState() => _CinematicJourneyState();
}

class _CinematicJourneyState extends ConsumerState<CinematicJourney> {
  final _page = PageController();
  int _i = 0;
  Timer? _auto;
  bool _paused = false;

  static const sceneDuration = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _auto?.cancel();
    if (_paused) return;
    _auto = Timer(sceneDuration, _next);
  }

  void _next() {
    if (!mounted) return;
    final n = _scenesCount;
    if (_i < n - 1) {
      _page.nextPage(duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
    }
  }

  int _scenesCount = 1;

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final salary = ref.watch(salaryProvider).valueOrNull;
    final hide = ref.watch(prefsProvider).valueOrNull?.hideHome ?? false;
    final reduce = MediaQuery.of(context).disableAnimations;
    if (pattern == null) return const Scaffold(body: Center(child: Text('أكمل إعداد جدولك أولًا.')));

    final from = widget.yearly ? DateTime(now.year) : DateTime(now.year, now.month);
    final to = widget.yearly ? DateTime(now.year + 1) : DateTime(now.year, now.month + 1);
    final st = journeyStats(
      pattern: pattern,
      records: ref.watch(attendanceProvider).valueOrNull ?? const [],
      periodStart: from,
      periodEnd: to,
      now: now,
      leaves: ref.watch(leavesProvider).valueOrNull ?? const LeavesState(),
      salary: salary?.config,
      received: salary?.received ?? const {},
      goals: ref.watch(goalsProvider).valueOrNull?.goals ?? const [],
      journal: ref.watch(journalProvider).valueOrNull ?? const [],
    );
    final period = widget.yearly ? '${now.year}' : '${arabicMonths[now.month - 1]} ${now.year}';

    final scenes = <Widget>[
      _Scene(
        colors: const [Color(0xFF0B1A3A), Color(0xFF2F6BFF)],
        reduce: reduce,
        children: [
          const _Small('رحلتك مع مهنيفو'),
          _Huge(period),
          const SizedBox(height: 18),
          _Small(st.hasData ? 'لنستعرض ما سجّلته معًا' : 'لا توجد بيانات مسجلة في هذه الفترة بعد'),
        ],
      ),
      if (st.hasData) ...[
        _Scene(
          colors: const [Color(0xFF0A2540), Color(0xFF1E88E5)],
          reduce: reduce,
          children: [
            const _Small('عملت'),
            _Counter(st.hours.inHours.toDouble(), reduce: reduce, suffix: ' ساعة'),
            const SizedBox(height: 10),
            _Row([('أيام حضور', st.workDays), ('مناوبات ليلية', st.nights)], reduce),
            if (st.longestShiftDay != null) ...[
              const SizedBox(height: 18),
              _Small('أطول يوم: ${hoursLabel(st.longestShift)} في ${dayMonth(st.longestShiftDay!)}'),
            ],
          ],
        ),
        if (st.incomeRecorded > 0 || st.incomeEstimated > 0)
          _Scene(
            colors: const [Color(0xFF07261F), Color(0xFF14A06F)],
            reduce: reduce,
            children: [
              const _Small('دخلك خلال الفترة'),
              if (hide) const _Huge('••••') else _Counter(st.incomeRecorded + st.incomeEstimated, reduce: reduce, suffix: ' ${activeCountry.currency}', money: true),
              const SizedBox(height: 14),
              if (st.monthsRecorded > 0) _Small('مسجّل فعليًا: ${hide ? '••••' : money(st.incomeRecorded)} (${st.monthsRecorded} شهر)'),
              if (st.monthsEstimated > 0) _Small('تقديري: ${hide ? '••••' : money(st.incomeEstimated)} (${st.monthsEstimated} شهر لم تُدخل مستلمه)'),
            ],
          ),
        if (st.overtime > Duration.zero)
          _Scene(
            colors: const [Color(0xFF2B1605), Color(0xFFE38A12)],
            reduce: reduce,
            children: [
              const _Small('ساعات إضافية'),
              _Counter(st.overtime.inMinutes / 60, reduce: reduce, decimals: 1, suffix: ' ساعة'),
              const SizedBox(height: 14),
              const _Small('جهد إضافي يستحق التقدير — وراحة تستحقها أيضًا'),
            ],
          ),
        _Scene(
          colors: const [Color(0xFF1B0E3A), Color(0xFF7A4DFF)],
          reduce: reduce,
          children: [
            const _Small('وقتك لنفسك'),
            _Row([('أيام راحة', st.restDays), ('أيام إجازة', st.leaveDays)], reduce),
            const SizedBox(height: 18),
            if (st.unrecordedDays > 0) _Small('${st.unrecordedDays} يوم عمل مجدول بلا تسجيل — لم نحسبها راحة ولا عملًا'),
            if (st.bestOnTimeStreak >= 3) _Small('أفضل سلسلة حضور في الموعد: ${st.bestOnTimeStreak} أيام'),
          ],
        ),
        if (st.goalsAchieved.isNotEmpty || st.achievements.isNotEmpty)
          _Scene(
            colors: const [Color(0xFF2A0B18), Color(0xFFE0457B)],
            reduce: reduce,
            children: [
              const _Small('إنجازاتك'),
              for (final g in st.goalsAchieved.take(3)) _Line('🏆 ${g.title}'),
              for (final e in st.achievements.take(4 - st.goalsAchieved.take(3).length)) _Line('⭐ ${e.title.isEmpty ? e.body : e.title}'),
              if (st.promotions.isNotEmpty) ...[const SizedBox(height: 12), _Small('ومنها ترقية! مبروك')],
            ],
          ),
      ],
      _Scene(
        colors: const [Color(0xFF0B1A3A), Color(0xFF2F6BFF)],
        reduce: reduce,
        children: [
          const _Small('شكرًا لأنك تصنع يومك'),
          const _Huge('مهنيفو'),
          const SizedBox(height: 26),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0B1A3A)),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => ShareStudioScreen(initial: widget.yearly ? CardKind.yearly : CardKind.monthly))),
              icon: const Icon(Icons.ios_share),
              label: const Text('شارك بطاقة'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
              onPressed: () => shareMonthlyReport(context, ref, from, to),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('تقرير PDF'),
            ),
          ]),
        ],
      ),
    ];
    _scenesCount = scenes.length;

    return Scaffold(
      backgroundColor: const Color(0xFF0B1A3A),
      body: Stack(children: [
        PageView(
          controller: _page,
          onPageChanged: (i) {
            setState(() => _i = i);
            _schedule();
          },
          children: scenes,
        ),
        // النقر: النصف الأيسر للأمام (اتجاه القراءة العربي)، والأيمن للخلف
        Positioned.fill(
          child: Row(textDirection: TextDirection.ltr, children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => _page.nextPage(duration: const Duration(milliseconds: 500), curve: Curves.easeInOutCubic),
                onLongPressStart: (_) => setState(() {
                  _paused = true;
                  _auto?.cancel();
                }),
                onLongPressEnd: (_) => setState(() {
                  _paused = false;
                  _schedule();
                }),
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => _page.previousPage(duration: const Duration(milliseconds: 500), curve: Curves.easeInOutCubic),
              ),
            ),
          ]),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(children: [
              Row(children: [
                for (var k = 0; k < scenes.length; k++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(color: k <= _i ? Colors.white : Colors.white30, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
              ]),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  tooltip: 'إغلاق',
                  color: Colors.white,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Scene extends StatelessWidget {
  const _Scene({required this.colors, required this.children, required this.reduce});
  final List<Color> colors;
  final List<Widget> children;
  final bool reduce;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: colors)),
        child: Stack(children: [
          Positioned(top: -80, left: -60, child: _Orb(color: colors[1], reduce: reduce)),
          Positioned(bottom: -100, right: -80, child: _Orb(color: Colors.white, reduce: reduce, size: 260)),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: reduce ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 30 * (1 - v)), child: child)),
                child: Column(mainAxisSize: MainAxisSize.min, children: children),
              ),
            ),
          ),
        ]),
      );
}

class _Orb extends StatelessWidget {
  const _Orb({required this.color, required this.reduce, this.size = 340});
  final Color color;
  final bool reduce;
  final double size;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: reduce ? 1 : 0.6, end: 1),
        duration: const Duration(seconds: 3),
        curve: Curves.easeInOut,
        builder: (_, v, __) => Transform.scale(
          scale: v,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [color.withAlpha(90), color.withAlpha(0)])),
          ),
        ),
      );
}

class _Small extends StatelessWidget {
  const _Small(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.6)),
      );
}

class _Huge extends StatelessWidget {
  const _Huge(this.t);
  final String t;
  @override
  Widget build(BuildContext context) =>
      Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 54, fontWeight: FontWeight.w700, height: 1.2));
}

class _Line extends StatelessWidget {
  const _Line(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(t, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600)),
      );
}

class _Counter extends StatelessWidget {
  const _Counter(this.value, {required this.reduce, this.suffix = '', this.decimals = 0, this.money = false});
  final double value;
  final bool reduce;
  final String suffix;
  final int decimals;
  final bool money;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: reduce ? value : 0, end: value),
        duration: const Duration(milliseconds: 1600),
        curve: Curves.easeOutExpo,
        builder: (_, v, __) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${money ? moneyFmt(v) : v.toStringAsFixed(decimals)}$suffix',
            style: const TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w700),
          ),
        ),
      );
}

String moneyFmt(double v) => money(v).split('.').first;

class _Row extends StatelessWidget {
  const _Row(this.items, this.reduce);
  final List<(String, int)> items;
  final bool reduce;
  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final (label, v) in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: reduce ? v.toDouble() : 0, end: v.toDouble()),
                duration: const Duration(milliseconds: 1400),
                curve: Curves.easeOutCubic,
                builder: (_, x, __) => Text('${x.round()}', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w700)),
              ),
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14)),
            ]),
          ),
      ]);
}
