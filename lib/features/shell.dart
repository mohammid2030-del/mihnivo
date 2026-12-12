import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../services/notifications.dart';
import 'attendance/attendance_screen.dart';
import 'home/home_screen.dart';
import 'salary/salary_screen.dart';
import 'schedule/schedule_screen.dart';
import 'settings/settings_screen.dart';

/// الهيكل الرئيسي مع شريط التنقل السفلي.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int _index = 0;

  static const _pages = [HomeScreen(), ScheduleScreen(), AttendanceScreen(), SalaryScreen(), SettingsScreen()];

  @override
  Widget build(BuildContext context) {
    // يعيد جدولة الإشعارات كلما تغيّر النمط أو التفضيلات
    ref.watch(notificationSyncProvider);
    return Scaffold(
        body: IndexedStack(index: _index, children: _pages),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: const Color(0xFF111C33),
            indicatorColor: AppColors.blue.withAlpha(40),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: s.contains(WidgetState.selected) ? AppColors.blue : AppColors.muted,
              ),
            ),
            iconTheme: WidgetStateProperty.resolveWith(
              (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.blue : AppColors.muted),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'الرئيسية'),
              NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'الدوام'),
              NavigationDestination(icon: Icon(Icons.fingerprint), label: 'الحضور'),
              NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'الراتب'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'الإعدادات'),
            ],
          ),
        ),
      );
  }
}
