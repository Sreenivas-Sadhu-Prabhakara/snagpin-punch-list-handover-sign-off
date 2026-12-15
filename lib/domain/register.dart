/// Replays the append-only register into the things the screens show.
///
/// Nothing here is stored. Every status, count and total in this app is
/// derived by walking the records in order, so there is no running total that
/// could drift away from the trail that backs it.
library;

import 'chain.dart';
import 'records.dart';


/// Where a snag stands, derived from its records.
///
/// [closed] is the only state that means somebody went back and looked. In
/// particular [fixedPendingReinspection] is NOT closed: a trade saying it is
/// done is a claim, and presenting it as a verified fix on a closure report is
/// the worst thing this app could do.
enum SnagState {
  open('Open', 'Raised, not yet assigned to anyone.'),
  assigned('Assigned', 'With a trade, not yet reported fixed.'),
  fixedPendingReinspection(
    'Fixed, awaiting re-inspection',
    'The trade says it is done. Nobody has been back to look.',
  ),
  reinspectionFailed(
    'Re-inspection failed',
    'Somebody went back and the fix did not hold. Back with the trade.',
  ),
  closed('Closed', 'Re-inspected and passed.'),
  reopened('Reopened', 'Was closed, then came back.');

  const SnagState(this.label, this.meaning);

  final String label;
  final String meaning;

  /// Everything except [closed] keeps the handover from being complete.
  bool get blocksHandover => this != SnagState.closed;

  /// The state the closure report has to call out separately: somebody has
  /// claimed a fix that nobody has checked.
  bool get awaitingVerification => this == SnagState.fixedPendingReinspection;
}

/// One snag and its whole history.
class Snag {
  Snag._({
    required this.id,
    required this.areaId,
    required this.raised,
    required this.raisedAt,
    required this.state,
    required this.trail,
    required this.trade,
    required this.assignee,
    required this.reinspectionFailures,
    required this.timesClosed,
    required this.timesReopened,
    required this.closedAt,
    required this.photoFiles,
  });

  final String id;
  final String areaId;
  final SnagRaised raised;

  /// Device clock when it was raised.
  final DateTime raisedAt;
  final SnagState state;

  /// Every record about this snag, oldest first. The evidence.
  final List<ChainedRecord> trail;

  final String trade;
  final String assignee;

  /// How many times a re-inspection has failed. Repeated failures are the
  /// thing a client most wants to see and the thing a status field hides.
  final int reinspectionFailures;
  final int timesClosed;
  final int timesReopened;

  /// Device clock of the passing re-inspection currently in force, if any.
  final DateTime? closedAt;

  final List<String> photoFiles;

  String get title => raised.title;
  SnagSeverity get severity => raised.severity;

  /// "closed, reopened and closed again" said plainly.
  String get historyLine {
    if (timesReopened > 0) {
      return 'Closed $timesClosed time${timesClosed == 1 ? '' : 's'}, '
          'reopened $timesReopened time${timesReopened == 1 ? '' : 's'}.';
    }
    if (reinspectionFailures > 0) {
      return 'Re-inspection failed $reinspectionFailures '
          'time${reinspectionFailures == 1 ? '' : 's'} before this.';
    }
    return '';
  }
}

/// An area of the property, and what has been recorded against it.
class Area {
  Area._({
    required this.id,
    required this.name,
    required this.planImageFile,
    required this.inspections,
  });

  final String id;
  final String name;

  /// The most recently attached plan or photo, if any.
  final String? planImageFile;

  /// Every recorded inspection of this area, oldest first. An empty list means
  /// nobody has said they walked it, which is not the same as it being clean.
  final List<ChainedRecord> inspections;

  bool get wasInspected => inspections.isNotEmpty;
}

/// A sign-off as it sits in the register.
class SignOff {
  const SignOff({required this.record, required this.body});

  final ChainedRecord record;
  final HandoverSignedOff body;

  DateTime get signedAtDeviceClock => record.recordedAt;
}

/// The whole register, replayed.
class Register {
  factory Register(List<ChainedRecord> records) {
    final areaOrder = <String>[];
    final areaNames = <String, String>{};
    final areaPlans = <String, String>{};
    final areaInspections = <String, List<ChainedRecord>>{};

    final snagOrder = <String>[];
    final raised = <String, SnagRaised>{};
    final raisedAt = <String, DateTime>{};
    final trails = <String, List<ChainedRecord>>{};
    final states = <String, SnagState>{};
    final trades = <String, String>{};
    final assignees = <String, String>{};
    final failures = <String, int>{};
    final closes = <String, int>{};
    final reopens = <String, int>{};
    final closedAt = <String, DateTime?>{};
    final photos = <String, List<String>>{};

    final signOffs = <SignOff>[];
    final problems = <String>[];

    void addPhoto(String snagId, String? file) {
      if (file == null || file.isEmpty) return;
      (photos[snagId] ??= <String>[]).add(file);
    }

    /// A record about a snag that was never raised means the store is damaged
    /// or was edited by hand. It is reported, never quietly dropped.
    bool knownSnag(String snagId, ChainedRecord record) {
      if (raised.containsKey(snagId)) return true;
      problems.add(
        'Record ${record.seq} (${record.body.kind}) refers to snag $snagId, '
        'which was never raised in this register.',
      );
      return false;
    }

    for (final record in records) {
      final body = record.body;
      switch (body) {
        case AreaAdded():
          if (areaNames.containsKey(body.areaId)) {
            problems.add(
              'Record ${record.seq} adds area ${body.areaId} a second time.',
            );
            continue;
          }
          areaOrder.add(body.areaId);
          areaNames[body.areaId] = body.name;
          areaInspections[body.areaId] = <ChainedRecord>[];
        case AreaPlanAttached():
          if (!areaNames.containsKey(body.areaId)) {
            problems.add(
              'Record ${record.seq} attaches a plan to area ${body.areaId}, '
              'which was never added.',
            );
            continue;
          }
          areaPlans[body.areaId] = body.imageFile;
        case AreaInspected():
          final list = areaInspections[body.areaId];
          if (list == null) {
            problems.add(
              'Record ${record.seq} records an inspection of area '
              '${body.areaId}, which was never added.',
            );
            continue;
          }
          list.add(record);
        case SnagRaised():
          if (raised.containsKey(body.snagId)) {
            problems.add(
              'Record ${record.seq} raises snag ${body.snagId} a second time.',
            );
            continue;
          }
          if (!areaNames.containsKey(body.areaId)) {
            problems.add(
              'Record ${record.seq} raises a snag in area ${body.areaId}, '
              'which was never added.',
            );
          }
          snagOrder.add(body.snagId);
          raised[body.snagId] = body;
          raisedAt[body.snagId] = record.recordedAt;
          trails[body.snagId] = <ChainedRecord>[record];
          states[body.snagId] = SnagState.open;
          trades[body.snagId] = '';
          assignees[body.snagId] = '';
          failures[body.snagId] = 0;
          closes[body.snagId] = 0;
          reopens[body.snagId] = 0;
          closedAt[body.snagId] = null;
          addPhoto(body.snagId, body.photoFile);
        case SnagAssigned():
          if (!knownSnag(body.snagId, record)) continue;
          trails[body.snagId]!.add(record);
          trades[body.snagId] = body.trade;
          assignees[body.snagId] = body.assignee;
          // Assigning never pulls a snag back out of a verified close; it is
          // the reopen record that does that, and it says so.
          if (states[body.snagId] != SnagState.closed) {
            states[body.snagId] = SnagState.assigned;
          }
        case SnagMarkedFixed():
          if (!knownSnag(body.snagId, record)) continue;
          trails[body.snagId]!.add(record);
          addPhoto(body.snagId, body.photoFile);
          states[body.snagId] = SnagState.fixedPendingReinspection;
          closedAt[body.snagId] = null;
        case SnagReinspected():
          if (!knownSnag(body.snagId, record)) continue;
          trails[body.snagId]!.add(record);
          addPhoto(body.snagId, body.photoFile);
          if (body.passed) {
            states[body.snagId] = SnagState.closed;
            closes[body.snagId] = closes[body.snagId]! + 1;
            closedAt[body.snagId] = record.recordedAt;
          } else {
            states[body.snagId] = SnagState.reinspectionFailed;
            failures[body.snagId] = failures[body.snagId]! + 1;
            closedAt[body.snagId] = null;
          }
        case SnagReopened():
          if (!knownSnag(body.snagId, record)) continue;
          trails[body.snagId]!.add(record);
          states[body.snagId] = SnagState.reopened;
          reopens[body.snagId] = reopens[body.snagId]! + 1;
          closedAt[body.snagId] = null;
        case HandoverSignedOff():
          signOffs.add(SignOff(record: record, body: body));
      }
    }

    final areas = <String, Area>{
      for (final id in areaOrder)
        id: Area._(
          id: id,
          name: areaNames[id]!,
          planImageFile: areaPlans[id],
          inspections: List.unmodifiable(areaInspections[id]!),
        ),
    };

    final snags = <String, Snag>{
      for (final id in snagOrder)
        id: Snag._(
          id: id,
          areaId: raised[id]!.areaId,
          raised: raised[id]!,
          raisedAt: raisedAt[id]!,
          state: states[id]!,
          trail: List.unmodifiable(trails[id]!),
          trade: trades[id]!,
          assignee: assignees[id]!,
          reinspectionFailures: failures[id]!,
          timesClosed: closes[id]!,
          timesReopened: reopens[id]!,
          closedAt: closedAt[id],
          photoFiles: List.unmodifiable(photos[id] ?? const <String>[]),
        ),
    };

    return Register._(
      records: List.unmodifiable(records),
      areas: Map.unmodifiable(areas),
      snags: Map.unmodifiable(snags),
      signOffs: List.unmodifiable(signOffs),
      replayProblems: List.unmodifiable(problems),
    );
  }

  Register._({
    required this.records,
    required this.areas,
    required this.snags,
    required this.signOffs,
    required this.replayProblems,
  });

  static final Register empty = Register(const []);

  final List<ChainedRecord> records;

  /// Keyed by area id, in the order the areas were added.
  final Map<String, Area> areas;

  /// Keyed by snag id, in the order they were raised.
  final Map<String, Snag> snags;

  final List<SignOff> signOffs;

  /// Records that could not be replayed - a damaged or hand-edited store.
  /// Shown prominently wherever it matters, never swallowed.
  final List<String> replayProblems;

  ChainedRecord? get lastRecord => records.isEmpty ? null : records.last;

  List<Area> get areaList => areas.values.toList(growable: false);

  List<Snag> get snagList => snags.values.toList(growable: false);

  List<Snag> snagsInArea(String areaId) =>
      snagList.where((snag) => snag.areaId == areaId).toList(growable: false);

  /// Snags somebody still has to do something about.
  List<Snag> get openSnags => snagList
      .where((snag) => snag.state.blocksHandover && !snag.state.awaitingVerification)
      .toList(growable: false);

  /// Fixed by the trade, not yet looked at. The ones a closure report must
  /// never show as done.
  List<Snag> get awaitingReinspection => snagList
      .where((snag) => snag.state.awaitingVerification)
      .toList(growable: false);

  List<Snag> get closedSnags =>
      snagList.where((snag) => snag.state == SnagState.closed).toList(growable: false);

  SignOff? get latestSignOff => signOffs.isEmpty ? null : signOffs.last;

  /// The register with these records on the end. Used by the store; appending
  /// is the only way the register ever changes.
  Register appended(ChainedRecord record) => Register([...records, record]);
}
