import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/catalog.dart';
import '../models/mcq_test_model.dart';
import '../models/user_model.dart';
import '../services/firebase_service.dart';
import '../services/widget_sync.dart';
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

  StreamSubscription<DocumentSnapshot<Data>>? _examSub;
  StreamSubscription<QuerySnapshot<Data>>? _noticeSub;

  @override
  void initState() {
    super.initState();
    _startWidgetSync();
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

  void _openCategory(String section, {String category = '', String subject = '', String? title}) {
    final label = title ??
        (section == tests
            ? (subject.isEmpty ? 'MCQ Tests' : '$subject MCQ Tests')
            : (category.isEmpty
                  ? (subject.isEmpty ? 'All Resources' : subject)
                  : (subject.isEmpty
                        ? (resourceTypes[category] ?? 'Resources')
                        : '$subject ${resourceTypes[category] ?? ''}')));
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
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
            section: section,
            onLogin: widget.user == null ? login : null,
            initialCategory: category,
            initialSubject: subject,
            standaloneScreen: true,
          ),
        ),
      ),
    );
  }

  void _switchTab(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => index = i);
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
            const Text(
              'Ultra 10th',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _ink,
              ),
            ),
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
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => AdminPanel(uid: user!.uid)),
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
            if (tab == 'home')
              _HomeDashboard(
                user: user,
                onLogin: user == null ? login : null,
                onOpenCategory: _openCategory,
              )
            else if (tab == 'account')
              Account(user: user, onLogout: logout, onLogin: login)
            else
              Catalog(section: tab, onLogin: user == null ? login : null),
        ],
      ),
      bottomNavigationBar: _BWBottomNav(
        selectedIndex: safeIndex,
        hasNotices: hasNotices,
        isGuest: user == null,
        onSelected: _switchTab,
      ),
    );
  }
}

class _BWBottomNav extends StatelessWidget {
  final int selectedIndex;
  final bool hasNotices;
  final bool isGuest;
  final ValueChanged<int> onSelected;

  const _BWBottomNav({
    required this.selectedIndex,
    required this.hasNotices,
    required this.isGuest,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final items = <_NavItem>[
      const _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
      const _NavItem(Icons.quiz_outlined, Icons.quiz_rounded, 'MCQ'),
      if (hasNotices)
        const _NavItem(Icons.campaign_outlined, Icons.campaign_rounded, 'Notice'),
      _NavItem(
        Icons.person_outline_rounded,
        Icons.person_rounded,
        isGuest ? 'Help' : 'Account',
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(top: BorderSide(color: _line, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: _NavButton(
                    item: items[i],
                    active: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}

class _NavButton extends StatelessWidget {
  final _NavItem item;
  final bool active;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? _ink : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? item.activeIcon : item.icon,
                size: 22,
                color: active ? _surface : _muted,
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? _surface : _muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
                    icon: Icons.slideshow_outlined,
                    label: 'Slide Decks',
                    onTap: () =>
                        onOpenCategory(resources, 'slidedeck', 'Slide Decks'),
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
    title: 'Slide Decks',
    section: resources,
    category: 'slidedeck',
    artType: 'slidedeck',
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

class _SubjectMeta {
  final String name;
  final String shortLabel;
  final String symbol;
  final Color colorA;
  final Color colorB;
  final Color softBg;
  final Color ink;
  const _SubjectMeta({
    required this.name,
    required this.shortLabel,
    required this.symbol,
    required this.colorA,
    required this.colorB,
    required this.softBg,
    required this.ink,
  });
}

const _subjectCards = <_SubjectMeta>[
  _SubjectMeta(
    name: 'Hindi',
    shortLabel: 'Hindi',
    symbol: 'अ',
    colorA: Color(0xFFEF4E5E),
    colorB: Color(0xFFC93245),
    softBg: Color(0xFFFDF2F3),
    ink: Color(0xFF9F1C2C),
  ),
  _SubjectMeta(
    name: 'English',
    shortLabel: 'English',
    symbol: 'Aa',
    colorA: Color(0xFF3E84F7),
    colorB: Color(0xFF205BC2),
    softBg: Color(0xFFF0F6FF),
    ink: Color(0xFF1A479C),
  ),
  _SubjectMeta(
    name: 'Mathematics',
    shortLabel: 'Math',
    symbol: 'π',
    colorA: Color(0xFF9B5CF6),
    colorB: Color(0xFF6B32C9),
    softBg: Color(0xFFF6F1FF),
    ink: Color(0xFF5521A8),
  ),
  _SubjectMeta(
    name: 'Science',
    shortLabel: 'Science',
    symbol: '⚛',
    colorA: Color(0xFF15AC82),
    colorB: Color(0xFF0A7D5C),
    softBg: Color(0xFFEDFBF6),
    ink: Color(0xFF065F46),
  ),
  _SubjectMeta(
    name: 'Social Science',
    shortLabel: 'SST',
    symbol: '◎',
    colorA: Color(0xFFF39134),
    colorB: Color(0xFFCA6612),
    softBg: Color(0xFFFFF5EB),
    ink: Color(0xFF9A4809),
  ),
  _SubjectMeta(
    name: 'Sanskrit',
    shortLabel: 'Sanskrit',
    symbol: 'ज्ञ',
    colorA: Color(0xFFD9589A),
    colorB: Color(0xFFA62F6E),
    softBg: Color(0xFFFDF2F8),
    ink: Color(0xFF831843),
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
  String _query = '';

  late final _resourcesStream =
      FirebaseFirestore.instance.collection(resources).snapshots();
  late final _testsStream =
      FirebaseFirestore.instance.collection(tests).snapshots();

  @override
  void dispose() {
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // Greeting (Matches Sketch 1: "Hello, Name")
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

        // Full-width Banner (Matches Sketch 1)
        Container(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/images/ultra-10th-banner.jpg',
            width: double.infinity,
            fit: BoxFit.fitWidth,
          ),
        ),
        const SizedBox(height: 18),

        // Explore + Search Row (Matches Sketch 1)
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
                  onChanged: (v) => setState(() => _query = v),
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
                              setState(() => _query = '');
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
            const SizedBox(height: 20),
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

            if (!resSnap.hasData && !testSnap.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: CircularProgressIndicator(color: _ink, strokeWidth: 2),
                ),
              );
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

class _CategoryShelf extends StatelessWidget {
  final _ShelfConfig shelf;
  final VoidCallback onViewAll;
  final ValueChanged<_SubjectMeta> onTapSubject;

  const _CategoryShelf({
    required this.shelf,
    required this.onViewAll,
    required this.onTapSubject,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Row header matching Sketch 1: "Videos" ... ">"
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              shelf.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: _ink,
              ),
            ),
            InkWell(
              onTap: onViewAll,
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
        const SizedBox(height: 10),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _subjectCards.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final subj = _subjectCards[i];
              return _SubjectPosterCard(
                artType: shelf.artType,
                subject: subj,
                onTap: () => onTapSubject(subj),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SubjectPosterCard extends StatelessWidget {
  final String artType;
  final _SubjectMeta subject;
  final VoidCallback onTap;

  const _SubjectPosterCard({
    required this.artType,
    required this.subject,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSolid = artType == 'videos' || artType == 'mcq';
    final badgeIcon = switch (artType) {
      'videos' => Icons.play_arrow_rounded,
      'mcq' => Icons.quiz_outlined,
      'notes' => Icons.menu_book_outlined,
      'slidedeck' => Icons.slideshow_outlined,
      'questions' => Icons.help_outline_rounded,
      _ => Icons.assignment_outlined,
    };

    return SizedBox(
      width: 104,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: 104,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: isSolid
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [subject.colorA, subject.colorB],
                        )
                      : null,
                  color: isSolid ? null : subject.softBg,
                  border: Border.all(
                    color: isSolid
                        ? Colors.transparent
                        : subject.colorA.withValues(alpha: 0.25),
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: 7,
                      left: 7,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: isSolid
                              ? Colors.white.withValues(alpha: 0.22)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: isSolid
                              ? null
                              : Border.all(
                                  color: subject.colorA.withValues(alpha: 0.25),
                                ),
                        ),
                        child: Icon(
                          badgeIcon,
                          size: 13,
                          color: isSolid ? Colors.white : subject.ink,
                        ),
                      ),
                    ),
                    Center(
                      child: _ArtGlyph(
                        artType: artType,
                        subject: subject,
                        isSolid: isSolid,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subject.shortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtGlyph extends StatelessWidget {
  final String artType;
  final _SubjectMeta subject;
  final bool isSolid;

  const _ArtGlyph({
    required this.artType,
    required this.subject,
    required this.isSolid,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text(
      subject.symbol,
      style: TextStyle(
        fontSize: isSolid ? 34 : 26,
        fontWeight: FontWeight.w900,
        color: isSolid ? Colors.white : subject.ink,
        height: 1,
      ),
    );

    if (isSolid) return Padding(padding: const EdgeInsets.only(top: 10), child: text);

    return Container(
      margin: const EdgeInsets.only(top: 10),
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          artType == 'questions'
              ? 28
              : artType == 'slidedeck'
                  ? 8
                  : 12,
        ),
        border: Border.all(
          color: subject.ink,
          width: artType == 'samplepaper' ? 2 : 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: subject.ink.withValues(alpha: 0.08),
            offset: const Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: text,
    );
  }
}

class Catalog extends StatefulWidget {
  final String section;
  final VoidCallback? onLogin;
  final bool manage;
  final String initialCategory;
  final String initialSubject;
  final bool standaloneScreen;
  const Catalog({
    super.key,
    required this.section,
    this.onLogin,
    this.manage = false,
    this.initialCategory = '',
    this.initialSubject = '',
    this.standaloneScreen = false,
  });
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  late String category = widget.initialCategory;
  late String subject = widget.initialSubject;
  String query = '';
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
          return const Center(
            child: CircularProgressIndicator(color: _ink, strokeWidth: 2),
          );
        }
        final docs = snap.data!.docs;
        final visible = docs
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
          key: PageStorageKey('$section-$category-$subject'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 86),
          itemCount: visible.isEmpty ? 2 : visible.length + 1,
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
                    onChanged: (v) => setState(() => query = v),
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
                          '${visible.length} ${visible.length == 1 ? 'item' : 'items'}',
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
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
                  style: const TextStyle(color: _muted),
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
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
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
                            if (meta.isNotEmpty)
                              Text(
                                meta.join(' · '),
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            const SizedBox(height: 5),
                            Text(
                              data['title'] ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15.5,
                                color: _ink,
                              ),
                            ),
                            if (details.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                  details,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 13,
                                  ),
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
                              : Icons.chevron_right_rounded,
                          size: 20,
                          color: _ink,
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
