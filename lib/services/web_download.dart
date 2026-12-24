// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:convert';

void downloadTextFile({
  required String content,
  required String filename,
  required String mimeType,
  bool includeUtf8Bom = false,
}) {
  final payload = includeUtf8Bom ? '\uFEFF$content' : content;
  final bytes = utf8.encode(payload);
  final blob = html.Blob([bytes], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..style.display = 'none';
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
}
