import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../firebase_options.dart';
import '../models/employee_model.dart';
import '../models/store_model.dart';

enum LoginOutcomeStatus {
  success,
  pendingDeviceApproval,
  deviceMismatch,
  accountInactive,
  error,
}

class LoginResult {
  final LoginOutcomeStatus status;
  final String message;
  final EmployeeModel? employee;
  final StoreModel? store;

  const LoginResult({
    required this.status,
    required this.message,
    this.employee,
    this.store,
  });
}

class AuthService {
  static const String _prefDeviceId = 'shoproll_device_id';
  static const String _prefLastStoreCode = 'shoproll_last_store_code';
  static const String _prefLastUsername = 'shoproll_last_username';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String buildSyntheticEmail(String username, String storeCode) {
    final cleanUser = username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
    final cleanStore = storeCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '$cleanUser@$cleanStore.shoproll.app';
  }

  String buildSyntheticPassword(String pin) => 'pin_${pin.trim()}';

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_prefDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;

    final rand = Random.secure();
    final hex = List.generate(16, (_) => rand.nextInt(16).toRadixString(16)).join();
    final newId = 'dev_$hex';
    await prefs.setString(_prefDeviceId, newId);
    return newId;
  }

  String getDeviceLabel() => kIsWeb ? 'Mobile / Web Browser' : 'Mobile App';

  Future<dynamic> getSavedLoginHints() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'storeCode': prefs.getString(_prefLastStoreCode) ?? '',
      'username': prefs.getString(_prefLastUsername) ?? '',
    };
  }

  Future<void> _saveLoginHints(String storeCode, String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLastStoreCode, storeCode.trim().toUpperCase());
    await prefs.setString(_prefLastUsername, username.trim().toLowerCase());
  }

  Future<LoginResult> createStoreAndAdmin({
    required String setupKey,
    required String storeCode,
    required String storeName,
    required String address,
    required String ownerName,
    required String username,
    required String mobileNumber,
    required String pin,
  }) async {
    final cleanStoreCode = storeCode.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final cleanUsername = username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');

    if (cleanStoreCode.length < 3) {
      return const LoginResult(
        status: LoginOutcomeStatus.error,
        message: 'Store Code must be at least 3 letters/numbers (e.g., WEARWELL).',
      );
    }
    if (cleanUsername.length < 2) {
      return const LoginResult(
        status: LoginOutcomeStatus.error,
        message: 'Username must be at least 2 characters.',
      );
    }
    if (pin.trim().length < 4 || pin.trim().length > 6) {
      return const LoginResult(
        status: LoginOutcomeStatus.error,
        message: 'PIN must be 4 to 6 digits.',
      );
    }

    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: buildSyntheticEmail(cleanUsername, cleanStoreCode),
        password: buildSyntheticPassword(pin),
      );
      final uid = cred.user!.uid;
      final deviceId = await getOrCreateDeviceId();
      final todayStr = DateTime.now().toIso8601String().split('T').first;

      final store = StoreModel(
        storeId: cleanStoreCode,
        storeCode: cleanStoreCode,
        storeName: storeName.trim(),
        address: address.trim(),
        ownerName: ownerName.trim(),
        ownerUid: uid,
        contactNumber: mobileNumber.trim(),
      );

      final adminEmployee = EmployeeModel(
        uid: uid,
        storeId: cleanStoreCode,
        storeCode: cleanStoreCode,
        fullName: ownerName.trim(),
        username: cleanUsername,
        mobileNumber: mobileNumber.trim(),
        role: 'admin',
        joinDate: todayStr,
        boundDeviceId: deviceId,
        boundDeviceLabel: getDeviceLabel(),
      );

      await _db.collection('stores').doc(cleanStoreCode).set(
            store.toMap(setupKey: setupKey.trim()),
          );
      await _db.collection('users').doc(uid).set(adminEmployee.toMap());
      await _db
          .collection('stores')
          .doc(cleanStoreCode)
          .collection('shifts')
          .doc('default')
          .set({
        'shiftId': 'default',
        'name': 'Regular Store Shift',
        'startHour': 10,
        'startMinute': 0,
        'endHour': 21,
        'endMinute': 0,
        'dailyGraceMinutes': 10,
        'minHalfDayHours': 4.5,
        'minFullDayHours': 8.5,
      });

      await _saveLoginHints(cleanStoreCode, cleanUsername);
      return LoginResult(
        status: LoginOutcomeStatus.success,
        message: 'Store $cleanStoreCode created successfully!',
        employee: adminEmployee,
        store: store,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return const LoginResult(
          status: LoginOutcomeStatus.error,
          message: 'This Store Code + Username already exists. Try signing in instead.',
        );
      }
      return LoginResult(
        status: LoginOutcomeStatus.error,
        message: e.message ?? 'Authentication failed (${e.code}).',
      );
    } on FirebaseException catch (e) {
      await _auth.currentUser?.delete();
      if (e.code == 'permission-denied') {
        return const LoginResult(
          status: LoginOutcomeStatus.error,
          message: 'Invalid Master Owner Setup Key. Store creation denied.',
        );
      }
      return LoginResult(
        status: LoginOutcomeStatus.error,
        message: e.message ?? 'Database error (${e.code}).',
      );
    } catch (e) {
      return LoginResult(
        status: LoginOutcomeStatus.error,
        message: 'Unexpected error: $e',
      );
    }
  }

  Future<LoginResult> signIn({
    required String storeCode,
    required String username,
    required String pin,
  }) async {
    final cleanStoreCode = storeCode.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final cleanUsername = username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');

    if (cleanStoreCode.isEmpty || cleanUsername.isEmpty || pin.trim().isEmpty) {
      return const LoginResult(
        status: LoginOutcomeStatus.error,
        message: 'Please enter Store Code, Username, and PIN.',
      );
    }

    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: buildSyntheticEmail(cleanUsername, cleanStoreCode),
        password: buildSyntheticPassword(pin),
      );
      final uid = cred.user!.uid;

      final userSnap = await _db.collection('users').doc(uid).get();
      if (!userSnap.exists || userSnap.data() == null) {
        await _auth.signOut();
        return const LoginResult(
          status: LoginOutcomeStatus.error,
          message: 'Staff profile not found. Contact Store Admin.',
        );
      }

      final emp = EmployeeModel.fromMap(uid, userSnap.data()!);

      if (emp.status == 'separated') {
        await _auth.signOut();
        return const LoginResult(
          status: LoginOutcomeStatus.accountInactive,
          message: 'This account has been deactivated (Separated). Contact Store Admin.',
        );
      }
      if (emp.status == 'long_leave') {
        await _auth.signOut();
        return const LoginResult(
          status: LoginOutcomeStatus.accountInactive,
          message: 'Your account is paused while on Long Leave. Ask Admin to reactivate.',
        );
      }

      final storeSnap = await _db.collection('stores').doc(emp.storeId).get();
      if (!storeSnap.exists || storeSnap.data() == null) {
        await _auth.signOut();
        return const LoginResult(
          status: LoginOutcomeStatus.error,
          message: 'Store record missing. Contact Store Admin.',
        );
      }

      final store = StoreModel.fromMap(emp.storeId, storeSnap.data()!);
      final currentDeviceId = await getOrCreateDeviceId();

      if (emp.role != 'admin') {
        if (emp.boundDeviceId == null || emp.boundDeviceId!.isEmpty) {
          await _db.collection('users').doc(uid).update({
            'pendingDeviceId': currentDeviceId,
            'pendingDeviceLabel': getDeviceLabel(),
          });
          await _saveLoginHints(cleanStoreCode, cleanUsername);
          await _auth.signOut();
          return const LoginResult(
            status: LoginOutcomeStatus.pendingDeviceApproval,
            message:
                'Device registered for approval. Ask your Store Admin to approve & bind this phone.',
          );
        }

        if (emp.boundDeviceId != currentDeviceId) {
          await _auth.signOut();
          return const LoginResult(
            status: LoginOutcomeStatus.deviceMismatch,
            message:
                'Security Lock: Account is bound to another phone. Ask Admin to unbind old phone.',
          );
        }
      }

      await _saveLoginHints(cleanStoreCode, cleanUsername);
      return LoginResult(
        status: LoginOutcomeStatus.success,
        message: 'Welcome, ${emp.fullName}!',
        employee: emp,
        store: store,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-credential' ||
          e.code == 'user-not-found' ||
          e.code == 'wrong-password') {
        return const LoginResult(
          status: LoginOutcomeStatus.error,
          message: 'Invalid Store Code, Username, or PIN.',
        );
      }
      return LoginResult(
        status: LoginOutcomeStatus.error,
        message: e.message ?? 'Sign-in error (${e.code}).',
      );
    } catch (e) {
      return LoginResult(
        status: LoginOutcomeStatus.error,
        message: 'Login error: $e',
      );
    }
  }

  Future<String?> createStaffAccount({
    required EmployeeModel newEmployee,
    required String pin,
    double openingAdvanceAmount = 0.0,
    String openingAdvanceRemarks = '',
  }) async {
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'StaffCreator_${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: buildSyntheticEmail(newEmployee.username, newEmployee.storeCode),
        password: buildSyntheticPassword(pin),
      );
      final newUid = cred.user!.uid;

      final employeeToSave = EmployeeModel(
        uid: newUid,
        storeId: newEmployee.storeId,
        storeCode: newEmployee.storeCode,
        fullName: newEmployee.fullName,
        username: newEmployee.username,
        mobileNumber: newEmployee.mobileNumber,
        dateOfBirth: newEmployee.dateOfBirth,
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
        status: 'active',
        salaryHistory: [
          SalaryRevision(
            effectiveDate: newEmployee.joinDate,
            monthlyBaseSalary: newEmployee.monthlyBaseSalary,
            otHourlyRate: newEmployee.otHourlyRate,
            remarks: 'Initial Joining Salary',
          ),
        ],
      );

      await _db.collection('users').doc(newUid).set(employeeToSave.toMap());

      if (openingAdvanceAmount > 0) {
        final todayStr = DateTime.now().toIso8601String().split('T').first;
        await _db
            .collection('stores')
            .doc(newEmployee.storeId)
            .collection('transactions')
            .add({
          'uid': newUid,
          'employeeName': newEmployee.fullName,
          'type': 'advance',
          'amount': openingAdvanceAmount,
          'date': todayStr,
          'monthKey': todayStr.substring(0, 7),
          'remarks': openingAdvanceRemarks.trim().isEmpty
              ? 'Opening Advance Balance Carried Forward'
              : openingAdvanceRemarks.trim(),
          'loggedBy': _auth.currentUser?.uid ?? 'admin',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await secondaryAuth.signOut();
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return 'Username "${newEmployee.username}" is already taken in this store.';
      }
      return e.message ?? 'Could not create account (${e.code}).';
    } catch (e) {
      return 'Failed to create staff: $e';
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
