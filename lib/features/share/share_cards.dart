import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../domain/goals.dart';
import '../../domain/journey.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../services/video_export.dart';
import '../../widgets/share_image.dart';
import '../../core/country.dart';
import '../../domain/deposits.dart';

enum CardKind {
  shiftDone('انتهى دوامي', Icons.task_alt),
  leaveStart('بدأت إجازتي', Icons.beach_access),
  payday('باقي على الراتب', Icons.account_balance_wallet_outlined),
  deposits('مواعيد الإيداعات', Icons.event_available_outlined),
  anniversary('الذكرى السنوية للعمل', Icons.cake_outlined),
  promotion('حصلت على ترقية', Icons.trending_up),
  monthly('إنجازاتي الشهرية', Icons.calendar_month),
  yearly('إنجازاتي السنوية', Icons.auto_awesome),
  goal('حققت هدفي', Icons.flag),
  course('أكملت دورة تدريبية', Icons.school_outlined),
  saving('حققت هدفي الادخاري', Icons.savings_outlined),
  journey('رحلتي الوظيفية', Icons.route_outlined);

  final String label;
  final IconData icon;
  const CardKind(this.label, this.icon);
}

enum CardSize {
  story('9:16', 9 / 16, 'القصص والسناب'),
  square('1:1', 1, 'منشور مربع'),
  portrait('4:5', 4 / 5, 'منشور عمودي'),
  wide('16:9', 16 / 9, 'أفقي');

  final String label;
  final double ratio;
  final String hint;
  const CardSize(this.label, this.ratio, this.hint);
}

enum CardStyle { aurora, minimal, prism }

const cardPalettes = <List<Color>>[
  [Color(0xFF0B1A3A), Color(0xFF2F6BFF), Color(0xFF7EB2FF)],
  [Color(0xFF1B0E3A), Color(0xFF7A4DFF), Color(0xFFE08BFF)],
  [Color(0xFF07261F), Color(0xFF14A06F), Color(0xFF7BE3B8)],
  [Color(0xFF2B1605), Color(0xFFE38A12), Color(0xFFFFD27A)],
  [Color(0xFF2A0B18), Color(0xFFE0457B), Color(0xFFFFA3C1)],
];

class CardStat {
  final String label, value;
  final bool sensitive;
  const CardStat(this.label, this.value, {this.sensitive = false});
}

class CardContent {
  final String eyebrow, title, big, unit;
  final List<CardStat> stats;
  final bool available;
  final String? emptyReason;
  const CardContent(this.eyebrow, this.title, this.big, this.unit, this.stats, {this.available = true, this.emptyReason});
  const CardContent.empty(String reason)
      : eyebrow = '',
        title = '',
        big = '',
        unit = '',
        stats = const [],
        available = false,
        emptyReason = reason;
}

/// يبني محتوى البطاقة من بياناتك الحقيقية فقط. إن لم تتوفر البيانات تُعرض البطاقة كغير متاحة مع السبب.
CardContent buildCard(CardKind k, WidgetRef ref, DateTime now) {
  final pattern = ref.read(profileProvider).valueOrNull?.pattern;
  final records = ref.read(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
  final salaryState = ref.read(salaryProvider).valueOrNull;
  final salary = salaryState?.config;
  final leaves = ref.read(leavesProvider).valueOrNull ?? const LeavesState();
  final goals = ref.read(goalsProvider).valueOrNull?.goals ?? const <Goal>[];
  final journal = ref.read(journalProvider).valueOrNull ?? const [];

  JourneyStats stats(DateTime a, DateTime b) => journeyStats(
        pattern: pattern!,
        records: records,
        periodStart: a,
        periodEnd: b,
        now: now,
        leaves: leaves,
        salary: salary,
        received: salaryState?.received ?? const {},
        goals: goals,
        journal: journal,
      );

  Goal? lastGoal(bool Function(Goal) f) {
    final l = goals.where((g) => g.achieved && f(g)).toList()..sort((a, b) => b.achievedAt!.compareTo(a.achievedAt!));
    return l.isEmpty ? null : l.first;
  }

  switch (k) {
    case CardKind.shiftDone:
      final done = records.where((r) => r.checkOut != null).toList()..sort((a, b) => b.checkOut!.compareTo(a.checkOut!));
      if (done.isEmpty) return const CardContent.empty('سجّل حضورًا وانصرافًا أولًا.');
      final r = done.first;
      final w = r.workedUntil(r.checkOut!);
      final s = pattern == null ? null : shiftForRecord(pattern, r, now: now);
      return CardContent(fullDate(r.checkIn), 'انتهى دوامي', hoursLabel(w).replaceAll(' ساعة', ''), 'ساعة عمل', [
        if (s != null) CardStat('المناوبة', s.kind.label),
        CardStat('من – إلى', '${timeLabel(r.checkIn)} – ${timeLabel(r.checkOut!)}'),
        if (salary != null) CardStat('دخل المناوبة', '${money(w.inSeconds / 3600 * salary.hourlyActual)} ${activeCountry.currency}', sensitive: true),
      ]);
    case CardKind.leaveStart:
      final ls = leaves.leaves.where((l) => l.days > 0 && !l.end.isBefore(dateOnly(now))).toList()..sort((a, b) => a.start.compareTo(b.start));
      if (ls.isEmpty) return const CardContent.empty('لا توجد إجازة حالية أو قادمة مسجلة.');
      final l = ls.first;
      return CardContent('من ${dayMonth(l.start)} إلى ${dayMonth(l.end)}', 'بدأت إجازتي', '${l.days}', l.days <= 10 && l.days > 2 ? 'أيام' : 'يوم', [
        CardStat('النوع', 'إجازة ${l.type.label}'),
        CardStat('العودة', fullDate(l.end.add(const Duration(days: 1)))),
      ]);
    case CardKind.payday:
      if (salary == null) return const CardContent.empty('أدخل بيانات راتبك أولًا.');
      final pd = nextPayday(now, salary.payday);
      final d = daysBetween(dateOnly(now), pd);
      return CardContent('يوم الراتب ${fullDate(pd)}', d == 0 ? 'اليوم يوم الراتب' : 'باقي على الراتب', '$d', d <= 10 && d > 2 ? 'أيام' : 'يوم', [
        CardStat('الصافي المتوقع',
            '${money(pattern == null ? payslip(salary, Duration.zero).net : payslipFor(salary, pattern, records, DateTime(now.year, now.month), DateTime(now.year, now.month + 1)).net)} ${activeCountry.currency}',
            sensitive: true),
      ]);
    case CardKind.deposits:
      final dp = ref.read(depositsProvider).valueOrNull ?? const DepositsPrefs();
      final today = dateOnly(now);
      final items = <(String, DateTime)>[
        if (salary != null) ('الراتب', nextPayday(now, salary.payday)),
        for (final p in dp.active(activeCountry.code))
          if (nextDeposit(p, now, country: activeCountry.code) case final d?) (p.name, d),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      if (items.isEmpty) return const CardContent.empty('أدخل راتبك أو فعّل برامجك من «مواعيد الإيداعات».');
      String left(DateTime d) {
        final k = daysBetween(today, d);
        return k == 0 ? 'اليوم' : (k == 1 ? 'غدًا' : 'بعد $k ${k <= 10 && k > 2 ? 'أيام' : 'يوم'}');
      }
      final first = items.first;
      final d0 = daysBetween(today, first.$2);
      return CardContent('أقرب إيداع ${fullDate(first.$2)}', d0 == 0 ? 'اليوم: ${first.$1}' : 'باقي على ${first.$1}', '$d0',
          d0 <= 10 && d0 > 2 ? 'أيام' : 'يوم', [
        for (final (name, d) in items) CardStat(name, '${left(d)} · ${dayMonth(d)}'),
      ]);
    case CardKind.anniversary:
      if (records.isEmpty) return const CardContent.empty('لا يوجد سجل حضور بعد.');
      final first = records.map((r) => r.checkIn).reduce((a, b) => a.isBefore(b) ? a : b);
      final days = daysBetween(first, now);
      final years = days ~/ 365;
      final total = records.fold(Duration.zero, (a, r) => a + r.workedUntil(r.checkOut ?? now));
      return CardContent('منذ ${dayMonth(first)} ${first.year}', years >= 1 ? 'ذكرى سنوية مع مهنيفو' : 'رحلتي مع مهنيفو',
          years >= 1 ? '$years' : '$days', years >= 1 ? (years <= 10 && years > 2 ? 'سنوات' : 'سنة') : 'يوم', [
        CardStat('ساعات مسجلة', '${total.inHours}'),
        CardStat('أيام حضور', '${records.map((r) => dateOnly(r.checkIn)).toSet().length}'),
      ]);
    case CardKind.promotion:
      final g = lastGoal((g) => g.type == GoalType.promotion);
      if (g == null) return const CardContent.empty('علّم هدف «ترقية» كمحقق في أهدافي.');
      return CardContent(fullDate(g.achievedAt!), 'حصلت على ترقية', '🎉', '', [CardStat('', g.title)]);
    case CardKind.goal:
    case CardKind.course:
    case CardKind.saving:
      final type = k == CardKind.course ? GoalType.course : (k == CardKind.saving ? GoalType.saving : null);
      final g = lastGoal((g) => type == null || g.type == type);
      if (g == null) return CardContent.empty('لا يوجد هدف محقق${type == null ? '' : ' من نوع «${type.label}»'} بعد.');
      return CardContent(fullDate(g.achievedAt!), k.label, '✓', '', [
        CardStat('', g.title),
        if (g.milestones.isNotEmpty) CardStat('المراحل', '${g.milestones.length}'),
        if (g.type == GoalType.saving && g.targetValue != null) CardStat('المبلغ', '${money(g.targetValue!)} ${activeCountry.currency}', sensitive: true),
      ]);
    case CardKind.monthly:
    case CardKind.yearly:
    case CardKind.journey:
      if (pattern == null) return const CardContent.empty('أكمل إعداد جدولك أولًا.');
      final yearly = k != CardKind.monthly;
      final st = stats(yearly ? DateTime(now.year) : DateTime(now.year, now.month), yearly ? DateTime(now.year + 1) : DateTime(now.year, now.month + 1));
      if (!st.hasData) return const CardContent.empty('لا توجد بيانات مسجلة في هذه الفترة.');
      return CardContent(yearly ? '${now.year}' : '${arabicMonths[now.month - 1]} ${now.year}', k.label, '${st.hours.inHours}', 'ساعة عمل', [
        CardStat('أيام حضور', '${st.workDays}'),
        if (st.overtime > Duration.zero) CardStat('إضافي', '${st.overtime.inHours} س'),
        if (st.leaveDays > 0) CardStat('إجازة', '${st.leaveDays} يوم'),
        if (st.goalsAchieved.isNotEmpty) CardStat('أهداف محققة', '${st.goalsAchieved.length}'),
        if (st.achievements.isNotEmpty) CardStat('إنجازات', '${st.achievements.length}'),
        if (st.incomeRecorded > 0) CardStat('دخل مسجّل', '${money(st.incomeRecorded)} ${activeCountry.currency}', sensitive: true),
      ]);
  }
}

/// رسم البطاقة بمقاس منطقي ثابت (العرض 360) ليُصدّر بدقة 3× (1080 بكسل).
class ShareCardView extends StatelessWidget {
  const ShareCardView({
    super.key,
    required this.c,
    required this.size,
    required this.style,
    required this.palette,
    required this.hideSensitive,
    this.title,
    this.t = 1,
  });

  /// تقدّم الحركة من 0 إلى 1 (1 = البطاقة الثابتة). حتمي حتى نصدّر الإطارات بدقة.
  final double t;
  final CardContent c;
  final CardSize size;
  final CardStyle style;
  final List<Color> palette;
  final bool hideSensitive;
  final String? title;

  @override
  Widget build(BuildContext context) {
    const w = 360.0;
    final h = w / size.ratio;
    final wide = size == CardSize.wide;
    final stats = [for (final s in c.stats) if (!(hideSensitive && s.sensitive)) s];
    final dark = style != CardStyle.minimal;
    final fg = dark ? Colors.white : palette[0];
    final sub = dark ? Colors.white.withAlpha(185) : palette[0].withAlpha(170);
    final scale = wide ? 0.72 : (size == CardSize.story ? 1.08 : 1.0);

    // مراحل الحركة: الترويسة، ثم العنوان، ثم الرقم يعدّ، ثم الإحصائيات واحدة تلو الأخرى
    double seg(double a, double b) => Curves.easeOutCubic.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
    Widget enter(double a, double b, Widget child, {double dy = 18}) {
      final v = seg(a, b);
      if (v >= 1) return child;
      return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, dy * (1 - v)), child: child));
    }

    final bigNum = int.tryParse(c.big);
    final bigText = bigNum == null || t >= 1 ? c.big : '${(bigNum * seg(0.25, 0.75)).round()}';

    final content = Padding(
      padding: EdgeInsets.all(wide ? 22 : 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        enter(0, 0.2, Row(children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(colors: [palette[1], palette[2]]),
            ),
            child: const Center(child: Text('م', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
          ),
          const SizedBox(width: 8),
          Text('مهنيفو', style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
          const Spacer(),
          Text(c.eyebrow, style: TextStyle(color: sub, fontSize: 11)),
        ]), dy: -10),
        const Spacer(),
        enter(0.1, 0.35, Text(title ?? c.title, style: TextStyle(color: sub, fontSize: 17 * scale, fontWeight: FontWeight.w600))),
        SizedBox(height: 4 * scale),
        enter(0.2, 0.45, Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(bigText, style: TextStyle(color: fg, fontSize: 88 * scale, height: 1.05, fontWeight: FontWeight.w700)),
            ),
          ),
          if (c.unit.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(c.unit, style: TextStyle(color: sub, fontSize: 20 * scale, fontWeight: FontWeight.w600)),
          ],
        ]), dy: 26),
        SizedBox(height: 18 * scale),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, s) in stats.take(wide ? 3 : 5).indexed)
            enter(0.55 + i * 0.07, 0.75 + i * 0.07, Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: dark ? Colors.white.withAlpha(26) : palette[1].withAlpha(28),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: dark ? Colors.white.withAlpha(40) : palette[1].withAlpha(60)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (s.label.isNotEmpty) Text(s.label, style: TextStyle(color: sub, fontSize: 10.5)),
                Text(s.value, style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w700)),
              ]),
            )),
        ]),
        if (!wide) const Spacer(),
        if (wide) const SizedBox(height: 10),
        enter(0.8, 1, Text('عملك. حياتك. مستقبلك.', style: TextStyle(color: sub, fontSize: 11, letterSpacing: 0.5)), dy: 6),
      ]),
    );

    return SizedBox(
      width: w,
      height: h,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _CardBackground(style, palette, t))),
          Positioned.fill(child: content),
        ]),
      ),
    );
  }
}

class _CardBackground extends CustomPainter {
  _CardBackground(this.style, this.p, this.t);
  final CardStyle style;
  final List<Color> p;
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    switch (style) {
      case CardStyle.minimal:
        canvas.drawRect(r, Paint()..color = Color.lerp(Colors.white, p[2], 0.12)!);
        canvas.drawCircle(Offset(s.width * 0.05, s.height * 0.95), s.width * 0.5, Paint()..color = p[2].withAlpha(50));
      case CardStyle.aurora:
        canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [p[0], Color.lerp(p[0], p[1], 0.35)!]).createShader(r));
        final m = 1 - t; // الأضواء تنزلق لمكانها مع الحركة
        for (final (dx0, dy0, rad, c) in [(0.85, 0.15, 0.7, p[1]), (0.1, 0.85, 0.6, p[2]), (0.5, 0.55, 0.35, p[1])]) {
          final dx = dx0 + 0.18 * m * (dx0 > 0.5 ? 1 : -1), dy = dy0 + 0.1 * m;
          canvas.drawCircle(
            Offset(s.width * dx, s.height * dy),
            s.width * rad,
            Paint()
              ..shader = RadialGradient(colors: [c.withAlpha(140), c.withAlpha(0)])
                  .createShader(Rect.fromCircle(center: Offset(s.width * dx, s.height * dy), radius: s.width * rad)),
          );
        }
      case CardStyle.prism:
        canvas.drawRect(r, Paint()..color = p[0]);
        // أشكال ثلاثية الأبعاد خفيفة: مكعبات معزولة بظل وإضاءة
        final rnd = math.Random(3);
        for (var i = 0; i < 6; i++) {
          // في الثلث العلوي فقط وبعيدًا عن الشعار، حتى لا تغطي النص
          // في الجهة اليسرى أسفل الترويسة (النص عربي ومحاذى لليمين)
          final band = math.min(s.height * 0.22, s.width * 0.32);
          final cx = s.width * (0.1 + rnd.nextDouble() * 0.28), cy = s.width * 0.2 + band * rnd.nextDouble();
          final a = s.width * (0.04 + rnd.nextDouble() * 0.045);
          final rise = Curves.easeOutBack.transform(((t - i * 0.06) / 0.5).clamp(0.0, 1.0));
          _cube(canvas, Offset(cx, cy + (1 - rise) * s.width * 0.25), a * (0.6 + 0.4 * rise), p, (0.25 + rnd.nextDouble() * 0.5) * rise);
        }
        canvas.drawRect(
          r,
          Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p[0].withAlpha(0), p[0].withAlpha(235)], stops: const [0.35, 0.75]).createShader(r),
        );
    }
  }

  void _cube(Canvas c, Offset o, double a, List<Color> p, double alpha) {
    final top = Path()
      ..moveTo(o.dx, o.dy - a)
      ..lineTo(o.dx + a * 0.87, o.dy - a / 2)
      ..lineTo(o.dx, o.dy)
      ..lineTo(o.dx - a * 0.87, o.dy - a / 2)
      ..close();
    final left = Path()
      ..moveTo(o.dx - a * 0.87, o.dy - a / 2)
      ..lineTo(o.dx, o.dy)
      ..lineTo(o.dx, o.dy + a)
      ..lineTo(o.dx - a * 0.87, o.dy + a / 2)
      ..close();
    final right = Path()
      ..moveTo(o.dx + a * 0.87, o.dy - a / 2)
      ..lineTo(o.dx, o.dy)
      ..lineTo(o.dx, o.dy + a)
      ..lineTo(o.dx + a * 0.87, o.dy + a / 2)
      ..close();
    final al = (255 * alpha).round();
    c.drawPath(top, Paint()..color = p[2].withAlpha(al));
    c.drawPath(left, Paint()..color = p[1].withAlpha(al));
    c.drawPath(right, Paint()..color = Color.lerp(p[1], p[0], 0.45)!.withAlpha(al));
  }

  @override
  bool shouldRepaint(covariant _CardBackground o) => o.style != style || o.p != p || o.t != t;
}

class ShareStudioScreen extends ConsumerStatefulWidget {
  const ShareStudioScreen({super.key, this.initial = CardKind.monthly, this.initialStyle = CardStyle.aurora, this.initialSize = CardSize.story});
  final CardKind initial;
  final CardStyle initialStyle;
  final CardSize initialSize;
  @override
  ConsumerState<ShareStudioScreen> createState() => _ShareStudioScreenState();
}

class _ShareStudioScreenState extends ConsumerState<ShareStudioScreen> with SingleTickerProviderStateMixin {
  late CardKind _kind = widget.initial;
  late CardSize _size = widget.initialSize;
  late CardStyle _style = widget.initialStyle;
  int _pal = 0;
  bool _hide = true; // إخفاء الراتب والمعلومات الحساسة افتراضيًا
  final _title = TextEditingController();
  final _key = GlobalKey();
  bool _busy = false;
  bool _video = false;
  double? _exportT; // أثناء التصدير نتحكم بالإطار يدويًا
  double _progress = 0;
  bool _cancel = false;
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 5000));

  @override
  void dispose() {
    _anim.dispose();
    _title.dispose();
    super.dispose();
  }

  void _setVideo(bool v) {
    setState(() => _video = v);
    if (v && !MediaQuery.of(context).disableAnimations) {
      _anim.repeat();
    } else {
      _anim.stop();
    }
  }

  Future<void> _exportVideo(CardContent c) async {
    _anim.stop();
    setState(() {
      _busy = true;
      _cancel = false;
      _progress = 0;
      _exportT = 0;
    });
    try {
      final f = await VideoExport.render(
        key: _key,
        ratio: _size.ratio,
        setProgress: (t) async {
          if (mounted) setState(() => _exportT = t);
        },
        onProgress: (d) {
          if (mounted) setState(() => _progress = d);
        },
        cancelled: () => _cancel || !mounted,
      );
      if (f != null) {
        await Share.shareXFiles([XFile(f.path, mimeType: 'video/mp4')], text: '${c.title} · مهنيفو');
      } else if (!_cancel && mounted) {
        toast(context, 'تعذّر إنشاء الفيديو');
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذّر إنشاء الفيديو على هذا الجهاز');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _exportT = null;
        });
        if (_video && !MediaQuery.of(context).disableAnimations) _anim.repeat();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    ref.watch(attendanceProvider);
    ref.watch(goalsProvider);
    ref.watch(journalProvider);
    final c = buildCard(_kind, ref, watchNow(ref));
    final hasSensitive = c.stats.any((s) => s.sensitive);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'شارك إنجازك', subtitle: 'بطاقات من بياناتك الحقيقية'),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final k in CardKind.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      avatar: Icon(k.icon, size: 16),
                      label: Text(k.label),
                      selected: k == _kind,
                      onSelected: (_) => setState(() {
                        _kind = k;
                        _title.clear();
                      }),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            // المعاينة
            Center(
              child: c.available
                  ? FittedBox(
                      child: AnimatedBuilder(
                        animation: _anim,
                        builder: (_, __) => RepaintBoundary(
                          key: _key,
                          child: ShareCardView(
                            c: c,
                            size: _size,
                            style: _style,
                            palette: cardPalettes[_pal],
                            hideSensitive: _hide,
                            title: _title.text.trim().isEmpty ? null : _title.text.trim(),
                            // الحركة تأخذ 72% من الدورة ثم ثبات
                            t: _exportT ?? (_video && _anim.isAnimating ? (_anim.value / 0.72).clamp(0.0, 1.0) : 1),
                          ),
                        ),
                      ),
                    )
                  : GlassCard(
                      child: Column(children: [
                        Icon(_kind.icon, color: p.muted, size: 36),
                        const SizedBox(height: 8),
                        Text('هذه البطاقة غير متاحة الآن', style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(c.emptyReason ?? '', textAlign: TextAlign.center, style: TextStyle(color: p.sub, fontSize: 13)),
                      ]),
                    ),
            ),
            const SizedBox(height: 16),
            Segmented(labels: const ['صورة', 'فيديو متحرك'], index: _video ? 1 : 0, onChanged: _busy ? (_) {} : (i) => _setVideo(i == 1)),
            const SizedBox(height: 14),
            const SectionLabel('المقاس'),
            Segmented(labels: [for (final s in CardSize.values) s.label], index: _size.index, onChanged: (i) => setState(() => _size = CardSize.values[i])),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_size.hint, style: TextStyle(fontSize: 11.5, color: p.muted)),
            ),
            const SizedBox(height: 12),
            const SectionLabel('التصميم'),
            Segmented(
              labels: const ['شفق', 'هادئ', 'مجسّمات'],
              index: _style.index,
              onChanged: (i) => setState(() => _style = CardStyle.values[i]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              for (var i = 0; i < cardPalettes.length; i++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 10),
                  child: Semantics(
                    button: true,
                    selected: i == _pal,
                    label: 'لون ${i + 1}',
                    child: GestureDetector(
                      onTap: () => setState(() => _pal = i),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [cardPalettes[i][1], cardPalettes[i][2]]),
                          border: Border.all(color: i == _pal ? p.text : Colors.transparent, width: 2.5),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(labelText: 'العنوان (اختياري)', hintText: c.title),
              onChanged: (_) => setState(() {}),
            ),
            if (hasSensitive)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إخفاء الراتب والمبالغ'),
                subtitle: const Text('مفعّل افتراضيًا لحماية خصوصيتك'),
                value: _hide,
                onChanged: (v) => setState(() => _hide = v),
              ),
            const SizedBox(height: 10),
            if (_busy && _video) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(value: _progress, minHeight: 8, backgroundColor: p.track),
              ),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text('جارٍ إنشاء الفيديو على جهازك… ${(_progress * 100).round()}%', style: TextStyle(fontSize: 12.5, color: p.sub))),
                TextButton(onPressed: () => setState(() => _cancel = true), child: const Text('إلغاء')),
              ]),
              const SizedBox(height: 6),
            ],
            if (_video)
              FilledButton.icon(
                onPressed: !c.available || _busy || !VideoExport.supported ? null : () => _exportVideo(c),
                icon: const Icon(Icons.movie_creation_outlined),
                label: const Text('مشاركة كفيديو MP4'),
              )
            else
            FilledButton.icon(
              onPressed: !c.available || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final ok = await shareBoundary(_key, 'mihnivo_${_kind.name}_${_size.label.replaceAll(':', 'x')}.png', '${c.title} · مهنيفو');
                      if (mounted) setState(() => _busy = false);
                      if (!ok && context.mounted) toast(context, 'تعذّرت المشاركة');
                    },
              icon: const Icon(Icons.ios_share),
              label: const Text('مشاركة كصورة عالية الدقة'),
            ),
            const SizedBox(height: 8),
            Text(
              _video
                  ? (VideoExport.supported
                      ? 'فيديو MP4 بعرض 720 بكسل و30 إطارًا في الثانية، مدته 5 ثوانٍ، يُنشأ بالكامل على جهازك.'
                      : 'تصدير الفيديو متاح حاليًا على أندرويد فقط.')
                  : 'تُصدَّر الصورة بعرض 1080 بكسل.',
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}
