import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snagpin/data/image_vault.dart';
import 'package:snagpin/data/snag_repository.dart';
import 'package:snagpin/data/snag_store.dart';
import 'package:snagpin/main.dart';

/// Drives the real app, with no device behind it: no storage plugin for the
/// photo folder, and an in-memory preferences store.
Future<SnagStore> pumpApp(WidgetTester tester) async {
  // A tall tablet viewport: this app is used on a site tablet, and it keeps
  // the whole of a screen laid out so the test can see it without scrolling.
  tester.view.physicalSize = const Size(1000, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(const {});
  final store = SnagStore(
    RegisterRepository(await SharedPreferences.getInstance()),
  );
  await tester.pumpWidget(
    SnagPinApp(store: store, vault: ImageVault.unavailable()),
  );
  await tester.pumpAndSettle();
  return store;
}

Future<void> addArea(WidgetTester tester, String name) async {
  await tester.tap(find.widgetWithText(OutlinedButton, 'Add an area'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), name);
  await tester.tap(find.widgetWithText(FilledButton, 'Add'));
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an empty app invites areas and claims nothing', (tester) async {
    await pumpApp(tester);

    expect(find.text('SnagPin'), findsOneWidget);
    expect(find.textContaining('No areas yet'), findsOneWidget);
    expect(find.textContaining('nothing can be inspected'), findsOneWidget);

    await openTab(tester, 'Snags');
    expect(find.textContaining('No snags have been raised'), findsOneWidget);
    expect(
      find.textContaining('That says nothing about the property'),
      findsOneWidget,
      reason: 'an empty list must never read as all clear',
    );
  });

  testWidgets('a new area is reported as not inspected', (tester) async {
    final store = await pumpApp(tester);
    await addArea(tester, 'Bedroom 1');

    expect(store.register.areaList.single.name, 'Bedroom 1');
    expect(find.text('Bedroom 1'), findsOneWidget);
    expect(
      find.textContaining('NOT INSPECTED'),
      findsNWidgets(2),
      reason: 'the heading explains it and the area states it',
    );
    expect(
      find.textContaining('makes no claim about its condition'),
      findsOneWidget,
    );
  });

  testWidgets('the handover tab refuses to look ready', (tester) async {
    await pumpApp(tester);
    await addArea(tester, 'Bedroom 1');
    await openTab(tester, 'Handover');

    expect(find.text('NOT READY FOR HANDOVER'), findsOneWidget);
    expect(find.text('DRAFT - not for issue'), findsOneWidget);
    expect(
      find.textContaining('defect-liability period has not been entered'),
      findsWidgets,
    );

    final signOff = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Capture the client sign-off'),
    );
    expect(
      signOff.onPressed,
      isNull,
      reason: 'a draft report cannot be signed off',
    );
  });

  testWidgets('an area screen offers inspection and snags separately', (
    tester,
  ) async {
    await pumpApp(tester);
    await addArea(tester, 'Bedroom 1');

    await tester.tap(find.text('Bedroom 1'));
    await tester.pumpAndSettle();

    expect(find.text('Not inspected'), findsOneWidget);
    expect(
      find.textContaining('Raising snags is not the same as inspecting'),
      findsOneWidget,
    );
    expect(
      find.text('Record an inspection of this area'),
      findsOneWidget,
    );
    expect(find.text('Raise a snag in this area'), findsOneWidget);
    expect(
      find.textContaining('No snags recorded in this area'),
      findsOneWidget,
    );
  });

  testWidgets('a snag walks from raised to closed on screen', (tester) async {
    final store = await pumpApp(tester);
    await addArea(tester, 'Bedroom 1');
    await tester.tap(find.text('Bedroom 1'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Raise a snag in this area'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'What is wrong'),
      'Chipped tile',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Raise it'));
    await tester.pumpAndSettle();

    final snag = store.register.snagList.single;
    expect(snag.title, 'Chipped tile');
    expect(find.text('Open'), findsWidgets);

    await tester.tap(find.text('Chipped tile').first);
    await tester.pumpAndSettle();
    expect(find.text('Raised, not yet assigned to anyone.'), findsOneWidget);

    await tester.tap(find.text('The trade says it is fixed'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Who says it is fixed'),
      'Tiling',
    );
    await tester.pump();
    await tester.tap(
      find.widgetWithText(
        FilledButton,
        'Record it as fixed, awaiting re-inspection',
      ),
    );
    await tester.pumpAndSettle();

    expect(
      store.register.snags[snag.id]!.state.label,
      'Fixed, awaiting re-inspection',
    );
    expect(find.text('Fixed, but not re-inspected'), findsOneWidget);
    expect(
      find.textContaining('it is not closed'),
      findsOneWidget,
      reason: 'the screen must say a claimed fix is not a close',
    );

    await tester.tap(find.text('Record a re-inspection'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Who re-inspected it'),
      'R. Nair',
    );
    await tester.pump();
    expect(
      find.widgetWithText(OutlinedButton, 'Failed - back to the trade'),
      findsOneWidget,
      reason: 'a re-inspection has no default outcome',
    );
    await tester.tap(
      find.widgetWithText(FilledButton, 'Passed - close this snag'),
    );
    await tester.pumpAndSettle();

    expect(store.register.snags[snag.id]!.state.label, 'Closed');
    expect(store.verify().intact, isTrue);
    expect(
      find.text('It has come back - reopen'),
      findsOneWidget,
      reason: 'a closed snag can still be reopened, never edited',
    );
    expect(
      find.textContaining('There is no way to edit or delete a snag'),
      findsOneWidget,
    );
  });

  testWidgets('a store that would not load says so on every screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      RegisterRepository.storageKey: '{"records": 7}',
    });
    final store = SnagStore(
      RegisterRepository(await SharedPreferences.getInstance()),
    );
    await tester.pumpWidget(
      SnagPinApp(store: store, vault: ImageVault.unavailable()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nothing is being recorded'), findsOneWidget);
    expect(find.textContaining('NOT emptied it'), findsOneWidget);
    final add = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Add an area'),
    );
    expect(add.onPressed, isNull);
  });
}
