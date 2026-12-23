class SalaryRevision {
  final String effectiveDate; // YYYY-MM-DD
  final double monthlyBaseSalary;
  final double otHourlyRate;
  final String remarks;

  const SalaryRevision({
    required this.effectiveDate,
    required this.monthlyBaseSalary,
    this.otHourlyRate = 0.0,
    this.remarks = '',
  });

  factory SalaryRevision.fromMap(Map<String, dynamic> map) {
    return SalaryRevision(
      effectiveDate: (map['effectiveDate'] ?? '2026-01-01').toString(),
      monthlyBaseSalary: _toDouble(map['monthlyBaseSalary'], 0.0),
      otHourlyRate: _toDouble(map['otHourlyRate'], 0.0),
      remarks: (map['remarks'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'effectiveDate': effectiveDate,
        'monthlyBaseSalary': monthlyBaseSalary,
        'otHourlyRate': otHourlyRate,
        'remarks': remarks,
      };

  static double _toDouble(dynamic val, double fallback) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? fallback;
  }
}

class EmployeeModel {
  final String uid;
  final String storeId;
  final String storeCode;
  final String fullName;
  final String username;
  final String mobileNumber;
  final String? dateOfBirth; // YYYY-MM-DD or null
  final String role; // 'admin' | 'manager' | 'employee'
  final bool isTestAccount;
  final String shiftId;
  final String joinDate; // YYYY-MM-DD
  final int weeklyPaidOffDay; // 1=Mon .. 7=Sun, 0=None
  final double monthlyBaseSalary;
  final int? payrollDivisorOverride;
  final double otHourlyRate;
  final String otRateMode; // 'fixed' | '1.0x' | '1.5x'
  final double extraPayDayMultiplier; // 1.0 or 1.5
  final int monthlyGraceMinutes;
  final String punchMode; // 'personal_phone' | 'counter_only'
  final String? boundDeviceId;
  final String? boundDeviceLabel;
  final String? pendingDeviceId;
  final String? pendingDeviceLabel;
  final String status; // 'active' | 'long_leave' | 'separated'
  final String? leaveStartDate;
  final String? leaveEndDate;
  final String? lastWorkingDate;
  final int compOffBalance;
  final List<SalaryRevision> salaryHistory;

  const EmployeeModel({
    required this.uid,
    required this.storeId,
    required this.storeCode,
    required this.fullName,
    required this.username,
    this.mobileNumber = '',
    this.dateOfBirth,
    this.role = 'employee',
    this.isTestAccount = false,
    this.shiftId = 'default',
    required this.joinDate,
    this.weeklyPaidOffDay = 7,
    this.monthlyBaseSalary = 0.0,
    this.payrollDivisorOverride,
    this.otHourlyRate = 0.0,
    this.otRateMode = 'fixed',
    this.extraPayDayMultiplier = 1.0,
    this.monthlyGraceMinutes = 180,
    this.punchMode = 'personal_phone',
    this.boundDeviceId,
    this.boundDeviceLabel,
    this.pendingDeviceId,
    this.pendingDeviceLabel,
    this.status = 'active',
    this.leaveStartDate,
    this.leaveEndDate,
    this.lastWorkingDate,
    this.compOffBalance = 0,
    this.salaryHistory = const [],
  });

  factory EmployeeModel.fromMap(String uid, Map<String, dynamic> map) {
    final rawHistory = map['salaryHistory'];
    final parsedHistory = <SalaryRevision>[];
    if (rawHistory is List) {
      for (final item in rawHistory) {
        if (item is Map<String, dynamic>) {
          parsedHistory.add(SalaryRevision.fromMap(item));
        } else if (item is Map) {
          parsedHistory.add(SalaryRevision.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }

    return EmployeeModel(
      uid: uid,
      storeId: (map['storeId'] ?? '').toString(),
      storeCode: (map['storeCode'] ?? '').toString().toUpperCase(),
      fullName: (map['fullName'] ?? 'Staff').toString(),
      username: (map['username'] ?? '').toString().toLowerCase(),
      mobileNumber: (map['mobileNumber'] ?? '').toString(),
      dateOfBirth: map['dateOfBirth']?.toString(),
      role: (map['role'] ?? 'employee').toString(),
      isTestAccount: map['isTestAccount'] == true,
      shiftId: (map['shiftId'] ?? 'default').toString(),
      joinDate: (map['joinDate'] ?? '2026-01-01').toString(),
      weeklyPaidOffDay: _toInt(map['weeklyPaidOffDay'], 7).clamp(0, 7),
      monthlyBaseSalary: _toDouble(map['monthlyBaseSalary'], 0.0),
      payrollDivisorOverride: map['payrollDivisorOverride'] != null
          ? _toInt(map['payrollDivisorOverride'], 30)
          : null,
      otHourlyRate: _toDouble(map['otHourlyRate'], 0.0),
      otRateMode: (map['otRateMode'] ?? 'fixed').toString(),
      extraPayDayMultiplier: _toDouble(map['extraPayDayMultiplier'], 1.0),
      monthlyGraceMinutes: _toInt(map['monthlyGraceMinutes'], 180).clamp(0, 1440),
      punchMode: (map['punchMode'] ?? 'personal_phone').toString(),
      boundDeviceId: map['boundDeviceId']?.toString(),
      boundDeviceLabel: map['boundDeviceLabel']?.toString(),
      pendingDeviceId: map['pendingDeviceId']?.toString(),
      pendingDeviceLabel: map['pendingDeviceLabel']?.toString(),
      status: (map['status'] ?? 'active').toString(),
      leaveStartDate: map['leaveStartDate']?.toString(),
      leaveEndDate: map['leaveEndDate']?.toString(),
      lastWorkingDate: map['lastWorkingDate']?.toString(),
      compOffBalance: _toInt(map['compOffBalance'], 0),
      salaryHistory: parsedHistory,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'storeId': storeId,
      'storeCode': storeCode.trim().toUpperCase(),
      'fullName': fullName.trim(),
      'username': username.trim().toLowerCase(),
      'mobileNumber': mobileNumber.trim(),
      'dateOfBirth': dateOfBirth,
      'role': role,
      'isTestAccount': isTestAccount,
      'shiftId': shiftId,
      'joinDate': joinDate,
      'weeklyPaidOffDay': weeklyPaidOffDay,
      'monthlyBaseSalary': monthlyBaseSalary,
      'payrollDivisorOverride': payrollDivisorOverride,
      'otHourlyRate': otHourlyRate,
      'otRateMode': otRateMode,
      'extraPayDayMultiplier': extraPayDayMultiplier,
      'monthlyGraceMinutes': monthlyGraceMinutes,
      'punchMode': punchMode,
      'boundDeviceId': boundDeviceId,
      'boundDeviceLabel': boundDeviceLabel,
      'pendingDeviceId': pendingDeviceId,
      'pendingDeviceLabel': pendingDeviceLabel,
      'status': status,
      'leaveStartDate': leaveStartDate,
      'leaveEndDate': leaveEndDate,
      'lastWorkingDate': lastWorkingDate,
      'compOffBalance': compOffBalance,
      'salaryHistory': salaryHistory.map((e) => e.toMap()).toList(),
    };
  }

  static double _toDouble(dynamic val, double fallback) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? fallback;
  }

  static int _toInt(dynamic val, int fallback) {
    if (val is num) return val.toInt();
    return int.tryParse(val?.toString() ?? '') ?? fallback;
  }
}
