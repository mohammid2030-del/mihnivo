import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'models.dart';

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
      version: 1,
      onCreate: (db, version) async {
        await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await db.execute(
          'CREATE TABLE attendance (id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'check_in INTEGER NOT NULL, check_out INTEGER)',
        );
        await db.execute('CREATE INDEX idx_att_in ON attendance(check_in)');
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

  Future<List<AttendanceRecord>> attendanceSince(DateTime from) async {
    final rows = await db.query(
      'attendance',
      where: 'check_in >= ?',
      whereArgs: [from.millisecondsSinceEpoch],
      orderBy: 'check_in DESC',
    );
    return rows.map(AttendanceRecord.fromRow).toList();
  }

  Future<void> checkIn(DateTime at) =>
      db.insert('attendance', {'check_in': at.millisecondsSinceEpoch});

  Future<void> checkOut(int id, DateTime at) => db.update(
        'attendance',
        {'check_out': at.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> deleteRecord(int id) =>
      db.delete('attendance', where: 'id = ?', whereArgs: [id]);

  /// كل البيانات كـ JSON (للنسخ الاحتياطي والتصدير).
  Future<String> exportAll() async {
    final settings = await db.query('settings');
    final att = await db.query('attendance');
    return jsonEncode({
      'v': 1,
      'settings': {for (final r in settings) r['key'] as String: r['value']},
      'attendance': att.map((r) => [r['check_in'], r['check_out']]).toList(),
    });
  }

  Future<void> importAll(String json) async {
    final j = jsonDecode(json) as Map<String, dynamic>;
    await db.transaction((txn) async {
      await txn.delete('settings');
      await txn.delete('attendance');
      for (final e in (j['settings'] as Map<String, dynamic>).entries) {
        await txn.insert('settings', {'key': e.key, 'value': e.value as String});
      }
      for (final a in j['attendance'] as List) {
        final row = a as List;
        await txn.insert('attendance', {'check_in': row[0] as int, 'check_out': row[1] as int?});
      }
    });
  }

  Future<List<AttendanceRecord>> allAttendance() async =>
      (await db.query('attendance', orderBy: 'check_in ASC')).map(AttendanceRecord.fromRow).toList();

  Future<void> wipe() async {
    await db.delete('settings');
    await db.delete('attendance');
  }
}
