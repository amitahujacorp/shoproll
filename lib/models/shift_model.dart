class ShiftModel {
  final String shiftId;
  final String name;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;
  final int dailyGraceMinutes;
  final double minHalfDayHours;
  final double minFullDayHours;

  const ShiftModel({
    required this.shiftId,
    required this.name,
    this.startHour = 10,
    this.startMinute = 0,
    this.endHour = 21,
    this.endMinute = 0,
    this.dailyGraceMinutes = 0,
    this.minHalfDayHours = 4.5,
    this.minFullDayHours = 9.5,
  });

  double get durationHours {
    final startMins = startHour * 60 + startMinute;
    int endMins = endHour * 60 + endMinute;
    if (endMins <= startMins) endMins += 24 * 60;
    return double.parse(((endMins - startMins) / 60.0).toStringAsFixed(2));
  }

  String get formattedWindow =>
      '${_fmt24(startHour, startMinute)} – ${_fmt24(endHour, endMinute)}';

  static String _fmt24(int h, int m) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  factory ShiftModel.fromMap(String id, Map<String, dynamic> map) {
    return ShiftModel(
      shiftId: id,
      name: (map['name'] ?? 'Regular Shift').toString(),
      startHour: _toInt(map['startHour'], 10),
      startMinute: _toInt(map['startMinute'], 0),
      endHour: _toInt(map['endHour'], 21),
      endMinute: _toInt(map['endMinute'], 0),
      dailyGraceMinutes: _toInt(map['dailyGraceMinutes'], 0),
      minHalfDayHours: _toDouble(map['minHalfDayHours'], 4.5),
      minFullDayHours: _toDouble(map['minFullDayHours'], 9.5),
    );
  }

  Map<String, dynamic> toMap() => {
        'shiftId': shiftId,
        'name': name.trim(),
        'startHour': startHour,
        'startMinute': startMinute,
        'endHour': endHour,
        'endMinute': endMinute,
        'dailyGraceMinutes': dailyGraceMinutes,
        'minHalfDayHours': minHalfDayHours,
        'minFullDayHours': minFullDayHours,
      };

  static int _toInt(dynamic val, int fallback) {
    if (val is num) return val.toInt();
    return int.tryParse(val?.toString() ?? '') ?? fallback;
  }

  static double _toDouble(dynamic val, double fallback) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? fallback;
  }
}
