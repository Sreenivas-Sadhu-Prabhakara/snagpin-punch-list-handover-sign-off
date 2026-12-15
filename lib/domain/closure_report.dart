/// The handover closure report: what the client actually receives.
///
/// Two claims are kept apart here on purpose, because conflating them is the
/// worst thing this tool could do:
///
/// * **No snags were recorded in this area.** Says only that nobody wrote
///   anything down.
/// * **This area was inspected and nothing was found.** Says somebody walked
///   it and looked.
///
/// An area with no snags and no recorded inspection gets the first sentence
/// and never the second. Inspection coverage is modelled separately from the
/// snag count for exactly this reason, and the report prints which areas were
/// actually inspected.
library;

import 'chain.dart';
import 'dates.dart';
import 'project.dart';
import 'records.dart';
import 'register.dart';


/// Why a handover is not complete. Typed so the app and its tests can act on
/// each reason rather than matching on prose.
enum BlockerKind {
  openSnags,
  awaitingReinspection,
  uninspectedAreas,
  noAreas,
  defectLiabilityNotConfirmed,
  registerProblems,
  chainNotIntact,
  noSignOff,
  signedReportChanged,
}

class Blocker {
  const Blocker(this.kind, this.message);

  final BlockerKind kind;
  final String message;
}

/// Where the handover stands. There is no value that means "complete with
/// outstanding items".
enum HandoverStatus {
  /// Items outstanding, nothing signed.
  notReady('NOT READY FOR HANDOVER'),

  /// Nothing outstanding, waiting for the client to sign.
  readyForSignOff('READY FOR SIGN-OFF'),

  /// Signed, but items are still outstanding. The report lists every one.
  signedWithOutstandingItems('SIGNED WITH ITEMS OUTSTANDING'),

  /// Signed, and nothing outstanding at the time this report was produced.
  signedAndClear('SIGNED - NO ITEMS OUTSTANDING');

  const HandoverStatus(this.headline);

  final String headline;
}

/// What is known about one area, with inspection and snags kept apart.
class AreaCoverage {
  const AreaCoverage({
    required this.area,
    required this.inspectionCount,
    required this.inspectors,
    required this.lastInspectionRecordedAt,
    required this.lastAssertedInspectionDate,
    required this.snagsRaised,
    required this.closed,
    required this.awaitingReinspection,
    required this.open,
  });

  final Area area;

  /// How many walkthroughs of this area were recorded. Zero is the case the
  /// whole class exists for.
  final int inspectionCount;
  final List<String> inspectors;
  final DateTime? lastInspectionRecordedAt;
  final DateTime? lastAssertedInspectionDate;

  final int snagsRaised;
  final int closed;
  final int awaitingReinspection;
  final int open;

  bool get wasInspected => inspectionCount > 0;

  /// The exact sentence the report prints for this area. The only place in the
  /// app allowed to say something about an area's condition.
  String get statement {
    if (!wasInspected) {
      if (snagsRaised == 0) {
        return 'NOT INSPECTED. No inspection of this area has been recorded '
            'and no snags have been raised in it. This report makes no claim '
            'about its condition.';
      }
      return 'NOT INSPECTED as a whole. $snagsRaised '
          'snag${snagsRaised == 1 ? '' : 's'} '
          '${snagsRaised == 1 ? 'was' : 'were'} raised here, but no '
          'walkthrough of the area has been recorded, so nothing is known '
          'about the rest of it. ${_snagBreakdown()}';
    }
    final walks = '$inspectionCount '
        'inspection${inspectionCount == 1 ? '' : 's'} recorded'
        '${inspectors.isEmpty ? '' : ' by ${inspectors.join(', ')}'}';
    if (snagsRaised == 0) {
      return 'Inspected: $walks. No snags recorded in this area.';
    }
    return 'Inspected: $walks. $snagsRaised '
        'snag${snagsRaised == 1 ? '' : 's'} raised. ${_snagBreakdown()}';
  }

  String _snagBreakdown() =>
      '$closed closed after re-inspection, $awaitingReinspection marked fixed '
      'but not re-inspected, $open still open.';
}

/// The report itself: a value built from the register, never stored.
class ClosureReport {
  ClosureReport._({
    required this.settings,
    required this.generatedAt,
    required this.coverage,
    required this.openSnags,
    required this.awaitingReinspection,
    required this.closedSnags,
    required this.uninspectedAreas,
    required this.chainCheck,
    required this.signOff,
    required this.blockers,
    required this.status,
    required this.replayProblems,
    required this.recordCount,
  });

  /// Builds the report for a register as it stands.
  ///
  /// [verifySignedDigest] is false only for the inner rebuild that checks a
  /// stored sign-off digest, which would otherwise recurse.
  factory ClosureReport.from({
    required Register register,
    required ProjectSettings settings,
    required DateTime generatedAt,
    ChainCheck? chainCheck,
    bool verifySignedDigest = true,
  }) {
    final check = chainCheck ?? verifyChain(register.records);

    final coverage = <AreaCoverage>[];
    for (final area in register.areaList) {
      final snags = register.snagsInArea(area.id);
      final inspectorNames = <String>[];
      for (final record in area.inspections) {
        final body = record.body;
        if (body is AreaInspected && body.inspector.isNotEmpty) {
          if (!inspectorNames.contains(body.inspector)) {
            inspectorNames.add(body.inspector);
          }
        }
      }
      DateTime? assertedDate;
      if (area.inspections.isNotEmpty) {
        final body = area.inspections.last.body;
        if (body is AreaInspected) assertedDate = body.assertedInspectedOn;
      }
      coverage.add(
        AreaCoverage(
          area: area,
          inspectionCount: area.inspections.length,
          inspectors: List.unmodifiable(inspectorNames),
          lastInspectionRecordedAt: area.inspections.isEmpty
              ? null
              : area.inspections.last.recordedAt,
          lastAssertedInspectionDate: assertedDate,
          snagsRaised: snags.length,
          closed: snags.where((s) => s.state == SnagState.closed).length,
          awaitingReinspection:
              snags.where((s) => s.state.awaitingVerification).length,
          open: snags
              .where((s) => s.state.blocksHandover && !s.state.awaitingVerification)
              .length,
        ),
      );
    }

    final uninspected = coverage
        .where((c) => !c.wasInspected)
        .map((c) => c.area.name)
        .toList(growable: false);

    final openSnags = register.openSnags;
    final awaiting = register.awaitingReinspection;
    final signOff = register.latestSignOff;

    // The register's own chain covers every record, but the project and
    // contract details live outside it. The sign-off stores a digest of the
    // report it was signed against, so renaming the client or changing the
    // liability terms after the client signed shows up here.
    String? signedReportDrift;
    if (signOff != null && verifySignedDigest) {
      final at = register.records.indexOf(signOff.record);
      if (at >= 0) {
        final asSigned = ClosureReport.from(
          register: Register(register.records.sublist(0, at)),
          settings: settings,
          generatedAt: generatedAt,
          verifySignedDigest: false,
        );
        if (asSigned.digest != signOff.body.reportDigest) {
          signedReportDrift =
              'The project or contract details have changed since the client '
              'signed. The report they signed does not match this one. Their '
              'signature stands only for what it was shown beside.';
        }
      }
    }

    final blockers = <Blocker>[
      if (register.areaList.isEmpty)
        const Blocker(
          BlockerKind.noAreas,
          'No areas have been added, so nothing has been inspected and this '
          'report covers nothing.',
        ),
      if (uninspected.isNotEmpty)
        Blocker(
          BlockerKind.uninspectedAreas,
          '${uninspected.length} '
          'area${uninspected.length == 1 ? '' : 's'} with no recorded '
          'inspection: ${uninspected.join(', ')}. No statement can be made '
          'about these areas.',
        ),
      if (awaiting.isNotEmpty)
        Blocker(
          BlockerKind.awaitingReinspection,
          '${awaiting.length} snag${awaiting.length == 1 ? '' : 's'} marked '
          'fixed but NOT re-inspected: '
          '${awaiting.map((s) => s.title).join('; ')}. A fix nobody has '
          'checked is not a closed snag.',
        ),
      if (openSnags.isNotEmpty)
        Blocker(
          BlockerKind.openSnags,
          '${openSnags.length} snag${openSnags.length == 1 ? '' : 's'} still '
          'open: ${openSnags.map((s) => s.title).join('; ')}.',
        ),
      if (!settings.defectLiability.isStated)
        const Blocker(
          BlockerKind.defectLiabilityNotConfirmed,
          'The defect-liability period has not been entered and confirmed '
          'against the contract, so this report cannot state when the period '
          'ends.',
        ),
      if (register.replayProblems.isNotEmpty)
        Blocker(
          BlockerKind.registerProblems,
          'The register could not be fully replayed: '
          '${register.replayProblems.length} '
          'problem${register.replayProblems.length == 1 ? '' : 's'}. This '
          'report may be incomplete.',
        ),
      if (!check.intact)
        Blocker(BlockerKind.chainNotIntact, check.summary),
      if (signedReportDrift != null)
        Blocker(BlockerKind.signedReportChanged, signedReportDrift),
      if (signOff == null)
        const Blocker(
          BlockerKind.noSignOff,
          'No handover sign-off has been recorded.',
        ),
    ];

    final outstanding = blockers
        .where((b) => b.kind != BlockerKind.noSignOff)
        .isNotEmpty;

    final HandoverStatus status;
    if (signOff == null) {
      status = outstanding
          ? HandoverStatus.notReady
          : HandoverStatus.readyForSignOff;
    } else {
      status = outstanding
          ? HandoverStatus.signedWithOutstandingItems
          : HandoverStatus.signedAndClear;
    }

    return ClosureReport._(
      settings: settings,
      generatedAt: generatedAt,
      coverage: List.unmodifiable(coverage),
      openSnags: openSnags,
      awaitingReinspection: awaiting,
      closedSnags: register.closedSnags,
      uninspectedAreas: List.unmodifiable(uninspected),
      chainCheck: check,
      signOff: signOff,
      blockers: List.unmodifiable(blockers),
      status: status,
      replayProblems: register.replayProblems,
      recordCount: register.records.length,
    );
  }

  final ProjectSettings settings;
  final DateTime generatedAt;
  final List<AreaCoverage> coverage;
  final List<Snag> openSnags;
  final List<Snag> awaitingReinspection;
  final List<Snag> closedSnags;
  final List<String> uninspectedAreas;
  final ChainCheck chainCheck;
  final SignOff? signOff;
  final List<Blocker> blockers;
  final HandoverStatus status;
  final List<String> replayProblems;
  final int recordCount;

  int get areaCount => coverage.length;
  int get inspectedAreaCount => coverage.where((c) => c.wasInspected).length;
  int get totalSnags => coverage.fold(0, (sum, c) => sum + c.snagsRaised);

  bool has(BlockerKind kind) => blockers.any((b) => b.kind == kind);

  /// The substantive facts of this report, in a fixed order, excluding the
  /// time it was produced and any sign-off. A sign-off stores
  /// `sha256(digestInput)` so the details it was signed beside are pinned.
  String get digestInput => [
    'snagpin-report-v1',
    settings.projectName,
    settings.contractorName,
    settings.clientName,
    '${settings.defectLiability.months ?? ''}',
    settings.defectLiability.startsOn == null
        ? ''
        : ymd(settings.defectLiability.startsOn!),
    settings.defectLiability.contractReference,
    '${settings.defectLiability.confirmedAgainstContract}',
    'records=$recordCount',
    for (final c in coverage)
      [
        c.area.id,
        c.area.name,
        'inspections=${c.inspectionCount}',
        'raised=${c.snagsRaised}',
        'closed=${c.closed}',
        'awaiting=${c.awaitingReinspection}',
        'open=${c.open}',
      ].join(','),
  ].join('\u001e');

  String get digest => sha256Hex(digestInput);

  /// DRAFT is structural, not decorative. Anything that would make a figure on
  /// this report unsafe to rely on stamps it, and a DRAFT report cannot be
  /// signed off.
  bool get isDraft =>
      has(BlockerKind.defectLiabilityNotConfirmed) ||
      has(BlockerKind.chainNotIntact) ||
      has(BlockerKind.registerProblems) ||
      has(BlockerKind.signedReportChanged);

  /// Why sign-off is refused, or null if it may proceed.
  String? get signOffRefusedBecause {
    if (!isDraft) return null;
    final reasons = blockers
        .where(
          (b) =>
              b.kind == BlockerKind.defectLiabilityNotConfirmed ||
              b.kind == BlockerKind.chainNotIntact ||
              b.kind == BlockerKind.registerProblems ||
              b.kind == BlockerKind.signedReportChanged,
        )
        .map((b) => b.message)
        .join(' ');
    return 'This report is a DRAFT and cannot be signed off. $reasons';
  }

  /// The one sentence under the headline. Never says complete while anything
  /// is outstanding.
  String get verdict {
    switch (status) {
      case HandoverStatus.notReady:
        return 'This handover is NOT complete. '
            '${blockers.length} item${blockers.length == 1 ? '' : 's'} '
            'outstanding, listed below.';
      case HandoverStatus.readyForSignOff:
        return 'Every area listed below has a recorded inspection and every '
            'snag raised has been re-inspected and closed. Nothing is '
            'outstanding at the time this report was produced. The client has '
            'not yet signed.';
      case HandoverStatus.signedWithOutstandingItems:
        final count = blockers.where((b) => b.kind != BlockerKind.noSignOff).length;
        return 'Signed, but this handover is NOT complete: $count '
            'item${count == 1 ? '' : 's'} outstanding, listed below. The '
            'signature does not close them.';
      case HandoverStatus.signedAndClear:
        return 'Signed, with nothing outstanding at the time this report was '
            'produced. Every area listed below has a recorded inspection and '
            'every snag raised has been re-inspected and closed.';
    }
  }

  /// Printed under the coverage table on every report, signed or not.
  static const String coverageCaveat =
      'This report states which areas were inspected and which were not. An '
      'area with no recorded inspection is reported as NOT INSPECTED, whether '
      'or not any snags were raised in it. "No snags recorded" means only that '
      'nothing was written down; it is not a statement that an area is free of '
      'defects.';

  String get generatedLine =>
      'Produced by SnagPin on this device at ${readableDateTime(generatedAt)} '
      'from $recordCount record${recordCount == 1 ? '' : 's'}.';
}
