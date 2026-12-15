import 'package:snagpin/domain/chain.dart';
import 'package:snagpin/domain/records.dart';
import 'package:snagpin/domain/register.dart';
import 'package:snagpin/domain/signature.dart';

/// Builds a chain from bodies, one minute apart, so tests do not depend on how
/// fast they run.
List<ChainedRecord> chainOf(
  List<RecordBody> bodies, {
  DateTime? from,
  Duration gap = const Duration(minutes: 1),
}) {
  final start = from ?? DateTime(2026, 11, 2, 9);
  final records = <ChainedRecord>[];
  for (var i = 0; i < bodies.length; i++) {
    records.add(
      sealRecord(
        previous: records.isEmpty ? null : records.last,
        recordedAt: start.add(gap * i),
        body: bodies[i],
      ),
    );
  }
  return records;
}

/// Seals more bodies onto the end of an existing chain, the way the store
/// does. Starting a second chain and concatenating it would (correctly) read
/// as tampering.
List<ChainedRecord> appendTo(
  List<ChainedRecord> records,
  List<RecordBody> bodies, {
  Duration gap = const Duration(minutes: 1),
}) {
  final out = [...records];
  for (final body in bodies) {
    out.add(
      sealRecord(
        previous: out.isEmpty ? null : out.last,
        recordedAt: (out.isEmpty
            ? DateTime(2026, 11, 2, 9)
            : out.last.recordedAt).add(gap),
        body: body,
      ),
    );
  }
  return out;
}

Register registerOf(List<RecordBody> bodies, {DateTime? from}) =>
    Register(chainOf(bodies, from: from));

AreaAdded area(String id, String name) => AreaAdded(areaId: id, name: name);

AreaInspected inspected(
  String areaId, {
  String inspector = 'R. Nair',
  String note = '',
  DateTime? on,
}) => AreaInspected(
  areaId: areaId,
  inspector: inspector,
  note: note,
  assertedInspectedOn: on,
);

SnagRaised raised(
  String snagId,
  String areaId, {
  String title = 'Chipped tile',
  SnagSeverity severity = SnagSeverity.minor,
  PlanPin? pin,
}) => SnagRaised(
  snagId: snagId,
  areaId: areaId,
  title: title,
  detail: '',
  severity: severity,
  raisedBy: 'R. Nair',
  pin: pin,
);

SnagAssigned assigned(String snagId, {String trade = 'Tiling'}) =>
    SnagAssigned(snagId: snagId, trade: trade, assignee: '', note: '');

SnagMarkedFixed fixed(String snagId, {String by = 'Tiling'}) =>
    SnagMarkedFixed(snagId: snagId, by: by, note: '');

SnagReinspected reinspected(
  String snagId, {
  required bool passed,
  String inspector = 'R. Nair',
  String note = '',
}) => SnagReinspected(
  snagId: snagId,
  passed: passed,
  inspector: inspector,
  note: note,
);

SnagReopened reopened(String snagId, {String reason = 'Came back'}) =>
    SnagReopened(snagId: snagId, by: 'R. Nair', reason: reason);

/// The smallest signature that is not empty.
const CapturedSignature signatureOfOnePoint = CapturedSignature([
  [SignaturePoint(100, 200), SignaturePoint(400, 260)],
]);
