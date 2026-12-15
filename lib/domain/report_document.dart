/// Renders a [ClosureReport] as one self-contained HTML document.
///
/// This is the thing a client receives, so it is built to be printed: A4
/// pages, repeating table headers, no block split across a page break, and a
/// DRAFT mark that appears on every page while the report is a draft.
///
/// The document makes **no network requests of any kind**. There is no script,
/// no web font, no stylesheet link and no remote image: the stylesheet is
/// inline, the signature is inline SVG, and the content security policy in the
/// head forbids everything else. Photographs are named, not embedded, so the
/// document a client receives never carries pictures of their property out of
/// the operator's hands by accident.
library;

import 'chain.dart';
import 'closure_report.dart';
import 'dates.dart';
import 'records.dart';
import 'register.dart';
import 'signature.dart';


String _escape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _signatureSvg(CapturedSignature signature) {
  if (signature.isEmpty) {
    return '<p class="muted">No signature was drawn.</p>';
  }
  final paths = StringBuffer();
  for (final stroke in signature.strokes) {
    if (stroke.isEmpty) continue;
    final d = StringBuffer('M ${stroke.first.x} ${stroke.first.y}');
    for (final point in stroke.skip(1)) {
      d.write(' L ${point.x} ${point.y}');
    }
    paths.write('<path d="$d"/>');
  }
  return '<svg class="sig" viewBox="0 0 ${CapturedSignature.boxWidth} '
      '${CapturedSignature.boxHeight}" role="img" '
      'aria-label="Drawn signature"><g fill="none" stroke="#111" '
      'stroke-width="6" stroke-linecap="round" '
      'stroke-linejoin="round">$paths</g></svg>';
}

String _trailRow(ChainedRecord record, {String? leadCell}) {
  final body = record.body;
  final asserted = switch (body) {
    SnagRaised(:final assertedObservedOn) => assertedObservedOn,
    SnagMarkedFixed(:final assertedFixedOn) => assertedFixedOn,
    SnagReinspected(:final assertedInspectedOn) => assertedInspectedOn,
    AreaInspected(:final assertedInspectedOn) => assertedInspectedOn,
    _ => null,
  };
  final note = switch (body) {
    SnagAssigned(:final note) => note,
    SnagMarkedFixed(:final note) => note,
    SnagReinspected(:final note) => note,
    SnagReopened(:final reason) => reason,
    _ => '',
  };
  return '<tr>'
      '${leadCell == null ? '' : '<td>${_escape(leadCell)}</td>'}'
      '<td class="num">${record.seq}</td>'
      '<td>${_escape(record.body.trailLine)}'
      '${note.isEmpty ? '' : '<br><span class="muted">${_escape(note)}</span>'}'
      '</td>'
      '<td class="when">${_escape(readableDateTime(record.recordedAt))}</td>'
      '<td class="when">'
      '${asserted == null ? '<span class="muted">none given</span>' : _escape(readableDate(asserted))}'
      '</td>'
      '</tr>';
}

/// Every recorded walkthrough, with the two kinds of date side by side.
///
/// The coverage table above says how many; this says which, by whom and when,
/// because "inspected" is the claim a client is most entitled to see behind.
String _inspectionSection(Register register) {
  final rows = <String>[];
  for (final area in register.areaList) {
    for (final record in area.inspections) {
      rows.add(_trailRow(record, leadCell: area.name));
    }
  }
  if (rows.isEmpty) {
    return '<p class="warn-box">No inspection of any area has been recorded. '
        'Nothing in this report is a statement that anything was looked at.</p>';
  }
  return '<table><thead><tr><th>Area</th><th class="num">#</th>'
      '<th>What was recorded</th>'
      '<th class="when">Recorded by the device clock</th>'
      '<th class="when">Date stated by the person</th></tr></thead>'
      '<tbody>${rows.join()}</tbody></table>';
}

String _snagBlock(Snag snag, Register register) {
  final areaName = register.areas[snag.areaId]?.name ?? 'unknown area';
  final pin = snag.raised.pin;
  final rows = snag.trail.map(_trailRow).join();
  return '''
<section class="snag">
  <h3>${_escape(snag.title)}</h3>
  <p class="meta">
    <span class="tag ${snag.state == SnagState.closed ? 'ok' : 'warn'}">${_escape(snag.state.label)}</span>
    <span class="tag">${_escape(snag.severity.label)}</span>
    <span>${_escape(areaName)}</span>
    ${pin == null ? '<span class="muted">no pin - raised against the whole area</span>' : '<span class="muted">pinned at ${pin.x}, ${pin.y} of ${PlanPin.scale}</span>'}
  </p>
  <p class="meaning">${_escape(snag.state.meaning)}${snag.historyLine.isEmpty ? '' : ' ${_escape(snag.historyLine)}'}</p>
  ${snag.raised.detail.isEmpty ? '' : '<p>${_escape(snag.raised.detail)}</p>'}
  ${snag.photoFiles.isEmpty ? '' : '<p class="muted">Photographs held on the operator\'s device: ${snag.photoFiles.length}. They are not attached to this document.</p>'}
  <table class="trail">
    <thead><tr><th class="num">#</th><th>What was recorded</th><th class="when">Recorded by the device clock</th><th class="when">Date stated by the person</th></tr></thead>
    <tbody>$rows</tbody>
  </table>
</section>''';
}

String _coverageRows(ClosureReport report) => report.coverage
    .map(
      (c) => '<tr class="${c.wasInspected ? '' : 'flag'}">'
          '<td>${_escape(c.area.name)}</td>'
          '<td class="num">${c.inspectionCount}</td>'
          '<td class="num">${c.snagsRaised}</td>'
          '<td class="num">${c.closed}</td>'
          '<td class="num">${c.awaitingReinspection}</td>'
          '<td class="num">${c.open}</td>'
          '<td>${_escape(c.statement)}</td>'
          '</tr>',
    )
    .join();

String _signOffBlock(ClosureReport report) {
  final signOff = report.signOff;
  if (signOff == null) {
    return '''
<section class="block">
  <h2>Handover sign-off</h2>
  <p><strong>Not signed.</strong> No sign-off has been recorded for this handover.</p>
  <p class="muted">${_escape(CapturedSignature.whatItProves)}</p>
</section>''';
  }
  final body = signOff.body;
  return '''
<section class="block">
  <h2>Handover sign-off</h2>
  <table class="kv">
    <tbody>
      <tr><th>Signed by</th><td>${_escape(body.signerName)}</td></tr>
      <tr><th>Role, as stated</th><td>${_escape(body.signerRole)}</td></tr>
      <tr><th>Signed at (device clock)</th><td>${_escape(readableDateTime(signOff.signedAtDeviceClock))}</td></tr>
      <tr><th>Record number</th><td>${signOff.record.seq}</td></tr>
      <tr><th>Record hash (sha256)</th><td class="hash">${_escape(signOff.record.hash)}</td></tr>
      ${body.note == null ? '' : '<tr><th>Note</th><td>${_escape(body.note!)}</td></tr>'}
    </tbody>
  </table>
  <div class="sigbox">${_signatureSvg(body.signature)}</div>
  <p class="ack">Ticked by the signer: ${_escape(body.acknowledgement)}</p>
  <p class="warn-box"><strong>What this signature does and does not show.</strong>
     ${_escape(CapturedSignature.whatItProves)}</p>
</section>''';
}

/// The whole document.
String closureReportHtml(ClosureReport report, Register register) {
  final settings = report.settings;
  final title = settings.projectName.isEmpty
      ? 'Handover closure report'
      : 'Handover closure report - ${settings.projectName}';
  final blockers = report.blockers.isEmpty
      ? '<p class="ok-box">Nothing outstanding at the time this report was produced.</p>'
      : '<ul class="blockers">'
            '${report.blockers.map((b) => '<li>${_escape(b.message)}</li>').join()}'
            '</ul>';
  final snagBlocks = register.snagList.isEmpty
      ? '<p class="muted">No snags have been raised. That is a statement about '
            'this register, not about the property: see the inspection '
            'coverage table above for which areas anybody actually walked.</p>'
      : register.snagList.map((snag) => _snagBlock(snag, register)).join();

  return '''<!doctype html>
<html lang="en"${report.isDraft ? ' class="draft-doc"' : ''}>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; form-action 'none'; base-uri 'none'">
<title>${_escape(title)}</title>
<style>
  @page { size: A4; margin: 14mm; }
  * { box-sizing: border-box; }
  body { font-family: ui-sans-serif, system-ui, "Helvetica Neue", Arial, sans-serif;
         color: #111; background: #fff; margin: 0; padding: 24px;
         font-size: 12pt; line-height: 1.45; max-width: 190mm; }
  h1 { font-size: 19pt; margin: 0 0 4px; }
  h2 { font-size: 14pt; margin: 22px 0 8px; border-bottom: 2px solid #111; padding-bottom: 4px; }
  h3 { font-size: 12pt; margin: 0 0 4px; }
  p { margin: 0 0 8px; }
  .muted { color: #555; font-size: 10pt; }
  .sub { color: #333; margin-bottom: 16px; }
  .status { border: 2px solid #111; padding: 12px 14px; margin: 16px 0; }
  .status .headline { font-size: 14pt; font-weight: 700; margin: 0 0 6px; }
  .draft { border: 3px solid #b42318; color: #b42318; padding: 10px 14px;
           font-weight: 700; margin: 0 0 14px; }
  table { border-collapse: collapse; width: 100%; margin: 8px 0 4px; font-size: 10pt; }
  th, td { border: 1px solid #999; padding: 5px 7px; text-align: left; vertical-align: top; }
  thead { display: table-header-group; }
  tr { break-inside: avoid; }
  th { background: #f0f0f0; }
  td.num, th.num { text-align: right; width: 4.5em; }
  td.when, th.when { width: 8.5em; }
  td.hash { font-family: ui-monospace, "SFMono-Regular", Menlo, monospace;
            font-size: 8pt; word-break: break-all; }
  tr.flag td { background: #fdeaea; }
  .kv th { width: 13em; }
  .block, .snag { break-inside: avoid; margin-bottom: 18px; }
  .snag { border-left: 4px solid #999; padding-left: 12px; }
  .meta { font-size: 10pt; margin-bottom: 4px; }
  .meaning { font-size: 10pt; color: #333; }
  .tag { display: inline-block; border: 1px solid #999; padding: 0 6px;
         margin-right: 6px; font-size: 9pt; }
  .tag.ok { border-color: #15803d; color: #15803d; }
  .tag.warn { border-color: #b42318; color: #b42318; }
  .blockers { margin: 0 0 8px; padding-left: 20px; }
  .blockers li { margin-bottom: 6px; break-inside: avoid; }
  .ok-box { border: 1px solid #15803d; padding: 8px 10px; }
  .warn-box { border: 1px solid #b42318; padding: 8px 10px; font-size: 10pt; }
  .caveat { background: #f6f6f6; border: 1px solid #999; padding: 8px 10px; font-size: 10pt; }
  .sigbox { border: 1px solid #999; padding: 8px; width: 90mm; margin: 8px 0; }
  .sig { width: 100%; height: auto; display: block; }
  .ack { font-size: 10pt; }
  footer { margin-top: 24px; border-top: 1px solid #999; padding-top: 8px;
           font-size: 9pt; color: #555; }
  @media print {
    body { padding: 0; font-size: 10.5pt; }
    a { color: #111; text-decoration: none; }
    /* A draft that runs to four pages must say DRAFT on all four. A fixed
       banner overlaps the text on every page after the first, so the mark is
       a page background instead: it repeats, and it cannot cover a word. */
    html.draft-doc {
      background-image: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='320' height='220'><text x='10' y='140' transform='rotate(-24 160 110)' font-family='Helvetica,Arial,sans-serif' font-size='46' font-weight='700' fill='%23b42318' fill-opacity='0.09'>DRAFT</text></svg>");
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    /* The page is white; let the mark through it. */
    html.draft-doc body { background: transparent; }
  }
</style>
</head>
<body>
${report.isDraft ? '<div class="draft">DRAFT - NOT FOR ISSUE. ${_escape(report.signOffRefusedBecause ?? '')}</div>' : ''}
<h1>${_escape(title)}</h1>
<p class="sub">
  ${settings.contractorName.isEmpty ? '' : 'Handed over by ${_escape(settings.contractorName)}. '}
  ${settings.clientName.isEmpty ? '' : 'Prepared for ${_escape(settings.clientName)}. '}
  ${_escape(report.generatedLine)}
</p>

<div class="status">
  <p class="headline">${_escape(report.status.headline)}</p>
  <p>${_escape(report.verdict)}</p>
</div>

<section class="block">
  <h2>Outstanding items</h2>
  $blockers
</section>

<section class="block">
  <h2>Inspection coverage</h2>
  <p class="muted">${report.inspectedAreaCount} of ${report.areaCount} areas have a recorded inspection.</p>
  <table>
    <thead><tr><th>Area</th><th class="num">Insp.</th><th class="num">Snags</th><th class="num">Closed</th><th class="num">Await</th><th class="num">Open</th><th>What this report states</th></tr></thead>
    <tbody>${_coverageRows(report)}</tbody>
  </table>
  <p class="caveat">${_escape(ClosureReport.coverageCaveat)}</p>
</section>

<section class="block">
  <h2>Inspection records</h2>
  ${_inspectionSection(register)}
</section>

<section class="block">
  <h2>Defect liability</h2>
  <p>${_escape(settings.defectLiability.reportLine)}</p>
  <p class="muted">${_escape(DefectLiabilityNote.text)}</p>
</section>

${_signOffBlock(report)}

<section class="block">
  <h2>Register integrity</h2>
  <p>${_escape(report.chainCheck.summary)}</p>
  ${report.chainCheck.clockWentBackAt.isEmpty ? '' : '<p class="muted">The device clock went backwards at record(s) ${report.chainCheck.clockWentBackAt.join(', ')}. The order records were written in is still fixed by the chain; the times beside them are only as good as the clock.</p>'}
  ${report.replayProblems.isEmpty ? '' : '<ul class="blockers">${report.replayProblems.map((p) => '<li>${_escape(p)}</li>').join()}</ul>'}
  <p class="muted">${_escape(ChainCheckNote.limits)}</p>
</section>

<h2>Snag register</h2>
<p class="muted">Every record for every snag, in the order it was written. Nothing here was edited or removed; a correction is a later record.</p>
$snagBlocks

<footer>
  Produced by SnagPin, part of Open MSME. Open-source, runs on one device, makes no network calls.
  Daily progress evidence for the same job is a separate record kept in DPRSnap.
</footer>
</body>
</html>
''';
}

/// The chain's limits, repeated here so the document stands on its own.
class ChainCheckNote {
  ChainCheckNote._();

  static const String limits =
      'Each record in this register carries a sha256 hash of the record before '
      'it together with its own contents, so a record cannot be changed or '
      'removed after the fact without the chain failing to re-walk. That is '
      'all it shows. It does not prove who wrote a record, that a date a '
      'person typed is true, or that the work was done.';
}

/// Printed under the defect-liability block.
class DefectLiabilityNote {
  DefectLiabilityNote._();

  static const String text =
      'The defect-liability period is a term of the contract for this job. It '
      'is not set by statute in India or the Philippines and it varies from '
      'contract to contract. SnagPin stores what the operator entered and '
      'names the clause they cited; it does not supply a period, check one, or '
      'advise on one. Read the contract.';
}
