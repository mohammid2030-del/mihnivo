import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// بطاقة زجاجية بحدود خفيفة.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.radius = 22,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.border),
        // ظل خفيف فقط للبطاقات البيضاء في الوضع النهاري (لا ظل تحت البطاقات الملوّنة الشفافة)
        boxShadow: p.dark || (color != null && color!.a < 1)
            ? null
            : const [BoxShadow(color: Color(0x0A0E1A33), blurRadius: 24, spreadRadius: -6, offset: Offset(0, 8))],
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(radius), onTap: onTap, child: box),
    );
  }
}

/// توهج دائري خلفي خفيف.
class Glow extends StatelessWidget {
  const Glow({super.key, required this.color, this.size = 340});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color.withAlpha(context.pal.dark ? 77 : 40), color.withAlpha(0)]),
          ),
        ),
      );
}

/// خلفية الشاشة مع توهج.
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.child, this.color = AppColors.blue, this.top = -140, this.left, this.right = -90});
  final Widget child;
  final Color color;
  final double top;
  final double? left;
  final double? right;

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned(top: top, left: left, right: left == null ? right : null, child: Glow(color: color)),
        child,
      ]);
}

/// شارة صغيرة ملونة.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.dot = false, this.textColor});
  final String text;
  final Color color;
  final Color? textColor;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withAlpha(77)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) ...[
            Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Text(text, style: TextStyle(color: textColor ?? color, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// حلقة تقدم دائرية.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.progress, required this.child, this.size = 124});
  final double progress;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(progress.clamp(0.0, 1.0), context.pal.track),
          child: Center(child: child),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.trackColor);
  final double progress;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final r = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    if (progress <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress, false, Paint()
      ..color = AppColors.blue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.trackColor != trackColor;
}

/// اختيار مقسّم.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.labels, required this.index, required this.onChanged, this.accent = AppColors.blue});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.dark ? p.card : const Color(0x0F0E1A33), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == index,
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == index ? accent : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    labels[i],
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: i == index ? Colors.white : p.sub),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.pal.muted)),
      );
}

/// زر مربع صغير (رجوع، إضافة ...).
class SquareButton extends StatelessWidget {
  const SquareButton({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Tooltip(
      message: label,
      child: Material(
        color: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: p.text, semanticLabel: label)),
        ),
      ),
    );
  }
}

/// عنوان الشاشة مع زر رجوع.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.subtitle, this.trailing, this.back = true});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool back;

  @override
  Widget build(BuildContext context) => Row(children: [
        if (back) ...[
          SquareButton(icon: Icons.arrow_back, label: 'رجوع', onTap: () => Navigator.of(context).maybePop()),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            if (subtitle != null) Text(subtitle!, style: TextStyle(fontSize: 11, color: context.pal.muted)),
          ]),
        ),
        if (trailing != null) trailing!,
      ]);
}

/// مفتاح تشغيل.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        toggled: value,
        child: Switch(
          value: value,
          onChanged: onChanged,
          activeTrackColor: AppColors.green,
          thumbColor: const WidgetStatePropertyAll(Colors.white),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          inactiveTrackColor: context.pal.track,
        ),
      );
}

/// صف قائمة بسيط.
class ListRow extends StatelessWidget {
  const ListRow({super.key, required this.label, this.value, this.icon, this.onTap, this.trailing, this.color, this.iconColor, this.last = false});
  final Color? iconColor;
  final String label;
  final String? value;
  final IconData? icon;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? color;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.divider))),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 20, color: iconColor ?? color ?? p.blueSoft), const SizedBox(width: 12)],
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: color ?? p.text))),
          if (value != null) Text(value!, style: TextStyle(fontSize: 12, color: p.muted)),
          if (trailing != null) trailing!,
          if (onTap != null && trailing == null) ...[
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, size: 18, color: p.muted),
          ],
        ]),
      ),
    );
  }
}

/// قسم بعنوان داخل بطاقة.
class CardList extends StatelessWidget {
  const CardList({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      GlassCard(padding: EdgeInsets.zero, radius: 20, child: Column(children: children));
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
