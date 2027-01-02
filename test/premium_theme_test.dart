import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_entry/app_controller.dart';
import 'package:pocket_entry/data/storage.dart';
import 'package:pocket_entry/domain/ledger.dart';
import 'package:pocket_entry/domain/milestones.dart';
import 'package:pocket_entry/main.dart';
import 'package:pocket_entry/ui/entry_page.dart';
import 'package:pocket_entry/ui/premium_chrome.dart';
import 'package:pocket_entry/ui/screens.dart';
import 'package:pocket_entry/ui/wallet_card.dart';

import 'ui_test.dart' show configure, fixture, loadFonts, synthetic;

void main() {
  setUpAll(loadFonts);

  test(
    'Premium style round trips and migrates legacy "adventure" preferences',
    () {
      final prefs = const Preferences(
        visualStyle: VisualStyle.premium,
        theme: 'light',
      );
      final encoded = prefs.toJson();
      expect(encoded['visualStyle'], 'premium');
      final loaded = Preferences.fromJson(encoded);
      expect(loaded.visualStyle, VisualStyle.premium);
      expect(loaded.theme, 'light');

      final legacy = Map<String, dynamic>.from(encoded)
        ..['visualStyle'] = 'adventure';
      final migrated = Preferences.fromJson(legacy);
      expect(migrated.visualStyle, VisualStyle.premium);
      expect(migrated.theme, 'light');
    },
  );

  test(
    'Wallet.cardStyle omits null in v6 JSON, validates presets, and auto-detects',
    () {
      const legacyCash = Wallet(id: 'cash', label: 'Cash', icon: 'cash');
      expect(legacyCash.toJson().containsKey('cardStyle'), isFalse);

      final custom = const Wallet(
        id: 'w1',
        label: 'My Card',
        color: 'blue',
        cardStyle: 'roseGold',
      );
      final roundTripped = Wallet.fromJson(custom.toJson());
      expect(roundTripped.cardStyle, 'roseGold');

      expect(
        () => Wallet.fromJson({
          ...custom.toJson(),
          'cardStyle': 'invalid_style',
        }),
        throwsA(isA<LedgerException>()),
      );

      expect(
        resolveWalletCardStyle(const Wallet(id: 'a', label: 'GCash')),
        'gcash',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'b', label: 'Maya Savings')),
        'maya',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'c', label: 'PayMaya')),
        'maya',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'd', label: 'MariBank')),
        'maribank',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'e', label: 'SeaBank')),
        'maribank',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'f', label: 'GoTyme Bank')),
        'gotyme',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'g', label: 'BPI Payroll')),
        'bpi',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'h', label: 'BDO Kabayan')),
        'bdo',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'i', label: 'UnionBank')),
        'unionbank',
      );
      expect(
        resolveWalletCardStyle(const Wallet(id: 'j', label: 'Petty Cash')),
        'cash',
      );
      expect(
        resolveWalletCardStyle(
          const Wallet(id: 'k', label: 'Vault', color: 'green'),
        ),
        'emerald',
      );
      expect(
        resolveWalletCardStyle(
          const Wallet(id: 'l', label: 'Reserve', color: 'slate'),
        ),
        'pearl',
      );
      expect(
        resolveWalletCardStyle(
          const Wallet(
            id: 'm',
            label: 'GCash',
            color: 'plum',
            cardStyle: 'obsidian',
          ),
        ),
        'obsidian',
      );
    },
  );

  testWidgets('Premium home renders balance card, stacked deck, and floating bar', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    const maya = Wallet(id: 'maya', label: 'Maya', icon: 'phone', color: 'green');
    final base = synthetic(populated: false);
    final app = fixture(
      base.copy(
        wallets: [...Wallet.values, maya],
        openings: {Wallet.cash: 120000, Wallet.gcash: 45000, maya: 85000},
        preferences: base.preferences.copy(visualStyle: VisualStyle.premium),
      ),
    );
    addTearDown(app.dispose);
    await tester.pumpWidget(PocketApp(controller: app));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('premium-today-scroll')), findsOneWidget);
    expect(find.byKey(const ValueKey('premium-balance-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-total-balance')), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-share-bar')), findsOneWidget);
    expect(find.byType(PremiumFloatingNavBar), findsOneWidget);
    expect(find.byKey(const ValueKey('premium-add-entry')), findsOneWidget);
    expect(find.byType(WalletCardDeck), findsOneWidget);

    // Tap a background card in the deck to bring it to the front.
    final cashCard = find.byKey(const ValueKey('wallet-deck-card-cash'));
    final gcashCard = find.byKey(const ValueKey('wallet-deck-card-gcash'));
    final initialCashTop = tester.getTopLeft(cashCard).dy;
    final initialGcashTop = tester.getTopLeft(gcashCard).dy;
    expect(initialGcashTop, lessThan(initialCashTop));

    await tester.tapAt(tester.getTopLeft(gcashCard) + const Offset(40, 20));
    await tester.pumpAndSettle();

    final afterCashTop = tester.getTopLeft(cashCard).dy;
    final afterGcashTop = tester.getTopLeft(gcashCard).dy;
    expect(afterGcashTop, greaterThan(afterCashTop));

    // Toggle Spread / Stack mode.
    await tester.tap(find.byKey(const ValueKey('wallet-deck-spread-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('wallet-deck-spread-card-gcash')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('wallet-deck-spread-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('wallet-deck-card-gcash')), findsOneWidget);

    // Center + button opens EntryPage immediately.
    await tester.tap(find.byKey(const ValueKey('premium-add-entry')));
    await tester.pumpAndSettle();
    expect(find.byType(EntryPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Premium layout fits compact portrait 320x568 at 1.6x and landscape 844x390', (
    tester,
  ) async {
    configure(tester, const Size(320, 568), scale: 1.6);
    final base = synthetic();
    final app = fixture(
      base.copy(
        preferences: base.preferences.copy(visualStyle: VisualStyle.premium),
      ),
    );
    addTearDown(app.dispose);
    await tester.pumpWidget(PocketApp(controller: app));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Switch across all 4 tabs via floating nav bar.
    for (final label in ['History tab', 'Plan tab', 'Loans tab', 'Home tab']) {
      await tester.tap(find.bySemanticsLabel(RegExp('^$label')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Landscape check on Home and EntryPage.
    configure(tester, const Size(844, 390), scale: 1.0);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('premium-add-entry')));
    await tester.pumpAndSettle();
    expect(find.byType(EntryPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Privacy eye toggle masks and unmasks balances without mutating ledger', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    for (final style in [VisualStyle.original, VisualStyle.premium]) {
      final base = synthetic(populated: false);
      final app = fixture(
        base.copy(
          openings: {Wallet.cash: 50000, Wallet.gcash: 25000},
          preferences: base.preferences.copy(visualStyle: style),
        ),
      );
      final before = app.ledger.encode();
      await tester.pumpWidget(PocketApp(controller: app));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('home-total-balance'))).data,
        '₱750.00',
      );
      await tester.tap(
        find.byKey(const ValueKey('home-balance-privacy-toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('home-total-balance'))).data,
        '₱••••••',
      );
      expect(app.ledger.encode(), before);

      await tester.tap(
        find.byKey(const ValueKey('home-balance-privacy-toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('home-total-balance'))).data,
        '₱750.00',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      app.dispose();
    }
  });

  testWidgets('WalletEditorPage shows live WalletCard preview and Card design selector', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(synthetic(populated: false));
    addTearDown(app.dispose);
    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: WalletEditorPage(app: app),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wallet-editor-preview')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('wallet-name')), 'Maya Bank');
    await tester.pumpAndSettle();
    expect(find.text('Maya Bank'), findsWidgets);

    final bpiChip = find.byKey(const ValueKey('wallet-card-style-bpi'));
    await tester.ensureVisible(bpiChip);
    await tester.tap(bpiChip);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Save wallet'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save wallet'));
    await tester.pumpAndSettle();
    expect(
      app.ledger.wallets.any((w) => w.label == 'Maya Bank' && w.cardStyle == 'bpi'),
      isTrue,
    );
  });

  testWidgets('WalletsPage renders WalletCard headers and View transactions filters History', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(synthetic(populated: true));
    addTearDown(app.dispose);
    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: WalletsPage(app: app),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wallet-open-manage-cash')), findsOneWidget);
    expect(find.byType(WalletCard), findsWidgets);

    await tester.tap(find.text('View transactions').first);
    await tester.pumpAndSettle();
    expect(find.byType(HistoryPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsPage locks theme switcher for both Midnight and Graphite', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    for (final style in [VisualStyle.midnight, VisualStyle.graphite]) {
      final base = synthetic(theme: 'light');
      final app = fixture(
        base.copy(preferences: base.preferences.copy(visualStyle: style)),
      );
      await tester.pumpWidget(
        PocketApp(
          controller: app,
          testHome: SettingsPage(app: app),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('theme-light')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final control = tester.widget<CupertinoSlidingSegmentedControl<String>>(
        find.byType(CupertinoSlidingSegmentedControl<String>),
      );
      expect(control.groupValue, 'dark');
      expect(control.disabledChildren, {'system', 'light', 'dark'});
      expect(
        find.textContaining('uses dark appearance'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      app.dispose();
    }
  });

  testWidgets('VisualStylePage shows Premium flagship card and persists selection', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(synthetic(populated: false));
    addTearDown(app.dispose);
    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: VisualStylePage(app: app),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('style-premium'));
    await tester.scrollUntilVisible(
      card,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Premium'), findsOneWidget);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(app.ledger.preferences.visualStyle, VisualStyle.premium);
  });

  test('PonPonMilestones derive from ledger state and respect undo', () async {
    final dir = Directory.systemTemp.createTempSync('ponpon-milestones-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final ledger = synthetic(populated: false);
    final app = AppController(
      store: FileLedgerStore(dir),
      clock: () => DateTime(2026, 10, 20, 10),
    )..ledger = ledger.copy(
        preferences: ledger.preferences.copy(visualStyle: VisualStyle.premium),
      );
    addTearDown(app.dispose);

    expect(
      PonPonMilestones.has(app.ledger, PonPonMilestone.firstEntry),
      isFalse,
    );
    app.startDraft(categoryId: 'food');
    app.draft!.amount = '120';
    expect(await app.saveDraft(Wallet.cash), isTrue);
    expect(
      PonPonMilestones.has(app.ledger, PonPonMilestone.firstEntry),
      isTrue,
    );
    expect(app.milestoneReward?.kind, MilestoneRewardKind.saved);
    expect(app.milestoneReward?.milestone, PonPonMilestone.firstEntry);

    expect(await app.undo(), isTrue);
    expect(app.milestoneReward, isNull);
    expect(
      PonPonMilestones.has(app.ledger, PonPonMilestone.firstEntry),
      isFalse,
    );
  });

  testWidgets('PremiumMilestoneOverlay renders confetti on milestone and settles cleanly', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final base = synthetic(populated: false);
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

    app.showMilestoneReward(
      MilestoneRewardKind.billCompleted,
      milestone: PonPonMilestone.finishedBill,
    );
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byKey(const ValueKey('premium-reward-art')), findsOneWidget);
    expect(find.byKey(const ValueKey('premium-confetti')), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(app.milestoneReward, isNull);
    expect(tester.takeException(), isNull);
  });

  test('Legacy v6 JSON backup decodes cleanly with null cardStyle and adventure migration', () {
    final v6 = Ledger.empty()
        .copy(openings: {Wallet.cash: 50000, Wallet.gcash: 0})
        .toJson();
    final prefs = Map<String, dynamic>.from(v6['preferences'] as Map)
      ..['visualStyle'] = 'adventure';
    v6['preferences'] = prefs;
    final decoded = Ledger.decode(jsonEncode(v6));
    expect(decoded.preferences.visualStyle, VisualStyle.premium);
    expect(decoded.wallets.first.cardStyle, isNull);
    expect(resolveWalletCardStyle(decoded.wallets.first), 'cash');
  });
}
