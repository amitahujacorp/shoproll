import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/payroll_models.dart';
import '../models/store_model.dart';
import '../services/payroll_service.dart';

class HolidayCalendarCard extends StatefulWidget {
  final StoreModel store;

  const HolidayCalendarCard({super.key, required this.store});

  @override
  State<HolidayCalendarCard> createState() => _HolidayCalendarCardState();
}

class _HolidayCalendarCardState extends State<HolidayCalendarCard> {
  final PayrollService _payrollService = PayrollService();
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  String _dateKey(int year, int month, int day) {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  CollectionReference> _overridesCol() => _db
      .collection('stores')
      .doc(widget.store.storeId)
      .collection('day_overrides');

  Future<void> _editDay(String dateKey, ShopDayOverrideModel? existing) async {
    String selectedType = existing?.type ?? 'holiday';
    final reasonCtrl = TextEditingController(text: existing?.reason ?? '');
    int openH = existing?.actualOpenHour ?? 10;
    int openM = existing?.actualOpenMinute ?? 0;
    int closeH = existing?.actualCloseHour ?? 21;
    int closeM = existing?.actualCloseMinute ?? 0;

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
                  await _overridesCol().doc(dateKey).delete();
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
      final model = ShopDayOverrideModel(
        dateKey: dateKey,
        monthKey: dateKey.substring(0, 7),
        type: selectedType,
        reason: reasonCtrl.text.trim(),
        hasLateOpen: selectedType == 'custom_timing',
        actualOpenHour: selectedType == 'custom_timing' ? openH : null,
        actualOpenMinute: selectedType == 'custom_timing' ? openM : null,
        hasCustomClose: selectedType == 'custom_timing',
        actualCloseHour: selectedType == 'custom_timing' ? closeH : null,
        actualCloseMinute: selectedType == 'custom_timing' ? closeM : null,
      );
      await _overridesCol().doc(dateKey).set(model.toMap());
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_month);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: StreamBuilder<DayOverrideMap>(
          stream: _payrollService.streamMonthlyDayOverrides(
            widget.store.storeId,
            monthKey,
          ),
          builder: (context, snap) {
            final overrides =
                snap.data ?? const <String, ShopDayOverrideModel>{};

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month - 1);
                      }),
                    ),
                    Expanded(
                      child: Text(
                        'Holiday & Timing Calendar ($monthKey)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month + 1);
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text('M', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('T', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('W', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('T', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('F', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('S', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('S', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: (firstWeekday - 1) + daysInMonth,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.15,
                  ),
                  itemBuilder: (context, idx) {
                    if (idx < firstWeekday - 1) return const SizedBox.shrink();
                    final day = idx - (firstWeekday - 2);
                    final key = _dateKey(_month.year, _month.month, day);
                    final ov = overrides[key];
                    final isHoliday = ov?.type == 'holiday';
                    final isTiming = ov?.type == 'custom_timing';

                    Color bg = const Color(0xFFF6F9F8);
                    Color fg = Colors.black87;
                    if (isHoliday) {
                      bg = const Color(0xFFDCFCE7);
                      fg = const Color(0xFF15803D);
                    } else if (isTiming) {
                      bg = const Color(0xFFFEF3C7);
                      fg = const Color(0xFF92400E);
                    }

                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _editDay(key, ov),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFDCE5E2)),
                        ),
                        child: Text(
                          '$day',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tap any date to mark a Paid Holiday (green) or Custom Open/Close (amber).',
                  style: TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
