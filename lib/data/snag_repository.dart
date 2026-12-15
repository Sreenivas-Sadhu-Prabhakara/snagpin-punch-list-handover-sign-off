import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/chain.dart';
import '../domain/project.dart';
import '../domain/register.dart';

/// Reads and writes the whole register to this device's own storage.
///
/// One JSON document under one key. Nothing in this class opens a socket;
/// there is no server, no account and no sync, and the README says exactly who
/// can read the file this writes.
///
/// A register that cannot be parsed is **not** replaced with an empty one.
/// This register is the evidence in a defect dispute: losing it quietly would
/// be the worst possible failure, so a load error is reported, the raw text is
/// kept for recovery, and every write is refused until the operator deals with
/// it.
class RegisterRepository {
  RegisterRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over storage at all. The app opens and
  /// says so rather than pretending a record was kept.
  RegisterRepository.unavailable() : _prefs = null;

  /// Versioned, so a future format change can migrate instead of guessing.
  static const String storageKey = 'snagpin.register.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  StoredRegister load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return StoredRegister(
        register: Register.empty,
        settings: const ProjectSettings(),
        persistent: isPersistent,
      );
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('store is not an object');
      final records = decoded['records'];
      if (records is! List) throw const FormatException('store has no records');
      return StoredRegister(
        register: Register([
          for (final record in records) ChainedRecord.fromJson(record),
        ]),
        settings: ProjectSettings.fromJson(decoded['settings']),
        persistent: isPersistent,
      );
    } on FormatException catch (e) {
      return StoredRegister(
        register: Register.empty,
        settings: const ProjectSettings(),
        persistent: isPersistent,
        loadError: 'The stored register could not be read: ${e.message}. '
            'SnagPin has NOT emptied it and will not write over it. Export the '
            'raw store from Settings and keep it before doing anything else.',
        rawOnFailure: raw,
      );
    }
  }

  Future<bool> save(Register register, ProjectSettings settings) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(
      storageKey,
      jsonEncode({
        'records': [for (final record in register.records) record.toJson()],
        'settings': settings.toJson(),
      }),
    );
  }
}

/// What came back off the device.
class StoredRegister {
  const StoredRegister({
    required this.register,
    required this.settings,
    required this.persistent,
    this.loadError,
    this.rawOnFailure,
  });

  final Register register;
  final ProjectSettings settings;

  /// Whether this device gave the app somewhere to keep the register.
  final bool persistent;

  /// Non-null means the register on disk could not be read. While this is set
  /// the app shows it on every screen and writes nothing.
  final String? loadError;

  /// The text that would not parse, so the operator can get it off the device
  /// and have someone look at it.
  final String? rawOnFailure;
}
