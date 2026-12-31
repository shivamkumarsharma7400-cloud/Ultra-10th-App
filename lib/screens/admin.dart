import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/catalog.dart';
import '../services/widget_sync.dart';
import 'study_hub.dart';
import 'account.dart';
import 'editor.dart';
import 'reader.dart';

class AdminPanel extends StatefulWidget {
  final String uid;
  const AdminPanel({super.key, required this.uid});
  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> {
  String section = resources;
  String activeCategory = '';
  late final access = FirebaseFirestore.instance
      .collection(students)
      .doc(widget.uid)
      .snapshots(includeMetadataChanges: true);

  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Data>>(
    stream: access,
    builder: (context, snap) {
      final allowed =
          FirebaseAuth.instance.currentUser?.uid == widget.uid &&
          snap.data?.data()?['role'] == 'admin' &&
          snap.data?.metadata.isFromCache == false;
      return Scaffold(
        appBar: AppBar(title: const Text('Admin dashboard')),
        body: !allowed
            ? Center(
                child: Text(
                  snap.connectionState == ConnectionState.waiting
                      ? 'Verifying access…'
                      : 'Admin access unavailable.',
                ),
              )
            : Column(
                children: [
                  const _ExamDateAdminCard(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: DropdownButton<String>(
                      value: section,
                      isExpanded: true,
                      items: [
                        for (final e in sections.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() {
                        section = v!;
                        activeCategory = '';
                      }),
                    ),
                  ),
                  Expanded(
                    child: Catalog(
                      key: ValueKey(section),
                      section: section,
                      manage: true,
                      onCategoryChanged: (cat) => activeCategory = cat,
                    ),
                  ),
                ],
              ),
        floatingActionButton:
            allowed && [resources, tests, notices].contains(section)
            ? FloatingActionButton.extended(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Editor(
                      section: section,
                      initialCategory: section == resources ? activeCategory : '',
                    ),
                  ),
                ),
                label: Text(
                  section == resources
                      ? 'Add resource'
                      : section == tests
                      ? 'Create test'
                      : 'Post notice',
                ),
                icon: const Icon(Icons.add),
              )
            : null,
      );
    },
  );
}

Future<void> changeRecord(
  BuildContext context,
  RecordDoc doc,
  String action,
) async {
  final data = doc.data();
  if (action == 'edit') {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Editor(section: doc.reference.parent.id, doc: doc),
      ),
    );
    return;
  }
  final deleting = action == 'delete';
  if (deleting || doc.reference.parent.id == requests) {
    final message = deleting
        ? 'Delete ${data['title'] ?? 'this request log entry'} permanently?'
        : 'Mark ${data['requestId']} as $action? This only changes the request status.';
    if (!await confirm(context, message, deleting ? 'Delete' : 'Update')) {
      return;
    }
  }
  try {
    if (deleting) {
      await doc.reference.delete();
    } else {
      final updates = <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (action == 'pin') {
        updates['isPinned'] = data['isPinned'] != true;
      } else if (action == 'active') {
        updates['isActive'] = data['isActive'] == false;
      } else if (action == 'toggle_publish') {
        final nextPublished =
            data['status'] == 'pending' || data['published'] == false;
        updates['status'] = nextPublished ? 'published' : 'pending';
        updates['published'] = nextPublished;
      } else {
        updates['status'] = action;
      }
      await doc.reference.update(updates);
    }
  } catch (_) {
    if (context.mounted) {
      feedbackMessage(
        context,
        'Unable to save. Check your access and connection.',
      );
    }
  }
}

class AdminMenu extends StatelessWidget {
  final RecordDoc doc;
  const AdminMenu({super.key, required this.doc});
  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final section = doc.reference.parent.id;
    return PopupMenuButton<String>(
      onSelected: (v) => changeRecord(context, doc, v),
      itemBuilder: (_) => [
        if (section == requests) ...[
          for (final s in ['processed', 'rejected', 'pending'])
            if (s != data['status'])
              PopupMenuItem(value: s, child: Text('Mark $s')),
        ] else
          const PopupMenuItem(value: 'edit', child: Text('Edit')),
        if (section == tests || section == importantQuestions)
          PopupMenuItem(
            value: 'toggle_publish',
            child: Text(
              (data['status'] == 'pending' || data['published'] == false)
                  ? 'Publish'
                  : 'Move to Draft',
            ),
          ),
        if (section == notices) ...[
          PopupMenuItem(
            value: 'pin',
            child: Text(data['isPinned'] == true ? 'Unpin' : 'Pin'),
          ),
          PopupMenuItem(
            value: 'active',
            child: Text(data['isActive'] == false ? 'Publish' : 'Hide'),
          ),
        ],
        PopupMenuItem(
          value: 'delete',
          child: Text(section == requests ? 'Delete log entry' : 'Delete'),
        ),
      ],
    );
  }
}

class AdminRecord extends StatelessWidget {
  final RecordDoc doc;
  final bool requestsTab;
  const AdminRecord({super.key, required this.doc, required this.requestsTab});
  @override
  Widget build(BuildContext context) {
    final d = doc.data();
    final details = [
      if (requestsTab)
        '${d['requestId']} · ${d['status']}'
      else
        '${d['role'] ?? 'student'} · ${d['provider'] ?? 'email'}',
      d['email'],
      d['mobile'],
      d['reason'],
      d['feedback'],
      if (timeOf(d) > 0)
        MaterialLocalizations.of(
          context,
        ).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(timeOf(d))),
    ].whereType<String>().where((s) => s.isNotEmpty).join('\n');
    return Card(
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        title: Text(d['name'] ?? 'Student'),
        subtitle: SelectableText(details),
        trailing: requestsTab ? AdminMenu(doc: doc) : null,
      ),
    );
  }
}

class _ExamDateAdminCard extends StatelessWidget {
  const _ExamDateAdminCard();

  Future<void> _editExamDate(
    BuildContext context,
    String currentTitle,
    String? currentDate,
  ) async {
    final titleCtrl = TextEditingController(
      text: currentTitle.isNotEmpty ? currentTitle : 'Board Exam',
    );
    DateTime picked =
        DateTime.tryParse(currentDate ?? '') ??
        DateTime.now().add(const Duration(days: 60));

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Board Exam Countdown'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Exam Title',
                  hintText: 'e.g. Class 10 Board Exam',
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(
                  MaterialLocalizations.of(ctx).formatMediumDate(picked),
                ),
                onPressed: () async {
                  final chosen = await showDatePicker(
                    context: ctx,
                    initialDate: picked,
                    firstDate: DateTime(2025),
                    lastDate: DateTime(2035),
                  );
                  if (chosen != null) {
                    setDialogState(() => picked = chosen);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Date'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !context.mounted) return;
    final isoDate =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    try {
      await FirebaseFirestore.instance
          .collection('app_config')
          .doc('board_exam')
          .set({
            'title': titleCtrl.text.trim().isEmpty
                ? 'Board Exam'
                : titleCtrl.text.trim(),
            'examDate': isoDate,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
      await WidgetSync.syncWidget(examDate: isoDate);
      if (context.mounted) {
        feedbackMessage(context, 'Board exam date updated.');
      }
    } catch (_) {
      if (context.mounted) {
        feedbackMessage(context, 'Unable to save exam date.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Data>>(
      stream: FirebaseFirestore.instance
          .collection('app_config')
          .doc('board_exam')
          .snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final title = (data?['title'] as String?)?.trim() ?? 'Board Exam';
        final examDate = data?['examDate'] as String?;
        final parsed = examDate != null ? DateTime.tryParse(examDate) : null;
        final subtitle = parsed != null
            ? MaterialLocalizations.of(context).formatMediumDate(parsed)
            : 'No final date set';

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE1E1E1)),
          ),
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.timer_outlined, color: Color(0xFF111111)),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('Final date: $subtitle'),
            trailing: TextButton(
              onPressed: () => _editExamDate(context, title, examDate),
              child: const Text('Set Date'),
            ),
          ),
        );
      },
    );
  }
}
