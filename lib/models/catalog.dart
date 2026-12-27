typedef Data = Map<String, dynamic>;

const resources = 'resources',
    tests = 'mcq_tests',
    importantQuestions = 'important_questions',
    notices = 'announcements',
    students = 'students',
    requests = 'deletion_requests';
const sections = {
  resources: 'Study library',
  tests: 'Chapter tests',
  importantQuestions: 'Important questions',
  notices: 'Notice board',
  students: 'Students',
  requests: 'Deletion requests',
};
const subjects = [
  'Science',
  'Mathematics',
  'Social Science',
  'English',
  'Hindi',
  'Sanskrit',
  'General',
];
const resourceTypes = {
  'notes': 'Notes',
  'videos': 'Videos',
  'ebooks': 'E-Books',
  'questions': 'Important questions',
  'samplepaper': 'Sample papers',
};
const samplePaperYears = [
  '2026',
  '2025',
  '2024',
  '2023',
  '2022',
  '2021',
  '2020',
  '2019',
  '2018',
];
const noticeTypes = {
  'board_alert': 'Board alert',
  'exam_update': 'Exam update',
  'new_resource': 'New resource',
  'urgent_notice': 'Urgent notice',
  'general': 'General notice',
};

bool matchesItem(
  Data item,
  String section, {
  String category = '',
  String subject = '',
  String query = '',
  bool manage = false,
}) {
  if (section == resources &&
      (item['category'] == 'mcq' || item['category'] == 'slidedeck')) {
    return false;
  }
  if (section == notices && !manage && item['isActive'] == false) return false;
  if (!manage &&
      (section == tests || section == importantQuestions) &&
      (item['status'] == 'pending' || item['published'] == false)) {
    return false;
  }
  if (category.isNotEmpty && item['category'] != category) return false;
  if (subject.isNotEmpty && item['subject'] != subject) return false;
  final needle = query.trim().toLowerCase();
  return needle.isEmpty ||
      [
        'title',
        'chapter',
        'year',
        'description',
        'subject',
        'message',
        'name',
        'email',
        'mobile',
        'requestId',
        'status',
      ].any(
        (key) => item[key]?.toString().toLowerCase().contains(needle) ?? false,
      );
}

Uri? webLink(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !['https', 'http'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

Uri? previewLink(String value) {
  final uri = webLink(value);
  if (uri == null) return null;
  final parts = uri.pathSegments;
  final host = uri.host;
  final index = parts.indexOf('d');
  final id = index >= 0 && parts.length > index + 1
      ? parts[index + 1]
      : uri.queryParameters['id'];
  if (id != null && RegExp(r'^[\w-]+$').hasMatch(id)) {
    final extra = uri.queryParameters['resourcekey'];
    if (host == 'drive.google.com') {
      return Uri.https(
        host,
        '/file/d/$id/preview',
        extra == null ? null : {'resourcekey': extra},
      );
    }
    if (host == 'docs.google.com' &&
        parts.isNotEmpty &&
        ['presentation', 'document', 'spreadsheets'].contains(parts.first)) {
      return Uri.https(host, '/${parts.first}/d/$id/preview');
    }
  }
  if ([
    'youtube.com',
    'm.youtube.com',
    'www.youtube.com',
    'youtu.be',
    'www.youtube-nocookie.com',
  ].contains(host)) {
    final video = youtubeVideoId(value);
    if (video != null) {
      return Uri.https('www.youtube-nocookie.com', '/embed/$video', {
        'rel': '0',
        'playsinline': '1',
      });
    }
  }
  return null;
}

String? youtubeVideoId(String value) {
  final uri = webLink(value);
  if (uri == null) return null;
  final host = uri.host;
  final parts = uri.pathSegments;
  if (![
    'youtube.com',
    'm.youtube.com',
    'www.youtube.com',
    'youtu.be',
    'www.youtube-nocookie.com',
  ].contains(host)) {
    return null;
  }
  final video = host == 'youtu.be' && parts.isNotEmpty
      ? parts.first
      : parts.length >= 2 && ['embed', 'shorts', 'live', 'v'].contains(parts.first)
      ? parts[1]
      : uri.queryParameters['v'];
  if (video != null && RegExp(r'^[\w-]{11}$').hasMatch(video)) {
    return video;
  }
  return null;
}

String? youtubeThumbnailUrl(String value) {
  final id = youtubeVideoId(value);
  return id == null ? null : 'https://i.ytimg.com/vi/$id/mqdefault.jpg';
}
