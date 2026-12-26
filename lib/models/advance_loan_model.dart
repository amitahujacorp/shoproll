import 'package:cloud_firestore/cloud_firestore.dart';

class AdvanceLoanModel {
  final String loanId;
  final String storeId;
  final String uid;
  final String employeeName;
  final String username;
  final double principalAmount; // Cumulative principal disbursed (initial + top-ups)
  final double annualInterestRate; // Default annual % (Admin-editable anytime)
  final double defaultMonthlyRecovery;
  final String issueDate; // YYYY-MM-DD
  final String issueMonthKey; // YYYY-MM
  final String reason;
  final String status; // 'active' | 'paused' | 'closed'

  const AdvanceLoanModel({
    required this.loanId,
    required this.storeId,
    required this.uid,
    required this.employeeName,
    required this.username,
    required this.principalAmount,
    this.annualInterestRate = 0.0,
    this.defaultMonthlyRecovery = 0.0,
    required this.issueDate,
    required this.issueMonthKey,
    this.reason = '',
    this.status = 'active',
  });

  factory AdvanceLoanModel.fromDoc(DocumentSnapshot doc) {
    final d = (doc.data() as Map<String, dynamic>?) ?? const <String, dynamic>{};
    return AdvanceLoanModel(
      loanId: doc.id,
      storeId: (d['storeId'] ?? '') as String,
      uid: (d['uid'] ?? '') as String,
      employeeName: (d['employeeName'] ?? '') as String,
      username: (d['username'] ?? '') as String,
      principalAmount: ((d['principalAmount'] ?? 0) as num).toDouble(),
      annualInterestRate: ((d['annualInterestRate'] ?? 0) as num).toDouble(),
      defaultMonthlyRecovery:
          ((d['defaultMonthlyRecovery'] ?? 0) as num).toDouble(),
      issueDate: (d['issueDate'] ?? '') as String,
      issueMonthKey: (d['issueMonthKey'] ?? '') as String,
      reason: (d['reason'] ?? '') as String,
      status: (d['status'] ?? 'active') as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'storeId': storeId,
      'uid': uid,
      'employeeName': employeeName,
      'username': username,
      'principalAmount': principalAmount,
      'annualInterestRate': annualInterestRate,
      'defaultMonthlyRecovery': defaultMonthlyRecovery,
      'issueDate': issueDate,
      'issueMonthKey': issueMonthKey,
      'reason': reason,
      'status': status,
    };
  }
}

class LoanMonthEntry {
  final String entryId; // '${loanId}_$monthKey'
  final String loanId;
  final String storeId;
  final String uid;
  final String monthKey; // YYYY-MM
  final double openingBalance;
  final double topUpAdded; // Extra loan amount taken in this month
  final double recoveryDeducted; // Deducted from this month's salary
  final double cashRepaid; // Optional direct cash/UPI payment
  final double waiverAmount; // Admin-forgiven amount (e.g., final settlement discount)
  final double interestRateApplied; // Annual % used for this month (0 if skipped)
  final bool interestSkipped; // True if Admin waived/skipped interest this month
  final double interestCharged;
  final double closingBalance;
  final String remarks;
  final bool isLocked;

  const LoanMonthEntry({
    required this.entryId,
    required this.loanId,
    required this.storeId,
    required this.uid,
    required this.monthKey,
    required this.openingBalance,
    this.topUpAdded = 0.0,
    required this.recoveryDeducted,
    this.cashRepaid = 0.0,
    this.waiverAmount = 0.0,
    this.interestRateApplied = 0.0,
    this.interestSkipped = false,
    required this.interestCharged,
    required this.closingBalance,
    this.remarks = '',
    this.isLocked = false,
  });

  /// Reducing-balance calculation:
  /// Interest applies ONLY to remaining balance after top-ups, salary deduction, cash, and Admin waiver.
  static LoanMonthEntry compute({
    required String loanId,
    required String storeId,
    required String uid,
    required String monthKey,
    required double openingBalance,
    double topUpAdded = 0.0,
    required double recoveryDeducted,
    double cashRepaid = 0.0,
    double waiverAmount = 0.0,
    required double annualInterestRate,
    required bool skipInterest,
    String remarks = '',
    bool isLocked = false,
  }) {
    final safeOpening = openingBalance < 0 ? 0.0 : openingBalance;
    final safeTopUp = topUpAdded < 0 ? 0.0 : topUpAdded;
    final grossAvailable = safeOpening + safeTopUp;

    final clampedRecovery = recoveryDeducted.clamp(0.0, grossAvailable);
    final afterRecovery =
        (grossAvailable - clampedRecovery).clamp(0.0, double.infinity);

    final clampedCash = cashRepaid.clamp(0.0, afterRecovery);
    final afterCash =
        (afterRecovery - clampedCash).clamp(0.0, double.infinity);

    final clampedWaiver = waiverAmount.clamp(0.0, afterCash);
    final balanceBeforeInterest =
        (afterCash - clampedWaiver).clamp(0.0, double.infinity);

    final effectiveRate =
        (skipInterest || annualInterestRate <= 0 || balanceBeforeInterest <= 0)
            ? 0.0
            : annualInterestRate;

    final rawInterest =
        balanceBeforeInterest * (effectiveRate / 100.0) / 12.0;
    final roundedInterest = double.parse(rawInterest.toStringAsFixed(0));
    final closing = balanceBeforeInterest + roundedInterest;

    return LoanMonthEntry(
      entryId: '${loanId}_$monthKey',
      loanId: loanId,
      storeId: storeId,
      uid: uid,
      monthKey: monthKey,
      openingBalance: safeOpening,
      topUpAdded: safeTopUp,
      recoveryDeducted: clampedRecovery,
      cashRepaid: clampedCash,
      waiverAmount: clampedWaiver,
      interestRateApplied: effectiveRate,
      interestSkipped: skipInterest,
      interestCharged: roundedInterest,
      closingBalance: closing,
      remarks: remarks,
      isLocked: isLocked,
    );
  }

  factory LoanMonthEntry.fromDoc(DocumentSnapshot doc) {
    final d = (doc.data() as Map<String, dynamic>?) ?? const <String, dynamic>{};
    return LoanMonthEntry(
      entryId: doc.id,
      loanId: (d['loanId'] ?? '') as String,
      storeId: (d['storeId'] ?? '') as String,
      uid: (d['uid'] ?? '') as String,
      monthKey: (d['monthKey'] ?? '') as String,
      openingBalance: ((d['openingBalance'] ?? 0) as num).toDouble(),
      topUpAdded: ((d['topUpAdded'] ?? 0) as num).toDouble(),
      recoveryDeducted: ((d['recoveryDeducted'] ?? 0) as num).toDouble(),
      cashRepaid: ((d['cashRepaid'] ?? 0) as num).toDouble(),
      waiverAmount: ((d['waiverAmount'] ?? 0) as num).toDouble(),
      interestRateApplied:
          ((d['interestRateApplied'] ?? 0) as num).toDouble(),
      interestSkipped: (d['interestSkipped'] ?? false) as bool,
      interestCharged: ((d['interestCharged'] ?? 0) as num).toDouble(),
      closingBalance: ((d['closingBalance'] ?? 0) as num).toDouble(),
      remarks: (d['remarks'] ?? '') as String,
      isLocked: (d['isLocked'] ?? false) as bool,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'loanId': loanId,
      'storeId': storeId,
      'uid': uid,
      'monthKey': monthKey,
      'openingBalance': openingBalance,
      'topUpAdded': topUpAdded,
      'recoveryDeducted': recoveryDeducted,
      'cashRepaid': cashRepaid,
      'waiverAmount': waiverAmount,
      'interestRateApplied': interestRateApplied,
      'interestSkipped': interestSkipped,
      'interestCharged': interestCharged,
      'closingBalance': closingBalance,
      'remarks': remarks,
      'isLocked': isLocked,
    };
  }
}
