import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/employee_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
import '../services/payroll_service.dart';

class PayrollTransactionDialog {
  static String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  static void show({
    required BuildContext context,
    required StoreModel store,
    required EmployeeModel currentUser,
    required PayrollService payrollService,
    required String monthKey,
    required List<EmployeeModel> employees,
    EmployeeModel? preselected,
    double? suggestedRoundOff,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    if (employees.isEmpty) return;

    EmployeeModel selectedEmp = preselected ?? employees.first;
    String txType = suggestedRoundOff != null ? 'adjustment' : 'advance';
    final amountCtrl = TextEditingController(
      text: suggestedRoundOff != null
          ? suggestedRoundOff.toStringAsFixed(0)
          : '',
    );
    final remarksCtrl = TextEditingController(
      text: suggestedRoundOff != null ? 'Month-end payout round-off' : '',
    );
    final todayStr = AttendanceService.formatDateKey(DateTime.now());
    final dateCtrl = TextEditingController(
      text: monthKey == todayStr.substring(0, 7) ? todayStr : '$monthKey-28',
    );
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Expanded(
                child: Text(
                  _tr('Add Advance / Bonus / Adjust',
                      'एडवांस / बोनस / समायोजन जोड़ें'),
                  style: const TextStyle(fontSize: 16),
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
                DropdownButtonFormField<String>(
                  value: selectedEmp.uid,
                  decoration: InputDecoration(
                    labelText: _tr('Employee', 'कर्मचारी'),
                    border: const OutlineInputBorder(),
                  ),
                  items: employees
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.uid,
                          child: Text('${e.fullName} (@${e.username})'),
                        ),
                      )
                      .toList(),
                  onChanged: (uid) {
                    if (uid == null) return;
                    setDialogState(() {
                      selectedEmp = employees.firstWhere((e) => e.uid == uid);
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: txType,
                  decoration: InputDecoration(
                    labelText: _tr('Entry Type', 'प्रविष्टि प्रकार'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                        value: 'advance',
                        child: Text(_tr('Advance (-)', 'एडवांस (-)'))),
                    DropdownMenuItem(
                        value: 'bonus',
                        child: Text(_tr('Bonus (+)', 'बोनस (+)'))),
                    DropdownMenuItem(
                        value: 'deduction',
                        child: Text(_tr('Deduction (-)', 'कटौती (-)'))),
                    DropdownMenuItem(
                      value: 'adjustment',
                      child:
                          Text(_tr('Adjustment (+ or -)', 'समायोजन (+ या -)')),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => txType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*')),
                  ],
                  decoration: InputDecoration(
                    labelText: _tr('Amount (₹)', 'राशि (₹)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('Date (YYYY-MM-DD)', 'तारीख (YYYY-MM-DD)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('Remarks (Optional)', 'टिप्पणी (वैकल्पिक)'),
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
              onPressed: saving
                  ? null
                  : () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                      if (amt == 0.0) {
                        onToast(
                          _tr('Enter a non-zero amount.',
                              'शून्य से अधिक राशि दर्ज करें।'),
                          isError: true,
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      await payrollService.addTransaction(
                        store: store,
                        employee: selectedEmp,
                        type: txType,
                        amount: amt,
                        dateKey: dateCtrl.text.trim(),
                        remarks: remarksCtrl.text.trim(),
                        loggedBy: currentUser.username,
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      onToast(
                        _tr('Saved entry for ${selectedEmp.fullName}.',
                            '${selectedEmp.fullName} के लिए एंट्री सेव हुई।'),
                      );
                    },
              child: Text(saving
                  ? _tr('Saving...', 'सेव हो रहा है...')
                  : _tr('Save Entry', 'सेव करें')),
            ),
          ],
        ),
      ),
    );
  }
}
