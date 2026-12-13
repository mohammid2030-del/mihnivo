import 'package:flutter_test/flutter_test.dart';
import 'package:mihnivo/data/models.dart';
import 'package:mihnivo/domain/attendance_guard.dart';
import 'package:mihnivo/domain/geo.dart';

void main() {
  final win = [ShiftWindow(DateTime(2026, 12, 13, 5), DateTime(2026, 12, 13, 7), DateTime(2026, 12, 13, 15))];

  group('تأكيد الانصراف المبكر', () {
    final open = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 13, 7));

    test('قبل نهاية الدوام بأكثر من 15 دقيقة → يطلب التأكيد', () {
      expect(earlyLeaveBy(open, win, DateTime(2026, 12, 13, 12, 35)), const Duration(hours: 2, minutes: 25));
    });

    test('في آخر 15 دقيقة أو بعد الدوام → بدون سؤال', () {
      expect(earlyLeaveBy(open, win, DateTime(2026, 12, 13, 14, 50)), isNull);
      expect(earlyLeaveBy(open, win, DateTime(2026, 12, 13, 16)), isNull);
    });

    test('العمل الإضافي المكلّف به لا يُسأل عنه', () {
      final extra = AttendanceRecord(id: 2, checkIn: DateTime(2026, 12, 13, 7), extra: true);
      expect(earlyLeaveBy(extra, win, DateTime(2026, 12, 13, 10)), isNull);
    });
  });

  group('التراجع خلال 5 دقائق', () {
    final closed = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 13, 7), checkOut: DateTime(2026, 12, 13, 12, 35));
    test('متاح خلال المهلة فقط', () {
      expect(canUndoCheckout(closed, DateTime(2026, 12, 13, 12, 39)), isTrue);
      expect(canUndoCheckout(closed, DateTime(2026, 12, 13, 12, 41)), isFalse);
      expect(canUndoCheckout(AttendanceRecord(id: 2, checkIn: DateTime(2026, 12, 13, 7)), DateTime(2026, 12, 13, 8)), isFalse);
    });
  });

  group('إكمال نفس الدوام', () {
    final closed = AttendanceRecord(id: 1, checkIn: DateTime(2026, 12, 13, 7), checkOut: DateTime(2026, 12, 13, 12, 35));

    test('حضور بعد انصراف في نفس الدوام → يُقترح إكمال نفس السجل', () {
      expect(resumableRecord([closed], win, DateTime(2026, 12, 13, 13))?.id, 1);
    });

    test('لا يُقترح إن مرّ أكثر من 4 ساعات أو خارج الدوام أو مع حضور مفتوح', () {
      final early = AttendanceRecord(id: 3, checkIn: DateTime(2026, 12, 13, 7), checkOut: DateTime(2026, 12, 13, 8));
      expect(resumableRecord([early], win, DateTime(2026, 12, 13, 12, 30)), isNull);
      expect(resumableRecord([closed], win, DateTime(2026, 12, 13, 16)), isNull);
      final open = AttendanceRecord(id: 4, checkIn: DateTime(2026, 12, 13, 13));
      expect(resumableRecord([closed, open], win, DateTime(2026, 12, 13, 13, 30)), isNull);
    });

    test('يختار آخر انصراف', () {
      final first = AttendanceRecord(id: 5, checkIn: DateTime(2026, 12, 13, 7), checkOut: DateTime(2026, 12, 13, 10));
      final second = AttendanceRecord(id: 6, checkIn: DateTime(2026, 12, 13, 10, 30), checkOut: DateTime(2026, 12, 13, 12));
      expect(resumableRecord([first, second], win, DateTime(2026, 12, 13, 12, 30))?.id, 6);
    });
  });

  group('سجل التعديلات', () {
    test('يحفظ ويسترجع، الأحدث أولًا، وبحد أقصى', () {
      var log = const AuditLog();
      log = log.add(AuditEntry(DateTime(2026, 12, 13, 12, 35), 'out', 'انصراف 12:35 م'));
      log = log.add(AuditEntry(DateTime(2026, 12, 13, 12, 36), 'undo', 'تراجع'));
      final back = AuditLog.fromJson(log.toJson());
      expect(back.items.map((e) => e.action), ['undo', 'out']);
      expect(back.items.last.at, DateTime(2026, 12, 13, 12, 35));
      for (var i = 0; i < 400; i++) {
        log = log.add(AuditEntry(DateTime(2026), 'in', '$i'));
      }
      expect(log.items.length, AuditLog.max);
    });
  });
}
