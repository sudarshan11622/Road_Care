
import 'package:cloud_firestore/cloud_firestore.dart';

enum ReportStatus {
  submitted,
  underReview,
  assigned,
  inProgress,
  resolved,
  closed,
  rejected;

  String get label {
    switch (this) {
      case ReportStatus.submitted:
        return 'Submitted';
      case ReportStatus.underReview:
        return 'Under review';
      case ReportStatus.assigned:
        return 'Assigned';
      case ReportStatus.inProgress:
        return 'In progress';
      case ReportStatus.resolved:
        return 'Resolved';
      case ReportStatus.closed:
        return 'Closed';
      case ReportStatus.rejected:
        return 'Rejected';
    }
  }

  String get notificationTitle {
    switch (this) {
      case ReportStatus.submitted:
        return 'Report submitted';
      case ReportStatus.underReview:
        return 'Report under review';
      case ReportStatus.assigned:
        return 'Report assigned';
      case ReportStatus.inProgress:
        return 'Work in progress';
      case ReportStatus.resolved:
        return 'Report resolved';
      case ReportStatus.closed:
        return 'Report closed';
      case ReportStatus.rejected:
        return 'Report rejected';
    }
  }

  String get notificationBody {
    switch (this) {
      case ReportStatus.submitted:
        return 'Your report has been submitted successfully.';
      case ReportStatus.underReview:
        return 'Your report is currently being reviewed by the RoadCare team.';
      case ReportStatus.assigned:
        return 'Your report has been assigned to the responsible team.';
      case ReportStatus.inProgress:
        return 'Work has started on the problem you reported.';
      case ReportStatus.resolved:
        return 'The problem you reported has been resolved.';
      case ReportStatus.closed:
        return 'Your report has been closed. Thank you for using RoadCare.';
      case ReportStatus.rejected:
        return 'Your report could not be accepted. Tap to view the reason.';
    }
  }
}

class Report {
  final String id;
  final String title;
  final String type;
  final String location;
  final String description;

  // Local file path or bundled asset path.
  final String? imagePath;

  // Firebase Storage download URL.
  final String? imageUrl;

  // Firebase UID of the authenticated citizen, if available.
  final String? citizenUid;

  final DateTime createdAt;
  final ReportStatus status;
  final String citizenName;
  final String citizenPhone;
  final String assignedTeam;
  final bool isTrackable;
  final String? rejectionReason;

  const Report({
    required this.id,
    required this.title,
    required this.type,
    required this.location,
    required this.description,
    this.imagePath,
    this.imageUrl,
    this.citizenUid,
    required this.createdAt,
    required this.status,
    required this.citizenName,
    this.citizenPhone = '',
    this.assignedTeam = 'Unassigned',
    this.isTrackable = false,
    this.rejectionReason,
  });

  String get trackabilityLabel =>
      isTrackable ? 'Trackable' : 'Non-trackable';

  // Supports both SharedPreferences JSON and Firestore documents.
  factory Report.fromJson(Map<String, dynamic> json) {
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

    return Report(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? '',
      location: json['location'] as String? ?? '',
      description: json['description'] as String? ?? '',
      imagePath: json['imagePath'] as String?,
      imageUrl: json['imageUrl'] as String?,
      citizenUid: json['citizenUid'] as String?,
      createdAt: parsedDate,
      status: ReportStatus.values.firstWhere(
        (status) => status.name == json['status'],
        orElse: () => ReportStatus.submitted,
      ),
      citizenName: json['citizenName'] as String? ?? 'Anonymous',
      citizenPhone: json['citizenPhone'] as String? ?? '',
      assignedTeam: json['assignedTeam'] as String? ?? 'Unassigned',
      isTrackable: json['isTrackable'] as bool? ?? false,
      rejectionReason: json['rejectionReason'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'location': location,
        'description': description,
        'imagePath': imagePath,
        'imageUrl': imageUrl,
        'citizenUid': citizenUid,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        'citizenName': citizenName,
        'citizenPhone': citizenPhone,
        'assignedTeam': assignedTeam,
        'isTrackable': isTrackable,
        'rejectionReason': rejectionReason,
      };

  // Firestore-specific serialization.
  Map<String, dynamic> toFirestore() => {
        'id': id,
        'title': title,
        'type': type,
        'location': location,
        'description': description,
        'imagePath': imagePath,
        'imageUrl': imageUrl,
        'citizenUid': citizenUid,
        'createdAt': Timestamp.fromDate(createdAt),
        'status': status.name,
        'citizenName': citizenName,
        'citizenPhone': citizenPhone,
        'assignedTeam': assignedTeam,
        'isTrackable': isTrackable,
        'rejectionReason': rejectionReason,
      };

  Report copyWith({
    ReportStatus? status,
    String? citizenName,
    String? citizenPhone,
    String? assignedTeam,
    bool? isTrackable,
    String? imageUrl,
    String? citizenUid,
    String? rejectionReason,
    bool clearRejectionReason = false,
  }) {
    return Report(
      id: id,
      title: title,
      type: type,
      location: location,
      description: description,
      imagePath: imagePath,
      imageUrl: imageUrl ?? this.imageUrl,
      citizenUid: citizenUid ?? this.citizenUid,
      createdAt: createdAt,
      status: status ?? this.status,
      citizenName: citizenName ?? this.citizenName,
      citizenPhone: citizenPhone ?? this.citizenPhone,
      assignedTeam: assignedTeam ?? this.assignedTeam,
      isTrackable: isTrackable ?? this.isTrackable,
      rejectionReason: clearRejectionReason
          ? null
          : rejectionReason ?? this.rejectionReason,
    );
  }
}
