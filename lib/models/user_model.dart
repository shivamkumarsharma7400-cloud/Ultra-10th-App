class UserModel {
  final String uid, email, name, mobile, role;
  const UserModel({
    required this.uid,
    required this.email,
    required this.name,
    this.mobile = '',
    this.role = 'student',
  });
  bool get isAdmin => role == 'admin';
}

String? indianMobile(String input) {
  final digits = input.replaceAll(RegExp(r'[\s()+-]'), '');
  return RegExp(r'^(?:91|0)?([6-9]\d{9})$').firstMatch(digits)?.group(1);
}
