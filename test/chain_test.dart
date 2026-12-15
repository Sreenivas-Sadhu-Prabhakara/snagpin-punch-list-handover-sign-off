import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:snagpin/domain/chain.dart';
import 'package:snagpin/domain/records.dart';
import 'package:snagpin/domain/signature.dart';

import 'support.dart';

/// Round-trips a chain through the store's own JSON, optionally changing one
/// field of one record on the way - which is exactly what tampering with the
/// stored file looks like.
List<ChainedRecord> throughStore(
  List<ChainedRecord> records, {
  int? mutateAt,
  void Function(Map<String, Object?> body)? mutate,
}) {
  final encoded = jsonEncode([for (final r in records) r.toJson()]);
  final decoded = jsonDecode(encoded) as List<Object?>;
  if (mutateAt != null && mutate != null) {
    final record = decoded[mutateAt]! as Map<String, Object?>;
    mutate(record['body']! as Map<String, Object?>);
  }
  return [for (final r in decoded) ChainedRecord.fromJson(r)];
}

void main() {
  group('hashing', () {
    test('every record links to the one before it', () {
      final records = chainOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1'),
        fixed('s1'),
      ]);

      expect(records[0].prevHash, genesisHash);
      expect(records[1].prevHash, records[0].hash);
      expect(records[2].prevHash, records[1].hash);
      expect(records.map((r) => r.seq), [0, 1, 2]);
    });

    test('the hash is sha256 of the canonical form', () {
      final record = chainOf([area('a1', 'Lobby')]).single;
      expect(
        record.hash,
        sha256Hex(
          canonicalForm(
            version: record.version,
            seq: record.seq,
            prevHash: record.prevHash,
            recordedAt: record.recordedAt,
            body: record.body,
          ),
        ),
      );
      expect(record.hash, hasLength(64));
    });

    test('two different bodies never produce the same canonical form', () {
      final a = area('a1', 'Lobby').canonicalV1();
      final b = area('a1', 'Lobby ').canonicalV1();
      final c = area('a1x', 'Lobby').canonicalV1();
      expect({a, b, c}, hasLength(3));
    });

    test('a field separator typed by a person cannot forge a field', () {
      // The separator is stripped from values, so "name\u001fareaId=x" cannot
      // be read back as two fields.
      final sneaky = area('a1', 'Lobby\u001fareaId=a2').canonicalV1();
      expect(sneaky, isNot(contains('areaId=a2\u001f')));
      expect(sneaky.split('\u001f').length, 3);
    });
  });

  group('verifyChain', () {
    test('an untouched chain verifies', () {
      final check = verifyChain(
        throughStore(chainOf([area('a1', 'Lobby'), raised('s1', 'a1')])),
      );
      expect(check.intact, isTrue);
      expect(check.checked, 2);
      expect(check.summary, contains('Intact'));
    });

    test('an empty register says so rather than claiming to be intact', () {
      expect(verifyChain(const []).summary, contains('nothing to verify'));
    });

    test('mutating a stored entry names the record it broke at', () {
      final records = throughStore(
        chainOf([area('a1', 'Lobby'), raised('s1', 'a1'), fixed('s1')]),
        mutateAt: 1,
        mutate: (body) => body['title'] = 'Cracked tile',
      );

      final check = verifyChain(records);
      expect(check.intact, isFalse);
      expect(check.brokenAt, 1);
      expect(check.brokenReason, contains('no longer hash'));
      expect(check.summary, contains('BROKEN at record 1'));
      expect(check.summary, contains('Records 0 to 0 still match'));
    });

    test('mutating a signature in a stored sign-off breaks the chain', () {
      final signOff = HandoverSignedOff(
        signerName: 'A. Client',
        signerRole: 'Owner',
        signature: const CapturedSignature([
          [SignaturePoint(10, 20), SignaturePoint(40, 60)],
        ]),
        acknowledgement: HandoverSignedOff.acknowledgementText,
        reportDigest: 'abc',
      );
      final records = throughStore(
        chainOf([area('a1', 'Lobby'), signOff]),
        mutateAt: 1,
        mutate: (body) {
          final signature = body['signature']! as Map<String, Object?>;
          final strokes = signature['strokes']! as List<Object?>;
          (strokes.first! as List<Object?>).add({'x': 500, 'y': 500});
        },
      );
      expect(verifyChain(records).brokenAt, 1);
    });

    test('removing a record from the middle is caught', () {
      final records = throughStore(
        chainOf([area('a1', 'Lobby'), raised('s1', 'a1'), fixed('s1')]),
      );
      records.removeAt(1);
      final check = verifyChain(records);
      expect(check.brokenAt, 1);
      expect(check.brokenReason, contains('record number is 2'));
    });

    test('re-pointing a record at the wrong predecessor is caught', () {
      final records = chainOf([area('a1', 'Lobby'), raised('s1', 'a1')]);
      final tampered = [
        records[0],
        ChainedRecord(
          seq: 1,
          version: records[1].version,
          prevHash: genesisHash,
          hash: records[1].hash,
          recordedAt: records[1].recordedAt,
          body: records[1].body,
        ),
      ];
      final check = verifyChain(tampered);
      expect(check.brokenAt, 1);
      expect(check.brokenReason, contains('does not link'));
    });
  });

  group('canonical form versioning (trap 13)', () {
    test('records carry their version tag', () {
      expect(chainOf([area('a1', 'Lobby')]).single.version, entryVersionV1);
      expect(entryVersionV1, 'snagpin-entry-v1');
    });

    test('an unknown version reports unverifiable, never broken', () {
      final v1 = chainOf([area('a1', 'Lobby')]).single;
      final future = ChainedRecord(
        seq: 1,
        version: 'snagpin-entry-v2',
        prevHash: v1.hash,
        hash: 'whatever-a-later-build-wrote',
        recordedAt: v1.recordedAt.add(const Duration(minutes: 1)),
        body: area('a2', 'Terrace'),
      );

      final check = verifyChain([v1, future]);
      expect(check.intact, isFalse);
      expect(check.brokenAt, isNull, reason: 'a newer build is not tampering');
      expect(check.unverifiableAt, 1);
      expect(check.unverifiableVersion, 'snagpin-entry-v2');
      expect(check.summary, contains('Cannot be verified by this build'));
    });

    test('canonicalForm refuses a version it cannot reproduce', () {
      expect(
        () => canonicalForm(
          version: 'snagpin-entry-v2',
          seq: 0,
          prevHash: genesisHash,
          recordedAt: DateTime(2026),
          body: area('a1', 'Lobby'),
        ),
        throwsA(isA<UnknownEntryVersion>()),
      );
    });
  });

  group('clock', () {
    test('a clock that goes backwards is reported, not called tampering', () {
      final first = sealRecord(
        previous: null,
        recordedAt: DateTime(2026, 11, 2, 9),
        body: area('a1', 'Lobby'),
      );
      final second = sealRecord(
        previous: first,
        recordedAt: DateTime(2026, 11, 2, 8),
        body: raised('s1', 'a1'),
      );
      final check = verifyChain([first, second]);
      expect(check.intact, isTrue);
      expect(check.clockWentBackAt, [1]);
    });
  });

  group('reading a damaged store', () {
    test('a record that is not an object is refused loudly', () {
      expect(
        () => ChainedRecord.fromJson('not a record'),
        throwsA(isA<FormatException>()),
      );
    });

    test('an unknown record kind is refused, not skipped', () {
      expect(
        () => RecordBody.fromJson({'kind': 'snag_deleted'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('a re-inspection with no result is refused', () {
      expect(
        () => RecordBody.fromJson({
          'kind': 'snag_reinspected',
          'snagId': 's1',
          'inspector': 'R. Nair',
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
