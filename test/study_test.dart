import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_10th_app/models/catalog.dart';
import 'package:ultra_10th_app/models/user_model.dart';
import 'package:ultra_10th_app/models/question_bank.dart';
import 'package:ultra_10th_app/models/mcq_test_model.dart';
import 'package:ultra_10th_app/screens/account.dart';
import 'package:ultra_10th_app/screens/editor.dart';
import 'package:ultra_10th_app/screens/phone_auth.dart';

void main() {
  test('Website collections and filters', () {
    const item = {
      'title': 'Light',
      'category': 'notes',
      'subject': 'Science',
      'chapter': 'Chapter 3',
      'description': 'Mirrors',
    };
    expect(
      matchesItem(
        item,
        resources,
        query: ' mIRR ',
        subject: 'Science',
        category: 'notes',
      ),
      isTrue,
    );
    expect(matchesItem(item, resources, subject: 'Hindi'), isFalse);
    expect(matchesItem(item, resources, category: 'videos'), isFalse);
    expect(matchesItem({'category': 'mcq'}, resources), isFalse);
    const notice = {'message': 'New dates', 'isActive': false};
    expect(matchesItem(notice, notices), isFalse);
    expect(matchesItem(notice, notices, manage: true, query: 'dates'), isTrue);
    expect(matchesItem({'title': 'Exam'}, notices), isTrue);
  });
  test('Drive, Docs and YouTube previews use recognized domains', () {
    expect(
      previewLink('https://drive.google.com/open?id=A-b')?.path,
      '/file/d/A-b/preview',
    );
    expect(
      previewLink(
        'https://drive.google.com/file/d/abc/view?resourcekey=k',
      )?.queryParameters['resourcekey'],
      'k',
    );
    expect(
      previewLink('https://docs.google.com/presentation/d/xyz/edit')?.path,
      '/presentation/d/xyz/preview',
    );
    for (final link in [
      'youtu.be/abcdefghijk',
      'www.youtube.com/shorts/abcdefghijk',
      'youtube.com/watch?x=true&v=abcdefghijk',
    ]) {
      expect(previewLink('https://$link')?.path, '/embed/abcdefghijk');
    }
    expect(
      previewLink('https://drive.google.com.example.org/file/d/x/view'),
      isNull,
    );
    expect(webLink('javascript:alert(1)'), isNull);
    expect(webLink('file:///etc'), isNull);
  });
  test('Indian mobile number matching', () {
    for (final number in ['+91 98765 43210', '09876543210', '9876543210']) {
      expect(indianMobile(number), '9876543210');
    }
    expect(indianMobile('1234567890'), isNull);
  });
  test('Bank import and Firestore MCQ round trip', () {
    final questions = parseBank(
      'Q1. Find x\nA) 2\nB) 4\nAnswer: B\nExplanation: Twice two\nQuestion 2: Pick one\n1) Red\n2) Blue\nCorrect: 1',
    );
    expect(questions, hasLength(2));
    final test = McqTest.fromData('quiz', {
      'durationMinutes': 10,
      'questions': prepareQuestions(questions),
    });
    expect(test.playable, isTrue);
    expect(test.questions.first.correctOption, 1);
    expect(test.questions.first.explanation, 'Twice two');
    expect(test.questions.last.options, ['Red', 'Blue']);
    expect(test.questions.last.id, 2);
    expect(test.durationMinutes, 10);
  });
  test(
    'Reject missing answers, preserve correct option across blank choices',
    () {
      final questions = parseBank('Q: Test\nA) First\nB) Second');
      expect(() => prepareQuestions(questions), throwsFormatException);
      questions.first['options'] = ['A', '', 'C', ''];
      questions.first['correctOption'] = 2;
      expect(prepareQuestions(questions).single['correctOption'], 1);
      expect(McqTest.fromData('bad', {}).playable, isFalse);
    },
  );
  testWidgets('Deletion requires explicit confirmation and prefills user', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DeletionForm(
          user: UserModel(uid: 'u', name: 'Asha', email: 'a@example.org'),
        ),
      ),
    );
    expect(find.text('Asha'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
  testWidgets('Invalid phone is rejected before sending SMS', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PhoneAuth(signup: false)));
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(find.textContaining('valid Indian mobile'), findsOneWidget);
  });
  testWidgets(
    'Admin test editor supports manual entry and guards empty saves',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Editor(section: tests)));
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter a title.'), findsWidgets);
      await tester.tap(find.text('Add question'));
      await tester.pump();
      expect(find.text('Question 1'), findsOneWidget);
    },
  );
}
