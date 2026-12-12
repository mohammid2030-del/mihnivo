import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../services/events_service.dart';
import '../services/geo_service.dart';
import '../services/notifications.dart';
import 'home/home_screen.dart';
import 'hubs/life_hub.dart';
import 'hubs/more_hub.dart';
import 'salary/salary_screen.dart';
import 'schedule/schedule_screen.dart';

/// الهيكل الرئيسي مع الشريط السفلي العائم (الرئيسية، دوامي، مالي، حياتي، المزيد).
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int _index = 0;

  static const _tabs = [
    (Icons.home_outlined, Icons.home_rounded, 'الرئيسية'),
    (Icons.calendar_month_outlined, Icons.calendar_month, 'دوامي'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'مالي'),
    (Icons.spa_outlined, Icons.spa, 'حياتي'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    ref.watch(notificationSyncProvider); // يعيد جدولة الإشعارات عند أي تغيير
    ref.watch(liveNotificationProvider); // الإشعار المستمر أثناء الدوام
    ref.watch(geoAgentProvider); // الحضور الذكي بالموقع
    ref.watch(eventsAgentProvider); // تحديث الفعاليات (إن فعّله المستخدم)
    final p = context.pal;
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(onOpenTab: (i) => setState(() => _index = i)),
          const ScheduleScreen(),
          const SalaryScreen(),
          const LifeHub(),
          const MoreHub(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Container(
          height: 68,
          decoration: BoxDecoration(
            color: p.navBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: p.border),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 8))],
          ),
          child: Row(children: [
            for (var i = 0; i < _tabs.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == _index,
                  label: _tabs[i].$3,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() => _index = i),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(i == _index ? _tabs[i].$2 : _tabs[i].$1, size: 23, color: i == _index ? AppColors.blue : p.muted),
                      const SizedBox(height: 4),
                      Text(
                        _tabs[i].$3,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: i == _index ? AppColors.blue : p.muted),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
