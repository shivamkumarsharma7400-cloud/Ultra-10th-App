import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/catalog.dart';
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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: DropdownButton<String>(
                      value: section,
                      isExpanded: true,
                      items: [
                        for (final e in sections.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() => section = v!),
                    ),
                  ),
                  Expanded(
                    child: Catalog(
                      key: ValueKey(section),
                      section: section,
                      manage: true,
                    ),
                  ),
                ],
              ),
        floatingActionButton:
            allowed && [resources, tests, notices].contains(section)
            ? FloatingActionButton.extended(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => Editor(section: section)),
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
      await doc.reference.update({
        if (action == 'pin')
          'isPinned': data['isPinned'] != true
        else if (action == 'active')
          'isActive': data['isActive'] == false
        else
          'status': action,
        'updatedAt': FieldValue.serverTimestamp(),
      });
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
