import 'package:flutter_test/flutter_test.dart';
import 'package:snagpin/domain/records.dart';
import 'package:snagpin/domain/register.dart';

import 'support.dart';

void main() {
  group('states derived by replay', () {
    test('raised, then assigned, then fixed, then closed', () {
      final states = <SnagState>[];
      final bodies = <RecordBody>[area('a1', 'Lobby'), raised('s1', 'a1')];
      states.add(registerOf(bodies).snags['s1']!.state);
      bodies.add(assigned('s1'));
      states.add(registerOf(bodies).snags['s1']!.state);
      bodies.add(fixed('s1'));
      states.add(registerOf(bodies).snags['s1']!.state);
      bodies.add(reinspected('s1', passed: true));
      states.add(registerOf(bodies).snags['s1']!.state);

      expect(states, [
        SnagState.open,
        SnagState.assigned,
        SnagState.fixedPendingReinspection,
        SnagState.closed,
      ]);
    });

    test('marked fixed is not closed', () {
      final snag = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1'),
        fixed('s1'),
      ]).snags['s1']!;

      expect(snag.state, SnagState.fixedPendingReinspection);
      expect(snag.state.awaitingVerification, isTrue);
      expect(snag.state.blocksHandover, isTrue);
      expect(snag.closedAt, isNull);
      expect(snag.timesClosed, 0);
    });

    test('a failed re-inspection sends it back and is never erased', () {
      final register = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: false, note: 'Still chipped'),
        fixed('s1'),
        reinspected('s1', passed: false, note: 'Grout missing'),
        fixed('s1'),
        reinspected('s1', passed: true),
      ]);
      final snag = register.snags['s1']!;

      expect(snag.state, SnagState.closed);
      expect(snag.reinspectionFailures, 2);
      expect(snag.timesClosed, 1);
      expect(
        snag.trail.where((r) => r.body is SnagReinspected).length,
        3,
        reason: 'every re-inspection stays, including the failures',
      );
      expect(snag.historyLine, 'Re-inspection failed 2 times before this.');
    });

    test('closed, reopened and closed again reads exactly that way', () {
      final register = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: true),
        reopened('s1', reason: 'Tile lifted again'),
        fixed('s1'),
        reinspected('s1', passed: true),
      ]);
      final snag = register.snags['s1']!;

      expect(snag.state, SnagState.closed);
      expect(snag.timesClosed, 2);
      expect(snag.timesReopened, 1);
      expect(snag.historyLine, 'Closed 2 times, reopened 1 time.');
      expect(snag.trail.map((r) => r.body.kind), [
        'snag_raised',
        'snag_marked_fixed',
        'snag_reinspected',
        'snag_reopened',
        'snag_marked_fixed',
        'snag_reinspected',
      ], reason: 'the close is still there, with the reopen after it');
    });

    test('a reopened snag blocks handover again', () {
      final register = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: true),
        reopened('s1'),
      ]);
      expect(register.snags['s1']!.state, SnagState.reopened);
      expect(register.openSnags, hasLength(1));
      expect(register.closedSnags, isEmpty);
    });

    test('assigning a closed snag does not quietly reopen it', () {
      final register = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1'),
        fixed('s1'),
        reinspected('s1', passed: true),
        assigned('s1', trade: 'Tiling'),
      ]);
      expect(register.snags['s1']!.state, SnagState.closed);
      expect(register.snags['s1']!.trade, 'Tiling');
    });
  });

  group('grouping', () {
    test('open, awaiting and closed never overlap', () {
      final register = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1', title: 'Open one'),
        raised('s2', 'a1', title: 'Awaiting one'),
        fixed('s2'),
        raised('s3', 'a1', title: 'Closed one'),
        fixed('s3'),
        reinspected('s3', passed: true),
      ]);

      expect(register.openSnags.map((s) => s.title), ['Open one']);
      expect(register.awaitingReinspection.map((s) => s.title), [
        'Awaiting one',
      ]);
      expect(register.closedSnags.map((s) => s.title), ['Closed one']);
      expect(register.snagList, hasLength(3));
    });
  });

  group('a damaged register is reported, never swallowed', () {
    test('an event for a snag that was never raised is flagged', () {
      final register = registerOf([area('a1', 'Lobby'), fixed('ghost')]);
      expect(register.snags, isEmpty);
      expect(register.replayProblems, hasLength(1));
      expect(register.replayProblems.single, contains('never raised'));
    });

    test('a snag in an area that was never added is flagged', () {
      final register = registerOf([raised('s1', 'nowhere')]);
      expect(register.replayProblems.single, contains('never added'));
      expect(
        register.snags['s1'],
        isNotNull,
        reason: 'the snag is still shown; it is the gap that is reported',
      );
    });

    test('an area added twice is flagged', () {
      final register = registerOf([area('a1', 'Lobby'), area('a1', 'Foyer')]);
      expect(register.replayProblems.single, contains('a second time'));
      expect(register.areas['a1']!.name, 'Lobby');
    });
  });

  group('pins', () {
    test('a pin survives the round trip as integers', () {
      final register = registerOf([
        area('a1', 'Lobby'),
        raised('s1', 'a1', pin: const PlanPin(250, 751)),
      ]);
      final pin = register.snags['s1']!.raised.pin!;
      expect(pin.x, 250);
      expect(pin.y, 751);
      expect(PlanPin.scale, 1000);
    });

    test('a snag with no pin is allowed and says so', () {
      final register = registerOf([area('a1', 'Lobby'), raised('s1', 'a1')]);
      expect(register.snags['s1']!.raised.pin, isNull);
    });
  });
}
