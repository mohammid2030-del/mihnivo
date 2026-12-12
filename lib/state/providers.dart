import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/cities.dart';
import '../data/models.dart';
import '../domain/payroll.dart';

/// قاعدة البيانات (تُفتح مرة واحدة).
final databaseProvider = FutureProvider<AppDatabase>((ref) => AppDatabase.open());

/// ساعة تتحدث كل ثانية للعدادات.
final clockProvider = StreamProvider<DateTime>(
  (ref) => Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now()),
);

DateTime watchNow(WidgetRef ref) => ref.watch(clockProvider).valueOrNull ?? DateTime.now();

// ---------------- الملف الشخصي ----------------

class ProfileNotifier extends AsyncNotifier<Profile> {
  @override
  Future<Profile> build() async {
    final db = await ref.watch(databaseProvider.future);
    return db.loadProfile();
  }

  Future<void> save(String name, WorkPattern pattern) async {
    final db = await ref.read(databaseProvider.future);
    await db.saveProfile(name, pattern);
    state = AsyncData(Profile(name: name, pattern: pattern));
  }

  Future<void> wipeAll() async {
    final db = await ref.read(databaseProvider.future);
    await db.wipe();
    ref.invalidate(attendanceProvider);
    ref.invalidate(prefsProvider);
    ref.invalidate(salaryProvider);
    state = const AsyncData(Profile(name: ''));
  }
}

final profileProvider = AsyncNotifierProvider<ProfileNotifier, Profile>(ProfileNotifier.new);

// ---------------- الحضور ----------------

class AttendanceNotifier extends AsyncNotifier<List<AttendanceRecord>> {
  @override
  Future<List<AttendanceRecord>> build() async {
    final db = await ref.watch(databaseProvider.future);
    return db.attendanceSince(DateTime.now().subtract(const Duration(days: 90)));
  }

  AttendanceRecord? get openRecord {
    for (final r in state.valueOrNull ?? const <AttendanceRecord>[]) {
      if (r.isOpen) return r;
    }
    return null;
  }

  Future<void> toggle() async {
    final db = await ref.read(databaseProvider.future);
    final open = openRecord;
    final now = DateTime.now();
    if (open == null) {
      await db.checkIn(now);
    } else {
      await db.checkOut(open.id, now);
    }
    ref.invalidateSelf();
    await future;
  }

  Future<void> remove(int id) async {
    final db = await ref.read(databaseProvider.future);
    await db.deleteRecord(id);
    ref.invalidateSelf();
    await future;
  }
}

final attendanceProvider =
    AsyncNotifierProvider<AttendanceNotifier, List<AttendanceRecord>>(AttendanceNotifier.new);

// ---------------- التفضيلات ----------------

class Prefs {
  final int cityIndex;
  final bool notifyShift;
  final bool notifyPrayer;
  final int shiftLeadMinutes;
  const Prefs({this.cityIndex = 0, this.notifyShift = true, this.notifyPrayer = true, this.shiftLeadMinutes = 30});

  City get city => cities[cityIndex.clamp(0, cities.length - 1)];

  Prefs copyWith({int? cityIndex, bool? notifyShift, bool? notifyPrayer, int? shiftLeadMinutes}) => Prefs(
        cityIndex: cityIndex ?? this.cityIndex,
        notifyShift: notifyShift ?? this.notifyShift,
        notifyPrayer: notifyPrayer ?? this.notifyPrayer,
        shiftLeadMinutes: shiftLeadMinutes ?? this.shiftLeadMinutes,
      );

  Map<String, dynamic> toJson() =>
      {'city': cityIndex, 'shift': notifyShift, 'prayer': notifyPrayer, 'lead': shiftLeadMinutes};

  factory Prefs.fromJson(Map<String, dynamic> j) => Prefs(
        cityIndex: j['city'] as int? ?? 0,
        notifyShift: j['shift'] as bool? ?? true,
        notifyPrayer: j['prayer'] as bool? ?? true,
        shiftLeadMinutes: j['lead'] as int? ?? 30,
      );
}

class PrefsNotifier extends AsyncNotifier<Prefs> {
  @override
  Future<Prefs> build() async {
    final db = await ref.watch(databaseProvider.future);
    final raw = await db.getSetting('prefs');
    return raw == null ? const Prefs() : Prefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> update(Prefs p) async {
    final db = await ref.read(databaseProvider.future);
    await db.setSetting('prefs', jsonEncode(p.toJson()));
    state = AsyncData(p);
  }
}

final prefsProvider = AsyncNotifierProvider<PrefsNotifier, Prefs>(PrefsNotifier.new);

// ---------------- الراتب ----------------

class SalaryState {
  final SalaryConfig? config;
  final Map<String, double> received; // 'YYYY-MM' -> المبلغ المستلم
  const SalaryState(this.config, this.received);
}

class SalaryNotifier extends AsyncNotifier<SalaryState> {
  @override
  Future<SalaryState> build() async {
    final db = await ref.watch(databaseProvider.future);
    final raw = await db.getSetting('salary');
    final rec = await db.getSetting('received');
    return SalaryState(
      raw == null ? null : SalaryConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>),
      rec == null
          ? {}
          : (jsonDecode(rec) as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toDouble())),
    );
  }

  Future<void> saveConfig(SalaryConfig c) async {
    final db = await ref.read(databaseProvider.future);
    await db.setSetting('salary', jsonEncode(c.toJson()));
    state = AsyncData(SalaryState(c, state.valueOrNull?.received ?? {}));
  }

  Future<void> setReceived(String month, double amount) async {
    final db = await ref.read(databaseProvider.future);
    final map = {...?state.valueOrNull?.received, month: amount};
    await db.setSetting('received', jsonEncode(map));
    state = AsyncData(SalaryState(state.valueOrNull?.config, map));
  }
}

final salaryProvider = AsyncNotifierProvider<SalaryNotifier, SalaryState>(SalaryNotifier.new);
