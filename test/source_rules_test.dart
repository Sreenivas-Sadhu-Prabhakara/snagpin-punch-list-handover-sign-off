import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rules about the source itself, checked by reading it.
///
/// These are the promises that are easy to break by accident months later: an
/// edit path added to the register "just for corrections", a curly quote
/// pasted into a label, a plugin imported into the pure domain.
List<File> _dartFiles(String under) => Directory(under)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'))
    .toList(growable: false);

void main() {
  group('every string in the app is ASCII', () {
    // Pinned allow-list. Flutter web fetches a Noto fallback per character for
    // anything outside the bundled font - an em dash, a middle dot or a curly
    // apostrophe is enough to make the app reach out to a CDN. Keeping the
    // source ASCII removes the problem at the root rather than patching it per
    // font. Nothing is allowed through today; adding a character here is a
    // deliberate decision, not an accident.
    const Set<int> allowed = <int>{};

    test('no non-ASCII code unit in lib/', () {
      final offenders = <String>[];
      for (final file in _dartFiles('lib')) {
        final text = file.readAsStringSync();
        for (var i = 0; i < text.length; i++) {
          final unit = text.codeUnitAt(i);
          if (unit > 127 && !allowed.contains(unit)) {
            offenders.add(
              '${file.path}: U+${unit.toRadixString(16).padLeft(4, '0')} '
              'near "${text.substring((i - 20).clamp(0, i), i + 10)}"',
            );
          }
        }
      }
      expect(offenders, isEmpty);
    });

    test('no non-ASCII code unit in the docs page', () {
      final offenders = <int>[];
      for (final file in [
        File('docs/index.html'),
        File('docs/assets/accent.css'),
      ]) {
        offenders.addAll(
          file.readAsStringSync().codeUnits.where((unit) => unit > 127),
        );
      }
      expect(
        offenders,
        isEmpty,
        reason: 'the explainer page must not need a web font either',
      );
    });
  });

  group('the register has no edit or delete path (trap 4)', () {
    test('the store only ever appends', () {
      final source = File('lib/data/snag_store.dart').readAsStringSync();
      for (final forbidden in [
        'removeAt(',
        'removeWhere(',
        'removeLast(',
        '.clear()',
        'Future<void> delete',
        'Future<void> edit',
        'Future<void> update(',
      ]) {
        expect(
          source,
          isNot(contains(forbidden)),
          reason: 'the register is append-only',
        );
      }
    });

    test('the repository cannot wipe the register', () {
      final source = File('lib/data/snag_repository.dart').readAsStringSync();
      expect(source, isNot(contains('remove(')));
      expect(source, isNot(contains('.clear()')));
    });

    test('no record kind means delete, edit or back-date', () {
      final source = File('lib/domain/records.dart').readAsStringSync();
      for (final forbidden in ['_deleted', '_edited', '_amended', '_removed']) {
        expect(source, isNot(contains("kindName = 'snag$forbidden'")));
      }
    });

    test('nothing lets a caller choose a recording time', () {
      final store = File('lib/data/snag_store.dart').readAsStringSync();
      expect(
        store,
        contains('recordedAt: DateTime.now()'),
        reason: 'the clock, and only the clock, stamps a record',
      );
      expect(store, isNot(contains('required DateTime recordedAt')));
    });
  });

  group('the domain is pure Dart', () {
    test('no Flutter, no platform, no plugins under lib/domain', () {
      for (final file in _dartFiles('lib/domain')) {
        final source = file.readAsStringSync();
        for (final forbidden in [
          "import 'package:flutter/",
          "import 'dart:io'",
          "import 'dart:ui'",
          'shared_preferences',
          'image_picker',
          'path_provider',
          'share_plus',
        ]) {
          expect(
            source,
            isNot(contains(forbidden)),
            reason: '${file.path} must stay testable without a device',
          );
        }
      }
    });

    test('nothing in the app opens a socket', () {
      for (final file in [..._dartFiles('lib')]) {
        final source = file.readAsStringSync();
        for (final forbidden in [
          'package:http',
          'HttpClient',
          'WebSocket',
          'dart:html',
          'Socket(',
        ]) {
          expect(
            source,
            isNot(contains(forbidden)),
            reason: '${file.path} must make no network calls',
          );
        }
      }
    });
  });

  group('the words the app is not allowed to use', () {
    test('no claim of a verified or binding signature', () {
      for (final file in [..._dartFiles('lib'), File('docs/index.html')]) {
        final source = file.readAsStringSync().toLowerCase();
        for (final forbidden in [
          'verified signature',
          'legally binding',
          'digitally signed by',
          'identity verified',
          'certified defect-free',
        ]) {
          expect(
            source,
            isNot(contains(forbidden)),
            reason: '${file.path} overclaims what a drawn signature shows',
          );
        }
      }
    });
  });
}
