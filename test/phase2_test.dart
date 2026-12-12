import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/services/markets.dart';
import 'package:mihnivo/state/providers.dart';

void main() {
  group('تخصيص الرئيسية', () {
    test('الإعدادات القديمة بلا ترتيب تعطي الترتيب الافتراضي', () {
      final p = Prefs.fromJson({'theme': 0});
      expect(p.homeOrder, ['pay', 'next', 'week', 'tip']);
      expect(p.homeHidden, isEmpty);
      expect(p.privacyPreview, isTrue);
    });

    test('الترتيب المحفوظ يُحترم وتُضاف البطاقات الجديدة في آخره', () {
      final p = Prefs.fromJson({'ho': ['tip', 'pay', 'unknown'], 'hh': ['week']});
      expect(p.homeOrder, ['tip', 'pay', 'next', 'week']);
      expect(p.homeHidden, ['week']);
    });

    test('الحفظ والاستعادة', () {
      const p = Prefs(homeOrder: ['week', 'tip', 'pay', 'next'], homeHidden: ['tip'], privacyPreview: false, hideHome: true);
      final q = Prefs.fromJson(p.toJson());
      expect(q.homeOrder, p.homeOrder);
      expect(q.homeHidden, p.homeHidden);
      expect(q.privacyPreview, isFalse);
      expect(q.hideHome, isTrue);
    });
  });

  group('سعر الذهب المحفوظ', () {
    final now = DateTime(2026, 12, 12, 12);
    test('حداثة السعر', () {
      expect(goldFreshness(GoldPrice(450, now.subtract(const Duration(minutes: 5))), now), 0);
      expect(goldFreshness(GoldPrice(450, now.subtract(const Duration(hours: 3)), live: false), now), 1);
      expect(goldFreshness(GoldPrice(450, now.subtract(const Duration(days: 2)), live: false), now), 2);
    });

    test('المحفوظ يُستعاد بوقته ويُعلَّم بأنه غير مباشر', () {
      final g = GoldPrice(455.2, now);
      final back = GoldPrice.fromJson(g.toJson())!;
      expect(back.gram24Sar, 455.2);
      expect(back.at, now);
      expect(back.live, isFalse);
      expect(GoldPrice.fromJson({'v': 1}), isNull);
    });
  });

  test('الأسواق: لا مصدر أسعار غير رسمي، ولكل سوق موقع رسمي', () {
    for (final m in markets) {
      expect(m.site, startsWith('https://'));
    }
  });
}
