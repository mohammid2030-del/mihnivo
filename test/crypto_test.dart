import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/services/crypto_box.dart';

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('PBKDF2-HMAC-SHA256 يطابق المتجهات المعيارية', () {
    final p = utf8.encode('password'), s = utf8.encode('salt');
    expect(hex(CryptoBox.pbkdf2(p, s, 1, 32)), '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
    expect(hex(CryptoBox.pbkdf2(p, s, 2, 32)), 'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
    expect(hex(CryptoBox.pbkdf2(p, s, 4096, 32)), 'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a');
  });

  final key = Uint8List.fromList(List.generate(32, (i) => i));
  final plain = Uint8List.fromList(utf8.encode('عقد العمل — سري'));

  test('الخزنة: تشفير وفك ونونس مختلف كل مرة', () {
    final a = CryptoBox.sealVault(key, plain);
    final b = CryptoBox.sealVault(key, plain);
    expect(ascii.decode(a.sublist(0, 4)), 'MHV2');
    expect(a, isNot(b));
    expect(CryptoBox.openVault(key, a), plain);
    expect(CryptoBox.isLegacyVault(a), isFalse);
  });

  test('الخزنة: أي عبث بالملف يُكتشف', () {
    final a = CryptoBox.sealVault(key, plain);
    final t = Uint8List.fromList(a)..[a.length - 5] ^= 0x01;
    expect(() => CryptoBox.openVault(key, t), throwsA(anything));
    final wrongKey = Uint8List.fromList(List.generate(32, (i) => 31 - i));
    expect(() => CryptoBox.openVault(wrongKey, a), throwsA(anything));
  });

  test('الخزنة: ملفات الإصدار القديم (AES-CBC) ما زالت تُقرأ', () {
    final iv = enc.IV.fromSecureRandom(16);
    final legacyBody = enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.cbc)).encryptBytes(plain, iv: iv).bytes;
    final legacy = Uint8List.fromList([...iv.bytes, ...legacyBody]);
    expect(CryptoBox.isLegacyVault(legacy), isTrue);
    expect(CryptoBox.openVault(key, legacy), plain);
  });

  test('النسخة الاحتياطية: كلمة المرور الصحيحة فقط', () {
    final b = CryptoBox.sealBackup('كلمة سر', '{"v":2}', iterations: 1000);
    expect(ascii.decode(b.sublist(0, 4)), 'MHB2');
    expect(CryptoBox.openBackup('كلمة سر', b, iterations: 1000), '{"v":2}');
    expect(() => CryptoBox.openBackup('خطأ', b, iterations: 1000), throwsA(anything));
  });

  test('النسخة الاحتياطية القديمة ما زالت تُستعاد', () {
    final k = enc.Key(Uint8List.fromList(sha256.convert(utf8.encode('mihnivo:123')).bytes));
    final iv = enc.IV.fromSecureRandom(16);
    final body = enc.Encrypter(enc.AES(k, mode: enc.AESMode.cbc)).encryptBytes(utf8.encode('{"v":1}'), iv: iv).bytes;
    expect(CryptoBox.openBackup('123', Uint8List.fromList([...iv.bytes, ...body])), '{"v":1}');
  });
}
