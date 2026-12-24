class SalaryRevision {
  final String effectiveDate;
  final double monthlyBaseSalary;
  final double otHourlyRate;
  final String remarks;

  const SalaryRevision({
    required this.effectiveDate,
    required this.monthlyBaseSalary,
    required this.otHourlyRate,
    this.remarks = '',
  });

  factory SalaryRevision.fromMap(Map<String, dynamic> map) {
    return SalaryRevision(
      effectiveDate: (map['effectiveDate'] ?? '').toString(),
      monthlyBaseSalary: (map['monthlyBaseSalary'] ?? 0).toDouble(),
      otHourlyRate: (map['otHourlyRate'] ?? 0).toDouble(),
      remarks: (map['remarks'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'effectiveDate': effectiveDate,
      'monthlyBaseSalary': monthlyBaseSalary,
      'otHourlyRate': otHourlyRate,
      'remarks': remarks,
    };
  }
}

class EmployeeModel {
  final String uid;
  final String storeId;
  final String storeCode;
  final String fullName;
  final String username;
  final String mobileNumber;
  final String? dateOfBirth;
  final String? photoBase64;
  final String role; // 'admin' | 'manager' | 'employee'
  final bool isTestAccount;
  final String shiftId;
  final String joinDate;
  final int weeklyPaidOffDay; // 1=Mon..7=Sun, 0=None
  final double monthlyBaseSalary;
  final String? payrollTypeOverride; // null/'store_default' | 'monthly' | 'hourly'
  final int? payrollDivisorOverride;
  final double otHourlyRate;
  final String otRateMode; // 'auto' | 'manual'
  final double extraPayDayMultiplier;
  final int monthlyGraceMinutes;
  final String punchMode; // 'geofence' | 'anywhere'
  final String? boundDeviceId;
  final String? boundDeviceLabel;
  final String? pendingDeviceId;
  final String? pendingDeviceLabel;
  final String status; // 'active' | 'long_leave' | 'separated'
  final String? leaveStartDate;
  final String? leaveEndDate;
  final String? lastWorkingDate;
  final double compOffBalance;
  final String? customAuthSecret;
  final List<SalaryRevision> salaryHistory;

  const EmployeeModel({
    required this.uid,
    required this.storeId,
    required this.storeCode,
    required this.fullName,
    required this.username,
    this.mobileNumber = '',
    this.dateOfBirth,
    this.photoBase64,
    this.role = 'employee',
    this.isTestAccount = false,
    this.shiftId = 'default',
    this.joinDate = '',
    this.weeklyPaidOffDay = 7,
    this.monthlyBaseSalary = 0.0,
    this.payrollTypeOverride,
    this.payrollDivisorOverride,
    this.otHourlyRate = 0.0,
    this.otRateMode = 'auto',
    this.extraPayDayMultiplier = 1.0,
    this.monthlyGraceMinutes = 180,
    this.punchMode = 'geofence',
    this.boundDeviceId,
    this.boundDeviceLabel,
    this.pendingDeviceId,
    this.pendingDeviceLabel,
    this.status = 'active',
    this.leaveStartDate,
    this.leaveEndDate,
    this.lastWorkingDate,
    this.compOffBalance = 0.0,
    this.customAuthSecret,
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
          parsedHistory.add(
            SalaryRevision.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return EmployeeModel(
      uid: uid,
      storeId: (map['storeId'] ?? '').toString(),
      storeCode: (map['storeCode'] ?? '').toString(),
      fullName: (map['fullName'] ?? '').toString(),
      username: (map['username'] ?? '').toString().trim().toLowerCase(),
      mobileNumber: (map['mobileNumber'] ?? '').toString(),
      dateOfBirth: map['dateOfBirth']?.toString(),
      photoBase64: map['photoBase64']?.toString(),
      role: (map['role'] ?? 'employee').toString(),
      isTestAccount: map['isTestAccount'] == true,
      shiftId: (map['shiftId'] ?? 'default').toString(),
      joinDate: (map['joinDate'] ?? '').toString(),
      weeklyPaidOffDay: (map['weeklyPaidOffDay'] ?? 7) is int
          ? map['weeklyPaidOffDay'] as int
          : int.tryParse(map['weeklyPaidOffDay'].toString()) ?? 7,
      monthlyBaseSalary: (map['monthlyBaseSalary'] ?? 0).toDouble(),
      payrollTypeOverride: map['payrollTypeOverride']?.toString(),
      payrollDivisorOverride: map['payrollDivisorOverride'] != null
          ? int.tryParse(map['payrollDivisorOverride'].toString())
          : null,
      otHourlyRate: (map['otHourlyRate'] ?? 0).toDouble(),
      otRateMode: (map['otRateMode'] ?? 'auto').toString(),
      extraPayDayMultiplier: (map['extraPayDayMultiplier'] ?? 1.0).toDouble(),
      monthlyGraceMinutes: (map['monthlyGraceMinutes'] ?? 180) is int
          ? map['monthlyGraceMinutes'] as int
          : int.tryParse(map['monthlyGraceMinutes'].toString()) ?? 180,
      punchMode: (map['punchMode'] ?? 'geofence').toString(),
      boundDeviceId: map['boundDeviceId']?.toString(),
      boundDeviceLabel: map['boundDeviceLabel']?.toString(),
      pendingDeviceId: map['pendingDeviceId']?.toString(),
      pendingDeviceLabel: map['pendingDeviceLabel']?.toString(),
      status: (map['status'] ?? 'active').toString(),
      leaveStartDate: map['leaveStartDate']?.toString(),
      leaveEndDate: map['leaveEndDate']?.toString(),
      lastWorkingDate: map['lastWorkingDate']?.toString(),
      compOffBalance: (map['compOffBalance'] ?? 0).toDouble(),
      customAuthSecret: map['customAuthSecret']?.toString(),
      salaryHistory: parsedHistory,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'storeId': storeId,
      'storeCode': storeCode,
      'fullName': fullName,
      'username': username.trim().toLowerCase(),
      'mobileNumber': mobileNumber,
      'dateOfBirth': dateOfBirth,
      'photoBase64': photoBase64,
      'role': role,
      'isTestAccount': isTestAccount,
      'shiftId': shiftId,
      'joinDate': joinDate,
      'weeklyPaidOffDay': weeklyPaidOffDay,
      'monthlyBaseSalary': monthlyBaseSalary,
      'payrollTypeOverride': payrollTypeOverride,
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
      'customAuthSecret': customAuthSecret,
      'salaryHistory': salaryHistory.map((e) => e.toMap()).toList(),
    };
  }
}
