/// The append-only, hash-chained register that every other part of this app
/// reads from.
///
/// Why a chain at all: a handover sign-off releases final payment and starts
/// the defect-liability clock, and a snag trail is the evidence in a defect
/// dispute. Both are worth tampering with. Each record hashes the previous
/// record's hash together with its own canonical content, so changing any
/// stored record breaks every hash after it and [verifyChain] can name the
/// first record that no longer matches.
///
/// What the chain does NOT catch is spelled out in [ChainCheck.limits] and
/// repeated in the UI, the closure report and the README. It is not a
/// signature, it proves nothing about who wrote a record, and anyone who can
/// rewrite the whole file can rewrite the whole chain with it.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'records.dart';


/// Canonical-form version tag.
///
/// Every record stores the version it was hashed under and keeps hashing under
/// that version for ever. Adding a field to a body later means a new tag
/// (`snagpin-entry-v2`) and a new branch in [canonicalForm] - it must never
/// mean that records already on disk start verifying as broken.
const String entryVersionV1 = 'snagpin-entry-v1';

/// Every canonical form this build knows how to hash.
const Set<String> supportedEntryVersions = {entryVersionV1};

/// What the first record hashes against. A literal, so an empty register and a
/// register whose first record was deleted do not look alike.
const String genesisHash = 'snagpin-genesis-v1';

/// Field and record separators. ASCII unit/record separators, so they cannot
/// collide with anything a person types.
const String _fs = '\u001f';
const String _rs = '\u001e';

/// One record as it sits in the register: an envelope the chain owns and a
/// [RecordBody] the domain owns.
class ChainedRecord {
  const ChainedRecord({
    required this.seq,
    required this.version,
    required this.prevHash,
    required this.hash,
    required this.recordedAt,
    required this.body,
  });

  /// Position in the register, from 0. Also the record number shown to people.
  final int seq;

  /// The canonical form this record was hashed under. See [entryVersionV1].
  final String version;

  final String prevHash;
  final String hash;

  /// When the device clock said this record was written. Never supplied by a
  /// caller and never editable: see [RecordBody] for the separate, clearly
  /// labelled dates a person asserts.
  final DateTime recordedAt;

  final RecordBody body;

  Map<String, Object?> toJson() => {
    'seq': seq,
    'version': version,
    'prevHash': prevHash,
    'hash': hash,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'body': body.toJson(),
  };

  /// Throws [FormatException] on anything that is not a record, so a damaged
  /// store surfaces loudly instead of silently losing entries.
  static ChainedRecord fromJson(Object? json) {
    if (json is! Map) throw const FormatException('record is not an object');
    final seq = json['seq'];
    final version = json['version'];
    final prevHash = json['prevHash'];
    final hash = json['hash'];
    final recordedAt = json['recordedAt'];
    if (seq is! int ||
        version is! String ||
        prevHash is! String ||
        hash is! String ||
        recordedAt is! String) {
      throw const FormatException('record envelope is missing fields');
    }
    final at = DateTime.tryParse(recordedAt);
    if (at == null) throw const FormatException('record has an unreadable time');
    return ChainedRecord(
      seq: seq,
      version: version,
      prevHash: prevHash,
      hash: hash,
      recordedAt: at.toLocal(),
      body: RecordBody.fromJson(json['body']),
    );
  }
}

/// Raised when a record claims a canonical form this build does not know.
///
/// Reported as "cannot be verified by this build", never as "broken": a newer
/// SnagPin writing `snagpin-entry-v2` records is not a tampered register.
class UnknownEntryVersion implements Exception {
  const UnknownEntryVersion(this.version);
  final String version;
  @override
  String toString() => 'Unknown canonical form: $version';
}

/// The exact bytes a record's hash covers.
///
/// Dispatches on the record's own version tag, so a record written under v1
/// keeps hashing the way v1 said even after a v2 exists.
String canonicalForm({
  required String version,
  required int seq,
  required String prevHash,
  required DateTime recordedAt,
  required RecordBody body,
}) {
  switch (version) {
    case entryVersionV1:
      return [
        entryVersionV1,
        '$seq',
        prevHash,
        recordedAt.toUtc().toIso8601String(),
        body.canonicalV1(),
      ].join(_rs);
    default:
      throw UnknownEntryVersion(version);
  }
}

/// sha256 of a string, hex. The one hashing primitive in the app.
String sha256Hex(String value) =>
    sha256.convert(utf8.encode(value)).toString();

String _digest(String canonical) => sha256Hex(canonical);

/// The hash a record with this content must carry.
String hashFor({
  required String version,
  required int seq,
  required String prevHash,
  required DateTime recordedAt,
  required RecordBody body,
}) => _digest(
  canonicalForm(
    version: version,
    seq: seq,
    prevHash: prevHash,
    recordedAt: recordedAt,
    body: body,
  ),
);

/// Builds the next record for a register that currently ends at [previous].
ChainedRecord sealRecord({
  required ChainedRecord? previous,
  required DateTime recordedAt,
  required RecordBody body,
  String version = entryVersionV1,
}) {
  final seq = previous == null ? 0 : previous.seq + 1;
  final prevHash = previous?.hash ?? genesisHash;
  return ChainedRecord(
    seq: seq,
    version: version,
    prevHash: prevHash,
    hash: hashFor(
      version: version,
      seq: seq,
      prevHash: prevHash,
      recordedAt: recordedAt,
      body: body,
    ),
    recordedAt: recordedAt,
    body: body,
  );
}

/// The outcome of re-walking the whole register.
class ChainCheck {
  const ChainCheck({
    required this.checked,
    this.brokenAt,
    this.brokenReason,
    this.unverifiableAt,
    this.unverifiableVersion,
    this.clockWentBackAt = const [],
  });

  /// How many records were re-hashed before the walk stopped.
  final int checked;

  /// Position of the first record whose stored hash does not match its
  /// content, or whose link to the record before it is wrong.
  final int? brokenAt;
  final String? brokenReason;

  /// Position of the first record written under a canonical form this build
  /// cannot reproduce. Not a break.
  final int? unverifiableAt;
  final String? unverifiableVersion;

  /// Records whose clock time is earlier than the record before them. The
  /// chain cannot prove when anything happened, only the order it was written
  /// in, so this is reported and never treated as tampering.
  final List<int> clockWentBackAt;

  bool get intact => brokenAt == null && unverifiableAt == null;

  /// One line for the UI and the closure report.
  String get summary {
    if (brokenAt != null) {
      return 'BROKEN at record $brokenAt: $brokenReason. '
          'Records 0 to ${brokenAt! - 1} still match.';
    }
    if (unverifiableAt != null) {
      return 'Cannot be verified by this build: record $unverifiableAt was '
          'written under canonical form $unverifiableVersion, which this '
          'version of SnagPin does not know. Update the app before relying on '
          'this register.';
    }
    if (checked == 0) return 'Nothing recorded yet, so there is nothing to verify.';
    return 'Intact: all $checked records re-hash to their stored values.';
  }

  /// Said in the UI, the closure report and the README, every time the chain
  /// is mentioned.
  static const String limits =
      'The chain shows that no record was changed or removed after it was '
      'written on this device. It does not prove who wrote a record, that the '
      'date a person typed is true, that a photo shows what it claims, or that '
      'the work was done. Anyone who replaces the whole store can write a '
      'fresh chain over it; what they cannot do is quietly edit one record and '
      'leave the rest standing.';
}

/// Re-walks the register and names the first record that does not hold up.
ChainCheck verifyChain(List<ChainedRecord> records) {
  final clockWentBack = <int>[];
  for (var i = 0; i < records.length; i++) {
    final record = records[i];
    if (!supportedEntryVersions.contains(record.version)) {
      return ChainCheck(
        checked: i,
        unverifiableAt: i,
        unverifiableVersion: record.version,
        clockWentBackAt: clockWentBack,
      );
    }
    if (record.seq != i) {
      return ChainCheck(
        checked: i,
        brokenAt: i,
        brokenReason: 'record number is ${record.seq}, expected $i '
            '(a record was removed or reordered)',
        clockWentBackAt: clockWentBack,
      );
    }
    final expectedPrev = i == 0 ? genesisHash : records[i - 1].hash;
    if (record.prevHash != expectedPrev) {
      return ChainCheck(
        checked: i,
        brokenAt: i,
        brokenReason: 'it does not link to the record before it',
        clockWentBackAt: clockWentBack,
      );
    }
    final String expectedHash;
    try {
      expectedHash = hashFor(
        version: record.version,
        seq: record.seq,
        prevHash: record.prevHash,
        recordedAt: record.recordedAt,
        body: record.body,
      );
    } on UnknownEntryVersion catch (e) {
      return ChainCheck(
        checked: i,
        unverifiableAt: i,
        unverifiableVersion: e.version,
        clockWentBackAt: clockWentBack,
      );
    }
    if (record.hash != expectedHash) {
      return ChainCheck(
        checked: i,
        brokenAt: i,
        brokenReason: 'its contents no longer hash to its stored hash',
        clockWentBackAt: clockWentBack,
      );
    }
    if (i > 0 && record.recordedAt.isBefore(records[i - 1].recordedAt)) {
      clockWentBack.add(i);
    }
  }
  return ChainCheck(checked: records.length, clockWentBackAt: clockWentBack);
}

/// Canonical-form helper for record bodies. Fixed field order, one escape
/// rule, and an explicit kind, so two different bodies can never produce the
/// same bytes.
String canonicalFields(String kind, List<MapEntry<String, Object?>> fields) {
  final buf = StringBuffer(kind);
  for (final field in fields) {
    buf
      ..write(_fs)
      ..write(field.key)
      ..write('=')
      ..write(_encodeField(field.value));
  }
  return buf.toString();
}

String _encodeField(Object? value) {
  if (value == null) return '';
  if (value is bool) return value ? 'true' : 'false';
  if (value is DateTime) return value.toUtc().toIso8601String();
  return value.toString().replaceAll(_fs, ' ').replaceAll(_rs, ' ');
}
