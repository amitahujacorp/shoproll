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

  String buildSyntheticPassword(String pin) {
    return 'pin_${pin.trim()}';
  }

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_prefDeviceId);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final rand = Random.secure();
    final code = List.generate(16, (_) => rand.nextInt(16).toRadixString(16)).join();
    final newId = 'dev_$code';
    await prefs.setString(_prefDeviceId, newId);
    return newId;
  }

  String getDeviceLabel() {
    if (kIsWeb) {
      return 'Mobile / Web Browser';
    }
    return 'Mobile App';
  }

  Future> getSavedLoginHints() async {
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
      final email = buildSyntheticEmail(cleanUsername, cleanStoreCode);
      final password = buildSyntheticPassword(pin);

      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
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

      // 1. Create store document (validated by setupKey in Firestore Rules)
      await _db.collection('stores').doc(cleanStoreCode).set(
            store.toMap(setupKey: setupKey.trim()),
          );

      // 2. Create admin user profile
      await _db.collection('users').doc(uid).set(adminEmployee.toMap());

      // 3. Create default shift (10:00 AM to 09:00 PM, 10m daily grace)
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
      // Clean up auth account if Firestore rejected the Master Owner Setup Key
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
      final email = buildSyntheticEmail(cleanUsername, cleanStoreCode);
      final password = buildSyntheticPassword(pin);

      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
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
          message: 'Your account is paused while on Long Leave. Ask Admin to reactivate upon return.',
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

      // Admins can sign in from any phone/PC without device lockouts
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
                'Device registered for approval. Ask your Store Admin to approve & bind
