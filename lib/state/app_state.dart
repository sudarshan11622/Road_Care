import 'package:image_picker/image_picker.dart';

import '../services/image_upload_service.dart';
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_notification.dart';
import '../models/report.dart';

class AppState extends ChangeNotifier {
  SharedPreferences? _prefs;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
      _reportsSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
      _notificationsSubscription;

  bool citizenLoggedIn = false;
  bool adminLoggedIn = false;
  bool isDarkMode = false;
  bool citizenNotificationsEnabled = true;

  bool cloudReady = false;
  String? cloudError;

  String organizationName = 'RoadCare Municipal Services';
  String serviceArea = 'Central District';

  String citizenName = 'RoadCare Citizen';
  String citizenEmail = '';
  String citizenAddress = '';
  String? citizenProfileImage;

  String phone = '';

  int citizenTab = 0;
  int adminTab = 0;

  // --------------------------------------------------
  // DEMO REPORTS
  // --------------------------------------------------

  final List<Report> _demoReports = [
    Report(
      id: 'RC-1048',
      title: 'Pothole near Main Road',
      type: 'Pothole',
      location: 'Station Road, Ward 4',
      description: 'Large pothole causing difficulty for two-wheelers.',
      imagePath: 'assets/images/demo_road.jpg',
      createdAt: DateTime(2026, 10, 2),
      status: ReportStatus.inProgress,
      citizenName: 'Sudarshan Roy',
      citizenPhone: '9876543210',
      isTrackable: true,
    ),
    Report(
      id: 'RC-1042',
      title: 'Broken street light',
      type: 'Street light',
      location: 'Market Chowk, Ward 2',
      description: 'Street light has not worked for several nights.',
      createdAt: DateTime(2026, 9, 28),
      status: ReportStatus.underReview,
      citizenName: 'Anonymous resident',
      isTrackable: false,
    ),
    Report(
      id: 'RC-1037',
      title: 'Open drain',
      type: 'Drainage',
      location: 'School Road, Ward 1',
      description: 'Drain cover is missing near the school entrance.',
      createdAt: DateTime(2026, 9, 22),
      status: ReportStatus.resolved,
      citizenName: 'Sudarshan Roy',
      citizenPhone: '9876543210',
      isTrackable: true,
    ),
  ];

  final List<Report> reports = [];
  final List<AppNotification> notifications = [];

  // --------------------------------------------------
  // PHONE NUMBER NORMALIZATION
  // --------------------------------------------------

  String _normalizePhone(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');

    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }

    return digits;
  }

  // --------------------------------------------------
  // CURRENT FIREBASE USER
  // --------------------------------------------------

  User? get currentUser => _auth.currentUser;

  String? get currentUid => _auth.currentUser?.uid;

  bool get isAnonymousUser =>
      _auth.currentUser?.isAnonymous ?? false;

  // --------------------------------------------------
  // HOME ROUTE
  // --------------------------------------------------

  String get homeRoute {
    if (citizenLoggedIn) return '/citizen';
    if (adminLoggedIn) return '/admin';
    return '/';
  }

  // --------------------------------------------------
  // CITIZEN REPORTS
  // --------------------------------------------------

  List<Report> get citizenReports {
    final uid = currentUid;
    final normalizedPhone = _normalizePhone(phone);

    if (uid == null && normalizedPhone.isEmpty) {
      return const [];
    }

    final matches = reports.where((report) {
      final uidMatches =
          uid != null && report.citizenUid == uid;

      final phoneMatches =
          normalizedPhone.isNotEmpty &&
          _normalizePhone(report.citizenPhone) == normalizedPhone;

      return uidMatches || phoneMatches;
    }).toList();

    matches.sort(
      (a, b) => b.createdAt.compareTo(a.createdAt),
    );

    return matches;
  }

  int get citizenReportsCount => citizenReports.length;

  int get citizenResolvedReports => citizenReports
      .where((r) => r.status == ReportStatus.resolved)
      .length;

  int get citizenProgressingReports => citizenReports
      .where(
        (r) =>
            r.status == ReportStatus.inProgress ||
            r.status == ReportStatus.underReview,
      )
      .length;

  int get citizenAssignedReports => citizenReports
      .where((r) => r.assignedTeam != 'Unassigned')
      .length;

  int get citizenUnassignedReports => citizenReports
      .where((r) => r.assignedTeam == 'Unassigned')
      .length;

  // --------------------------------------------------
  // CITIZEN NOTIFICATIONS
  // --------------------------------------------------

  List<AppNotification> get citizenNotifications {
    final uid = currentUid;
    final normalizedPhone = _normalizePhone(phone);

    final result = notifications.where((notification) {
      final uidMatches =
          uid != null && notification.citizenUid == uid;

      final phoneMatches =
          normalizedPhone.isNotEmpty &&
          _normalizePhone(notification.phone) == normalizedPhone;

      return uidMatches || phoneMatches;
    }).toList();

    result.sort(
      (a, b) => b.createdAt.compareTo(a.createdAt),
    );

    return result;
  }

  int get citizenUnreadNotificationCount =>
      citizenNotifications.where((n) => !n.isRead).length;

  Future<void> markCitizenNotificationsRead() async {
    final uid = currentUid;

    if (uid != null) {
      try {
        final snapshot = await _firestore
            .collection('notifications')
            .where('citizenUid', isEqualTo: uid)
            .get();

        final batch = _firestore.batch();

        for (final document in snapshot.docs) {
          if (document.data()['isRead'] != true) {
            batch.update(document.reference, {'isRead': true});
          }
        }

        if (snapshot.docs.isNotEmpty) {
          await batch.commit();
        }
      } catch (e) {
        debugPrint('Notification update error: $e');
      }
    }

    for (var i = 0; i < notifications.length; i++) {
      final notification = notifications[i];

      if (uid != null && notification.citizenUid == uid) {
        notifications[i] = notification.copyWith(isRead: true);
      }
    }

    await _saveNotifications();
    notifyListeners();
  }

  // --------------------------------------------------
  // LOAD APP
  // --------------------------------------------------

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();

    isDarkMode = _prefs?.getBool('isDarkMode') ?? false;

    organizationName =
        _prefs?.getString('organizationName') ??
        'RoadCare Municipal Services';

    serviceArea =
        _prefs?.getString('serviceArea') ??
        'Central District';

    await _loadLocalReports();
    await _loadLocalNotifications();

    adminLoggedIn = false;
    citizenLoggedIn = false;
    phone = '';

    try {
      User? user = _auth.currentUser;

      if (user == null) {
        final result = await _auth.signInAnonymously();
        user = result.user;
      }

      if (user != null && user.isAnonymous) {
        citizenLoggedIn = false;
        adminLoggedIn = false;
      } else if (user != null && user.phoneNumber != null) {
        phone = _normalizePhone(user.phoneNumber!);
        citizenLoggedIn = phone.isNotEmpty;
      } else if (user != null) {
        final adminDocument = await _firestore
            .collection('admins')
            .doc(user.uid)
            .get();

        final data = adminDocument.data();

        adminLoggedIn = adminDocument.exists &&
            data?['role'] == 'admin' &&
            data?['active'] == true;

        if (!adminLoggedIn) {
          await _auth.signOut();
          final result = await _auth.signInAnonymously();
          user = result.user;
        }
      }
    } catch (e) {
      cloudError = e.toString();
      debugPrint('Firebase initialization error: $e');
    }

    if (adminLoggedIn) {
      phone = '';
    }

    if (citizenLoggedIn) {
      await _prefs?.setString('phone', phone);
      await _prefs?.setBool('citizenLoggedIn', true);
    } else {
      await _prefs?.setBool('citizenLoggedIn', false);
      await _prefs?.remove('phone');
    }

    await _prefs?.remove('adminLoggedIn');

    await _loadCitizenPreferences();

    await _startCloudListeners();

    notifyListeners();
  }

  Future<void> _loadLocalReports() async {
    reports
      ..clear()
      ..addAll(_demoReports);

    final stored = _prefs?.getString('reports');

    if (stored == null) return;

    try {
      final decoded = jsonDecode(stored) as List<dynamic>;

      final localReports = decoded.map((item) {
        return Report.fromJson(item as Map<String, dynamic>);
      });

      for (final report in localReports) {
        final index = reports.indexWhere((r) => r.id == report.id);

        if (index == -1) {
          reports.add(report);
        } else if (!_isDemoReport(report.id)) {
          reports[index] = report;
        }
      }
    } catch (e) {
      debugPrint('Local report loading error: $e');
      await _prefs?.remove('reports');
    }
  }

  Future<void> _loadLocalNotifications() async {
    notifications.clear();

    final stored = _prefs?.getString('notifications');

    if (stored == null) return;

    try {
      final decoded = jsonDecode(stored) as List<dynamic>;

      notifications.addAll(
        decoded.map(
          (item) => AppNotification.fromJson(
            item as Map<String, dynamic>,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Local notification loading error: $e');
      await _prefs?.remove('notifications');
    }
  }

  Future<void> _loadCitizenPreferences() async {
    citizenNotificationsEnabled =
        _prefs?.getBool('citizenNotificationsEnabled_$phone') ?? true;

    citizenName =
        _prefs?.getString('citizenName_$phone') ?? 'RoadCare Citizen';

    citizenEmail =
        _prefs?.getString('citizenEmail_$phone') ?? '';

    citizenAddress =
        _prefs?.getString('citizenAddress_$phone') ?? '';

    citizenProfileImage =
        _prefs?.getString('citizenProfileImage_$phone');
  }

  bool _isDemoReport(String id) {
    return _demoReports.any((report) => report.id == id);
  }

  // --------------------------------------------------
  // FIRESTORE LISTENERS
  // --------------------------------------------------

  Future<void> _startCloudListeners() async {
    await _reportsSubscription?.cancel();
    await _notificationsSubscription?.cancel();

    _reportsSubscription = null;
    _notificationsSubscription = null;

    final user = _auth.currentUser;

    if (user == null) {
      cloudReady = false;
      return;
    }

    cloudReady = false;
    cloudError = null;

    if (adminLoggedIn) {
      _reportsSubscription = _firestore
          .collection('reports')
          .orderBy('createdAt', descending: true)
          .snapshots()
          .listen(
        _handleCloudReports,
        onError: (error) {
          cloudError = error.toString();
          cloudReady = false;
          debugPrint('Admin reports error: $error');
          notifyListeners();
        },
      );
    } else {
      _reportsSubscription = _firestore
          .collection('reports')
          .where('citizenUid', isEqualTo: user.uid)
          .snapshots()
          .listen(
        _handleCloudReports,
        onError: (error) {
          cloudError = error.toString();
          cloudReady = false;
          debugPrint('Citizen reports error: $error');
          notifyListeners();
        },
      );

      _notificationsSubscription = _firestore
          .collection('notifications')
          .where('citizenUid', isEqualTo: user.uid)
          .snapshots()
          .listen(
        _handleCloudNotifications,
        onError: (error) {
          cloudError = error.toString();
          debugPrint('Notifications error: $error');
          notifyListeners();
        },
      );
    }
  }

  void _handleCloudReports(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    try {
      final cloudReports = snapshot.docs.map((document) {
        return Report.fromJson({
          ...document.data(),
          'id': document.id,
        });
      }).toList();

      reports.removeWhere(
        (report) => !_isDemoReport(report.id),
      );

      reports.addAll(cloudReports);

      reports.sort(
        (a, b) => b.createdAt.compareTo(a.createdAt),
      );

      cloudReady = true;
      cloudError = null;

      _saveReports();
      notifyListeners();
    } catch (e) {
      cloudError = e.toString();
      debugPrint('Cloud report processing error: $e');
      notifyListeners();
    }
  }

  void _handleCloudNotifications(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    try {
      final cloudNotifications = snapshot.docs.map((document) {
        return AppNotification.fromJson(document.data());
      }).toList();

      final uid = currentUid;

      notifications.removeWhere(
        (notification) =>
            uid != null && notification.citizenUid == uid,
      );

      notifications.addAll(cloudNotifications);

      _saveNotifications();
      notifyListeners();
    } catch (e) {
      debugPrint('Cloud notification processing error: $e');
    }
  }

  // --------------------------------------------------
  // THEME
  // --------------------------------------------------

  Future<void> setDarkMode(bool value) async {
    isDarkMode = value;
    await _prefs?.setBool('isDarkMode', value);
    notifyListeners();
  }

  // --------------------------------------------------
  // CITIZEN SETTINGS
  // --------------------------------------------------

  Future<void> setCitizenNotificationsEnabled(bool value) async {
    citizenNotificationsEnabled = value;

    if (phone.isNotEmpty) {
      await _prefs?.setBool(
        'citizenNotificationsEnabled_$phone',
        value,
      );
    }

    notifyListeners();
  }

  // --------------------------------------------------
  // ADMIN SETTINGS
  // --------------------------------------------------

  Future<void> saveAdminSettings({
    required String organizationName,
    required String serviceArea,
  }) async {
    this.organizationName = organizationName.trim();
    this.serviceArea = serviceArea.trim();

    await _prefs?.setString(
      'organizationName',
      this.organizationName,
    );

    await _prefs?.setString(
      'serviceArea',
      this.serviceArea,
    );

    notifyListeners();
  }

  // --------------------------------------------------
  // LOCAL SAVE
  // --------------------------------------------------

  Future<void> _saveReports() async {
    final encoded = jsonEncode(
      reports.map((report) => report.toJson()).toList(),
    );

    await _prefs?.setString('reports', encoded);
  }

  Future<void> _saveNotifications() async {
    final encoded = jsonEncode(
      notifications.map((n) => n.toJson()).toList(),
    );

    await _prefs?.setString('notifications', encoded);
  }

  // --------------------------------------------------
  // CITIZEN LOGIN
  // --------------------------------------------------

  Future<void> loginCitizen(String value) async {
    _prefs ??= await SharedPreferences.getInstance();

    final user = _auth.currentUser;

    if (user == null || user.phoneNumber == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'Please verify your mobile number first.',
      );
    }

    final verifiedPhone = _normalizePhone(user.phoneNumber!);
    final requestedPhone = _normalizePhone(value);

    if (verifiedPhone.isEmpty || verifiedPhone != requestedPhone) {
      throw FirebaseAuthException(
        code: 'phone-number-mismatch',
        message: 'The verified phone number does not match.',
      );
    }

    phone = verifiedPhone;
    citizenLoggedIn = true;
    adminLoggedIn = false;

    await _loadCitizenPreferences();

    await _prefs?.setBool('citizenLoggedIn', true);
    await _prefs?.setString('phone', phone);

    await _startCloudListeners();

    notifyListeners();
  }

  // --------------------------------------------------
  // CITIZEN PROFILE
  // --------------------------------------------------

  Future<void> updateCitizenProfile({
    required String name,
    required String email,
    required String address,
    String? profileImage,
    bool removeProfileImage = false,
  }) async {
    final normalizedName = name.trim();

    if (normalizedName.isEmpty) return;

    citizenName = normalizedName;
    citizenEmail = email.trim();
    citizenAddress = address.trim();

    if (removeProfileImage) {
      citizenProfileImage = null;
    } else if (profileImage != null) {
      citizenProfileImage = profileImage;
    }

    if (phone.isNotEmpty) {
      await _prefs?.setString('citizenName_$phone', citizenName);
      await _prefs?.setString('citizenEmail_$phone', citizenEmail);
      await _prefs?.setString('citizenAddress_$phone', citizenAddress);

      if (citizenProfileImage == null) {
        await _prefs?.remove('citizenProfileImage_$phone');
      } else {
        await _prefs?.setString(
          'citizenProfileImage_$phone',
          citizenProfileImage!,
        );
      }

      for (var i = 0; i < reports.length; i++) {
        if (_normalizePhone(reports[i].citizenPhone) == phone) {
          reports[i] = reports[i].copyWith(
            citizenName: citizenName,
          );
        }
      }

      await _saveReports();
    }

    notifyListeners();
  }

  // --------------------------------------------------
  // CITIZEN LOGOUT
  // --------------------------------------------------

  Future<void> logoutCitizen() async {
    await _reportsSubscription?.cancel();
    await _notificationsSubscription?.cancel();

    _reportsSubscription = null;
    _notificationsSubscription = null;

    await _auth.signOut();

    citizenLoggedIn = false;
    adminLoggedIn = false;
    phone = '';

    citizenName = 'RoadCare Citizen';
    citizenEmail = '';
    citizenAddress = '';
    citizenProfileImage = null;

    await _prefs?.setBool('citizenLoggedIn', false);
    await _prefs?.remove('phone');

    notifyListeners();
  }

  // --------------------------------------------------
  // ADMIN LOGIN
  // --------------------------------------------------

  Future<void> loginAdmin({
    required String email,
    required String password,
  }) async {
    _prefs ??= await SharedPreferences.getInstance();

    await _reportsSubscription?.cancel();
    await _notificationsSubscription?.cancel();

    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      await _auth.signOut();

      throw FirebaseAuthException(
        code: 'authentication-failed',
        message: 'Admin authentication failed.',
      );
    }

    try {
      final document = await _firestore
          .collection('admins')
          .doc(user.uid)
          .get();

      final data = document.data();

      final authorized = document.exists &&
          data?['role'] == 'admin' &&
          data?['active'] == true;

      if (!authorized) {
        throw FirebaseAuthException(
          code: 'admin-access-denied',
          message: 'This account does not have admin access.',
        );
      }

      adminLoggedIn = true;
      citizenLoggedIn = false;
      phone = '';

      await _prefs?.remove('adminLoggedIn');
      await _prefs?.remove('phone');
      await _prefs?.setBool('citizenLoggedIn', false);

      await _startCloudListeners();

      notifyListeners();
    } catch (e) {
      await _auth.signOut();

      adminLoggedIn = false;
      citizenLoggedIn = false;

      rethrow;
    }
  }

  // --------------------------------------------------
  // ADMIN LOGOUT
  // --------------------------------------------------

  Future<void> logoutAdmin() async {
    await _reportsSubscription?.cancel();
    await _notificationsSubscription?.cancel();

    _reportsSubscription = null;
    _notificationsSubscription = null;

    await _auth.signOut();

    adminLoggedIn = false;
    citizenLoggedIn = false;

    await _prefs?.remove('adminLoggedIn');
    await _prefs?.setBool('citizenLoggedIn', false);

    notifyListeners();
  }

  // --------------------------------------------------
  // NAVIGATION
  // --------------------------------------------------

  void setCitizenTab(int index) {
    citizenTab = index;
    notifyListeners();
  }

  void setAdminTab(int index) {
    adminTab = index;
    notifyListeners();
  }

  // --------------------------------------------------
  // ENSURE FIREBASE USER
  // --------------------------------------------------

  Future<User> _ensureFirebaseUser() async {
    var user = _auth.currentUser;

    if (user == null) {
      final result = await _auth.signInAnonymously();
      user = result.user;
    }

    if (user == null) {
      throw FirebaseAuthException(
        code: 'anonymous-auth-failed',
        message: 'Could not create a Firebase session.',
      );
    }

    return user;
  }

  // --------------------------------------------------
  // ADD REPORT
  // --------------------------------------------------

  Future<String> addReport({
    required String title,
    required String type,
    required String location,
    required String description,
    XFile? imageFile,
    String? imagePath,
    String? phoneNumber,
  }) async {
    if (location.trim().isEmpty) {
      throw ArgumentError.value(
        location,
        'location',
        'A precise location is required.',
      );
    }

    final user = await _ensureFirebaseUser();

    if (!citizenLoggedIn && !adminLoggedIn) {
      await _startCloudListeners();
    }

    final verifiedPhone = user.phoneNumber == null
        ? ''
        : _normalizePhone(user.phoneNumber!);

    final enteredPhone = _normalizePhone(phoneNumber ?? '');

    if (enteredPhone.isNotEmpty &&
        verifiedPhone.isNotEmpty &&
        enteredPhone != verifiedPhone) {
      throw FirebaseAuthException(
        code: 'phone-number-mismatch',
        message: 'The entered number does not match the verified number.',
      );
    }

    // Upload the selected image to Cloudinary.
    String? imageUrl;

    if (imageFile != null) {
      imageUrl = await ImageUploadService.uploadReportImage(imageFile);
    }

    final reportId =
        'RC-${DateTime.now().microsecondsSinceEpoch}';

    final reportDocument =
        _firestore.collection('reports').doc(reportId);

    final report = Report(
      id: reportId,
      title: title.trim(),
      type: type.trim(),
      location: location.trim(),
      description: description.trim(),

      // Cloudinary URL is used across devices.
      imagePath: imageFile == null ? imagePath : null,
      imageUrl: imageUrl,

      citizenUid: user.uid,
      createdAt: DateTime.now(),
      status: ReportStatus.submitted,
      citizenName: citizenLoggedIn
          ? citizenName
          : 'Anonymous citizen',
      citizenPhone: verifiedPhone,
      isTrackable: verifiedPhone.isNotEmpty,
    );

    final data = report.toFirestore();

    data['id'] = reportId;
    data['citizenUid'] = user.uid;

    // Never store a device-specific path in Firestore.
    data['imagePath'] = null;
    data['imageUrl'] = imageUrl;

    await reportDocument.set(data);

    reports.insert(0, report);

    await _saveReports();

    notifyListeners();

    return reportId;
  }

  // --------------------------------------------------
  // UPDATE REPORT STATUS
  // --------------------------------------------------

  Future<void> updateReportStatus(
    String id,
    ReportStatus status, {
    String? rejectionReason,
  }) async {
    if (!adminLoggedIn) {
      throw FirebaseAuthException(
        code: 'admin-required',
        message: 'Only an authenticated admin can update reports.',
      );
    }

    final index = reports.indexWhere((r) => r.id == id);

    if (index == -1) {
      throw Exception('Report not found.');
    }

    final previous = reports[index];

    if (previous.status == status) return;

    if (status == ReportStatus.rejected &&
        (rejectionReason == null ||
            rejectionReason.trim().isEmpty)) {
      throw ArgumentError.value(
        rejectionReason,
        'rejectionReason',
        'A rejection reason is required.',
      );
    }

    final updatedReport = previous.copyWith(
      status: status,
      rejectionReason: status == ReportStatus.rejected
          ? rejectionReason!.trim()
          : null,
      clearRejectionReason: status != ReportStatus.rejected,
    );

    final updateData = <String, dynamic>{
      'status': status.name,
      'updatedAt': FieldValue.serverTimestamp(),
      'rejectionReason': status == ReportStatus.rejected
          ? rejectionReason!.trim()
          : null,
    };

    await _firestore
        .collection('reports')
        .doc(id)
        .update(updateData);

    reports[index] = updatedReport;

    await _saveReports();

    if (status == ReportStatus.resolved ||
        status == ReportStatus.rejected) {
      await _createCloudReportNotification(updatedReport, status);
    }

    notifyListeners();
  }

  // --------------------------------------------------
  // ASSIGN REPORT
  // --------------------------------------------------

  Future<void> assignReport(
    String id,
    String team,
  ) async {
    if (!adminLoggedIn) {
      throw FirebaseAuthException(
        code: 'admin-required',
        message: 'Only an authenticated admin can assign reports.',
      );
    }

    final index = reports.indexWhere((r) => r.id == id);

    if (index == -1) {
      throw Exception('Report not found.');
    }

    final previous = reports[index];

    if (previous.assignedTeam == team) return;

    final newStatus = team != 'Unassigned' &&
            (previous.status == ReportStatus.submitted ||
                previous.status == ReportStatus.underReview)
        ? ReportStatus.assigned
        : previous.status;

    await _firestore.collection('reports').doc(id).update({
      'assignedTeam': team,
      'status': newStatus.name,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    reports[index] = previous.copyWith(
      assignedTeam: team,
      status: newStatus,
    );

    await _saveReports();

    notifyListeners();
  }

  // --------------------------------------------------
  // CREATE NOTIFICATION
  // --------------------------------------------------

  Future<void> _createCloudReportNotification(
    Report report,
    ReportStatus status,
  ) async {
    final recipientUid = report.citizenUid;

    if (recipientUid == null || recipientUid.isEmpty) {
      return;
    }

    final notification = AppNotification(
      reportId: report.id,
      phone: report.citizenPhone,
      citizenUid: recipientUid,
      title: status.notificationTitle,
      body: status == ReportStatus.rejected &&
              report.rejectionReason != null
          ? '${status.notificationBody} Reason: ${report.rejectionReason}'
          : status.notificationBody,
      createdAt: DateTime.now(),
    );

    await _firestore.collection('notifications').add(
      notification.toFirestore(),
    );

    notifications.add(notification);

    await _saveNotifications();
  }

  // --------------------------------------------------
  // DISPOSE
  // --------------------------------------------------

  @override
  void dispose() {
    _reportsSubscription?.cancel();
    _notificationsSubscription?.cancel();
    super.dispose();
  }
}
