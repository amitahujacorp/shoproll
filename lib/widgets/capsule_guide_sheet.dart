import 'package:flutter/material.dart';
import '../services/locale_service.dart';

class CapsuleGuideSheet {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);

  static void show(BuildContext context) {
    String tr(String en, String hi) => appLocaleController.tr(en, hi);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        child: ListView(
          shrinkWrap: true,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Attendance Capsule Guide', 'अटेंडेंस कार्ड का मतलब'),
                    style: const TextStyle(
                      fontSize: 16,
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
            const SizedBox(height: 8),
            _row(
              'P (Present)',
              tr('Full qualifying shift worked (1.0 day).',
                  'पूरा दिन काम किया (1.0 दिन)।'),
            ),
            _row(
              'H (Half Day)',
              tr('Partial shift (counts as 0.5 day).',
                  'आधा दिन (0.5 दिन)।'),
            ),
            _row(
              'Off (Paid Off)',
              tr('Scheduled weekly paid rest day (no punch-in needed).',
                  'तय पेड छुट्टी (पंच-इन ज़रूरी नहीं)।'),
            ),
            _row(
              'Ab (Absent)',
              tr('Working day with no attendance or approved leave.',
                  'बिना हाज़िरी या छुट्टी वाला दिन।'),
            ),
            _row(
              'Net (Net Hrs)',
              tr('Worked hours from Punch In to Out minus breaks.',
                  'ब्रेक घटाकर कुल काम के घंटे।'),
            ),
            _row(
              'Late In',
              tr('Times (Nx) & minutes (Ym) arrived after shift start.',
                  'कितनी बार (Nx) और मिनट (Ym) देर से आए।'),
            ),
            _row(
              'Early Out',
              tr('Times (Nx) & minutes (Ym) left before shift end.',
                  'कितनी बार (Nx) और मिनट (Ym) जल्दी गए।'),
            ),
            _row(
              'OT (Overtime)',
              tr('Admin-approved extra minutes worked.',
                  'मंज़ूर अतिरिक्त समय।'),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _row(String title, String desc) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 116,
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, color: _teal),
            ),
          ),
          Expanded(child: Text(desc, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
