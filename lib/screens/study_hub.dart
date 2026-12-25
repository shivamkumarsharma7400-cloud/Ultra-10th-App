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
  final String initialCategory;
  final bool standaloneScreen;
  const Catalog({
    super.key,
    required this.section,
    this.onLogin,
    this.manage = false,
    this.initialCategory = '',
    this.standaloneScreen = false,
  });
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  late String category = widget.initialCategory;
  String subject = '', query = '';
  String get section => widget.section;
  late Stream<QuerySnapshot<Data>> feed = subscribe();
  Stream<QuerySnapshot<Data>> subscribe() =>
      FirebaseFirestore.instance.collection(section).snapshots();
  final search = TextEditingController();

  void openCategoryScreen(String catKey, String title) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: Catalog(
            section: section,
            onLogin: widget.onLogin,
            manage: widget.manage,
            initialCategory: catKey,
            standaloneScreen: true,
          ),
        ),
      ),
    );
  }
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
                  if (!widget.standaloneScreen)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          TextButton(
                            onPressed: () => openCategoryScreen(
                              category,
                              category.isEmpty
                                  ? 'All Resources'
                                  : (resourceTypes[category] ?? 'Resources'),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('View all'),
                                SizedBox(width: 4),
                                Icon(Icons.chevron_right, size: 18),
                              ],
                            ),
                          ),
                      ],
                    ),
                  if (!widget.manage &&
                      !widget.standaloneScreen &&
                      section == resources) ...[
                    Container(
                      margin: const EdgeInsets.only(top: 14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE1E1E1)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/ultra-10th-banner.jpg',
                        width: double.infinity,
                        fit: BoxFit.fitWidth,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _DashboardWidgets(),
                  ],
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
                                onSelected: (_) {
                                  if (!widget.standaloneScreen &&
                                      !widget.manage &&
                                      section == resources &&
                                      e.key.isNotEmpty) {
                                    openCategoryScreen(e.key, e.value);
                                  } else {
                                    setState(() => category = e.key);
                                  }
                                },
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

class _DashboardWidgets extends StatelessWidget {
  const _DashboardWidgets();

  int? _daysRemaining(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(isoDate.trim());
    if (parsed == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(parsed.year, parsed.month, parsed.day);
    return target.difference(today).inDays;
  }

  String _formatDate(BuildContext context, String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return 'Not set yet';
    final parsed = DateTime.tryParse(isoDate.trim());
    if (parsed == null) return isoDate;
    return MaterialLocalizations.of(context).formatMediumDate(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        // 1. Board Exam Countdown Widget
        Expanded(
          child: StreamBuilder<DocumentSnapshot<Data>>(
            stream: FirebaseFirestore.instance
                .collection('app_config')
                .doc('board_exam')
                .snapshots(),
            builder: (context, snap) {
              final data = snap.data?.data();
              final title = (data?['title'] as String?)?.trim();
              final examDate = data?['examDate'] as String?;
              final days = _daysRemaining(examDate);
              final label = (title != null && title.isNotEmpty)
                  ? title
                  : 'Board Exam';
              final displayCount = days == null
                  ? '--'
                  : (days < 0 ? '0' : '$days');
              final subText = days == null
                  ? 'Date soon'
                  : days == 0
                  ? 'Exam today!'
                  : days < 0
                  ? 'Started'
                  : days == 1
                  ? '1 day left'
                  : 'Days left';

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE1E1E1)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF111111),
                        border: Border.all(
                          color: const Color(0xFFDEDEDE),
                          width: 3,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            displayCount,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subText.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    Text(
                      _formatDate(context, examDate),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 10),
        // 2. Recent Notice Widget
        Expanded(
          child: StreamBuilder<QuerySnapshot<Data>>(
            stream: FirebaseFirestore.instance.collection(notices).snapshots(),
            builder: (context, snap) {
              final items =
                  snap.data?.docs
                      .where((d) => d.data()['isActive'] != false)
                      .toList() ??
                  [];
              items.sort(byDate);
              final latest = items.isNotEmpty ? items.first : null;
              final latestData = latest?.data();
              final dateMs = latestData != null ? timeOf(latestData) : 0;

              return Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: latestData != null
                      ? () => readNotice(context, latestData)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE1E1E1)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: const [
                            Icon(
                              Icons.campaign_outlined,
                              size: 16,
                              color: Color(0xFF111111),
                            ),
                            SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'RECENT NOTICE',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                  color: Color(0xFF606060),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          latestData?['title'] as String? ??
                              'No new notices yet.',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: Color(0xFF111111),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                dateMs > 0
                                    ? MaterialLocalizations.of(context)
                                          .formatShortDate(
                                            DateTime.fromMillisecondsSinceEpoch(
                                              dateMs,
                                            ),
                                          )
                                    : 'Updates here',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ),
                            if (latestData != null)
                              const Icon(
                                Icons.chevron_right,
                                size: 16,
                                color: Colors.black54,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
      ),
    );
  }
}
