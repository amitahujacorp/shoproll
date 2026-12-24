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
  final String payrollType; // 'monthly' | 'hourly'
  final String? pendingPayrollType; // 'monthly' | 'hourly'
  final String? pendingPayrollEffectiveMonth; // YYYY-MM (1st of next month)
  final String payrollDivisorMode; // 'fixed_30' | 'calendar_days' | 'working_days'
  final int defaultWeeklyPaidOffDay; // 1=Mon..7=Sun, 0=None
  final bool allowManagerTransactions;
  final bool allowManagerPunchEdits;

  const StoreModel({
    required this.storeId,
    required this.storeCode,
    required this.storeName,
    this.address = '',
    required this.ownerName,
    required this.ownerUid,
    this.contactNumber = '',
    this.latitude = 23.8388,
    this.longitude = 78.7378,
    this.geofenceRadiusMeters = 75.0,
    this.autoCloseHour = 22,
    this.autoCloseMinute = 0,
    this.otBufferMinutes = 30,
    this.defaultMonthlyGraceMinutes = 180,
    this.payrollType = 'monthly',
    this.pendingPayrollType,
    this.pendingPayrollEffectiveMonth,
    this.payrollDivisorMode = 'fixed_30',
    this.defaultWeeklyPaidOffDay = 7,
    this.allowManagerTransactions = true,
    this.allowManagerPunchEdits = true,
  });

  String effectivePayrollTypeForMonth(String monthKey) {
    if (pendingPayrollType != null &&
        pendingPayrollEffectiveMonth != null &&
        pendingPayrollEffectiveMonth!.isNotEmpty &&
        monthKey.compareTo(pendingPayrollEffectiveMonth!) >= 0) {
      return pendingPayrollType!;
    }
    return payrollType;
  }

  factory StoreModel.fromMap(String id, Map<String, dynamic> map) {
    return StoreModel(
      storeId: id,
      storeCode: (map['storeCode'] ?? '').toString().toUpperCase(),
      storeName: (map['storeName'] ?? 'Unnamed Store').toString(),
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
      payrollType: (map['payrollType'] ?? 'monthly').toString(),
      pendingPayrollType: map['pendingPayrollType']?.toString(),
      pendingPayrollEffectiveMonth:
          map['pendingPayrollEffectiveMonth']?.toString(),
      payrollDivisorMode:
          (map['payrollDivisorMode'] ?? 'fixed_30').toString(),
      defaultWeeklyPaidOffDay: _toInt(map['defaultWeeklyPaidOffDay'], 7),
      allowManagerTransactions: map['allowManagerTransactions'] ?? true,
      allowManagerPunchEdits: map['allowManagerPunchEdits'] ?? true,
    );
  }

  Map<String, dynamic> toMap({String? setupKey}) {
    final data = <String, dynamic>{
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
      'payrollType': payrollType,
      'pendingPayrollType': pendingPayrollType,
      'pendingPayrollEffectiveMonth': pendingPayrollEffectiveMonth,
      'payrollDivisorMode': payrollDivisorMode,
      'defaultWeeklyPaidOffDay': defaultWeeklyPaidOffDay,
      'allowManagerTransactions': allowManagerTransactions,
      'allowManagerPunchEdits': allowManagerPunchEdits,
    };
    if (setupKey != null && setupKey.isNotEmpty) {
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
