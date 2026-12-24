import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../firebase_options.dart';
import '../models/employee_model.dart';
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
  static const String kMasterSetupKey = 'SHOPROLL-2026-ADMIN';
  static const String _kDeviceIdPrefKey = 'shoproll_bound_device_uuid_v1';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String buildSyntheticEmail(String storeCode, String username) {
    final cleanStore =
        storeCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanUser =
        username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
    return '${cleanStore}_$cleanUser@shoproll.app';
  }

  String buildSyntheticPassword(String pin) {
    return 'SR_PIN_${pin.trim()}_#2026';
  }

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_kDeviceIdPrefKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final rand = Random.secure();
    final hex = List.generate(
      16,
      (_) => rand.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final newId = 'dev_$hex';
    await prefs.setString(_kDeviceIdPrefKey, newId);
    return newId;
  }

  String detectDeviceLabel() {
    if (kIsWeb) {
      return 'Mobile Web Browser';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android Phone';
      case TargetPlatform.iOS:
        return 'iPhone';
      default:
        return 'Store Terminal';
    }
  }

  Future<AuthResult> registerStoreWithAdmin({
    required String setupKey,
    required String storeName,
    required String storeCode,
    required String ownerName,
    required String adminUsername,
    required String adminPin,
    String contactNumber = '',
    String address = '',
  }) async {
    if (setupKey.trim() != kMasterSetupKey) {
      return const AuthResult(
        success: false,
        message: 'Invalid Master Setup Key. Contact system owner.',
      );
    }

    final normalizedCode = storeCode.trim().toUpperCase();
    final normalizedUser = adminUsername.trim().toLowerCase();
    if (normalizedCode.length < 3 || normalizedUser.length < 2) {
      return const AuthResult(
        success: false,
        message: 'Store Code (min 3 chars) and Username (min 2 chars) required.',
      );
    }
    if (adminPin.trim().length < 4) {
      return const AuthResult(
        success: false,
        message: 'PIN must be at least 4 digits.',
      );
    }

    try {
      final existingStore = await _db
          .collection('stores')
          .where('storeCode', isEqualTo: normalizedCode)
          .limit(1)
          .get();
      if (existingStore.docs.isNotEmpty) {
        return AuthResult(
          success: false,
          message: 'Store Code "$normalizedCode" is already taken.',
        );
      }

      final email = buildSyntheticEmail(normalizedCode, normalizedUser);
      final password = buildSyntheticPassword(adminPin);
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user!.uid;
      final deviceId = await getOrCreateDeviceId();

      final storeDoc = _db.collection('stores').doc();
      final store = StoreModel(
        storeId: storeDoc.id,
        storeCode: normalizedCode,
        storeName: storeName.trim(),
        address: address.trim(),
        ownerName: ownerName.trim(),
        ownerUid: uid,
        contactNumber: contactNumber.trim(),
      );

      final defaultShift = const ShiftModel(
        shiftId: 'default',
        name: 'Regular Store Shift',
      );

      final now = DateTime.now();
      final todayStr =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final adminEmployee = EmployeeModel(
        uid: uid,
        storeId: storeDoc.id,
        storeCode: normalizedCode,
        fullName: ownerName.trim(),
        username: normalizedUser,
        mobileNumber: contactNumber.trim(),
        role: 'admin',
        shiftId: 'default',
        joinDate: todayStr,
        boundDeviceId: deviceId,
        boundDeviceLabel: detectDeviceLabel(),
        customAuthSecret: adminPin.trim(),
        salaryHistory: const [],
      );

      final batch = _db.batch();
      batch.set(storeDoc, store.toMap(setupKey: kMasterSetupKey));
      batch.set(
        storeDoc.collection('shifts').doc('default'),
        defaultShift.toMap(),
      );
      batch.set(_db.collection('users').doc(uid), adminEmployee.toMap());
      await batch.commit();

      return AuthResult(
        success: true,
        message: 'Store "$storeName" created successfully!',
        employee: adminEmployee,
        store: store,
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        success: false,
        message: e.message ?? 'Authentication error (${e.code}).',
      );
    } catch (e) {
      return AuthResult(
        success: false,
        message: 'Could not register store: $e',
      );
    }
  }

  Future<AuthResult> signInEmployee({
    required String storeCode,
    required String username,
    required String pin,
  }) async {
    final normalizedCode = storeCode.trim().toUpperCase();
    final normalizedUser = username.trim().toLowerCase();
    final enteredPin = pin.trim();

    if (normalizedCode.isEmpty || normalizedUser.isEmpty || enteredPin.isEmpty) {
      return const AuthResult(
        success: false,
        message: 'Please enter Store Code, Username, and PIN.',
      );
    }

    try {
      final email = buildSyntheticEmail(normalizedCode, normalizedUser);
      final userQuery = await _db
          .collection('users')
          .where('storeCode', isEqualTo: normalizedCode)
          .where('username', isEqualTo: normalizedUser)
          .limit(1)
          .get();

      if (userQuery.docs.isEmpty) {
        return const AuthResult(
          success: false,
          message: 'Account not found. Check Store Code and Username.',
        );
      }

      final docSnap = userQuery.docs.first;
      final empData = docSnap.data();
      final customSecret = empData['customAuthSecret']?.toString();

      String authPasswordToUse = buildSyntheticPassword(enteredPin);
      if (customSecret != null && customSecret.isNotEmpty) {
        // User has a custom PIN set via Admin Reset or Admin Recovery
        if (enteredPin != customSecret) {
          return const AuthResult(
            success: false,
            message: 'Incorrect PIN. Ask Admin to reset if forgotten.',
          );
        }
        final legacyOrigin = empData['legacyPin']?.toString();
        authPasswordToUse = buildSyntheticPassword(
          (legacyOrigin != null && legacyOrigin.isNotEmpty)
              ? legacyOrigin
              : enteredPin,
        );
      }

      UserCredential cred;
      try {
        cred = await _auth.signInWithEmailAndPassword(
          email: email,
          password: authPasswordToUse,
        );
      } on FirebaseAuthException {
        return const AuthResult(
          success: false,
          message: 'Incorrect PIN or credentials. Ask Admin if forgotten.',
        );
      }

      final uid = cred.user!.uid;
      final freshSnap = await _db.collection('users').doc(uid).get();
      if (!freshSnap.exists || freshSnap.data() == null) {
        await _auth.signOut();
        return const AuthResult(
          success: false,
          message: 'Staff profile missing. Contact your Store Admin.',
        );
      }

      final emp = EmployeeModel.fromMap(uid, freshSnap.data()!);
      if (emp.status != 'active') {
        await _auth.signOut();
        return AuthResult(
          success: false,
          message:
              'Account is marked "${emp.status}". Contact your Store Admin.',
        );
      }

      final currentDeviceId = await getOrCreateDeviceId();
      final currentDeviceLabel = detectDeviceLabel();

      // Admin can log in from any device (phone, laptop, new mobile)
      if (emp.role != 'admin') {
        if (emp.boundDeviceId == null || emp.boundDeviceId!.isEmpty) {
          await _db.collection('users').doc(uid).update({
            'pendingDeviceId': currentDeviceId,
            'pendingDeviceLabel': currentDeviceLabel,
          });
          await _auth.signOut();
          return const AuthResult(
            success: false,
            message:
                'Device approval requested! Ask your Admin or Manager to approve this phone in Staff settings, then sign in again.',
          );
        } else if (emp.boundDeviceId != currentDeviceId) {
          await _auth.signOut();
          return const AuthResult(
            success: false,
            message:
                'This account is locked to another phone. Ask your Admin to unbind your old phone first.',
          );
        }
      }

      final storeSnap = await _db.collection('stores').doc(emp.storeId).get();
      if (!storeSnap.exists || storeSnap.data() == null) {
        await _auth.signOut();
        return const AuthResult(
          success: false,
          message: 'Store record not found.',
        );
      }

      final store = StoreModel.fromMap(emp.storeId, storeSnap.data()!);
      return AuthResult(
        success: true,
        message: 'Welcome back, ${emp.fullName}!',
        employee: emp,
        store: store,
      );
    } catch (e) {
      return AuthResult(
        success: false,
        message: 'Sign in failed: $e',
      );
    }
  }

  Future<String?> resetStaffPin({
    required EmployeeModel emp,
    required String newPin,
    bool alsoUnbindDevice = false,
  }) async {
    if (newPin.trim().length < 4) {
      return 'New PIN must be 4 to 6 digits.';
    }
    try {
      final docRef = _db.collection('users').doc(emp.uid);
      final snap = await docRef.get();
      final existingData = snap.data() ?? {};
      // Preserve the original Firebase Auth password backing key if not yet saved
      final existingLegacy = existingData['legacyPin']?.toString();
      final existingCustom = existingData['customAuthSecret']?.toString();

      final updates = <String, dynamic>{
        'customAuthSecret': newPin.trim(),
      };
      if ((existingLegacy == null || existingLegacy.isEmpty) &&
          existingCustom != null &&
          existingCustom.isNotEmpty) {
        updates['legacyPin'] = existingCustom;
      }
      if (alsoUnbindDevice) {
        updates['boundDeviceId'] = null;
        updates['boundDeviceLabel'] = null;
        updates['pendingDeviceId'] = null;
        updates['pendingDeviceLabel'] = null;
      }

      await docRef.update(updates);
      return null;
    } catch (e) {
      return 'Could not reset PIN: $e';
    }
  }

  Future<String?> recoverAdminPinWithSetupKey({
    required String storeCode,
    required String username,
    required String setupKey,
    required String newPin,
  }) async {
    if (setupKey.trim() != kMasterSetupKey) {
      return 'Invalid Master Setup Key.';
    }
    if (newPin.trim().length < 4) {
      return 'New PIN must be 4 to 6 digits.';
    }

    try {
      final snap = await _db
          .collection('users')
          .where('storeCode', isEqualTo: storeCode.trim().toUpperCase())
          .where('username', isEqualTo: username.trim().toLowerCase())
          .where('role', isEqualTo: 'admin')
          .limit(1)
          .get();

      if (snap.docs.isEmpty) {
        return 'Admin account not found for that Store Code & Username.';
      }

      final doc = snap.docs.first;
      final data = doc.data();
      final existingLegacy = data['legacyPin']?.toString();
      final existingCustom = data['customAuthSecret']?.toString();

      final updates = <String, dynamic>{
        'customAuthSecret': newPin.trim(),
      };
      if ((existingLegacy == null || existingLegacy.isEmpty) &&
          existingCustom != null &&
          existingCustom.isNotEmpty) {
        updates['legacyPin'] = existingCustom;
      }

      await doc.reference.update(updates);
      return null;
    } catch (e) {
      return 'Recovery failed: $e';
    }
  }

  Future<String?> createStaffAccount({
    required EmployeeModel newEmployee,
    required String pin,
    double openingAdvanceAmount = 0.0,
  }) async {
    if (pin.trim().length < 4) {
      return 'PIN must be at least 4 digits.';
    }

    FirebaseApp? secondaryApp;
    try {
      final existing = await _db
          .collection('users')
          .where('storeCode', isEqualTo: newEmployee.storeCode.toUpperCase())
          .where('username', isEqualTo: newEmployee.username.toLowerCase())
          .limit(1)
          .get();
      if (existing.docs.isNotEmpty) {
        return 'Username "${newEmployee.username}" already exists in this store.';
      }

      final appName = 'staff_provision_${DateTime.now().millisecondsSinceEpoch}';
      secondaryApp = await Firebase.initializeApp(
        name: appName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

      final email = buildSyntheticEmail(
        newEmployee.storeCode,
        newEmployee.username,
      );
      final password = buildSyntheticPassword(pin);

      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final newUid = cred.user!.uid;

      final savedEmployee = EmployeeModel(
        uid: newUid,
        storeId: newEmployee.storeId,
        storeCode: newEmployee.storeCode.toUpperCase(),
        fullName: newEmployee.fullName.trim(),
        username: newEmployee.username.trim().toLowerCase(),
        mobileNumber: newEmployee.mobileNumber.trim(),
        dateOfBirth: newEmployee.dateOfBirth,
        photoBase64: newEmployee.photoBase64,
        role: newEmployee.role,
        isTestAccount: newEmployee.isTestAccount,
        shiftId: newEmployee.shiftId,
        joinDate: newEmployee.joinDate,
        weeklyPaidOffDay: newEmployee.weeklyPaidOffDay,
        monthlyBaseSalary: newEmployee.monthlyBaseSalary,
        payrollDivisorOverride: newEmployee.payrollDivisorOverride,
        otHourlyRate: newEmployee.otHourlyRate,
        otRateMode: newEmployee.otRateMode,
        extraPayDayMultiplier: newEmployee.extraPayDayMultiplier,
        monthlyGraceMinutes: newEmployee.monthlyGraceMinutes,
        punchMode: newEmployee.punchMode,
        customAuthSecret: pin.trim(),
        salaryHistory: [
          SalaryRevision(
            effectiveDate: newEmployee.joinDate,
            monthlyBaseSalary: newEmployee.monthlyBaseSalary,
            otHourlyRate: newEmployee.otHourlyRate,
            remarks: 'Initial Joining Salary',
          ),
        ],
      );

      final empMap = savedEmployee.toMap();
      empMap['legacyPin'] = pin.trim();
      await _db.collection('users').doc(newUid).set(empMap);

      if (openingAdvanceAmount > 0) {
        final now = DateTime.now();
        final dateStr =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        await _db
            .collection('stores')
            .doc(newEmployee.storeId)
            .collection('transactions')
            .add({
          'uid': newUid,
          'storeId': newEmployee.storeId,
          'employeeName': savedEmployee.fullName,
          'type': 'advance',
          'amount': openingAdvanceAmount,
          'date': dateStr,
          'monthKey': dateStr.substring(0, 7),
          'remarks': 'Opening Carry-Forward Advance',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await secondaryAuth.signOut();
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Could not create staff login (${e.code}).';
    } catch (e) {
      return 'Failed to add staff: $e';
    } finally {
      if (secondaryApp != null) {
        await secondaryApp.delete();
      }
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }
}
