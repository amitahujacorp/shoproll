import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/locale_service.dart';
import '../services/store_service.dart';
import 'holiday_calendar_card.dart';

class StoreSettingsSheets {
  static const Color _teal = Color(0xFF0B5E58);

  static String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  static Future<void> showHolidayCalendar({
    required BuildContext context,
    required StoreModel store,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _tr('Holidays & Custom Store Hours',
                          'छुट्टियां और विशेष समय'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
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

  static Future<void> showShiftEditor({
    required BuildContext context,
    required StoreModel store,
    required StoreService storeService,
    required ShiftModel? existing,
    required void Function(String msg, {bool isError}) onToast,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    int startH = existing?.startHour ?? 10;
    int startM = existing?.startMinute ?? 0;
    int endH = existing?.endHour ?? 21;
    int endM = existing?.endMinute ?? 0;
    final fullHrsCtrl = TextEditingController(
      text: (existing?.minFullDayHours ?? 9.5).toString(),
    );
    final halfHrsCtrl = TextEditingController(
      text: (existing?.minHalfDayHours ?? 4.5).toString(),
    );
    final graceCtrl = TextEditingController(
      text: (existing?.dailyGraceMinutes ?? 15).toString(),
    );
    bool saving = false;

    String fmt(int h, int m) =>
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? _tr('Add Store Shift', 'नई शिफ़्ट जोड़ें')
                : _tr('Edit Shift', 'शिफ़्ट बदलें'),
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(hour: startH, minute: startM),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child ?? const SizedBox.shrink(),
                            ),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              startH = picked.hour;
                              startM = picked.minute;
                            });
                          }
                        },
                        child: Text('Start: ${fmt(startH, startM)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(hour: endH, minute: endM),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child ?? const SizedBox.shrink(),
                            ),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              endH = picked.hour;
                              endM = picked.minute;
                            });
                          }
                        },
                        child: Text('End: ${fmt(endH, endM)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: fullHrsCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: _tr('Min Full Hrs', 'न्यूनतम फुल घंटे'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: halfHrsCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: _tr('Min Half Hrs', 'न्यूनतम हाफ़ घंटे'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: graceCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: _tr('Daily Grace (mins)', 'दैनिक ग्रेस (मिनट)'),
                    border: const OutlineInputBorder(),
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
              style: FilledButton.styleFrom(backgroundColor: _teal),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) return;
                      setDialogState(() => saving = true);
                      final shift = ShiftModel(
                        shiftId: existing?.shiftId ?? '',
                        name: name,
                        startHour: startH,
                        startMinute: startM,
                        endHour: endH,
                        endMinute: endM,
                        minFullDayHours:
                            double.tryParse(fullHrsCtrl.text) ?? 9.5,
                        minHalfDayHours:
                            double.tryParse(halfHrsCtrl.text) ?? 4.5,
                        dailyGraceMinutes: int.tryParse(graceCtrl.text) ?? 15,
                      );
                      await storeService.upsertShift(store.storeId, shift);
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      onToast(
                        existing == null
                            ? _tr('Added shift "$name".', 'शिफ़्ट "$name" जुड़ी।')
                            : _tr('Updated shift "$name".',
                                'शिफ़्ट "$name" अपडेट हुई।'),
                      );
                    },
              child: Text(saving
                  ? _tr('Saving...', 'सेव हो रहा है...')
                  : _tr('Save Shift', 'सेव करें')),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showResetConfirm({
    required BuildContext context,
    required StoreModel store,
    required StoreService storeService,
    required void Function(String msg, {bool isError}) onToast,
  }) async {
    final confirmCtrl = TextEditingController();
    bool resetting = false;

    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final matches = confirmCtrl.text.trim().toUpperCase() ==
              store.storeCode.toUpperCase();
          return AlertDialog(
            title: Text(_tr('Reset Test Data?', 'टेस्ट डेटा मिटाएं?')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _tr(
                    'This deletes test attendance, transactions, and snapshots for ${store.storeName}. Type ${store.storeCode} to confirm.',
                    'यह ${store.storeName} का टेस्ट डेटा मिटा देगा। पुष्टि के लिए ${store.storeCode} लिखें।',
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: store.storeCode,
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
                onPressed: (!matches || resetting)
                    ? null
                    : () async {
                        setDialogState(() => resetting = true);
                        try {
                          await storeService.resetStoreTestData(store.storeId);
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          onToast(_tr('Test data reset complete.',
                              'टेस्ट डेटा रीसेट हो गया।'));
                        } catch (e) {
                          setDialogState(() => resetting = false);
                          onToast('Reset failed: $e', isError: true);
                        }
                      },
                child: Text(resetting
                    ? _tr('Resetting...', 'मिटा रहा है...')
                    : _tr('Reset Data', 'डेटा मिटाएं')),
              ),
            ],
          );
        },
      ),
    );
  }
}
