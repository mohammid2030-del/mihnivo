import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

/// تشفير مُصادَق (AES-256-GCM) بصيغة مُرقّمة تسمح بالترقية مستقبلًا.
///
/// ملف الخزنة: 'MHV2' + nonce(12) + ciphertext+tag
/// النسخة الاحتياطية: 'MHB2' + salt(16) + nonce(12) + ciphertext+tag، والمفتاح من كلمة المرور بـ PBKDF2-HMAC-SHA256.
/// الصيغ القديمة (AES-CBC بدون رأس) تُقرأ للتوافق فقط، ولا تُكتب بعد الآن.
class CryptoBox {
  static final _vaultMagic = ascii.encode('MHV2');
  static final _backupMagic = ascii.encode('MHB2');
  static const pbkdf2Iterations = 120000;

  static final _rnd = Random.secure();
  static Uint8List randomBytes(int n) => Uint8List.fromList(List<int>.generate(n, (_) => _rnd.nextInt(256)));

  static bool _hasMagic(Uint8List data, List<int> magic) {
    if (data.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (data[i] != magic[i]) return false;
    }
    return true;
  }

  static Uint8List _gcmEncrypt(Uint8List key, Uint8List plain) {
    final nonce = randomBytes(12);
    final out = enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.gcm)).encryptBytes(plain, iv: enc.IV(nonce));
    return Uint8List.fromList([...nonce, ...out.bytes]);
  }

  /// يرمي استثناء إذا عُدّل الملف أو كان المفتاح خاطئًا.
  static Uint8List _gcmDecrypt(Uint8List key, Uint8List data) {
    final nonce = data.sublist(0, 12);
    final body = enc.Encrypted(data.sublist(12));
    return Uint8List.fromList(enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.gcm)).decryptBytes(body, iv: enc.IV(nonce)));
  }

  static Uint8List _cbcDecryptLegacy(Uint8List key, Uint8List data) {
    final iv = enc.IV(data.sublist(0, 16));
    return Uint8List.fromList(
      enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.cbc)).decryptBytes(enc.Encrypted(data.sublist(16)), iv: iv),
    );
  }

  // ---------- الخزنة ----------

  static Uint8List sealVault(Uint8List key, Uint8List plain) => Uint8List.fromList([..._vaultMagic, ..._gcmEncrypt(key, plain)]);

  static bool isLegacyVault(Uint8List data) => !_hasMagic(data, _vaultMagic);

  static Uint8List openVault(Uint8List key, Uint8List data) =>
      isLegacyVault(data) ? _cbcDecryptLegacy(key, data) : _gcmDecrypt(key, data.sublist(4));

  // ---------- النسخ الاحتياطي ----------

  /// PBKDF2-HMAC-SHA256.
  static Uint8List pbkdf2(List<int> password, List<int> salt, int iterations, int length) {
    final hmac = Hmac(sha256, password);
    final out = BytesBuilder();
    var block = 1;
    while (out.length < length) {
      final s = [...salt, (block >> 24) & 0xff, (block >> 16) & 0xff, (block >> 8) & 0xff, block & 0xff];
      var u = hmac.convert(s).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
      block++;
    }
    return Uint8List.fromList(out.toBytes().sublist(0, length));
  }

  static Uint8List sealBackup(String password, String json, {int iterations = pbkdf2Iterations}) {
    final salt = randomBytes(16);
    final key = pbkdf2(utf8.encode(password), salt, iterations, 32);
    return Uint8List.fromList([..._backupMagic, ...salt, ..._gcmEncrypt(key, Uint8List.fromList(utf8.encode(json)))]);
  }

  static String openBackup(String password, Uint8List data, {int iterations = pbkdf2Iterations}) {
    if (_hasMagic(data, _backupMagic)) {
      final salt = data.sublist(4, 20);
      final key = pbkdf2(utf8.encode(password), salt, iterations, 32);
      return utf8.decode(_gcmDecrypt(key, data.sublist(20)));
    }
    // الصيغة القديمة (الإصدار 1.0–1.2): AES-CBC بمفتاح SHA-256 مباشر
    final legacyKey = Uint8List.fromList(sha256.convert(utf8.encode('mihnivo:$password')).bytes);
    return utf8.decode(_cbcDecryptLegacy(legacyKey, data));
  }
}
