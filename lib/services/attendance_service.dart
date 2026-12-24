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

  static String formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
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
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((d) => AttendanceModel.fromMap(d.id, d.data()))
          .toList();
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
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return ShopDayOverrideModel.fromMap(snap.id, snap.data()!);
    });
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
      ),
    );
  }

  int _computeLateMinutes(
    DateTime punchIn,
    ShiftModel shift,
    ShopDayOverrideModel? dayOverride,
  ) {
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
      // If shop closed later than normal (e.g. festival night), OT starts after actual close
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

  String _computeDayStatus(
    double workedHours,
    ShiftModel shift,
    ShopDayOverrideModel? dayOverride,
  ) {
    if (dayOverride != null &&
        (dayOverride.type == 'custom_hours' || dayOverride.type == 'holiday')) {
      return 'present';
    }
    if (workedHours >= shift.minFullDayHours) return 'present';
    if (workedHours >= shift.minHalfDayHours) return 'half_day';
    return 'half_day';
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
      await docRef.update({
        'breakMinutes': totalBreak,
        'activeBreakStartTime': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return PunchActionResult(
        success: true,
        message: 'Break ended (+${elapsed}m • Total break today: ${totalBreak}m).',
      );
    } else {
      await docRef.update({
        'activeBreakStartTime': Timestamp.fromDate(now),
        'updatedAt': FieldValue.serverTimestamp(),
      });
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
              'Outside store geofence (${distance.toStringAsFixed(0)}m away; max ${store.geofenceRadiusMeters.toStringAsFixed(0)}m allowed).',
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

    final existingSnap = await docRef.get();
    if (existingSnap.exists && existingSnap.data()?['punchInTime'] != null) {
      return const PunchActionResult(
        success: false,
        message: 'You have already punched in today.',
      );
    }

    final overrideSnap = await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('day_overrides')
        .doc(dateKey)
        .get();
    final dayOverride = overrideSnap.exists && overrideSnap.data() != null
        ? ShopDayOverrideModel.fromMap(dateKey, overrideSnap.data()!)
        : null;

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

    await docRef.set(record.toMap());
    return PunchActionResult(
      success: true,
      message: lateMins > 0
          ? 'Punched in (${distance.toStringAsFixed(0)}m from store • ${lateMins}m late).'
          : 'Punched in on time (${distance.toStringAsFixed(0)}m from store)!',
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
              'Outside store geofence (${distance.toStringAsFixed(0)}m away; max ${store.geofenceRadiusMeters.toStringAsFixed(0)}m allowed).',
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

    final overrideSnap = await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('day_overrides')
        .doc(existingRecord.date)
        .get();
    final dayOverride = overrideSnap.exists && overrideSnap.data() != null
        ? ShopDayOverrideModel.fromMap(existingRecord.date, overrideSnap.data()!)
        : null;

    final rawSpanMins = now.difference(existingRecord.punchInTime!).inMinutes;
    final netWorkedMins = (rawSpanMins - totalBreak).clamp(0, 1440);
    final workedHrs = double.parse((netWorkedMins / 60.0).toStringAsFixed(2));
    final otMins = _computeOvertimeMinutes(
        now, shift, store.otBufferMinutes, dayOverride);
    final finalStatus = _computeDayStatus(workedHrs, shift, dayOverride);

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
      overtimeMinutes: otMins,
      workedHours: workedHrs,
      status: finalStatus,
      isManualOverride: existingRecord.isManualOverride,
      remarks: existingRecord.remarks,
    );

    await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('attendance')
        .doc(existingRecord.recordId)
        .set(updated.toMap());

    return PunchActionResult(
      success: true,
      message:
          'Punched out! Net worked ${workedHrs.toStringAsFixed(1)} hrs${otMins > 0 ? " (+${otMins}m OT)" : ""}.',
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
    final overrideSnap = await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('day_overrides')
        .doc(dateKey)
        .get();
    final dayOverride = overrideSnap.exists && overrideSnap.data() != null
        ? ShopDayOverrideModel.fromMap(dateKey, overrideSnap.data()!)
        : null;

    int lateMins = 0;
    int otMins = 0;
    double workedHrs = 0.0;

    if (punchIn != null) {
      lateMins = _computeLateMinutes(punchIn, shift, dayOverride);
    }
    if (punchIn != null && punchOut != null && punchOut.isAfter(punchIn)) {
      final spanMins = punchOut.difference(punchIn).inMinutes;
      final netMins = (spanMins - breakMinutes).clamp(0, 1440);
      workedHrs = double.parse((netMins / 60.0).toStringAsFixed(2));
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
      overtimeMinutes: otMins,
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
