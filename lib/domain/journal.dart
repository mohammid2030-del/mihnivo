import 'dart:convert';

/// يومياتي الوظيفية: سجل خاص داخل قاعدة البيانات المشفرة، والمرفقات داخل الخزنة المشفرة.

enum JournalCategory {
  note('ملاحظة', 0xFF9AA6B8),
  task('مهمة منجزة', 0xFF34D399),
  meeting('اجتماع', 0xFF3D8BFF),
  achievement('إنجاز', 0xFFF5A623),
  event('حدث مهم', 0xFFEC6A9C),
  idea('فكرة أو مقترح', 0xFF8B7CF6);

  final String label;
  final int color;
  const JournalCategory(this.label, this.color);
}

class JournalAttachment {
  final String id; // معرّف الملف في الخزنة
  final String name;
  final String ext;
  const JournalAttachment(this.id, this.name, this.ext);
  bool get isImage => const ['jpg', 'jpeg', 'png', 'heic', 'webp'].contains(ext.toLowerCase());
  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'e': ext};
  factory JournalAttachment.fromJson(Map<String, dynamic> j) =>
      JournalAttachment(j['id'] as String, j['n'] as String? ?? '', j['e'] as String? ?? '');
}

class JournalEntry {
  final int? id;
  final DateTime day;
  final JournalCategory category;
  final String title;
  final String body;
  final int mood; // تقييمك لليوم 0 = بدون، 1–5
  final List<JournalAttachment> attachments;
  const JournalEntry({
    this.id,
    required this.day,
    required this.category,
    this.title = '',
    this.body = '',
    this.mood = 0,
    this.attachments = const [],
  });

  JournalEntry copyWith({int? id, DateTime? day, JournalCategory? category, String? title, String? body, int? mood, List<JournalAttachment>? attachments}) =>
      JournalEntry(
        id: id ?? this.id,
        day: day ?? this.day,
        category: category ?? this.category,
        title: title ?? this.title,
        body: body ?? this.body,
        mood: mood ?? this.mood,
        attachments: attachments ?? this.attachments,
      );

  Map<String, Object?> toRow() => {
        if (id != null) 'id': id,
        'day': DateTime(day.year, day.month, day.day).millisecondsSinceEpoch,
        'category': category.name,
        'title': title,
        'body': body,
        'mood': mood,
        'attachments': jsonEncode(attachments.map((e) => e.toJson()).toList()),
      };

  factory JournalEntry.fromRow(Map<String, Object?> r) => JournalEntry(
        id: r['id'] as int?,
        day: DateTime.fromMillisecondsSinceEpoch((r['day'] as num).toInt()),
        category: JournalCategory.values.asNameMap()[r['category']] ?? JournalCategory.note,
        title: r['title'] as String? ?? '',
        body: r['body'] as String? ?? '',
        mood: (r['mood'] as num? ?? 0).toInt(),
        attachments: ((jsonDecode(r['attachments'] as String? ?? '[]') as List))
            .map((e) => JournalAttachment.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// تطبيع النص العربي للبحث: إزالة التشكيل والتطويل وتوحيد الألف والياء والتاء المربوطة.
String normalizeAr(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[ً-ْـ]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

List<JournalEntry> filterJournal(
  List<JournalEntry> all, {
  String query = '',
  Set<JournalCategory> categories = const {},
  DateTime? from,
  DateTime? to,
}) {
  final q = normalizeAr(query.trim());
  return all.where((e) {
    if (categories.isNotEmpty && !categories.contains(e.category)) return false;
    if (from != null && e.day.isBefore(DateTime(from.year, from.month, from.day))) return false;
    if (to != null && e.day.isAfter(DateTime(to.year, to.month, to.day))) return false;
    if (q.isEmpty) return true;
    return normalizeAr('${e.title} ${e.body} ${e.category.label}').contains(q);
  }).toList()
    ..sort((a, b) => b.day.compareTo(a.day) != 0 ? b.day.compareTo(a.day) : (b.id ?? 0).compareTo(a.id ?? 0));
}
