class StoreModel {
  final String storeId;
  final String storeCode;
  final String storeName;
  final String address;
  final String ownerName;
  final String ownerUid;
  final String contactNumber;
  final double latitude;
  final double longitude;
  final double geofenceRadiusMeters;
  final int autoCloseHour;
  final int autoCloseMinute;
  final int otBufferMinutes;
  final int defaultMonthlyGraceMinutes;
  final int minDaysForFullGracePool;
  final bool deductExcessGraceOnLock;
  final bool punctualityRewardEnabled;
  final String punctualityRewardMode; // 'none' | 'grace_minutes' | 'inr_per_day'
  final int punctualityStreakDays;
  final double punctualityRewardValue;
  final double extraPayMultiplier;
  final String payrollDivisorMode; // 'fixed_30' | 'calendar_days' | 'working_days'
  final int defaultWeeklyPaidOffDay; // 1=Mon..7=Sun, 0=None
  final bool allowManagerTransactions;
  final bool allowManagerPunchEdits;
  final bool requireOvertimeApproval;
  final bool showEarningsToEmployees;
  final bool allowManagerOthersPayroll;

  const StoreModel({
    required this.storeId,
    required this.storeCode,
    required this.storeName,
    this.address = '',
    this.ownerName = '',
    this.ownerUid = '',
    this.contactNumber = '',
    this.latitude = 23.8388,
    this.longitude = 78.7378,
    this.geofenceRadiusMeters = 75.0,
    this.autoCloseHour = 22,
    this.autoCloseMinute = 0,
    this.otBufferMinutes = 30,
    this.defaultMonthlyGraceMinutes = 180,
    this.minDaysForFullGracePool = 22,
    this.deductExcessGraceOnLock = true,
    this.punctualityRewardEnabled = false,
    this.punctualityRewardMode = 'none',
    this.punctualityStreakDays = 7,
    this.punctualityRewardValue = 30.0,
    this.extraPayMultiplier = 1.0,
    this.payrollDivisorMode = 'fixed_30',
    this.defaultWeeklyPaidOffDay = 7,
    this.allowManagerTransactions = true,
    this.allowManagerPunchEdits = true,
    this.requireOvertimeApproval = true,
    this.showEarningsToEmployees = true,
    this.allowManagerOthersPayroll = false,
  });

  factory StoreModel.fromMap(String id, Map<String, dynamic> map) {
    final enabled = map['punctualityRewardEnabled'] == true;
    final rawMode = (map['punctualityRewardMode'] ?? 'none').toString();
    final mode = enabled
        ? (rawMode == 'grace_minutes' || rawMode == 'inr_per_day'
            ? rawMode
            : 'grace_minutes')
        : 'none';

    return StoreModel(
      storeId: id,
      storeCode: (map['storeCode'] ?? '').toString().toUpperCase(),
      storeName: (map['storeName'] ?? 'My Store').toString(),
      address: (map['address'] ?? '').toString(),
      ownerName: (map['ownerName'] ?? '').toString(),
      ownerUid: (map['ownerUid'] ?? '').toString(),
      contactNumber: (map['contactNumber'] ?? '').toString(),
      latitude: _toDouble(map['latitude'], 23.8388),
      longitude: _toDouble(map['longitude'], 78.7378),
      geofenceRadiusMeters: _toDouble(map['geofenceRadiusMeters'], 75.0),
      autoCloseHour: _toInt(map['autoCloseHour'], 22),
      autoCloseMinute: _toInt(map['autoCloseMinute'], 0),
      otBufferMinutes: _toInt(map['otBufferMinutes'], 30),
      defaultMonthlyGraceMinutes:
          _toInt(map['defaultMonthlyGraceMinutes'], 180),
      minDaysForFullGracePool:
          _toInt(map['minDaysForFullGracePool'], 22).clamp(1, 31),
      deductExcessGraceOnLock: map['deductExcessGraceOnLock'] != false,
      punctualityRewardEnabled: enabled,
      punctualityRewardMode: mode,
      punctualityStreakDays:
          _toInt(map['punctualityStreakDays'], 7).clamp(1, 31),
      punctualityRewardValue:
          _toDouble(map['punctualityRewardValue'], 30.0).clamp(0.0, 100000.0),
      extraPayMultiplier: _toDouble(map['extraPayMultiplier'], 1.0),
      payrollDivisorMode: (map['payrollDivisorMode'] ?? 'fixed_30').toString(),
      defaultWeeklyPaidOffDay: _toInt(map['defaultWeeklyPaidOffDay'], 7),
      allowManagerTransactions: map['allowManagerTransactions'] != false,
      allowManagerPunchEdits: map['allowManagerPunchEdits'] != false,
      requireOvertimeApproval: map['requireOvertimeApproval'] != false,
      showEarningsToEmployees: map['showEarningsToEmployees'] != false,
      allowManagerOthersPayroll: map['allowManagerOthersPayroll'] == true,
    );
  }

  Map<String, dynamic> toMap({String? setupKey}) {
    final data = <String, dynamic>{
      'storeId': storeId,
      'storeCode': storeCode.trim().toUpperCase(),
      'storeName': storeName.trim(),
      'address': address.trim(),
      'ownerName': ownerName.trim(),
      'ownerUid': ownerUid,
      'contactNumber': contactNumber.trim(),
      'latitude': latitude,
      'longitude': longitude,
      'geofenceRadiusMeters': geofenceRadiusMeters,
      'autoCloseHour': autoCloseHour,
      'autoCloseMinute': autoCloseMinute,
      'otBufferMinutes': otBufferMinutes,
      'defaultMonthlyGraceMinutes': defaultMonthlyGraceMinutes,
      'minDaysForFullGracePool': minDaysForFullGracePool,
      'deductExcessGraceOnLock': deductExcessGraceOnLock,
      'punctualityRewardEnabled': punctualityRewardEnabled,
      'punctualityRewardMode': punctualityRewardMode,
      'punctualityStreakDays': punctualityStreakDays,
      'punctualityRewardValue': punctualityRewardValue,
      'payrollType': 'monthly',
      'extraPayMultiplier': extraPayMultiplier,
      'payrollDivisorMode': payrollDivisorMode,
      'defaultWeeklyPaidOffDay': defaultWeeklyPaidOffDay,
      'allowManagerTransactions': allowManagerTransactions,
      'allowManagerPunchEdits': allowManagerPunchEdits,
      'requireOvertimeApproval': requireOvertimeApproval,
      'showEarningsToEmployees': showEarningsToEmployees,
      'allowManagerOthersPayroll': allowManagerOthersPayroll,
    };
    if (setupKey != null) {
      data['setupKey'] = setupKey;
    }
    return data;
  }

  static int _toInt(dynamic val, int fallback) {
    if (val is num) return val.toInt();
    return int.tryParse(val?.toString() ?? '') ?? fallback;
  }

  static double _toDouble(dynamic val, double fallback) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? fallback;
  }
}
