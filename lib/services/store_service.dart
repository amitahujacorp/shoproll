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
      list.sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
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

  Future<void> updateStoreSettings(StoreModel store) async {
    await _db.collection('stores').doc(store.storeId).update(store.toMap());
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

  Future<void> saveShift(String storeId, ShiftModel shift) async {
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('shifts')
        .doc(shift.shiftId)
        .set(shift.toMap());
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
