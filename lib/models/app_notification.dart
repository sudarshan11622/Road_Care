
import 'package:cloud_firestore/cloud_firestore.dart';

class AppNotification {
  final String reportId;

  // Kept for compatibility with existing local notifications.
  final String phone;

  // Firebase UID of the notification recipient.
  final String? citizenUid;

  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  const AppNotification({
    required this.reportId,
    required this.phone,
    this.citizenUid,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isRead = false,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'];

    final DateTime parsedDate;

    if (rawDate is Timestamp) {
      parsedDate = rawDate.toDate();
    } else if (rawDate is DateTime) {
      parsedDate = rawDate;
    } else if (rawDate is String) {
      parsedDate = DateTime.parse(rawDate);
    } else {
      parsedDate = DateTime.now();
    }

    return AppNotification(
      reportId: json['reportId'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      citizenUid: json['citizenUid'] as String?,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      createdAt: parsedDate,
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  // SharedPreferences JSON serialization.
  Map<String, dynamic> toJson() => {
        'reportId': reportId,
        'phone': phone,
        'citizenUid': citizenUid,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
      };

  // Firestore serialization.
  Map<String, dynamic> toFirestore() => {
        'reportId': reportId,
        'phone': phone,
        'citizenUid': citizenUid,
        'title': title,
        'body': body,
        'createdAt': Timestamp.fromDate(createdAt),
        'isRead': isRead,
      };

  AppNotification copyWith({
    bool? isRead,
  }) {
    return AppNotification(
      reportId: reportId,
      phone: phone,
      citizenUid: citizenUid,
      title: title,
      body: body,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }
}