import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

double parseNum(String s) => double.tryParse(s.replaceAll(',', '').replaceAll('٫', '.').trim()) ?? 0;

/// مدة بالساعات والدقائق: «ساعة و10 د».
String durationAr(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  final hs = switch (h) { 0 => '', 1 => 'ساعة', 2 => 'ساعتان', _ => '$h ساعات' };
  if (h == 0) return '$m د';
  return m == 0 ? hs : '$hs و$m د';
}

String trimNum(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// حقل رقمي يحتفظ بالنص أثناء الكتابة ويرسل القيمة عند كل تغيير.
class NumField extends StatefulWidget {
  const NumField({super.key, required this.label, required this.value, required this.onChanged, this.suffix = 'ر.س', this.decimal = true});
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final String? suffix;
  final bool decimal;

  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  late final _c = TextEditingController(text: widget.value == 0 ? '' : trimNum(widget.value));
  final _focus = FocusNode();

  @override
  void didUpdateWidget(NumField old) {
    super.didUpdateWidget(old);
    // تحديث النص إذا تغيرت القيمة من الخارج (مثل تحميل البيانات) والمستخدم لا يكتب في هذا الحقل
    if (!_focus.hasFocus && parseNum(_c.text) != widget.value) {
      _c.text = widget.value == 0 ? '' : trimNum(widget.value);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _c,
          focusNode: _focus,
          keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(widget.decimal ? r'[0-9.,٫]' : r'[0-9]'))],
          onChanged: (s) => widget.onChanged(parseNum(s)),
          decoration: InputDecoration(labelText: widget.label, suffixText: widget.suffix),
        ),
      );
}

/// شريط تمرير مع عنوان وقيمة مقروءة.
class SliderRow extends StatelessWidget {
  const SliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.display,
    this.divisions,
    this.color = AppColors.blue,
  });
  final String label;
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final String display;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: p.sub))),
        Text(display, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ]),
      Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions,
        activeColor: color,
        inactiveColor: p.track,
        label: display,
        semanticFormatterCallback: (_) => '$label $display',
        onChanged: onChanged,
      ),
    ]);
  }
}

/// تنبيه ثابت لنتائج المحاكاة.
class EstimateNote extends StatelessWidget {
  const EstimateNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, size: 15, color: p.muted),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.6))),
      ]),
    );
  }
}

/// بطاقة رقم كبير مع عنوان.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.sub, this.color});
  final String label;
  final String value;
  final String? sub;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color)),
        ),
        if (sub != null) ...[
          const SizedBox(height: 2),
          Text(sub!, style: TextStyle(fontSize: 11, color: p.muted)),
        ],
      ]),
    );
  }
}
