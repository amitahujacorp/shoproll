import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/store_model.dart';
import '../services/payroll_service.dart';

class HolidayCalendarCard extends StatefulWidget {
  final StoreModel store;

  const HolidayCalendarCard({super.key, required this.store});

  @override
  State<HolidayCalendarCard> createState() => _HolidayCalendarCardState();
}

class _DayOverrideEntry {
  final String dateKey;
  final String monthKey;
  final String type;
  final String reason;
  final bool hasLateOpen;
  final int? actualOpenHour;
  final int? actualOpenMinute;
  final bool hasCustomClose;
  final int? actualCloseHour;
  final int? actualCloseMinute;

  const _DayOverrideEntry({
    required this.dateKey,
    required this.monthKey,
    required this.type,
    required this.reason,
    required this.hasLateOpen,
    required this.actualOpenHour,
    required this.actualOpenMinute,
    required this.hasCustomClose,
    required this.actualCloseHour,
    required this.actualCloseMinute,
  });

  factory _DayOverrideEntry.fromMap(String id, Map<String, dynamic> data) {
    return _DayOverrideEntry(
      dateKey: (data['dateKey'] ?? id).toString(),
      monthKey: (data['monthKey'] ?? id.substring(0, 7)).toString(),
      type: (data['type'] ?? 'holiday').toString(),
      reason: (data['reason'] ?? '').toString(),
      hasLateOpen: data['hasLateOpen'] == true,
      actualOpenHour: (data['actualOpenHour'] as num?)?.toInt(),
      actualOpenMinute: (data['actualOpenMinute'] as num?)?.toInt(),
      hasCustomClose: data['hasCustomClose'] == true,
      actualCloseHour: (data['actualCloseHour'] as num?)?.toInt(),
      actualCloseMinute: (data['actualCloseMinute'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() => {
        'dateKey': dateKey,
        'monthKey': monthKey,
        'type': type,
        'reason': reason,
        'hasLateOpen': hasLateOpen,
        'actualOpenHour': actualOpenHour,
        'actualOpenMinute': actualOpenMinute,
        'hasCustomClose': hasCustomClose,
        'actualCloseHour': actualCloseHour,
        'actualCloseMinute': actualCloseMinute,
      };
}

class _HolidayCalendarCardState extends State<HolidayCalendarCard> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  String _dateKey(int year, int month, int day) {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  CollectionReference _overridesCollection() {
    return _db
        .collection('stores')
        .doc(widget.store.storeId)
        .collection('day_overrides');
  }

  DocumentReference _overrideDoc(String dateKey) {
    return _overridesCollection().doc(dateKey);
  }

  Stream _streamOverrides(String monthKey) {
    return _overridesCollection()
        .where('monthKey', isEqualTo: monthKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final map = <String, _DayOverrideEntry>{};
      for (final d in snap.docs) {
        final raw = d.data();
        if (raw is Map<String, dynamic>) {
          map[d.id] = _DayOverrideEntry.fromMap(d.id, raw);
        } else if (raw is Map) {
          map[d.id] = _DayOverrideEntry.fromMap(
            d.id,
            Map<String, dynamic>.from(raw),
          );
        }
      }
      return map;
    });
  }

  Future<void> _editDay(String dateKey, _DayOverrideEntry? existing) async {
    String selectedType = existing?.type ?? 'holiday';
    final reasonCtrl = TextEditingController(text: existing?.reason ?? '');
    int openH = existing?.actualOpenHour ?? 10;
    final int openM = existing?.actualOpenMinute ?? 0;
    int closeH = existing?.actualCloseHour ?? 21;
    final int closeM = existing?.actualCloseMinute ?? 0;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Store Override • $dateKey'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedType,
                  decoration: const InputDecoration(
                    labelText: 'Day Type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'holiday',
                      child: Text('Paid Holiday (Auto-Paid)'),
                    ),
                    DropdownMenuItem(
                      value: 'custom_timing',
                      child: Text('Custom Open / Close Timing'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Reason (e.g. Holi, Diwali, Inventory)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (selectedType == 'custom_timing') ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: '$openH',
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Open Hr (0-23)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              openH = (int.tryParse(v) ?? 10).clamp(0, 23),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          initialValue: '$closeH',
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Close Hr (0-23)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              closeH = (int.tryParse(v) ?? 21).clamp(0, 23),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await _overrideDoc(dateKey).delete();
                  if (ctx.mounted) Navigator.of(ctx).pop(false);
                },
                child: const Text('Clear'),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final isCustom = selectedType == 'custom_timing';
      final entry = _DayOverrideEntry(
        dateKey: dateKey,
        monthKey: dateKey.substring(0, 7),
        type: selectedType,
        reason: reasonCtrl.text.trim(),
        hasLateOpen: isCustom,
        actualOpenHour: isCustom ? openH : null,
        actualOpenMinute: isCustom ? openM : null,
        hasCustomClose: isCustom,
        actualCloseHour: isCustom ? closeH : null,
        actualCloseMinute: isCustom ? closeM : null,
      );
      await _overrideDoc(dateKey).set(entry.toMap());
    }

    reasonCtrl.dispose();
  }

  Widget _legendPill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_month);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: _teal.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: StreamBuilder(
        stream: _streamOverrides(monthKey),
        builder: (context, snap) {
          final rawData = snap.data;
          final overrides = rawData is Map
              ? rawData.cast<String, _DayOverrideEntry>()
              : const <String, _DayOverrideEntry>{};
          final holidayCount =
              overrides.values.where((e) => e.type == 'holiday').length;
          final timingCount =
              overrides.values.where((e) => e.type == 'custom_timing').length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_teal, _navy],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded,
                          color: Colors.white),
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month - 1);
                      }),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'Calendar • $monthKey',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$holidayCount Paid Holidays • $timingCount Custom Hours',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded,
                          color: Colors.white),
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month + 1);
                      }),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _legendPill(
                          'Paid Holiday',
                          const Color(0xFFDCFCE7),
                          const Color(0xFF15803D),
                        ),
                        _legendPill(
                          'Custom Hours',
                          const Color(0xFFFEF3C7),
                          const Color(0xFF92400E),
                        ),
                        _legendPill(
                          'Regular Day',
                          const Color(0xFFF1F5F4),
                          const Color(0xFF475569),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Text('M',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: _navy)),
                        Text('T',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: _navy)),
                        Text('W',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: _navy)),
                        Text('T',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: _navy)),
                        Text('F',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: _navy)),
                        Text('S',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: _navy)),
                        Text('S',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB91C1C))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: (firstWeekday - 1) + daysInMonth,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                        childAspectRatio: 1.15,
                      ),
                      itemBuilder: (context, idx) {
                        if (idx < firstWeekday - 1) {
                          return const SizedBox.shrink();
                        }
                        final day = idx - (firstWeekday - 2);
                        final key = _dateKey(_month.year, _month.month, day);
                        final ov = overrides[key];
                        final isHoliday = ov?.type == 'holiday';
                        final isTiming = ov?.type == 'custom_timing';

                        Color bg = const Color(0xFFF6F9F8);
                        Color fg = Colors.black87;
                        Color border = _surfaceBorder;
                        if (isHoliday) {
                          bg = const Color(0xFFDCFCE7);
                          fg = const Color(0xFF15803D);
                          border = const Color(0xFF86EFAC);
                        } else if (isTiming) {
                          bg = const Color(0xFFFEF3C7);
                          fg = const Color(0xFF92400E);
                          border = const Color(0xFFFCD34D);
                        }

                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _editDay(key, ov),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              '$day',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Tap any date to mark a Paid Holiday or Custom Open/Close timing.',
                      style: TextStyle(fontSize: 11.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
