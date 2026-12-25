import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/catalog.dart';
import '../models/mcq_test_model.dart';
import '../models/user_model.dart';
import '../services/firebase_service.dart';
import 'account.dart';
import 'admin.dart';
import 'auth_screen.dart';
import 'mcq_dashboard_screen.dart';
import 'reader.dart';

class StudyHub extends StatefulWidget {
  final UserModel? user;
  const StudyHub({super.key, this.user});
  @override
  State<StudyHub> createState() => _StudyHubState();
}

class _StudyHubState extends State<StudyHub> {
  int index = 0;
  static const tabs = [resources, tests, notices, 'account'];
  String? dismissed;
  late final pinned = FirebaseFirestore.instance
      .collection(notices)
      .where('isPinned', isEqualTo: true)
      .snapshots();

  void login() => Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AuthScreen()),
    (_) => false,
  );

  Future<void> logout() async {
    if (!await confirm(context, 'Sign out of Ultra 10th?', 'Sign out')) return;
    try {
      await FirebaseService().logout();
      if (mounted) login();
    } catch (_) {
      if (mounted) feedbackMessage(context, 'Could not sign out. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final tabsForUser = tabs
        .where((t) => user != null || t != notices)
        .toList();
    final section = tabsForUser[index];
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(9),
          child: ClipOval(
            child: Image.asset(
              'assets/images/ultra-10th-logo.jpg',
              fit: BoxFit.cover,
            ),
          ),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ultra 10th',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              user == null ? 'Explore Class 10' : 'Namaste, ${user.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          if (user == null)
            TextButton(onPressed: login, child: const Text('Sign in')),
          if (user?.isAdmin == true)
            IconButton(
              tooltip: 'Admin dashboard',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AdminPanel(uid: user!.uid)),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (user != null && (section == resources || section == tests))
            StreamBuilder<QuerySnapshot<Data>>(
              stream: pinned,
              builder: (context, snap) {
                final items =
                    snap.data?.docs
                        .where(
                          (d) =>
                              d['isPinned'] == true &&
                              d.data()['isActive'] != false &&
                              d.data()['showOnHome'] != false,
                        )
                        .toList() ??
                    [];
                items.sort(byDate);
                if (items.isEmpty || items.first.id == dismissed) {
                  return const SizedBox.shrink();
                }
                final item = items.first;
                return ListTile(
                  dense: true,
                  tileColor: const Color(0xffffefbe),
                  leading: const Icon(Icons.campaign_outlined),
                  title: Text(
                    item.data()['title'] ?? 'Announcement',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => readNotice(context, item.data()),
                  trailing: IconButton(
                    tooltip: 'Dismiss',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => dismissed = item.id),
                  ),
                );
              },
            ),
          Expanded(
            child: IndexedStack(
              index: index,
              children: [
                for (final tab in tabsForUser)
                  if (tab == 'account')
                    Account(user: user, onLogout: logout, onLogin: login)
                  else
                    Catalog(section: tab, onLogin: user == null ? login : null),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 70,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xffffe2a2),
        selectedIndex: index,
        onDestinationSelected: (i) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => index = i);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            label: 'Library',
          ),
          const NavigationDestination(
            icon: Icon(Icons.quiz_outlined),
            label: 'MCQ',
          ),
          if (user != null)
            const NavigationDestination(
              icon: Icon(Icons.campaign_outlined),
              label: 'Notices',
            ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: user == null ? 'Help' : 'Account',
          ),
        ],
      ),
    );
  }
}

typedef RecordDoc = QueryDocumentSnapshot<Data>;
int timeOf(Data data) {
  final value = data['submittedAt'] ?? data['createdAt'];
  return value is Timestamp ? value.millisecondsSinceEpoch : 0;
}

int byDate(RecordDoc a, RecordDoc b) =>
    timeOf(b.data()).compareTo(timeOf(a.data()));

class Catalog extends StatefulWidget {
  final String section;
  final VoidCallback? onLogin;
  final bool manage;
  const Catalog({
    super.key,
    required this.section,
    this.onLogin,
    this.manage = false,
  });
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  String category = '', subject = '', query = '';
  String get section => widget.section;
  late Stream<QuerySnapshot<Data>> feed = subscribe();
  Stream<QuerySnapshot<Data>> subscribe() =>
      FirebaseFirestore.instance.collection(section).snapshots();
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void open(RecordDoc doc) {
    if (widget.onLogin != null) {
      widget.onLogin!();
      return;
    }
    final data = doc.data();
    if (section == notices) {
      readNotice(context, data);
      return;
    }
    if (section == resources) {
      preview(context, data);
      return;
    }
    if (section == tests) {
      final test = McqTest.fromData(doc.id, data);
      if (test.playable) {
        showTestIntro(context, test);
      } else {
        feedbackMessage(
          context,
          'This test needs a correction. Please contact Ultra 10th.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = section == resources
        ? resourceTypes
        : section == notices
        ? noticeTypes
        : <String, String>{};
    final hasSubject = section == tests || section == resources;
    return StreamBuilder<QuerySnapshot<Data>>(
      stream: feed,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Unable to load this section.'),
                TextButton(
                  onPressed: () => setState(() => feed = subscribe()),
                  child: const Text('Retry'),
                ),
                if (widget.onLogin != null)
                  TextButton(
                    onPressed: widget.onLogin,
                    child: const Text('Sign in for full access'),
                  ),
              ],
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        final visible =
            docs
                .where(
                  (d) => matchesItem(
                    d.data(),
                    section,
                    subject: subject,
                    query: query,
                    category: category,
                    manage: widget.manage,
                  ),
                )
                .toList()
              ..sort(byDate);
        final subjectsHere = {
          ...subjects,
          ...docs
              .map((d) => d.data()['subject'])
              .whereType<String>()
              .where((s) => s.isNotEmpty),
          if (subject.isNotEmpty) subject,
        };
        return ListView.builder(
          key: PageStorageKey(section),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 86),
          itemCount: visible.isEmpty ? 2 : visible.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    sections[section]!,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  if (!widget.manage && section == resources)
                    Container(
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xff191919),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Cartoon lessons',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Revise a chapter with Ultra 10th.',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xffffe2a2),
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: () => openLink(
                                    context,
                                    'https://www.youtube.com/@ultra_10th',
                                  ),
                                  icon: const Icon(Icons.play_circle_outline),
                                  label: const Text('Watch on YouTube'),
                                ),
                              ],
                            ),
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              'assets/images/cartoon-learning.png',
                              width: 88,
                              height: 94,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: search,
                    onChanged: (v) => setState(() => query = v),
                    decoration: InputDecoration(
                      hintText: hasSubject
                          ? 'Search title or chapter'
                          : 'Search ${sections[section]!.toLowerCase()}',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                search.clear();
                                setState(() => query = '');
                              },
                            ),
                    ),
                  ),
                  if (types.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final e in {'': 'All', ...types}.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8, top: 6),
                              child: ChoiceChip(
                                showCheckmark: false,
                                label: Text(e.value),
                                selected: e.key == category,
                                onSelected: (_) =>
                                    setState(() => category = e.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      if (hasSubject)
                        Expanded(
                          child: DropdownButton<String>(
                            value: subject,
                            isExpanded: true,
                            underline: const SizedBox(),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('All subjects'),
                              ),
                              for (final s in subjectsHere)
                                DropdownMenuItem(
                                  value: s,
                                  child: Text(
                                    s,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (s) => setState(() => subject = s ?? ''),
                          ),
                        )
                      else
                        const Spacer(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 8,
                        ),
                        child: Text(
                          '${visible.length} ${visible.length == 1 ? 'item' : 'items'}',
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }
            if (visible.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Text(
                  query.isEmpty && category.isEmpty && subject.isEmpty
                      ? 'Nothing published yet.'
                      : 'No results. Try changing your filters.',
                  textAlign: TextAlign.center,
                ),
              );
            }
            final doc = visible[i - 1];
            if (section == students || section == requests) {
              return AdminRecord(doc: doc, requestsTab: section == requests);
            }
            final data = doc.data();
            final meta = <String>[
              if (data['isPinned'] == true) 'Pinned',
              if (data['isActive'] == false) 'Hidden',
              if (types.containsKey(data['category'])) types[data['category']]!,
              if (data['subject'] != null) data['subject'],
              if (section == notices && timeOf(data) > 0)
                MaterialLocalizations.of(context).formatShortDate(
                  DateTime.fromMillisecondsSinceEpoch(timeOf(data)),
                ),
            ];
            final details = [
              data['chapter'],
              data['description'],
              data['message'],
              if (section == tests)
                '${(data['questions'] as List?)?.length ?? 0} questions · ${data['durationMinutes'] ?? 20} min',
            ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
            return Card(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => open(doc),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              meta.join(' · '),
                              style: const TextStyle(
                                color: Color(0xff755720),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              data['title'] ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            if (details.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                  details,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.black54),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (widget.manage)
                        AdminMenu(doc: doc)
                      else
                        Icon(
                          widget.onLogin != null
                              ? Icons.lock_outline
                              : Icons.chevron_right,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
