import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// تشفير ملفات الخزنة بـ AES-256 بمفتاح محفوظ في خزنة النظام.
class SecureFiles {
  SecureFiles._();
  static final instance = SecureFiles._();

  static const _keyName = 'mihnivo_vault_key';
  enc.Key? _key;

  Future<enc.Key> _vaultKey() async {
    if (_key != null) return _key!;
    const storage = FlutterSecureStorage();
    var b64 = await storage.read(key: _keyName);
    if (b64 == null) {
      final rnd = Random.secure();
      b64 = base64Encode(List<int>.generate(32, (_) => rnd.nextInt(256)));
      await storage.write(key: _keyName, value: b64);
    }
    return _key = enc.Key(base64Decode(b64));
  }

  Future<Directory> _dir() async {
    final d = Directory(p.join((await getApplicationSupportDirectory()).path, 'vault'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Uint8List _encrypt(enc.Key key, Uint8List data) {
    final iv = enc.IV.fromSecureRandom(16);
    final out = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc)).encryptBytes(data, iv: iv);
    return Uint8List.fromList([...iv.bytes, ...out.bytes]);
  }

  static Uint8List _decrypt(enc.Key key, Uint8List data) {
    final iv = enc.IV(data.sublist(0, 16));
    final body = enc.Encrypted(data.sublist(16));
    return Uint8List.fromList(enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc)).decryptBytes(body, iv: iv));
  }

  Future<void> store(String id, Uint8List data) async {
    final f = File(p.join((await _dir()).path, '$id.bin'));
    await f.writeAsBytes(_encrypt(await _vaultKey(), data), flush: true);
  }

  /// يفك التشفير إلى ملف مؤقت لفتحه، ويُحذف عند إغلاق الخزنة.
  Future<File> openTemp(String id, String name) async {
    final f = File(p.join((await _dir()).path, '$id.bin'));
    final plain = _decrypt(await _vaultKey(), await f.readAsBytes());
    final tmpDir = Directory(p.join((await getTemporaryDirectory()).path, 'vault_open'));
    if (!await tmpDir.exists()) await tmpDir.create(recursive: true);
    final out = File(p.join(tmpDir.path, name));
    await out.writeAsBytes(plain, flush: true);
    return out;
  }

  Future<void> clearTemp() async {
    final tmpDir = Directory(p.join((await getTemporaryDirectory()).path, 'vault_open'));
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  }

  Future<void> delete(String id) async {
    final f = File(p.join((await _dir()).path, '$id.bin'));
    if (await f.exists()) await f.delete();
  }

  Future<void> wipe() async {
    final d = await _dir();
    if (await d.exists()) await d.delete(recursive: true);
  }

  // ---------- نسخة احتياطية بكلمة مرور ----------

  static enc.Key _passKey(String password) =>
      enc.Key(Uint8List.fromList(sha256.convert(utf8.encode('mihnivo:$password')).bytes));

  static Uint8List encryptWithPassword(String password, String json) =>
      _encrypt(_passKey(password), Uint8List.fromList(utf8.encode(json)));

  static String decryptWithPassword(String password, Uint8List data) =>
      utf8.decode(_decrypt(_passKey(password), data));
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
