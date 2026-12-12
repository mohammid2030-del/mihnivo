import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/events.dart';
import 'package:mihnivo/services/events_service.dart';

Map<String, dynamic> _ev(String id, String start, String end, {String status = 'scheduled', Map<String, dynamic>? prev, String url = 'https://example.gov.sa/e', Map<String, String>? hours}) => {
      'id': id,
      'title': 'فعالية $id',
      'kind': 'conference',
      'sector': 'tech',
      'city': 'الرياض',
      'start': start,
      'end': end,
      'hours': hours,
      'status': status,
      'previous': prev,
      'source': {'url': url, 'label': 'مصدر', 'kind': 'official'},
      'verifiedAt': '2026-12-12',
    };

String _pack(List<Map<String, dynamic>> events, {String updated = '2026-12-12'}) => jsonEncode({'version': 1, 'updatedAt': updated, 'events': events});

void main() {
  group('ملف الفعاليات المرفق', () {
    final pack = EventsPack.parse(File('assets/events/sa.json').readAsStringSync());

    test('كل فعالية صالحة ولها مصدر https وتاريخ تحقق', () {
      expect(pack.rejected, 0);
      expect(pack.events.length, greaterThanOrEqualTo(6));
      for (final e in pack.events) {
        expect(Uri.parse(e.source.url).scheme, 'https', reason: e.id);
        expect(e.source.label, isNotEmpty);
        expect(e.end.isBefore(e.start), isFalse, reason: e.id);
        expect(e.verifiedAt, DateTime(2026, 12, 12));
      }
      expect(pack.updatedAt, DateTime(2026, 12, 12));
    });

    test('المواعيد المتحقق منها', () {
      final leap = pack.byId('leap-2027')!;
      expect(leap.start, DateTime(2027, 4, 12));
      expect(leap.days, 4);
      final fmf = pack.byId('fmf-2027')!;
      expect(fmf.dateRange, '12–14 يناير 2027');
      final big5 = pack.byId('big5-2027-may')!;
      expect(big5.hours!.from, 16 * 60);
      expect(big5.hours!.to, 22 * 60);
      expect(pack.byId('rbf-2026')!.days, 10);
    });

    test('الملف المنشور هو نفسه ملف التطبيق (رابط التحديث صحيح)', () {
      expect(eventsRemoteUrl, endsWith('/main/$eventsAsset'));
      expect(Uri.parse(eventsRemoteUrl).scheme, 'https');
    });
  });

  group('التحقق من صحة البيانات', () {
    test('يرفض الفعالية بلا مصدر https أو بتواريخ معكوسة أو مكررة', () {
      final p = EventsPack.parse(_pack([
        _ev('ok', '2027-01-01', '2027-01-02'),
        _ev('http', '2027-01-01', '2027-01-02', url: 'http://x.com'),
        _ev('rev', '2027-01-05', '2027-01-02'),
        _ev('ok', '2027-02-01', '2027-02-02'),
        {'id': 'nosrc', 'title': 'x', 'city': 'r', 'start': '2027-01-01', 'end': '2027-01-01', 'verifiedAt': '2026-12-12'},
        _ev('resched-noprev', '2027-03-01', '2027-03-02', status: 'rescheduled'),
      ]));
      expect(p.events.map((e) => e.id), ['ok']);
      expect(p.rejected, 5);
    });

    test('يرفض ملفًا بلا فعاليات صالحة أو بلا تاريخ تحديث', () {
      expect(() => EventsPack.parse(_pack([_ev('bad', '2027-01-05', '2027-01-01')])), throwsFormatException);
      expect(() => EventsPack.parse(jsonEncode({'events': []})), throwsFormatException);
      expect(() => EventsPack.parse('not json'), throwsA(isA<FormatException>()));
    });
  });

  group('حالة الفعالية', () {
    final e = EventsPack.parse(_pack([_ev('a', '2027-01-12', '2027-01-14')])).events.first;

    test('قادمة، جارية، منتهية', () {
      expect(timingOf(e, DateTime(2027, 1, 11, 20)).label(e), 'تبدأ غدًا');
      expect(timingOf(e, DateTime(2027, 1, 2)).label(e), 'بعد 10 أيام');
      expect(timingOf(e, DateTime(2026, 12, 12)).label(e), 'بعد شهر تقريبًا');
      expect(timingOf(e, DateTime(2026, 11, 12)).label(e), 'بعد شهرين تقريبًا');
      final on = timingOf(e, DateTime(2027, 1, 13, 9));
      expect(on.phase, EventPhase.ongoing);
      expect(on.label(e), 'قائمة الآن · اليوم 2 من 3');
      expect(timingOf(e, DateTime(2027, 1, 15)).phase, EventPhase.ended);
    });

    test('المؤجلة والملغاة لا تظهر في التقويم', () {
      final p = EventsPack.parse(_pack([
        _ev('post', '2027-01-12', '2027-01-14', status: 'postponed'),
        _ev('canc', '2027-01-12', '2027-01-14', status: 'cancelled'),
        _ev('moved', '2027-02-12', '2027-02-14', status: 'rescheduled', prev: {'start': '2027-01-12', 'end': '2027-01-14'}),
      ]));
      expect(eventsOn(p.events, DateTime(2027, 1, 13)), isEmpty);
      expect(timingOf(p.byId('post')!, DateTime(2027, 1, 1)).phase, EventPhase.postponed);
      expect(timingOf(p.byId('canc')!, DateTime(2027, 1, 1)).phase, EventPhase.cancelled);
      final moved = p.byId('moved')!;
      expect(moved.prevStart, DateTime(2027, 1, 12));
      expect(eventsOn(p.events, DateTime(2027, 2, 13)).single.id, 'moved');
    });
  });

  group('اكتشاف التغيير بين نسختين', () {
    test('تغيير الموعد والحالة والإضافة والحذف', () {
      final old = EventsPack.parse(_pack([
        _ev('a', '2027-01-12', '2027-01-14'),
        _ev('b', '2027-02-01', '2027-02-03'),
        _ev('c', '2027-03-01', '2027-03-01'),
      ]));
      final fresh = EventsPack.parse(_pack([
        _ev('a', '2027-01-19', '2027-01-21', status: 'rescheduled', prev: {'start': '2027-01-12', 'end': '2027-01-14'}),
        _ev('b', '2027-02-01', '2027-02-03', status: 'cancelled'),
        _ev('d', '2027-04-01', '2027-04-02'),
      ], updated: '2026-12-20'));
      final ch = {for (final c in diffPacks(old, fresh)) c.id: c};
      expect(ch['a']!.type, ChangeType.status);
      expect(ch['a']!.detail, contains('19–21 يناير 2027'));
      expect(ch['a']!.detail, contains('كان 12–14 يناير 2027'));
      expect(ch['b']!.detail, 'أُلغيت الفعالية');
      expect(ch['c']!.type, ChangeType.removed);
      expect(ch['d']!.type, ChangeType.added);
      expect(diffPacks(old, old), isEmpty);
    });

    test('تُعتمد نسخة الإنترنت فقط إذا لم تكن أقدم من المرفقة', () {
      final bundled = EventsPack.parse(_pack([_ev('a', '2027-01-12', '2027-01-14')]));
      final newer = _pack([_ev('a', '2027-01-19', '2027-01-21')], updated: '2026-12-20');
      final older = _pack([_ev('a', '2027-01-19', '2027-01-21')], updated: '2026-11-01');
      expect(chooseEvents(bundled, EventsPrefs(cache: newer)).fromNetwork, isTrue);
      expect(chooseEvents(bundled, EventsPrefs(cache: older)).fromNetwork, isFalse);
      expect(chooseEvents(bundled, const EventsPrefs(cache: 'تالف')).fromNetwork, isFalse);
    });

    test('حفظ التفضيلات واسترجاعها', () {
      const p = EventsPrefs(auto: true, followed: ['a'], fetchedAt: 5, changes: [EventChange('a', 't', ChangeType.dates, 'd')], changesSeen: false);
      final r = EventsPrefs.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(r.auto, isTrue);
      expect(r.followed, ['a']);
      expect(r.changes.single.type, ChangeType.dates);
      expect(r.changesSeen, isFalse);
    });
  });

  group('التعارض مع الدوام', () {
    final big5 = EventsPack.parse(File('assets/events/sa.json').readAsStringSync()).byId('big5-2027-may')!;

    test('دوام ثابت 8–4: أيام فيها دوام لكن لا يتقاطع مع أوقات الدخول 4–10 مساءً', () {
      final c = conflictsWith(big5, WorkPattern.fixedDefault());
      expect(c.length, 4); // من الإثنين إلى الخميس
      expect(c.every((x) => !x.overlapsHours), isTrue);
    });

    test('الإجازة تلغي التعارض', () {
      final c = conflictsWith(big5, WorkPattern.fixedDefault(), onLeave: (d) => d.day == 25);
      expect(c.length, 3);
      expect(freeDays(big5, c), 1);
    });

    test('مناوبة ليلية من اليوم السابق تتقاطع مع أوقات صباحية', () {
      final e = EventsPack.parse(_pack([_ev('m', '2027-03-10', '2027-03-10', hours: {'from': '06:00', 'to': '10:00'})])).events.first;
      // الدورة: نهار، نهار، ليل، ليل، راحة×4 → 9 مارس ليل و10 مارس راحة
      final p = WorkPattern.rotating12h(DateTime(2027, 3, 6));
      final c = conflictsWith(e, p);
      expect(c.length, 1);
      expect(c.single.overlapsHours, isTrue);
      expect(c.single.shift.kind, ShiftKind.night);
    });
  });

  test('تذكير الفعاليات المتابَعة مساء اليوم السابق', () {
    final pack = EventsPack.parse(_pack([_ev('a', '2027-01-12', '2027-01-14'), _ev('b', '2027-01-20', '2027-01-20')]));
    final v = EventsView(pack, false, const EventsPrefs(followed: ['a']));
    final r = eventReminders(v, DateTime(2027, 1, 1));
    expect(r.length, 1);
    expect(r.single.$1, DateTime(2027, 1, 11, 20));
    expect(r.single.$2, contains('فعالية a'));
  });
}
