import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import 'deposits/deposits_screen.dart';
import 'assistant/assistant_screen.dart';
import 'assistant/balance_screen.dart';
import 'attendance/attendance_log_screen.dart';
import 'events/events_screen.dart';
import 'geo/workplace_screen.dart';
import 'goals/goals_screen.dart';
import 'journal/journal_screen.dart';
import 'journey/journey_screen.dart';
import 'lab/lab_screen.dart';
import 'leaves/leaves_screen.dart';
import 'life/life_screen.dart';
import 'live/live_screen.dart';
import 'markets/markets_screen.dart';
import 'paywall/paywall_screen.dart';
import 'planner/planner_screen.dart';
import 'prayer/prayer_screen.dart';
import 'ready/ready_screen.dart';
import 'rights/rights_screen.dart';
import 'salary/salary_screen.dart';
import 'schedule/schedule_screen.dart';
import 'settings/settings_screen.dart';
import 'share/share_cards.dart';
import 'sleep/sleep_screen.dart';
import 'vault/vault_screen.dart';
import 'workcost/work_cost_screen.dart';

enum Hub { work, money, life, more }

/// تعريف موحد لكل ميزة: يُستخدم في المحاور والبحث والمفضلة وآخر المستخدم.
class Feature {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Hub hub;
  final List<String> keywords;
  final Widget Function() build;
  const Feature(this.id, this.title, this.subtitle, this.icon, this.color, this.hub, this.keywords, this.build);
}

final features = <Feature>[
  Feature('live', 'الدوام المباشر', 'العداد والاستراحات والدخل لحظة بلحظة', Icons.timer_outlined, AppColors.blue, Hub.work,
      ['حضور', 'انصراف', 'استراحة', 'عداد', 'live'], () => const LiveScreen()),
  Feature('schedule', 'جدول الدوام', 'المناوبات بالأسبوع والشهر والسنة', Icons.calendar_month_outlined, AppColors.blue, Hub.work,
      ['تقويم', 'مناوبات', 'جدول'], () => const ScheduleScreen(standalone: true)),
  Feature('attendance', 'سجل الحضور', 'تعديل وإضافة السجلات السابقة', Icons.fact_check_outlined, AppColors.blue, Hub.work,
      ['سجل', 'تعديل', 'نسيت الانصراف'], () => const AttendanceLogScreen()),
  Feature('leaves', 'الإجازات', 'الرصيد وأفضل المواعيد', Icons.beach_access_outlined, AppColors.green, Hub.work,
      ['إجازة', 'استئذان', 'مرضية', 'رصيد'], () => const LeavesScreen()),
  Feature('prayer', 'الصلاة والدوام', 'الصلوات داخل مناوبتك', Icons.mosque_outlined, AppColors.green, Hub.work,
      ['صلاة', 'أذان', 'مواقيت'], () => const PrayerScreen()),
  Feature('rights', 'حقوقي الوظيفية', 'من المصادر الحكومية الرسمية مع حاسبات', Icons.gavel_outlined, AppColors.green, Hub.work,
      ['حقوق', 'نظام العمل', 'نهاية الخدمة', 'مكافأة', 'استقالة', 'تجربة', 'إشعار', 'رمضان', 'مرضية'], () => const RightsScreen()),
  Feature('geo', 'الحضور الذكي بالموقع', 'تسجيل تلقائي عند دخول موقع العمل والخروج منه', Icons.share_location, AppColors.blue, Hub.work,
      ['موقع', 'تلقائي', 'جي بي اس', 'حضور تلقائي', 'خريطة', 'نطاق'], () => const GeoAttendanceScreen()),
  Feature('events', 'المؤتمرات والفعاليات', 'المعارض والمؤتمرات ومواعيدها الرسمية', Icons.event_available_outlined, AppColors.violet, Hub.work,
      ['مؤتمر', 'معرض', 'منتدى', 'فعالية', 'فعاليات', 'ملتقى', 'تأجيل', 'ليب', 'معرض الكتاب'], () => const EventsScreen()),
  Feature('deposits', 'مواعيد الإيداعات', 'الراتب وحساب المواطن والضمان والمعاشات', Icons.event_available_outlined, AppColors.amber, Hub.money,
      ['حساب المواطن', 'الضمان', 'معاش', 'تقاعد', 'إيداع', 'دعم', 'موعد الراتب'], () => const DepositsScreen()),
  Feature('salary', 'الراتب', 'الصافي والبدلات والعمل الإضافي', Icons.account_balance_wallet_outlined, AppColors.blue, Hub.money,
      ['راتب', 'بدلات', 'تأمينات', 'إضافي', 'مسير'], () => const SalaryScreen(standalone: true)),
  Feature('planner', 'مخطط الراتب', 'المصروف اليومي الآمن والالتزامات', Icons.pie_chart_outline, AppColors.violet, Hub.money,
      ['ميزانية', 'ادخار', 'فواتير', 'التزامات'], () => const PlannerScreen()),
  Feature('markets', 'الأسواق والمال', 'حالة الأسواق والذهب والادخار الآمن', Icons.show_chart, AppColors.amber, Hub.money,
      ['ذهب', 'أسهم', 'تداول', 'استثمار', 'صح'], () => const MarketsScreen()),
  Feature('workcost', 'التكلفة الحقيقية للدوام', 'كم يكلّفك عملك وقيمة ساعتك الفعلية', Icons.local_gas_station_outlined, AppColors.amber,
      Hub.money, ['وقود', 'مواصلات', 'مصاريف', 'قهوة', 'وجبات', 'مواقف', 'تكلفة', 'ساعة'], () => const WorkCostScreen()),
  Feature('lab', 'مختبر مهنيفو', 'المستقبل الوظيفي، العروض، الادخار، الإضافي، التقاعد', Icons.science_outlined, AppColors.violet, Hub.money,
      ['محاكاة', 'محاكي', 'ترقية', 'عرض وظيفي', 'ادخار', 'تقاعد', 'إضافي', 'lab'], () => const LabScreen()),
  Feature('assistant', 'المساعد الذكي', 'توصيات من بياناتك بدون إزعاج', Icons.auto_awesome, AppColors.blue, Hub.life,
      ['مساعد', 'توصيات', 'تنبيهات', 'نصائح', 'عقد'], () => const AssistantScreen()),
  Feature('life', 'حياتك خارج الدوام', 'مواعيدك ومناسباتك ومهامك مع جدولك', Icons.event_note_outlined, Color(0xFFEC6A9C), Hub.life,
      ['موعد', 'مواعيد', 'مناسبة', 'عائلة', 'مهام', 'عطلة', 'تقويم', 'تعارض'], () => const LifeScreen()),
  Feature('balance', 'التوازن', 'مؤشر من 100 مع طريقة الاحتساب', Icons.balance_outlined, AppColors.green, Hub.life,
      ['توازن', 'راحة', 'إرهاق', 'مؤشر', 'ليلية'], () => const BalanceScreen()),
  Feature('goals', 'أهدافي', 'ترقية، راتب، شهادة، مهارة، ادخار', Icons.flag_outlined, AppColors.amber, Hub.life,
      ['هدف', 'أهداف', 'ترقية', 'شهادة', 'دورة', 'مهارة'], () => const GoalsScreen()),
  Feature('journal', 'يومياتي الوظيفية', 'سجل خاص مشفّر للإنجازات والاجتماعات', Icons.menu_book_outlined, AppColors.violet, Hub.life,
      ['يوميات', 'ملاحظات', 'اجتماع', 'إنجاز', 'سجل', 'مذكرات'], () => const JournalScreen()),
  Feature('share', 'شارك إنجازك', 'بطاقات بأربعة مقاسات من بياناتك', Icons.ios_share, AppColors.violet, Hub.life,
      ['مشاركة', 'بطاقة', 'سناب', 'قصة', 'إنجاز'], () => const ShareStudioScreen()),
  Feature('ready', 'استعد لدوامك', 'متى تنام وتصحى وتطلع', Icons.alarm_outlined, AppColors.amber, Hub.life,
      ['استعداد', 'منبه', 'طريق', 'خروج'], () => const ReadyScreen()),
  Feature('sleep', 'النوم والمناوبات', 'مواعيد نوم تناسب جدولك وسجل نومك', Icons.bedtime_outlined, AppColors.violet, Hub.life,
      ['نوم', 'راحة', 'مناوبة ليلية'], () => const SleepScreen()),
  Feature('journey', 'رحلتي', 'إحصائياتك وإنجازاتك وبطاقة المشاركة', Icons.star_outline_rounded, AppColors.blue, Hub.life,
      ['رحلة', 'إنجازات', 'مشاركة', 'أوسمة'], () => const JourneyScreen(standalone: true)),
  Feature('vault', 'الخزنة الآمنة', 'عقودك ومسيراتك وشهاداتك مشفّرة', Icons.lock_outline, Color(0xFFC9CED6), Hub.more,
      ['خزنة', 'مستندات', 'عقد', 'شهادة'], () => const VaultScreen()),
  Feature('plans', 'الباقات', 'Plus و Pro', Icons.workspace_premium_outlined, AppColors.amber, Hub.more,
      ['اشتراك', 'برو', 'باقة'], () => const PaywallScreen()),
  Feature('settings', 'الإعدادات', 'المظهر والخصوصية والنسخ الاحتياطي', Icons.settings_outlined, Color(0xFF9AA6B8), Hub.more,
      ['إعدادات', 'مظهر', 'نسخة', 'حذف', 'بصمة'], () => const SettingsScreen()),
];

Feature featureById(String id) => features.firstWhere((f) => f.id == id);

void openFeature(BuildContext context, WidgetRef ref, Feature f) {
  ref.read(uiProvider.notifier).opened(f.id);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => f.build()));
}

/// شبكة بطاقات الميزات.
class FeatureGrid extends ConsumerWidget {
  const FeatureGrid({super.key, required this.items});
  final List<Feature> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.9,
      children: [
        for (final f in items)
          GlassCard(
            radius: 18,
            padding: const EdgeInsets.all(12),
            onTap: () => openFeature(context, ref, f),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: f.color.withAlpha(36), borderRadius: BorderRadius.circular(10)),
                child: Icon(f.icon, size: 18, color: f.color),
              ),
              Text(f.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        if (items.isEmpty) Text('لا شيء هنا بعد', style: TextStyle(color: p.muted)),
      ],
    );
  }
}
