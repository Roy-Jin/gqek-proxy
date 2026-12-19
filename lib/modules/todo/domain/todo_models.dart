import '../../../core/utils/json_read.dart';

/// Filter values match the record field enum: 0 = todo, 2 = done.
enum TodoTab {
  todo(0, '待审核'),
  done(2, '已处理');

  const TodoTab(this.value, this.label);

  final int value;
  final String label;
}

/// Audit status values used by /audit/auditInfo/audit.
class TodoAuditStatus {
  TodoAuditStatus._();

  static const int approve = 1;
  static const int reject = 2;
}

/// Outcome shown after an approve/reject request.
class TodoAuditFeedback {
  const TodoAuditFeedback({
    required this.success,
    required this.title,
    required this.description,
  });

  final bool success;
  final String title;
  final String description;
}

class TodoItem {
  const TodoItem({
    this.id = '',
    this.schoolId = 0,
    this.fromUserId = '',
    this.fromUserName = '',
    this.businessId = '',
    this.messageType = 0,
    this.messageBusinessType = 0,
    this.messageTitle = '',
    this.messageContent = '',
    this.userId = '',
    this.messageStatus = 0,
    this.link = '',
    this.createTime = '',
    this.raw = const <String, dynamic>{},
  });

  final String id;
  final int schoolId;
  final String fromUserId;
  final String fromUserName;
  final String businessId;
  final int messageType;
  final int messageBusinessType;
  final String messageTitle;
  final String messageContent;
  final String userId;
  final int messageStatus;
  final String link;
  final String createTime;
  final Map<String, dynamic> raw;

  /// Single-person activity signup rows can open the matching activity detail.
  bool get isActivitySignup => messageTitle.trim() == '活动单人报名';

  /// Activity id carried by [link]; empty when the message points elsewhere.
  String get linkedActivityId {
    final Uri? uri = Uri.tryParse(link);
    final Map<String, String> query = uri?.queryParameters ?? const {};
    for (final String key in const <String>['activityId', 'businessId', 'id']) {
      final String value = (query[key] ?? '').trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  factory TodoItem.fromJson(Map<String, dynamic> json) {
    return TodoItem(
      id: jsonText(json['id']),
      schoolId: jsonInt(json['schoolId']),
      fromUserId: jsonText(json['fromUserId']),
      fromUserName: jsonText(json['fromUserName']),
      businessId: jsonText(json['businessId']),
      messageType: jsonInt(json['messageType']),
      messageBusinessType: jsonInt(json['messageBusinessType']),
      messageTitle: jsonText(json['messageTitle']),
      messageContent: jsonText(json['messageContent']),
      userId: jsonText(json['userId']),
      messageStatus: jsonInt(json['messageStatus']),
      link: jsonText(json['link']),
      createTime: jsonText(json['createTime']),
      raw: json,
    );
  }

  /// The server only searches titles, so the local fallback scans every shown field.
  bool matchesKeyword(String needle) {
    final String query = needle.toLowerCase();
    return <String>[
      fromUserName,
      messageTitle,
      messageContent,
    ].any((String value) => value.toLowerCase().contains(query));
  }
}
