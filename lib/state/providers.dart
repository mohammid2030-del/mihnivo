import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/models.dart';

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
