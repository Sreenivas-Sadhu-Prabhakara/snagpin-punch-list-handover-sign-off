import 'package:flutter_test/flutter_test.dart';
import 'package:snagpin/domain/closure_report.dart';
import 'package:snagpin/domain/dates.dart';
import 'package:snagpin/domain/project.dart';
import 'package:snagpin/domain/records.dart';
import 'package:snagpin/domain/register.dart';

import 'support.dart';

final DateTime _now = DateTime(2026, 11, 20, 16, 30);

const ProjectSettings _confirmed = ProjectSettings(
  projectName: 'Villa 12',
  contractorName: 'Kadam Interiors',
  clientName: 'A. Client',
  defectLiability: DefectLiability(
    months: 12,
    startsOn: null,
    contractReference: 'Clause 14.3',
    confirmedAgainstContract: true,
  ),
);

ClosureReport reportFor(
  List<RecordBody> bodies, {
  ProjectSettings settings = _confirmed,
}) => ClosureReport.from(
  register: registerOf(bodies),
  settings: settings,
  generatedAt: _now,
);

void main() {
  group('"no snags" is not "inspected, defect-free" (trap 11)', () {
    test('an area nobody walked is reported NOT INSPECTED', () {
      final report = reportFor([area('a1', 'Bedroom 1')]);
      final coverage = report.coverage.single;

      expect(coverage.wasInspected, isFalse);
      expect(coverage.statement, startsWith('NOT INSPECTED'));
      expect(coverage.statement, contains('makes no claim about its condition'));
      expect(coverage.statement, isNot(contains('No snags recorded')));
      expect(report.has(BlockerKind.uninspectedAreas), isTrue);
    });

    test('an inspected area with nothing found says both things', () {
      final report = reportFor([area('a1', 'Bedroom 1'), inspected('a1')]);
      final coverage = report.coverage.single;

      expect(coverage.wasInspected, isTrue);
      expect(coverage.statement, startsWith('Inspected:'));
      expect(coverage.statement, contains('1 inspection recorded by R. Nair'));
      expect(coverage.statement, contains('No snags recorded in this area'));
      expect(report.has(BlockerKind.uninspectedAreas), isFalse);
    });

    test('snags raised in an area do not count as inspecting it', () {
      final report = reportFor([
        area('a1', 'Bedroom 1'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: true),
      ]);
      final coverage = report.coverage.single;

      expect(
        coverage.wasInspected,
        isFalse,
        reason: 'closing a snag is not the same as walking the area',
      );
      expect(coverage.statement, contains('NOT INSPECTED as a whole'));
      expect(coverage.statement, contains('nothing is known about the rest'));
      expect(report.has(BlockerKind.uninspectedAreas), isTrue);
      expect(report.status, HandoverStatus.notReady);
    });

    test('coverage is counted area by area, not in aggregate', () {
      final report = reportFor([
        area('a1', 'Bedroom 1'),
        area('a2', 'Bathroom'),
        inspected('a1'),
      ]);
      expect(report.areaCount, 2);
      expect(report.inspectedAreaCount, 1);
      expect(report.uninspectedAreas, ['Bathroom']);
    });

    test('with no areas at all the report says it covers nothing', () {
      final report = reportFor(const []);
      expect(report.has(BlockerKind.noAreas), isTrue);
      expect(report.status, HandoverStatus.notReady);
    });
  });

  group('fixed-pending-reinspection is never presented as done', () {
    test('it is listed as outstanding and keeps the handover incomplete', () {
      final report = reportFor([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1', title: 'Chipped tile'),
        fixed('s1'),
      ]);

      expect(report.has(BlockerKind.awaitingReinspection), isTrue);
      expect(report.status, HandoverStatus.notReady);
      expect(report.verdict, contains('NOT complete'));
      final blocker = report.blockers.firstWhere(
        (b) => b.kind == BlockerKind.awaitingReinspection,
      );
      expect(blocker.message, contains('Chipped tile'));
      expect(blocker.message, contains('NOT re-inspected'));
    });

    test('the coverage line counts it apart from closed', () {
      final coverage = reportFor([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1'),
        fixed('s1'),
        raised('s2', 'a1'),
        fixed('s2'),
        reinspected('s2', passed: true),
      ]).coverage.single;

      expect(coverage.closed, 1);
      expect(coverage.awaitingReinspection, 1);
      expect(coverage.open, 0);
      expect(coverage.statement, contains('1 closed after re-inspection'));
      expect(
        coverage.statement,
        contains('1 marked fixed but not re-inspected'),
      );
    });

    test('a handover signed with one outstanding is never called complete', () {
      final register = registerOf([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1'),
        fixed('s1'),
      ]);
      final signedRegister = Register(
        appendTo(register.records, [
          HandoverSignedOff(
            signerName: 'A. Client',
            signerRole: 'Owner',
            signature: signatureOfOnePoint,
            acknowledgement: HandoverSignedOff.acknowledgementText,
            reportDigest: 'stale',
          ),
        ]),
      );
      final report = ClosureReport.from(
        register: signedRegister,
        settings: _confirmed,
        generatedAt: _now,
      );

      expect(report.status, HandoverStatus.signedWithOutstandingItems);
      expect(report.status.headline, 'SIGNED WITH ITEMS OUTSTANDING');
      expect(report.verdict, contains('NOT complete'));
      expect(report.verdict, contains('does not close them'));
    });
  });

  group('status', () {
    test('everything inspected and closed is ready, not complete', () {
      final report = reportFor([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: true),
      ]);

      expect(report.status, HandoverStatus.readyForSignOff);
      expect(report.blockers.map((b) => b.kind), [BlockerKind.noSignOff]);
      expect(report.verdict, contains('has not yet signed'));
    });

    test('signing a clear report is the only way to SIGNED - NO ITEMS', () {
      final clean = registerOf([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: true),
      ]);
      final before = ClosureReport.from(
        register: clean,
        settings: _confirmed,
        generatedAt: _now,
      );
      final signed = Register(
        appendTo(clean.records, [
          HandoverSignedOff(
            signerName: 'A. Client',
            signerRole: 'Owner',
            signature: signatureOfOnePoint,
            acknowledgement: HandoverSignedOff.acknowledgementText,
            reportDigest: before.digest,
            defectLiabilityMonths: 12,
          ),
        ]),
      );
      final report = ClosureReport.from(
        register: signed,
        settings: _confirmed,
        generatedAt: _now,
      );

      expect(report.status, HandoverStatus.signedAndClear);
      expect(report.blockers, isEmpty);
      expect(report.isDraft, isFalse);
    });
  });

  group('defect liability is blocking until confirmed (trap 3)', () {
    test('an unconfirmed period stamps DRAFT and refuses sign-off', () {
      final report = reportFor(
        [area('a1', 'Bedroom 1'), inspected('a1')],
        settings: const ProjectSettings(),
      );

      expect(report.has(BlockerKind.defectLiabilityNotConfirmed), isTrue);
      expect(report.isDraft, isTrue);
      expect(report.signOffRefusedBecause, contains('DRAFT'));
      expect(
        report.settings.defectLiability.reportLine,
        contains('NOT CONFIRMED'),
      );
    });

    test('months entered without the tick is still not stated', () {
      const liability = DefectLiability(months: 12);
      expect(liability.isStated, isFalse);
      expect(liability.reportLine, contains('NOT CONFIRMED'));
    });

    test('a confirmed period lifts the draft stamp', () {
      final report = reportFor([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(report.has(BlockerKind.defectLiabilityNotConfirmed), isFalse);
      expect(report.isDraft, isFalse);
      expect(report.signOffRefusedBecause, isNull);
    });
  });

  group('the digest pins what was signed', () {
    test('changing the client afterwards is reported', () {
      final clean = registerOf([area('a1', 'Bedroom 1'), inspected('a1')]);
      final asSigned = ClosureReport.from(
        register: clean,
        settings: _confirmed,
        generatedAt: _now,
      );
      final signed = Register(
        appendTo(clean.records, [
          HandoverSignedOff(
            signerName: 'A. Client',
            signerRole: 'Owner',
            signature: signatureOfOnePoint,
            acknowledgement: HandoverSignedOff.acknowledgementText,
            reportDigest: asSigned.digest,
          ),
        ]),
      );

      final unchanged = ClosureReport.from(
        register: signed,
        settings: _confirmed,
        generatedAt: _now,
      );
      expect(unchanged.has(BlockerKind.signedReportChanged), isFalse);

      final renamed = ClosureReport.from(
        register: signed,
        settings: _confirmed.copyWith(clientName: 'Somebody Else'),
        generatedAt: _now,
      );
      expect(renamed.has(BlockerKind.signedReportChanged), isTrue);
      expect(renamed.isDraft, isTrue);
    });

    test('the digest ignores when the report was produced', () {
      final register = registerOf([area('a1', 'Bedroom 1'), inspected('a1')]);
      final morning = ClosureReport.from(
        register: register,
        settings: _confirmed,
        generatedAt: DateTime(2026, 11, 20, 9),
      );
      final evening = ClosureReport.from(
        register: register,
        settings: _confirmed,
        generatedAt: DateTime(2026, 11, 20, 21),
      );
      expect(morning.digest, evening.digest);
    });
  });

  group('wording', () {
    test('the coverage caveat is on every report', () {
      expect(ClosureReport.coverageCaveat, contains('NOT INSPECTED'));
      expect(
        ClosureReport.coverageCaveat,
        contains('not a statement that an area is free of defects'),
      );
    });

    test('the generated line counts the records behind it', () {
      final report = reportFor([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(report.generatedLine, contains('from 2 records'));
      expect(report.generatedLine, contains(readableDateTime(_now)));
    });
  });
}
