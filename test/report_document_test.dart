import 'package:flutter_test/flutter_test.dart';
import 'package:snagpin/domain/closure_report.dart';
import 'package:snagpin/domain/project.dart';
import 'package:snagpin/domain/records.dart';
import 'package:snagpin/domain/report_document.dart';
import 'package:snagpin/domain/signature.dart';

import 'support.dart';

final DateTime _now = DateTime(2026, 11, 20, 16, 30);

const ProjectSettings _settings = ProjectSettings(
  projectName: 'Villa 12',
  contractorName: 'Kadam Interiors',
  clientName: 'A. Client',
  defectLiability: DefectLiability(
    months: 12,
    contractReference: 'Clause 14.3',
    confirmedAgainstContract: true,
  ),
);

({String html, ClosureReport report}) render(
  List<RecordBody> bodies, {
  ProjectSettings settings = _settings,
}) {
  final register = registerOf(bodies);
  final report = ClosureReport.from(
    register: register,
    settings: settings,
    generatedAt: _now,
  );
  return (html: closureReportHtml(report, register), report: report);
}

void main() {
  group('the document stands on its own', () {
    test('it is a complete HTML document', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.html, startsWith('<!doctype html>'));
      expect(out.html.trimRight(), endsWith('</html>'));
      expect(out.html, contains('<title>Handover closure report - Villa 12'));
    });

    test('nothing is fetched from anywhere', () {
      final out = render([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1'),
      ]);
      // The only absolute URI in the document is the SVG XML namespace, which
      // is an identifier rather than a fetch: no browser requests it. A real
      // browser check backs this up by counting requests.
      final uris = RegExp(r'https?://[^\s"\x27)]+')
          .allMatches(out.html)
          .map((match) => match.group(0)!)
          .toSet();
      expect(uris, {'http://www.w3.org/2000/svg'});
      expect(out.html, isNot(contains('<script')));
      expect(out.html, isNot(contains('<link')));
      expect(out.html, isNot(contains('@import')));
      expect(out.html, isNot(contains('src=')));
      expect(
        RegExp(r'url\((?!"data:)').hasMatch(out.html),
        isFalse,
        reason: 'the only url() in the stylesheet is an inline data image',
      );
      expect(out.html, contains("default-src 'none'"));
    });

    test('it is laid out for print', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.html, contains('@page { size: A4;'));
      expect(out.html, contains('@media print'));
      expect(
        out.html,
        contains('thead { display: table-header-group; }'),
        reason: 'a long snag table must repeat its header on every page',
      );
      expect(out.html, contains('.block, .snag { break-inside: avoid;'));
    });

    test('every string in it is ASCII', () {
      final out = render([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1'),
        fixed('s1'),
      ]);
      final offenders = out.html.codeUnits.where((unit) => unit > 127);
      expect(offenders, isEmpty);
    });

    test('text from a person is escaped, not injected', () {
      final out = render([
        area('a1', '<script>alert(1)</script>'),
        inspected('a1'),
      ]);
      expect(out.html, isNot(contains('<script>alert(1)')));
      expect(out.html, contains('&lt;script&gt;alert(1)'));
    });
  });

  group('what the document states', () {
    test('an uninspected area is printed as NOT INSPECTED and flagged', () {
      final out = render([area('a1', 'Bathroom')]);
      expect(out.html, contains('NOT INSPECTED'));
      expect(out.html, contains('tr class="flag"'));
      expect(out.html, contains('NOT READY FOR HANDOVER'));
    });

    test('the coverage caveat is printed under the table', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.html, contains('not a statement that an area is free'));
    });

    test('an empty snag register does not read as all clear', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.html, contains('No snags have been raised'));
      expect(
        out.html,
        contains('That is a statement about this register, not about the'),
      );
    });

    test('a failed re-inspection is printed in the trail', () {
      final out = render([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        raised('s1', 'a1', title: 'Chipped tile'),
        fixed('s1'),
        reinspected('s1', passed: false, note: 'Still chipped'),
        fixed('s1'),
        reinspected('s1', passed: true),
      ]);
      expect(out.html, contains('FAILED, back to the trade'));
      expect(out.html, contains('Still chipped'));
      expect(out.html, contains('passed, snag closed'));
    });

    test('the two date columns are labelled apart', () {
      final out = render([
        area('a1', 'Bedroom 1'),
        inspected('a1', on: DateTime(2026, 11, 1)),
        inspected('a1', inspector: 'S. Reyes'),
      ]);
      expect(out.html, contains('Recorded by the device clock'));
      expect(out.html, contains('Date stated by the person'));
      expect(out.html, contains('1 Nov 2026'), reason: 'the asserted date');
      expect(
        out.html,
        contains('none given'),
        reason: 'an inspection with no asserted date says so, not nothing',
      );
    });

    test('a draft is stamped and says why', () {
      final out = render(
        [area('a1', 'Bedroom 1'), inspected('a1')],
        settings: const ProjectSettings(projectName: 'Villa 12'),
      );
      expect(out.report.isDraft, isTrue);
      expect(out.html, contains('DRAFT - NOT FOR ISSUE'));
      expect(
        out.html,
        contains('<html lang="en" class="draft-doc">'),
        reason: 'the DRAFT mark repeats on every printed page',
      );
      expect(out.html, contains('html.draft-doc {'));
    });

    test('a report that is not a draft carries no stamp', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.report.isDraft, isFalse);
      expect(out.html, isNot(contains('DRAFT - NOT FOR ISSUE')));
      expect(out.html, contains('<html lang="en">'));
    });
  });

  group('the signature block', () {
    test('an unsigned report says so and still states the caveat', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.html, contains('<strong>Not signed.</strong>'));
      expect(out.html, contains('It does not check who they are'));
      expect(out.html, isNot(contains('verified signature')));
      expect(out.html, isNot(contains('legally binding')));
    });

    test('a signature is drawn as inline SVG with the caveat beside it', () {
      final register = registerOf([
        area('a1', 'Bedroom 1'),
        inspected('a1'),
        HandoverSignedOff(
          signerName: 'A. Client',
          signerRole: 'Owner',
          signature: signatureOfOnePoint,
          acknowledgement: HandoverSignedOff.acknowledgementText,
          reportDigest: 'x',
        ),
      ]);
      final html = closureReportHtml(
        ClosureReport.from(
          register: register,
          settings: _settings,
          generatedAt: _now,
        ),
        register,
      );

      expect(html, contains('<svg class="sig"'));
      expect(html, contains('M 100 200 L 400 260'));
      expect(html, contains('What this signature does and does not show'));
      expect(html, contains('Role, as stated'));
      expect(html, contains('Signed at (device clock)'));
      expect(html, contains('Record hash (sha256)'));
      expect(html, contains(HandoverSignedOff.acknowledgementText));
    });

    test('the honest statement never claims identity', () {
      expect(
        CapturedSignature.whatItProves,
        contains('does not check who they are'),
      );
      expect(
        CapturedSignature.whatItProves.toLowerCase(),
        isNot(contains('verified')),
      );
      expect(
        CapturedSignature.whatItProves.toLowerCase(),
        isNot(contains('legally binding')),
      );
    });
  });

  group('cross-reference', () {
    test('daily progress evidence points at the sibling tool', () {
      final out = render([area('a1', 'Bedroom 1'), inspected('a1')]);
      expect(out.html, contains('DPRSnap'));
    });
  });
}
