@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/core/theme.dart';
import 'package:mihnivo/data/extra_models.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/assistant.dart';
import 'package:mihnivo/domain/goals.dart';
import 'package:mihnivo/domain/journal.dart';
import 'package:mihnivo/domain/geo.dart';
import 'package:mihnivo/domain/lab.dart';
import 'package:mihnivo/domain/rights.dart';
import 'package:mihnivo/domain/life.dart';
import 'package:mihnivo/domain/payroll.dart';
import 'package:mihnivo/domain/ready.dart';
import 'package:mihnivo/domain/work_cost.dart';
import 'package:mihnivo/features/assistant/assistant_screen.dart';
import 'package:mihnivo/features/assistant/balance_screen.dart';
import 'package:mihnivo/features/attendance/attendance_log_screen.dart';
import 'package:mihnivo/features/goals/goals_screen.dart';
import 'package:mihnivo/features/journal/journal_screen.dart';
import 'package:mihnivo/features/home/home_customize_screen.dart';
import 'package:mihnivo/features/hubs/life_hub.dart';
import 'package:mihnivo/features/lab/career_screen.dart';
import 'package:mihnivo/features/lab/lab_screen.dart';
import 'package:mihnivo/features/lab/offers_screen.dart';
import 'package:mihnivo/features/hubs/more_hub.dart';
import 'package:mihnivo/features/live/live_screen.dart';
import 'package:mihnivo/features/ready/ready_screen.dart';
import 'package:mihnivo/features/sleep/sleep_screen.dart';
import 'package:mihnivo/features/journey/journey_screen.dart';
import 'package:mihnivo/features/journey/cinematic_journey.dart';
import 'package:mihnivo/features/leaves/leaves_screen.dart';
import 'package:mihnivo/features/rights/rights_screen.dart';
import 'package:mihnivo/features/settings/privacy_screen.dart';
import 'package:mihnivo/features/share/share_cards.dart';
import 'package:mihnivo/features/life/life_screen.dart';
import 'package:mihnivo/features/markets/markets_screen.dart';
import 'package:mihnivo/features/onboarding/setup_screen.dart';
import 'package:mihnivo/features/onboarding/welcome_screen.dart';
import 'package:mihnivo/features/paywall/paywall_screen.dart';
import 'package:mihnivo/features/planner/planner_screen.dart';
import 'package:mihnivo/features/prayer/prayer_screen.dart';
import 'package:mihnivo/features/salary/salary_screen.dart';
import 'package:mihnivo/features/schedule/schedule_screen.dart';
import 'package:mihnivo/features/settings/settings_screen.dart';
import 'package:mihnivo/features/shell.dart';
import 'package:mihnivo/features/vault/vault_screen.dart';
import 'package:mihnivo/features/workcost/work_cost_screen.dart';
import 'package:mihnivo/domain/events.dart' show EventsPack, EventChange, ChangeType;
import 'package:mihnivo/features/events/events_screen.dart';
import 'package:mihnivo/services/events_service.dart';
import 'package:mihnivo/services/markets.dart';
import 'package:mihnivo/services/notifications.dart';
import 'package:mihnivo/state/providers.dart';
import 'package:mihnivo/data/cities.dart';
import 'package:mihnivo/core/country.dart';
import 'package:mihnivo/domain/prayer.dart';

// ---------- بيانات تجريبية ثابتة للتصوير ----------

final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
final fixedNow = today.add(const Duration(hours: 12, minutes: 45, seconds: 24));
final pattern = WorkPattern.rotating8h(today.subtract(const Duration(days: 1))); // اليوم ثاني صباحي

List<AttendanceRecord> fakeAttendance() {
  final out = <AttendanceRecord>[];
  var id = 1;
  for (var i = 12; i >= 1; i--) {
    final d = today.subtract(Duration(days: i));
    final idx = ((i % 8) + 8) % 8;
    if (idx == 0 || idx == 7) continue;
    final start = d.add(const Duration(hours: 6, minutes: 55));
    out.add(AttendanceRecord(id: id++, checkIn: start, checkOut: start.add(Duration(hours: i % 3 == 0 ? 10 : 8, minutes: 5))));
  }
  out.add(AttendanceRecord(id: id, checkIn: today.add(const Duration(hours: 6, minutes: 56)), breaks: const Duration(minutes: 25)));
  return out.reversed.toList();
}

class FakeProfile extends ProfileNotifier {
  @override
  Future<Profile> build() async => Profile(name: 'محمد', pattern: pattern);
}

class FakeAttendance extends AttendanceNotifier {
  @override
  Future<List<AttendanceRecord>> build() async => fakeAttendance();
}

class FakePrefs extends PrefsNotifier {
  FakePrefs(this.v);
  final Prefs v;
  @override
  Future<Prefs> build() async => v;
}

class FakeSalary extends SalaryNotifier {
  FakeSalary([this.variant = 0]);
  final int variant;
  @override
  Future<SalaryState> build() async {
    final last = DateTime(today.year, today.month - 1);
    return SalaryState(
      variant == 3
          ? const SalaryConfig(basic: 9000, housing: 3500, transport: 800, gosiMode: 0, payday: 27, country: 'AE')
          : variant == 4
          ? const SalaryConfig(basic: 10000, housing: 4000, transport: 1000, gosiMode: 0, payday: 27, country: 'QA')
          : variant == 5
          ? const SalaryConfig(basic: 700, housing: 200, transport: 60, gosiMode: 0, payday: 27, country: 'BH')
          : const SalaryConfig(basic: 11000, housing: 2750, transport: 1100, gosiMode: 1, payday: 27),
      {
        '${last.year}-${last.month.toString().padLeft(2, '0')}': 13409.38,
        '${DateTime(today.year, today.month - 2).year}-${DateTime(today.year, today.month - 2).month.toString().padLeft(2, '0')}': 13509.0,
      },
    );
  }
}

class FakeLeaves extends LeavesNotifier {
  @override
  Future<LeavesState> build() async => LeavesState(annualEntitlement: 30, leaves: [
        Leave(id: 1, type: LeaveType.annual, start: DateTime(today.year, 2, 3), days: 9),
        Leave(id: 2, type: LeaveType.sick, start: DateTime(today.year, 5, 11), days: 3),
        Leave(id: 3, type: LeaveType.permission, start: DateTime(today.year, 6, 2), hours: 2),
        Leave(id: 4, type: LeaveType.annual, start: today.add(const Duration(days: 10)), days: 3),
      ]);
}

class FakePlanner extends PlannerNotifier {
  @override
  Future<PlannerState> build() async => const PlannerState(
        commitments: [Commitment('إيجار', 3500, 1), Commitment('قسط السيارة', 1800, 5), Commitment('فاتورة الكهرباء', 650, 25)],
        monthlyExpenses: 3500,
        savingsPct: 20,
        emergencyGoal: 30000,
        emergencySaved: 18600,
      );
}

class FakeSleep extends SleepNotifier {
  @override
  Future<List<SleepRecord>> build() async => [
        for (final (d, h) in const [(1, 6.5), (2, 7.5), (3, 5.0), (5, 8.0), (6, 6.0)])
          SleepRecord(
            id: d,
            start: today.subtract(Duration(days: d - 1, hours: 1)),
            end: today.subtract(Duration(days: d - 1, hours: 1)).add(Duration(minutes: (h * 60).round())),
          ),
      ];
}

class FakeReady extends ReadyNotifier {
  @override
  Future<ReadyConfig> build() async => const ReadyConfig();
}

class FakeUi extends UiNotifier {
  @override
  Future<UiState> build() async => const UiState(favorites: ['salary', 'sleep'], recent: ['ready', 'leaves']);
}

class FakeVault extends VaultNotifier {
  @override
  Future<VaultIndex> build() async => const VaultIndex([]);
}

Future<void> loadFonts() async {
  final plex = FontLoader('IBMPlexSansArabic');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync();
    plex.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  }
  await plex.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(Uint8List.fromList(icons.readAsBytesSync()).buffer)));
    await l.load();
  }
}

class FakeWorkCost extends WorkCostNotifier {
  @override
  Future<WorkCostState> build() async => WorkCostState(
        items: const [
          RecurringCost('1', 'بنزين', CostCategory.fuel, 28, CostFrequency.perWorkDay),
          RecurringCost('2', 'قهوة الصباح', CostCategory.coffee, 14, CostFrequency.perWorkDay),
          RecurringCost('3', 'غداء', CostCategory.meals, 120, CostFrequency.perWeek),
          RecurringCost('4', 'موقف الشركة', CostCategory.parking, 150, CostFrequency.perMonth),
          RecurringCost('5', 'زي العمل', CostCategory.clothes, 900, CostFrequency.perYear),
        ],
        entries: [CostEntry('6', fixedNow.subtract(const Duration(days: 3)), CostCategory.other, 85, 'غسيل السيارة')],
        commuteMinutes: 70,
      );
  @override
  Future<void> save(WorkCostState v) async => state = AsyncData(v);
}

class FakeLab extends LabNotifier {
  @override
  Future<LabState> build() async => const LabState(
        scenarios: [
          CareerScenario(name: 'المسار الحالي', basic: 9000, allowances: 3000, raisePct: 3, promotionEvery: 4, promotionPct: 10),
          CareerScenario(name: 'تخصص جديد', basic: 9000, allowances: 3000, raisePct: 5, promotionEvery: 3, promotionPct: 15),
        ],
        offers: [
          JobOffer('وظيفتي الحالية', {
            Criterion.basic: 9000, Criterion.allowances: 3000, Criterion.weeklyHours: 48, Criterion.workDays: 6,
            Criterion.leaveDays: 21, Criterion.medical: 1, Criterion.commute: 600, Criterion.distance: 35,
            Criterion.growth: 2, Criterion.balance: 2,
          }),
          JobOffer('عرض شركة الطاقة', {
            Criterion.basic: 10500, Criterion.allowances: 2500, Criterion.bonus: 12000, Criterion.weeklyHours: 40,
            Criterion.workDays: 5, Criterion.leaveDays: 30, Criterion.medical: 2, Criterion.commute: 400,
            Criterion.distance: 15, Criterion.growth: 4, Criterion.balance: 4,
          }),
        ],
      );
  @override
  Future<void> save(LabState v) async => state = AsyncData(v);
}

class FakeLife extends LifeNotifier {
  @override
  Future<LifeState> build() async {
    // غدًا مناوبة مسائية 3–11 → موعد الساعة 4:30 يتعارض
    final t = today.add(const Duration(days: 1));
    return LifeState(events: [
      PersonalEvent(id: '1', title: 'موعد طبيب الأسنان', kind: EventKind.appointment, start: t.add(const Duration(hours: 16, minutes: 30)),
          end: t.add(const Duration(hours: 17, minutes: 30))),
      PersonalEvent(id: '2', title: 'زواج ابن العم', kind: EventKind.family, start: today.add(const Duration(days: 4, hours: 20)),
          end: today.add(const Duration(days: 4, hours: 23))),
      PersonalEvent(id: '3', title: 'تجديد رخصة القيادة', kind: EventKind.task, start: today.add(const Duration(days: 3)),
          end: today.add(const Duration(days: 3)), allDay: true),
      PersonalEvent(id: '4', title: 'رحلة العلا', kind: EventKind.vacation, start: today.add(const Duration(days: 9)),
          end: today.add(const Duration(days: 11)), allDay: true),
    ]);
  }

  @override
  Future<void> save(LifeState v) async => state = AsyncData(v);
}

class FakeGoals extends GoalsNotifier {
  @override
  Future<GoalsState> build() async => GoalsState(goals: [
        Goal(
          id: 'g1',
          title: 'شهادة PMP',
          type: GoalType.certificate,
          created: today.subtract(const Duration(days: 60)),
          target: today.add(const Duration(days: 45)),
          milestones: const [Milestone('التسجيل في الدورة', done: true), Milestone('إكمال 35 ساعة', done: true), Milestone('اجتياز الاختبار')],
        ),
        Goal(
          id: 'g2',
          title: 'صندوق الطوارئ',
          type: GoalType.saving,
          created: today.subtract(const Duration(days: 120)),
          targetValue: 20000,
          startValue: 5000,
        ),
        Goal(
          id: 'g3',
          title: 'الترقية لمشرف وردية',
          type: GoalType.promotion,
          created: today.subtract(const Duration(days: 400)),
          achievedAt: today.subtract(const Duration(days: 30)),
        ),
      ]);
  @override
  Future<void> save(GoalsState v) async => state = AsyncData(v);
}

class FakeJournal extends JournalNotifier {
  @override
  Future<List<JournalEntry>> build() async => [
        JournalEntry(id: 1, day: today, category: JournalCategory.achievement, title: 'إنهاء صيانة الضاغط قبل الموعد',
            body: 'أنهينا الصيانة الوقائية للضاغط رقم 3 قبل الموعد بيومين بدون توقف للإنتاج.', mood: 5),
        JournalEntry(id: 2, day: today.subtract(const Duration(days: 1)), category: JournalCategory.meeting, title: 'اجتماع السلامة الأسبوعي',
            body: 'مراجعة حوادث الشهر وخطة التدريب على الإخلاء.', mood: 3,
            attachments: const [JournalAttachment('a', 'محضر.pdf', 'pdf')]),
        JournalEntry(id: 3, day: today.subtract(const Duration(days: 20)), category: JournalCategory.idea, title: 'مقترح جدولة الإجازات',
            body: 'توزيع الإجازات على الفرق بحيث لا تقل أي وردية عن 80%.'),
      ];
}

class FakeAssistant extends AssistantNotifier {
  @override
  Future<AssistantState> build() async => const AssistantState();
  @override
  Future<void> save(AssistantState v) async => state = AsyncData(v);
}

class FakeGeoSettings extends GeoSettingsNotifier {
  FakeGeoSettings(this.on);
  final bool on;
  @override
  Future<GeoSettings> build() async =>
      GeoSettings(enabled: on, place: Workplace.square(const GeoPoint(24.7136, 46.6753), 120, name: 'المصنع — البوابة 3'));
  @override
  Future<void> save(GeoSettings v) async => state = AsyncData(v);
}

class FakeGeoState extends GeoStateNotifier {
  FakeGeoState(this.away);
  final bool away;
  @override
  Future<GeoState> build() async => away ? GeoState(pendingExit: fixedNow.subtract(const Duration(minutes: 12))) : const GeoState();
  @override
  Future<void> save(GeoState v) async => state = AsyncData(v);
}

class FakeEventsPrefs extends EventsPrefsNotifier {
  @override
  Future<EventsPrefs> build() async => const EventsPrefs(
        followed: ['leap-2027', 'hci-2027'],
        changes: [EventChange('leap-2027', 'مؤتمر ليب التقني LEAP 2027', ChangeType.dates, 'مثال توضيحي لشكل التنبيه في لقطة الاختبار')],
        changesSeen: false,
      );
  @override
  Future<void> save(EventsPrefs v) async => state = AsyncData(v);
}

class FakeGeoLog extends GeoLogNotifier {
  @override
  Future<GeoLog> build() async => const GeoLog();
}

Widget app(Widget home, {required bool dark, int variant = 0}) {
  // variant 3 = وضع الإمارات، 4 = وضع قطر
  activeCountry = variant == 3 ? uae : (variant == 4 ? qatar : (variant == 5 ? bahrain : saudiArabia));
  return _app(home, dark: dark, variant: variant);
}

Widget _app(Widget home, {required bool dark, int variant = 0}) => ProviderScope(
      overrides: [
        profileProvider.overrideWith(FakeProfile.new),
        attendanceProvider.overrideWith(FakeAttendance.new),
        prefsProvider.overrideWith(() => FakePrefs(variant == 1
            ? Prefs(themeMode: dark ? 0 : 1, hideHome: true, homeOrder: const ['tip', 'week', 'pay', 'next'], homeHidden: const ['next'])
            : Prefs(themeMode: dark ? 0 : 1, country: activeCountry.code, cityIndex: cityIndexByName(activeCountry.defaultCity)))),
        salaryProvider.overrideWith(() => FakeSalary(variant)),
        leavesProvider.overrideWith(FakeLeaves.new),
        plannerProvider.overrideWith(FakePlanner.new),
        vaultProvider.overrideWith(FakeVault.new),
        clockProvider.overrideWith((ref) => Stream.value(fixedNow)),
        notificationSyncProvider.overrideWith((ref) async => 0),
        liveNotificationProvider.overrideWith((ref) async {}),
        sleepProvider.overrideWith(FakeSleep.new),
        readyProvider.overrideWith(FakeReady.new),
        uiProvider.overrideWith(FakeUi.new),
        workCostProvider.overrideWith(FakeWorkCost.new),
        labProvider.overrideWith(FakeLab.new),
        lifeProvider.overrideWith(FakeLife.new),
        goalsProvider.overrideWith(FakeGoals.new),
        journalProvider.overrideWith(FakeJournal.new),
        assistantStateProvider.overrideWith(FakeAssistant.new),
        geoSettingsProvider.overrideWith(() => FakeGeoSettings(variant == 2)),
        geoStateProvider.overrideWith(() => FakeGeoState(variant == 2)),
        geoLogProvider.overrideWith(FakeGeoLog.new),
        eventsPrefsProvider.overrideWith(FakeEventsPrefs.new),
        bundledEventsProvider.overrideWith((ref) async => EventsPack.parse(File('assets/events/${activeCountry.code.toLowerCase()}.json').readAsStringSync())),
        eventsAgentProvider.overrideWith((ref) {}),
        marketDataProvider.overrideWith((ref) async => MarketData(GoldPrice(455.20, fixedNow.subtract(const Duration(minutes: 5))), fixedNow)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark ? Palette.darkPalette : Palette.lightPalette),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );

final rightsPack = RightsPack.parse(File('assets/rights/sa.json').readAsStringSync());
final rightsPackAe = RightsPack.parse(File('assets/rights/ae.json').readAsStringSync());
final rightsPackQa = RightsPack.parse(File('assets/rights/qa.json').readAsStringSync());

void main() {
  setUpAll(loadFonts);
  OfficialTimetable.ae = OfficialTimetable.parse(File('assets/prayer/ae.json').readAsStringSync());
  if (File('assets/prayer/qa.json').existsSync()) {
    OfficialTimetable.qa = OfficialTimetable.parse(File('assets/prayer/qa.json').readAsStringSync());
  }

  final screens = <String, (Widget, double)>{
    '01_home': (const Shell(), 844),
    '02_schedule': (const Scaffold(body: ScheduleScreen()), 1000),
    '03_salary': (const Scaffold(body: SalaryScreen()), 1250),
    '04_journey': (const JourneyScreen(standalone: true), 1050),
    '05_welcome': (const WelcomeScreen(), 844),
    '06_setup': (const SetupScreen(), 844),
    '07_leaves': (const LeavesScreen(), 1250),
    '08_vault': (const VaultScreen(), 844),
    '09_markets': (const MarketsScreen(), 1500),
    '10_prayer': (const PrayerScreen(), 1000),
    '11_planner': (const PlannerScreen(), 900),
    '12_settings': (const SettingsScreen(), 1500),
    '13_paywall': (const PaywallScreen(), 900),
    '14_live': (const LiveScreen(), 1250),
    '15_ready': (const ReadyScreen(), 1250),
    '16_sleep': (const SleepScreen(), 1400),
    '17_attendance_log': (const AttendanceLogScreen(), 1000),
    '18_life_hub': (const Scaffold(body: LifeHub()), 900),
    '19_more_hub': (const Scaffold(body: MoreHub()), 1500),
    '20_home_customize': (const HomeCustomizeScreen(), 844),
    '21_home_hidden_money': (const Shell(), 1100),
    '22_work_cost': (const WorkCostScreen(), 2300),
    '23_lab': (const LabScreen(), 900),
    '24_career': (const CareerScreen(), 1500),
    '25_offers': (const OffersScreen(), 1500),
    '26_savings': (const SavingsScreen(), 1400),
    '27_overtime': (const OvertimeScreen(), 1400),
    '28_retirement': (const RetirementScreen(), 1500),
    '29_life': (const LifeScreen(), 2000),
    '30_balance': (const BalanceScreen(), 1700),
    '31_goals': (const GoalsScreen(), 1300),
    '32_journal': (const JournalScreen(), 1100),
    '33_assistant': (const AssistantScreen(), 1700),
    '34_life_hub_v2': (const Scaffold(body: LifeHub()), 1300),
    '35_rights': (const RightsScreen(), 1500),
    '36_rights_eos': (Builder(builder: (_) => RightTopicScreen(pack: rightsPack, topic: rightsPack.topics.firstWhere((t) => t.id == 'eos'))), 1500),
    '37_rights_holidays': (Builder(builder: (_) => RightTopicScreen(pack: rightsPack, topic: rightsPack.topics.firstWhere((t) => t.id == 'holidays'))), 900),
    '38_share_story': (const ShareStudioScreen(), 1700),
    '39_share_prism': (const ShareStudioScreen(initial: CardKind.anniversary, initialStyle: CardStyle.prism, initialSize: CardSize.square), 1500),
    '40_journey_cinematic': (const CinematicJourney(), 844),
    '41_home_geo_away': (const Shell(), 900),
    '42_privacy': (const PrivacyScreen(), 2700),
    '43_events': (const EventsScreen(), 2300),
    '44_ae_salary': (const Scaffold(body: SalaryScreen()), 1300),
    '45_ae_rights': (const RightsScreen(), 1500),
    '46_ae_rights_eos': (Builder(builder: (_) => RightTopicScreen(pack: rightsPackAe, topic: rightsPackAe.topics.firstWhere((t) => t.id == 'eos'))), 1500),
    '47_ae_schedule': (const Scaffold(body: ScheduleScreen()), 1300),
    '48_ae_events': (const EventsScreen(), 1900),
    '49_ae_prayer': (const PrayerScreen(), 1000),
    '50_qa_salary': (const Scaffold(body: SalaryScreen()), 1300),
    '51_qa_rights': (const RightsScreen(), 1500),
    '52_qa_rights_overtime': (Builder(builder: (_) => RightTopicScreen(pack: rightsPackQa, topic: rightsPackQa.topics.firstWhere((t) => t.id == 'overtime'))), 1700),
    '53_qa_schedule': (const Scaffold(body: ScheduleScreen()), 1300),
    '54_qa_events': (const EventsScreen(), 1700),
    '55_qa_prayer': (const PrayerScreen(), 1000),
    '56_bh_salary': (const Scaffold(body: SalaryScreen()), 1300),
    '57_bh_rights': (const RightsScreen(), 1500),
    '58_bh_schedule': (const Scaffold(body: ScheduleScreen()), 1300),
    '59_bh_events': (const EventsScreen(), 1300),
    '60_bh_prayer': (const PrayerScreen(), 900),
  };

  for (final dark in [true, false]) {
    for (final e in screens.entries) {
      final name = '${e.key}_${dark ? 'dark' : 'light'}';
      testWidgets(name, (tester) async {
        tester.view.physicalSize = Size(390 * 2, e.value.$2 * 2);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(e.value.$1, dark: dark, variant: e.key == '21_home_hidden_money' ? 1 : (e.key == '41_home_geo_away' ? 2 : (e.key.contains('_ae_') ? 3 : (e.key.contains('_qa_') ? 4 : (e.key.contains('_bh_') ? 5 : 0))))));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
