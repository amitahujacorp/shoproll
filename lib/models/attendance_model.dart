import 'package:cloud_firestore/cloud_firestore.dart';

class AttendanceModel {
  final String recordId; // Format: {uid}_{YYYY-MM-DD}
  final String uid;
  final String storeId;
  final String employeeName;
  final String date; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final String shiftId;
  final DateTime? punchInTime;
  final DateTime? punchOutTime;
  final int breakMinutes;
  final DateTime? activeBreakStartTime;
  final double? punchInLat;
  final double? punchInLng;
  final double? punchInDistanceMeters;
  final double? punchOutLat;
  final double? punchOutLng;
  final double? punchOutDistanceMeters;
  final int lateMinutes;
  final int earlyLeaveMinutes;
  final int overtimeMinutes;
  final int pendingOvertimeMinutes;
  final String otApprovalStatus; // 'none' | 'pending' | 'approved' | 'rejected'
  final double workedHours;
  final String status; // 'present' | 'half_day' | 'absent' | 'paid_off' | 'leave'
  final bool isManualOverride;
  final String remarks;

  const AttendanceModel({
    required this.recordId,
    required this.uid,
    required this.storeId,
    required this.employeeName,
    required this.date,
    required this.monthKey,
    this.shiftId = 'default',
    this.punchInTime,
    this.punchOutTime,
    this.breakMinutes = 0,
    this.activeBreakStartTime,
    this.punchInLat,
    this.punchInLng,
    this.punchInDistanceMeters,
    this.punchOutLat,
    this.punchOutLng,
    this.punchOutDistanceMeters,
    this.lateMinutes = 0,
    this.earlyLeaveMinutes = 0,
    this.overtimeMinutes = 0,
    this.pendingOvertimeMinutes = 0,
    this.otApprovalStatus = 'none',
    this.workedHours = 0.0,
    this.status = 'present',
    this.isManualOverride = false,
    this.remarks = '',
  });

  bool get isClockedIn => punchInTime != null && punchOutTime == null;
  bool get isCompleted => punchInTime != null && punchOutTime != null;
  bool get isOnBreak => isClockedIn && activeBreakStartTime != null;
  int get totalShortfallMinutes => lateMinutes + earlyLeaveMinutes;
  bool get hasPendingOvertime =>
      otApprovalStatus == 'pending' && pendingOvertimeMinutes > 0;

  factory AttendanceModel.fromMap(String id, Map<String, dynamic> map) {
    return AttendanceModel(
      recordId: id,
      uid: (map['uid'] ?? '').toString(),
      storeId: (map['storeId'] ?? '').toString(),
      employeeName: (map['employeeName'] ?? '').toString(),
      date: (map['date'] ?? '').toString(),
      monthKey: (map['monthKey'] ?? '').toString(),
      shiftId: (map['shiftId'] ?? 'default').toString(),
      punchInTime: _toDateTime(map['punchInTime']),
      punchOutTime: _toDateTime(map['punchOutTime']),
      breakMinutes: _toInt(map['breakMinutes'], 0),
      activeBreakStartTime: _toDateTime(map['activeBreakStartTime']),
      punchInLat: _toDoubleOrNull(map['punchInLat']),
      punchInLng: _toDoubleOrNull(map['punchInLng']),
      punchInDistanceMeters: _toDoubleOrNull(map['punchInDistanceMeters']),
      punchOutLat: _toDoubleOrNull(map['punchOutLat']),
      punchOutLng: _toDoubleOrNull(map['punchOutLng']),
      punchOutDistanceMeters: _toDoubleOrNull(map['punchOutDistanceMeters']),
      lateMinutes: _toInt(map['lateMinutes'], 0),
      earlyLeaveMinutes: _toInt(map['earlyLeaveMinutes'], 0),
      overtimeMinutes: _toInt(map['overtimeMinutes'], 0),
      pendingOvertimeMinutes: _toInt(map['pendingOvertimeMinutes'], 0),
      otApprovalStatus: (map['otApprovalStatus'] ?? 'none').toString(),
      workedHours: _toDouble(map['workedHours'], 0.0),
      status: (map['status'] ?? 'present').toString(),
      isManualOverride: map['isManualOverride'] == true,
      remarks: (map['remarks'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'recordId': recordId,
        'uid': uid,
        'storeId': storeId,
        'employeeName': employeeName,
        'date': date,
        'monthKey': monthKey,
        'shiftId': shiftId,
        'punchInTime':
            punchInTime != null ? Timestamp.fromDate(punchInTime!) : null,
        'punchOutTime':
            punchOutTime != null ? Timestamp.fromDate(punchOutTime!) : null,
        'breakMinutes': breakMinutes,
        'activeBreakStartTime': activeBreakStartTime != null
            ? Timestamp.fromDate(activeBreakStartTime!)
            : null,
        'punchInLat': punchInLat,
        'punchInLng': punchInLng,
        'punchInDistanceMeters': punchInDistanceMeters,
        'punchOutLat': punchOutLat,
        'punchOutLng': punchOutLng,
        'punchOutDistanceMeters': punchOutDistanceMeters,
        'lateMinutes': lateMinutes,
        'earlyLeaveMinutes': earlyLeaveMinutes,
        'overtimeMinutes': overtimeMinutes,
        'pendingOvertimeMinutes': pendingOvertimeMinutes,
        'otApprovalStatus': otApprovalStatus,
        'workedHours': workedHours,
        'status': status,
        'isManualOverride': isManualOverride,
        'remarks': remarks,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  static DateTime? _toDateTime(dynamic val) {
    if (val is Timestamp) return val.toDate();
    if (val is String) return DateTime.tryParse(val);
    return null;
  }

  static int _toInt(dynamic val, int fallback) {
    if (val is num) return val.toInt();
    return int.tryParse(val?.toString() ?? '') ?? fallback;
  }

  static double _toDouble(dynamic val, double fallback) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? fallback;
  }

  static double? _toDoubleOrNull(dynamic val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString());
  }
}

class ShopDayOverrideModel {
  final String date; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final String type; // 'normal' | 'custom_hours' | 'holiday'
  final bool hasLateOpen;
  final int? actualOpenHour;
  final int? actualOpenMinute;
  final bool hasCustomClose;
  final int? actualCloseHour;
  final int? actualCloseMinute;
  final String reason;

  const ShopDayOverrideModel({
    required this.date,
    required this.monthKey,
    this.type = 'normal',
    this.hasLateOpen = false,
    this.actualOpenHour,
    this.actualOpenMinute,
    this.hasCustomClose = false,
    this.actualCloseHour,
    this.actualCloseMinute,
    this.reason = '',
  });

  factory ShopDayOverrideModel.fromMap(String dateId, Map<String, dynamic> map) {
    final legacyType = (map['type'] ?? 'normal').toString();
    final hasLate = map['hasLateOpen'] == true || legacyType == 'late_open';
    final hasClose =
        map['hasCustomClose'] == true || legacyType == 'early_close';

    return ShopDayOverrideModel(
      date: dateId,
      monthKey: (map['monthKey'] ?? dateId.substring(0, 7)).toString(),
      type: legacyType == 'late_open' || legacyType == 'early_close'
          ? 'custom_hours'
          : legacyType,
      hasLateOpen: hasLate,
      actualOpenHour: map['actualOpenHour'] != null
          ? AttendanceModel._toInt(map['actualOpenHour'], 10)
          : null,
      actualOpenMinute: map['actualOpenMinute'] != null
          ? AttendanceModel._toInt(map['actualOpenMinute'], 0)
          : null,
      hasCustomClose: hasClose,
      actualCloseHour: map['actualCloseHour'] != null
          ? AttendanceModel._toInt(map['actualCloseHour'], 21)
          : null,
      actualCloseMinute: map['actualCloseMinute'] != null
          ? AttendanceModel._toInt(map['actualCloseMinute'], 0)
          : null,
      reason: (map['reason'] ?? '').toString(),
    );
  }

  String get summaryLabel {
    if (type == 'holiday') return 'PAID STORE HOLIDAY';
    final parts = <String>[];
    if (hasLateOpen && actualOpenHour != null) {
      parts.add(
          'Opened ${actualOpenHour.toString().padLeft(2, '0')}:${(actualOpenMinute ?? 0).toString().padLeft(2, '0')}');
    }
    if (hasCustomClose && actualCloseHour != null) {
      parts.add(
          'Closed ${actualCloseHour.toString().padLeft(2, '0')}:${(actualCloseMinute ?? 0).toString().padLeft(2, '0')}');
    }
    return parts.isEmpty ? 'CUSTOM HOURS' : parts.join(' • ');
  }

  Map<String, dynamic> toMap() => {
        'date': date,
        'monthKey': monthKey,
        'type': type,
        'hasLateOpen': hasLateOpen,
        'actualOpenHour': actualOpenHour,
        'actualOpenMinute': actualOpenMinute,
        'hasCustomClose': hasCustomClose,
        'actualCloseHour': actualCloseHour,
        'actualCloseMinute': actualCloseMinute,
        'reason': reason.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}
