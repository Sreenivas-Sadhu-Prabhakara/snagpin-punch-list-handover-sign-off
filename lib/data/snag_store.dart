import 'package:flutter/foundation.dart';

import '../domain/chain.dart';
import '../domain/closure_report.dart';
import '../domain/project.dart';
import '../domain/records.dart';
import '../domain/register.dart';
import '../domain/report_document.dart';
import '../domain/signature.dart';
import 'snag_repository.dart';

/// Holds the one register the app is showing and appends to it.
///
/// Appending is the only operation. There is no update and no delete, here or
/// anywhere below this class, and no method takes a recording time from its
/// caller: every record is stamped from the device clock at the moment it is
/// written.
class SnagStore extends ChangeNotifier {
  SnagStore(this._repository) {
    final stored = _repository.load();
    _register = stored.register;
    _settings = stored.settings;
    _loadError = stored.loadError;
    _rawOnFailure = stored.rawOnFailure;
  }

  final RegisterRepository _repository;

  late Register _register;
  late ProjectSettings _settings;
  String? _loadError;
  String? _rawOnFailure;
  String? _saveError;

  Register get register => _register;
  ProjectSettings get settings => _settings;

  /// Set when the register on disk could not be read. Nothing is written while
  /// this is set.
  String? get loadError => _loadError;
  String? get rawOnFailure => _rawOnFailure;

  /// Set when the last append could not be stored, so the UI can say the
  /// record is not safe instead of showing it as kept.
  String? get saveError => _saveError;

  bool get isPersistent => _repository.isPersistent;

  /// True when the app must not write: either the store would not load, or
  /// this device has no storage to write to.
  bool get isReadOnly => _loadError != null || !_repository.isPersistent;

  /// Why writing is refused, for the banner every screen shows.
  String? get readOnlyReason {
    if (_loadError != null) return _loadError;
    if (!_repository.isPersistent) {
      return 'This device would not give SnagPin anywhere to store the '
          'register. You can look around, but nothing you record will be kept. '
          'Do not run a walkthrough on this device.';
    }
    return null;
  }

  ChainCheck verify() => verifyChain(_register.records);

  ClosureReport report({DateTime? at}) => ClosureReport.from(
    register: _register,
    settings: _settings,
    generatedAt: at ?? DateTime.now(),
  );

  String reportHtml({DateTime? at}) =>
      closureReportHtml(report(at: at), _register);

  int _sequence = 0;

  /// Ids only have to be unique inside one device's register, so the clock
  /// plus a counter is enough and keeps the app free of another dependency.
  String _newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// Seals one record onto the end of the chain and writes the whole register.
  ///
  /// Returns the record, or null if the append was refused. Refusals are
  /// always visible: either [readOnlyReason] or [saveError] will be set.
  Future<ChainedRecord?> _append(RecordBody body) async {
    if (isReadOnly) return null;
    final record = sealRecord(
      previous: _register.lastRecord,
      recordedAt: DateTime.now(),
      body: body,
    );
    _register = _register.appended(record);
    notifyListeners();
    final ok = await _repository.save(_register, _settings);
    final error = ok
        ? null
        : 'This device would not store the last record. It is on screen but '
              'NOT saved. Do not rely on it.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
    return record;
  }

  Future<ChainedRecord?> addArea(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return Future.value(null);
    return _append(AreaAdded(areaId: _newId('a'), name: trimmed));
  }

  Future<ChainedRecord?> attachPlan({
    required String areaId,
    required String imageFile,
    String note = '',
  }) {
    if (!_register.areas.containsKey(areaId)) return Future.value(null);
    return _append(
      AreaPlanAttached(
        areaId: areaId,
        imageFile: imageFile,
        note: note.trim(),
      ),
    );
  }

  /// Records that somebody walked an area. Deliberately separate from raising
  /// a snag: coverage and defects are different claims.
  Future<ChainedRecord?> recordAreaInspection({
    required String areaId,
    required String inspector,
    String note = '',
    DateTime? assertedInspectedOn,
  }) {
    if (!_register.areas.containsKey(areaId)) return Future.value(null);
    if (inspector.trim().isEmpty) return Future.value(null);
    return _append(
      AreaInspected(
        areaId: areaId,
        inspector: inspector.trim(),
        note: note.trim(),
        assertedInspectedOn: assertedInspectedOn,
      ),
    );
  }

  Future<ChainedRecord?> raiseSnag({
    required String areaId,
    required String title,
    required String raisedBy,
    String detail = '',
    SnagSeverity severity = SnagSeverity.minor,
    PlanPin? pin,
    String? photoFile,
    DateTime? assertedObservedOn,
  }) {
    if (!_register.areas.containsKey(areaId)) return Future.value(null);
    if (title.trim().isEmpty) return Future.value(null);
    return _append(
      SnagRaised(
        snagId: _newId('s'),
        areaId: areaId,
        title: title.trim(),
        detail: detail.trim(),
        severity: severity,
        raisedBy: raisedBy.trim(),
        pin: pin,
        photoFile: photoFile,
        assertedObservedOn: assertedObservedOn,
      ),
    );
  }

  Future<ChainedRecord?> assignSnag({
    required String snagId,
    required String trade,
    String assignee = '',
    String note = '',
  }) {
    if (!_register.snags.containsKey(snagId)) return Future.value(null);
    if (trade.trim().isEmpty && assignee.trim().isEmpty) {
      return Future.value(null);
    }
    return _append(
      SnagAssigned(
        snagId: snagId,
        trade: trade.trim(),
        assignee: assignee.trim(),
        note: note.trim(),
      ),
    );
  }

  Future<ChainedRecord?> markSnagFixed({
    required String snagId,
    required String by,
    String note = '',
    String? photoFile,
    DateTime? assertedFixedOn,
  }) {
    if (!_register.snags.containsKey(snagId)) return Future.value(null);
    return _append(
      SnagMarkedFixed(
        snagId: snagId,
        by: by.trim(),
        note: note.trim(),
        photoFile: photoFile,
        assertedFixedOn: assertedFixedOn,
      ),
    );
  }

  Future<ChainedRecord?> reinspectSnag({
    required String snagId,
    required bool passed,
    required String inspector,
    String note = '',
    String? photoFile,
    DateTime? assertedInspectedOn,
  }) {
    if (!_register.snags.containsKey(snagId)) return Future.value(null);
    if (inspector.trim().isEmpty) return Future.value(null);
    return _append(
      SnagReinspected(
        snagId: snagId,
        passed: passed,
        inspector: inspector.trim(),
        note: note.trim(),
        photoFile: photoFile,
        assertedInspectedOn: assertedInspectedOn,
      ),
    );
  }

  Future<ChainedRecord?> reopenSnag({
    required String snagId,
    required String by,
    String reason = '',
  }) {
    final snag = _register.snags[snagId];
    if (snag == null) return Future.value(null);
    if (snag.state != SnagState.closed) return Future.value(null);
    return _append(
      SnagReopened(snagId: snagId, by: by.trim(), reason: reason.trim()),
    );
  }

  /// Records the client's sign-off.
  ///
  /// Refused while the report is a DRAFT - an unconfirmed defect-liability
  /// period, a chain that does not verify, or a register that would not
  /// replay. Outstanding snags do NOT block it: a client may sign with items
  /// listed, and the report then says so on its face and never reports the
  /// handover as complete.
  Future<SignOffOutcome> recordSignOff({
    required String signerName,
    required String signerRole,
    required CapturedSignature signature,
    String? note,
  }) async {
    if (isReadOnly) {
      return SignOffOutcome.refused(readOnlyReason ?? 'Writing is refused.');
    }
    if (signerName.trim().isEmpty || signerRole.trim().isEmpty) {
      return SignOffOutcome.refused(
        'A sign-off needs the signer\'s name and the role they are signing in. '
        'A signature on its own records nothing about who signed.',
      );
    }
    if (signature.isEmpty) {
      return SignOffOutcome.refused('Nothing has been drawn in the box.');
    }
    final current = report();
    final refusal = current.signOffRefusedBecause;
    if (refusal != null) return SignOffOutcome.refused(refusal);

    final record = await _append(
      HandoverSignedOff(
        signerName: signerName.trim(),
        signerRole: signerRole.trim(),
        signature: signature,
        acknowledgement: HandoverSignedOff.acknowledgementText,
        reportDigest: current.digest,
        defectLiabilityMonths: _settings.defectLiability.months,
        defectLiabilityFrom: _settings.defectLiability.startsOn,
        note: note?.trim().isEmpty ?? true ? null : note!.trim(),
      ),
    );
    if (record == null) {
      return SignOffOutcome.refused(
        saveError ?? 'The sign-off could not be written.',
      );
    }
    return SignOffOutcome.recorded(record);
  }

  /// Project and contract details. These are corrections of fact about the
  /// job, not events, so they sit outside the chain - but a sign-off pins a
  /// digest of them, so changing them after a client signed is reported on the
  /// report itself.
  Future<void> updateSettings(ProjectSettings next) async {
    if (isReadOnly) return;
    _settings = next;
    notifyListeners();
    final ok = await _repository.save(_register, _settings);
    if (!ok) {
      _saveError = 'This device would not store the changed project details.';
      notifyListeners();
    }
  }
}

/// Why a sign-off did or did not happen. Never a bare boolean: a refused
/// sign-off has to say what it is waiting for.
class SignOffOutcome {
  const SignOffOutcome.recorded(ChainedRecord this.record) : refusal = null;
  const SignOffOutcome.refused(String this.refusal) : record = null;

  final ChainedRecord? record;
  final String? refusal;

  bool get ok => record != null;
}
