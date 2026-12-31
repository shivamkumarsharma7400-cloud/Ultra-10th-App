import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/catalog.dart';
import '../models/chapters.dart';
import '../models/mcq_test_model.dart';
import '../models/user_model.dart';
import '../services/firebase_service.dart';
import '../services/local_store.dart';
import '../services/widget_sync.dart';
import '../widgets/study_art.dart';
import 'account.dart';
import 'admin.dart';
import 'auth_screen.dart';
import 'mcq_dashboard_screen.dart';
import 'reader.dart';

const _ink = Color(0xFF111111);
const _muted = Color(0xFF666666);
const _line = Color(0xFFE1E1E1);
const _surface = Color(0xFFFFFFFF);
const _bg = Color(0xFFF7F7F7);

typedef RecordDoc = QueryDocumentSnapshot<Data>;

int timeOf(Data data) {
  final value = data['submittedAt'] ?? data['createdAt'];
  return value is Timestamp ? value.millisecondsSinceEpoch : 0;
}

int byDate(RecordDoc a, RecordDoc b) =>
    timeOf(b.data()).compareTo(timeOf(a.data()));

class StudyHub extends StatefulWidget {
  final UserModel? user;
  const StudyHub({super.key, this.user});
  @override
  State<StudyHub> createState() => _StudyHubState();
}

class _StudyHubState extends State<StudyHub> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int index = 0;
  final _visited = <int>{0};
  late final _subjectFeed = FirebaseFirestore.instance.collection(tests).snapshots();

  StreamSubscription<DocumentSnapshot<Data>>? _examSub;
  StreamSubscription<QuerySnapshot<Data>>? _noticeSub;
  bool _widgetPromptShown = false;

  @override
  void initState() {
    super.initState();
    _startWidgetSync();
    if (widget.user != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAndPromptWidget();
      });
    }
  }

  Future<void> _checkAndPromptWidget() async {
    if (!mounted || _widgetPromptShown || widget.user == null) return;
    _widgetPromptShown = true;
    final has = await WidgetSync.hasWidget();
    if (has || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/ultra-10th-logo.jpg',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Add Home Screen Widget',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'See latest notices and your Board Exam countdown right on your phone home screen.',
          style: TextStyle(fontSize: 14, color: _muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(foregroundColor: _muted),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final ok = await WidgetSync.requestPinWidget();
              if (!ok && mounted) {
                feedbackMessage(
                  context,
                  'Long-press Home Screen → Widgets → Ultra 10th to add.',
                );
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: _ink,
              foregroundColor: _surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Add Widget',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _startWidgetSync() {
    final db = FirebaseFirestore.instance;
    _examSub = db.collection('app_config').doc('board_exam').snapshots().listen(
      (snap) {
        final examDate = snap.data()?['examDate'] as String?;
        if (examDate != null && examDate.isNotEmpty) {
          WidgetSync.syncWidget(examDate: examDate);
        }
      },
      onError: (_) {},
    );
    _noticeSub = db.collection(notices).snapshots().listen((snap) {
      final active = snap.docs
          .where((d) => d.data()['isActive'] != false)
          .toList()
        ..sort(byDate);
      if (active.isNotEmpty) {
        final data = active.first.data();
        WidgetSync.syncWidget(
          noticeTitle: data['title'] as String?,
          noticeBody: data['message'] as String?,
        );
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _examSub?.cancel();
    _noticeSub?.cancel();
    super.dispose();
  }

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

  void _openCategory(
    String section, {
    String category = '',
    String subject = '',
    String? title,
  }) {
    final effectiveSection = category == 'questions'
        ? importantQuestions
        : section;
    final effectiveCategory = category == 'questions' ? '' : category;
    final label = title ??
        (effectiveSection == tests
            ? (subject.isEmpty ? 'MCQ Tests' : '$subject MCQ Tests')
            : effectiveSection == importantQuestions
            ? (subject.isEmpty
                  ? 'Important Questions'
                  : '$subject Important Questions')
            : (effectiveCategory.isEmpty
                  ? (subject.isEmpty ? 'All Resources' : subject)
                  : (subject.isEmpty
                        ? (resourceTypes[effectiveCategory] ?? 'Resources')
                        : '$subject ${resourceTypes[effectiveCategory] ?? ''}')));
    openPage(
      context,
      (_) => Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _surface,
          foregroundColor: _ink,
          title: Text(
            label.trim(),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, thickness: 1, color: _line),
          ),
        ),
        body: Catalog(
          section: effectiveSection,
          onLogin: widget.user == null ? login : null,
          initialCategory: effectiveCategory,
          initialSubject: subject,
          standaloneScreen: true,
        ),
      ),
    );
  }

  void _switchTab(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _visited.add(i);
      index = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final hasNotices = user != null;
    final tabsForUser = [
      'home',
      tests,
      if (hasNotices) notices,
      'account',
    ];
    final safeIndex = index < tabsForUser.length ? index : 0;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        foregroundColor: _ink,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/ultra-10th-logo.jpg',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(child: Text(
              'Ultra 10th',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _ink,
              ),
            )),
          ],
        ),
        actions: [
          if (user == null)
            TextButton(
              onPressed: login,
              style: TextButton.styleFrom(foregroundColor: _ink),
              child: const Text(
                'Sign in',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu_rounded, size: 26, color: _ink),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
          const SizedBox(width: 4),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _line),
        ),
      ),
      endDrawer: _AppMenuDrawer(
        user: user,
        onSelectTab: (tab) {
          Navigator.pop(context);
          final target = tabsForUser.indexOf(tab);
          if (target >= 0) {
            _switchTab(target);
          } else if (tab == notices && user == null) {
            login();
          }
        },
        onOpenCategory: (section, cat, title) {
          Navigator.pop(context);
          _openCategory(section, category: cat, title: title);
        },
        onOpenAdmin: user?.isAdmin == true
            ? () {
                Navigator.pop(context);
                openPage(
                  context,
                  (_) => AdminPanel(uid: user!.uid),
                );
              }
            : null,
        onLogout: logout,
        onLogin: login,
      ),
      body: IndexedStack(
        index: safeIndex,
        children: [
          for (final tab in tabsForUser)
            if (!_visited.contains(tabsForUser.indexOf(tab)))
              const SizedBox.shrink()
            else if (tab == 'home')
              _HomeDashboard(
                user: user,
                onLogin: user == null ? login : null,
                onOpenCategory: _openCategory,
              )
            else if (tab == tests)
              _McqSubjectListScreen(
                feed: _subjectFeed,
                onOpenSubject: (subject) => _openCategory(
                  tests,
                  subject: subject.name,
                  title: '${subject.name} MCQ Tests',
                ),
              )
            else if (tab == 'account')
              Account(user: user, onLogout: logout, onLogin: login)
            else
              Catalog(section: tab, onLogin: user == null ? login : null),
        ],
      ),
    );
  }
}

class _McqSubjectListScreen extends StatelessWidget {
  final ValueChanged<StudySubjectMeta> onOpenSubject;

  final Stream<QuerySnapshot<Data>> feed;
  const _McqSubjectListScreen({required this.onOpenSubject, required this.feed});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Data>>(
      stream: feed,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Could not load tests. Check your connection.'));
        }
        if (!snap.hasData) return const _LoadingRows();
        final docs = snap.data!.docs;
        final counts = <String, int>{};
        for (final doc in docs) {
          final data = doc.data();
          final name = data['subject'];
          if (name is String && matchesItem(data, tests)) {
            counts[name] = (counts[name] ?? 0) + 1;
          }
        }
        return ListView(
          key: const PageStorageKey('mcq_subject_list'),
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 98),
          children: [
            const Text(
              'MCQ Tests',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Select a subject to view chapter tests',
              style: TextStyle(fontSize: 13.5, color: _muted),
            ),
            const SizedBox(height: 16),
            for (final subj in studySubjectCards) ...[
              _McqSubjectTile(
                subject: subj,
                count: counts[subj.name] ?? 0,
                onTap: () => onOpenSubject(subj),
              ),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }
}
class _McqSubjectTile extends StatelessWidget {
  final StudySubjectMeta subject;
  final int count;
  final VoidCallback onTap;

  const _McqSubjectTile({
    required this.subject,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final topGrad = Color.lerp(subject.base, Colors.white, 0.08)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 86,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [topGrad, subject.base, subject.shade],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: _GridOverlayPainter(color: Colors.white.withValues(alpha: 0.14)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: _SubjectGlyph(symbol: subject.symbol),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subject.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$count ${count == 1 ? 'chapter test' : 'chapter tests'}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 26,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SubjectGlyph extends StatelessWidget {
  final String symbol;
  const _SubjectGlyph({required this.symbol});

  @override
  Widget build(BuildContext context) {
    if (symbol == 'atom') {
      return const Icon(Icons.science_outlined, color: Colors.white, size: 30);
    }
    if (symbol == 'globe') {
      return const Icon(Icons.public_rounded, color: Colors.white, size: 30);
    }
    return Text(
      symbol,
      style: TextStyle(
        color: Colors.white,
        fontSize: symbol == 'Aa' ? 24 : 28,
        fontWeight: FontWeight.w900,
        height: 1,
      ),
    );
  }
}

class _GridOverlayPainter extends CustomPainter {
  final Color color;
  _GridOverlayPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    const step = 24.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GridOverlayPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _AppMenuDrawer extends StatelessWidget {
  final UserModel? user;
  final ValueChanged<String> onSelectTab;
  final void Function(String section, String category, String title)
      onOpenCategory;
  final VoidCallback? onOpenAdmin;
  final VoidCallback onLogout;
  final VoidCallback onLogin;

  const _AppMenuDrawer({
    required this.user,
    required this.onSelectTab,
    required this.onOpenCategory,
    required this.onOpenAdmin,
    required this.onLogout,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: _surface,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _line)),
              ),
              child: Row(
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/images/ultra-10th-logo.jpg',
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ultra 10th',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.name ?? 'Guest Student',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: _muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  _DrawerTile(
                    icon: Icons.home_outlined,
                    label: 'Home',
                    onTap: () => onSelectTab('home'),
                  ),
                  _DrawerTile(
                    icon: Icons.play_circle_outline_rounded,
                    label: 'Videos',
                    onTap: () => onOpenCategory(resources, 'videos', 'Videos'),
                  ),
                  _DrawerTile(
                    icon: Icons.menu_book_outlined,
                    label: 'Notes',
                    onTap: () => onOpenCategory(resources, 'notes', 'Notes'),
                  ),
                  _DrawerTile(
                    icon: Icons.quiz_outlined,
                    label: 'MCQ Tests',
                    onTap: () => onSelectTab(tests),
                  ),
                  _DrawerTile(
                    icon: Icons.auto_stories_outlined,
                    label: 'E-Books',
                    onTap: () =>
                        onOpenCategory(resources, 'ebooks', 'E-Books'),
                  ),
                  _DrawerTile(
                    icon: Icons.help_outline_rounded,
                    label: 'Important Questions',
                    onTap: () => onOpenCategory(
                      resources,
                      'questions',
                      'Important Questions',
                    ),
                  ),
                  _DrawerTile(
                    icon: Icons.assignment_outlined,
                    label: 'Sample Papers',
                    onTap: () => onOpenCategory(
                      resources,
                      'samplepaper',
                      'Sample Papers',
                    ),
                  ),
                  const Divider(height: 18, color: _line),
                  _DrawerTile(
                    icon: Icons.campaign_outlined,
                    label: 'Notice Board',
                    onTap: () => onSelectTab(notices),
                  ),
                  _DrawerTile(
                    icon: Icons.person_outline_rounded,
                    label: user == null ? 'Help' : 'Account',
                    onTap: () => onSelectTab('account'),
                  ),
                  if (onOpenAdmin != null)
                    _DrawerTile(
                      icon: Icons.admin_panel_settings_outlined,
                      label: 'Admin Dashboard',
                      onTap: onOpenAdmin!,
                    ),
                  _DrawerTile(
                    icon: Icons.video_library_outlined,
                    label: 'YouTube Classroom',
                    onTap: () {
                      Navigator.pop(context);
                      openLink(context, 'https://www.youtube.com/@ultra_10th');
                    },
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _line)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: user != null
                    ? OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          onLogout();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: const BorderSide(color: _ink),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text(
                          'Sign out',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      )
                    : FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                          onLogin();
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: _ink,
                          foregroundColor: _surface,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Sign in',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _DrawerTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 21, color: _ink),
      title: Text(
        label,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: _ink,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _ShelfConfig {
  final String title;
  final String section;
  final String category;
  final String artType;
  const _ShelfConfig({
    required this.title,
    required this.section,
    required this.category,
    required this.artType,
  });
}

const _shelves = <_ShelfConfig>[
  _ShelfConfig(
    title: 'Videos',
    section: resources,
    category: 'videos',
    artType: 'videos',
  ),
  _ShelfConfig(
    title: 'Notes',
    section: resources,
    category: 'notes',
    artType: 'notes',
  ),
  _ShelfConfig(
    title: 'MCQ Tests',
    section: tests,
    category: '',
    artType: 'mcq',
  ),
  _ShelfConfig(
    title: 'E-Books',
    section: resources,
    category: 'ebooks',
    artType: 'ebooks',
  ),
  _ShelfConfig(
    title: 'Important Questions',
    section: resources,
    category: 'questions',
    artType: 'questions',
  ),
  _ShelfConfig(
    title: 'Sample Papers',
    section: resources,
    category: 'samplepaper',
    artType: 'samplepaper',
  ),
];

class _HomeDashboard extends StatefulWidget {
  final UserModel? user;
  final VoidCallback? onLogin;
  final void Function(
    String section, {
    String category,
    String subject,
    String? title,
  }) onOpenCategory;

  const _HomeDashboard({
    required this.user,
    required this.onLogin,
    required this.onOpenCategory,
  });

  @override
  State<_HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<_HomeDashboard> {
  final _searchCtrl = TextEditingController();
  final _debounce = SearchDelay();

  void _applySearch(String value) {
    _debounce.cancel();
    if (value == _query) return;
    setState(() {
      _query = value;
    });
  }

  String _query = '';

  late final _resourcesStream =
      FirebaseFirestore.instance.collection(resources).snapshots();
  late final _testsStream =
      FirebaseFirestore.instance.collection(tests).snapshots();

  @override
  void dispose() {
    _debounce.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user?.name.trim();
    final greetingName = (name != null && name.isNotEmpty) ? name : 'Student';
    final searching = _query.trim().isNotEmpty;

    return ListView(
      key: const PageStorageKey('home_dashboard'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: _pageInsets(context),
      children: [
        RichText(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            style: const TextStyle(
              fontSize: 22,
              color: _ink,
              letterSpacing: -0.4,
            ),
            children: [
              const TextSpan(
                text: 'Hello, ',
                style: TextStyle(fontWeight: FontWeight.w400),
              ),
              TextSpan(
                text: greetingName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: 5,
            child: Image.asset(
              'assets/images/ultra-10th-banner.webp',
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Text(
              'Explore',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _ink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => _debounce.run(v, _applySearch),
                  onSubmitted: _applySearch,
                  style: const TextStyle(fontSize: 13.5, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search chapters…',
                    hintStyle: const TextStyle(fontSize: 13, color: _muted),
                    filled: true,
                    fillColor: _surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 0,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: _line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: _ink, width: 1.4),
                    ),
                    suffixIcon: _query.isEmpty
                        ? const Icon(Icons.search_rounded, size: 19, color: _ink)
                        : IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: _ink,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              _applySearch('');
                            },
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (searching)
          _LiveSearchResults(
            query: _query,
            resourcesStream: _resourcesStream,
            testsStream: _testsStream,
            onLogin: widget.onLogin,
          )
        else
          for (final shelf in _shelves) ...[
            _CategoryShelf(
              shelf: shelf,
              onViewAll: () => widget.onOpenCategory(
                shelf.section,
                category: shelf.category,
                title: shelf.title,
              ),
              onTapSubject: (subject) => widget.onOpenCategory(
                shelf.section,
                category: shelf.category,
                subject: subject.name,
                title: '${subject.shortLabel} ${shelf.title}',
              ),
            ),
            if (shelf.category == 'videos') ...[
              const SizedBox(height: 18),
              _RecentActivitySection(
                onLogin: widget.onLogin,
                onOpenCategory: widget.onOpenCategory,
              ),
            ],
            const SizedBox(height: 22),
          ],
      ],
    );
  }
}

class _LiveSearchResults extends StatelessWidget {
  final String query;
  final Stream<QuerySnapshot<Data>> resourcesStream;
  final Stream<QuerySnapshot<Data>> testsStream;
  final VoidCallback? onLogin;

  const _LiveSearchResults({
    required this.query,
    required this.resourcesStream,
    required this.testsStream,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Data>>(
      stream: resourcesStream,
      builder: (context, resSnap) {
        return StreamBuilder<QuerySnapshot<Data>>(
          stream: testsStream,
          builder: (context, testSnap) {
            final resMatches = (resSnap.data?.docs ?? [])
                .where((d) => matchesItem(d.data(), resources, query: query))
                .toList()
              ..sort(byDate);
            final testMatches = (testSnap.data?.docs ?? [])
                .where((d) => matchesItem(d.data(), tests, query: query))
                .toList()
              ..sort(byDate);

            if (resSnap.hasError || testSnap.hasError) {
              return const Text('Search unavailable. Check your connection and try again.');
            }
            if (!resSnap.hasData || !testSnap.hasData) {
              return const _LoadingRows();
            }
            if (resMatches.isEmpty && testMatches.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'No matching chapters or tests found.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 14),
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (resMatches.isNotEmpty) ...[
                  Text(
                    'Resources (${resMatches.length})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final doc in resMatches.take(15))
                    _SearchResultCard(
                      label: [
                        resourceTypes[doc.data()['category']] ?? 'Resource',
                        doc.data()['subject'],
                      ].whereType<String>().join(' · '),
                      title: doc.data()['title'] ?? '',
                      subtitle: doc.data()['chapter'] ?? '',
                      locked: onLogin != null,
                      onTap: () {
                        if (onLogin != null) {
                          onLogin!();
                        } else {
                          preview(context, doc.data());
                        }
                      },
                    ),
                  const SizedBox(height: 12),
                ],
                if (testMatches.isNotEmpty) ...[
                  Text(
                    'MCQ Tests (${testMatches.length})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final doc in testMatches.take(15))
                    _SearchResultCard(
                      label: [
                        'MCQ Test',
                        doc.data()['subject'],
                      ].whereType<String>().join(' · '),
                      title: doc.data()['title'] ?? '',
                      subtitle:
                          '${(doc.data()['questions'] as List?)?.length ?? 0} questions',
                      locked: onLogin != null,
                      onTap: () {
                        if (onLogin != null) {
                          onLogin!();
                          return;
                        }
                        final test = McqTest.fromData(doc.id, doc.data());
                        if (test.playable) {
                          showTestIntro(context, test);
                        } else {
                          feedbackMessage(
                            context,
                            'This test needs a correction. Please contact Ultra 10th.',
                          );
                        }
                      },
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}
class _SearchResultCard extends StatelessWidget {
  final String label;
  final String title;
  final String subtitle;
  final bool locked;
  final VoidCallback onTap;

  const _SearchResultCard({
    required this.label,
    required this.title,
    required this.subtitle,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: ListTile(
        onTap: onTap,
        title: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _muted,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: _muted),
              ),
          ],
        ),
        trailing: Icon(
          locked ? Icons.lock_outline : Icons.chevron_right_rounded,
          size: 20,
          color: _ink,
        ),
      ),
    );
  }
}

class _CategoryShelf extends StatefulWidget {
  final _ShelfConfig shelf;
  final VoidCallback onViewAll;
  final ValueChanged<StudySubjectMeta> onTapSubject;

  const _CategoryShelf({
    required this.shelf,
    required this.onViewAll,
    required this.onTapSubject,
  });

  @override
  State<_CategoryShelf> createState() => _CategoryShelfState();
}

class _CategoryShelfState extends State<_CategoryShelf>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _railController = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _railController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final shelf = widget.shelf;
    final screenW = MediaQuery.sizeOf(context).width;
    // 1.5x bigger cards with 4:3 aspect ratio (~1.75 cards visible across mobile)
    final cardWidth = ((screenW - 32 - 14) / 1.78).clamp(182.0, 232.0);
    final cardHeight = cardWidth * 0.75;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              shelf.title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _ink,
              ),
            ),
            InkWell(
              onTap: widget.onViewAll,
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 18, color: _ink),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        SizedBox(
          height: cardHeight + 30,
          child: ListView.separated(
            key: PageStorageKey('shelf_${shelf.artType}'),
            controller: _railController,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            itemCount: studySubjectCards.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final subj = studySubjectCards[i];
              return StudyPosterCard(
                category: shelf.artType,
                subject: subj,
                width: cardWidth,
                onTap: () => widget.onTapSubject(subj),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _VideoThumbnail extends StatelessWidget {
  final String? link;
  const _VideoThumbnail({required this.link});

  @override
  Widget build(BuildContext context) {
    final thumbUrl = link != null ? youtubeThumbnailUrl(link!) : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 112,
        height: 63, // Exact 16:9 ratio
        child: thumbUrl == null
            ? _fallback()
            : Image.network(
                thumbUrl,
                cacheWidth: (112 * MediaQuery.devicePixelRatioOf(context)).ceil(),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(),
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : _fallback(loading: true),
              ),
      ),
    );
  }

  Widget _fallback({bool loading = false}) => Container(
        color: const Color(0xFFF0F0F0),
        alignment: Alignment.center,
        child: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: _ink),
              )
            : const Icon(Icons.play_circle_outline_rounded, size: 28, color: _ink),
      );
}

class Catalog extends StatefulWidget {
  final String section;
  final VoidCallback? onLogin;
  final bool manage;
  final String initialCategory;
  final String initialSubject;
  final bool standaloneScreen;
  final ValueChanged<String>? onCategoryChanged;
  const Catalog({
    super.key,
    required this.section,
    this.onLogin,
    this.manage = false,
    this.initialCategory = '',
    this.initialSubject = '',
    this.standaloneScreen = false,
    this.onCategoryChanged,
  });
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  late String category = widget.initialCategory;
  late String subject = widget.initialSubject;
  String sampleYear = '';
  String iqType = 'short';
  String query = '';
  String get section => widget.section;
  static const _pageSize = 25;
  int _limit = _pageSize;
  bool get _paged => section == requests && query.trim().isEmpty;
  late Stream<QuerySnapshot<Data>> feed = subscribe();

  Stream<QuerySnapshot<Data>> subscribe() {
    final collection = FirebaseFirestore.instance.collection(section);
    // Search covers all records. Browse a growing live window plus one lookahead.
    if (!_paged) return collection.snapshots();
    return collection.orderBy('submittedAt', descending: true)
        .limit(_limit + 1).snapshots();
  }
  late final Stream<DocumentSnapshot<Data>> _sampleConfig = FirebaseFirestore
      .instance
      .collection('app_config')
      .doc('sample_papers')
      .snapshots();
  List<String> _configuredSampleYears = samplePaperYears;
  StreamSubscription<DocumentSnapshot<Data>>? _sampleConfigSub;
  Map<String, Map<String, dynamic>> _mcqResults = {};
  final search = TextEditingController();
  final _debounce = SearchDelay();

  void _applySearch(String value) {
    _debounce.cancel();
    if (value == query) return;
    setState(() {
      final wasPaged = _paged;
      query = value;
      if (wasPaged != _paged) {
        _limit = _pageSize;
        feed = subscribe();
      }
    });
  }


  void _refreshMcqResults() {
    if (section != tests) return;
    LocalStore.getAllMcqResults().then((map) {
      if (mounted) setState(() => _mcqResults = map);
    });
  }

  @override
  void initState() {
    super.initState();
    if (section == resources && !widget.manage) {
      _sampleConfigSub = _sampleConfig.listen((snap) {
        final yrs = (snap.data()?['years'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (yrs != null && yrs.isNotEmpty && mounted) {
          setState(() => _configuredSampleYears = yrs);
        }
      }, onError: (_) {});
    }
    if (section == tests) {
      _refreshMcqResults();
      LocalStore.revision.addListener(_refreshMcqResults);
    }
  }

  @override
  void dispose() {
    if (section == tests) {
      LocalStore.revision.removeListener(_refreshMcqResults);
    }
    _sampleConfigSub?.cancel();
    _debounce.cancel();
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
    if (section == importantQuestions) {
      LocalStore.recordActivity({
        'id': doc.id,
        'kind': 'important_question',
        'title': data['title']?.toString() ?? data['chapter']?.toString() ?? 'Important Questions',
        'subject': data['subject']?.toString() ?? '',
        'chapter': data['chapter']?.toString() ?? '',
        'type': data['type']?.toString() ?? 'short',
      });
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImportantQuestionsReaderScreen(data: data),
        ),
      );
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
    final hasSubject =
        section == tests ||
        section == resources ||
        section == importantQuestions;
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
          return const _LoadingRows();
        }
        final rows = snap.data!.docs;
        final hasMore = _paged && rows.length > _limit;
        final docs = hasMore ? rows.take(_limit) : rows;
        final isSampleFlow =
            section == resources &&
            category == 'samplepaper' &&
            !widget.manage;
        final showSampleYears =
            isSampleFlow && sampleYear.isEmpty && query.isEmpty;
        final baseVisible = docs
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
            .where(
              (d) =>
                  section != importantQuestions ||
                  widget.manage ||
                  (d.data()['type'] ?? 'short') == iqType,
            )
            .toList();
        final sampleYears = showSampleYears
            ? ({
                ..._configuredSampleYears,
                ...baseVisible
                    .map((d) => (d.data()['year'] ?? d.data()['chapter'] ?? '').toString().trim())
                    .where((y) => y.isNotEmpty),
              }.toList()
              ..sort((a, b) => b.compareTo(a)))
            : const <String>[];
        final visible = baseVisible
            .where(
              (d) =>
                  !isSampleFlow ||
                  sampleYear.isEmpty ||
                  (d.data()['year'] ?? d.data()['chapter'] ?? '').toString().trim() ==
                      sampleYear,
            )
            .toList()
          ..sort((a, b) {
            if (section == resources ||
                section == tests ||
                section == importantQuestions) {
              return compareByChapter(a.data(), b.data());
            }
            return byDate(a, b);
          });
        final subjectsHere = {
          ...subjects,
          ...docs
              .map((d) => d.data()['subject'])
              .whereType<String>()
              .where((s) => s.isNotEmpty),
          if (subject.isNotEmpty) subject,
        };
        return ListView.builder(
          key: PageStorageKey('$section-$category-$subject'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: _pageInsets(context),
          itemCount: showSampleYears
              ? sampleYears.length + 1
              : (visible.isEmpty ? 2 : visible.length + 1 + (hasMore ? 1 : 0)),
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!widget.standaloneScreen && !widget.manage)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        sections[section]!,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: _ink,
                        ),
                      ),
                    ),
                  TextField(
                    controller: search,
                    onChanged: (v) => _debounce.run(v, _applySearch),
                    onSubmitted: _applySearch,
                    style: const TextStyle(color: _ink, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: hasSubject
                          ? 'Search title or chapter'
                          : 'Search ${sections[section]!.toLowerCase()}',
                      hintStyle: const TextStyle(color: _muted, fontSize: 13.5),
                      prefixIcon: const Icon(Icons.search_rounded, color: _ink),
                      filled: true,
                      fillColor: _surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _ink, width: 1.4),
                      ),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, color: _ink),
                              onPressed: () {
                                search.clear();
                                _applySearch('');
                              },
                            ),
                    ),
                  ),
                  if (section == importantQuestions && !widget.manage)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          for (final entry in const {
                            'short': 'Short Type Questions',
                            'long': 'Long Answer Type Questions',
                          }.entries)
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: entry.key == 'short' ? 6 : 0,
                                  left: entry.key == 'long' ? 6 : 0,
                                ),
                                child: ChoiceChip(
                                  label: Center(
                                    child: Text(
                                      entry.value,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  selected: iqType == entry.key,
                                  onSelected: (_) =>
                                      setState(() => iqType = entry.key),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (types.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final e in {'': 'All', ...types}.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8, top: 10),
                              child: ChoiceChip(
                                showCheckmark: false,
                                label: Text(
                                  e.value,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: e.key == category ? _surface : _ink,
                                  ),
                                ),
                                selectedColor: _ink,
                                backgroundColor: _surface,
                                side: const BorderSide(color: _line),
                                selected: e.key == category,
                                onSelected: (_) {
                                  setState(() {
                                    category = e.key;
                                    sampleYear = '';
                                  });
                                  widget.onCategoryChanged?.call(e.key);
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
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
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
                          showSampleYears
                              ? '${sampleYears.length} years'
                              : '${visible.length} ${visible.length == 1 ? 'item' : 'items'}',
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isSampleFlow && sampleYear.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ActionChip(
                          avatar: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: Text('All Years · $sampleYear'),
                          onPressed: () => setState(() => sampleYear = ''),
                        ),
                      ),
                    ),
                ],
              );
            }
            if (showSampleYears) {
              final yr = sampleYears[i - 1];
              final count = baseVisible
                  .where(
                    (d) =>
                        (d.data()['year'] ?? d.data()['chapter'] ?? '')
                            .toString()
                            .trim() ==
                        yr,
                  )
                  .length;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _line),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => sampleYear = yr),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.calendar_today_rounded,
                            size: 20,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$yr Sample Papers',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$count ${count == 1 ? 'PDF paper' : 'PDF papers'}',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 22,
                          color: _ink,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            if (visible.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Text(
                  query.isEmpty && category.isEmpty && subject.isEmpty
                      ? (widget.manage ? 'No records in this section yet.' : 'Nothing published yet.')
                      : 'No results. Try changing your filters.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted),
                ),
              );
            }
            if (hasMore && i > visible.length) {
              return TextButton(
                onPressed: snap.connectionState == ConnectionState.waiting
                    ? null
                    : () => setState(() {
                        _limit += _pageSize;
                        feed = subscribe();
                      }),
                child: const Text('Load more requests'),
              );
            }
            final doc = visible[i - 1];
            if (section == students || section == requests) {
              return AdminRecord(doc: doc, requestsTab: section == requests);
            }
            final data = doc.data();
            final isVideo = section == resources && data['category'] == 'videos';
            final meta = <String>[
              if (data['isPinned'] == true) 'Pinned',
              if (data['isActive'] == false) 'Hidden',
              if (widget.manage &&
                  (data['status'] == 'pending' || data['published'] == false))
                'Pending Review',
              if (section == importantQuestions)
                data['type'] == 'long' ? 'Long Answer' : 'Short Type',
              if (types.containsKey(data['category'])) types[data['category']]!,
              if (data['subject'] != null) data['subject'],
              if (section == notices && timeOf(data) > 0)
                MaterialLocalizations.of(context).formatShortDate(
                  DateTime.fromMillisecondsSinceEpoch(timeOf(data)),
                ),
            ];
            final rawTitle = (data['title']?.toString() ?? '').trim();
            final displayTitle = section == tests
                ? rawTitle
                    .replaceAll(
                      RegExp(r'\s*[-–—]?\s*MCQ Practice Test\s*$', caseSensitive: false),
                      '',
                    )
                    .trim()
                : section == importantQuestions
                ? rawTitle
                    .replaceAll(
                      RegExp(
                        r'\s*\((?:Short Type|Long Answer(?: Type)?)\s+Questions?\)\s*$',
                        caseSensitive: false,
                      ),
                      '',
                    )
                    .trim()
                : rawTitle;
            final details = [
              if (section != tests && section != importantQuestions)
                data['chapter'],
              data['description'],
              data['message'],
              if (section == tests)
                '${(data['questions'] as List?)?.length ?? 0} questions · ${data['durationMinutes'] ?? 20} min',
              if (section == importantQuestions)
                '${(data['questions'] as List?)?.length ?? 0} questions with solutions',
            ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
            final mcqResult = section == tests ? _mcqResults[doc.id] : null;
            final isAttempted = mcqResult != null && !widget.manage;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: isAttempted ? const Color(0xFFF0FDF4) : _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isAttempted ? const Color(0xFF86EFAC) : _line,
                  width: isAttempted ? 1.4 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => open(doc),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      if (isVideo) ...[
                        _VideoThumbnail(link: data['link'] as String?),
                        const SizedBox(width: 12),
                      ] else if (isAttempted) ...[
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF15803D),
                            size: 24,
                          ),
                        ),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (meta.isNotEmpty)
                              Text(
                                meta.join(' · '),
                                style: TextStyle(
                                  color: isAttempted
                                      ? const Color(0xFF166534)
                                      : _muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              displayTitle.isNotEmpty ? displayTitle : (data['chapter']?.toString() ?? ''),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: _ink,
                              ),
                            ),
                            if (details.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  details,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            if (isAttempted)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Last Score: ${mcqResult['score']}/${mcqResult['total']} (${mcqResult['percentage']}%)',
                                  style: const TextStyle(
                                    color: Color(0xFF15803D),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (widget.manage)
                        AdminMenu(doc: doc)
                      else ...[
                        if (section == resources &&
                            data['category'] == 'samplepaper')
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.picture_as_pdf_rounded,
                              size: 22,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                        Icon(
                          widget.onLogin != null
                              ? Icons.lock_outline
                              : Icons.chevron_right_rounded,
                          size: 20,
                          color: _ink,
                        ),
                      ],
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

class ImportantQuestionsReaderScreen extends StatefulWidget {
  final Data data;
  const ImportantQuestionsReaderScreen({super.key, required this.data});

  @override
  State<ImportantQuestionsReaderScreen> createState() =>
      _ImportantQuestionsReaderScreenState();
}

class _ImportantQuestionsReaderScreenState
    extends State<ImportantQuestionsReaderScreen> {
  late final WebViewController _controller;
  bool allShown = false;

  @override
  void initState() {
    super.initState();
    final questions = (widget.data['questions'] as List? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final subject = widget.data['subject']?.toString() ?? '';
    final chapter = widget.data['chapter']?.toString() ?? '';
    final typeLabel = widget.data['type'] == 'long'
        ? 'Long Answer Type Questions'
        : 'Short Type Questions';
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_bg)
      ..loadHtmlString(
        _buildImportantQuestionsHtml(
          questions: questions,
          subject: subject,
          chapter: chapter,
          typeLabel: typeLabel,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        foregroundColor: _ink,
        title: Text(
          widget.data['chapter']?.toString() ??
              widget.data['title']?.toString() ??
              'Important Questions',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => allShown = !allShown);
              _controller.runJavaScript(
                'window.setAllSolutions && window.setAllSolutions(${allShown ? 'true' : 'false'});',
              );
            },
            child: Text(allShown ? 'Hide All' : 'Show All'),
          ),
        ],
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}

String _buildImportantQuestionsHtml({
  required List<Map<String, dynamic>> questions,
  required String subject,
  required String chapter,
  required String typeLabel,
}) {
  final payloadJson = jsonEncode({
    'subject': subject,
    'chapter': chapter,
    'typeLabel': typeLabel,
    'questions': questions,
  });
  return '''<!DOCTYPE html>
<html lang="hi">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.21/dist/katex.min.css" />
  <script defer src="https://cdn.jsdelivr.net/npm/katex@0.16.21/dist/katex.min.js"></script>
  <script defer src="https://cdn.jsdelivr.net/npm/katex@0.16.21/dist/contrib/auto-render.min.js" onload="renderAllMath()"></script>
  <style>
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 16px 14px 48px;
      background: #f7f7f7;
      color: #111111;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Noto Sans Devanagari", sans-serif;
      line-height: 1.6;
      -webkit-font-smoothing: antialiased;
    }
    .header-card {
      background: #ffffff;
      border: 1px solid #e1e1e1;
      border-radius: 14px;
      padding: 14px 16px;
      margin-bottom: 14px;
    }
    .header-meta {
      font-size: 12px;
      font-weight: 700;
      color: #666666;
      text-transform: uppercase;
      letter-spacing: 0.4px;
    }
    .header-title {
      margin-top: 4px;
      font-size: 15px;
      font-weight: 800;
      color: #111111;
    }
    .q-card {
      background: #ffffff;
      border: 1px solid #e1e1e1;
      border-radius: 14px;
      padding: 16px;
      margin-bottom: 12px;
    }
    .q-top {
      display: flex;
      align-items: flex-start;
      gap: 10px;
    }
    .q-badge {
      background: #111111;
      color: #ffffff;
      font-size: 12px;
      font-weight: 800;
      padding: 4px 8px;
      border-radius: 6px;
      flex-shrink: 0;
      margin-top: 2px;
    }
    .q-body {
      flex: 1;
      min-width: 0;
      font-size: 15px;
      font-weight: 600;
      color: #111111;
    }
    .toggle-btn {
      margin-top: 12px;
      padding: 7px 12px;
      border-radius: 8px;
      border: 1px solid #d4d4d4;
      background: #f7f7f7;
      color: #111111;
      font-size: 12.5px;
      font-weight: 700;
      cursor: pointer;
    }
    .toggle-btn.open {
      background: #111111;
      color: #ffffff;
      border-color: #111111;
    }
    .ans-box {
      display: none;
      margin-top: 10px;
      padding: 12px 14px;
      border-radius: 10px;
      background: #f6f6f6;
      border: 1px solid #e5e5e5;
      font-size: 14px;
      color: #111111;
      overflow-x: auto;
    }
    .ans-box.open {
      display: block;
    }
    .ans-label {
      font-size: 11px;
      font-weight: 800;
      color: #666666;
      letter-spacing: 0.5px;
      margin-bottom: 6px;
    }
    .katex-display {
      overflow-x: auto;
      overflow-y: hidden;
      padding: 4px 0;
      margin: 6px 0;
    }
    img.diagram {
      display: block;
      max-width: 100%;
      max-height: 280px;
      height: auto;
      margin: 10px 0;
      border-radius: 10px;
      border: 1px solid #e5e5e5;
      background: #ffffff;
    }
    p { margin: 0 0 6px 0; }
    p:last-child { margin-bottom: 0; }
  </style>
</head>
<body>
  <div id="root"></div>
  <script>
    const DATA = $payloadJson;
    function escapeHtml(str) {
      return String(str || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;');
    }
    function formatInlineText(text) {
      let html = escapeHtml(text);
      html = html.replace(/!\\[([^\\]]*)\\]\\(([^)]+)\\)/g, function(_, alt, src) {
        const clean = src.replace(/^\\.\\//, '');
        const fileName = clean.split('/').pop();
        const subSlug = String(DATA.subject || '').toLowerCase().replace(/\\s+/g, '_');
        const chMatch = String(DATA.chapter || '').trim().match(/^(\\d+)/);
        const chNum = chMatch ? chMatch[1].padStart(2, '0') : '00';
        const encSub = encodeURIComponent(DATA.subject);
        const encCh = encodeURIComponent(DATA.chapter);
        const encPath = clean.split('/').map(encodeURIComponent).join('/');
        const localSrc = 'file:///android_asset/flutter_assets/assets/qb-images/' + encodeURIComponent(subSlug + '_' + chNum + '_' + fileName);
        const webSrc = 'https://ultra10th.in/qb-images/' + encSub + '/' + encCh + '/' + encPath;
        return '<img class="diagram" src="' + localSrc + '" alt="' + escapeHtml(alt || 'Diagram') + '" onerror="this.onerror=null;this.src=\\'' + webSrc + '\\';" />';
      });
      return html.replace(/\\*\\*([^*]+)\\*\\*/g, '<strong>\$1</strong>');
    }

    function formatLine(line) {
      if (!line || !line.trim()) return '<div style="height:6px"></div>';
      const parts = String(line).split(/(\\\\\\([\\s\\S]*?\\\\\\))/g);
      const inner = parts.map(function(part) {
        if (part.startsWith('\\\\(') && part.endsWith('\\\\)')) {
          return escapeHtml(part);
        }
        return formatInlineText(part);
      }).join('');
      return '<p>' + inner + '</p>';
    }

    function formatRich(raw) {
      if (!raw) return '';
      const blocks = String(raw).split(/(\\\\\\[[\\s\\S]*?\\\\\\])/g);
      return blocks.map(function(block) {
        if (!block) return '';
        if (block.startsWith('\\\\[') && block.endsWith('\\\\]')) {
          return escapeHtml(block);
        }
        return block.split('\\n').map(formatLine).join('');
      }).join('');
    }

    function buildPage() {
      const root = document.getElementById('root');
      let out = '<div class="header-card">' +
        '<div class="header-meta">' + escapeHtml(DATA.subject + ' · ' + DATA.typeLabel) + '</div>' +
        '<div class="header-title">' + DATA.questions.length + ' Questions with Solutions</div>' +
      '</div>';

      DATA.questions.forEach(function(q, idx) {
        const qNum = q.id || (idx + 1);
        const hasAns = Boolean(q.answer && String(q.answer).trim());
        out += '<div class="q-card">' +
          '<div class="q-top">' +
            '<span class="q-badge">Q' + qNum + '</span>' +
            '<div class="q-body">' + formatRich(q.question) + '</div>' +
          '</div>' +
          (hasAns
            ? '<button class="toggle-btn" id="btn-' + idx + '" onclick="toggleAns(' + idx + ')">Show Solution</button>' +
              '<div class="ans-box" id="ans-' + idx + '"><div class="ans-label">SOLUTION / ANSWER</div>' + formatRich(q.answer) + '</div>'
            : '') +
        '</div>';
      });
      root.innerHTML = out;
    }

    window.toggleAns = function(idx) {
      const btn = document.getElementById('btn-' + idx);
      const box = document.getElementById('ans-' + idx);
      if (!btn || !box) return;
      const open = box.classList.toggle('open');
      btn.classList.toggle('open', open);
      btn.textContent = open ? 'Hide Solution' : 'Show Solution';
    };

    window.setAllSolutions = function(open) {
      DATA.questions.forEach(function(_, idx) {
        const btn = document.getElementById('btn-' + idx);
        const box = document.getElementById('ans-' + idx);
        if (!btn || !box) return;
        box.classList.toggle('open', open);
        btn.classList.toggle('open', open);
        btn.textContent = open ? 'Hide Solution' : 'Show Solution';
      });
    };

    window.renderAllMath = function() {
      if (typeof renderMathInElement === 'function') {
        renderMathInElement(document.body, {
          delimiters: [
            { left: '\\\\[', right: '\\\\]', display: true },
            { left: '\\\\(', right: '\\\\)', display: false }
          ],
          throwOnError: false
        });
      }
    };

    buildPage();
    renderAllMath();
  </script>
</body>
</html>''';
}



class _RecentActivitySection extends StatefulWidget {
  final VoidCallback? onLogin;
  final void Function(
    String section, {
    String category,
    String subject,
    String? title,
  })
  onOpenCategory;

  const _RecentActivitySection({
    required this.onLogin,
    required this.onOpenCategory,
  });

  @override
  State<_RecentActivitySection> createState() => _RecentActivitySectionState();
}

class _RecentActivitySectionState extends State<_RecentActivitySection>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _railController = ScrollController();
  List<Map<String, dynamic>> _items = const [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    LocalStore.revision.addListener(_load);
  }

  @override
  void dispose() {
    LocalStore.revision.removeListener(_load);
    _railController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await LocalStore.getRecentActivity();
    if (!mounted) return;
    setState(() => _items = list);
  }

  Future<void> _clear() async {
    final previous = _items;
    setState(() => _items = const []);
    try {
      await LocalStore.clearRecentActivity();
    } catch (_) {
      if (!mounted) return;
      if (_items.isEmpty) setState(() => _items = previous);
      feedbackMessage(context, 'Could not clear recent activity. Try again.');
    }
  }

  IconData _iconFor(String kind) {
    switch (kind) {
      case 'video':
        return Icons.play_arrow_rounded;
      case 'mcq':
        return Icons.quiz_outlined;
      case 'important_question':
        return Icons.menu_book_rounded;
      default:
        return Icons.description_outlined;
    }
  }

  Color _accentFor(String kind) {
    switch (kind) {
      case 'video':
        return const Color(0xFFDC2626);
      case 'mcq':
        return const Color(0xFF15803D);
      case 'important_question':
        return const Color(0xFF2563EB);
      default:
        return const Color(0xFF111111);
    }
  }

  String _labelFor(String kind, String category) {
    if (kind == 'video') return 'Video';
    if (kind == 'mcq') return 'MCQ Test';
    if (kind == 'important_question') return 'Important Qs';
    return resourceTypes[category] ?? 'Notes';
  }

  String _cleanTitle(String raw, String kind) {
    var t = raw.trim();
    if (kind == 'mcq') {
      t = t.replaceAll(
        RegExp(r'\s*[-–—]?\s*MCQ Practice Test\s*$', caseSensitive: false),
        '',
      );
    } else if (kind == 'important_question') {
      t = t.replaceAll(
        RegExp(
          r'\s*\((?:Short Type|Long Answer(?: Type)?)\s+Questions?\)\s*$',
          caseSensitive: false,
        ),
        '',
      );
    }
    return t.trim();
  }

  Future<void> _resume(BuildContext context, Map<String, dynamic> item) async {
    if (widget.onLogin != null) {
      widget.onLogin!();
      return;
    }
    final kind = item['kind']?.toString() ?? 'resource';
    final id = item['id']?.toString() ?? '';
    final subject = item['subject']?.toString() ?? '';
    final chapter = item['chapter']?.toString() ?? '';
    final title = item['title']?.toString() ?? '';
    if (kind == 'video' || kind == 'resource') {
      final link = item['link']?.toString() ?? '';
      if (link.isNotEmpty) {
        preview(context, {
          'id': id,
          'title': title,
          'subject': subject,
          'chapter': chapter,
          'category':
              item['category']?.toString() ?? (kind == 'video' ? 'videos' : 'notes'),
          'link': link,
        });
        return;
      }
      widget.onOpenCategory(
        resources,
        category: item['category']?.toString() ?? '',
        subject: subject,
      );
      return;
    }
    if (kind == 'mcq' && id.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance.collection(tests).doc(id).get();
        if (doc.exists && doc.data() != null && context.mounted) {
          final t = McqTest.fromData(doc.id, doc.data()!);
          if (t.playable) {
            showTestIntro(context, t);
            return;
          }
        }
      } catch (_) {}
      if (context.mounted) {
        widget.onOpenCategory(tests, subject: subject, title: '$subject MCQ Tests');
      }
      return;
    }
    if (kind == 'important_question' && id.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection(importantQuestions)
            .doc(id)
            .get();
        if (doc.exists && doc.data() != null && context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ImportantQuestionsReaderScreen(data: doc.data()!),
            ),
          );
          return;
        }
      } catch (_) {}
      if (context.mounted) {
        widget.onOpenCategory(
          importantQuestions,
          subject: subject,
          title: '$subject Important Questions',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_items.isEmpty) return const SizedBox.shrink();

    // Exact 4:3 aspect ratio card dimensions
    const double cardWidth = 176;
    const double cardHeight = 132;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Recent Activity',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: _clear,
              style: TextButton.styleFrom(
                foregroundColor: _muted,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Clear',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: cardHeight,
          child: ListView.separated(
            key: const PageStorageKey('recent_activity_rail'),
            controller: _railController,
            physics: const BouncingScrollPhysics(),
            scrollDirection: Axis.horizontal,
            itemCount: _items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final item = _items[i];
              final kind = item['kind']?.toString() ?? 'resource';
              final cat = item['category']?.toString() ?? '';
              final accent = _accentFor(kind);
              final subject = item['subject']?.toString() ?? '';
              final cleanTitle = _cleanTitle(
                item['title']?.toString() ?? 'Resume',
                kind,
              );
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _resume(context, item),
                child: Container(
                  width: cardWidth,
                  height: cardHeight,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _line),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x08000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: accent.withAlpha(24),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(_iconFor(kind), size: 17, color: accent),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _labelFor(kind, cat),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Text(
                          cleanTitle.isNotEmpty ? cleanTitle : 'Resume',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                            height: 1.25,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              subject.isNotEmpty ? subject : 'Continue',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _muted,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: _ink,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}


EdgeInsets _pageInsets(BuildContext context) {
  final side = ((MediaQuery.sizeOf(context).width - 760) / 2).clamp(16.0, double.infinity).toDouble();
  return EdgeInsets.fromLTRB(side, 16, side, 28);
}

class SearchDelay {
  Timer? _timer;
  void cancel() => _timer?.cancel();

  void run(String value, ValueChanged<String> apply) {
    cancel();
    if (value.trim().isEmpty) {
      apply('');
    } else {
      _timer = Timer(const Duration(milliseconds: 280), () => apply(value));
    }
  }
}

class _LoadingRows extends StatelessWidget {
  const _LoadingRows();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading content',
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      child: Column(
        children: [
          for (final fraction in [0.65, 0.85, 0.5])
            ListTile(
              leading: const CircleAvatar(backgroundColor: _line),
              title: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction,
                child: Container(height: 14, color: _line),
              ),
              subtitle: const LinearProgressIndicator(value: 0, backgroundColor: _line),
            ),
        ],
      ),
    ),
  );
}
