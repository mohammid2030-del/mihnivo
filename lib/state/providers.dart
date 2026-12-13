import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cities.dart';
import '../data/database.dart';
import '../data/extra_models.dart';
import '../data/models.dart';
import '../domain/assistant.dart';
import '../domain/attendance_guard.dart';
import '../domain/deposits.dart';
import '../domain/balance.dart';
import '../domain/geo.dart';
import '../domain/goals.dart';
import '../domain/journal.dart';
import '../domain/lab.dart';
import '../domain/life.dart';
import '../domain/payroll.dart';
import '../domain/ready.dart';
import '../domain/work_cost.dart';
import '../core/country.dart';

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
    await db.destroy();
    ref.invalidate(databaseProvider); // تُفتح قاعدة جديدة فارغة بمفتاح جديد
    ref.invalidate(attendanceProvider);
    ref.invalidate(prefsProvider);
    ref.invalidate(salaryProvider);
    ref.invalidate(leavesProvider);
    ref.invalidate(plannerProvider);
    ref.invalidate(vaultProvider);
    ref.invalidate(sleepProvider);
    ref.invalidate(readyProvider);
    ref.invalidate(uiProvider);
    ref.invalidate(workCostProvider);
    ref.invalidate(labProvider);
    ref.invalidate(lifeProvider);
    ref.invalidate(goalsProvider);
    ref.invalidate(assistantStateProvider);
    ref.invalidate(journalProvider);
    ref.invalidate(geoSettingsProvider);
    ref.invalidate(geoStateProvider);
    ref.invalidate(geoLogProvider);
    ref.invalidate(attendanceAuditProvider);
    ref.invalidate(depositsProvider);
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

  bool _busy = false;

  String _t(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  }

  String _d(DateTime t) => '${t.day}/${t.month}';

  Future<void> _audit(String action, String text) async {
    try {
      final n = ref.read(attendanceAuditProvider.notifier);
      final cur = await ref.read(attendanceAuditProvider.future);
      await n.save(cur.add(AuditEntry(DateTime.now(), action, text)));
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function(AppDatabase db) op) async {
    if (_busy) return; // يمنع الضغط المزدوج
    _busy = true;
    try {
      final db = await ref.read(databaseProvider.future);
      await op(db);
      ref.invalidateSelf();
      await future;
    } finally {
      _busy = false;
    }
  }

  /// يسجل الحضور، أو الانصراف إذا كان هناك حضور مفتوح. يعيد السجل المُغلق عند الانصراف.
  Future<AttendanceRecord?> toggle({String? reason}) async {
    final open = openRecord;
    final now = DateTime.now();
    await _run((db) async {
      if (open == null) {
        await db.checkIn(now);
      } else {
        await db.checkOut(open.id, now);
      }
    });
    await _audit(open == null ? 'in' : (reason != null ? 'early' : 'out'),
        open == null ? 'حضور ${_t(now)}' : 'انصراف ${_t(now)}${reason != null ? ' (مبكر: $reason)' : ''}');
    if (open == null) return null;
    for (final r in state.valueOrNull ?? const <AttendanceRecord>[]) {
      if (r.id == open.id) return r;
    }
    return null;
  }

  Future<void> checkOutAt(int id, DateTime at, {String? via}) async {
    await _run((db) => db.checkOut(id, at));
    await _audit(via == 'geo' ? 'geo' : 'out', 'انصراف ${_t(at)}${via == 'geo' ? ' (تلقائي بالموقع)' : ''}');
  }

  Future<void> checkInAt(DateTime at, {bool extra = false, String source = 'manual'}) async {
    await _run((db) => db.checkIn(at, extra: extra, source: source));
    await _audit(source == 'geo' ? 'geo' : 'in', '${extra ? 'بدء عمل إضافي' : 'حضور'} ${_t(at)}${source == 'geo' ? ' (تلقائي بالموقع)' : ''}');
  }

  /// تراجع عن انصراف خلال المهلة: يعود الحضور مفتوحًا كأن شيئًا لم يكن.
  Future<void> undoCheckout(AttendanceRecord r) async {
    if (r.checkOut == null) return;
    await _run((db) async => db.reopen(r.id));
    await _audit('undo', 'تراجع عن انصراف ${_t(r.checkOut!)} — عاد الحضور مفتوحًا');
  }

  /// إكمال نفس الدوام: يُعاد فتح السجل وتُحسب الفترة بين الانصراف والعودة استراحة.
  Future<void> resume(AttendanceRecord r, DateTime now) async {
    if (r.checkOut == null) return;
    final out = r.checkOut!;
    await _run((db) async => db.reopen(r.id, breakFrom: out, breakTo: now));
    await _audit('resume', 'إكمال الدوام ${_t(now)} — الفترة ${_t(out)} إلى ${_t(now)} استراحة');
  }
  Future<void> addBreakRange(int id, DateTime from, DateTime to) => _run((db) => db.addBreak(id, from, to));
  Future<void> reopen(int id, {DateTime? breakFrom, DateTime? breakTo}) => _run((db) => db.reopen(id, breakFrom: breakFrom, breakTo: breakTo));
  Future<void> setExtra(int id, bool v) => _run((db) => db.setExtra(id, v));
  Future<void> startBreak() async {
    final open = openRecord;
    if (open != null) await _run((db) => db.startBreak(open.id, DateTime.now()));
  }

  Future<void> endBreak() async {
    final open = openRecord;
    if (open != null) await _run((db) => db.endBreak(open.id, DateTime.now()));
  }

  Future<void> edit(int id, DateTime checkIn, DateTime? checkOut) async {
    AttendanceRecord? old;
    for (final r in state.valueOrNull ?? const <AttendanceRecord>[]) {
      if (r.id == id) old = r;
    }
    await _run((db) => db.updateRecord(id, checkIn, checkOut));
    String part(String label, DateTime? a, DateTime? b) =>
        a == b ? '' : '$label من ${a == null ? 'مفتوح' : _t(a)} إلى ${b == null ? 'مفتوح' : _t(b)}. ';
    final diff = old == null ? '' : part('الحضور', old.checkIn, checkIn) + part('الانصراف', old.checkOut, checkOut);
    await _audit('edit', 'تعديل يدوي ليوم ${_d(checkIn)}: ${diff.isEmpty ? 'بدون تغيير في الأوقات' : diff.trim()}');
  }

  Future<void> addManual(DateTime checkIn, DateTime checkOut) async {
    await _run((db) => db.addManual(checkIn, checkOut));
    await _audit('add', 'إضافة يدوية ليوم ${_d(checkIn)}: ${_t(checkIn)} – ${_t(checkOut)}');
  }

  Future<void> remove(int id) async {
    AttendanceRecord? old;
    for (final r in state.valueOrNull ?? const <AttendanceRecord>[]) {
      if (r.id == id) old = r;
    }
    await _run((db) => db.deleteRecord(id));
    if (old != null) {
      await _audit('delete',
          'حذف سجل ${_d(old.checkIn)}: ${_t(old.checkIn)} – ${old.checkOut == null ? 'مفتوح' : _t(old.checkOut!)}');
    }
  }
}

final attendanceProvider =
    AsyncNotifierProvider<AttendanceNotifier, List<AttendanceRecord>>(AttendanceNotifier.new);

// ---------------- النوم ----------------

class SleepNotifier extends AsyncNotifier<List<SleepRecord>> {
  @override
  Future<List<SleepRecord>> build() async {
    final db = await ref.watch(databaseProvider.future);
    return db.sleepSince(DateTime.now().subtract(const Duration(days: 90)));
  }

  Future<void> add(DateTime start, DateTime end) async {
    final db = await ref.read(databaseProvider.future);
    await db.addSleep(start, end);
    ref.invalidateSelf();
  }

  Future<void> remove(int id) async {
    final db = await ref.read(databaseProvider.future);
    await db.deleteSleep(id);
    ref.invalidateSelf();
  }
}

final sleepProvider = AsyncNotifierProvider<SleepNotifier, List<SleepRecord>>(SleepNotifier.new);

// ---------------- استعد لدوامك ----------------

class ReadyNotifier extends JsonNotifier<ReadyConfig> {
  @override
  String get key => 'ready';
  @override
  ReadyConfig get empty => const ReadyConfig();
  @override
  ReadyConfig fromJson(Map<String, dynamic> j) => ReadyConfig.fromJson(j);
  @override
  Map<String, dynamic> toJson(ReadyConfig v) => v.toJson();
}

final readyProvider = AsyncNotifierProvider<ReadyNotifier, ReadyConfig>(ReadyNotifier.new);

// ---------------- المفضلة وآخر المستخدم ----------------

class UiState {
  final List<String> favorites;
  final List<String> recent;
  const UiState({this.favorites = const [], this.recent = const []});
}

class UiNotifier extends JsonNotifier<UiState> {
  @override
  String get key => 'ui';
  @override
  UiState get empty => const UiState();
  @override
  UiState fromJson(Map<String, dynamic> j) => UiState(
        favorites: (j['f'] as List? ?? []).cast<String>(),
        recent: (j['r'] as List? ?? []).cast<String>(),
      );
  @override
  Map<String, dynamic> toJson(UiState v) => {'f': v.favorites, 'r': v.recent};

  Future<void> toggleFavorite(String id) {
    final s = current;
    final f = s.favorites.contains(id) ? (s.favorites.where((x) => x != id).toList()) : [...s.favorites, id];
    return save(UiState(favorites: f, recent: s.recent));
  }

  Future<void> opened(String id) {
    final s = current;
    final r = [id, ...s.recent.where((x) => x != id)].take(6).toList();
    return save(UiState(favorites: s.favorites, recent: r));
  }
}

final uiProvider = AsyncNotifierProvider<UiNotifier, UiState>(UiNotifier.new);

// ---------------- التفضيلات ----------------

class Prefs {
  final int cityIndex;
  final bool notifyShift;
  final bool notifyPrayer;
  final int shiftLeadMinutes;
  final int themeMode; // 0 ليلي، 1 نهاري، 2 تلقائي
  final bool hideHome; // وضع الخصوصية: إخفاء المبالغ
  final bool bioLock;
  final bool privacyPreview; // حماية المعاينة في التطبيقات الحديثة
  final List<String> homeOrder; // ترتيب بطاقات الرئيسية
  final List<String> homeHidden; // البطاقات المخفية
  final bool journalLock; // قفل اليوميات بالبصمة
  final int contractEndMs; // تاريخ انتهاء عقد العمل (0 = غير محدد)
  final List<String> hiddenOccasions; // أنواع المناسبات المخفية من التقويم
  final String country; // رمز الدولة: SA أو AE
  const Prefs({
    this.cityIndex = 0,
    this.notifyShift = true,
    this.notifyPrayer = true,
    this.shiftLeadMinutes = 30,
    this.themeMode = 0,
    this.hideHome = false,
    this.bioLock = false,
    this.privacyPreview = true,
    this.homeOrder = const ['pay', 'next', 'week', 'tip'],
    this.homeHidden = const [],
    this.journalLock = false,
    this.contractEndMs = 0,
    this.hiddenOccasions = const [],
    this.country = 'SA',
  });

  Country get countryInfo => countryByCode(country);

  DateTime? get contractEnd => contractEndMs == 0 ? null : DateTime.fromMillisecondsSinceEpoch(contractEndMs);

  City get city => cities[cityIndex.clamp(0, cities.length - 1)];

  ThemeMode get flutterThemeMode => switch (themeMode) {
        1 => ThemeMode.light,
        2 => ThemeMode.system,
        _ => ThemeMode.dark,
      };

  Prefs copyWith({
    int? cityIndex,
    bool? notifyShift,
    bool? notifyPrayer,
    int? themeMode,
    bool? hideHome,
    bool? bioLock,
    bool? privacyPreview,
    List<String>? homeOrder,
    List<String>? homeHidden,
    bool? journalLock,
    int? contractEndMs,
    List<String>? hiddenOccasions,
    String? country,
  }) =>
      Prefs(
        cityIndex: cityIndex ?? this.cityIndex,
        notifyShift: notifyShift ?? this.notifyShift,
        notifyPrayer: notifyPrayer ?? this.notifyPrayer,
        shiftLeadMinutes: shiftLeadMinutes,
        themeMode: themeMode ?? this.themeMode,
        hideHome: hideHome ?? this.hideHome,
        bioLock: bioLock ?? this.bioLock,
        privacyPreview: privacyPreview ?? this.privacyPreview,
        homeOrder: homeOrder ?? this.homeOrder,
        homeHidden: homeHidden ?? this.homeHidden,
        journalLock: journalLock ?? this.journalLock,
        contractEndMs: contractEndMs ?? this.contractEndMs,
        hiddenOccasions: hiddenOccasions ?? this.hiddenOccasions,
        country: country ?? this.country,
      );

  Map<String, dynamic> toJson() => {
        'city': cityIndex,
        'shift': notifyShift,
        'prayer': notifyPrayer,
        'lead': shiftLeadMinutes,
        'theme': themeMode,
        'hide': hideHome,
        'bio': bioLock,
        'pp': privacyPreview,
        'ho': homeOrder,
        'hh': homeHidden,
        'jl': journalLock,
        'ce': contractEndMs,
        'ho2': hiddenOccasions,
        'cc': country,
      };

  factory Prefs.fromJson(Map<String, dynamic> j) => Prefs(
        cityIndex: j['city'] as int? ?? 0,
        notifyShift: j['shift'] as bool? ?? true,
        notifyPrayer: j['prayer'] as bool? ?? true,
        shiftLeadMinutes: j['lead'] as int? ?? 30,
        themeMode: j['theme'] as int? ?? 0,
        hideHome: j['hide'] as bool? ?? false,
        bioLock: j['bio'] as bool? ?? false,
        privacyPreview: j['pp'] as bool? ?? true,
        homeOrder: _mergeOrder((j['ho'] as List?)?.cast<String>()),
        homeHidden: (j['hh'] as List?)?.cast<String>() ?? const [],
        journalLock: j['jl'] as bool? ?? false,
        contractEndMs: (j['ce'] as num? ?? 0).toInt(),
        hiddenOccasions: (j['ho2'] as List?)?.cast<String>() ?? const [],
        country: j['cc'] as String? ?? 'SA',
      );

  /// يضمن ظهور أي بطاقة جديدة تُضاف في إصدارات لاحقة.
  static List<String> _mergeOrder(List<String>? saved) {
    const all = ['pay', 'next', 'week', 'tip'];
    if (saved == null) return all;
    return [...saved.where(all.contains), ...all.where((x) => !saved.contains(x))];
  }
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

// ---------------- التكلفة الحقيقية للدوام ----------------

class WorkCostNotifier extends JsonNotifier<WorkCostState> {
  @override
  String get key => 'work_cost';
  @override
  WorkCostState get empty => const WorkCostState();
  @override
  WorkCostState fromJson(Map<String, dynamic> j) => WorkCostState.fromJson(j);
  @override
  Map<String, dynamic> toJson(WorkCostState v) => v.toJson();
}

final workCostProvider = AsyncNotifierProvider<WorkCostNotifier, WorkCostState>(WorkCostNotifier.new);

// ---------------- مختبر مهنيفو ----------------

class LabNotifier extends JsonNotifier<LabState> {
  @override
  String get key => 'lab';
  @override
  LabState get empty => const LabState();
  @override
  LabState fromJson(Map<String, dynamic> j) => LabState.fromJson(j);
  @override
  Map<String, dynamic> toJson(LabState v) => v.toJson();
}

final labProvider = AsyncNotifierProvider<LabNotifier, LabState>(LabNotifier.new);

// ---------------- حياتك خارج الدوام ----------------

class LifeNotifier extends JsonNotifier<LifeState> {
  @override
  String get key => 'life';
  @override
  LifeState get empty => const LifeState();
  @override
  LifeState fromJson(Map<String, dynamic> j) => LifeState.fromJson(j);
  @override
  Map<String, dynamic> toJson(LifeState v) => v.toJson();

  Future<void> upsert(PersonalEvent e) {
    final list = [...current.events];
    final i = list.indexWhere((x) => x.id == e.id);
    if (i >= 0) {
      list[i] = e;
    } else {
      list.add(e);
    }
    list.sort((a, b) => a.start.compareTo(b.start));
    return save(LifeState(events: list));
  }

  Future<void> remove(String id) => save(LifeState(events: current.events.where((e) => e.id != id).toList()));
}

final lifeProvider = AsyncNotifierProvider<LifeNotifier, LifeState>(LifeNotifier.new);

// ---------------- الأهداف ----------------

class GoalsNotifier extends JsonNotifier<GoalsState> {
  @override
  String get key => 'goals';
  @override
  GoalsState get empty => const GoalsState();
  @override
  GoalsState fromJson(Map<String, dynamic> j) => GoalsState.fromJson(j);
  @override
  Map<String, dynamic> toJson(GoalsState v) => v.toJson();

  Future<void> upsert(Goal g) {
    final list = [...current.goals];
    final i = list.indexWhere((x) => x.id == g.id);
    if (i >= 0) {
      list[i] = g;
    } else {
      list.add(g);
    }
    return save(GoalsState(goals: list));
  }

  Future<void> remove(String id) => save(GoalsState(goals: current.goals.where((e) => e.id != id).toList()));
}

final goalsProvider = AsyncNotifierProvider<GoalsNotifier, GoalsState>(GoalsNotifier.new);

// ---------------- اليوميات ----------------

class JournalNotifier extends AsyncNotifier<List<JournalEntry>> {
  @override
  Future<List<JournalEntry>> build() async {
    final db = await ref.watch(databaseProvider.future);
    return db.journalAll();
  }

  Future<void> put(JournalEntry e) async {
    final db = await ref.read(databaseProvider.future);
    await db.saveJournal(e);
    ref.invalidateSelf();
  }

  Future<void> remove(int id) async {
    final db = await ref.read(databaseProvider.future);
    await db.deleteJournal(id);
    ref.invalidateSelf();
  }
}

final journalProvider = AsyncNotifierProvider<JournalNotifier, List<JournalEntry>>(JournalNotifier.new);

// ---------------- التوازن والمساعد ----------------

/// يُحسب مرة كل ساعة تقريبًا (يتغير مع البيانات لا مع كل ثانية).
final _hourProvider = Provider<DateTime>((ref) {
  final n = ref.watch(clockProvider.select((v) {
    final t = v.valueOrNull ?? DateTime.now();
    return DateTime(t.year, t.month, t.day, t.hour);
  }));
  return n;
});

final balanceProvider = Provider<BalanceReport?>((ref) {
  final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
  if (pattern == null) return null;
  final now = ref.watch(_hourProvider);
  final ready = ref.watch(readyProvider).valueOrNull ?? const ReadyConfig();
  return balanceReport(
    pattern: pattern,
    records: ref.watch(attendanceProvider).valueOrNull ?? const [],
    sleep: ref.watch(sleepProvider).valueOrNull ?? const [],
    now: now,
    sleepTarget: Duration(minutes: ready.sleep),
    minGapHours: ready.minGapHours,
    isOff: leaveDayChecker(ref.watch(leavesProvider).valueOrNull ?? const LeavesState()),
  );
});

final goalMetricsProvider = Provider<GoalMetrics>((ref) => GoalMetrics(
      gross: ref.watch(salaryProvider).valueOrNull?.config?.gross,
      saved: ref.watch(plannerProvider).valueOrNull?.emergencySaved,
      balance: ref.watch(balanceProvider)?.score,
    ));

final allInsightsProvider = Provider<List<Insight>>((ref) {
  final now = ref.watch(_hourProvider);
  final salary = ref.watch(salaryProvider).valueOrNull;
  return buildInsights(AssistantInput(
    now: now,
    pattern: ref.watch(profileProvider).valueOrNull?.pattern,
    records: ref.watch(attendanceProvider).valueOrNull ?? const [],
    sleep: ref.watch(sleepProvider).valueOrNull ?? const [],
    salary: salary?.config,
    received: salary?.received ?? const {},
    leaves: ref.watch(leavesProvider).valueOrNull ?? const LeavesState(),
    workCost: ref.watch(workCostProvider).valueOrNull ?? const WorkCostState(),
    events: ref.watch(lifeProvider).valueOrNull?.events ?? const [],
    goals: ref.watch(goalsProvider).valueOrNull?.goals ?? const [],
    metrics: ref.watch(goalMetricsProvider),
    ready: ref.watch(readyProvider).valueOrNull ?? const ReadyConfig(),
    contractEnd: ref.watch(prefsProvider).valueOrNull?.contractEnd,
  ));
});

class AssistantNotifier extends JsonNotifier<AssistantState> {
  @override
  String get key => 'assistant';
  @override
  AssistantState get empty => const AssistantState();
  @override
  AssistantState fromJson(Map<String, dynamic> j) => AssistantState.fromJson(j);
  @override
  Map<String, dynamic> toJson(AssistantState v) => v.toJson();
}

final assistantStateProvider = AsyncNotifierProvider<AssistantNotifier, AssistantState>(AssistantNotifier.new);

final insightsProvider = Provider<List<Insight>>((ref) {
  final st = ref.watch(assistantStateProvider).valueOrNull ?? const AssistantState();
  return visibleInsights(ref.watch(allInsightsProvider), st, ref.watch(_hourProvider));
});

// ---------------- الحضور الذكي بالموقع ----------------

class GeoSettingsNotifier extends JsonNotifier<GeoSettings> {
  @override
  String get key => 'geo';
  @override
  GeoSettings get empty => const GeoSettings();
  @override
  GeoSettings fromJson(Map<String, dynamic> j) => GeoSettings.fromJson(j);
  @override
  Map<String, dynamic> toJson(GeoSettings v) => v.toJson();
}

final geoSettingsProvider = AsyncNotifierProvider<GeoSettingsNotifier, GeoSettings>(GeoSettingsNotifier.new);

class GeoStateNotifier extends JsonNotifier<GeoState> {
  @override
  String get key => 'geo_state';
  @override
  GeoState get empty => const GeoState();
  @override
  GeoState fromJson(Map<String, dynamic> j) => GeoState.fromJson(j);
  @override
  Map<String, dynamic> toJson(GeoState v) => v.toJson();
}

final geoStateProvider = AsyncNotifierProvider<GeoStateNotifier, GeoState>(GeoStateNotifier.new);

class GeoLog {
  final List<(DateTime, String)> items;
  const GeoLog([this.items = const []]);
  GeoLog add(DateTime at, String msg) => GeoLog([(at, msg), ...items].take(40).toList());
  Map<String, dynamic> toJson() => {'i': [for (final (t, m) in items) [t.millisecondsSinceEpoch, m]]};
  factory GeoLog.fromJson(Map<String, dynamic> j) =>
      GeoLog([for (final e in (j['i'] as List? ?? [])) (DateTime.fromMillisecondsSinceEpoch((e[0] as num).toInt()), e[1] as String)]);
}

class GeoLogNotifier extends JsonNotifier<GeoLog> {
  @override
  String get key => 'geo_log';
  @override
  GeoLog get empty => const GeoLog();
  @override
  GeoLog fromJson(Map<String, dynamic> j) => GeoLog.fromJson(j);
  @override
  Map<String, dynamic> toJson(GeoLog v) => v.toJson();
}

final geoLogProvider = AsyncNotifierProvider<GeoLogNotifier, GeoLog>(GeoLogNotifier.new);

class AttendanceAuditNotifier extends JsonNotifier<AuditLog> {
  @override
  String get key => 'att_audit';
  @override
  AuditLog get empty => const AuditLog();
  @override
  AuditLog fromJson(Map<String, dynamic> j) => AuditLog.fromJson(j);
  @override
  Map<String, dynamic> toJson(AuditLog v) => v.toJson();
}

class DepositsPrefsNotifier extends JsonNotifier<DepositsPrefs> {
  @override
  String get key => 'deposits';
  @override
  DepositsPrefs get empty => const DepositsPrefs();
  @override
  DepositsPrefs fromJson(Map<String, dynamic> j) => DepositsPrefs.fromJson(j);
  @override
  Map<String, dynamic> toJson(DepositsPrefs v) => v.toJson();
}

/// مواعيد الإيداعات التي اخترتها.
final depositsProvider = AsyncNotifierProvider<DepositsPrefsNotifier, DepositsPrefs>(DepositsPrefsNotifier.new);

/// سجل التعديلات على الحضور والانصراف.
final attendanceAuditProvider = AsyncNotifierProvider<AttendanceAuditNotifier, AuditLog>(AttendanceAuditNotifier.new);


// ---------------- الدولة ----------------

/// يغيّر الدولة: يحدّث التفضيلات (ومدينة الصلاة إن لم تكن من الدولة الجديدة)، ويحوّل إعدادات الراتب لقواعدها.
Future<void> changeCountry(WidgetRef ref, String code) async {
  final prefs = await ref.read(prefsProvider.future);
  final c = countryByCode(code);
  final cityOk = prefs.city.country == c.code;
  await ref.read(prefsProvider.notifier).save(prefs.copyWith(
        country: c.code,
        cityIndex: cityOk ? prefs.cityIndex : cityIndexByName(c.defaultCity),
      ));
  // الإجازة السنوية في الإمارات 30 يومًا بعد سنة خدمة
  final leaves = await ref.read(leavesProvider.future);
  if ((c.code == 'AE' || c.code == 'BH') && leaves.annualEntitlement < 30) await ref.read(leavesProvider.notifier).setEntitlement(30);
  final salary = await ref.read(salaryProvider.future);
  final cfg = salary.config;
  if (cfg != null && cfg.country != c.code) {
    await ref.read(salaryProvider.notifier).saveConfig(cfg.withCountry(c.code));
  }
}
