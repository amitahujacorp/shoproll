import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/advance_loan_model.dart';
import '../models/employee_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
import '../services/payroll_service.dart';

class PayrollTransactionDialog {
  static const Color _teal = Color(0xFF0B5E58);

  static String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  static void _showModeHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          _tr('Salary Entry vs. Loan / Top-Up', 'वेतन एंट्री बनाम लोन / टॉप-अप'),
          style: const TextStyle(fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                '• Salary Entry: Affects only this month\'s payslip (same-month advance, bonus, deduction, or adjustment).',
                '• वेतन एंट्री: केवल इसी माह की पर्ची पर असर (एडवांस, बोनस, कटौती या समायोजन)।',
              ),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              _tr(
                '• Loan / Top-Up: Creates or adds to a multi-month loan balance. Principal is NOT deducted from this month\'s salary; only the monthly EMI set in Loan Ledger is.',
                '• लोन / टॉप-अप: कई महीनों का खाता। मूलधन इस माह के वेतन से नहीं कटता; केवल लोन लेज़र की EMI कटती है।',
              ),
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _teal),
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(_tr('Got it', 'ठीक है')),
          ),
        ],
      ),
    );
  }

  static void show({
    required BuildContext context,
    required StoreModel store,
    required EmployeeModel currentUser,
    required PayrollService payrollService,
    required String monthKey,
    required List<EmployeeModel> employees,
    List<AdvanceLoanModel> storeLoans = const <AdvanceLoanModel>[],
    EmployeeModel? preselected,
    double? suggestedRoundOff,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    if (employees.isEmpty) return;

    EmployeeModel selectedEmp = preselected ?? employees.first;
    bool isLoanMode = false;
    String txType = suggestedRoundOff != null ? 'adjustment' : 'advance';

    AdvanceLoanModel? activeLoanFor(String uid) {
      for (final l in storeLoans) {
        if (l.uid == uid && l.status != 'closed') return l;
      }
      return null;
    }

    final initialLoan = activeLoanFor(selectedEmp.uid);
    final amountCtrl = TextEditingController(
      text: suggestedRoundOff != null
          ? suggestedRoundOff.toStringAsFixed(0)
          : '',
    );
    final rateCtrl = TextEditingController(
      text: initialLoan != null
          ? initialLoan.annualInterestRate.toStringAsFixed(1)
          : '12',
    );
    final recoveryCtrl = TextEditingController(
      text: initialLoan != null && initialLoan.defaultMonthlyRecovery > 0
          ? initialLoan.defaultMonthlyRecovery.toStringAsFixed(0)
          : '2000',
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
        builder: (ctx, setDialogState) {
          final activeLoan = activeLoanFor(selectedEmp.uid);

          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    isLoanMode
                        ? _tr('Loan / Top-Up', 'लोन / टॉप-अप')
                        : _tr('Advance / Bonus / Adjust',
                            'एडवांस / बोनस / समायोजन'),
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                IconButton(
                  tooltip: _tr('How these modes differ', 'अंतर समझें'),
                  icon: const Icon(Icons.help_outline_rounded, size: 20),
                  onPressed: () => _showModeHelp(ctx),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: _teal,
                        selectedForegroundColor: Colors.white,
                        foregroundColor: const Color(0xFF1E3A5F),
                        side: const BorderSide(color: Color(0xFFBFD3CE)),
                      ),
                      segments: [
                        ButtonSegment<bool>(
                          value: false,
                          label: Text(_tr('Salary Entry', 'वेतन एंट्री')),
                          icon: const Icon(Icons.receipt_long_outlined,
                              size: 16),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text(_tr('Loan / Top-Up', 'लोन')),
                          icon: const Icon(Icons.account_balance_wallet_outlined,
                              size: 16),
                        ),
                      ],
                      selected: {isLoanMode},
                      onSelectionChanged: (s) {
                        setDialogState(() => isLoanMode = s.first);
                      },
                    ),
                    const SizedBox(height: 12),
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
                          selectedEmp =
                              employees.firstWhere((e) => e.uid == uid);
                          final loan = activeLoanFor(uid);
                          if (loan != null) {
                            rateCtrl.text =
                                loan.annualInterestRate.toStringAsFixed(1);
                            if (loan.defaultMonthlyRecovery > 0) {
                              recoveryCtrl.text = loan.defaultMonthlyRecovery
                                  .toStringAsFixed(0);
                            }
                          }
                        });
                      },
                    ),
                    if (!isLoanMode) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: txType,
                        decoration: InputDecoration(
                          labelText: _tr('Entry Type', 'प्रविष्टि प्रकार'),
                          helperText: _tr(
                            'Applied directly to $monthKey net payout.',
                            'सीधे $monthKey के वेतन में जुड़ेगा/घटेगा।',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'advance',
                            child: Text(_tr('Same-Month Advance (-)',
                                'इसी महीने का एडवांस (-)')),
                          ),
                          DropdownMenuItem(
                              value: 'bonus',
                              child: Text(_tr('Bonus (+)', 'बोनस (+)'))),
                          DropdownMenuItem(
                              value: 'deduction',
                              child: Text(_tr('Deduction (-)', 'कटौती (-)'))),
                          DropdownMenuItem(
                            value: 'adjustment',
                            child: Text(
                                _tr('Adjustment (+ or -)', 'समायोजन (+ या -)')),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setDialogState(() => txType = v);
                        },
                      ),
                    ],
                    if (isLoanMode && activeLoan != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4F1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFB7DFD7)),
                        ),
                        child: Text(
                          _tr(
                            'Active loan exists (Principal ₹${activeLoan.principalAmount.toStringAsFixed(0)}). Entered amount adds as a Top-Up—not deducted from this month\'s salary.',
                            'सक्रिय लोन मौजूद (मूलधन ₹${activeLoan.principalAmount.toStringAsFixed(0)})। यह टॉप-अप में जुड़ेगा, इस माह के वेतन से नहीं कटेगा।',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _teal,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'^-?\d*\.?\d*')),
                      ],
                      decoration: InputDecoration(
                        labelText: isLoanMode && activeLoan != null
                            ? _tr('Top-Up Amount (₹)', 'टॉप-अप राशि (₹)')
                            : _tr('Amount (₹)', 'राशि (₹)'),
                        helperText: isLoanMode
                            ? _tr(
                                'Disbursed to staff; recovered via monthly EMI.',
                                'स्टाफ़ को दी गई राशि; मासिक EMI से वसूली।',
                              )
                            : _tr(
                                'Use negative for adjustment reductions.',
                                'घटाने के लिए ऋण ( - ) लिखें।',
                              ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (isLoanMode) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: rateCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText:
                                    _tr('Interest % p.a.', 'ब्याज % सालाना'),
                                helperText: _tr('0 = free', '0 = बिना ब्याज'),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: recoveryCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: InputDecoration(
                                labelText:
                                    _tr('Default EMI (₹)', 'मासिक कटौती (₹)'),
                                helperText:
                                    _tr('Editable monthly', 'हर माह बदलें'),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: dateCtrl,
                      decoration: InputDecoration(
                        labelText:
                            _tr('Date (YYYY-MM-DD)', 'तारीख (YYYY-MM-DD)'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: remarksCtrl,
                      decoration: InputDecoration(
                        labelText: _tr('Remarks / Reason', 'कारण / टिप्पणी'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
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
                        final amt =
                            double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                        if (amt == 0.0) {
                          onToast(
                            _tr('Enter a non-zero amount.',
                                'शून्य से अधिक राशि दर्ज करें।'),
                            isError: true,
                          );
                          return;
                        }
                        setDialogState(() => saving = true);
                        final dateKey = dateCtrl.text.trim().length >= 7
                            ? dateCtrl.text.trim()
                            : '$monthKey-28';

                        if (isLoanMode) {
                          if (amt < 0) {
                            setDialogState(() => saving = false);
                            onToast(
                              _tr('Loan amount must be positive.',
                                  'लोन राशि धनात्मक होनी चाहिए।'),
                              isError: true,
                            );
                            return;
                          }
                          final rate = (double.tryParse(rateCtrl.text.trim()) ??
                                  0.0)
                              .clamp(0.0, 100.0);
                          final recovery =
                              double.tryParse(recoveryCtrl.text.trim()) ?? 0.0;
                          await payrollService.createOrTopUpLoan(
                            store: store,
                            employee: selectedEmp,
                            amount: amt,
                            annualInterestRate: rate,
                            defaultMonthlyRecovery: recovery,
                            dateKey: dateKey,
                            reason: remarksCtrl.text.trim(),
                            loggedBy: currentUser.username,
                            existingActiveLoan: activeLoan,
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          onToast(
                            activeLoan != null
                                ? _tr(
                                    'Added ₹${amt.toStringAsFixed(0)} loan top-up for ${selectedEmp.fullName}.',
                                    '${selectedEmp.fullName} के लोन में ₹${amt.toStringAsFixed(0)} जुड़े।',
                                  )
                                : _tr(
                                    'Created ₹${amt.toStringAsFixed(0)} loan for ${selectedEmp.fullName}.',
                                    '${selectedEmp.fullName} का ₹${amt.toStringAsFixed(0)} लोन बना।',
                                  ),
                          );
                        } else {
                          await payrollService.addTransaction(
                            store: store,
                            employee: selectedEmp,
                            type: txType,
                            amount: amt,
                            dateKey: dateKey,
                            remarks: remarksCtrl.text.trim(),
                            loggedBy: currentUser.username,
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          onToast(
                            _tr('Saved entry for ${selectedEmp.fullName}.',
                                '${selectedEmp.fullName} के लिए एंट्री सेव हुई।'),
                          );
                        }
                      },
                child: Text(saving
                    ? _tr('Saving...', 'सेव हो रहा है...')
                    : _tr('Save Entry', 'सेव करें')),
              ),
            ],
          );
        },
      ),
    );
  }
}
