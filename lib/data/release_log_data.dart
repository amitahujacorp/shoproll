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
];
