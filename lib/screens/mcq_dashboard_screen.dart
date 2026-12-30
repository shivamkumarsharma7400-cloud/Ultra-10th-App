import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/mcq_test_model.dart';
import '../services/local_store.dart';
import 'mcq_player_screen.dart';

void showTestIntro(BuildContext context, McqTest test) {
  bool shuffleQuestions = false;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) => SafeArea(
      child: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Color(0xFFFFFFFF),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDEDEDE),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Subject Pill (Website B&W Badge)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F7),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFDEDEDE)),
                ),
                child: Text(
                  test.subject.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF111111),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Test Title
              Text(
                test.title,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF111111),
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (test.chapter.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  test.chapter,
                  style: const TextStyle(
                    color: Color(0xFF606060),
                    fontSize: 14,
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Stats row (B&W cards)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5E5E5)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildModalStat(
                      icon: Icons.quiz_outlined,
                      label: 'Questions',
                      val: '${test.questions.length}',
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: const Color(0xFFDEDEDE),
                    ),
                    _buildModalStat(
                      icon: Icons.timer_outlined,
                      label: 'Duration',
                      val: '${test.durationMinutes} Mins',
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: const Color(0xFFDEDEDE),
                    ),
                    _buildModalStat(
                      icon: Icons.grade_outlined,
                      label: 'Marks',
                      val: '${test.questions.length}',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Rules
              Text(
                'Exam Guidelines:',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF111111),
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              _buildGuideline('Each question carries 1 mark.'),
              _buildGuideline('Timer starts immediately after clicking Start.'),
              _buildGuideline('Auto-submits when time reaches 00:00.'),
              _buildGuideline('Detailed solutions shown after completion.'),

              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E5E5)),
                ),
                child: SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  secondary: const Icon(Icons.shuffle_rounded, color: Color(0xFF111111)),
                  title: const Text(
                    'Shuffle Questions',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111111),
                    ),
                  ),
                  subtitle: const Text(
                    'Randomize question order for fresh practice',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF606060)),
                  ),
                  activeThumbColor: const Color(0xFF111111),
                  value: shuffleQuestions,
                  onChanged: (v) => setSheetState(() => shuffleQuestions = v),
                ),
              ),

              const SizedBox(height: 20),

              // Start button (Solid Black CTA)
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    final activeTest = shuffleQuestions
                        ? McqTest(
                            id: test.id,
                            title: test.title,
                            subject: test.subject,
                            chapter: test.chapter,
                            durationMinutes: test.durationMinutes,
                            questions: List<McqQuestion>.from(test.questions)..shuffle(),
                          )
                        : test;
                    LocalStore.recordActivity({
                      'id': test.id,
                      'kind': 'mcq',
                      'title': test.title,
                      'subject': test.subject,
                      'chapter': test.chapter,
                    });
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => McqPlayerScreen(test: activeTest),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF111111),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Start MCQ Test Now',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      ),
    ),
  );
}

Widget _buildModalStat({
  required IconData icon,
  required String label,
  required String val,
}) {
  return Column(
    children: [
      Icon(icon, color: const Color(0xFF111111), size: 20),
      const SizedBox(height: 4),
      Text(
        val,
        style: GoogleFonts.plusJakartaSans(
          color: const Color(0xFF111111),
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
      Text(
        label,
        style: const TextStyle(color: Color(0xFF606060), fontSize: 11),
      ),
    ],
  );
}

Widget _buildGuideline(String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.check_circle_rounded,
          color: Color(0xFF111111),
          size: 16,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Color(0xFF606060), fontSize: 12),
          ),
        ),
      ],
    ),
  );
}
