import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/country.dart';
import 'core/theme.dart';
import 'domain/prayer.dart';
import 'features/lock_screen.dart';
import 'features/onboarding/welcome_screen.dart';
import 'features/shell.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // جدول مواقيت الصلاة الرسمي للإمارات (الهيئة العامة للشؤون الإسلامية والأوقاف والزكاة)
  for (final cc in OfficialTimetable.officialOnly) {
    try {
      OfficialTimetable.loaded[cc] = OfficialTimetable.parse(await rootBundle.loadString('assets/prayer/${cc.toLowerCase()}.json'));
    } catch (_) {}
  }
  runApp(const ProviderScope(child: MihnivoApp()));
}

class MihnivoApp extends ConsumerWidget {
  const MihnivoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    activeCountry = prefs.countryInfo; // العملة والقواعد المعروضة في كل الشاشات
    return MaterialApp(
      title: 'مهنيفو',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Palette.lightPalette),
      darkTheme: buildTheme(Palette.darkPalette),
      themeMode: prefs.flutterThemeMode,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: KeyedSubtree(
        key: ValueKey(prefs.country), // تغيير الدولة يعيد بناء الواجهة بعملتها وقواعدها
        child: profile.when(
        data: (p) => p.pattern == null ? const WelcomeScreen() : const LockGate(child: Shell()),
        loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (e, _) => Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('تعذّر فتح البيانات:\n$e', textAlign: TextAlign.center),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
