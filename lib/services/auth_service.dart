import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';

class AuthResult {
  final bool success;
  final String message;
  final EmployeeModel? employee;
  final StoreModel? store;

  const AuthResult({
    required this.success,
    required this.message,
    this.employee,
    this.store,
  });
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _deviceIdKey = 'shoproll_device_uuid_v1';
  static const String _activeUserUidKey = 'shoproll_active_user_uid_v1';
  static const String _lastStoreCodeKey = 'shoproll_last_store_code_v1';
  static const String masterSetupKey = 'SHOPROLL-2026-ADMIN';

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final rand = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final code =
        List.generate(24, (_) => chars[rand.nextInt(chars.length)]).join();
    final generated = 'dev_$code';
    await prefs.setString(_deviceIdKey, generated);
    return generated;
  }

  Future<String?> getSavedSessionUserUid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeUserUidKey);
  }

  Future<String> getLastStoreCode() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_lastStoreCodeKey) ?? '').trim().toUpperCase();
  }

  Future<void> _saveLastStoreCode(String storeCode) async {
    final clean = storeCode.trim().toUpperCase();
    if (clean.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastStoreCodeKey, clean);
  }

  Future<void> _saveSessionUserUid(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeUserUidKey, uid);
  }

  Future<void> _clearSessionUserUid() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeUserUidKey);
  }

  String getDeviceLabel() {
    if (kIsWeb) {
      return 'Web Browser (${defaultTargetPlatform.name.toUpperCase()})';
    }
    return '${defaultTargetPlatform.name.toUpperCase()} App';
  }

  Future<void> _ensureFirebaseSession() async {
    if (_auth.currentUser != null) return;
    await _auth.signInAnonymously();
  }

  Future<MapEntry<String, Map<String, dynamic>>?> _findUserCaseInsensitive(
    String cleanCode,
    String cleanUser,
  ) async {
    final exactSnap = await _db
        .collection('users')
        .where('storeCode', isEqualTo: cleanCode)
        .where('username', isEqualTo: cleanUser)
        .limit(1)
        .get();
    if (exactSnap.docs.isNotEmpty) {
      final doc = exactSnap.docs.first;
      return MapEntry(doc.id, doc.data());
    }

    final storeUsersSnap = await _db
        .collection('users')
        .where('storeCode', isEqualTo: cleanCode)
        .get();
    for (final doc in storeUsersSnap.docs) {
      final data = doc.data();
      final storedUser =
          (data['username'] ?? '').toString().trim().toLowerCase();
      if (storedUser == cleanUser) {
        return MapEntry(doc.id, data);
      }
    }
    return null;
  }

  Future<AuthResult> registerStoreWithAdmin({
    required String setupKey,
    required String storeName,
    required String storeCode,
    required String address,
    required double latitude,
    required double longitude,
    required String ownerName,
    required String username,
    required String mobileNumber,
    required String pin,
    required String payrollType,
    required int shiftStartHour,
    required int shiftStartMinute,
    required int shiftEndHour,
    required int shiftEndMinute,
  }) async {
    try {
      if (setupKey.trim() != masterSetupKey) {
        return const AuthResult(
          success: false,
          message: 'Invalid Master Setup Key. Contact system administrator.',
        );
      }

      final cleanCode = storeCode.trim().toUpperCase();
      final cleanUser = username.trim().toLowerCase();
      final cleanPin = pin.trim();

      if (cleanCode.length < 3 || cleanUser.length < 3) {
        return const AuthResult(
          success: false,
          message: 'Store Code and Username must be at least 3 characters.',
        );
      }

      if (cleanPin.length < 4 || cleanPin.length > 6) {
        return const AuthResult(
          success: false,
          message: 'PIN must be 4 to 6 digits.',
        );
      }

      final existingStores = await _db
          .collection('stores')
          .where('storeCode', isEqualTo: cleanCode)
          .limit(1)
          .get();

      if (existingStores.docs.isNotEmpty) {
        return AuthResult(
          success: false,
          message: 'Store Code "$cleanCode" is already taken. Choose another.',
        );
      }

      await _ensureFirebaseSession();

      final storeDoc = _db.collection('stores').doc();
      final userDoc = _db.collection('users').doc();
      final uid = userDoc.id;
      final deviceId = await getOrCreateDeviceId();

      final store = StoreModel(
        storeId: storeDoc.id,
        storeCode: cleanCode,
        storeName: storeName.trim(),
        address: address.trim(),
        ownerName: ownerName.trim(),
        ownerUid: uid,
        contactNumber: mobileNumber.trim(),
        latitude: latitude,
        longitude: longitude,
        payrollType: payrollType,
      );

      final defaultShift = ShiftModel(
        shiftId: 'default',
        name: 'Regular Store Shift',
        startHour: shiftStartHour,
        startMinute: shiftStartMinute,
        endHour: shiftEndHour,
        endMinute: shiftEndMinute,
      );

      final adminEmployee = EmployeeModel(
        uid: uid,
        storeId: storeDoc.id,
        storeCode: cleanCode,
        fullName: ownerName.trim(),
        username: cleanUser,
        mobileNumber: mobileNumber.trim(),
        role: 'admin',
        shiftId: 'default',
        joinDate: _todayDateString(),
        boundDeviceId: deviceId,
        boundDeviceLabel: getDeviceLabel(),
        customAuthSecret: cleanPin,
      );

      final batch = _db.batch();
      batch.set(storeDoc, store.toMap(setupKey: setupKey.trim()));
      batch.set(
        storeDoc.collection('shifts').doc('default'),
        defaultShift.toMap(),
      );
      batch.set(userDoc, adminEmployee.toMap());
      await batch.commit();

      await _saveLastStoreCode(cleanCode);
      await _saveSessionUserUid(uid);

      return AuthResult(
        success: true,
        message: 'Store registered! Welcome, ${adminEmployee.fullName}.',
        employee: adminEmployee,
        store: store,
      );
    } catch (e) {
      return AuthResult(
        success: false,
        message: 'Registration failed: $e',
      );
    }
  }

  Future<AuthResult> signInEmployee({
    required String storeCode,
    required String username,
    required String pin,
  }) async {
    try {
      final cleanCode = storeCode.trim().toUpperCase();
      final cleanUser = username.trim().toLowerCase();
      final cleanPin = pin.trim();

      if (cleanCode.isEmpty || cleanUser.isEmpty || cleanPin.isEmpty) {
        return const AuthResult(
          success: false,
          message: 'Please enter Store Code, Username, and PIN.',
        );
      }

      final entry = await _findUserCaseInsensitive(cleanCode, cleanUser);

      if (entry == null) {
        return AuthResult(
          success: false,
          message:
              'User "@$cleanUser" not found in store "$cleanCode". Check spelling.',
        );
      }

      final emp = EmployeeModel.fromMap(entry.key, entry.value);
      final savedSecret = (emp.customAuthSecret ?? '').trim();

      if (savedSecret != cleanPin) {
        return const AuthResult(
          success: false,
          message:
              'Incorrect PIN. Tap "Forgot Admin PIN?" (for Admin) or ask Admin/Manager to reset your PIN.',
        );
      }

      if (emp.status != 'active') {
        return AuthResult(
          success: false,
          message:
              'Account status is "${emp.status.toUpperCase()}". Contact Store Admin.',
        );
      }

      await _ensureFirebaseSession();

      final currentDeviceId = await getOrCreateDeviceId();
      final currentDeviceLabel = getDeviceLabel();

      if (emp.role != 'admin') {
        if (emp.boundDeviceId == null || emp.boundDeviceId!.isEmpty) {
          if (emp.pendingDeviceId == currentDeviceId) {
            return const AuthResult(
              success: false,
              message:
                  'Phone approval is still pending. Ask your Admin or Manager to tap Approve in the Bell menu.',
            );
          }
          await _db.collection('users').doc(emp.uid).update({
            'pendingDeviceId': currentDeviceId,
            'pendingDeviceLabel': currentDeviceLabel,
          });
          return const AuthResult(
            success: false,
            message:
                'New phone detected! Approval requested—ask your Admin or Manager to approve in the Bell menu, then tap Sign In again.',
          );
        } else if (emp.boundDeviceId != currentDeviceId) {
          return AuthResult(
            success: false,
            message:
                'Account is locked to another phone (${emp.boundDeviceLabel ?? "Registered Device"}). Ask Admin to unbind old phone.',
          );
        }
      }

      final storeSnap = await _db.collection('stores').doc(emp.storeId).get();
      if (!storeSnap.exists || storeSnap.data() == null) {
        return const AuthResult(
          success: false,
          message: 'Store profile not found.',
        );
      }

      final store = StoreModel.fromMap(emp.storeId, storeSnap.data()!);
      await _saveLastStoreCode(cleanCode);
      await _saveSessionUserUid(emp.uid);

      return AuthResult(
        success: true,
        message: 'Welcome back, ${emp.fullName}!',
        employee: emp,
        store: store,
      );
    } catch (e) {
      return AuthResult(
        success: false,
        message: 'Sign in error: $e',
      );
    }
  }

  Future<AuthResult> recoverAdminPinWithSetupKey({
    required String storeCode,
    required String username,
    required String setupKey,
    required String newPin,
  }) async {
    try {
      if (setupKey.trim() != masterSetupKey) {
        return const AuthResult(
          success: false,
          message: 'Invalid Master Setup Key.',
        );
      }
      final cleanCode = storeCode.trim().toUpperCase();
      final cleanUser = username.trim().toLowerCase();
      final cleanPin = newPin.trim();
      if (cleanPin.length < 4 || cleanPin.length > 6) {
        return const AuthResult(
          success: false,
          message: 'New PIN must be 4 to 6 digits.',
        );
      }

      final entry = await _findUserCaseInsensitive(cleanCode, cleanUser);

      if (entry == null) {
        return AuthResult(
          success: false,
          message:
              'Admin user "@$cleanUser" not found in store "$cleanCode".',
        );
      }

      final emp = EmployeeModel.fromMap(entry.key, entry.value);
      if (emp.role != 'admin') {
        return const AuthResult(
          success: false,
          message: 'Master key recovery is only allowed for Admin accounts.',
        );
      }

      await _db.collection('users').doc(emp.uid).update({
        'customAuthSecret': cleanPin,
        'status': 'active',
      });

      return const AuthResult(
        success: true,
        message: 'Admin PIN updated! Tap Sign In now.',
      );
    } catch (e) {
      return AuthResult(
        success: false,
        message: 'Admin PIN reset failed: $e',
      );
    }
  }

  Future<String?> resetStaffPin({
    required EmployeeModel emp,
    required String newPin,
    bool alsoUnbindDevice = false,
  }) async {
    try {
      final cleanPin = newPin.trim();
      if (cleanPin.length < 4 || cleanPin.length > 6) {
        return 'PIN must be 4 to 6 digits.';
      }

      final updates = <String, dynamic>{
        'customAuthSecret': cleanPin,
      };
      if (alsoUnbindDevice) {
        updates['boundDeviceId'] = null;
        updates['boundDeviceLabel'] = null;
        updates['pendingDeviceId'] = null;
        updates['pendingDeviceLabel'] = null;
      }

      await _db.collection('users').doc(emp.uid).update(updates);
      return null;
    } catch (e) {
      return 'PIN reset failed: $e';
    }
  }

  Future<String?> createStaffAccount({
    required EmployeeModel newEmployee,
    required String pin,
    double openingAdvanceAmount = 0.0,
  }) async {
    try {
      final cleanUser = newEmployee.username.trim().toLowerCase();
      final cleanPin = pin.trim();

      if (cleanPin.length < 4 || cleanPin.length > 6) {
        return 'PIN must be 4 to 6 digits.';
      }

      final storeUsers = await _db
          .collection('users')
          .where('storeId', isEqualTo: newEmployee.storeId)
          .get();

      for (final d in storeUsers.docs) {
        final existingUser =
            (d.data()['username'] ?? '').toString().trim().toLowerCase();
        if (existingUser == cleanUser) {
          return 'Username "@$cleanUser" already exists in this store.';
        }
      }

      final docRef = _db.collection('users').doc();
      final staffToSave = EmployeeModel(
        uid: docRef.id,
        storeId: newEmployee.storeId,
        storeCode: newEmployee.storeCode,
        fullName: newEmployee.fullName,
        username: cleanUser,
        mobileNumber: newEmployee.mobileNumber,
        dateOfBirth: newEmployee.dateOfBirth,
        photoBase64: newEmployee.photoBase64,
        role: newEmployee.role,
        isTestAccount: newEmployee.isTestAccount,
        shiftId: newEmployee.shiftId,
        joinDate: newEmployee.joinDate,
        weeklyPaidOffDay: newEmployee.weeklyPaidOffDay,
        monthlyBaseSalary: newEmployee.monthlyBaseSalary,
        payrollTypeOverride: newEmployee.payrollTypeOverride,
        payrollDivisorOverride: newEmployee.payrollDivisorOverride,
        otHourlyRate: newEmployee.otHourlyRate,
        otRateMode: newEmployee.otRateMode,
        extraPayDayMultiplier: newEmployee.extraPayDayMultiplier,
        monthlyGraceMinutes: newEmployee.monthlyGraceMinutes,
        punchMode: newEmployee.punchMode,
        status: 'active',
        customAuthSecret: cleanPin,
        salaryHistory: [
          SalaryRevision(
            effectiveDate: newEmployee.joinDate,
            monthlyBaseSalary: newEmployee.monthlyBaseSalary,
            otHourlyRate: newEmployee.otHourlyRate,
            remarks: 'Initial Joining Package',
          ),
        ],
      );

      await docRef.set(staffToSave.toMap());

      if (openingAdvanceAmount > 0) {
        final txRef = _db
            .collection('stores')
            .doc(newEmployee.storeId)
            .collection('transactions')
            .doc();
        final todayStr = _todayDateString();
        final tx = StaffTransactionModel(
          txId: txRef.id,
          storeId: newEmployee.storeId,
          uid: docRef.id,
          employeeName: staffToSave.fullName,
          type: 'advance',
          amount: openingAdvanceAmount,
          date: todayStr,
          monthKey: todayStr.substring(0, 7),
          remarks: 'Opening Advance Balance at Onboarding',
          loggedBy: 'Admin',
        );
        await txRef.set(tx.toMap());
      }

      return null;
    } catch (e) {
      return 'Failed to create staff: $e';
    }
  }

  Future<void> signOut() async {
    await _clearSessionUserUid();
    await _auth.signOut();
  }

  String _todayDateString() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
