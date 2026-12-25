import 'catalog.dart';

Data newQuestion() => {
  'question': '',
  'options': ['', '', '', ''],
  'correctOption': 0,
  'explanation': '',
};

List<Data> parseBank(String text) {
  final start = RegExp(
    r'^(?:(?:q(?:uestion)?\.?\s*)?\d+[.:)]|q(?:uestion)?\s*[:.-])\s*(.+)',
    caseSensitive: false,
  );
  final option = RegExp(
    r'^[\[(]?([A-D1-4])(?:[)\].:]|\s)\s*(.+)',
    caseSensitive: false,
  );
  final answer = RegExp(
    r'^(?:ans(?:wer)?|correct(?:\s*option)?)\s*[:=-]\s*([A-D1-4])\b',
    caseSensitive: false,
  );
  final hint = RegExp(
    r'^(?:explanation|solution|hint)\s*[:=-]\s*(.+)',
    caseSensitive: false,
  );
  int index(String mark) => 'ABCD1234'.indexOf(mark.toUpperCase()) % 4;
  final result = <Data>[];
  Data? current;
  int next = 0;
  for (final line
      in text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
    final q = start.firstMatch(line),
        opt = option.firstMatch(line),
        ans = answer.firstMatch(line),
        exp = hint.firstMatch(line);
    if (current != null && ans != null) {
      current['correctOption'] = index(ans[1]!);
    } else if (current != null && exp != null) {
      current['explanation'] = exp[1]!;
    } else if (current != null &&
        opt != null &&
        index(opt[1]!) == next &&
        current['correctOption'] == -1) {
      current['options'][next++] = opt[2]!.trim();
    } else if (q != null) {
      current = newQuestion()
        ..['question'] = q[1]!
        ..['correctOption'] = -1;
      next = 0;
      result.add(current);
    } else if (current != null) {
      if (next == 0) {
        current['question'] += ' $line';
      } else if (current['correctOption'] != -1) {
        current['explanation'] +=
            '${current['explanation'] == '' ? '' : ' '}$line';
      } else {
        current['options'][next - 1] += ' $line';
      }
    }
  }
  return result;
}

List<Data> prepareQuestions(List<Data> questions) {
  if (questions.isEmpty) {
    throw const FormatException('Add at least one question.');
  }
  return List.generate(questions.length, (i) {
    final q = questions[i];
    final opts = (q['options'] as List)
        .map((s) => s.toString().trim())
        .toList();
    final correct = q['correctOption'] as int;
    if (q['question'].trim().isEmpty ||
        opts.where((v) => v.isNotEmpty).length < 2 ||
        correct < 0 ||
        correct >= opts.length ||
        opts[correct].isEmpty) {
      throw FormatException(
        'Check question ${i + 1}, its options and correct answer.',
      );
    }
    return {
      ...q,
      'id': i + 1,
      'options': opts.where((v) => v.isNotEmpty).toList(),
      'correctOption': opts.take(correct).where((v) => v.isNotEmpty).length,
    };
  });
}
