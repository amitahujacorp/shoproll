import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';

class PunchActionResult {
  final bool success;
  final String message;

  const PunchActionResult({required this.success, required this.message});
}

class AttendanceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static String formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatDateWithDay(DateTime dt) {
    final dayName = _weekdays[dt.weekday - 1];
    return '$dayName,${formatDateKey(dt)}';
  }

  static String formatDateKeyWithDay(String dateKey) {
    final parsed = DateTime.tryParse(dateKey);
    if (parsed == null) return dateKey;
    return formatDateWithDay(parsed);
  }

  static String formatTime24(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Stream<List<AttendanceModel>> streamDailyAttendance(
    String storeId,
    String dateKey,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .where('date', isEqualTo: dateKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      return snap.docs
          .map((d) => AttendanceModel.fromMap(d.id, d.data()))
          .toList();
    });
  }

  Stream<List<AttendanceModel>> streamPendingOvertimeRecords(String storeId) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .where('otApprovalStatus', isEqualTo: 'pending')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final list = snap.docs
          .map((d) => AttendanceModel.fromMap(d.id, d.data()))
          .where((a) => a.pendingOvertimeMinutes > 0)
          .toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  Stream<List<AttendanceModel>> streamIncompletePastRecords(String storeId) {
    final todayKey = formatDateKey(DateTime.now());
    final currentMonth = todayKey.substring(0, 7);
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .where('monthKey', isEqualTo: currentMonth)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final list = snap.docs
          .map((d) => AttendanceModel.fromMap(d.id, d.data()))
          .where((a) =>
              a.punchInTime != null &&
              a.punchOutTime == null &&
              a.date.compareTo(todayKey) < 0)
          .toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  Future<void> approveOrAdjustOvertime({
    required String storeId,
    required String recordId,
    required int approvedMinutes,
    String remarkNote = '',
  }) async {
    final cleanMins = approvedMinutes.clamp(0, 600);
    final updates = <String, dynamic>{
      'overtimeMinutes': cleanMins,
      'pendingOvertimeMinutes': 0,
      'otApprovalStatus': cleanMins > 0 ? 'approved' : 'rejected',
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (remarkNote.trim().isNotEmpty) {
      updates['remarks'] = remarkNote.trim();
    }
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .doc(recordId)
        .update(updates);
  }

  Future<void> rejectOvertime({
    required String storeId,
    required String recordId,
  }) async {
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .doc(recordId)
        .update({
      'overtimeMinutes': 0,
      'pendingOvertimeMinutes': 0,
      'otApprovalStatus': 'rejected',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<ShopDayOverrideModel?> streamDayOverride(
    String storeId,
    String dateKey,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('day_overrides')
        .doc(dateKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return ShopDayOverrideModel.fromMap(snap.id, snap.data()!);
    });
  }

  Future<ShopDayOverrideModel?> _getDayOverrideFast(
    String storeId,
    String dateKey,
  ) async {
    final ref = _db
        .collection('stores')
        .doc(storeId)
        .collection('day_overrides')
        .doc(dateKey);
    try {
      final snap = await ref.get().timeout(const Duration(seconds: 2));
      if (snap.exists && snap.data() != null) {
        return ShopDayOverrideModel.fromMap(dateKey, snap.data()!);
      }
      return null;
    } catch (_) {
      try {
        final cacheSnap =
            await ref.get(const GetOptions(source: Source.cache));
        if (cacheSnap.exists && cacheSnap.data() != null) {
          return ShopDayOverrideModel.fromMap(dateKey, cacheSnap.data()!);
        }
      } catch (_) {
        // Offline cache miss — proceed with default shift timing
      }
      return null;
    }
  }

  Future<bool> _writeWithOfflineFallback(
    DocumentReference docRef,
    Map<String, dynamic> data,
  ) async {
    try {
      await docRef.set(data).timeout(const Duration(seconds: 2));
      return false;
    } on TimeoutException {
      return true;
    }
  }

  Future<void> saveDayOverride(
    String storeId,
    ShopDayOverrideModel overrideModel,
  ) async {
    final ref = _db
        .collection('stores')
        .doc(storeId)
        .collection('day_overrides')
        .doc(overrideModel.date);

    if (overrideModel.type == 'normal' ||
        (overrideModel.type == 'custom_hours' &&
            !overrideModel.hasLateOpen &&
            !overrideModel.hasCustomClose)) {
      await ref.delete();
    } else {
      await ref.set(overrideModel.toMap());
    }
  }

  Future<Position?> _getCurrentGps() async {
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 8),
      ),
    );
  }

  int _computeLateMinutes(
    DateTime punchIn,
    ShiftModel shift,
    ShopDayOverrideModel? dayOverride,
  ) {
    if (dayOverride != null && dayOverride.type == 'holiday') return 0;

    int startH = shift.startHour;
    int startM = shift.startMinute;

    if (dayOverride != null &&
        dayOverride.hasLateOpen &&
        dayOverride.actualOpenHour != null) {
      startH = dayOverride.actualOpenHour!;
      startM = dayOverride.actualOpenMinute ?? 0;
    }

    final effectiveStart = DateTime(
      punchIn.year,
      punchIn.month,
      punchIn.day,
      startH,
      startM,
    );
    final diff = punchIn.difference(effectiveStart).inMinutes;
    if (diff <= shift.dailyGraceMinutes) return 0;
    return diff;
  }

  int _computeEarlyLeaveMinutes(
    DateTime punchOut,
    ShiftModel shift,
    ShopDayOverrideModel? dayOverride,
  ) {
    if (dayOverride != null && dayOverride.type == 'holiday') return 0;

    int endH = shift.endHour;
    int endM = shift.endMinute;

    if (dayOverride != null &&
        dayOverride.hasCustomClose &&
        dayOverride.actualCloseHour != null) {
      endH = dayOverride.actualCloseHour!;
      endM = dayOverride.actualCloseMinute ?? 0;
    }

    final effectiveEnd = DateTime(
      punchOut.year,
      punchOut.month,
      punchOut.day,
      endH,
      endM,
    );
    final early = effectiveEnd.difference(punchOut).inMinutes;
    return early > 0 ? early : 0;
  }

  int _computeOvertimeMinutes(
    DateTime punchOut,
    ShiftModel shift,
    int otBufferMinutes,
    ShopDayOverrideModel? dayOverride,
  ) {
    int endH = shift.endHour;
    int endM = shift.endMinute;
    if (dayOverride != null &&
        dayOverride.hasCustomClose &&
        dayOverride.actualCloseHour != null) {
      final scheduledEnd = DateTime(
        punchOut.year,
        punchOut.month,
        punchOut.day,
        shift.endHour,
        shift.endMinute,
      );
      final customClose = DateTime(
        punchOut.year,
        punchOut.month,
        punchOut.day,
        dayOverride.actualCloseHour!,
        dayOverride.actualCloseMinute ?? 0,
      );
      if (customClose.isAfter(scheduledEnd)) {
        endH = dayOverride.actualCloseHour!;
        endM = dayOverride.actualCloseMinute ?? 0;
      }
    }

    final shiftEnd = DateTime(
      punchOut.year,
      punchOut.month,
      punchOut.day,
      endH,
      endM,
    );
    final extra = punchOut.difference(shiftEnd).inMinutes;
    if (extra <= otBufferMinutes) return 0;
    return extra;
  }

  double _shiftTotalHours(ShiftModel shift) {
    final startMins = shift.startHour * 60 + shift.startMinute;
    int endMins = shift.endHour * 60 + shift.endMinute;
    if (endMins <= startMins) endMins += 24 * 60;
    return (endMins - startMins) / 60.0;
  }

  String _computeDayStatus(
    double workedHours,
    ShiftModel shift,
    ShopDayOverrideModel? dayOverride,
  ) {
    if (dayOverride != null &&
        (dayOverride.type == 'custom_hours' || dayOverride.type == 'holiday')) {
      return 'present';
    }
    final shiftHrs = _shiftTotalHours(shift);
    if (workedHours < (shiftHrs * 0.5)) return 'half_day';
    return 'present';
  }

  Future<PunchActionResult> toggleBreak({
    required String storeId,
    required AttendanceModel record,
  }) async {
    final docRef = _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .doc(record.recordId);

    final now = DateTime.now();
    if (record.isOnBreak && record.activeBreakStartTime != null) {
      final elapsed =
          now.difference(record.activeBreakStartTime!).inMinutes.clamp(1, 300);
      final totalBreak = record.breakMinutes + elapsed;
      try {
        await docRef.update({
          'breakMinutes': totalBreak,
          'activeBreakStartTime': null,
          'updatedAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 2));
      } on TimeoutException {
        // Queued offline in Firestore local cache
      }
      return PunchActionResult(
        success: true,
        message: 'Break ended (+${elapsed}m • Total break today: ${totalBreak}m).',
      );
    } else {
      try {
        await docRef.update({
          'activeBreakStartTime': Timestamp.fromDate(now),
          'updatedAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 2));
      } on TimeoutException {
        // Queued offline in Firestore local cache
      }
      return const PunchActionResult(
        success: true,
        message: 'Break started. Tap End Break when you return to the floor.',
      );
    }
  }

  Future<PunchActionResult> punchIn({
    required EmployeeModel employee,
    required StoreModel store,
    required ShiftModel shift,
  }) async {
    if (employee.punchMode != 'anywhere') {
      final pos = await _getCurrentGps();
      if (pos == null) {
        return const PunchActionResult(
          success: false,
          message: 'GPS permission denied. Enable location access to punch in.',
        );
      }

      final distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        store.latitude,
        store.longitude,
      );

      if (distance > store.geofenceRadiusMeters) {
        return PunchActionResult(
          success: false,
          message:
              'Outside store geofence (${distance.toStringAsFixed(0)}m away; max${store.geofenceRadiusMeters.toStringAsFixed(0)}m allowed).',
        );
      }

      return _commitPunchIn(
        employee: employee,
        store: store,
        shift: shift,
        lat: pos.latitude,
        lng: pos.longitude,
        distance: distance,
      );
    }

    return _commitPunchIn(
      employee: employee,
      store: store,
      shift: shift,
      lat: null,
      lng: null,
      distance: 0.0,
    );
  }

  Future<PunchActionResult> _commitPunchIn({
    required EmployeeModel employee,
    required StoreModel store,
    required ShiftModel shift,
    required double? lat,
    required double? lng,
    required double distance,
  }) async {
    final now = DateTime.now();
    final dateKey = formatDateKey(now);
    final recordId = '${employee.uid}_$dateKey';
    final docRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('attendance')
        .doc(recordId);

    final dayOverride = await _getDayOverrideFast(store.storeId, dateKey);
    final lateMins = _computeLateMinutes(now, shift, dayOverride);

    final record = AttendanceModel(
      recordId: recordId,
      uid: employee.uid,
      storeId: store.storeId,
      employeeName: employee.fullName,
      date: dateKey,
      monthKey: dateKey.substring(0, 7),
      shiftId: shift.shiftId,
      punchInTime: now,
      punchInLat: lat,
      punchInLng: lng,
      punchInDistanceMeters: distance,
      lateMinutes: lateMins,
      status: 'present',
    );

    final savedOffline =
        await _writeWithOfflineFallback(docRef, record.toMap());
    final offlineTag =
        savedOffline ? ' [Saved Offline — will auto-sync]' : '';

    return PunchActionResult(
      success: true,
      message: lateMins > 0
          ? 'Punched in at ${formatTime24(now)} (${distance.toStringAsFixed(0)}m • ${lateMins}m late)$offlineTag'
          : 'Punched in on time at ${formatTime24(now)} (${distance.toStringAsFixed(0)}m)$offlineTag',
    );
  }

  Future<PunchActionResult> punchOut({
    required EmployeeModel employee,
    required StoreModel store,
    required ShiftModel shift,
    required AttendanceModel existingRecord,
  }) async {
    if (existingRecord.punchInTime == null) {
      return const PunchActionResult(
        success: false,
        message: 'No active punch-in found for today.',
      );
    }

    double? lat;
    double? lng;
    double distance = 0.0;

    if (employee.punchMode != 'anywhere') {
      final pos = await _getCurrentGps();
      if (pos == null) {
        return const PunchActionResult(
          success: false,
          message: 'GPS permission denied. Enable location access to punch out.',
        );
      }
      distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        store.latitude,
        store.longitude,
      );
      if (distance > store.geofenceRadiusMeters) {
        return PunchActionResult(
          success: false,
          message:
              'Outside store geofence (${distance.toStringAsFixed(0)}m away; max${store.geofenceRadiusMeters.toStringAsFixed(0)}m allowed).',
        );
      }
      lat = pos.latitude;
      lng = pos.longitude;
    }

    final now = DateTime.now();
    int totalBreak = existingRecord.breakMinutes;
    if (existingRecord.isOnBreak && existingRecord.activeBreakStartTime != null) {
      totalBreak += now
          .difference(existingRecord.activeBreakStartTime!)
          .inMinutes
          .clamp(0, 300);
    }

    final dayOverride =
        await _getDayOverrideFast(store.storeId, existingRecord.date);

    final rawSpanMins = now.difference(existingRecord.punchInTime!).inMinutes;
    final netWorkedMins = (rawSpanMins - totalBreak).clamp(0, 1440);
    final workedHrs = double.parse((netWorkedMins / 60.0).toStringAsFixed(2));
    final earlyMins = _computeEarlyLeaveMinutes(now, shift, dayOverride);
    final rawOtMins = _computeOvertimeMinutes(
        now, shift, store.otBufferMinutes, dayOverride);
    final finalStatus = _computeDayStatus(workedHrs, shift, dayOverride);

    int approvedOt = 0;
    int pendingOt = 0;
    String otStatus = 'none';
    if (rawOtMins > 0) {
      if (store.requireOvertimeApproval && employee.role != 'admin') {
        pendingOt = rawOtMins;
        otStatus = 'pending';
      } else {
        approvedOt = rawOtMins;
        otStatus = 'approved';
      }
    }

    final updated = AttendanceModel(
      recordId: existingRecord.recordId,
      uid: existingRecord.uid,
      storeId: existingRecord.storeId,
      employeeName: existingRecord.employeeName,
      date: existingRecord.date,
      monthKey: existingRecord.monthKey,
      shiftId: existingRecord.shiftId,
      punchInTime: existingRecord.punchInTime,
      punchOutTime: now,
      breakMinutes: totalBreak,
      activeBreakStartTime: null,
      punchInLat: existingRecord.punchInLat,
      punchInLng: existingRecord.punchInLng,
      punchInDistanceMeters: existingRecord.punchInDistanceMeters,
      punchOutLat: lat,
      punchOutLng: lng,
      punchOutDistanceMeters: distance,
      lateMinutes: existingRecord.lateMinutes,
      earlyLeaveMinutes: earlyMins,
      overtimeMinutes: approvedOt,
      pendingOvertimeMinutes: pendingOt,
      otApprovalStatus: otStatus,
      workedHours: workedHrs,
      status: finalStatus,
      isManualOverride: existingRecord.isManualOverride,
      remarks: existingRecord.remarks,
    );

    final docRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('attendance')
        .doc(existingRecord.recordId);

    final savedOffline =
        await _writeWithOfflineFallback(docRef, updated.toMap());
    final offlineTag =
        savedOffline ? ' [Saved Offline — will auto-sync]' : '';

    String otMsg = '';
    if (pendingOt > 0) {
      otMsg = ' • +${pendingOt}m OT sent for approval';
    } else if (approvedOt > 0) {
      otMsg = ' • +${approvedOt}m OT';
    }

    return PunchActionResult(
      success: true,
      message:
          'Punched out at ${formatTime24(now)}! Net ${workedHrs.toStringAsFixed(1)}h${earlyMins > 0 ? " • Early ${earlyMins}m" : ""}$otMsg$offlineTag',
    );
  }

  Future<void> saveManualAttendance({
    required StoreModel store,
    required EmployeeModel targetEmployee,
    required ShiftModel shift,
    required String dateKey,
    required String status,
    DateTime? punchIn,
    DateTime? punchOut,
    int breakMinutes = 0,
    String remarks = '',
  }) async {
    final recordId = '${targetEmployee.uid}_$dateKey';
    final dayOverride = await _getDayOverrideFast(store.storeId, dateKey);

    int lateMins = 0;
    int earlyMins = 0;
    int otMins = 0;
    double workedHrs = 0.0;

    if (punchIn != null) {
      lateMins = _computeLateMinutes(punchIn, shift, dayOverride);
    }
    if (punchIn != null && punchOut != null && punchOut.isAfter(punchIn)) {
      final spanMins = punchOut.difference(punchIn).inMinutes;
      final netMins = (spanMins - breakMinutes).clamp(0, 1440);
      workedHrs = double.parse((netMins / 60.0).toStringAsFixed(2));
      earlyMins = _computeEarlyLeaveMinutes(punchOut, shift, dayOverride);
      otMins = _computeOvertimeMinutes(
          punchOut, shift, store.otBufferMinutes, dayOverride);
    }

    final record = AttendanceModel(
      recordId: recordId,
      uid: targetEmployee.uid,
      storeId: store.storeId,
      employeeName: targetEmployee.fullName,
      date: dateKey,
      monthKey: dateKey.substring(0, 7),
      shiftId: shift.shiftId,
      punchInTime: punchIn,
      punchOutTime: punchOut,
      breakMinutes: breakMinutes.clamp(0, 480),
      activeBreakStartTime: null,
      lateMinutes: lateMins,
      earlyLeaveMinutes: earlyMins,
      overtimeMinutes: otMins,
      pendingOvertimeMinutes: 0,
      otApprovalStatus: otMins > 0 ? 'approved' : 'none',
      workedHours: workedHrs,
      status: status,
      isManualOverride: true,
      remarks: remarks.trim().isEmpty
          ? 'Manual Admin/Manager Entry'
          : remarks.trim(),
    );

    await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('attendance')
        .doc(recordId)
        .set(record.toMap());
  }
}
