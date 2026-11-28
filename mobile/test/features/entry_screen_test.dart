/// The OUT form, driven the way a thumb drives it.
///
/// Pinned because a material issued with its size left off is booked by the
/// server under "pcs": 1 Foam Sheet went out that way and the catalogue then
/// read "-1 pcs · 43 sheet". Two ways in were found on the phone — tapping the
/// size chip the form had already picked cleared it, and Add accepted a line
/// with no size at all — and both are walked here through the real screen,
/// with only the socket faked.
library;

import 'package:acronix_inventory/src/features/auth/auth_controller.dart';
import 'package:acronix_inventory/src/features/entry/entry_controller.dart';
import 'package:acronix_inventory/src/features/entry/entry_screen.dart';
import 'package:acronix_inventory/src/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  Future<void> openOutForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final http = FakeHttpClient((req) {
      if (req.path.endsWith('/karigars/options')) {
        return (
          200,
          {
            'data': [
              {'id': 3, 'name': 'Farhan Ustad', 'phone': '9812345670'},
            ],
          },
        );
      }
      if (req.path.endsWith('/karigars/suggest')) {
        return (
          200,
          {
            'data': [
              {
                'name': 'Foam Sheet',
                'sizes': ['sheet'],
                'designs': <String>[],
              },
              {
                'name': 'Silk',
                'sizes': ['meter', 'roll'],
                'designs': ['Beige'],
              },
            ],
          },
        );
      }
      return (404, {'error': 'not scripted: ${req.path}'});
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStoreProvider.overrideWithValue(
            InMemoryTokenStore(access: 'a', refresh: 'r'),
          ),
          httpClientProvider.overrideWithValue(http),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const EntryScreen(direction: EntryDirection.materialOut),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Type into the material box and pick [name] from what the server offers.
  Future<void> pickMaterial(WidgetTester tester, String name) async {
    // Closed, the field is a row showing its hint; a tap opens the search box.
    await tester.tap(find.textContaining('Silk, Velvet'));
    await tester.pumpAndSettle();
    final box = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.decoration?.hintText ?? '').toLowerCase().contains('material'),
    );
    expect(box, findsOneWidget, reason: 'the material search box');
    await tester.tap(box);
    await tester.enterText(box, name.substring(0, 3));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  FilledButton addButton(WidgetTester tester) => tester.widget<FilledButton>(
    find.ancestor(of: find.text('Add'), matching: find.byType(FilledButton)),
  );

  testWidgets('a lone size is picked, and tapping it again keeps it', (
    tester,
  ) async {
    await openOutForm(tester);
    await pickMaterial(tester, 'Foam Sheet');

    expect(
      addButton(tester).onPressed,
      isNotNull,
      reason: 'one known size is taken for you',
    );

    // The tap that used to clear it.
    await tester.tap(find.text('sheet').first);
    await tester.pumpAndSettle();

    expect(
      addButton(tester).onPressed,
      isNotNull,
      reason: 'a second tap on the chosen size must not un-choose it',
    );
    expect(find.text('Choose a size first'), findsNothing);
  });

  testWidgets('with several sizes, nothing is added until one is chosen', (
    tester,
  ) async {
    await openOutForm(tester);
    await pickMaterial(tester, 'Silk');

    expect(addButton(tester).onPressed, isNull);
    expect(find.text('Choose a size first'), findsOneWidget);

    await tester.tap(find.text('meter').first);
    await tester.pumpAndSettle();

    expect(addButton(tester).onPressed, isNotNull);
    expect(find.text('Choose a size first'), findsNothing);
  });
}
