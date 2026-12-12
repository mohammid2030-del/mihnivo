import 'package:flutter/services.dart';

/// منع ظهور محتوى التطبيق في شاشة التطبيقات الحديثة ولقطات الشاشة (أندرويد FLAG_SECURE).
/// في iOS يتولى الغطاء داخل التطبيق إخفاء المعاينة.
class PrivacyGuard {
  static const _channel = MethodChannel('mihnivo/secure');

  static Future<void> setSecure(bool on) async {
    try {
      await _channel.invokeMethod('setSecure', on);
    } on MissingPluginException {
      // iOS أو بيئة الاختبار: لا يوجد تنفيذ أصلي، والغطاء يكفي.
    } on PlatformException {
      // لا نكشف تفاصيل في السجلات
    }
  }
}
