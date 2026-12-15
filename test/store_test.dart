import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snagpin/data/snag_repository.dart';
import 'package:snagpin/data/snag_store.dart';
import 'package:snagpin/domain/closure_report.dart';
import 'package:snagpin/domain/project.dart';
import 'package:snagpin/domain/records.dart';
import 'package:snagpin/domain/register.dart';
import 'package:snagpin/domain/signature.dart';

import 'support.dart';

Future<SnagStore> freshStore([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  return SnagStore(RegisterRepository(await SharedPreferences.getInstance()));
}

const DefectLiability _confirmed = DefectLiability(
  months: 12,
  contractReference: 'Clause 14.3',
  confirmedAgainstContract: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('appending', () {
    test('records land on the chain in order and are kept', () async {
      final store = await freshStore();
      final areaRecord = await store.addArea('Bedroom 1');
      final snagRecord = await store.raiseSnag(
        areaId: (areaRecord!.body as AreaAdded).areaId,
        title: 'Chipped tile',
        raisedBy: 'R. Nair',
      );

      expect(areaRecord.seq, 0);
      expect(snagRecord!.seq, 1);
      expect(store.verify().intact, isTrue);

      final reopened = SnagStore(
        RegisterRepository(await SharedPreferences.getInstance()),
      );
      expect(reopened.register.records, hasLength(2));
      expect(reopened.register.snagList.single.title, 'Chipped tile');
      expect(reopened.verify().intact, isTrue);
    });

    test('project details survive a reopen', () async {
      final store = await freshStore();
      await store.updateSettings(
        const ProjectSettings(projectName: 'Villa 12', clientName: 'A. Client'),
      );
      final reopened = SnagStore(
        RegisterRepository(await SharedPreferences.getInstance()),
      );
      expect(reopened.settings.projectName, 'Villa 12');
      expect(reopened.settings.clientName, 'A. Client');
    });

    test('an empty area name records nothing', () async {
      final store = await freshStore();
      expect(await store.addArea('   '), isNull);
      expect(store.register.records, isEmpty);
    });

    test('a snag in an area that does not exist is refused', () async {
      final store = await freshStore();
      expect(
        await store.raiseSnag(
          areaId: 'nope',
          title: 'Chipped tile',
          raisedBy: 'R. Nair',
        ),
        isNull,
      );
      expect(store.register.records, isEmpty);
    });

    test('an inspection with no inspector is refused', () async {
      final store = await freshStore();
      final areaRecord = await store.addArea('Bedroom 1');
      expect(
        await store.recordAreaInspection(
          areaId: (areaRecord!.body as AreaAdded).areaId,
          inspector: '  ',
        ),
        isNull,
      );
      expect(store.register.records, hasLength(1));
    });

    test('only a closed snag can be reopened', () async {
      final store = await freshStore();
      final areaRecord = await store.addArea('Bedroom 1');
      final areaId = (areaRecord!.body as AreaAdded).areaId;
      final snagRecord = await store.raiseSnag(
        areaId: areaId,
        title: 'Chipped tile',
        raisedBy: 'R. Nair',
      );
      final snagId = (snagRecord!.body as SnagRaised).snagId;

      expect(await store.reopenSnag(snagId: snagId, by: 'R. Nair'), isNull);
      await store.markSnagFixed(snagId: snagId, by: 'Tiling');
      expect(await store.reopenSnag(snagId: snagId, by: 'R. Nair'), isNull);
      await store.reinspectSnag(
        snagId: snagId,
        passed: true,
        inspector: 'R. Nair',
      );
      expect(await store.reopenSnag(snagId: snagId, by: 'R. Nair'), isNotNull);
      expect(store.register.snags[snagId]!.state, SnagState.reopened);
    });
  });

  group('a store that will not load is never overwritten', () {
    test('bad JSON is reported and writing is refused', () async {
      final store = await freshStore({
        RegisterRepository.storageKey: '{"records": "not a list"}',
      });

      expect(store.loadError, isNotNull);
      expect(store.loadError, contains('NOT emptied it'));
      expect(store.isReadOnly, isTrue);
      expect(store.rawOnFailure, contains('not a list'));
      expect(await store.addArea('Bedroom 1'), isNull);

      // The bytes on disk are untouched, so a recovery is still possible.
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(RegisterRepository.storageKey),
        '{"records": "not a list"}',
      );
    });

    test('a record with an unknown kind fails the whole load, loudly', () async {
      final store = await freshStore({
        RegisterRepository.storageKey: jsonEncode({
          'records': [
            {
              'seq': 0,
              'version': 'snagpin-entry-v1',
              'prevHash': 'x',
              'hash': 'y',
              'recordedAt': '2026-11-02T09:00:00Z',
              'body': {'kind': 'snag_deleted', 'snagId': 's1'},
            },
          ],
        }),
      });
      expect(store.loadError, contains('unknown record kind'));
      expect(store.isReadOnly, isTrue);
    });

    test('a device with no storage says nothing is being recorded', () async {
      final store = SnagStore(RegisterRepository.unavailable());
      expect(store.isPersistent, isFalse);
      expect(store.isReadOnly, isTrue);
      expect(store.readOnlyReason, contains('nothing you record will be kept'));
      expect(await store.addArea('Bedroom 1'), isNull);
    });
  });

  group('sign-off', () {
    Future<SnagStore> readyStore({bool confirmLiability = true}) async {
      final store = await freshStore();
      await store.updateSettings(
        ProjectSettings(
          projectName: 'Villa 12',
          defectLiability: confirmLiability
              ? _confirmed
              : const DefectLiability(),
        ),
      );
      final areaRecord = await store.addArea('Bedroom 1');
      await store.recordAreaInspection(
        areaId: (areaRecord!.body as AreaAdded).areaId,
        inspector: 'R. Nair',
      );
      return store;
    }

    test('refused while the defect-liability period is unconfirmed', () async {
      final store = await readyStore(confirmLiability: false);
      final outcome = await store.recordSignOff(
        signerName: 'A. Client',
        signerRole: 'Owner',
        signature: signatureOfOnePoint,
      );

      expect(outcome.ok, isFalse);
      expect(outcome.refusal, contains('DRAFT'));
      expect(outcome.refusal, contains('defect-liability'));
      expect(store.register.signOffs, isEmpty);
    });

    test('refused with no name or no role', () async {
      final store = await readyStore();
      expect(
        (await store.recordSignOff(
          signerName: '',
          signerRole: 'Owner',
          signature: signatureOfOnePoint,
        )).refusal,
        contains('name'),
      );
      expect(
        (await store.recordSignOff(
          signerName: 'A. Client',
          signerRole: '',
          signature: signatureOfOnePoint,
        )).refusal,
        contains('role'),
      );
    });

    test('refused with an empty box', () async {
      final store = await readyStore();
      final outcome = await store.recordSignOff(
        signerName: 'A. Client',
        signerRole: 'Owner',
        signature: const CapturedSignature.empty(),
      );
      expect(outcome.refusal, contains('Nothing has been drawn'));
    });

    test('recorded sign-off pins the report it was shown beside', () async {
      final store = await readyStore();
      final outcome = await store.recordSignOff(
        signerName: 'A. Client',
        signerRole: 'Owner',
        signature: signatureOfOnePoint,
      );

      expect(outcome.ok, isTrue);
      final body = outcome.record!.body as HandoverSignedOff;
      expect(body.signerName, 'A. Client');
      expect(body.defectLiabilityMonths, 12);
      expect(body.acknowledgement, HandoverSignedOff.acknowledgementText);
      expect(store.report().has(BlockerKind.signedReportChanged), isFalse);
      expect(store.report().status, HandoverStatus.signedAndClear);

      // Rename the client afterwards and the report says the signature no
      // longer matches what it was shown beside.
      await store.updateSettings(
        store.settings.copyWith(clientName: 'Somebody Else'),
      );
      expect(store.report().has(BlockerKind.signedReportChanged), isTrue);
      expect(store.report().isDraft, isTrue);
    });

    test('a sign-off with items outstanding is allowed but never clear', () async {
      final store = await readyStore();
      final areaId = store.register.areaList.single.id;
      final snagRecord = await store.raiseSnag(
        areaId: areaId,
        title: 'Chipped tile',
        raisedBy: 'R. Nair',
      );
      await store.markSnagFixed(
        snagId: (snagRecord!.body as SnagRaised).snagId,
        by: 'Tiling',
      );

      final outcome = await store.recordSignOff(
        signerName: 'A. Client',
        signerRole: 'Owner',
        signature: signatureOfOnePoint,
      );
      expect(outcome.ok, isTrue);
      expect(store.report().status, HandoverStatus.signedWithOutstandingItems);
      expect(store.report().has(BlockerKind.awaitingReinspection), isTrue);
    });

    test('the html report comes out of the store ready to print', () async {
      final store = await readyStore();
      final html = store.reportHtml(at: DateTime(2026, 11, 20, 16, 30));
      expect(html, startsWith('<!doctype html>'));
      expect(html, contains('Villa 12'));
      expect(html, isNot(contains('https://')));
    });
  });
}
