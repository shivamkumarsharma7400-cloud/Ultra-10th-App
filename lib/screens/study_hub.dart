import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/catalog.dart';
import '../models/chapters.dart';
import '../models/mcq_test_model.dart';
import '../models/user_model.dart';
import '../services/firebase_service.dart';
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
    pushWithLoader(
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
                pushWithLoader(
                  context,
                  (_) => AdminPanel(uid: user!.uid),
                );
              }
            : null,
        onLogout: logout,
        onLogin: login,
      ),
      body: Stack(
        children: [
          IndexedStack(
            index: safeIndex,
            children: [
              for (final tab in tabsForUser)
                if (tab == 'home')
                  _HomeDashboard(
                    user: user,
                    onLogin: user == null ? login : null,
                    onOpenCategory: _openCategory,
                  )
                else if (tab == tests)
                  _McqSubjectListScreen(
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
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: _FloatingPillNav(
              selectedIndex: safeIndex,
              hasNotices: hasNotices,
              isGuest: user == null,
              onSelected: _switchTab,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingPillNav extends StatelessWidget {
  final int selectedIndex;
  final bool hasNotices;
  final bool isGuest;
  final ValueChanged<int> onSelected;

  const _FloatingPillNav({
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
        const _NavItem(Icons.campaign_outlined, Icons.campaign_rounded, 'Notices'),
      _NavItem(
        Icons.person_outline_rounded,
        Icons.person_rounded,
        isGuest ? 'Help' : 'Account',
      ),
    ];

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF0D0D0D),
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (int i = 0; i < items.length; i++)
              Expanded(
                flex: i == selectedIndex ? 2 : 1,
                child: _PillNavButton(
                  item: items[i],
                  active: i == selectedIndex,
                  onTap: () => onSelected(i),
                ),
              ),
          ],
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

class _PillNavButton extends StatelessWidget {
  final _NavItem item;
  final bool active;
  final VoidCallback onTap;

  const _PillNavButton({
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
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          height: 46,
          padding: EdgeInsets.symmetric(horizontal: active ? 14 : 6),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF262626) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                active ? item.activeIcon : item.icon,
                size: 21,
                color: active ? Colors.white : Colors.white70,
              ),
              if (active) ...[
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _McqSubjectListScreen extends StatelessWidget {
  final ValueChanged<StudySubjectMeta> onOpenSubject;

  const _McqSubjectListScreen({required this.onOpenSubject});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Data>>(
      stream: FirebaseFirestore.instance.collection(tests).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? [];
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
                count: docs.where((d) => d.data()['subject'] == subj.name).length,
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

class ImportantQuestionsReaderScreen extends StatefulWidget {
  final Data data;
  const ImportantQuestionsReaderScreen({super.key, required this.data});

  @override
  State<ImportantQuestionsReaderScreen> createState() =>
      _ImportantQuestionsReaderScreenState();
}

String _formatMathReadable(String input) {
  var s = input
      .replaceAll('**', '')
      .replaceAll(r'\[', '\n')
      .replaceAll(r'\]', '\n')
      .replaceAll(r'\(', '')
      .replaceAll(r'\)', '')
      .replaceAll(r'\times', '×')
      .replaceAll(r'\div', '÷')
      .replaceAll(r'\pm', '±')
      .replaceAll(r'\leq', '≤')
      .replaceAll(r'\le', '≤')
      .replaceAll(r'\geq', '≥')
      .replaceAll(r'\ge', '≥')
      .replaceAll(r'\neq', '≠')
      .replaceAll(r'\approx', '≈')
      .replaceAll(r'\pi', 'π')
      .replaceAll(r'\theta', 'θ')
      .replaceAll(r'\alpha', 'α')
      .replaceAll(r'\beta', 'β')
      .replaceAll(r'\gamma', 'γ')
      .replaceAll(r'\Delta', 'Δ')
      .replaceAll(r'\degree', '°')
      .replaceAll(r'^\circ', '°')
      .replaceAll(r'\rightarrow', '→')
      .replaceAll(r'\Rightarrow', '⇒')
      .replaceAll(r'\cdot', '·');
  s = s.replaceAllMapped(
    RegExp(r'\\frac\{([^}]*)\}\{([^}]*)\}'),
    (m) => '(${m[1]})/(${m[2]})',
  );
  s = s.replaceAllMapped(
    RegExp(r'\\sqrt\{([^}]*)\}'),
    (m) => '√(${m[1]})',
  );
  return s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class _ImportantQuestionsReaderScreenState
    extends State<ImportantQuestionsReaderScreen> {
  final Set<int> revealedIndices = {};

  @override
  Widget build(BuildContext context) {
    final questions = (widget.data['questions'] as List? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final typeLabel = widget.data['type'] == 'long'
        ? 'Long Answer Type Questions'
        : 'Short Type Questions';
    final allShown =
        questions.isNotEmpty && revealedIndices.length == questions.length;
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
              setState(() {
                if (allShown) {
                  revealedIndices.clear();
                } else {
                  revealedIndices.addAll(
                    List.generate(questions.length, (i) => i),
                  );
                }
              });
            },
            child: Text(allShown ? 'Hide All' : 'Show All'),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        itemCount: questions.length + 1,
        itemBuilder: (context, idx) {
          if (idx == 0) {
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.data['subject'] ?? ''} · $typeLabel',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${questions.length} Questions with Solutions',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          final qIdx = idx - 1;
          final q = questions[qIdx];
          final qNum = q['id'] ?? idx;
          final qText = _formatMathReadable(q['question']?.toString() ?? '');
          final aText = _formatMathReadable(q['answer']?.toString() ?? '');
          final isOpen = revealedIndices.contains(qIdx);
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _ink,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Q$qNum',
                        style: const TextStyle(
                          color: _surface,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        qText,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: 700,
                          color: _ink,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
                if (aText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        if (isOpen) {
                          revealedIndices.remove(qIdx);
                        } else {
                          revealedIndices.add(qIdx);
                        }
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isOpen ? _surface : _ink,
                      backgroundColor: isOpen ? _ink : _surface,
                      side: BorderSide(color: isOpen ? _ink : _line),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      isOpen ? 'Hide Solution' : 'Show Solution',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (isOpen && aText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F6),
                      borderRadius: BorderRadius.circular(10),
                      border: const Border(
                        left: BorderSide(color: _ink, width: 3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SOLUTION / ANSWER',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          aText,
                          style: const TextStyle(
                            fontSize: 14,
                            color: _ink,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 98),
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
          child: Image.asset(
            'assets/images/ultra-10th-banner.jpg',
            width: double.infinity,
            fit: BoxFit.fitWidth,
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

class ImportantQuestionsReaderScreen extends StatefulWidget {
  final Data data;
  const ImportantQuestionsReaderScreen({super.key, required this.data});

  @override
  State<ImportantQuestionsReaderScreen> createState() =>
      _ImportantQuestionsReaderScreenState();
}

String _formatMathReadable(String input) {
  var s = input
      .replaceAll('**', '')
      .replaceAll(r'\[', '\n')
      .replaceAll(r'\]', '\n')
      .replaceAll(r'\(', '')
      .replaceAll(r'\)', '')
      .replaceAll(r'\times', '×')
      .replaceAll(r'\div', '÷')
      .replaceAll(r'\pm', '±')
      .replaceAll(r'\leq', '≤')
      .replaceAll(r'\le', '≤')
      .replaceAll(r'\geq', '≥')
      .replaceAll(r'\ge', '≥')
      .replaceAll(r'\neq', '≠')
      .replaceAll(r'\approx', '≈')
      .replaceAll(r'\pi', 'π')
      .replaceAll(r'\theta', 'θ')
      .replaceAll(r'\alpha', 'α')
      .replaceAll(r'\beta', 'β')
      .replaceAll(r'\gamma', 'γ')
      .replaceAll(r'\Delta', 'Δ')
      .replaceAll(r'\degree', '°')
      .replaceAll(r'^\circ', '°')
      .replaceAll(r'\rightarrow', '→')
      .replaceAll(r'\Rightarrow', '⇒')
      .replaceAll(r'\cdot', '·');
  s = s.replaceAllMapped(
    RegExp(r'\\frac\{([^}]*)\}\{([^}]*)\}'),
    (m) => '(${m[1]})/(${m[2]})',
  );
  s = s.replaceAllMapped(
    RegExp(r'\\sqrt\{([^}]*)\}'),
    (m) => '√(${m[1]})',
  );
  return s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class _ImportantQuestionsReaderScreenState
    extends State<ImportantQuestionsReaderScreen> {
  final Set<int> revealedIndices = {};

  @override
  Widget build(BuildContext context) {
    final questions = (widget.data['questions'] as List? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final typeLabel = widget.data['type'] == 'long'
        ? 'Long Answer Type Questions'
        : 'Short Type Questions';
    final allShown =
        questions.isNotEmpty && revealedIndices.length == questions.length;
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
              setState(() {
                if (allShown) {
                  revealedIndices.clear();
                } else {
                  revealedIndices.addAll(
                    List.generate(questions.length, (i) => i),
                  );
                }
              });
            },
            child: Text(allShown ? 'Hide All' : 'Show All'),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        itemCount: questions.length + 1,
        itemBuilder: (context, idx) {
          if (idx == 0) {
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.data['subject'] ?? ''} · $typeLabel',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${questions.length} Questions with Solutions',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          final qIdx = idx - 1;
          final q = questions[qIdx];
          final qNum = q['id'] ?? idx;
          final qText = _formatMathReadable(q['question']?.toString() ?? '');
          final aText = _formatMathReadable(q['answer']?.toString() ?? '');
          final isOpen = revealedIndices.contains(qIdx);
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _ink,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Q$qNum',
                        style: const TextStyle(
                          color: _surface,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        qText,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: 700,
                          color: _ink,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
                if (aText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        if (isOpen) {
                          revealedIndices.remove(qIdx);
                        } else {
                          revealedIndices.add(qIdx);
                        }
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isOpen ? _surface : _ink,
                      backgroundColor: isOpen ? _ink : _surface,
                      side: BorderSide(color: isOpen ? _ink : _line),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      isOpen ? 'Hide Solution' : 'Show Solution',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (isOpen && aText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F6),
                      borderRadius: BorderRadius.circular(10),
                      border: const Border(
                        left: BorderSide(color: _ink, width: 3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SOLUTION / ANSWER',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          aText,
                          style: const TextStyle(
                            fontSize: 14,
                            color: _ink,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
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
  String iqType = 'short';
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
    if (section == importantQuestions) {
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
            .where(
              (d) =>
                  section != importantQuestions ||
                  widget.manage ||
                  (d.data()['type'] ?? 'short') == iqType,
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 98),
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
            final details = [
              data['chapter'],
              data['description'],
              data['message'],
              if (section == tests)
                '${(data['questions'] as List?)?.length ?? 0} questions · ${data['durationMinutes'] ?? 20} min',
              if (section == importantQuestions)
                '${(data['questions'] as List?)?.length ?? 0} questions with solutions',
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
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      if (isVideo) ...[
                        _VideoThumbnail(link: data['link'] as String?),
                        const SizedBox(width: 12),
                      ],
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
                            const SizedBox(height: 4),
                            Text(
                              data['title'] ?? '',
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

class ImportantQuestionsReaderScreen extends StatefulWidget {
  final Data data;
  const ImportantQuestionsReaderScreen({super.key, required this.data});

  @override
  State<ImportantQuestionsReaderScreen> createState() =>
      _ImportantQuestionsReaderScreenState();
}

String _formatMathReadable(String input) {
  var s = input
      .replaceAll('**', '')
      .replaceAll(r'\[', '\n')
      .replaceAll(r'\]', '\n')
      .replaceAll(r'\(', '')
      .replaceAll(r'\)', '')
      .replaceAll(r'\times', '×')
      .replaceAll(r'\div', '÷')
      .replaceAll(r'\pm', '±')
      .replaceAll(r'\leq', '≤')
      .replaceAll(r'\le', '≤')
      .replaceAll(r'\geq', '≥')
      .replaceAll(r'\ge', '≥')
      .replaceAll(r'\neq', '≠')
      .replaceAll(r'\approx', '≈')
      .replaceAll(r'\pi', 'π')
      .replaceAll(r'\theta', 'θ')
      .replaceAll(r'\alpha', 'α')
      .replaceAll(r'\beta', 'β')
      .replaceAll(r'\gamma', 'γ')
      .replaceAll(r'\Delta', 'Δ')
      .replaceAll(r'\degree', '°')
      .replaceAll(r'^\circ', '°')
      .replaceAll(r'\rightarrow', '→')
      .replaceAll(r'\Rightarrow', '⇒')
      .replaceAll(r'\cdot', '·');
  s = s.replaceAllMapped(
    RegExp(r'\\frac\{([^}]*)\}\{([^}]*)\}'),
    (m) => '(${m[1]})/(${m[2]})',
  );
  s = s.replaceAllMapped(
    RegExp(r'\\sqrt\{([^}]*)\}'),
    (m) => '√(${m[1]})',
  );
  return s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class _ImportantQuestionsReaderScreenState
    extends State<ImportantQuestionsReaderScreen> {
  final Set<int> revealedIndices = {};

  @override
  Widget build(BuildContext context) {
    final questions = (widget.data['questions'] as List? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final typeLabel = widget.data['type'] == 'long'
        ? 'Long Answer Type Questions'
        : 'Short Type Questions';
    final allShown =
        questions.isNotEmpty && revealedIndices.length == questions.length;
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
              setState(() {
                if (allShown) {
                  revealedIndices.clear();
                } else {
                  revealedIndices.addAll(
                    List.generate(questions.length, (i) => i),
                  );
                }
              });
            },
            child: Text(allShown ? 'Hide All' : 'Show All'),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        itemCount: questions.length + 1,
        itemBuilder: (context, idx) {
          if (idx == 0) {
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.data['subject'] ?? ''} · $typeLabel',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${questions.length} Questions with Solutions',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          final qIdx = idx - 1;
          final q = questions[qIdx];
          final qNum = q['id'] ?? idx;
          final qText = _formatMathReadable(q['question']?.toString() ?? '');
          final aText = _formatMathReadable(q['answer']?.toString() ?? '');
          final isOpen = revealedIndices.contains(qIdx);
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _ink,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Q$qNum',
                        style: const TextStyle(
                          color: _surface,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        qText,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: 700,
                          color: _ink,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
                if (aText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        if (isOpen) {
                          revealedIndices.remove(qIdx);
                        } else {
                          revealedIndices.add(qIdx);
                        }
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isOpen ? _surface : _ink,
                      backgroundColor: isOpen ? _ink : _surface,
                      side: BorderSide(color: isOpen ? _ink : _line),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      isOpen ? 'Hide Solution' : 'Show Solution',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (isOpen && aText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F6),
                      borderRadius: BorderRadius.circular(10),
                      border: const Border(
                        left: BorderSide(color: _ink, width: 3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SOLUTION / ANSWER',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          aText,
                          style: const TextStyle(
                            fontSize: 14,
                            color: _ink,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
