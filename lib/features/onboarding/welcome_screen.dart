import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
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
    final last = _page == _slides.length - 1;
    return Scaffold(
      backgroundColor: AppColors.bgDeep,
      body: Stack(children: [
        const Positioned(top: 40, left: 0, right: 0, child: Center(child: Glow(color: Color(0x553D8BFF), size: 440))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 48, 28, 24),
            child: Column(children: [
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  color: const Color(0x14FFFFFF),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: const Color(0x2EFFFFFF)),
                ),
                child: const Center(
                  child: Text('M', style: TextStyle(fontSize: 52, fontWeight: FontWeight.w700, color: AppColors.titanium)),
                ),
              ),
              const SizedBox(height: 20),
              const Text('مهنيفو', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w700)),
              const Text('MIHNIVO', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 13, letterSpacing: 3, color: Color(0xFF9FB6DA))),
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
                        child: Icon(icon, color: AppColors.blueSoft, size: 30),
                      ),
                      const SizedBox(height: 16),
                      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Text(body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.7, color: Color(0xFFB7C2D3))),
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
                      color: i == _page ? AppColors.blue : const Color(0x40EEF2F8),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
              const SizedBox(height: 28),
              FilledButton(onPressed: _next, child: Text(last ? 'ابدأ الآن' : 'التالي')),
              const SizedBox(height: 14),
              const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
                SizedBox(width: 6),
                Text('بدون حساب · بياناتك تبقى على جهازك', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}
