import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../domain/journal.dart';
import 'models.dart';

/// إصدار المخطط الحالي. كل إصدار جديد يضيف خطوات ترحيل فقط، ولا يحذف بيانات.
const schemaVersion = 4;

/// خطوات الترحيل لكل إصدار.
const migrations = <int, List<String>>{
  1: [
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    'CREATE TABLE attendance (id INTEGER PRIMARY KEY AUTOINCREMENT, check_in INTEGER NOT NULL, check_out INTEGER)',
    'CREATE INDEX idx_att_in ON attendance(check_in)',
  ],
  2: [
    'CREATE TABLE breaks (id INTEGER PRIMARY KEY AUTOINCREMENT, attendance_id INTEGER NOT NULL, start_at INTEGER NOT NULL, end_at INTEGER)',
    'CREATE INDEX idx_brk_att ON breaks(attendance_id)',
    'CREATE TABLE sleep (id INTEGER PRIMARY KEY AUTOINCREMENT, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL)',
    'CREATE INDEX idx_sleep_start ON sleep(start_at)',
  ],
  3: [
    'CREATE TABLE journal (id INTEGER PRIMARY KEY AUTOINCREMENT, day INTEGER NOT NULL, category TEXT NOT NULL, '
        "title TEXT NOT NULL DEFAULT '', body TEXT NOT NULL DEFAULT '', mood INTEGER NOT NULL DEFAULT 0, "
        "attachments TEXT NOT NULL DEFAULT '[]')",
    'CREATE INDEX idx_journal_day ON journal(day)',
  ],
  4: [
    // extra: عمل إضافي مكلّف به خارج وقت الدوام (كل وقته إضافي). source: manual | geo
    'ALTER TABLE attendance ADD COLUMN extra INTEGER NOT NULL DEFAULT 0',
    "ALTER TABLE attendance ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'",
  ],
};

/// قاعدة بيانات محلية مشفرة بـ SQLCipher.
/// مفتاح التشفير يُولَّد عشوائيًا ويُحفظ في Keychain / Keystore.
class AppDatabase {
  AppDatabase._(this.db);
  final Database db;

  static const _keyName = 'mihnivo_db_key';

  static Future<AppDatabase> open() async {
    const storage = FlutterSecureStorage();
    var key = await storage.read(key: _keyName);
    if (key == null) {
      final rnd = Random.secure();
      key = List.generate(32, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await storage.write(key: _keyName, value: key);
    }
    final path = p.join(await getDatabasesPath(), 'mihnivo.db');
    final db = await openDatabase(
      path,
      password: key,
      version: schemaVersion,
      onCreate: (db, version) async {
        for (var v = 1; v <= version; v++) {
          for (final sql in migrations[v]!) {
            await db.execute(sql);
          }
        }
      },
      onUpgrade: (db, from, to) async {
        for (var v = from + 1; v <= to; v++) {
          for (final sql in migrations[v]!) {
            await db.execute(sql);
          }
        }
      },
    );
    return AppDatabase._(db);
  }

  // ---------- الإعدادات ----------

  Future<String?> getSetting(String key) async {
    final rows = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) => db.insert(
        'settings',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<Profile> loadProfile() async {
    final name = await getSetting('name') ?? '';
    final raw = await getSetting('pattern');
    final pattern = raw == null
        ? null
        : WorkPattern.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    return Profile(name: name, pattern: pattern);
  }

  Future<void> saveProfile(String name, WorkPattern pattern) async {
    await setSetting('name', name);
    await setSetting('pattern', jsonEncode(pattern.toJson()));
  }

  // ---------- الحضور ----------

  static const _attSelect = 'SELECT a.id, a.check_in, a.check_out, a.extra, a.source, '
      'COALESCE((SELECT SUM(b.end_at - b.start_at) FROM breaks b WHERE b.attendance_id = a.id AND b.end_at IS NOT NULL), 0) AS brk, '
      '(SELECT b.start_at FROM breaks b WHERE b.attendance_id = a.id AND b.end_at IS NULL LIMIT 1) AS open_brk '
      'FROM attendance a';

  Future<List<AttendanceRecord>> attendanceSince(DateTime from) async {
    final rows = await db.rawQuery('$_attSelect WHERE a.check_in >= ? ORDER BY a.check_in DESC', [from.millisecondsSinceEpoch]);
    return rows.map(AttendanceRecord.fromRow).toList();
  }

  /// يسجل الحضور فقط إذا لم يكن هناك حضور مفتوح (يمنع التكرار).
  Future<bool> checkIn(DateTime at, {bool extra = false, String source = 'manual'}) async {
    return db.transaction((txn) async {
      final open = await txn.query('attendance', where: 'check_out IS NULL', limit: 1);
      if (open.isNotEmpty) return false;
      await txn.insert('attendance', {'check_in': at.millisecondsSinceEpoch, 'extra': extra ? 1 : 0, 'source': source});
      return true;
    });
  }

  /// استراحة منتهية بفترة محددة (مثل الخروج المؤقت من موقع العمل).
  Future<void> addBreak(int attendanceId, DateTime from, DateTime to) async {
    if (!to.isAfter(from)) return;
    await db.insert('breaks', {'attendance_id': attendanceId, 'start_at': from.millisecondsSinceEpoch, 'end_at': to.millisecondsSinceEpoch});
  }

  /// إلغاء الانصراف وإعادة فتح السجل (يرفض إن كان هناك سجل مفتوح آخر).
  Future<bool> reopen(int id, {DateTime? breakFrom, DateTime? breakTo}) async {
    return db.transaction((txn) async {
      final open = await txn.query('attendance', where: 'check_out IS NULL AND id != ?', whereArgs: [id], limit: 1);
      if (open.isNotEmpty) return false;
      await txn.update('attendance', {'check_out': null}, where: 'id = ?', whereArgs: [id]);
      if (breakFrom != null && breakTo != null && breakTo.isAfter(breakFrom)) {
        await txn.insert('breaks', {'attendance_id': id, 'start_at': breakFrom.millisecondsSinceEpoch, 'end_at': breakTo.millisecondsSinceEpoch});
      }
      return true;
    });
  }

  Future<void> setExtra(int id, bool extra) => db.update('attendance', {'extra': extra ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  Future<void> addManual(DateTime checkIn, DateTime checkOut) => db.insert(
        'attendance',
        {'check_in': checkIn.millisecondsSinceEpoch, 'check_out': checkOut.millisecondsSinceEpoch},
      );

  Future<void> updateRecord(int id, DateTime checkIn, DateTime? checkOut) => db.update(
        'attendance',
        {'check_in': checkIn.millisecondsSinceEpoch, 'check_out': checkOut?.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> startBreak(int attendanceId, DateTime at) async {
    final open = await db.query('breaks', where: 'attendance_id = ? AND end_at IS NULL', whereArgs: [attendanceId]);
    if (open.isEmpty) await db.insert('breaks', {'attendance_id': attendanceId, 'start_at': at.millisecondsSinceEpoch});
  }

  Future<void> endBreak(int attendanceId, DateTime at) => db.update(
        'breaks',
        {'end_at': at.millisecondsSinceEpoch},
        where: 'attendance_id = ? AND end_at IS NULL',
        whereArgs: [attendanceId],
      );

  // ---------- النوم ----------

  Future<List<SleepRecord>> sleepSince(DateTime from) async {
    final rows = await db.query('sleep', where: 'end_at >= ?', whereArgs: [from.millisecondsSinceEpoch], orderBy: 'start_at DESC');
    return rows.map(SleepRecord.fromRow).toList();
  }

  Future<void> addSleep(DateTime start, DateTime end) =>
      db.insert('sleep', {'start_at': start.millisecondsSinceEpoch, 'end_at': end.millisecondsSinceEpoch});

  Future<void> deleteSleep(int id) => db.delete('sleep', where: 'id = ?', whereArgs: [id]);

  /// الانصراف يغلق أي استراحة مفتوحة أيضًا.
  Future<void> checkOut(int id, DateTime at) async {
    await endBreak(id, at);
    await db.update('attendance', {'check_out': at.millisecondsSinceEpoch}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteRecord(int id) async {
    await db.delete('breaks', where: 'attendance_id = ?', whereArgs: [id]);
    await db.delete('attendance', where: 'id = ?', whereArgs: [id]);
  }

  /// كل البيانات كـ JSON (للنسخ الاحتياطي والتصدير).
  Future<String> exportAll() async {
    final settings = await db.query('settings');
    final att = await db.query('attendance');
    final brk = await db.query('breaks');
    final slp = await db.query('sleep');
    final jr = await db.query('journal');
    return jsonEncode({
      'v': 4,
      'settings': {for (final r in settings) r['key'] as String: r['value']},
      'attendance': att.map((r) => [r['id'], r['check_in'], r['check_out'], r['extra'] ?? 0, r['source'] ?? 'manual']).toList(),
      'breaks': brk.map((r) => [r['attendance_id'], r['start_at'], r['end_at']]).toList(),
      'sleep': slp.map((r) => [r['start_at'], r['end_at']]).toList(),
      'journal': jr,
    });
  }

  Future<void> importAll(String json) async {
    final j = jsonDecode(json) as Map<String, dynamic>;
    final v = j['v'] as int? ?? 1;
    await db.transaction((txn) async {
      for (final t in ['settings', 'attendance', 'breaks', 'sleep', 'journal']) {
        await txn.delete(t);
      }
      for (final e in (j['settings'] as Map<String, dynamic>).entries) {
        await txn.insert('settings', {'key': e.key, 'value': e.value as String});
      }
      for (final a in j['attendance'] as List) {
        final row = a as List;
        if (v >= 2) {
          await txn.insert('attendance', {
            'id': row[0] as int,
            'check_in': row[1] as int,
            'check_out': row[2] as int?,
            if (row.length > 3) 'extra': row[3] as int,
            if (row.length > 4) 'source': row[4] as String,
          });
        } else {
          await txn.insert('attendance', {'check_in': row[0] as int, 'check_out': row[1] as int?});
        }
      }
      for (final b in (j['breaks'] as List? ?? const [])) {
        final row = b as List;
        await txn.insert('breaks', {'attendance_id': row[0] as int, 'start_at': row[1] as int, 'end_at': row[2] as int?});
      }
      for (final s in (j['sleep'] as List? ?? const [])) {
        final row = s as List;
        await txn.insert('sleep', {'start_at': row[0] as int, 'end_at': row[1] as int});
      }
      for (final r in (j['journal'] as List? ?? const [])) {
        await txn.insert('journal', Map<String, Object?>.from(r as Map));
      }
    });
  }

  // ---------------- اليوميات ----------------

  Future<List<JournalEntry>> journalAll() async =>
      (await db.query('journal', orderBy: 'day DESC, id DESC')).map(JournalEntry.fromRow).toList();

  Future<int> saveJournal(JournalEntry e) async {
    if (e.id == null) return db.insert('journal', e.toRow());
    await db.update('journal', e.toRow(), where: 'id = ?', whereArgs: [e.id]);
    return e.id!;
  }

  Future<void> deleteJournal(int id) => db.delete('journal', where: 'id = ?', whereArgs: [id]);

  Future<List<AttendanceRecord>> allAttendance() async =>
      (await db.rawQuery('$_attSelect ORDER BY a.check_in ASC')).map(AttendanceRecord.fromRow).toList();

  /// حذف نهائي: يغلق القاعدة ويحذف ملفها ومفتاح تشفيرها من Keystore / Keychain.
  Future<void> destroy() async {
    final path = db.path;
    await db.close();
    await deleteDatabase(path);
    await const FlutterSecureStorage().delete(key: _keyName);
  }

  Future<void> wipe() async {
    for (final t in ['settings', 'attendance', 'breaks', 'sleep', 'journal']) {
      await db.delete(t);
    }
    // VACUUM يعيد كتابة الملف فلا تبقى بقايا محذوفة داخله
    await db.execute('VACUUM');
  }
}
