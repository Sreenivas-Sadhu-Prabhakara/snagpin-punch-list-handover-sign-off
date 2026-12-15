import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps floor plans and snag photographs in a folder only this app can read.
///
/// Floor plans and snag photos show people's homes and sometimes the people in
/// them, so:
///
/// * the images are copied into the app's own private directory, not left in a
///   shared cache or gallery;
/// * the filename is the first 32 hex characters of the sha256 of the image's
///   own bytes - it carries no project name, no client name, no unit number
///   and no date, so nothing leaks from a filename in a backup or a log;
/// * identical images are stored once;
/// * nothing here uploads anything. There is no network code in this app.
class ImageVault {
  ImageVault._(this._directory);

  /// For tests and for a device that will not give the app a directory. Stores
  /// nothing and says so, instead of pretending a photo was kept.
  ImageVault.unavailable() : _directory = null;

  static const String folderName = 'snagpin-images';

  /// Extensions the app will keep. Anything else is stored as `.img`: the app
  /// never trusts an extension it was handed.
  static const Set<String> allowedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.heic',
  };

  final Directory? _directory;

  bool get isAvailable => _directory != null;

  static Future<ImageVault> open() async {
    try {
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}/$folderName');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return ImageVault._(dir);
    } on Object {
      return ImageVault.unavailable();
    }
  }

  static String extensionOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '.img';
    final ext = path.substring(dot).toLowerCase();
    return allowedExtensions.contains(ext) ? ext : '.img';
  }

  /// Copies a picked image in and returns the bare filename to store in a
  /// record. Returns null if it could not be kept, so the caller can say so
  /// rather than record a reference to nothing.
  Future<String?> store(String sourcePath) async {
    final dir = _directory;
    if (dir == null) return null;
    try {
      final bytes = await File(sourcePath).readAsBytes();
      if (bytes.isEmpty) return null;
      final name =
          '${sha256.convert(bytes).toString().substring(0, 32)}'
          '${extensionOf(sourcePath)}';
      final target = File('${dir.path}/$name');
      if (!target.existsSync()) await target.writeAsBytes(bytes, flush: true);
      return name;
    } on Object {
      return null;
    }
  }

  /// Asks the device for a photo or plan and keeps a copy.
  ///
  /// Returns the stored filename, or null if the person cancelled or the copy
  /// failed. The caller must tell the difference apart from success: a record
  /// is never written claiming an image that is not there.
  Future<String?> pickAndStore(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 2400,
      );
      if (picked == null) return null;
      return store(picked.path);
    } on Object {
      return null;
    }
  }

  /// The file a record's filename refers to, or null if it is no longer there.
  /// A missing image is reported in the UI; it is never drawn as a blank.
  File? fileFor(String name) {
    final dir = _directory;
    if (dir == null) return null;
    if (name.contains('/') || name.contains('\\') || name.contains('..')) {
      return null;
    }
    final file = File('${dir.path}/$name');
    return file.existsSync() ? file : null;
  }
}
