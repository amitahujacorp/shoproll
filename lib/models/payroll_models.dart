import 'package:cloud_firestore/cloud_firestore.dart';

class StaffTransactionModel {
  final String txId;
  final String storeId;
  final String uid;
  final String employeeName;
  final String type; // 'advance' | 'bonus' | 'deduction'
  final double amount;
  final String date; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final String remarks;
  final String loggedBy;

  const StaffTransactionModel({
    required this.txId,
    required this.storeId,
    required this.uid,
    required this.employeeName,
    required this.type,
    required this.amount,
    required this.date,
    required this.monthKey,
    this.remarks = '',
    this.loggedBy = '',
  });

  factory StaffTransactionModel.fromMap(String id, Map<String, dynamic> map) {
    return StaffTransactionModel(
      txId: id,
      storeId: (map['storeId'] ?? '').toString(),
      uid: (map['uid'] ?? '').toString(),
      employeeName: (map['employeeName'] ?? '').toString(),
      type: (map['type'] ?? 'advance').toString(),
      amount: _toDouble(map['amount'], 0.0),
      date: (map['date'] ?? '').toString(),
      monthKey: (map['monthKey'] ?? '').toString(),
      remarks: (map['remarks'] ?? '').toString(),
      loggedBy: (map['loggedBy'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'txId': txId,
        'storeId': storeId,
        'uid': uid,
        'employeeName': employeeName,
        'type': type,
        'amount': amount,
        'date': date,
        'monthKey': monthKey,
        'remarks': remarks.trim(),
        'loggedBy': loggedBy,
        'createdAt': FieldValue.serverTimestamp(),
      };

  static double _toDouble(dynamic val, double fallback) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? fallback;
  }
}

class MonthlyPayslipSummary {
  final String uid;
  final String employeeName;
  final String username;
  final String role;
  final bool isTestAccount;
  final String monthKey; // YYYY-MM
  final String payrollModeUsed; // 'monthly' | 'hourly'
  final double monthlyBaseSalary;
  final int divisorDays;
  final double perDayRate;
  final double hourlyBaseRate;
  final double otHourlyRate;
  final int presentDays;
  final int halfDays;
  final int paidOffDays;
  final int approvedLeaveDays;
  final int absentDays;
  final double payableDays;
  final double totalNetWorkedHours;
  final double shopOverrideCreditedHours;
  final double weeklyOffExtraHours;
  final int missingPunchOutCount;
  final int totalLateMinutes;
  final int totalEarlyLeaveMinutes;
  final int graceMinutesAllowed;
  final int chargeableShortfallMinutes;
  final int totalOvertimeMinutes;
  final double earnedBasePay;
  final double weeklyOffExtraPay;
  final double overtimePay;
  final double bonusTotal;
  final double shortfallPenalty;
  final double advanceTotal;
  final double deductionTotal;
  final double netPayable;
  final bool isLockedSnapshot;

  const MonthlyPayslipSummary({
    required this.uid,
    required this.employeeName,
    required this.username,
    required this.role,
    required this.isTestAccount,
    required this.monthKey,
    required this.payrollModeUsed,
    required this.monthlyBaseSalary,
    required this.divisorDays,
    required this.perDayRate,
    required this.hourlyBaseRate,
    required this.otHourlyRate,
    required this.presentDays,
    required this.halfDays,
    required this.paidOffDays,
    required this.approvedLeaveDays,
    required this.absentDays,
    required this.payableDays,
    required this.totalNetWorkedHours,
    required this.shopOverrideCreditedHours,
    required this.weeklyOffExtraHours,
    required this.missingPunchOutCount,
    required this.totalLateMinutes,
    this.totalEarlyLeaveMinutes = 0,
    required this.graceMinutesAllowed,
    required this.chargeableShortfallMinutes,
    required this.totalOvertimeMinutes,
    required this.earnedBasePay,
    required this.weeklyOffExtraPay,
    required this.overtimePay,
    required this.bonusTotal,
    required this.shortfallPenalty,
    required this.advanceTotal,
    required this.deductionTotal,
    required this.netPayable,
    this.isLockedSnapshot = false,
  });

  int get totalShortfallMinutes => totalLateMinutes + totalEarlyLeaveMinutes;
  double get grossEarnings =>
      earnedBasePay + weeklyOffExtraPay + overtimePay + bonusTotal;
  double get totalDeductions =>
      shortfallPenalty + advanceTotal + deductionTotal;

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'employeeName': employeeName,
        'username': username,
        'role': role,
        'isTestAccount': isTestAccount,
        'monthKey': monthKey,
        'payrollModeUsed': payrollModeUsed,
        'monthlyBaseSalary': monthlyBaseSalary,
        'divisorDays': divisorDays,
        'perDayRate': perDayRate,
        'hourlyBaseRate': hourlyBaseRate,
        'otHourlyRate': otHourlyRate,
        'presentDays': presentDays,
        'halfDays': halfDays,
        'paidOffDays': paidOffDays,
        'approvedLeaveDays': approvedLeaveDays,
        'absentDays': absentDays,
        'payableDays': payableDays,
        'totalNetWorkedHours': totalNetWorkedHours,
        'shopOverrideCreditedHours': shopOverrideCreditedHours,
        'weeklyOffExtraHours': weeklyOffExtraHours,
        'missingPunchOutCount': missingPunchOutCount,
        'totalLateMinutes': totalLateMinutes,
        'totalEarlyLeaveMinutes': totalEarlyLeaveMinutes,
        'graceMinutesAllowed': graceMinutesAllowed,
        'chargeableShortfallMinutes': chargeableShortfallMinutes,
        'totalOvertimeMinutes': totalOvertimeMinutes,
        'earnedBasePay': earnedBasePay,
        'weeklyOffExtraPay': weeklyOffExtraPay,
        'overtimePay': overtimePay,
        'bonusTotal': bonusTotal,
        'shortfallPenalty': shortfallPenalty,
        'advanceTotal': advanceTotal,
        'deductionTotal': deductionTotal,
        'netPayable': netPayable,
        'isLockedSnapshot': true,
      };

  factory MonthlyPayslipSummary.fromMap(Map<String, dynamic> map) {
    int toInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    double toDbl(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('$v') ?? 0.0;

    return MonthlyPayslipSummary(
      uid: (map['uid'] ?? '').toString(),
      employeeName: (map['employeeName'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      role: (map['role'] ?? 'employee').toString(),
      isTestAccount: map['isTestAccount'] == true,
      monthKey: (map['monthKey'] ?? '').toString(),
      payrollModeUsed: (map['payrollModeUsed'] ?? 'monthly').toString(),
      monthlyBaseSalary: toDbl(map['monthlyBaseSalary']),
      divisorDays: toInt(map['divisorDays']),
      perDayRate: toDbl(map['perDayRate']),
      hourlyBaseRate: toDbl(map['hourlyBaseRate']),
      otHourlyRate: toDbl(map['otHourlyRate']),
      presentDays: toInt(map['presentDays']),
      halfDays: toInt(map['halfDays']),
      paidOffDays: toInt(map['paidOffDays']),
      approvedLeaveDays: toInt(map['approvedLeaveDays']),
      absentDays: toInt(map['absentDays']),
      payableDays: toDbl(map['payableDays']),
      totalNetWorkedHours: toDbl(map['totalNetWorkedHours']),
      shopOverrideCreditedHours: toDbl(map['shopOverrideCreditedHours']),
      weeklyOffExtraHours: toDbl(map['weeklyOffExtraHours']),
      missingPunchOutCount: toInt(map['missingPunchOutCount']),
      totalLateMinutes: toInt(map['totalLateMinutes']),
      totalEarlyLeaveMinutes: toInt(map['totalEarlyLeaveMinutes']),
      graceMinutesAllowed: toInt(map['graceMinutesAllowed']),
      chargeableShortfallMinutes: toInt(
          map['chargeableShortfallMinutes'] ?? map['chargeableLateMinutes']),
      totalOvertimeMinutes: toInt(map['totalOvertimeMinutes']),
      earnedBasePay: toDbl(map['earnedBasePay']),
      weeklyOffExtraPay: toDbl(map['weeklyOffExtraPay']),
      overtimePay: toDbl(map['overtimePay']),
      bonusTotal: toDbl(map['bonusTotal']),
      shortfallPenalty:
          toDbl(map['shortfallPenalty'] ?? map['latePenalty']),
      advanceTotal: toDbl(map['advanceTotal']),
      deductionTotal: toDbl(map['deductionTotal']),
      netPayable: toDbl(map['netPayable']),
      isLockedSnapshot: true,
    );
  }
}
