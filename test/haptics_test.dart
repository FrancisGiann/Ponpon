import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_entry/domain/ledger.dart';
import 'package:pocket_entry/main.dart';
import 'package:pocket_entry/ui/entry_page.dart';

import 'ui_test.dart' show configure, fixture, loadFonts, synthetic;

void main() {
  setUpAll(loadFonts);

  test('Haptics default off and explicit saved choices round-trip', () {
    expect(const Preferences().haptics, isFalse);
    final oldPreferences = Map<String, dynamic>.from(
      const Preferences().toJson(),
    )..remove('haptics');
    expect(Preferences.fromJson(oldPreferences).haptics, isFalse);
    for (final enabled in [false, true]) {
      final saved = const Preferences(haptics: false).copy(haptics: enabled);
      expect(Preferences.fromJson(saved.toJson()).haptics, enabled);
    }
  });

  for (final enabled in [false, true]) {
    testWidgets(
      'Keypad haptics are ${enabled ? 'enabled' : 'off'} as opted in',
      (tester) async {
        configure(tester, const Size(390, 844));
        final calls = <MethodCall>[];
        var failHaptics = false;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          calls.add(call);
          if (failHaptics && call.method == 'HapticFeedback.vibrate') {
            throw PlatformException(code: 'haptics_unavailable');
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        final base = synthetic(populated: false);
        final app = fixture(
          base.copy(preferences: base.preferences.copy(haptics: enabled)),
        );
        addTearDown(app.dispose);
        app.startDraft(categoryId: 'food');
        app.draft!.amount = '12';
        await tester.pumpWidget(
          PocketApp(
            controller: app,
            testHome: EntryPage(controller: app),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('key-3')));
        await tester.tap(find.byKey(const ValueKey('key-.')));
        await tester.tap(
          find.byKey(const ValueKey('key-.')),
        ); // Rejected duplicate.
        await tester.tap(find.byKey(const ValueKey('key-⌫')));
        await tester.pumpAndSettle();

        expect(app.draft!.amount, '123');
        List<MethodCall> hapticCalls() => calls
            .where((call) => call.method == 'HapticFeedback.vibrate')
            .toList();
        expect(hapticCalls(), hasLength(enabled ? 3 : 0));
        if (enabled) {
          expect(
            hapticCalls().map((call) => call.arguments),
            everyElement('HapticFeedbackType.lightImpact'),
          );
          failHaptics = true;
          await tester.tap(find.byKey(const ValueKey('key-5')));
          await tester.pumpAndSettle();
          expect(app.draft!.amount, '1235');
          expect(tester.takeException(), isNull);
          expect(hapticCalls(), hasLength(4));
        }

        app.draft!.amount = '';
        await tester.tap(find.byKey(const ValueKey('key-⌫')));
        await tester.pumpAndSettle();
        expect(hapticCalls(), hasLength(enabled ? 4 : 0));

        app.busy = true;
        await tester.tap(find.byKey(const ValueKey('key-4')));
        await tester.pumpAndSettle();
        expect(hapticCalls(), hasLength(enabled ? 4 : 0));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
