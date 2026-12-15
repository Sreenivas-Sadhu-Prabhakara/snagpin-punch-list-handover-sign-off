/// Everything that can be written into the register.
///
/// There is no record kind for editing or deleting anything, and there never
/// will be. A punch list is the evidence in a defect dispute: a snag that was
/// closed, reopened and closed again has to read exactly that way years later.
/// A correction is a new record that says what changed and why, sitting after
/// the record it corrects.
library;

import 'chain.dart';
import 'dates.dart';
import 'signature.dart';


/// How bad the person who raised it says the snag is.
///
/// A label the operator chooses, not a classification from any standard. The
/// app attaches no rule to it beyond showing safety items first.
enum SnagSeverity {
  minor('minor', 'Minor'),
  major('major', 'Major'),
  safety('safety', 'Safety');

  const SnagSeverity(this.storageName, this.label);

  final String storageName;
  final String label;

  static SnagSeverity fromStorage(Object? raw) => values.firstWhere(
    (value) => value.storageName == raw,
    orElse: () => throw FormatException('unknown severity: $raw'),
  );
}

/// A point on an area's floor plan or photo, in per-mille of the image's width
/// and height, so a pin stays put whatever size the image is shown at.
class PlanPin {
  const PlanPin(this.x, this.y);

  final int x;
  final int y;

  /// The coordinate space: 0 to 1000 across and down the image.
  static const int scale = 1000;

  Map<String, Object?> toJson() => {'x': x, 'y': y};

  static PlanPin? fromJson(Object? json) {
    if (json == null) return null;
    if (json is! Map) throw const FormatException('pin is not an object');
    final x = json['x'];
    final y = json['y'];
    if (x is! int || y is! int) {
      throw const FormatException('pin has non-integer coordinates');
    }
    return PlanPin(x, y);
  }

  String canonicalV1() => '$x,$y';
}

/// Base class of every record body.
sealed class RecordBody {
  const RecordBody();

  /// The stored discriminator.
  String get kind;

  Map<String, Object?> toJson();

  /// The bytes this body contributes to the record hash under
  /// [entryVersionV1]. Field order is fixed here for ever.
  String canonicalV1();

  /// One line for the trail in the UI and on the closure report.
  String get trailLine;

  static RecordBody fromJson(Object? json) {
    if (json is! Map) throw const FormatException('record body is not an object');
    final kind = json['kind'];
    switch (kind) {
      case AreaAdded.kindName:
        return AreaAdded.fromJson(json);
      case AreaPlanAttached.kindName:
        return AreaPlanAttached.fromJson(json);
      case AreaInspected.kindName:
        return AreaInspected.fromJson(json);
      case SnagRaised.kindName:
        return SnagRaised.fromJson(json);
      case SnagAssigned.kindName:
        return SnagAssigned.fromJson(json);
      case SnagMarkedFixed.kindName:
        return SnagMarkedFixed.fromJson(json);
      case SnagReinspected.kindName:
        return SnagReinspected.fromJson(json);
      case SnagReopened.kindName:
        return SnagReopened.fromJson(json);
      case HandoverSignedOff.kindName:
        return HandoverSignedOff.fromJson(json);
      default:
        throw FormatException('unknown record kind: $kind');
    }
  }
}

String _requireString(Map<Object?, Object?> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('$key is missing or not text');
  return value;
}

String _optionalString(Map<Object?, Object?> json, String key) {
  final value = json[key];
  return value is String ? value : '';
}

String? _nullableString(Map<Object?, Object?> json, String key) {
  final value = json[key];
  return value is String && value.isNotEmpty ? value : null;
}

/// An area of the property that the walkthrough covers: "Unit 302 bedroom 1",
/// "Lobby", "Terrace".
///
/// Areas are added and never removed. Deleting an area would hide the snags
/// and the inspections recorded against it, which is exactly the kind of quiet
/// loss this register exists to prevent.
class AreaAdded extends RecordBody {
  const AreaAdded({required this.areaId, required this.name});

  static const String kindName = 'area_added';

  final String areaId;
  final String name;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'areaId': areaId,
    'name': name,
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('areaId', areaId),
    MapEntry('name', name),
  ]);

  @override
  String get trailLine => 'Area added: $name';

  static AreaAdded fromJson(Map<Object?, Object?> json) => AreaAdded(
    areaId: _requireString(json, 'areaId'),
    name: _requireString(json, 'name'),
  );
}

/// A floor plan or photo pinned snags will sit on.
///
/// Attaching a newer image supersedes the older one; both records stay, so it
/// is visible that the plan changed and when.
class AreaPlanAttached extends RecordBody {
  const AreaPlanAttached({
    required this.areaId,
    required this.imageFile,
    required this.note,
  });

  static const String kindName = 'area_plan_attached';

  final String areaId;

  /// Bare filename inside the app's own private folder. Never a path, never
  /// anything that names the client or the unit: see the README.
  final String imageFile;
  final String note;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'areaId': areaId,
    'imageFile': imageFile,
    'note': note,
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('areaId', areaId),
    MapEntry('imageFile', imageFile),
    MapEntry('note', note),
  ]);

  @override
  String get trailLine =>
      'Plan or photo attached to the area${note.isEmpty ? '' : ': $note'}';

  static AreaPlanAttached fromJson(Map<Object?, Object?> json) =>
      AreaPlanAttached(
        areaId: _requireString(json, 'areaId'),
        imageFile: _requireString(json, 'imageFile'),
        note: _optionalString(json, 'note'),
      );
}

/// Somebody walked this area and looked at it.
///
/// This is deliberately a different record from a snag. "No snags recorded"
/// and "inspected, nothing found" are different claims, and the closure report
/// is only allowed to make the second one about an area that has one of these.
class AreaInspected extends RecordBody {
  const AreaInspected({
    required this.areaId,
    required this.inspector,
    required this.note,
    required this.assertedInspectedOn,
  });

  static const String kindName = 'area_inspected';

  final String areaId;
  final String inspector;
  final String note;

  /// The date the inspector says the walk happened. A claim, not a fact: the
  /// record's own time is the device clock.
  final DateTime? assertedInspectedOn;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'areaId': areaId,
    'inspector': inspector,
    'note': note,
    if (assertedInspectedOn != null)
      'assertedInspectedOn': ymd(assertedInspectedOn!),
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('areaId', areaId),
    MapEntry('inspector', inspector),
    MapEntry('note', note),
    MapEntry(
      'assertedInspectedOn',
      assertedInspectedOn == null ? null : ymd(assertedInspectedOn!),
    ),
  ]);

  @override
  String get trailLine => 'Area inspected by $inspector';

  static AreaInspected fromJson(Map<Object?, Object?> json) => AreaInspected(
    areaId: _requireString(json, 'areaId'),
    inspector: _requireString(json, 'inspector'),
    note: _optionalString(json, 'note'),
    assertedInspectedOn: parseYmd(json['assertedInspectedOn']),
  );
}

/// A defect, as first noted.
class SnagRaised extends RecordBody {
  const SnagRaised({
    required this.snagId,
    required this.areaId,
    required this.title,
    required this.detail,
    required this.severity,
    required this.raisedBy,
    this.pin,
    this.photoFile,
    this.assertedObservedOn,
  });

  static const String kindName = 'snag_raised';

  final String snagId;
  final String areaId;
  final String title;
  final String detail;
  final SnagSeverity severity;
  final String raisedBy;

  /// Where on the area's plan or photo it sits. Null means the snag is against
  /// the whole area rather than a point in it.
  final PlanPin? pin;
  final String? photoFile;
  final DateTime? assertedObservedOn;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'snagId': snagId,
    'areaId': areaId,
    'title': title,
    'detail': detail,
    'severity': severity.storageName,
    'raisedBy': raisedBy,
    if (pin != null) 'pin': pin!.toJson(),
    if (photoFile != null) 'photoFile': photoFile,
    if (assertedObservedOn != null)
      'assertedObservedOn': ymd(assertedObservedOn!),
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('snagId', snagId),
    MapEntry('areaId', areaId),
    MapEntry('title', title),
    MapEntry('detail', detail),
    MapEntry('severity', severity.storageName),
    MapEntry('raisedBy', raisedBy),
    MapEntry('pin', pin?.canonicalV1()),
    MapEntry('photoFile', photoFile),
    MapEntry(
      'assertedObservedOn',
      assertedObservedOn == null ? null : ymd(assertedObservedOn!),
    ),
  ]);

  @override
  String get trailLine => 'Raised by $raisedBy (${severity.label}): $title';

  static SnagRaised fromJson(Map<Object?, Object?> json) => SnagRaised(
    snagId: _requireString(json, 'snagId'),
    areaId: _requireString(json, 'areaId'),
    title: _requireString(json, 'title'),
    detail: _optionalString(json, 'detail'),
    severity: SnagSeverity.fromStorage(json['severity']),
    raisedBy: _optionalString(json, 'raisedBy'),
    pin: PlanPin.fromJson(json['pin']),
    photoFile: _nullableString(json, 'photoFile'),
    assertedObservedOn: parseYmd(json['assertedObservedOn']),
  );
}

/// Handed to a trade or a named person to fix.
class SnagAssigned extends RecordBody {
  const SnagAssigned({
    required this.snagId,
    required this.trade,
    required this.assignee,
    required this.note,
  });

  static const String kindName = 'snag_assigned';

  final String snagId;

  /// Free text on purpose. Trades are named differently on every site and in
  /// every market this app is for, and a fixed list would be wrong somewhere.
  final String trade;
  final String assignee;
  final String note;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'snagId': snagId,
    'trade': trade,
    'assignee': assignee,
    'note': note,
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('snagId', snagId),
    MapEntry('trade', trade),
    MapEntry('assignee', assignee),
    MapEntry('note', note),
  ]);

  @override
  String get trailLine {
    final who = [
      if (trade.isNotEmpty) trade,
      if (assignee.isNotEmpty) assignee,
    ].join(' - ');
    return 'Assigned to ${who.isEmpty ? 'an unnamed trade' : who}';
  }

  static SnagAssigned fromJson(Map<Object?, Object?> json) => SnagAssigned(
    snagId: _requireString(json, 'snagId'),
    trade: _optionalString(json, 'trade'),
    assignee: _optionalString(json, 'assignee'),
    note: _optionalString(json, 'note'),
  );
}

/// The trade says it is done. Not the same as closed: somebody still has to
/// go and look.
class SnagMarkedFixed extends RecordBody {
  const SnagMarkedFixed({
    required this.snagId,
    required this.by,
    required this.note,
    this.photoFile,
    this.assertedFixedOn,
  });

  static const String kindName = 'snag_marked_fixed';

  final String snagId;
  final String by;
  final String note;
  final String? photoFile;
  final DateTime? assertedFixedOn;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'snagId': snagId,
    'by': by,
    'note': note,
    if (photoFile != null) 'photoFile': photoFile,
    if (assertedFixedOn != null) 'assertedFixedOn': ymd(assertedFixedOn!),
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('snagId', snagId),
    MapEntry('by', by),
    MapEntry('note', note),
    MapEntry('photoFile', photoFile),
    MapEntry(
      'assertedFixedOn',
      assertedFixedOn == null ? null : ymd(assertedFixedOn!),
    ),
  ]);

  @override
  String get trailLine =>
      'Marked fixed by ${by.isEmpty ? 'the trade' : by} - awaiting '
      're-inspection';

  static SnagMarkedFixed fromJson(Map<Object?, Object?> json) =>
      SnagMarkedFixed(
        snagId: _requireString(json, 'snagId'),
        by: _optionalString(json, 'by'),
        note: _optionalString(json, 'note'),
        photoFile: _nullableString(json, 'photoFile'),
        assertedFixedOn: parseYmd(json['assertedFixedOn']),
      );
}

/// Somebody went back and looked at the fix. Passing closes the snag; failing
/// sends it back to the trade and stays in the trail for ever.
class SnagReinspected extends RecordBody {
  const SnagReinspected({
    required this.snagId,
    required this.passed,
    required this.inspector,
    required this.note,
    this.photoFile,
    this.assertedInspectedOn,
  });

  static const String kindName = 'snag_reinspected';

  final String snagId;
  final bool passed;
  final String inspector;
  final String note;
  final String? photoFile;
  final DateTime? assertedInspectedOn;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'snagId': snagId,
    'passed': passed,
    'inspector': inspector,
    'note': note,
    if (photoFile != null) 'photoFile': photoFile,
    if (assertedInspectedOn != null)
      'assertedInspectedOn': ymd(assertedInspectedOn!),
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('snagId', snagId),
    MapEntry('passed', passed),
    MapEntry('inspector', inspector),
    MapEntry('note', note),
    MapEntry('photoFile', photoFile),
    MapEntry(
      'assertedInspectedOn',
      assertedInspectedOn == null ? null : ymd(assertedInspectedOn!),
    ),
  ]);

  @override
  String get trailLine => passed
      ? 'Re-inspected by $inspector - passed, snag closed'
      : 'Re-inspected by $inspector - FAILED, back to the trade';

  static SnagReinspected fromJson(Map<Object?, Object?> json) {
    final passed = json['passed'];
    if (passed is! bool) {
      throw const FormatException('re-inspection has no pass or fail result');
    }
    return SnagReinspected(
      snagId: _requireString(json, 'snagId'),
      passed: passed,
      inspector: _requireString(json, 'inspector'),
      note: _optionalString(json, 'note'),
      photoFile: _nullableString(json, 'photoFile'),
      assertedInspectedOn: parseYmd(json['assertedInspectedOn']),
    );
  }
}

/// A closed snag came back. The close stays in the trail; this sits after it.
class SnagReopened extends RecordBody {
  const SnagReopened({
    required this.snagId,
    required this.by,
    required this.reason,
  });

  static const String kindName = 'snag_reopened';

  final String snagId;
  final String by;
  final String reason;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'snagId': snagId,
    'by': by,
    'reason': reason,
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('snagId', snagId),
    MapEntry('by', by),
    MapEntry('reason', reason),
  ]);

  @override
  String get trailLine => 'Reopened by ${by.isEmpty ? 'the inspector' : by}';

  static SnagReopened fromJson(Map<Object?, Object?> json) => SnagReopened(
    snagId: _requireString(json, 'snagId'),
    by: _optionalString(json, 'by'),
    reason: _optionalString(json, 'reason'),
  );
}

/// The handover sign-off itself: the record that releases final payment and
/// starts whatever defect-liability period the contract gives.
///
/// It carries the signer's own account of who they are, the device clock, the
/// drawn signature, and a snapshot of the defect-liability terms the operator
/// had entered at that moment, so the terms cannot be changed afterwards
/// without it showing.
class HandoverSignedOff extends RecordBody {
  const HandoverSignedOff({
    required this.signerName,
    required this.signerRole,
    required this.signature,
    required this.acknowledgement,
    required this.reportDigest,
    this.defectLiabilityMonths,
    this.defectLiabilityFrom,
    this.note,
  });

  static const String kindName = 'handover_signed_off';

  /// The words the signer is shown and ticks. Stored inside the record, so
  /// what they agreed to cannot be changed afterwards - and defined once, so
  /// the screen and the record can never drift apart.
  static const String acknowledgementText =
      'I have seen the closure report produced on this device, including the '
      'list of areas that were NOT inspected and any snags still outstanding. '
      'I understand this app does not check who I am.';

  final String signerName;

  /// "Client", "Client's representative", "Architect" - whatever they say.
  final String signerRole;
  final CapturedSignature signature;

  /// The exact words the signer was shown and ticked.
  final String acknowledgement;

  /// sha256 of the closure report as it stood when they signed, so it can be
  /// shown later that the report has not been rewritten under the signature.
  final String reportDigest;

  /// Copied from the operator's settings at the moment of signing. Null means
  /// they had not entered a period: the report says so rather than guessing.
  final int? defectLiabilityMonths;
  final DateTime? defectLiabilityFrom;
  final String? note;

  @override
  String get kind => kindName;

  @override
  Map<String, Object?> toJson() => {
    'kind': kindName,
    'signerName': signerName,
    'signerRole': signerRole,
    'signature': signature.toJson(),
    'acknowledgement': acknowledgement,
    'reportDigest': reportDigest,
    if (defectLiabilityMonths != null)
      'defectLiabilityMonths': defectLiabilityMonths,
    if (defectLiabilityFrom != null)
      'defectLiabilityFrom': ymd(defectLiabilityFrom!),
    if (note != null) 'note': note,
  };

  @override
  String canonicalV1() => canonicalFields(kindName, [
    MapEntry('signerName', signerName),
    MapEntry('signerRole', signerRole),
    MapEntry('signature', signature.canonicalV1()),
    MapEntry('acknowledgement', acknowledgement),
    MapEntry('reportDigest', reportDigest),
    MapEntry('defectLiabilityMonths', defectLiabilityMonths),
    MapEntry(
      'defectLiabilityFrom',
      defectLiabilityFrom == null ? null : ymd(defectLiabilityFrom!),
    ),
    MapEntry('note', note),
  ]);

  @override
  String get trailLine =>
      'Handover signed on this device by $signerName ($signerRole) - '
      'identity not checked by this app';

  static HandoverSignedOff fromJson(Map<Object?, Object?> json) {
    final months = json['defectLiabilityMonths'];
    if (months != null && months is! int) {
      throw const FormatException('defect-liability months is not a number');
    }
    return HandoverSignedOff(
      signerName: _requireString(json, 'signerName'),
      signerRole: _requireString(json, 'signerRole'),
      signature: CapturedSignature.fromJson(json['signature']),
      acknowledgement: _optionalString(json, 'acknowledgement'),
      reportDigest: _optionalString(json, 'reportDigest'),
      defectLiabilityMonths: months as int?,
      defectLiabilityFrom: parseYmd(json['defectLiabilityFrom']),
      note: _nullableString(json, 'note'),
    );
  }
}
