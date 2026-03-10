class NotificationItem {
  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    String parseId(dynamic value) {
      if (value == null) return '';
      return value.toString();
    }

    String parseText(dynamic value) {
      if (value == null) return '';
      return value.toString();
    }

    DateTime parseDate(dynamic value) {
      if (value is DateTime) return value;
      if (value is String && value.isNotEmpty) {
        return DateTime.tryParse(value) ?? DateTime.now();
      }
      if (value is int) {
        final millis = value > 1000000000000 ? value : value * 1000;
        return DateTime.fromMillisecondsSinceEpoch(millis);
      }
      return DateTime.now();
    }

    bool parseBool(dynamic value) {
      if (value is bool) return value;
      if (value is int) return value == 1;
      if (value is String) {
        final lower = value.toLowerCase();
        return lower == 'true' || lower == '1' || lower == 'yes';
      }
      return false;
    }

    return NotificationItem(
      id: parseId(json['id'] ?? json['notification_id'] ?? json['uuid']),
      title: parseText(json['title'] ?? json['subject'] ?? json['heading']),
      body: parseText(json['body'] ?? json['message'] ?? json['content']),
      createdAt: parseDate(
        json['created_at'] ??
            json['createdAt'] ??
            json['date'] ??
            json['sent_at'],
      ),
      isRead: parseBool(json['is_read'] ?? json['isRead'] ?? json['read']),
    );
  }
}
