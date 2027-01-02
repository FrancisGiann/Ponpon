import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_entry/app_controller.dart';
import 'package:pocket_entry/data/native_bridge.dart';
import 'package:pocket_entry/data/storage.dart';
import 'package:pocket_entry/domain/ledger.dart';
import 'package:pocket_entry/main.dart';
import 'package:pocket_entry/ui/design.dart';
import 'package:pocket_entry/ui/entry_page.dart';
import 'package:pocket_entry/ui/premium_chrome.dart';
import 'package:pocket_entry/ui/screens.dart';

import 'ui_test.dart' show configure, fixture, loadFonts, synthetic;

class _FakeOnboardingBridge extends NativeBridge {
  _FakeOnboardingBridge({this.grantNotifications = true});

  final bool grantNotifications;
  int permissionRequests = 0;
  int setReminderCalls = 0;
  bool? lastReminderEnabled;
  int? lastReminderMinute;

  @override
  Future<void> sync(
    Ledger ledger, {
    String? revision,
    bool foreground = true,
  }) async {}

  @override
  Future<ReminderState> reminderState() async => const ReminderState();

  @override
  Future<bool> requestReminderPermission() async {
    permissionRequests++;
    return grantNotifications;
  }

  @override
  Future<ReminderState> setReminder({
    required bool enabled,
    int? minuteOfDay,
  }) async {
    setReminderCalls++;
    lastReminderEnabled = enabled;
    lastReminderMinute = minuteOfDay;
    return ReminderState(
      enabled: enabled,
      minuteOfDay: minuteOfDay,
      permitted: grantNotifications,
    );
  }
}

void main() {
  setUpAll(loadFonts);

  for (final style in [
    VisualStyle.original,
    VisualStyle.notebook,
    VisualStyle.midnight,
    VisualStyle.moss,
  ]) {
    testWidgets(
      'Floating nav bar, center + CTA, and editorial header render cleanly for ${style.name}',
      (tester) async {
        configure(tester, const Size(390, 844));
        final base = synthetic(populated: true);
        final app = fixture(
          base.copy(
            preferences: base.preferences.copy(
              visualStyle: style,
              reduceMotion: true,
            ),
          ),
        );
        addTearDown(app.dispose);

        await tester.pumpWidget(PocketApp(controller: app));
        await tester.pumpAndSettle();

        expect(find.byType(PremiumFloatingNavBar), findsOneWidget);
        expect(find.byKey(const ValueKey('home-tab-bar')), findsOneWidget);
        expect(find.byKey(const ValueKey('premium-add-entry')), findsOneWidget);
        // Center + floats cleanly proud of the bar top while keeping tap bounds intact.
        final navRect = tester.getRect(
          find.byKey(const ValueKey('home-tab-bar')),
        );
        final addRect = tester.getRect(
          find.byKey(const ValueKey('premium-add-entry')),
        );
        expect(addRect.top, greaterThanOrEqualTo(navRect.top));
        expect(find.text('Add an entry'), findsNothing);
        expect(find.text('Transfer'), findsOneWidget);
        expect(find.text('Good morning'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('premium-milestones-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('premium-settings-button')),
          findsOneWidget,
        );

        // Switch tabs cleanly via the universal floating nav bar.
        await tester.tap(find.bySemanticsLabel('Plan tab'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Plan tab, selected'), findsOneWidget);

        // Open EntryPage directly from the floating center + button.
        await tester.tap(find.byKey(const ValueKey('premium-add-entry')));
        await tester.pumpAndSettle();
        expect(find.byType(EntryPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Editorial header and redesigned UpcomingBillsCard empty state fit cleanly at 320px 1.6x scale',
    (tester) async {
      configure(tester, const Size(320, 568), scale: 1.6);
      final base = Ledger.empty().copy(
        preferences: const Preferences(
          welcomed: true,
          visualStyle: VisualStyle.powderBlue,
          reduceMotion: true,
        ),
        wallets: const [Wallet.cash, Wallet.gcash],
        openings: {Wallet.cash: 50000, Wallet.gcash: 25000},
      );
      final app = fixture(base);
      addTearDown(app.dispose);

      await tester.pumpWidget(PocketApp(controller: app));
      await tester.pumpAndSettle();

      expect(find.text('Good morning'), findsOneWidget);
      expect(find.byKey(const ValueKey('upcoming-bills-card')), findsOneWidget);
      expect(find.text('Upcoming bills'), findsOneWidget);
      expect(find.text('Track recurring bills & due dates'), findsOneWidget);
      expect(find.byKey(const ValueKey('upcoming-bills-add')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '4-step WelcomePage onboarding configures theme, PH wallet, opening balance, and notifications',
    (tester) async {
      configure(tester, const Size(390, 844));
      final bridge = _FakeOnboardingBridge(grantNotifications: true);
      final initial = Ledger.empty();
      final app = AppController(
        store: MemoryLedgerStore(initial),
        bridge: bridge,
        clock: () => DateTime(2026, 10, 12, 12),
      )..ledger = initial;
      addTearDown(app.dispose);

      await tester.pumpWidget(PocketApp(controller: app));
      await tester.pumpAndSettle();

      // Step 1: Welcome
      expect(find.text('Ponpon'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding-skip')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();

      // Step 2: Live theme switch
      expect(find.text('Pick your look'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding-style-premium')),
      );
      await tester.tap(find.byKey(const ValueKey('onboarding-style-premium')));
      await tester.pumpAndSettle();
      expect(app.ledger.preferences.visualStyle, VisualStyle.premium);

      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding-next')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();

      // Step 3: Add Maya wallet + Cash opening balance
      expect(find.text('Your wallets'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding-wallet-maya')),
      );
      await tester.tap(find.byKey(const ValueKey('onboarding-wallet-maya')));
      await tester.pumpAndSettle();
      expect(
        app.ledger.availableWallets.any((w) => w.label == 'Maya'),
        isTrue,
      );

      final cashOpening = find.byKey(const ValueKey('onboarding-opening-cash'));
      await tester.ensureVisible(cashOpening);
      await tester.enterText(cashOpening, '1500');
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding-next')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();
      expect(app.ledger.openings[Wallet.cash], 150000);

      // Step 4: Notification permission + Quick tips
      expect(find.text('Reminders & quick tips'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('onboarding-enable-notifications')),
      );
      await tester.pumpAndSettle();
      expect(bridge.permissionRequests, 1);
      expect(bridge.setReminderCalls, 1);
      expect(bridge.lastReminderEnabled, isTrue);
      expect(bridge.lastReminderMinute, 20 * 60);
      expect(find.text('Notifications enabled'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding-finish')),
      );
      await tester.tap(find.byKey(const ValueKey('onboarding-finish')));
      await tester.pumpAndSettle();

      expect(app.ledger.preferences.welcomed, isTrue);
      expect(find.byType(HomeShell), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Onboarding handles compact/landscape without overflow and Settings replays Setup guide cleanly',
    (tester) async {
      // Compact portrait Step 1 -> opening balances shortcut to Step 3
      configure(tester, const Size(320, 568), scale: 1.5);
      final app = fixture(Ledger.empty());
      addTearDown(app.dispose);

      await tester.pumpWidget(PocketApp(controller: app));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('welcome-opening-balances')),
      );
      await tester.tap(find.byKey(const ValueKey('welcome-opening-balances')));
      await tester.pumpAndSettle();
      expect(find.text('Your wallets'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Landscape responsiveness on Step 2
      configure(tester, const Size(844, 390));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('onboarding-back')));
      await tester.pumpAndSettle();
      expect(find.text('Pick your look'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Complete via Skip
      await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
      await tester.pumpAndSettle();
      expect(app.ledger.preferences.welcomed, isTrue);
      expect(find.byType(HomeShell), findsOneWidget);

      // Replay from Settings -> Setup guide & tour without modifying data
      configure(tester, const Size(390, 844));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('premium-settings-button')));
      await tester.pumpAndSettle();

      final guideRow = find.byKey(const ValueKey('settings-setup-guide'));
      await tester.ensureVisible(guideRow);
      await tester.tap(guideRow);
      await tester.pumpAndSettle();

      expect(find.text('Ponpon'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Animated 2-phase WalletCardDeck swipe-up and swipe-down cycle cleanly without reduced motion',
    (tester) async {
      configure(tester, const Size(390, 844));
      final base = synthetic(populated: true);
      final app = fixture(
        base.copy(
          preferences: base.preferences.copy(
            visualStyle: VisualStyle.premium,
            reduceMotion: false,
          ),
        ),
      );
      addTearDown(app.dispose);

      await tester.pumpWidget(PocketApp(controller: app));
      await tester.pumpAndSettle();

      // Cash starts focused in front; swipe up on front card to cycle to GCash.
      expect(
        tester.widget<WalletCardDeck>(find.byType(WalletCardDeck)).wallets.length,
        greaterThanOrEqualTo(2),
      );
      final firstFront = find.byKey(const ValueKey('wallet-deck-card-cash'));
      await tester.drag(firstFront, const Offset(0, -90));
      await tester.pumpAndSettle();

      // Now swipe down on GCash to cycle cleanly back to Cash.
      final secondFront = find.byKey(const ValueKey('wallet-deck-card-gcash'));
      await tester.drag(secondFront, const Offset(0, 90));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Custom category color renders consistently across TodayPage quick categories and EntryPage chips',
    (tester) async {
      configure(tester, const Size(390, 844));
      final base = synthetic(populated: false);
      final customFood = base.category('food')!.copy(color: 'rose');
      final app = fixture(
        base.copy(
          categories: [
            for (final c in base.categories)
              if (c.id == 'food') customFood else c,
          ],
          preferences: base.preferences.copy(
            visualStyle: VisualStyle.original,
            reduceMotion: true,
            widgetCategories: const ['food', 'travel', 'bills', 'shopping'],
          ),
        ),
      );
      addTearDown(app.dispose);

      await tester.pumpWidget(PocketApp(controller: app));
      await tester.pumpAndSettle();

      final expectedRose = Palette(false, VisualStyle.original).danger;
      final quickFoodTile = tester.widget<IconTile>(
        find.descendant(
          of: find.byKey(const ValueKey('quick-category-food')),
          matching: find.byType(IconTile),
        ),
      );
      expect(quickFoodTile.color, expectedRose);

      await tester.tap(find.byKey(const ValueKey('premium-add-entry')));
      await tester.pumpAndSettle();

      final entryFoodText = tester.widget<Text>(
        find.descendant(
          of: find.byType(EntryPage),
          matching: find.text('Food'),
        ),
      );
      expect(entryFoodText.style?.color, expectedRose);
      expect(tester.takeException(), isNull);
    },
  );
}
