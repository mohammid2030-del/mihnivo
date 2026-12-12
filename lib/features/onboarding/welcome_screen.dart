import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../settings/privacy_screen.dart';
import 'setup_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _slides = [
    (Icons.calendar_month_rounded, 'عملك في مكان واحد', 'دوامك ومناوباتك وحضورك وانصرافك، منظّمة في تقويم واحد ذكي.'),
    (Icons.account_balance_wallet_rounded, 'راتبك بوضوح', 'احسب صافي راتبك والبدلات والعمل الإضافي، وقارنه بما استلمته فعلًا.'),
    (Icons.trending_up_rounded, 'مستقبلك يبدأ اليوم', 'تابع إنجازاتك وترقياتك وأهدافك، وشاهد رحلتك المهنية تكبر.'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _controller.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    } else {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final last = _page == _slides.length - 1;
    return Scaffold(
      backgroundColor: p.bgDeep,
      body: Stack(children: [
        const Positioned(top: 40, left: 0, right: 0, child: Center(child: Glow(color: AppColors.blue, size: 460))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 48, 28, 24),
            child: Column(children: [
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: p.dark ? const Color(0x14FFFFFF) : Colors.white,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: p.border),
                ),
                child: CustomPaint(painter: _LogoPainter(p.sub)),
              ),
              const SizedBox(height: 22),
              const Text('مهنيفو', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700)),
              Text('MIHNIVO', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 14, letterSpacing: 2, color: p.blueSoft)),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) {
                    final (icon, title, body) = _slides[i];
                    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(color: AppColors.blue.withAlpha(40), borderRadius: BorderRadius.circular(20)),
                        child: Icon(icon, color: p.blueSoft, size: 30),
                      ),
                      const SizedBox(height: 14),
                      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Text(body, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.7, color: p.sub)),
                    ]);
                  },
                ),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? AppColors.blue : p.text.withAlpha(64),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
              const SizedBox(height: 28),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                onPressed: _next,
                child: Text(last ? 'ابدأ الآن' : 'التالي'),
              ),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_outline, size: 14, color: p.muted),
                const SizedBox(width: 6),
                Text('بدون حساب · بياناتك تبقى على جهازك', style: TextStyle(fontSize: 12, color: p.muted)),
              ]),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
                child: const Text('سياسة الخصوصية', style: TextStyle(fontSize: 12.5)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// شعار مهنيفو: حرف M بخط متصل ونقطة زرقاء.
class _LogoPainter extends CustomPainter {
  _LogoPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 112;
    canvas.translate(24 * s, 24 * s);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(12 * s, 48 * s)
      ..lineTo(12 * s, 18 * s)
      ..lineTo(32 * s, 36 * s)
      ..lineTo(52 * s, 18 * s)
      ..lineTo(52 * s, 48 * s);
    canvas.drawPath(path, paint);
    canvas.drawCircle(Offset(32 * s, 36 * s), 5 * s, Paint()..color = AppColors.blue);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color;
}
