import 'dart:math' as math;
import 'package:flutter/material.dart';

class StudySubjectMeta {
  final String name;
  final String shortLabel;
  final String symbol;
  final Color base;
  final Color shade;

  const StudySubjectMeta({
    required this.name,
    required this.shortLabel,
    required this.symbol,
    required this.base,
    required this.shade,
  });
}

// Exact subject palette matching Ultra-10th-website-main/src/components/StudyArt.jsx
const studySubjectCards = <StudySubjectMeta>[
  StudySubjectMeta(
    name: 'Hindi',
    shortLabel: 'Hindi',
    symbol: 'अ',
    base: Color(0xFFDF414E),
    shade: Color(0xFF9E203E),
  ),
  StudySubjectMeta(
    name: 'English',
    shortLabel: 'English',
    symbol: 'Aa',
    base: Color(0xFF337AE8),
    shade: Color(0xFF1D41AA),
  ),
  StudySubjectMeta(
    name: 'Mathematics',
    shortLabel: 'Math',
    symbol: 'π',
    base: Color(0xFF8753DA),
    shade: Color(0xFF5526A3),
  ),
  StudySubjectMeta(
    name: 'Science',
    shortLabel: 'Science',
    symbol: 'atom',
    base: Color(0xFF119C84),
    shade: Color(0xFF046357),
  ),
  StudySubjectMeta(
    name: 'Social Science',
    shortLabel: 'SST',
    symbol: 'globe',
    base: Color(0xFFE98329),
    shade: Color(0xFFAA4712),
  ),
  StudySubjectMeta(
    name: 'Sanskrit',
    shortLabel: 'Sanskrit',
    symbol: 'ज्ञ',
    base: Color(0xFFC44791),
    shade: Color(0xFF8A2267),
  ),
];

/// Renders the exact website subject poster card (1:1 port of StudyArt.jsx).
class StudyPosterCard extends StatelessWidget {
  final String category;
  final StudySubjectMeta subject;
  final double width;
  final VoidCallback onTap;

  const StudyPosterCard({
    super.key,
    required this.category,
    required this.subject,
    this.width = 188,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSolid = category == 'videos' || category == 'mcq';
    final pastelBg = Color.lerp(subject.base, Colors.white, 0.83)!;
    final topGrad = Color.lerp(subject.base, Colors.white, 0.10)!;
    final fg = isSolid ? Colors.white : subject.shade;
    final height = width * 0.75; // Exact 4:3 aspect ratio

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: isSolid
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const [0.0, 0.43, 1.0],
                        colors: [topGrad, subject.base, subject.shade],
                      )
                    : null,
                color: isSolid ? null : pastelBg,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 0,
                    spreadRadius: 1,
                    offset: Offset.zero,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: CustomPaint(
                painter: _SubjectArtPainter(
                  category: category,
                  subject: subject,
                  isSolid: isSolid,
                  foreground: fg,
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: EdgeInsets.all(height * 0.085),
                    child: SizedBox(
                      width: height * 0.16,
                      height: height * 0.16,
                      child: CustomPaint(
                        painter: _CategoryMarkPainter(
                          category: category,
                          color: fg.withValues(alpha: 0.92),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subject.shortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111111),
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryMarkPainter extends CustomPainter {
  final String category;
  final Color color;

  _CategoryMarkPainter({required this.category, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (category) {
      case 'videos':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 4, 18, 16),
            const Radius.circular(2),
          ),
          p,
        );
        final tri = Path()
          ..moveTo(10, 9)
          ..lineTo(10, 15)
          ..lineTo(15, 12)
          ..close();
        canvas.drawPath(tri, p);
      case 'notes':
        canvas.drawRect(const Rect.fromLTWH(6, 3, 13, 18), p);
        for (final y in [7.0, 12.0, 17.0]) {
          canvas.drawLine(Offset(4, y), Offset(8, y), p);
        }
        canvas.drawLine(const Offset(11, 8), const Offset(16, 8), p);
        canvas.drawLine(const Offset(11, 12), const Offset(16, 12), p);
      case 'mcq':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 3, 14, 18),
            const Radius.circular(2),
          ),
          p,
        );
        final q = Path()
          ..moveTo(9.2, 9.2)
          ..cubicTo(9.2, 6.2, 14.8, 6.2, 14.8, 9.2)
          ..cubicTo(14.8, 11, 12, 11.4, 12, 13.5);
        canvas.drawPath(q, p);
        canvas.drawCircle(
          const Offset(12, 17),
          1.1,
          Paint()..color = color,
        );
      case 'ebooks':
        final bookLeft = Path()
          ..moveTo(4, 5)
          ..arcToPoint(const Offset(6, 3), radius: const Radius.circular(2))
          ..lineTo(9, 3)
          ..arcToPoint(const Offset(12, 6), radius: const Radius.circular(3))
          ..lineTo(12, 20)
          ..arcToPoint(const Offset(10, 18), radius: const Radius.circular(2))
          ..lineTo(4, 18)
          ..close();
        final bookRight = Path()
          ..moveTo(20, 5)
          ..arcToPoint(
            const Offset(18, 3),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(15, 3)
          ..arcToPoint(
            const Offset(12, 6),
            radius: const Radius.circular(3),
            clockwise: false,
          )
          ..lineTo(12, 20)
          ..arcToPoint(
            const Offset(14, 18),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(20, 18)
          ..close();
        canvas.drawPath(bookLeft, p);
        canvas.drawPath(bookRight, p);
      case 'questions':
        canvas.drawCircle(const Offset(12, 12), 9, p);
        final q = Path()
          ..moveTo(9.5, 9)
          ..cubicTo(9.5, 6.3, 14.6, 6.3, 14.6, 9)
          ..cubicTo(14.6, 10.6, 12, 11, 12, 13);
        canvas.drawPath(q, p);
        canvas.drawCircle(
          const Offset(12, 16.5),
          1.0,
          Paint()..color = color,
        );
      default: // samplepaper
        final doc = Path()
          ..moveTo(5, 2)
          ..lineTo(15, 2)
          ..lineTo(19, 6)
          ..lineTo(19, 22)
          ..lineTo(5, 22)
          ..close();
        canvas.drawPath(doc, p);
        canvas.drawLine(const Offset(9, 10), const Offset(15, 10), p);
        canvas.drawLine(const Offset(9, 14), const Offset(15, 14), p);
        canvas.drawLine(const Offset(9, 18), const Offset(13, 18), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CategoryMarkPainter oldDelegate) =>
      oldDelegate.category != category || oldDelegate.color != color;
}

class _SubjectArtPainter extends CustomPainter {
  final String category;
  final StudySubjectMeta subject;
  final bool isSolid;
  final Color foreground;

  _SubjectArtPainter({
    required this.category,
    required this.subject,
    required this.isSolid,
    required this.foreground,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle 9x8 grid background matching .subject-face:before
    final gridPaint = Paint()
      ..color = isSolid
          ? Colors.white.withValues(alpha: 0.13)
          : subject.shade.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    final dx = size.width / 9.0;
    final dy = size.height / 8.0;
    for (int i = 1; i < 9; i++) {
      canvas.drawLine(Offset(dx * i, 0), Offset(dx * i, size.height), gridPaint);
    }
    for (int j = 1; j < 8; j++) {
      canvas.drawLine(Offset(0, dy * j), Offset(size.width, dy * j), gridPaint);
    }

    // 2. Scale SVG coordinate space (viewBox="0 0 180 150") centered inside card
    final artW = size.width * 0.94;
    final artH = size.height;
    final scale = math.min(artW / 180.0, artH / 150.0);
    final ox = (size.width - 180.0 * scale) / 2.0;
    final oy = (size.height - 150.0 * scale) / 2.0;

    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(scale, scale);

    switch (category) {
      case 'videos':
        _paintVideos(canvas);
      case 'notes':
        _paintNotes(canvas);
      case 'mcq':
        _paintMcq(canvas);
      case 'ebooks':
        _paintEBooks(canvas);
      case 'questions':
        _paintQuestions(canvas);
      default:
        _paintSamplePaper(canvas);
    }

    // Shared corner burst strokes from StudyArt.jsx
    final burst = Paint()
      ..color = foreground
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(42, 48), const Offset(32, 44), burst);
    canvas.drawLine(const Offset(48, 41), const Offset(43, 32), burst);
    canvas.drawLine(const Offset(134, 117), const Offset(142, 123), burst);
    canvas.drawLine(const Offset(127, 124), const Offset(130, 132), burst);

    canvas.restore();
  }

  void _paintVideos(Canvas canvas) {
    canvas.save();
    canvas.translate(90, 78);
    canvas.rotate(-8 * math.pi / 180);
    canvas.save();
    canvas.translate(3, 5);
    _drawEmblem(canvas, subject.shade);
    canvas.restore();
    _drawEmblem(canvas, Colors.white);
    canvas.restore();

    _drawStar(canvas, 143, 32, 9, Colors.white);
    _drawStar(canvas, 37, 111, 7, Colors.white);
    _drawStar(canvas, 154, 108, 4, Colors.white);
  }

  void _paintNotes(Canvas canvas) {
    canvas.save();
    canvas.translate(92, 80);
    canvas.rotate(-9 * math.pi / 180);
    canvas.translate(-92, -80);

    final stroke = Paint()
      ..color = subject.shade
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(49, 28, 94, 116),
        const Radius.circular(7),
      ),
      Paint()..color = subject.shade,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(43, 23, 94, 116),
        const Radius.circular(7),
      ),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(43, 23, 94, 116),
        const Radius.circular(7),
      ),
      stroke,
    );

    final ring = Paint()
      ..color = subject.shade
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final y in [40.0, 60.0, 80.0, 100.0, 120.0]) {
      canvas.drawLine(Offset(37, y), Offset(50, y), ring);
    }
    canvas.drawLine(
      const Offset(60, 25),
      const Offset(60, 136),
      Paint()
        ..color = subject.shade.withValues(alpha: 0.3)
        ..strokeWidth = 2,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(97, 80);
    canvas.rotate(-9 * math.pi / 180);
    canvas.scale(0.63);
    _drawEmblem(canvas, subject.shade);
    canvas.restore();

    _drawStar(canvas, 154, 32, 9, subject.shade);
    _drawStar(canvas, 22, 111, 7, subject.shade);
    _drawStar(canvas, 154, 108, 4, subject.shade);
  }

  void _paintMcq(Canvas canvas) {
    // Shadow circle
    canvas.drawCircle(
      const Offset(94, 81),
      49,
      Paint()..color = subject.shade.withValues(alpha: 0.55),
    );
    // White badge circle
    canvas.drawCircle(
      const Offset(88, 75),
      49,
      Paint()..color = Colors.white,
    );
    // Dashed inner circle
    _drawDashedCircle(
      canvas,
      const Offset(88, 75),
      40,
      Paint()
        ..color = subject.base.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    // Bottom-right checkmark badge
    canvas.drawCircle(
      const Offset(129, 112),
      18,
      Paint()..color = subject.shade,
    );
    canvas.drawCircle(
      const Offset(129, 112),
      18,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    final check = Path()
      ..moveTo(121, 112)
      ..lineTo(126, 117)
      ..lineTo(137, 106);
    canvas.drawPath(
      check,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.save();
    canvas.translate(88, 76);
    canvas.scale(0.56);
    _drawEmblem(canvas, subject.shade);
    canvas.restore();

    _drawStar(canvas, 30, 34, 9, Colors.white);
    _drawStar(canvas, 152, 36, 7, Colors.white);
    _drawStar(canvas, 32, 120, 5, Colors.white);
  }

  void _paintEBooks(Canvas canvas) {
    final shadow = RRect.fromRectAndRadius(
      const Rect.fromLTWH(49, 25, 98, 122),
      const Radius.circular(14),
    );
    canvas.drawRRect(shadow, Paint()..color = subject.shade);

    final tablet = RRect.fromRectAndRadius(
      const Rect.fromLTWH(44, 20, 98, 122),
      const Radius.circular(14),
    );
    canvas.drawRRect(tablet, Paint()..color = Colors.white);
    canvas.drawRRect(
      tablet,
      Paint()
        ..color = subject.shade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final screen = RRect.fromRectAndRadius(
      const Rect.fromLTWH(58, 34, 70, 86),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      screen,
      Paint()..color = subject.shade.withValues(alpha: 0.08),
    );
    canvas.drawRRect(
      screen,
      Paint()
        ..color = subject.shade.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Bookmark ribbon
    final ribbon = Path()
      ..moveTo(110, 34)
      ..lineTo(110, 56)
      ..lineTo(117, 51)
      ..lineTo(124, 56)
      ..lineTo(124, 34)
      ..close();
    canvas.drawPath(ribbon, Paint()..color = subject.shade);

    // Home dot at bottom of e-reader
    canvas.drawCircle(
      const Offset(93, 131),
      4,
      Paint()..color = subject.shade,
    );

    canvas.save();
    canvas.translate(93, 78);
    canvas.scale(0.54);
    _drawEmblem(canvas, subject.shade);
    canvas.restore();

    _drawStar(canvas, 158, 28, 8, subject.shade);
    _drawStar(canvas, 24, 118, 6, subject.shade);
  }

  void _paintQuestions(Canvas canvas) {
    final bubble = Path()
      ..moveTo(40, 30)
      ..lineTo(142, 30)
      ..arcToPoint(const Offset(158, 46), radius: const Radius.circular(16))
      ..lineTo(158, 104)
      ..arcToPoint(const Offset(142, 120), radius: const Radius.circular(16))
      ..lineTo(78, 120)
      ..lineTo(50, 142)
      ..lineTo(56, 120)
      ..lineTo(40, 120)
      ..arcToPoint(const Offset(24, 104), radius: const Radius.circular(16))
      ..lineTo(24, 46)
      ..arcToPoint(const Offset(40, 30), radius: const Radius.circular(16))
      ..close();

    canvas.save();
    canvas.translate(5, 5);
    canvas.drawPath(bubble, Paint()..color = subject.shade);
    canvas.restore();

    canvas.drawPath(bubble, Paint()..color = Colors.white);
    canvas.drawPath(
      bubble,
      Paint()
        ..color = subject.shade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    // Top-right ? badge
    canvas.drawCircle(
      const Offset(144, 34),
      17,
      Paint()..color = subject.shade,
    );
    canvas.drawCircle(
      const Offset(144, 34),
      17,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: '?',
        style: TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(144 - tp.width / 2, 34 - tp.height / 2));

    canvas.save();
    canvas.translate(89, 76);
    canvas.scale(0.56);
    _drawEmblem(canvas, subject.shade);
    canvas.restore();

    _drawStar(canvas, 24, 28, 7, subject.shade);
    _drawStar(canvas, 156, 124, 6, subject.shade);
  }

  void _paintSamplePaper(Canvas canvas) {
    canvas.save();
    canvas.translate(90, 78);
    canvas.rotate(-5 * math.pi / 180);
    canvas.translate(-90, -78);

    // Solid clipboard backing
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(42, 24, 96, 116),
        const Radius.circular(12),
      ),
      Paint()..color = subject.shade,
    );
    // White inner sheet
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(50, 34, 80, 98),
        const Radius.circular(6),
      ),
      Paint()..color = Colors.white,
    );
    // Top clip
    final clip = RRect.fromRectAndRadius(
      const Rect.fromLTWH(68, 14, 44, 22),
      const Radius.circular(6),
    );
    canvas.drawRRect(clip, Paint()..color = subject.shade);
    canvas.drawRRect(
      clip,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(const Offset(90, 24), 3, Paint()..color = Colors.white);

    // Bottom faint sheet lines
    final lineP = Paint()
      ..color = subject.shade.withValues(alpha: 0.28)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(62, 114), const Offset(118, 114), lineP);
    canvas.drawLine(const Offset(62, 123), const Offset(100, 123), lineP);
    canvas.restore();

    canvas.save();
    canvas.translate(90, 76);
    canvas.rotate(-5 * math.pi / 180);
    canvas.scale(0.52);
    _drawEmblem(canvas, subject.shade);
    canvas.restore();

    _drawStar(canvas, 154, 34, 9, subject.shade);
    _drawStar(canvas, 24, 114, 7, subject.shade);
  }

  void _drawEmblem(Canvas canvas, Color color) {
    if (subject.symbol == 'atom') {
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      canvas.save();
      canvas.rotate(-18 * math.pi / 180);
      for (final a in [0.0, 60.0, 120.0]) {
        canvas.save();
        canvas.rotate(a * math.pi / 180);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 108, height: 40),
          stroke,
        );
        canvas.restore();
      }
      canvas.drawCircle(Offset.zero, 8, Paint()..color = color);
      canvas.drawCircle(const Offset(44, -12), 4, Paint()..color = color);
      canvas.restore();
      return;
    }

    if (subject.symbol == 'globe') {
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      canvas.save();
      canvas.rotate(22 * math.pi / 180);
      canvas.drawCircle(Offset.zero, 43, stroke);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 38, height: 86),
        stroke,
      );
      canvas.drawLine(const Offset(-43, 0), const Offset(43, 0), stroke);
      final latTop = Path()
        ..moveTo(-36, -23)
        ..quadraticBezierTo(0, -9, 36, -23);
      final latBot = Path()
        ..moveTo(-36, 23)
        ..quadraticBezierTo(0, 9, 36, 23);
      canvas.drawPath(latTop, stroke);
      canvas.drawPath(latBot, stroke);
      canvas.restore();
      return;
    }

    final isLatin = subject.symbol == 'Aa' || subject.symbol == 'π';
    final tp = TextPainter(
      text: TextSpan(
        text: subject.symbol,
        style: TextStyle(
          color: color,
          fontSize: subject.symbol == 'Aa' ? 79 : 102,
          fontWeight: FontWeight.w800,
          fontFamily: isLatin ? 'serif' : null,
          letterSpacing: -4,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2 + 2));
  }

  void _drawStar(Canvas canvas, double x, double y, double r, Color color) {
    final s = r / 10.0;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(s, s);
    final path = Path()
      ..moveTo(0, -12)
      ..cubicTo(1, -3, 3, -1, 10, 0)
      ..cubicTo(3, 1, 1, 3, 0, 12)
      ..cubicTo(-1, 3, -3, 1, -10, 0)
      ..cubicTo(-3, -1, -1, -3, 0, -12)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    const dashes = 20;
    const sweep = (2 * math.pi) / dashes;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (int i = 0; i < dashes; i++) {
      canvas.drawArc(rect, i * sweep, sweep * 0.54, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SubjectArtPainter oldDelegate) =>
      oldDelegate.category != category ||
      oldDelegate.subject != subject ||
      oldDelegate.isSolid != isSolid ||
      oldDelegate.foreground != foreground;
}
