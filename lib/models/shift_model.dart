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
    this.dailyGraceMinutes = 10,
    this.minHalfDayHours = 4.5,
    this.minFullDayHours = 8.5,
  });

  factory ShiftModel.fromMap(String id, Map<String, dynamic> map) {
    return ShiftModel(
      shiftId: id,
      name: (map['name'] ?? 'Regular Shift').toString(),
      startHour: _toInt(map['startHour'], 10).clamp(0, 23),
      startMinute: _toInt(map['startMinute'], 0).clamp(0, 59),
      endHour: _toInt(map['endHour'], 21).clamp(0, 23),
      endMinute: _toInt(map['endMinute'], 0).clamp(0, 59),
      dailyGraceMinutes: _toInt(map['dailyGraceMinutes'], 10).clamp(0, 120),
      minHalfDayHours: _toDouble(map['minHalfDayHours'], 4.5),
      minFullDayHours: _toDouble(map['minFullDayHours'], 8.5),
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

  String get formattedWindow {
    String fmt(int h, int m) {
      final period = h >= 12 ? 'PM' : 'AM';
      final hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      return '${hour12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
    }

    return '${fmt(startHour, startMinute)} – ${fmt(endHour, endMinute)}';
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
