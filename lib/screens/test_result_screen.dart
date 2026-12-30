import 'dart:io';
import 'dart:ui' as ui;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/mcq_test_model.dart';
import '../services/local_store.dart';
import '../widgets/math_text.dart';
import 'mcq_player_screen.dart';

class TestResultScreen extends StatefulWidget {
  final McqTest test;
  final Map<int, int> selectedAnswers;
  final int timeTakenSeconds;

  const TestResultScreen({
    super.key,
    required this.test,
    required this.selectedAnswers,
    required this.timeTakenSeconds,
  });

  @override
  State<TestResultScreen> createState() => _TestResultScreenState();
}

class _TestResultScreenState extends State<TestResultScreen> {
  final GlobalKey _shareCardKey = GlobalKey();
  String? _photoPath;
  String _studentName = 'Student';
  bool _sharing = false;

  McqTest get test => widget.test;
  Map<int, int> get selectedAnswers => widget.selectedAnswers;
  int get timeTakenSeconds => widget.timeTakenSeconds;

  String get _cleanTitle => test.title
      .replaceAll(
        RegExp(r'\s*[-–—]?\s*MCQ Practice Test\s*$', caseSensitive: false),
        '',
      )
      .trim();

  @override
  void initState() {
    super.initState();
    int correct = 0;
    for (int i = 0; i < test.questions.length; i++) {
      if (selectedAnswers[i] == test.questions[i].correctOption) {
        correct++;
      }
    }
    LocalStore.saveMcqResult(
      testId: test.id,
      title: _cleanTitle.isNotEmpty ? _cleanTitle : test.title,
      subject: test.subject,
      score: correct,
      total: test.questions.length,
    );
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final photo = await LocalStore.getProfilePhotoPath();
    final savedName = await LocalStore.getDisplayName();
    final authName = FirebaseAuth.instance.currentUser?.displayName;
    if (!mounted) return;
    setState(() {
      _photoPath = photo;
      _studentName = (savedName != null && savedName.trim().isNotEmpty)
          ? savedName.trim()
          : (authName != null && authName.trim().isNotEmpty)
              ? authName.trim()
              : 'Student';
    });
  }

  String _formatTime(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}m ${secs.toString().padLeft(2, '0')}s';
  }

  String _todayLabel() {
    final now = DateTime.now();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }

  Future<void> _shareResult(int correct, int total, int percentage) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary = _shareCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Card not ready');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('Could not render image');
      }
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/ultra10th_result_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List());
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        text:
            '$_studentName scored $correct/$total ($percentage%) in ${_cleanTitle.isNotEmpty ? _cleanTitle : test.title} (${test.subject}) on Ultra 10th App!',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share result image.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Widget _gridStat({
    required IconData icon,
    required Color accent,
    required Color bg,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF111111),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int correctCount = 0;
    int wrongCount = 0;
    int unattemptedCount = 0;

    for (int i = 0; i < test.questions.length; i++) {
      final selected = selectedAnswers[i];
      if (selected == null) {
        unattemptedCount++;
      } else if (selected == test.questions[i].correctOption) {
        correctCount++;
      } else {
        wrongCount++;
      }
    }

    final totalQuestions = test.questions.length;
    final percentage = totalQuestions > 0
        ? ((correctCount / totalQuestions) * 100).round()
        : 0;

    String verdict;
    if (percentage >= 80) {
      verdict = 'Outstanding Performance! 🏆';
    } else if (percentage >= 50) {
      verdict = 'Good Effort, Keep Practicing! 👍';
    } else {
      verdict = 'Needs Revision & Practice 📚';
    }

    final chapterTitle = _cleanTitle.isNotEmpty ? _cleanTitle : test.title;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFFFF),
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Test Results',
          style: GoogleFonts.plusJakartaSans(
            color: const Color(0xFF111111),
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_rounded, color: Color(0xFF111111)),
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            tooltip: 'Back to Home',
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE5E5E5)),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Shareable Result Card (Matches Approved Grid Layout)
            RepaintBoundary(
              key: _shareCardKey,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE0E0E0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Card Header
                    Row(
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/images/ultra-10th-logo.jpg',
                            width: 24,
                            height: 24,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Ultra 10th',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF111111),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF111111),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'RESULT CARD',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(height: 1, color: Color(0xFFEEEEEE)),
                    ),

                    // Profile Row
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: const Color(0xFF111111),
                          foregroundColor: Colors.white,
                          backgroundImage: _photoPath != null
                              ? FileImage(File(_photoPath!))
                              : null,
                          child: _photoPath == null
                              ? Text(
                                  (_studentName.isNotEmpty
                                          ? _studentName[0]
                                          : 'S')
                                      .toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _studentName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF111111),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${test.subject} · Class 10',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF666666),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Chapter Name
                    Text(
                      chapterTitle,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Score Banner
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 14,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111111),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '$correctCount / $totalQuestions   ($percentage%)',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            verdict,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2x2 Grid Stats
                    Row(
                      children: [
                        Expanded(
                          child: _gridStat(
                            icon: Icons.check_circle_outline_rounded,
                            accent: const Color(0xFF15803D),
                            bg: const Color(0xFFF0FDF4),
                            label: 'Correct',
                            value: '$correctCount',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _gridStat(
                            icon: Icons.cancel_outlined,
                            accent: const Color(0xFFDC2626),
                            bg: const Color(0xFFFEF2F2),
                            label: 'Wrong',
                            value: '$wrongCount',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _gridStat(
                            icon: Icons.remove_circle_outline_rounded,
                            accent: const Color(0xFFB45309),
                            bg: const Color(0xFFFFFBEB),
                            label: 'Skipped',
                            value: '$unattemptedCount',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _gridStat(
                            icon: Icons.timer_outlined,
                            accent: const Color(0xFF1D4ED8),
                            bg: const Color(0xFFEFF6FF),
                            label: 'Time Taken',
                            value: _formatTime(timeTakenSeconds),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    Text(
                      'Ultra 10th App · ${_todayLabel()}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF888888),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Share Result on WhatsApp Button
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _sharing
                    ? null
                    : () => _shareResult(correctCount, totalQuestions, percentage),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _sharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.share_rounded, size: 20),
                label: Text(
                  _sharing ? 'Preparing Result Image…' : 'Share Result on WhatsApp',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Reattempt / Back Row
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => McqPlayerScreen(test: test),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF111111),
                      side: const BorderSide(color: Color(0xFFD4D4D4)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Retake Test',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF111111),
                      side: const BorderSide(color: Color(0xFFD4D4D4)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 26),

            // Detailed Question Solutions
            Text(
              'Question Solutions & Answers',
              style: GoogleFonts.plusJakartaSans(
                color: const Color(0xFF111111),
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Review your chosen options alongside explanations.',
              style: TextStyle(color: Color(0xFF606060), fontSize: 12.5),
            ),
            const SizedBox(height: 14),

            ...List.generate(test.questions.length, (index) {
              final q = test.questions[index];
              final studentAnswer = selectedAnswers[index];
              final isCorrect = studentAnswer == q.correctOption;
              final isUnattempted = studentAnswer == null;

              Color statusColor;
              String statusLabel;
              IconData statusIcon;
              if (isUnattempted) {
                statusColor = const Color(0xFFD97706);
                statusLabel = 'Unattempted';
                statusIcon = Icons.remove_circle_outline;
              } else if (isCorrect) {
                statusColor = const Color(0xFF16A34A);
                statusLabel = 'Correct (+1)';
                statusIcon = Icons.check_circle_outline;
              } else {
                statusColor = const Color(0xFFDC2626);
                statusLabel = 'Incorrect (0)';
                statusIcon = Icons.cancel_outlined;
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E5E5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7F7F7),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFDEDEDE)),
                          ),
                          child: Text(
                            'Q ${index + 1}',
                            style: const TextStyle(
                              color: Color(0xFF111111),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Icon(statusIcon, color: statusColor, size: 15),
                            const SizedBox(width: 4),
                            Text(
                              statusLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    MathText(
                      q.question,
                      subject: test.subject,
                      chapter: test.chapter,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        color: const Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(q.options.length, (optIdx) {
                      final isStudentChoice = studentAnswer == optIdx;
                      final isCorrectChoice = q.correctOption == optIdx;

                      Color optBg = const Color(0xFFF7F7F7);
                      Color optBorder = const Color(0xFFE5E5E5);
                      Color textColor = const Color(0xFF111111);
                      Widget? trailingIcon;

                      if (isCorrectChoice) {
                        optBg = const Color(0xFFF0FDF4);
                        optBorder = const Color(0xFF86EFAC);
                        textColor = const Color(0xFF166534);
                        trailingIcon = const Icon(
                          Icons.check,
                          color: Color(0xFF166534),
                          size: 16,
                        );
                      } else if (isStudentChoice && !isCorrect) {
                        optBg = const Color(0xFFFEF2F2);
                        optBorder = const Color(0xFFFECACA);
                        textColor = const Color(0xFF991B1B);
                        trailingIcon = const Icon(
                          Icons.close,
                          color: Color(0xFF991B1B),
                          size: 16,
                        );
                      }

                      final optLetter = String.fromCharCode(65 + optIdx);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: optBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: optBorder),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '$optLetter. ',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                            Expanded(
                              child: MathText(
                                q.options[optIdx],
                                subject: test.subject,
                                chapter: test.chapter,
                                backgroundColor: optBg,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isCorrectChoice || isStudentChoice
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: textColor,
                                ),
                              ),
                            ),
                            if (trailingIcon != null) trailingIcon,
                          ],
                        ),
                      );
                    }),
                    if (q.explanation.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F7F7),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFDEDEDE)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.lightbulb_outline,
                              size: 16,
                              color: Color(0xFF111111),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Explanation:',
                                    style: TextStyle(
                                      color: Color(0xFF111111),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  MathText(
                                    q.explanation,
                                    subject: test.subject,
                                    chapter: test.chapter,
                                    backgroundColor: const Color(0xFFF7F7F7),
                                    style: const TextStyle(
                                      color: Color(0xFF606060),
                                      fontSize: 12,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
