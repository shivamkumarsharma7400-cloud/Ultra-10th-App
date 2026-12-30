class McqQuestion {
  final int id;
  final String question;
  final List<String> options;
  final int correctOption;
  final String explanation;

  McqQuestion.fromData(Map data)
    : id = int.tryParse('${data['id']}') ?? 1,
      question = data['question']?.toString() ?? '',
      options = (data['options'] as List? ?? [])
          .map((v) => v.toString())
          .toList(),
      correctOption = int.tryParse('${data['correctOption']}') ?? -1,
      explanation = data['explanation']?.toString() ?? '';
}

class McqTest {
  final String id, title, subject, chapter;
  final int durationMinutes;
  final List<McqQuestion> questions;

  const McqTest({
    required this.id,
    required this.title,
    required this.subject,
    required this.chapter,
    required this.durationMinutes,
    required this.questions,
  });

  McqTest.fromData(this.id, Map<String, dynamic> data)
    : title = data['title'] ?? 'Practice test',
      subject = data['subject'] ?? 'General',
      chapter = data['chapter'] ?? '',
      durationMinutes = _duration(data['durationMinutes']),
      questions = (data['questions'] as List? ?? [])
          .whereType<Map>()
          .map(McqQuestion.fromData)
          .toList();

  static int _duration(dynamic value) {
    final minutes = int.tryParse('$value') ?? 20;
    return minutes > 0 ? minutes : 20;
  }

  bool get playable =>
      questions.isNotEmpty &&
      questions.every(
        (q) =>
            q.question.trim().isNotEmpty &&
            q.options.length >= 2 &&
            q.correctOption >= 0 &&
            q.correctOption < q.options.length &&
            q.options[q.correctOption].trim().isNotEmpty,
      );
}
