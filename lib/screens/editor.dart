import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/catalog.dart';
import '../models/chapters.dart';
import '../models/question_bank.dart';
import 'reader.dart';

class Editor extends StatefulWidget {
  final String section;
  final QueryDocumentSnapshot<Data>? doc;
  const Editor({super.key, required this.section, this.doc});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  bool get notice => widget.section == notices;
  bool get test => widget.section == tests;
  Map<String, String> get types => notice ? noticeTypes : resourceTypes;
  final bulk = TextEditingController();
  final questions = <Data>[];
  final data = <String, dynamic>{};
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final source = widget.doc?.data() ?? {};
    for (final key in [
      'title',
      if (!notice) ...['subject', 'chapter', 'year'],
      if (!test) ...['category', 'link', notice ? 'message' : 'description'],
    ]) {
      data[key] = source[key] ?? '';
    }
    if (!notice && data['subject'] == '') data['subject'] = subjects.first;
    if (!notice && data['year'] == '') {
      data['year'] = (source['chapter']?.toString().isNotEmpty == true)
          ? source['chapter'].toString()
          : samplePaperYears.first;
    }
    if (!test && !types.containsKey(data['category'])) {
      data['category'] = types.keys.first;
    }
    if (notice) {
      data['isPinned'] = source['isPinned'] == true;
      data['isActive'] = source['isActive'] != false;
      data['showOnHome'] = source['showOnHome'] != false;
    }
    if (test) {
      data['durationMinutes'] = '${source['durationMinutes'] ?? 20}';
      for (final q in (source['questions'] as List? ?? []).whereType<Map>()) {
        final opts = List<String>.from(q['options'] ?? []);
        while (opts.length < 4) {
          opts.add('');
        }
        questions.add({
          ...newQuestion(),
          ...Map<String, dynamic>.from(q),
          'options': opts,
        });
      }
    }
  }

  @override
  void dispose() {
    bulk.dispose();
    super.dispose();
  }

  void invalid(String message) {
    setState(() => error = message);
    feedbackMessage(context, message);
  }

  Future<void> save() async {
    final payload = {...data};
    if (data['title'].isEmpty) return invalid('Enter a title.');
    if (notice) {
      if (data['message'].isEmpty) return invalid('Enter a notice message.');
      payload['categoryLabel'] = noticeTypes[data['category']];
    }
    if (!test &&
        (!notice || data['link'].isNotEmpty) &&
        webLink(data['link']) == null) {
      return invalid('Enter a valid web link.');
    }
    if (test) {
      if (data['chapter'].isEmpty) return invalid('Enter a chapter.');
      final duration = int.tryParse(data['durationMinutes']);
      if (duration == null || duration < 1) {
        return invalid('Enter a positive number of minutes.');
      }
      payload['durationMinutes'] = duration;
      try {
        payload['questions'] = prepareQuestions(questions);
      } on FormatException catch (e) {
        return invalid(e.message);
      }
    }
    if (!test && !notice && data['category'] == 'samplepaper') {
      final yr = (data['year']?.toString().trim().isNotEmpty == true)
          ? data['year'].toString().trim()
          : samplePaperYears.first;
      payload['year'] = yr;
      payload['chapter'] = yr;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      payload['updatedAt'] = FieldValue.serverTimestamp();
      if (widget.doc == null) {
        await FirebaseFirestore.instance.collection(widget.section).add({
          ...payload,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await widget.doc!.reference.update(payload);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        invalid('Could not save. Check your access and connection.');
      }
    }
  }

  Widget field(
    String key,
    String label, {
    int lines = 1,
    TextInputType? keyboard,
  }) => TextFormField(
    initialValue: data[key],
    decoration: InputDecoration(labelText: label),
    maxLines: lines,
    keyboardType: keyboard,
    onChanged: (v) => data[key] = v.trim(),
  );

  Widget choice(String key, String label, Map<String, String> values) =>
      DropdownButtonFormField<String>(
        initialValue: data[key],
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final e in values.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) => setState(() => data[key] = v),
      );

  void importQuestions() {
    final parsed = parseBank(bulk.text);
    if (parsed.isEmpty) {
      return invalid('No questions detected. Check the sample format.');
    }
    if (!test && !notice && data['category'] == 'samplepaper') {
      final yr = (data['year']?.toString().trim().isNotEmpty == true)
          ? data['year'].toString().trim()
          : samplePaperYears.first;
      payload['year'] = yr;
      payload['chapter'] = yr;
    }
    setState(() {
      questions.addAll(parsed);
      bulk.clear();
      error = null;
    });
    feedbackMessage(
      context,
      'Added ${parsed.length} questions. Review the answers before saving.',
    );
  }

  Widget question(int i) {
    final q = questions[i];
    final options = q['options'] as List;
    return Card(
      key: ObjectKey(q),
      color: Colors.white,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  'Question ${i + 1}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Remove question',
                  onPressed: () => setState(() => questions.removeAt(i)),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            TextFormField(
              initialValue: q['question'],
              maxLines: null,
              decoration: const InputDecoration(labelText: 'Question'),
              onChanged: (v) => q['question'] = v.trim(),
            ),
            for (int j = 0; j < options.length; j++)
              TextFormField(
                initialValue: options[j],
                decoration: InputDecoration(
                  labelText: 'Option ${String.fromCharCode(65 + j)}',
                ),
                onChanged: (v) => options[j] = v,
              ),
            DropdownButtonFormField<int>(
              initialValue:
                  q['correctOption'] >= 0 && q['correctOption'] < options.length
                  ? q['correctOption']
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Correct answer'),
              items: [
                for (int j = 0; j < options.length; j++)
                  DropdownMenuItem(
                    value: j,
                    child: Text('Option ${String.fromCharCode(65 + j)}'),
                  ),
              ],
              onChanged: (v) => q['correctOption'] = v,
            ),
            TextFormField(
              initialValue: q['explanation'],
              maxLines: null,
              decoration: const InputDecoration(labelText: 'Explanation'),
              onChanged: (v) => q['explanation'] = v.trim(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.doc == null ? 'Create' : 'Edit'} ${test
            ? 'test'
            : notice
            ? 'notice'
            : 'resource'}',
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Save'),
        ),
      ],
    ),
    body: IgnorePointer(
      ignoring: saving,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 48),
        children: [
          field('title', 'Title'),
          if (!test) choice('category', 'Category', types),
          if (!notice) ...[
            DropdownButtonFormField<String>(
              initialValue: data['subject'],
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Subject'),
              items: [
                for (final s in {...subjects, data['subject'] as String})
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: (v) {
                if (v == null) return;
                if (!test && !notice && data['category'] == 'samplepaper') {
      final yr = (data['year']?.toString().trim().isNotEmpty == true)
          ? data['year'].toString().trim()
          : samplePaperYears.first;
      payload['year'] = yr;
      payload['chapter'] = yr;
    }
    setState(() {
                  data['subject'] = v;
                  final chs = chaptersForSubject(v);
                  if (!chs.contains(data['chapter'])) {
                    data['chapter'] = chs.isNotEmpty ? chs.first : '';
                  }
                });
              },
            ),
            if (!test && data['category'] == 'samplepaper')
              Builder(
                builder: (context) {
                  final currentYr = data['year']?.toString() ?? samplePaperYears.first;
                  final years = <String>[
                    ...samplePaperYears,
                    if (currentYr.isNotEmpty && !samplePaperYears.contains(currentYr))
                      currentYr,
                  ];
                  return DropdownButtonFormField<String>(
                    initialValue: years.contains(currentYr) ? currentYr : years.first,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Exam Year'),
                    items: [
                      for (final yr in years)
                        DropdownMenuItem(value: yr, child: Text(yr)),
                    ],
                    onChanged: (v) => setState(() => data['year'] = v ?? samplePaperYears.first),
                  );
                },
              )
            else
              Builder(
                builder: (context) {
                  final subj = data['subject'] as String? ?? subjects.first;
                  final chList = chaptersForSubject(subj);
                  final currentCh = data['chapter'] as String? ?? '';
                  final options = <String>[
                    '',
                    ...chList,
                    if (currentCh.isNotEmpty && !chList.contains(currentCh))
                      currentCh,
                  ];
                  return DropdownButtonFormField<String>(
                    key: ValueKey(subj),
                    initialValue: options.contains(currentCh) ? currentCh : '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Chapter'),
                    items: [
                      for (final ch in options)
                        DropdownMenuItem(
                          value: ch,
                          child: Text(
                            ch.isEmpty ? '-- Select Chapter --' : ch,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => data['chapter'] = v ?? ''),
                  );
                },
              ),
          ],
          if (!test) ...[
            field(
              'link',
              notice ? 'Link (optional)' : 'Drive, YouTube or web link',
              keyboard: TextInputType.url,
            ),
            field(
              notice ? 'message' : 'description',
              notice ? 'Message' : 'Description',
              lines: 4,
            ),
          ],
          if (notice)
            for (final entry in const {
              'isActive': 'Publish',
              'isPinned': 'Pin notice',
              'showOnHome': 'Show on home',
            }.entries)
              SwitchListTile(
                title: Text(entry.value),
                value: data[entry.key],
                onChanged: (v) => setState(() => data[entry.key] = v),
              ),
          if (test) ...[
            field(
              'durationMinutes',
              'Duration (minutes)',
              keyboard: TextInputType.number,
            ),
            ExpansionTile(
              title: const Text('Paste question bank'),
              children: [
                TextField(
                  controller: bulk,
                  maxLines: 7,
                  decoration: const InputDecoration(
                    hintText:
                        'Q1. What is 2 + 2?\nA) 3\nB) 4\nAnswer: B\nExplanation: Two pairs make four.',
                  ),
                ),
                OutlinedButton(
                  onPressed: importQuestions,
                  child: const Text('Add pasted questions'),
                ),
              ],
            ),
            for (int i = 0; i < questions.length; i++) question(i),
            OutlinedButton.icon(
              onPressed: () => setState(() => questions.add(newQuestion())),
              icon: const Icon(Icons.add),
              label: const Text('Add question'),
            ),
          ],
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: saving ? null : save,
            child: Text(saving ? 'Saving…' : 'Save changes'),
          ),
        ],
      ),
    ),
  );
}
