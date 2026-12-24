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

  int _computeLateMinutes(DateTime punchIn, ShiftModel shift) {
    final shiftStart = DateTime(
      punchIn.year,
      punchIn.month,
      punchIn.day,
      shift.startHour,
      shift.startMinute,
    );
    final diff = punchIn.difference(shiftStart).inMinutes;
    if (diff <= shift.dailyGraceMinutes) return 0;
    return diff;
  }

  int _computeOvertimeMinutes(
    DateTime punchOut,
    ShiftModel shift,
    int otBufferMinutes,
  ) {
    final shiftEnd = DateTime(
      punchOut.year,
      punchOut.month,
      punchOut.day,
      shift.endHour,
      shift.endMinute,
    );
    final extra = punchOut.difference(shiftEnd).inMinutes;
    if (extra <= otBufferMinutes) return 0;
    return extra;
  }

  String _computeDayStatus(double workedHours, ShiftModel shift) {
    if (workedHours >= shift.minFullDayHours) return 'present';
    if (workedHours >= shift.minHalfDayHours) return 'half_day';
    return 'half_day';
  }

  Future<PunchActionResult> punchIn({
    required EmployeeModel employee,
    required StoreModel store,
    required ShiftModel shift,
  }) async {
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

    final lateMins = _computeLateMinutes(now, shift);
    final record = AttendanceModel(
      recordId: recordId,
      uid: employee.uid,
      storeId: store.storeId,
      employeeName: employee.fullName,
      date: dateKey,
      monthKey: dateKey.substring(0, 7),
      shiftId: shift.shiftId,
      punchInTime: now,
      punchInLat: pos.latitude,
      punchInLng: pos.longitude,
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

    final pos = await _getCurrentGps();
    if (pos == null) {
      return const PunchActionResult(
        success: false,
        message: 'GPS permission denied. Enable location access to punch out.',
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

    final now = DateTime.now();
    final workedMins = now.difference(existingRecord.punchInTime!).inMinutes;
    final workedHrs = double.parse((workedMins / 60.0).toStringAsFixed(2));
    final otMins =
        _computeOvertimeMinutes(now, shift, store.otBufferMinutes);
    final finalStatus = _computeDayStatus(workedHrs, shift);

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
      punchInLat: existingRecord.punchInLat,
      punchInLng: existingRecord.punchInLng,
      punchInDistanceMeters: existingRecord.punchInDistanceMeters,
      punchOutLat: pos.latitude,
      punchOutLng: pos.longitude,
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
          'Punched out! Worked ${workedHrs.toStringAsFixed(1)} hrs${otMins > 0 ? " (+${otMins}m OT)" : ""}.',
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
    String remarks = '',
  }) async {
    final recordId = '${targetEmployee.uid}_$dateKey';
    int lateMins = 0;
    int otMins = 0;
    double workedHrs = 0.0;

    if (punchIn != null) {
      lateMins = _computeLateMinutes(punchIn, shift);
    }
    if (punchIn != null && punchOut != null && punchOut.isAfter(punchIn)) {
      final mins = punchOut.difference(punchIn).inMinutes;
      workedHrs = double.parse((mins / 60.0).toStringAsFixed(2));
      otMins = _computeOvertimeMinutes(punchOut, shift, store.otBufferMinutes);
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
      lateMinutes: lateMins,
      overtimeMinutes: otMins,
      workedHours: workedHrs,
      status: status,
      isManualOverride: true,
      remarks: remarks.trim().isEmpty ? 'Manual Admin/Manager Entry' : remarks.trim(),
    );

    await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('attendance')
        .doc(recordId)
        .set(record.toMap());
  }
}
