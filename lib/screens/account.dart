import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../models/catalog.dart';
import '../services/local_store.dart';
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
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        // Clean Profile Header Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5E5E5)),
          ),
          child: user != null
              ? Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: const Color(0xFF111111),
                      foregroundColor: Colors.white,
                      child: Text(
                        (user!.name.isNotEmpty ? user!.name[0] : 'S').toUpperCase(),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user!.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111111),
                            ),
                          ),
                          const SizedBox(height: 3),
                          if (user!.email.isNotEmpty || user!.mobile.isNotEmpty)
                            Text(
                              user!.email.isNotEmpty ? user!.email : user!.mobile,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: Color(0xFF666666),
                              ),
                            ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              user!.isAdmin ? 'Admin' : 'Class 10 Student',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF111111),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 40,
                      color: Color(0xFF111111),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Sign in to sync your study access',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: onLogin,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF111111),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Sign in / Create account'),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 14),

        // Local Study Summary (Offline PDFs + Attempted MCQs)
        ValueListenableBuilder<int>(
          valueListenable: LocalStore.revision,
          builder: (context, _, _) => FutureBuilder<List<dynamic>>(
            future: Future.wait([
              LocalStore.getOfflineDocs(),
              LocalStore.getAllMcqResults(),
            ]),
            builder: (context, snap) {
              final offlineCount =
                  snap.hasData ? (snap.data![0] as List).length : 0;
              final mcqCount =
                  snap.hasData ? (snap.data![1] as Map).length : 0;
              return Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const OfflineDownloadsScreen(),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE5E5E5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.offline_pin_rounded,
                              size: 20,
                              color: Color(0xFF15803D),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '$offlineCount',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF111111),
                              ),
                            ),
                            const Text(
                              'Offline PDFs',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF666666),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE5E5E5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.quiz_outlined,
                            size: 20,
                            color: Color(0xFF111111),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$mcqCount',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111111),
                            ),
                          ),
                          const Text(
                            'Tests Attempted',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF666666),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // Essential Links Only
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E5E5)),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.offline_pin_outlined, color: Color(0xFF111111)),
                title: const Text('Offline Downloads', style: TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const OfflineDownloadsScreen(),
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFEEEEEE)),
              ListTile(
                leading: const Icon(Icons.mail_outline, color: Color(0xFF111111)),
                title: const Text('Contact support', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('ultratenth@gmail.com'),
                onTap: () => openLink(context, 'mailto:ultratenth@gmail.com'),
              ),
              const Divider(height: 1, color: Color(0xFFEEEEEE)),
              ListTile(
                leading: const Icon(Icons.policy_outlined, color: Color(0xFF111111)),
                title: const Text('Privacy policy', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => openLink(context, 'https://ultra10th.in/#privacy'),
              ),
              const Divider(height: 1, color: Color(0xFFEEEEEE)),
              ListTile(
                leading: const Icon(Icons.person_remove_outlined, color: Color(0xFF111111)),
                title: const Text('Request account deletion', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => DeletionForm(user: user)),
                ),
              ),
            ],
          ),
        ),
        if (user != null) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: onLogout,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF111111),
                side: const BorderSide(color: Color(0xFFD4D4D4)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: const Text(
                'Sign out',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ],
    );
  }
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
