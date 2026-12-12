import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'crypto_box.dart';

/// ملفات الخزنة مشفّرة بـ AES-256-GCM (مُصادَق) بمفتاح عشوائي محفوظ في Keystore / Keychain.
class SecureFiles {
  SecureFiles._();
  static final instance = SecureFiles._();

  static const _keyName = 'mihnivo_vault_key';
  Uint8List? _key;

  Future<Uint8List> _vaultKey() async {
    if (_key != null) return _key!;
    const storage = FlutterSecureStorage();
    var b64 = await storage.read(key: _keyName);
    if (b64 == null) {
      b64 = base64Encode(CryptoBox.randomBytes(32));
      await storage.write(key: _keyName, value: b64);
    }
    return _key = Uint8List.fromList(base64Decode(b64));
  }

  Future<Directory> _dir() async {
    final d = Directory(p.join((await getApplicationSupportDirectory()).path, 'vault'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<void> store(String id, Uint8List data) async {
    final f = File(p.join((await _dir()).path, '$id.bin'));
    await f.writeAsBytes(CryptoBox.sealVault(await _vaultKey(), data), flush: true);
  }

  /// يفك التشفير إلى ملف مؤقت لفتحه (يُحذف عند قفل الخزنة).
  /// الملفات بالصيغة القديمة تُعاد كتابتها بالصيغة الجديدة تلقائيًا.
  Future<File> openTemp(String id, String name) async {
    final f = File(p.join((await _dir()).path, '$id.bin'));
    final data = await f.readAsBytes();
    final key = await _vaultKey();
    final plain = CryptoBox.openVault(key, data);
    if (CryptoBox.isLegacyVault(data)) await f.writeAsBytes(CryptoBox.sealVault(key, plain), flush: true);
    final tmpDir = Directory(p.join((await getTemporaryDirectory()).path, 'vault_open'));
    if (!await tmpDir.exists()) await tmpDir.create(recursive: true);
    final out = File(p.join(tmpDir.path, name));
    await out.writeAsBytes(plain, flush: true);
    return out;
  }

  /// يرقّي كل ملفات الخزنة القديمة إلى الصيغة الجديدة. يعيد عدد الملفات المرقّاة.
  Future<int> migrateLegacy() async {
    final key = await _vaultKey();
    var n = 0;
    await for (final e in (await _dir()).list()) {
      if (e is! File || !e.path.endsWith('.bin')) continue;
      final data = await e.readAsBytes();
      if (!CryptoBox.isLegacyVault(data)) continue;
      await e.writeAsBytes(CryptoBox.sealVault(key, CryptoBox.openVault(key, data)), flush: true);
      n++;
    }
    return n;
  }

  Future<void> clearTemp() async {
    final tmpDir = Directory(p.join((await getTemporaryDirectory()).path, 'vault_open'));
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  }

  Future<void> delete(String id) async {
    final f = File(p.join((await _dir()).path, '$id.bin'));
    if (await f.exists()) await f.delete();
  }

  /// يحذف الملفات والمفتاح (لا يمكن استعادتها بعد ذلك).
  Future<void> wipe() async {
    final d = await _dir();
    if (await d.exists()) await d.delete(recursive: true);
    await clearTemp();
    await const FlutterSecureStorage().delete(key: _keyName);
    _key = null;
  }

  // ---------- نسخة احتياطية بكلمة مرور ----------

  static Uint8List encryptWithPassword(String password, String json) => CryptoBox.sealBackup(password, json);
  static String decryptWithPassword(String password, Uint8List data) => CryptoBox.openBackup(password, data);
}

/// المصادقة بالبصمة أو رمز الجهاز.
class BioAuth {
  static final _auth = LocalAuthentication();

  static Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticate(String reason) async {
    try {
      if (!await _auth.isDeviceSupported()) return true;
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }
}
