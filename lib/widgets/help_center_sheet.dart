import 'package:flutter/material.dart';
import '../services/locale_service.dart';

class HelpCenterSheet {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  static void show(BuildContext context, {required bool isAdminOrMgr}) {
    String selectedTopic = 'all';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => ValueListenableBuilder<Locale>(
        valueListenable: appLocaleController,
        builder: (ctx, locale, _) {
          final isHindi = locale.languageCode == 'hi';
          String tr(String en, String hi) => isHindi ? hi : en;

          final capsuleGlossaryCard = _sectionCard(
            accent: const Color(0xFF0F766E),
            icon: Icons.label_important_outline_rounded,
            title: tr(
              'Attendance Capsule Meanings (P, H, Off, Net, Late In, Early Out, OT)',
              'अटेंडेंस कार्ड का मतलब (P, H, Off, Net, Late In, Early Out, OT)',
            ),
            summary: tr(
              'Quick dictionary for every summary badge in Payroll & My Payroll',
              'पेरोल और माई पेरोल के हर बैज का आसान मतलब',
            ),
            points: isHindi
                ? const [
                    'P (Present): पूरा शिफ़्ट दिन काम किया गया (1.0 दिन)।',
                    'H (Half Day): आधा शिफ़्ट दिन (0.5 दिन)।',
                    'Off (Weekly Paid Off): हफ़्ते की तय पेड छुट्टी—इस दिन पंच-इन ज़रूरी नहीं।',
                    'Ab (Absent): बिना हाज़िरी या मंज़ूर छुट्टी वाला कार्यदिवस।',
                    'Net (Net Hrs): पंच-इन से पंच-आउट तक का समय, ब्रेक घटाने के बाद (जैसे 8.5h)।',
                    'Late In (Nx • Ym): शिफ़्ट शुरू होने के बाद कितनी बार (Nx) और कितने मिनट (Ym) देर से आए।',
                    'Early Out (Nx • Ym): शिफ़्ट खत्म होने से पहले कितनी बार (Nx) और कितने मिनट (Ym) जल्दी गए।',
                    'OT (Overtime): एडमिन/मैनेजर द्वारा मंज़ूर अतिरिक्त मिनट।',
                  ]
                : const [
                    'P (Present): Full qualifying shift worked (1.0 day).',
                    'H (Half Day): Partial shift meeting half-day hours (0.5 day).',
                    'Off (Weekly Paid Off): Scheduled weekly paid rest day—no punch-in required.',
                    'Ab (Absent): Working day with no attendance or approved paid leave.',
                    'Net (Net Hrs): Total time from Punch In to Out minus breaks (e.g., 8.5h).',
                    'Late In (Nx • Ym): Number of times (Nx) and total minutes (Ym) arrived late.',
                    'Early Out (Nx • Ym): Number of times (Nx) and total minutes (Ym) left early.',
                    'OT (Overtime): Approved extra minutes worked past shift end + buffer.',
                  ],
          );

          final sections = isAdminOrMgr
              ? <({String topic, Widget card})>[
                  (topic: 'capsules', card: capsuleGlossaryCard),
                  (
                    topic: 'attendance',
                    card: _sectionCard(
                      accent: _teal,
                      icon: Icons.login_rounded,
                      title: tr(
                        'Daily Floor, GPS & Breaks',
                        'रोज़ाना फ़्लोर, GPS और ब्रेक',
                      ),
                      summary: tr(
                        'Live check-ins, offline queue & shift timers',
                        'लाइव हाज़िरी, ऑफ़लाइन कतार और शिफ़्ट समय',
                      ),
                      points: isHindi
                          ? const [
                              'Punch In Now स्टोर की GPS सीमा जांचता है; नेटवर्क न होने पर पंच सेव होकर बाद में सिंक होता है।',
                              'Punch Out पर 1-टैप पुष्टि संवाद दिखता है ताकि ग़लती से शिफ़्ट बंद न हो।',
                              'शिफ़्ट खत्म होने के 30 मिनट बाद भी IN दिखने पर OVERDUE OUT बैज आता है।',
                              'किसी भी स्टाफ़ की पंक्ति पर कैलेंडर आइकन दबाकर छूटा हुआ आउट या छुट्टी ठीक करें।',
                            ]
                          : const [
                              'Punch In Now checks store geofence GPS; offline punches queue locally and sync automatically.',
                              'Punch Out shows a 1-tap confirmation dialog with net worked hours.',
                              'Staff still clocked in 30+ minutes past shift end show an amber OVERDUE OUT badge.',
                              'Tap the calendar edit icon on any staff row to fix missing punch-outs or mark Paid Off, Leave, or Absent.',
                            ],
                    ),
                  ),
                  (
                    topic: 'payroll',
                    card: _sectionCard(
                      accent: _navy,
                      icon: Icons.payments_outlined,
                      title: tr(
                        'Monthly Fixed Payroll, WhatsApp & Auto-OT',
                        'मासिक वेतन, WhatsApp और Auto-OT',
                      ),
                      summary: tr(
                        'Base pay, advances, WhatsApp summary & PDF register',
                        'बेस वेतन, एडवांस, WhatsApp सारांश और PDF रजिस्टर',
                      ),
                      points: isHindi
                          ? const [
                              'सभी स्टाफ़ का वेतन मासिक तय है; फुल और हाफ़ डे की सीमा शिफ़्ट से तय होती है।',
                              'Month Record से PDF Slip या 1-टैप WhatsApp सारांश कॉपी करें।',
                              'दो कर्मचारियों का पूरा नाम एक जैसा हो सकता है; अलग @username पहचान रखता है।',
                            ]
                          : const [
                              'All staff use Monthly Fixed Salary; full-day and half-day cutoffs are per shift.',
                              'Open Month Record for PDF Slip or 1-tap WhatsApp summary copy.',
                              'Two employees can share the exact same Full Name; unique @username keeps records separate.',
                            ],
                    ),
                  ),
                  (
                    topic: 'rules',
                    card: _sectionCard(
                      accent: const Color(0xFFB45309),
                      icon: Icons.timer_outlined,
                      title: tr(
                        'Grace Pool Unlock & Lock-Time Penalty',
                        'ग्रेस पूल अनलॉक और लॉक कटौती',
                      ),
                      summary: tr(
                        'Attendance gate, overrides & snapshot locking',
                        'हाज़िरी शर्त और महीना लॉक नियम',
                      ),
                      points: isHindi
                          ? const [
                              'ग्रेस मिनट तय हाज़िरी (Present + 0.5 × Half Day) के बाद खुलते हैं।',
                              'Lock Month करने पर फ़ायरस्टोर में स्नैपशॉट सुरक्षित हो जाता है।',
                            ]
                          : const [
                              'Grace minutes unlock after Present + (0.5 × Half Day) meets the store minimum.',
                              'Lock Month freezes a Firestore snapshot so past months stay stable.',
                            ],
                    ),
                  ),
                ]
              : <({String topic, Widget card})>[
                  (topic: 'capsules', card: capsuleGlossaryCard),
                  (
                    topic: 'attendance',
                    card: _sectionCard(
                      accent: _teal,
                      icon: Icons.login_rounded,
                      title: tr(
                        'Punching In, Breaks & Punching Out',
                        'पंच-इन, ब्रेक और पंच-आउट नियम',
                      ),
                      summary: tr('Your daily floor routine', 'रोज़ाना दुकान की हाज़िरी'),
                      points: isHindi
                          ? const [
                              'दुकान के अंदर रहकर Punch In Now दबाएं।',
                              'चाय या लंच के लिए Start Break और लौटने पर End Break दबाएं।',
                              'Punch Out पर पुष्टि करने के बाद ही शिफ़्ट बंद होगी।',
                            ]
                          : const [
                              'Stand inside the store area and tap Punch In Now.',
                              'Tap Start Break and End Break so net hours stay accurate.',
                              'Confirm the Punch Out dialog to finish your shift.',
                            ],
                    ),
                  ),
                  (
                    topic: 'payroll',
                    card: _sectionCard(
                      accent: _navy,
                      icon: Icons.account_balance_wallet_outlined,
                      title: tr(
                        'My Payroll, Privacy & PDF Slip',
                        'माई पेरोल, गोपनीयता और PDF स्लिप',
                      ),
                      summary: tr('Monthly attendance & pay', 'महीने की हाज़िरी और वेतन'),
                      points: isHindi
                          ? const [
                              'राशि छुपी रहती है; देखने के लिए Show दबाएं।',
                              'Download PDF Payslip से अपनी पर्ची डाउनलोड करें।',
                            ]
                          : const [
                              'Amounts are masked by default; tap Show to reveal.',
                              'Tap Download PDF Payslip to save or print your slip.',
                            ],
                    ),
                  ),
                  (
                    topic: 'rules',
                    card: _sectionCard(
                      accent: const Color(0xFFB45309),
                      icon: Icons.hourglass_bottom_rounded,
                      title: tr(
                        'How Grace Pool Unlock & Phone Lock Work',
                        'ग्रेस पूल और फ़ोन लॉक नियम',
                      ),
                      summary: tr(
                        'Monthly grace allowance & 15-min auto-logout',
                        'मासिक छूट मिनट और 15-मिनट सुरक्षा लॉकआउट',
                      ),
                      points: isHindi
                          ? const [
                              'ग्रेस पूल में Late In, Early Out और Break के मिनट गिने जाते हैं।',
                              'सुरक्षा के लिए 15 मिनट तक उपयोग न करने पर अकाउंट अपने आप लॉग-आउट हो जाता है।',
                            ]
                          : const [
                              'Late In, Early Out, and Break minutes count toward your monthly grace pool.',
                              'For security, employee sessions auto-sign out after 15 minutes of inactivity.',
                            ],
                    ),
                  ),
                ];

          final visible = selectedTopic == 'all'
              ? sections
              : sections.where((s) => s.topic == selectedTopic).toList();

          return StatefulBuilder(
            builder: (ctx, setSheetState) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.86,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              builder: (ctx, scrollCtrl) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_teal, _navy],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.support_agent_rounded,
                              color: Colors.white, size: 26),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isAdminOrMgr
                                      ? tr('Admin & Manager Help Center',
                                          'एडमिन और मैनेजर सहायता केंद्र')
                                      : tr('Employee Help Center',
                                          'कर्मचारी सहायता केंद्र'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  tr(
                                    'Capsule meanings, punches, grace pool & payslips',
                                    'P / Off / Net का मतलब, पंच नियम और पे-स्लिप',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: Colors.white24,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: () =>
                                appLocaleController.toggleLanguage(),
                            child: Text(
                              isHindi ? 'English' : 'हिंदी',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded,
                                color: Colors.white70),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final entry in [
                            ('all', tr('All Topics', 'सभी विषय')),
                            ('capsules', tr('P / Off / Net', 'P / Off / Net')),
                            ('attendance', tr('Attendance', 'हाज़िरी')),
                            ('payroll', tr('Payroll', 'पेरोल')),
                            ('rules', tr('Grace & Lock', 'ग्रेस व लॉक')),
                          ]) ...[
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  entry.$2,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                selected: selectedTopic == entry.$1,
                                selectedColor: const Color(0xFFD6ECE8),
                                onSelected: (_) => setSheetState(
                                    () => selectedTopic = entry.$1),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        controller: scrollCtrl,
                        children: [
                          for (final item in visible) item.card,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget _sectionCard({
    required Color accent,
    required IconData icon,
    required String title,
    required String summary,
    required List<String> points,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(color: accent, width: 4),
          top: const BorderSide(color: _surfaceBorder),
          right: const BorderSide(color: _surfaceBorder),
          bottom: const BorderSide(color: _surfaceBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: accent,
                      ),
                    ),
                    Text(
                      summary,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      p,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.38,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
