import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

class ChartSeries {
  final String name;
  final Color color;
  final List<double> values;
  const ChartSeries(this.name, this.color, this.values);
}

/// رسم خطي تفاعلي: المس أو اسحب لعرض القيم عند أي نقطة.
/// المحور الزمني يبقى من اليسار لليمين كما هو متعارف في الرسوم المالية.
class InteractiveLineChart extends StatefulWidget {
  const InteractiveLineChart({
    super.key,
    required this.series,
    required this.xLabel,
    required this.format,
    this.height = 200,
    this.initialIndex,
    this.markers = const {},
  });

  final List<ChartSeries> series;
  final String Function(int i) xLabel;
  final String Function(double v) format;
  final double height;
  final int? initialIndex;
  final Set<int> markers; // نقاط مميزة (مثل الترقيات) على السلسلة الأولى

  @override
  State<InteractiveLineChart> createState() => _InteractiveLineChartState();
}

class _InteractiveLineChartState extends State<InteractiveLineChart> {
  int? _sel;

  int get _len => widget.series.isEmpty ? 0 : widget.series.map((s) => s.values.length).reduce(math.max);

  void _pick(Offset local, double width) {
    if (_len < 2) return;
    final i = ((local.dx - _ChartPainter.padL) / (width - _ChartPainter.padL - _ChartPainter.padR) * (_len - 1))
        .round()
        .clamp(0, _len - 1);
    if (i != _sel) setState(() => _sel = i);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final sel = _sel ?? widget.initialIndex ?? (_len - 1);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // قيم النقطة المختارة
      Wrap(spacing: 14, runSpacing: 4, children: [
        Text(widget.xLabel(sel), style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
        for (final s in widget.series)
          if (sel < s.values.length)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('${widget.series.length > 1 ? '${s.name}: ' : ''}${widget.format(s.values[sel])}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ]),
      ]),
      const SizedBox(height: 8),
      Semantics(
        label: 'رسم بياني. ${widget.xLabel(sel)}: '
            '${widget.series.where((s) => sel < s.values.length).map((s) => '${s.name} ${widget.format(s.values[sel])}').join('، ')}',
        child: LayoutBuilder(
          builder: (context, c) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _pick(d.localPosition, c.maxWidth),
            onHorizontalDragStart: (d) => _pick(d.localPosition, c.maxWidth),
            onHorizontalDragUpdate: (d) => _pick(d.localPosition, c.maxWidth),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: CustomPaint(
                size: Size(c.maxWidth, widget.height),
                painter: _ChartPainter(widget.series, sel, p, widget.format, widget.xLabel, widget.markers),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.series, this.sel, this.p, this.format, this.xLabel, this.markers);
  final List<ChartSeries> series;
  final int sel;
  final Palette p;
  final String Function(double) format;
  final String Function(int) xLabel;
  final Set<int> markers;

  static const padL = 8.0, padR = 8.0, padT = 8.0, padB = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final len = series.isEmpty ? 0 : series.map((s) => s.values.length).reduce(math.max);
    if (len == 0) return;
    final all = series.expand((s) => s.values);
    var lo = math.min(0.0, all.reduce(math.min));
    var hi = all.reduce(math.max);
    if (hi == lo) hi = lo + 1;
    final w = size.width - padL - padR, h = size.height - padT - padB;
    Offset pt(int i, double v) =>
        Offset(padL + (len == 1 ? w / 2 : w * i / (len - 1)), padT + h - (v - lo) / (hi - lo) * h);

    // خطوط الشبكة
    final grid = Paint()
      ..color = p.track
      ..strokeWidth = 1;
    for (var k = 0; k <= 3; k++) {
      final y = padT + h * k / 3;
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), grid);
    }

    for (var si = series.length - 1; si >= 0; si--) {
      final s = series[si];
      if (s.values.isEmpty) continue;
      final path = Path()..moveTo(pt(0, s.values[0]).dx, pt(0, s.values[0]).dy);
      for (var i = 1; i < s.values.length; i++) {
        path.lineTo(pt(i, s.values[i]).dx, pt(i, s.values[i]).dy);
      }
      if (si == 0) {
        final fill = Path.from(path)
          ..lineTo(pt(s.values.length - 1, lo).dx, padT + h)
          ..lineTo(pt(0, lo).dx, padT + h)
          ..close();
        canvas.drawPath(
          fill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [s.color.withValues(alpha: 0.28), s.color.withValues(alpha: 0)],
            ).createShader(Rect.fromLTWH(0, padT, size.width, h)),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = s.color
          ..strokeWidth = si == 0 ? 2.6 : 2
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      if (si == 0) {
        for (final m in markers) {
          if (m < s.values.length) {
            canvas.drawCircle(pt(m, s.values[m]), 3.5, Paint()..color = AppColors.amber);
          }
        }
      }
    }

    // المؤشر
    final x = pt(sel, lo).dx;
    canvas.drawLine(
      Offset(x, padT),
      Offset(x, padT + h),
      Paint()
        ..color = p.text.withValues(alpha: 0.35)
        ..strokeWidth = 1,
    );
    for (final s in series) {
      if (sel < s.values.length) {
        final o = pt(sel, s.values[sel]);
        canvas.drawCircle(o, 5.5, Paint()..color = p.bg);
        canvas.drawCircle(o, 4, Paint()..color = s.color);
      }
    }

    // تسميات المحور
    void label(int i) {
      final tp = TextPainter(
        text: TextSpan(text: xLabel(i), style: TextStyle(fontSize: 10, color: p.muted, fontFamily: kFont)),
        textDirection: TextDirection.rtl,
      )..layout();
      final cx = pt(i, lo).dx;
      final dx = (cx - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(dx, size.height - padB + 6));
    }

    label(0);
    if (len > 2) label((len - 1) ~/ 2);
    if (len > 1) label(len - 1);
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.sel != sel || old.series != series || old.p != p;
}

/// أعمدة شهرية قابلة للمس.
class TapBarChart extends StatefulWidget {
  const TapBarChart({super.key, required this.values, required this.labels, required this.format, this.color = AppColors.blue, this.height = 150});
  final List<double> values;
  final List<String> labels;
  final String Function(double) format;
  final Color color;
  final double height;

  @override
  State<TapBarChart> createState() => _TapBarChartState();
}

class _TapBarChartState extends State<TapBarChart> {
  int? _sel;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final n = widget.values.length;
    if (n == 0) return const SizedBox.shrink();
    final sel = _sel ?? n - 1;
    final hi = widget.values.fold<double>(0, math.max);
    return Column(children: [
      Text('${widget.labels[sel]}: ${widget.format(widget.values[sel])}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      SizedBox(
        height: widget.height,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < n; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  label: '${widget.labels[i]} ${widget.format(widget.values[i])}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _sel = i),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        height: hi <= 0 ? 4 : math.max(4, (widget.height - 26) * widget.values[i] / hi),
                        decoration: BoxDecoration(
                          color: i == sel ? widget.color : widget.color.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(widget.labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: i == sel ? p.text : p.muted)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    ]);
  }
}

/// أشرطة نسبية للفئات مرتبة من الأكبر.
class ShareBars extends StatelessWidget {
  const ShareBars({super.key, required this.items, required this.format});
  final List<(String, double, Color)> items;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final total = items.fold<double>(0, (a, b) => a + b.$2);
    return Column(children: [
      for (final (label, v, color) in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
              Text(format(v), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              SizedBox(
                width: 38,
                child: Text(total <= 0 ? '' : '${(v / total * 100).round()}%',
                    textAlign: TextAlign.end, style: TextStyle(fontSize: 11, color: p.muted)),
              ),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: total <= 0 ? 0 : v / total,
                minHeight: 6,
                backgroundColor: p.track,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ]),
        ),
    ]);
  }
}
