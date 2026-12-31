import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';

class StoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<StoreModel> streamStore(String storeId) {
    return _db.collection('stores').doc(storeId).snapshots().map((snap) {
      return StoreModel.fromMap(snap.id, snap.data() ?? {});
    });
  }

  Stream<List<EmployeeModel>> streamEmployees(String storeId) {
    return _db
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => EmployeeModel.fromMap(d.id, d.data()))
          .toList();
      list.sort(
          (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
      return list;
    });
  }

  Stream<List<ShiftModel>> streamShifts(String storeId) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('shifts')
        .snapshots()
        .map((snap) {
      return snap.docs.map((d) => ShiftModel.fromMap(d.id, d.data())).toList();
    });
  }

  double computeAutoOtRate({
    required double monthlySalary,
    required String divisorMode,
    required ShiftModel? shift,
  }) {
    if (monthlySalary <= 0) return 0.0;
    final divisor = divisorMode == 'working_days' ? 26.0 : 30.0;
    double shiftHours = 11.0;
    if (shift != null) {
      final startMins = shift.startHour * 60 + shift.startMinute;
      int endMins = shift.endHour * 60 + shift.endMinute;
      if (endMins <= startMins) endMins += 24 * 60;
      final diffHours = (endMins - startMins) / 60.0;
      if (diffHours > 0) shiftHours = diffHours;
    }
    final raw = monthlySalary / divisor / shiftHours;
    return double.parse(raw.toStringAsFixed(1));
  }

  Future<void> updateStoreSettings(StoreModel store) async {
    await _db.collection('stores').doc(store.storeId).update(store.toMap());
    await _recalculateAutoOtForStore(store.storeId, store.payrollDivisorMode);
  }

  Future<void> approvePendingDevice(EmployeeModel emp) async {
    if (emp.pendingDeviceId == null || emp.pendingDeviceId!.isEmpty) return;
    await _db.collection('users').doc(emp.uid).update({
      'boundDeviceId': emp.pendingDeviceId,
      'boundDeviceLabel': emp.pendingDeviceLabel ?? 'Approved Mobile',
      'pendingDeviceId': null,
      'pendingDeviceLabel': null,
    });
  }

  Future<void> rejectPendingDevice(String uid) async {
    await _db.collection('users').doc(uid).update({
      'pendingDeviceId': null,
      'pendingDeviceLabel': null,
    });
  }

  Future<void> unbindDevice(String uid) async {
    await _db.collection('users').doc(uid).update({
      'boundDeviceId': null,
      'boundDeviceLabel': null,
      'pendingDeviceId': null,
      'pendingDeviceLabel': null,
    });
  }

  Future<void> updateEmployeeProfile(EmployeeModel emp) async {
    await _db.collection('users').doc(emp.uid).update(emp.toMap());
  }

  Future<void> updateEmployeePhoto(String uid, String? photoBase64) async {
    await _db.collection('users').doc(uid).update({
      'photoBase64': photoBase64,
    });
  }

  Future<void> deleteTestEmployee(EmployeeModel emp) async {
    if (!emp.isTestAccount || emp.role == 'admin') return;
    final storeRef = _db.collection('stores').doc(emp.storeId);

    final attSnap = await storeRef
        .collection('attendance')
        .where('uid', isEqualTo: emp.uid)
        .get();
    for (final d in attSnap.docs) {
      await d.reference.delete();
    }

    final txSnap = await storeRef
        .collection('transactions')
        .where('uid', isEqualTo: emp.uid)
        .get();
    for (final d in txSnap.docs) {
      await d.reference.delete();
    }

    await _db.collection('users').doc(emp.uid).delete();
  }

  Future<void> resetStoreDataForGoLive({
    required String storeId,
    required bool deleteTestUsers,
  }) async {
    final storeRef = _db.collection('stores').doc(storeId);
    final subcollections = [
      'attendance',
      'transactions',
      'day_overrides',
      'payroll_snapshots',
    ];

    for (final sub in subcollections) {
      final snap = await storeRef.collection(sub).get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    }

    if (deleteTestUsers) {
      final usersSnap = await _db
          .collection('users')
          .where('storeId', isEqualTo: storeId)
          .get();
      for (final d in usersSnap.docs) {
        final data = d.data();
        if (data['isTestAccount'] == true && data['role'] != 'admin') {
          await d.reference.delete();
        }
      }
    }
  }

  Future<void> resetStoreTestData(String storeId) {
    return resetStoreDataForGoLive(
      storeId: storeId,
      deleteTestUsers: true,
    );
  }

  dynamic _sanitizeForJson(dynamic value) {
    if (value is Timestamp) {
      return value.toDate().toIso8601String();
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      value.forEach((k, v) {
        out[k.toString()] = _sanitizeForJson(v);
      });
      return out;
    }
    if (value is List) {
      return value.map(_sanitizeForJson).toList();
    }
    return value;
  }

  Future<String> exportFullStoreBackupJson(String storeId) async {
    final storeRef = _db.collection('stores').doc(storeId);
    final storeSnap = await storeRef.get();
    final usersSnap = await _db
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .get();

    final shiftsSnap = await storeRef.collection('shifts').get();
    final attSnap = await storeRef.collection('attendance').get();
    final txSnap = await storeRef.collection('transactions').get();
    final ovSnap = await storeRef.collection('day_overrides').get();
    final paySnap = await storeRef.collection('payroll_snapshots').get();

    final backup = <String, dynamic>{
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'ShopRoll',
      'storeId': storeId,
      'store': _sanitizeForJson(storeSnap.data() ?? {}),
      'users': [
        for (final d in usersSnap.docs)
          {'id': d.id, ...(_sanitizeForJson(d.data()) as Map<String, dynamic>)},
      ],
      'shifts': [
        for (final d in shiftsSnap.docs)
          {'id': d.id, ...(_sanitizeForJson(d.data()) as Map<String, dynamic>)},
      ],
      'attendance': [
        for (final d in attSnap.docs)
          {'id': d.id, ...(_sanitizeForJson(d.data()) as Map<String, dynamic>)},
      ],
      'transactions': [
        for (final d in txSnap.docs)
          {'id': d.id, ...(_sanitizeForJson(d.data()) as Map<String, dynamic>)},
      ],
      'day_overrides': [
        for (final d in ovSnap.docs)
          {'id': d.id, ...(_sanitizeForJson(d.data()) as Map<String, dynamic>)},
      ],
      'payroll_snapshots': [
        for (final d in paySnap.docs)
          {'id': d.id, ...(_sanitizeForJson(d.data()) as Map<String, dynamic>)},
      ],
    };

    return const JsonEncoder.withIndent('  ').convert(backup);
  }

  Future<void> addSalaryRevision({
    required EmployeeModel emp,
    required SalaryRevision revision,
  }) async {
    final updatedHistory = [...emp.salaryHistory, revision];
    updatedHistory.sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));

    await _db.collection('users').doc(emp.uid).update({
      'monthlyBaseSalary': revision.monthlyBaseSalary,
      'otHourlyRate': revision.otHourlyRate,
      'salaryHistory': updatedHistory.map((e) => e.toMap()).toList(),
    });
  }

  Future<void> upsertShift(String storeId, ShiftModel shift) async {
    final shiftId = shift.shiftId.trim().isNotEmpty
        ? shift.shiftId.trim()
        : _db.collection('stores').doc(storeId).collection('shifts').doc().id;

    final normalized = ShiftModel(
      shiftId: shiftId,
      name: shift.name,
      startHour: shift.startHour,
      startMinute: shift.startMinute,
      endHour: shift.endHour,
      endMinute: shift.endMinute,
      minFullDayHours: shift.minFullDayHours,
      minHalfDayHours: shift.minHalfDayHours,
      dailyGraceMinutes: shift.dailyGraceMinutes,
    );

    await saveShift(storeId, normalized);
  }

  Future<void> saveShift(String storeId, ShiftModel shift) async {
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('shifts')
        .doc(shift.shiftId)
        .set(shift.toMap());

    final storeSnap = await _db.collection('stores').doc(storeId).get();
    final divisorMode =
        (storeSnap.data()?['payrollDivisorMode'] ?? 'fixed_30').toString();

    final empSnap = await _db
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .get();

    final batch = _db.batch();
    bool hasUpdates = false;

    for (final doc in empSnap.docs) {
      final emp = EmployeeModel.fromMap(doc.id, doc.data());
      if (emp.shiftId == shift.shiftId && emp.otRateMode == 'auto') {
        final newOt = computeAutoOtRate(
          monthlySalary: emp.monthlyBaseSalary,
          divisorMode: divisorMode,
          shift: shift,
        );
        if (newOt != emp.otHourlyRate) {
          batch.update(doc.reference, {'otHourlyRate': newOt});
          hasUpdates = true;
        }
      }
    }

    if (hasUpdates) {
      await batch.commit();
    }
  }

  Future<void> _recalculateAutoOtForStore(
    String storeId,
    String divisorMode,
  ) async {
    final shiftSnap = await _db
        .collection('stores')
        .doc(storeId)
        .collection('shifts')
        .get();
    final shiftMap = <String, ShiftModel>{
      for (final d in shiftSnap.docs) d.id: ShiftModel.fromMap(d.id, d.data()),
    };

    final empSnap = await _db
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .get();

    final batch = _db.batch();
    bool hasUpdates = false;

    for (final doc in empSnap.docs) {
      final emp = EmployeeModel.fromMap(doc.id, doc.data());
      if (emp.otRateMode == 'auto') {
        final shift = shiftMap[emp.shiftId] ??
            (shiftMap.isNotEmpty ? shiftMap.values.first : null);
        final newOt = computeAutoOtRate(
          monthlySalary: emp.monthlyBaseSalary,
          divisorMode: divisorMode,
          shift: shift,
        );
        if (newOt != emp.otHourlyRate) {
          batch.update(doc.reference, {'otHourlyRate': newOt});
          hasUpdates = true;
        }
      }
    }

    if (hasUpdates) {
      await batch.commit();
    }
  }

  Future<void> deleteShift(String storeId, String shiftId) async {
    if (shiftId == 'default') return;
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('shifts')
        .doc(shiftId)
        .delete();
  }
}
