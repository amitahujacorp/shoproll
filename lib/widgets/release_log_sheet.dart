import 'package:flutter/material.dart';
import '../data/release_log_data.dart';
import '../services/locale_service.dart';

class ReleaseLogSheet {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  static void show(BuildContext context, {required bool isAdminOrMgr}) {
    final isHindi = appLocaleController.isHindi;

    if (!isAdminOrMgr) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isHindi ? 'ऐप वर्ज़न' : 'ShopRoll App Version'),
          content: const Text(
            kShopRollCurrentVersion,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    String query = '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = query.trim().toLowerCase();
          final entries = q.isEmpty
              ? kShopRollReleases
              : kShopRollReleases.where((r) {
                  return r.version.toLowerCase().contains(q) ||
                      r.title.toLowerCase().contains(q) ||
                      r.titleHi.toLowerCase().contains(q) ||
                      r.items.any((i) => i.toLowerCase().contains(q)) ||
                      r.itemsHi.any((i) => i.toLowerCase().contains(q));
                }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            minChildSize: 0.45,
            maxChildSize: 0.94,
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
                  Row(
                    children: [
                      const Icon(Icons.history_rounded, color: _teal),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isHindi
                              ? 'रिलीज़ लॉग (${kShopRollReleases.length} वर्ज़न)'
                              : 'Release Log (${kShopRollReleases.length} versions)',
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
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setSheetState(() => query = v),
                    decoration: InputDecoration(
                      hintText: isHindi
                          ? 'वर्ज़न या फ़ीचर खोजें...'
                          : 'Filter version or feature...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _surfaceBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _surfaceBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: entries.isEmpty
                        ? Center(
                            child: Text(
                              isHindi
                                  ? 'कोई मिलता-जुलता लॉग नहीं मिला।'
                                  : 'No matching release notes.',
                              style: const TextStyle(color: Colors.black54),
                            ),
                          )
                        : ListView(
                            controller: scrollCtrl,
                            children: [
                              for (final entry in entries)
                                _buildCard(entry, isHindi: isHindi),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget _buildCard(ReleaseLogEntry entry, {required bool isHindi}) {
    final title = isHindi ? entry.titleHi : entry.title;
    final items = isHindi ? entry.itemsHi : entry.items;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(
            color: entry.highlight ? _teal : _navy,
            width: 4,
          ),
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: entry.highlight
                      ? const Color(0xFFE6F4F1)
                      : const Color(0xFFE8EEF5),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  entry.version,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: entry.highlight ? _teal : _navy,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                entry.date,
                style: const TextStyle(fontSize: 10.5, color: Colors.black45),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $item',
                style: const TextStyle(fontSize: 12, color: Colors.black87),
              ),
            ),
        ],
      ),
    );
  }
}
