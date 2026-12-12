import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';

class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key, this.feature});
  final String? feature;
  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  bool _yearly = true;
  int _plan = 1;

  static const _plans = [
    ('Mihnivo Plus', '9.99', '79.99', 'وفّر 33%', 'الرواتب والإجازات والتقارير', [
      'إدارة الرواتب والبدلات',
      'حساب العمل الإضافي',
      'إدارة الإجازات المتقدمة',
      'تقارير وإحصائيات إضافية',
      'تخصيص الواجهة',
    ]),
    ('Mihnivo Pro', '19.99', '149.99', 'وفّر 37%', 'كل شيء + المساعد الذكي', [
      'كل مميزات Plus',
      'قراءة الجداول من الصور',
      'مراجعة مسيرات الرواتب',
      'المساعد الذكي والخزنة المشفرة',
      'الرحلة السينمائية وبطاقات الإنجاز',
      'إدارة أكثر من وظيفة',
    ]),
  ];

  void _subscribe() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.storefront_outlined, size: 40, color: ctx.pal.blueSoft),
            const SizedBox(height: 12),
            const Text('الدفع عبر Google Play', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'الاشتراك يتفعّل بعد نشر مهنيفو في المتجر وربط الباقات. في نسخة التجربة هذه كل المميزات مفتوحة لك.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.7, color: ctx.pal.sub),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final sel = _plans[_plan];
    return Scaffold(
      backgroundColor: p.bgDeep,
      body: Stack(children: [
        const Positioned(top: -160, left: 0, right: 0, child: Center(child: Glow(color: AppColors.blue, size: 440))),
        SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: p.card, foregroundColor: p.text, minimumSize: const Size(44, 44)),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close),
                ),
              ),
              const Text('اختر باقتك', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                widget.feature == null ? 'بدون إعلانات في كل الباقات · ألغِ متى شئت' : '«${widget.feature}» ضمن باقة Pro',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: p.blueSoft),
              ),
              const SizedBox(height: 14),
              Segmented(labels: const ['شهري', 'سنوي'], index: _yearly ? 1 : 0, onChanged: (i) => setState(() => _yearly = i == 1)),
              const SizedBox(height: 14),
              for (var i = 0; i < _plans.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Stack(clipBehavior: Clip.none, children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _plan = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: i == _plan ? AppColors.blue.withAlpha(36) : p.card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: i == _plan ? AppColors.blue : p.border, width: 2),
                        ),
                        child: Row(children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: i == _plan ? AppColors.blue : p.muted, width: i == _plan ? 7 : 2),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_plans[i].$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                              Text(_plans[i].$5, style: TextStyle(fontSize: 12, color: p.blueSoft)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('${_yearly ? _plans[i].$3 : _plans[i].$2} ر.س', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                            Text(_yearly ? 'سنويًا' : 'شهريًا', style: TextStyle(fontSize: 11, color: p.muted)),
                          ]),
                        ]),
                      ),
                    ),
                    if (_yearly)
                      PositionedDirectional(
                        top: -10,
                        end: 16,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.green, borderRadius: BorderRadius.circular(6)),
                          child: Text(_plans[i].$4, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF052E1F))),
                        ),
                      ),
                  ]),
                ),
              GlassCard(
                radius: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ما تحصل عليه في ${sel.$1}', style: TextStyle(fontSize: 12, color: p.muted)),
                  const SizedBox(height: 6),
                  for (final f in sel.$6)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        const Icon(Icons.check_rounded, size: 18, color: AppColors.green),
                        const SizedBox(width: 10),
                        Expanded(child: Text(f, style: const TextStyle(fontSize: 13))),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                onPressed: _subscribe,
                child: Text(_plan == 1 ? 'ابدأ تجربة 7 أيام مجانًا' : 'اشترك في Plus'),
              ),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('يتجدد تلقائيًا عبر المتجر', style: TextStyle(fontSize: 11, color: p.muted)),
                TextButton(onPressed: _subscribe, child: const Text('استعادة المشتريات', style: TextStyle(fontSize: 11))),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}
