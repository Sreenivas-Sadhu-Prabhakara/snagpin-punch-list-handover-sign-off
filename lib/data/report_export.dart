import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Writes the closure report to a file so the operator can hand it over.
///
/// The filename is fixed and generic. It carries no project name, client name
/// or unit number, because the file passes through a share sheet, a mail
/// client and whatever the recipient uses, and a filename is the one part
/// everybody sees. What is inside is the operator's to send; what is on the
/// outside names nobody.
///
/// Writing a file is the whole of it. Nothing here opens a socket: sharing
/// hands the file to an app the person picks, on their own device.
class ReportExport {
  ReportExport._();

  static const String fileName = 'snagpin-closure-report.html';

  /// Returns the path written, or null if this device would not take the file,
  /// so the caller can say so instead of opening an empty share sheet.
  static Future<String?> write(String html) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(html, flush: true);
      return file.path;
    } on Object {
      return null;
    }
  }
}
