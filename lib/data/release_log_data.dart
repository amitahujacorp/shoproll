class ReleaseLogEntry {
  final String version;
  final String date;
  final String title;
  final String titleHi;
  final List<String> items;
  final List<String> itemsHi;
  final bool highlight;

  const ReleaseLogEntry({
    required this.version,
    required this.date,
    required this.title,
    required this.titleHi,
    required this.items,
    required this.itemsHi,
    this.highlight = false,
  });
}

const String kShopRollCurrentVersion = 'v0.7.0';

const List<ReleaseLogEntry> kShopRollReleases = [
  ReleaseLogEntry(
    version: 'v0.7.0',
    date: '2026-12-26',
    title: 'Late In / Early Out Capsules, Bilingual Switch & Help Guide',
    titleHi: 'Late In / Early Out बैज, भाषा स्विच और सहायता गाइड',
    highlight: true,
    items: [
      'Added Late In (count + mins) and Early Out (count + mins) capsules on Payroll and My Payroll',
      'Added P, H, Off, Ab, Net, Late In, Early Out, and OT definitions in UI guide & Help Center',
      'Added app-wide English / Hindi (हिंदी) locale controller across shells and Help Center',
      'Added duplicate Full Name support with @username disambiguation pills',
      'Restricted employee version dialog to version number only while keeping full log for Admins',
    ],
    itemsHi: [
      'Payroll और My Payroll पर Late In और Early Out (संख्या + मिनट) बैज जोड़े गए',
      'UI गाइड और Help Center में P, H, Off, Ab, Net, Late In, Early Out और OT का अर्थ जोड़ा गया',
      'पूरे ऐप के लिए English / हिंदी भाषा नियंत्रक जोड़ा गया',
      'समान पूरे नाम के लिए @username पहचान बैज जोड़ा गया',
      'कर्मचारी वर्ज़न संवाद केवल वर्ज़न संख्या दिखाता है; एडमिन को पूरा लॉग मिलता है',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.6.5',
    date: '2026-12-26',
    title: 'Floor Safeguards, PWA Shell & Security Rules',
    titleHi: 'फ़्लोर सुरक्षा, PWA शेल और सुरक्षा नियम',
    items: [
      'Added 1-tap Punch Out confirmation dialog and amber OVERDUE OUT badge past shift end + 30m',
      'Added 1-tap WhatsApp summary copy button in Payroll Month Record',
      'Added web/index.html, web/manifest.json, and root firestore.rules',
    ],
    itemsHi: [
      'Punch Out के लिए 1-टैप पुष्टि संवाद और तय समय + 30 मिनट बाद OVERDUE OUT बैज जोड़ा गया',
      'Month Record में 1-टैप WhatsApp सारांश कॉपी बटन जोड़ा गया',
      'web/index.html, web/manifest.json और firestore.rules जोड़े गए',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.6.0',
    date: '2026-12-24',
    title: 'Modern UI, Grace Countdown & Milestone Bonus',
    titleHi: 'आधुनिक UI, ग्रेस काउंटडाउन और माइलस्टोन बोनस',
    items: [
      'Applied #0B5E58 → #1E3A5F gradient UI across Payroll, Staff, Today, Settings, Auth & Help',
      'Added lock-gated grace pool deductions & adjustable min days (half day = 0.5)',
      'Added cumulative On-Time Milestone bonus (grace minutes or INR/day) & live employee countdown',
      'Moved Holiday Calendar into a bottom-sheet drawer & restored Auto-OT salary editing',
    ],
    itemsHi: [
      'Payroll, Staff, Today, Settings, Auth और Help में #0B5E58 → #1E3A5F थीम लागू की गई',
      'लॉक-आधारित ग्रेस पूल कटौती और समायोज्य न्यूनतम दिन (आधा दिन = 0.5) जोड़े गए',
      'समय पर आने का माइलस्टोन बोनस और लाइव काउंटडाउन जोड़ा गया',
      'हॉलिडे कैलेंडर को बॉटम-शीट ड्रॉअर में बदला गया और Auto-OT संपादन बहाल किया गया',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.5.8',
    date: '2026-12-18',
    title: 'Unified Monthly Fixed Payroll & Auto-Logout',
    titleHi: 'एकीकृत मासिक वेतन और ऑटो-लॉगआउट',
    items: [
      'Unified monthly fixed payroll with shift-owned thresholds and admin-approved OT gate',
      'Added 15-minute inactivity auto-logout for employee accounts',
      'Added last-used store code prefill on login and multi-store support',
    ],
    itemsHi: [
      'शिफ़्ट-आधारित सीमाओं और एडमिन-अनुमोदित OT के साथ मासिक वेतन प्रणाली',
      'कर्मचारी खातों के लिए 15 मिनट निष्क्रियता के बाद ऑटो-लॉगआउट',
      'लॉगिन पर अंतिम स्टोर कोड प्रीफ़िल और मल्टी-स्टोर सहायता',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.5.7',
    date: '2026-12-10',
    title: 'Staff Payroll Privacy, Device Binding & On-Hold Status',
    titleHi: 'वेतन गोपनीयता, फ़ोन बाइंडिंग और ऑन-होल्ड स्थिति',
    items: [
      'Moved employee payroll to a private My Payroll tab with PDF payslips and CSV/JSON backup flows',
      'Added phone-binding approval requests, overtime review dialogs, and CI/CD APK build stability',
      'Added open-ended On Hold status for staff with no fixed return date',
    ],
    itemsHi: [
      'कर्मचारियों के लिए निजी My Payroll टैब, PDF पे-स्लिप और CSV/JSON बैकअप',
      'फ़ोन बाइंडिंग मंज़ूरी, ओवरटाइम समीक्षा और CI/CD APK बिल्ड सुधार',
      'बिना तय वापसी तिथि वाले स्टाफ़ के लिए On Hold स्थिति',
    ],
  ),
];
