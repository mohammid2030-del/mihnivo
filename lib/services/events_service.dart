import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/country.dart';
import '../core/format.dart';
import '../domain/events.dart';
import '../state/providers.dart';
import 'notifications.dart';

/// الملف المرفق بالتطبيق لكل دولة، ونفس الملف منشورًا في مستودع المشروع للتحديث الاختياري.
const eventsAsset = 'assets/events/sa.json';
const _repoRaw = 'https://raw.githubusercontent.com/mohammid2030-del/mihnivo/main/';
const eventsRemoteUrl = '$_repoRaw$eventsAsset';
String eventsRemoteFor(String cc) => '$_repoRaw${countryByCode(cc).eventsAsset}';
const _maxBytes = 512 * 1024;
const _autoEvery = Duration(hours: 20);

class EventsPrefs {
  final bool auto; // التحديث التلقائي من الإنترنت (مغلق افتراضيًا)
  final List<String> followed;
  final String? cache; // آخر نسخة صالحة نُزّلت
  final int fetchedAt; // آخر تنزيل ناجح
  final int checkedAt; // آخر محاولة
  final List<EventChange> changes; // التغييرات في آخر تحديث
  final bool changesSeen;
  const EventsPrefs({
    this.auto = false,
    this.followed = const [],
    this.cache,
    this.fetchedAt = 0,
    this.checkedAt = 0,
    this.changes = const [],
    this.changesSeen = true,
  });

  EventsPrefs copyWith({bool? auto, List<String>? followed, String? cache, int? fetchedAt, int? checkedAt, List<EventChange>? changes, bool? changesSeen}) =>
      EventsPrefs(
        auto: auto ?? this.auto,
        followed: followed ?? this.followed,
        cache: cache ?? this.cache,
        fetchedAt: fetchedAt ?? this.fetchedAt,
        checkedAt: checkedAt ?? this.checkedAt,
        changes: changes ?? this.changes,
        changesSeen: changesSeen ?? this.changesSeen,
      );

  Map<String, dynamic> toJson() => {
        'a': auto,
        'f': followed,
        if (cache != null) 'c': cache,
        'fa': fetchedAt,
        'ca': checkedAt,
        'ch': [for (final c in changes) c.toJson()],
        'cs': changesSeen,
      };

  factory EventsPrefs.fromJson(Map<String, dynamic> j) => EventsPrefs(
        auto: j['a'] as bool? ?? false,
        followed: (j['f'] as List?)?.cast<String>() ?? const [],
        cache: j['c'] as String?,
        fetchedAt: (j['fa'] as num?)?.toInt() ?? 0,
        checkedAt: (j['ca'] as num?)?.toInt() ?? 0,
        changes: [for (final c in (j['ch'] as List?) ?? const []) EventChange.fromJson((c as Map).cast<String, dynamic>())],
        changesSeen: j['cs'] as bool? ?? true,
      );
}

class EventsPrefsNotifier extends JsonNotifier<EventsPrefs> {
  @override
  String get key => 'events';
  @override
  EventsPrefs get empty => const EventsPrefs();
  @override
  EventsPrefs fromJson(Map<String, dynamic> j) => EventsPrefs.fromJson(j);
  @override
  Map<String, dynamic> toJson(EventsPrefs v) => v.toJson();

  /// عند تغيير الدولة: تُحذف النسخة المنزّلة وتغييراتها (تخص الدولة السابقة).
  Future<void> resetForCountry() async => save(EventsPrefs(auto: current.auto, followed: current.followed));

  Future<void> toggleFollow(String id) async {
    final f = {...current.followed};
    f.contains(id) ? f.remove(id) : f.add(id);
    await save(current.copyWith(followed: f.toList()));
  }
}

final eventsPrefsProvider = AsyncNotifierProvider<EventsPrefsNotifier, EventsPrefs>(EventsPrefsNotifier.new);

final bundledEventsProvider = FutureProvider<EventsPack>((ref) async {
  final cc = (await ref.watch(prefsProvider.future)).country;
  return EventsPack.parse(await rootBundle.loadString(countryByCode(cc).eventsAsset));
});

class EventsView {
  final EventsPack pack;
  final bool fromNetwork;
  final EventsPrefs prefs;
  const EventsView(this.pack, this.fromNetwork, this.prefs);
  bool followed(String id) => prefs.followed.contains(id);
}

/// النسخة المعتمدة: المحفوظة من الإنترنت إذا كانت أحدث من المرفقة أو مساوية لها، وإلا المرفقة.
EventsView chooseEvents(EventsPack bundled, EventsPrefs prefs) {
  if (prefs.cache != null) {
    try {
      final c = EventsPack.parse(prefs.cache!);
      if (c.country == bundled.country && !c.updatedAt.isBefore(bundled.updatedAt)) return EventsView(c, true, prefs);
    } catch (_) {}
  }
  return EventsView(bundled, false, prefs);
}

final eventsProvider = FutureProvider<EventsView>((ref) async {
  final bundled = await ref.watch(bundledEventsProvider.future);
  final prefs = await ref.watch(eventsPrefsProvider.future);
  return chooseEvents(bundled, prefs);
});

class RefreshResult {
  final bool ok;
  final String message;
  final List<EventChange> changes;
  const RefreshResult(this.ok, this.message, [this.changes = const []]);
}

bool _refreshing = false;

/// ينزّل الملف المنشور ويتحقق منه ويحفظه. لا يُرسل أي بيانات من التطبيق.
Future<RefreshResult> refreshEvents(Ref ref) async {
  if (_refreshing) return const RefreshResult(false, 'التحديث جارٍ بالفعل');
  _refreshing = true;
  final notifier = ref.read(eventsPrefsProvider.notifier);
  try {
    final current = await ref.read(eventsProvider.future);
    final now = DateTime.now().millisecondsSinceEpoch;
    http.Response r;
    try {
      r = await http.get(Uri.parse(eventsRemoteFor(current.pack.country))).timeout(const Duration(seconds: 12));
    } catch (_) {
      await notifier.save(notifier.current.copyWith(checkedAt: now));
      return const RefreshResult(false, 'تعذّر الاتصال، ستبقى آخر قائمة محفوظة');
    }
    if (r.statusCode != 200 || r.bodyBytes.length > _maxBytes) {
      await notifier.save(notifier.current.copyWith(checkedAt: now));
      return RefreshResult(false, 'تعذّر التحديث (${r.statusCode})');
    }
    final raw = utf8.decode(r.bodyBytes);
    final EventsPack fresh;
    try {
      fresh = EventsPack.parse(raw);
    } catch (_) {
      await notifier.save(notifier.current.copyWith(checkedAt: now));
      return const RefreshResult(false, 'الملف المنشور غير صالح، لم يُعتمد');
    }
    if (fresh.country != current.pack.country || fresh.updatedAt.isBefore(current.pack.updatedAt)) {
      await notifier.save(notifier.current.copyWith(checkedAt: now));
      return const RefreshResult(true, 'القائمة لديك هي الأحدث');
    }
    final changes = diffPacks(current.pack, fresh);
    final p = notifier.current;
    await notifier.save(p.copyWith(
      cache: raw,
      fetchedAt: now,
      checkedAt: now,
      changes: changes.isEmpty ? p.changes : changes,
      changesSeen: changes.isEmpty ? p.changesSeen : false,
    ));
    // إشعار بتغيّر مواعيد الفعاليات المتابَعة فقط
    var nid = 9100;
    for (final c in changes) {
      if (c.type == ChangeType.added || !p.followed.contains(c.id)) continue;
      try {
        await NotificationService.instance.showNow(nid++, 'تحديث على «${c.title}»', c.detail);
      } catch (_) {}
      if (nid > 9150) break;
    }
    return RefreshResult(true, changes.isEmpty ? 'لا تغييرات، القائمة محدّثة' : 'تم التحديث: ${changes.length} تغيير', changes);
  } finally {
    _refreshing = false;
  }
}

final eventsRefreshProvider = Provider<Future<RefreshResult> Function()>((ref) => () => refreshEvents(ref));

/// التحديث التلقائي (إن فعّله المستخدم): عند فتح التطبيق والعودة إليه، مرة كل 20 ساعة كحد أقصى.
final eventsAgentProvider = Provider<void>((ref) {
  Future<void> run() async {
    try {
      final p = await ref.read(eventsPrefsProvider.future);
      if (!p.auto) return;
      final last = DateTime.fromMillisecondsSinceEpoch(p.checkedAt);
      if (DateTime.now().difference(last) < _autoEvery) return;
      await refreshEvents(ref);
    } catch (_) {}
  }

  unawaited(run());
  final l = AppLifecycleListener(onResume: run);
  ref.onDispose(l.dispose);
});

/// تذكير بالفعاليات المتابَعة: مساء اليوم السابق لبدايتها.
List<(DateTime, String, String)> eventReminders(EventsView v, DateTime now) {
  final out = <(DateTime, String, String)>[];
  for (final e in v.pack.events) {
    if (!v.followed(e.id) || !e.hasDate) continue;
    final at = e.start.subtract(const Duration(hours: 4)); // 8 مساءً في اليوم السابق
    if (at.isAfter(now) && at.isBefore(now.add(const Duration(days: 60)))) {
      out.add((at, 'غدًا: ${e.title}', [
        '${e.kind.label} · ${daysWord(e.days)}',
        if (e.hours != null) 'الدخول ${e.hours!.label}',
        if (e.venue != null) e.venue!,
      ].join(' · ')));
    }
  }
  return out;
}

String fetchedLabel(EventsPrefs p) {
  if (p.fetchedAt == 0) return 'لم يُحدَّث من الإنترنت بعد';
  final d = DateTime.fromMillisecondsSinceEpoch(p.fetchedAt);
  return 'آخر تنزيل: ${dayMonth(d)} ${timeLabel(d)}';
}
