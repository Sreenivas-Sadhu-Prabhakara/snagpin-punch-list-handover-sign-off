import 'package:flutter_test/flutter_test.dart';
import 'package:snagpin/domain/dates.dart';
import 'package:snagpin/domain/project.dart';

void main() {
  group('no invented period', () {
    test('a fresh setting states nothing', () {
      const liability = DefectLiability();
      expect(liability.months, isNull);
      expect(liability.startsOn, isNull);
      expect(liability.isStated, isFalse);
      expect(liability.endsOn, isNull);
    });

    test('the label points at the contract, and nothing else', () {
      expect(DefectLiability.label, 'Check your contract');
      expect(DefectLiability.explanation, contains('not fixed by law'));
      expect(DefectLiability.explanation, contains('no default'));
    });

    test('the report line never names a period that was not entered', () {
      const liability = DefectLiability(confirmedAgainstContract: true);
      expect(liability.isStated, isFalse);
      expect(liability.reportLine, contains('NOT CONFIRMED'));
      expect(liability.reportLine, isNot(contains('months from')));
    });

    test('a confirmed period with no start date says the end is not stated', () {
      const liability = DefectLiability(
        months: 12,
        contractReference: 'Clause 14.3',
        confirmedAgainstContract: true,
      );
      expect(liability.isStated, isTrue);
      expect(liability.endsOn, isNull);
      expect(liability.reportLine, contains('12 months (per Clause 14.3)'));
      expect(liability.reportLine, contains('start date has not been entered'));
    });

    test('a fully entered period reports its arithmetic', () {
      final liability = DefectLiability(
        months: 18,
        startsOn: DateTime(2026, 11, 20),
        contractReference: 'Annexure B',
        confirmedAgainstContract: true,
      );
      expect(liability.endsOn, DateTime(2028, 5, 20));
      expect(liability.reportLine, contains('18 months from 20 Nov 2026'));
      expect(liability.reportLine, contains('ending 20 May 2028'));
      expect(liability.reportLine, contains('per Annexure B'));
    });

    test('no clause reference is said plainly, not left blank', () {
      final liability = DefectLiability(
        months: 6,
        startsOn: DateTime(2026, 1, 1),
        confirmedAgainstContract: true,
      );
      expect(liability.reportLine, contains('no clause reference was entered'));
    });

    test('editing the start date drops the confirmation in the UI flow', () {
      // copyWith is the only way settings change; the screen passes
      // confirmedAgainstContract: false whenever a figure changes.
      const confirmed = DefectLiability(
        months: 12,
        confirmedAgainstContract: true,
      );
      final edited = confirmed.copyWith(
        startsOn: DateTime(2026, 2, 1),
        confirmedAgainstContract: false,
      );
      expect(edited.isStated, isFalse);
    });
  });

  group('addMonths clamps to the end of the month', () {
    test('31 Jan plus one month is 28 Feb in a common year', () {
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    });

    test('31 Jan plus one month is 29 Feb in a leap year', () {
      expect(addMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
    });

    test('31 Aug plus six months is 28 Feb, not 3 March', () {
      expect(addMonths(DateTime(2026, 8, 31), 6), DateTime(2027, 2, 28));
    });

    test('crossing a year boundary', () {
      expect(addMonths(DateTime(2026, 11, 20), 14), DateTime(2028, 1, 20));
    });

    test('twenty-four months lands on the same day', () {
      expect(addMonths(DateTime(2026, 6, 15), 24), DateTime(2028, 6, 15));
    });

    test('zero months is the same day', () {
      expect(addMonths(DateTime(2026, 6, 15), 0), DateTime(2026, 6, 15));
    });
  });

  group('dates', () {
    test('ymd round-trips', () {
      final day = DateTime(2026, 3, 7);
      expect(ymd(day), '2026-03-07');
      expect(parseYmd(ymd(day)), day);
    });

    test('anything that is not a plain date comes back null, not a guess', () {
      expect(parseYmd(null), isNull);
      expect(parseYmd(''), isNull);
      expect(parseYmd('7/3/2026'), isNull);
      expect(parseYmd('2026-03-07T10:00:00Z'), isNull);
      expect(parseYmd(20260307), isNull);
    });

    test('readable dates are ASCII', () {
      final text = readableDateTime(DateTime(2026, 12, 15, 14, 5));
      expect(text, '15 Dec 2026, 14:05');
      expect(text.codeUnits.every((unit) => unit < 128), isTrue);
    });
  });
}
