import 'dart:convert';

enum QuestSection { general, body, food }

DateTime civilDate(DateTime value) =>
    DateTime(value.year, value.month, value.day);
DateTime addCivilDays(DateTime value, int days) =>
    DateTime(value.year, value.month, value.day + days);

class QuestEvent {
  const QuestEvent({
    required this.id,
    required this.section,
    required this.date,
    required this.time,
    required this.title,
    required this.details,
    required this.type,
    this.done = false,
    this.metadata = const {},
    this.imagePaths = const [],
  });

  final String id;
  final QuestSection section;
  final String date;
  final String time;
  final String title;
  final String details;
  final String type;
  final bool done;
  final Map<String, dynamic> metadata;
  final List<String> imagePaths;

  DateTime get localDate => DateTime.parse('${date}T00:00:00');

  static String isoDate(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  QuestEvent copyWith({
    String? id,
    QuestSection? section,
    String? date,
    String? time,
    String? title,
    String? details,
    String? type,
    bool? done,
    Map<String, dynamic>? metadata,
    List<String>? imagePaths,
  }) {
    return QuestEvent(
      id: id ?? this.id,
      section: section ?? this.section,
      date: date ?? this.date,
      time: time ?? this.time,
      title: title ?? this.title,
      details: details ?? this.details,
      type: type ?? this.type,
      done: done ?? this.done,
      metadata: metadata ?? this.metadata,
      imagePaths: imagePaths ?? this.imagePaths,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'section': section.name,
    'date': date,
    'time': time,
    'title': title,
    'details': details,
    'type': type,
    'done': done,
    'metadata': metadata,
    'imagePaths': imagePaths,
  };

  factory QuestEvent.fromJson(Map<String, dynamic> json) {
    return QuestEvent(
      id: json['id'] as String,
      section: QuestSection.values.byName(json['section'] as String),
      date: json['date'] as String,
      time: json['time'] as String? ?? '12:00',
      title: json['title'] as String,
      details: json['details'] as String? ?? '',
      type: json['type'] as String? ?? 'note',
      done: json['done'] as bool? ?? false,
      metadata: json['metadata'] == null
          ? {}
          : jsonDecode(jsonEncode(json['metadata'])) as Map<String, dynamic>,
      imagePaths: (json['imagePaths'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
    );
  }
}
