import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cities.dart';
import '../data/database.dart';
import '../data/extra_models.dart';
import '../data/models.dart';
import '../domain/payroll.dart';

/// قاعدة البيانات (تُفتح مرة واحدة).
final databaseProvider = FutureProvider<AppDatabase>((ref) => AppDatabase.open());

/// ساعة تتحدث كل ثانية للعدادات.
final clockProvider = StreamProvider<DateTime>(
  (ref) => Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now()),
);

DateTime watchNow(WidgetRef ref) => ref.watch(clockProvider).valueOrNull ?? DateTime.now();

/// مخزن JSON عام فوق جدول الإعدادات.
abstract class JsonNotifier<T> extends AsyncNotifier<T> {
  String get key;
  T get empty;
  T fromJson(Map<String, dynamic> j);
  Map<String, dynamic> toJson(T v);

  @override
  Future<T> build() async {
    final db = await ref.watch(databaseProvider.future);
    final raw = await db.getSetting(key);
    return raw == null ? empty : fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> save(T v) async {
    final db = await ref.read(databaseProvider.future);
    await db.setSetting(key, jsonEncode(toJson(v)));
    state = AsyncData(v);
  }

  T get current => state.valueOrNull ?? empty;
}

// ---------------- الملف الشخصي ----------------

class ProfileNotifier extends AsyncNotifier<Profile> {
  @override
  Future<Profile> build() async {
    final db = await ref.watch(databaseProvider.future);
    return db.loadProfile();
  }

  Future<void> saveProfile(String name, WorkPattern pattern) async {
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
    ref.invalidate(leavesProvider);
    ref.invalidate(plannerProvider);
    ref.invalidate(vaultProvider);
    state = const AsyncData(Profile(name: ''));
  }
}

final profileProvider = AsyncNotifierProvider<ProfileNotifier, Profile>(ProfileNotifier.new);

// ---------------- الحضور ----------------

class AttendanceNotifier extends AsyncNotifier<List<AttendanceRecord>> {
  @override
  Future<List<AttendanceRecord>> build() async {
    final db = await ref.watch(databaseProvider.future);
    return db.attendanceSince(DateTime(DateTime.now().year - 1));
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
}

final attendanceProvider =
    AsyncNotifierProvider<AttendanceNotifier, List<AttendanceRecord>>(AttendanceNotifier.new);

// ---------------- التفضيلات ----------------

class Prefs {
  final int cityIndex;
  final bool notifyShift;
  final bool notifyPrayer;
  final int shiftLeadMinutes;
  final int themeMode; // 0 ليلي، 1 نهاري، 2 تلقائي
  final bool hideHome;
  final bool bioLock;
  const Prefs({
    this.cityIndex = 0,
    this.notifyShift = true,
    this.notifyPrayer = true,
    this.shiftLeadMinutes = 30,
    this.themeMode = 0,
    this.hideHome = false,
    this.bioLock = false,
  });

  City get city => cities[cityIndex.clamp(0, cities.length - 1)];

  ThemeMode get flutterThemeMode => switch (themeMode) {
        1 => ThemeMode.light,
        2 => ThemeMode.system,
        _ => ThemeMode.dark,
      };

  Prefs copyWith({int? cityIndex, bool? notifyShift, bool? notifyPrayer, int? themeMode, bool? hideHome, bool? bioLock}) => Prefs(
        cityIndex: cityIndex ?? this.cityIndex,
        notifyShift: notifyShift ?? this.notifyShift,
        notifyPrayer: notifyPrayer ?? this.notifyPrayer,
        shiftLeadMinutes: shiftLeadMinutes,
        themeMode: themeMode ?? this.themeMode,
        hideHome: hideHome ?? this.hideHome,
        bioLock: bioLock ?? this.bioLock,
      );

  Map<String, dynamic> toJson() => {
        'city': cityIndex,
        'shift': notifyShift,
        'prayer': notifyPrayer,
        'lead': shiftLeadMinutes,
        'theme': themeMode,
        'hide': hideHome,
        'bio': bioLock,
      };

  factory Prefs.fromJson(Map<String, dynamic> j) => Prefs(
        cityIndex: j['city'] as int? ?? 0,
        notifyShift: j['shift'] as bool? ?? true,
        notifyPrayer: j['prayer'] as bool? ?? true,
        shiftLeadMinutes: j['lead'] as int? ?? 30,
        themeMode: j['theme'] as int? ?? 0,
        hideHome: j['hide'] as bool? ?? false,
        bioLock: j['bio'] as bool? ?? false,
      );
}

class PrefsNotifier extends JsonNotifier<Prefs> {
  @override
  String get key => 'prefs';
  @override
  Prefs get empty => const Prefs();
  @override
  Prefs fromJson(Map<String, dynamic> j) => Prefs.fromJson(j);
  @override
  Map<String, dynamic> toJson(Prefs v) => v.toJson();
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
    final map = <String, double>{...?state.valueOrNull?.received, month: amount};
    await db.setSetting('received', jsonEncode(map));
    state = AsyncData(SalaryState(state.valueOrNull?.config, map));
  }
}

final salaryProvider = AsyncNotifierProvider<SalaryNotifier, SalaryState>(SalaryNotifier.new);

// ---------------- الإجازات ----------------

class LeavesNotifier extends JsonNotifier<LeavesState> {
  @override
  String get key => 'leaves';
  @override
  LeavesState get empty => const LeavesState();
  @override
  LeavesState fromJson(Map<String, dynamic> j) => LeavesState.fromJson(j);
  @override
  Map<String, dynamic> toJson(LeavesState v) => v.toJson();

  Future<void> add(LeaveType type, DateTime start, {int days = 0, double hours = 0}) {
    final s = current;
    final id = DateTime.now().millisecondsSinceEpoch;
    return save(LeavesState(
      annualEntitlement: s.annualEntitlement,
      leaves: [...s.leaves, Leave(id: id, type: type, start: start, days: days, hours: hours)],
    ));
  }

  Future<void> remove(int id) {
    final s = current;
    return save(LeavesState(annualEntitlement: s.annualEntitlement, leaves: s.leaves.where((l) => l.id != id).toList()));
  }

  Future<void> setEntitlement(int days) => save(LeavesState(annualEntitlement: days, leaves: current.leaves));
}

final leavesProvider = AsyncNotifierProvider<LeavesNotifier, LeavesState>(LeavesNotifier.new);

// ---------------- مخطط الراتب ----------------

class PlannerNotifier extends JsonNotifier<PlannerState> {
  @override
  String get key => 'planner';
  @override
  PlannerState get empty => const PlannerState();
  @override
  PlannerState fromJson(Map<String, dynamic> j) => PlannerState.fromJson(j);
  @override
  Map<String, dynamic> toJson(PlannerState v) => v.toJson();
}

final plannerProvider = AsyncNotifierProvider<PlannerNotifier, PlannerState>(PlannerNotifier.new);

// ---------------- الخزنة ----------------

class VaultIndex {
  final List<VaultDoc> docs;
  const VaultIndex(this.docs);
}

class VaultNotifier extends JsonNotifier<VaultIndex> {
  @override
  String get key => 'vault';
  @override
  VaultIndex get empty => const VaultIndex([]);
  @override
  VaultIndex fromJson(Map<String, dynamic> j) =>
      VaultIndex((j['docs'] as List? ?? []).map((e) => VaultDoc.fromJson(e as Map<String, dynamic>)).toList());
  @override
  Map<String, dynamic> toJson(VaultIndex v) => {'docs': v.docs.map((d) => d.toJson()).toList()};
}

final vaultProvider = AsyncNotifierProvider<VaultNotifier, VaultIndex>(VaultNotifier.new);
