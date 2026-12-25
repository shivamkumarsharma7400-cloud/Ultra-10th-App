import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../models/catalog.dart';
import 'reader.dart';

Future<bool> confirm(
  BuildContext context,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class Account extends StatelessWidget {
  final UserModel? user;
  final VoidCallback onLogout, onLogin;
  const Account({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (user != null)
        Card(
          elevation: 0,
          color: Colors.white,
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(user!.name),
            subtitle: Text(
              [
                user!.email,
                user!.mobile,
                user!.isAdmin ? 'Admin' : 'Student',
              ].where((s) => s.isNotEmpty).join('\n'),
            ),
          ),
        )
      else
        FilledButton(
          onPressed: onLogin,
          child: const Text('Sign in or create an account'),
        ),
      ListTile(
        leading: const Icon(Icons.video_library_outlined),
        title: const Text('YouTube classroom'),
        onTap: () => openLink(context, 'https://www.youtube.com/@ultra_10th'),
      ),
      ListTile(
        leading: const Icon(Icons.language),
        title: const Text('Ultra 10th website'),
        onTap: () => openLink(context, 'https://ultra10th.in'),
      ),
      const Divider(),
      const Padding(
        padding: EdgeInsets.all(14),
        child: Text(
          'Common questions',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
      for (final faq in const {
        'How do I start a test?':
            'Sign in, tap MCQ and select your chapter. Start the timer when ready. Review answers and explanations after submitting.',
        'Are these resources free?':
            'Yes. Class 10 notes, chapter tests and cartoon lessons are free.',
        'How do I create an account?':
            'Select Sign up on the sign-in screen and register with your email or phone. You can also continue with Google.',
        'Missing a chapter or found a mistake?':
            'Email ultratenth@gmail.com with the subject and chapter.',
      }.entries)
        ExpansionTile(
          title: Text(faq.key),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [Text(faq.value)],
        ),
      ListTile(
        leading: const Icon(Icons.mail_outline),
        title: const Text('Contact support'),
        subtitle: const Text('ultratenth@gmail.com'),
        onTap: () => openLink(context, 'mailto:ultratenth@gmail.com'),
      ),
      ListTile(
        leading: const Icon(Icons.policy_outlined),
        title: const Text('Privacy policy'),
        onTap: () => openLink(context, 'https://ultra10th.in/#privacy'),
      ),
      ListTile(
        leading: const Icon(Icons.person_remove_outlined),
        title: const Text('Request account deletion'),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DeletionForm(user: user)),
        ),
      ),
      if (user != null)
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
    ],
  );
}

class DeletionForm extends StatefulWidget {
  final UserModel? user;
  const DeletionForm({super.key, this.user});
  @override
  State<DeletionForm> createState() => _DeletionFormState();
}

class _DeletionFormState extends State<DeletionForm> {
  static const reasons = [
    'Completed Class 10th Board Exams',
    'No longer using the app',
    'Privacy / data concerns',
    'Switching to a different account',
    'Encountered issues or bugs',
    'Other',
  ];
  late String name = widget.user?.name ?? '',
      email = widget.user?.email ?? '',
      mobile = widget.user?.mobile ?? '';
  String reason = reasons.first, feedback = '';
  String? receipt;
  bool checked = false, busy = false;

  Future<void> send() async {
    final phoneOnly =
        widget.user != null &&
        widget.user!.email.isEmpty &&
        email.isEmpty &&
        indianMobile(mobile) != null;
    if (name.isEmpty ||
        (!phoneOnly &&
            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email))) {
      feedbackMessage(
        context,
        'Enter your name and registered email or verified account number.',
      );
      return;
    }
    setState(() => busy = true);
    final ref = FirebaseFirestore.instance.collection(requests).doc();
    final id = 'DEL-${ref.id.substring(0, 8).toUpperCase()}';
    try {
      await ref.set({
        'requestId': id,
        'name': name,
        'email': email.toLowerCase(),
        'mobile': mobile.isEmpty ? null : mobile,
        'reason': reason,
        'feedback': feedback.isEmpty ? null : feedback,
        'status': 'pending',
        'userId': widget.user?.uid,
        'userRole': widget.user?.role ?? 'student',
        'source': 'android_app',
        'submittedAt': FieldValue.serverTimestamp(),
        'userAgent': 'Ultra 10th Android',
      });
      if (mounted) setState(() => receipt = id);
    } catch (_) {
      if (mounted) {
        feedbackMessage(
          context,
          'Request failed. Please contact ultratenth@gmail.com.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Account deletion')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: receipt != null
          ? [
              const Icon(Icons.check_circle_outline, size: 52),
              const SizedBox(height: 20),
              SelectableText(
                'Request submitted · $receipt\n\nYour request is pending review. Save this reference to contact ultratenth@gmail.com for help or cancellation.',
              ),
            ]
          : [
              const Text(
                'Our team will review your request before removing your profile and associated data. Deletion is permanent once processed.',
              ),
              TextFormField(
                initialValue: name,
                onChanged: (v) => name = v.trim(),
                decoration: const InputDecoration(labelText: 'Full name'),
              ),
              TextFormField(
                initialValue: email,
                onChanged: (v) => email = v.trim(),
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Registered email',
                ),
              ),
              TextFormField(
                initialValue: mobile,
                readOnly:
                    widget.user?.email.isEmpty == true &&
                    widget.user!.mobile.isNotEmpty,
                onChanged: (v) => mobile = v.trim(),
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Mobile number'),
              ),
              DropdownButtonFormField<String>(
                initialValue: reason,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Reason'),
                items: [
                  for (final r in reasons)
                    DropdownMenuItem(
                      value: r,
                      child: Text(r, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => reason = v!,
              ),
              TextField(
                onChanged: (v) => feedback = v.trim(),
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Feedback (optional)',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: checked,
                onChanged: (v) => setState(() => checked = v!),
                title: const Text(
                  'I authorize deletion of my account and data.',
                ),
              ),
              FilledButton(
                onPressed: checked && !busy ? send : null,
                child: Text(busy ? 'Submitting…' : 'Submit request'),
              ),
            ],
    ),
  );
}
