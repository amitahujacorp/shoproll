import 'package:flutter/material.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/locale_service.dart';
import '../services/store_service.dart';
import '../widgets/holiday_calendar_card.dart';

class StoreSettingsSheets {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);

  static String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  static Future<TimeOfDay?> _pickTime24(BuildContext ctx, TimeOfDay initial) {
    return showTimePicker(
      context: ctx,
      initialTime: initial,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }

  static void showHolidayCalendar({
    required BuildContext context,
    required StoreModel store,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.55,
        maxChildSize: 0.95,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.event_note_rounded, color: _teal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr('Holidays & Custom Store Hours',
                          'छुट्टियां और विशेष समय'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: _navy,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollCtrl,
                  child: HolidayCalendarCard(store: store),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void showShiftEditor({
    required BuildContext context,
    required StoreModel store,
    required StoreService storeService,
    required ShiftModel? existing,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final nameCtrl =
        TextEditingController(text: existing?.name ?? 'Morning / Floor Shift');
    int startH = existing?.startHour ?? 10;
    int startM = existing?.startMinute ?? 0;
    int endH = existing?.endHour ?? 21;
    int endM = existing?.endMinute ?? 0;
    final graceCtrl = TextEditingController(
      text: (existing?.dailyGraceMinutes ?? 0).toString(),
    );
    final fullHrsCtrl = TextEditingController(
      text: (existing?.minFullDayHours ?? 9.5).toString(),
    );
    final halfHrsCtrl = TextEditingController(
      text: (existing?.minHalfDayHours ?? 4.5).toString(),
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final startMins = startH * 60 + startM;
          int endMins = endH * 60 + endM;
          if (endMins <= startMins) endMins += 24 * 60;
          final autoHours =
              double.parse(((endMins - startMins) / 60.0).toStringAsFixed(2));

          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    existing == null
                        ? _tr('Add New Shift', 'नई शिफ़्ट जोड़ें')
                        : _tr('Edit Shift', 'शिफ़्ट बदलें'),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: _tr('Shift Name', 'शिफ़्ट का नाम'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _pickTime24(
                              ctx,
                              TimeOfDay(hour: startH, minute: startM),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                startH = picked.hour;
                                startM = picked.minute;
                              });
                            }
                          },
                          child: Text(
                            'Start: ${startH.toString().padLeft(2, '0')}:${startM.toString().padLeft(2, '0')}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _pickTime24(
                              ctx,
                              TimeOfDay(hour: endH, minute: endM),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                endH = picked.hour;
                                endM = picked.minute;
                              });
                            }
                          },
                          child: Text(
                            'End: ${endH.toString().padLeft(2, '0')}:${endM.toString().padLeft(2, '0')}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Window Duration: ${autoHours.toStringAsFixed(2)} hrs',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: fullHrsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Full Day Min (h)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: halfHrsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Half Day Min (h)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: graceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Morning Grace (mins)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(_tr('Cancel', 'रद्द करें')),
              ),
              FilledButton(
                onPressed: () async {
                  final id = existing?.shiftId ??
                      'shift_${DateTime.now().millisecondsSinceEpoch}';
                  final shift = ShiftModel(
                    shiftId: id,
                    name: nameCtrl.text.trim().isEmpty
                        ? 'Store Shift'
                        : nameCtrl.text.trim(),
                    startHour: startH,
                    startMinute: startM,
                    endHour: endH,
                    endMinute: endM,
                    dailyGraceMinutes:
                        (int.tryParse(graceCtrl.text) ?? 0).clamp(0, 120),
                    minFullDayHours: (double.tryParse(fullHrsCtrl.text) ?? 9.5)
                        .clamp(1.0, 24.0),
                    minHalfDayHours: (double.tryParse(halfHrsCtrl.text) ?? 4.5)
                        .clamp(0.5, 24.0),
                  );
                  await storeService.saveShift(store.storeId, shift);
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  onToast(_tr('Shift saved!', 'शिफ़्ट सेव हो गई!'));
                },
                child: Text(_tr('Save Shift', 'शिफ़्ट सेव करें')),
              ),
            ],
          );
        },
      ),
    );
  }

  static void showResetConfirm({
    required BuildContext context,
    required StoreModel store,
    required StoreService storeService,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final confirmCtrl = TextEditingController();
    bool deleteTestUsers = true;
    bool resetting = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(_tr('Reset Store Data for Fresh Launch?',
              'नए आरंभ के लिए डेटा रीसेट करें?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tr(
                  'This permanently clears all attendance punches, advances/bonuses, shop timing overrides, and locked payroll snapshots.',
                  'इससे सभी हाज़िरी, एडवांस, समय बदलाव और लॉक पेरोल हमेशा के लिए मिट जाएंगे।',
                ),
                style: const TextStyle(fontSize: 13),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteTestUsers,
                title: Text(
                  _tr('Also delete all TEST staff accounts',
                      'सभी TEST स्टाफ़ खाते भी हटाएं'),
                  style: const TextStyle(fontSize: 13),
                ),
                onChanged: (v) =>
                    setDialogState(() => deleteTestUsers = v ?? true),
              ),
              TextField(
                controller: confirmCtrl,
                onChanged: (_) => setDialogState(() {}),
                decoration: InputDecoration(
                  labelText: _tr('Type RESET to confirm', 'पुष्टि के लिए RESET लिखें'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(_tr('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: (confirmCtrl.text.trim() != 'RESET' || resetting)
                  ? null
                  : () async {
                      setDialogState(() => resetting = true);
                      await storeService.resetStoreDataForGoLive(
                        storeId: store.storeId,
                        deleteTestUsers: deleteTestUsers,
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      onToast(
                        _tr('All test data cleared! Store is ready for Day 1.',
                            'टेस्ट डेटा साफ़ हो गया! स्टोर तैयार है।'),
                      );
                    },
              child: Text(
                  resetting ? _tr('Resetting...', 'रीसेट...') : _tr('Wipe & Start Fresh', 'मिटाएं और शुरू करें')),
            ),
          ],
        ),
      ),
    );
  }
}
