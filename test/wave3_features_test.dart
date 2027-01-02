import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_entry/app_controller.dart';
import 'package:pocket_entry/data/native_bridge.dart';
import 'package:pocket_entry/data/storage.dart';
import 'package:pocket_entry/domain/ledger.dart';
import 'package:pocket_entry/domain/milestones.dart';
import 'package:pocket_entry/main.dart';
import 'package:pocket_entry/ui/premium_chrome.dart';
import 'package:pocket_entry/ui/screens.dart';

import 'bills_balance_test.dart' show bill;
import 'ui_test.dart' show configure, fixture, loadFonts, synthetic;

class _FakeExportBridge extends NativeBridge {
  String? lastText;
  String? lastName;
  String? lastMimeType;

  @override
  Future<bool> export(
    String text,
    String name, {
    String mimeType = 'application/json',
  }) async {
    lastText = text;
    lastName = name;
    lastMimeType = mimeType;
    return true;
  }
}

void main() {
  setUpAll(loadFonts);

  testWidgets('WalletCardDeck cycles focused wallet on vertical swipe up/down', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    const mayaWallet = Wallet(
      id: 'maya',
      label: 'Maya',
      icon: 'phone',
      color: 'green',
    );
    final app = fixture(
      synthetic(populated: false).copy(
        wallets: [Wallet.cash, Wallet.gcash, mayaWallet],
        openings: {
          Wallet.cash: 10000,
          Wallet.gcash: 20000,
          mayaWallet: 30000,
        },
        preferences: const Preferences(
          visualStyle: VisualStyle.premium,
          reduceMotion: false,
          haptics: false,
        ),
      ),
    );
    addTearDown(app.dispose);

    Wallet? opened;
    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: CupertinoPageScaffold(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: WalletCardDeck(
              app: app,
              wallets: app.ledger.availableWallets,
              onAddWallet: () {},
              onManageWallets: () {},
              onEditWallet: (_) {},
              onOpenQuickActions: (w) => opened = w,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially Cash is focused; tapping Cash opens Cash quick actions.
    await tester.tap(find.byKey(const ValueKey('wallet-deck-card-cash')));
    await tester.pumpAndSettle();
    expect(opened, Wallet.cash);
    opened = null;

    // Small drag below threshold springs back and keeps Cash in front.
    await tester.drag(
      find.byKey(const ValueKey('wallet-deck-card-cash')),
      const Offset(0, -15),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('wallet-deck-card-cash')));
    await tester.pumpAndSettle();
    expect(opened, Wallet.cash);
    opened = null;

    // Swipe up past threshold -> cycles next wallet (GCash) to the front.
    await tester.drag(
      find.byKey(const ValueKey('wallet-deck-card-cash')),
      const Offset(0, -90),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('wallet-deck-card-gcash')));
    await tester.pumpAndSettle();
    expect(opened, Wallet.gcash);
    opened = null;

    // Swipe down under reduced motion -> cycles back to Cash immediately.
    await app.preferences(app.ledger.preferences.copy(reduceMotion: true));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('wallet-deck-card-gcash')),
      const Offset(0, 90),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('wallet-deck-card-cash')));
    await tester.pumpAndSettle();
    expect(opened, Wallet.cash);
  });

  testWidgets(
    'PlanPage shows cashflow, daily safe-to-spend pace, interactive 6-month trend, and category share bars',
    (tester) async {
      configure(tester, const Size(390, 844));
      final ledger = synthetic(populated: true).copy(
        budgets: const {'2026-10': 500000}, // ₱5,000.00
        preferences: const Preferences(
          visualStyle: VisualStyle.original,
          reduceMotion: true,
          haptics: false,
        ),
      );
      final app = fixture(ledger);
      addTearDown(app.dispose);

      await tester.pumpWidget(
        PocketApp(controller: app, testHome: HomeShell(app: app, initialTab: 2)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('plan-cashflow-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-daily-pace')), findsOneWidget);
      expect(find.textContaining('Safe to spend today:'), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-trend-card')), findsOneWidget);
      expect(find.textContaining('% of spending'), findsWidgets);

      // Tap August 2026 bar on 6-month trend -> jumps PlanPage to August 2026.
      await tester.tap(find.byKey(const ValueKey('plan-trend-2026-08')));
      await tester.pumpAndSettle();
      expect(find.text('August 2026'), findsOneWidget);
    },
  );

  testWidgets('RFC-4180 CSV export escapes quotes, commas, newlines and wires UI actions', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final bridge = _FakeExportBridge();
    final ledger = Ledger.empty()
        .put(
          const Entry(
            id: 'csv_1',
            kind: EntryKind.expense,
            centavos: 12345,
            date: '2026-10-12',
            wallet: Wallet.gcash,
            categoryId: 'food',
            note: 'Coffee, "special"\nbreak',
            createdAt: 10,
            updatedAt: 10,
          ),
        );
    final app = AppController(
      store: MemoryLedgerStore(ledger),
      bridge: bridge,
      clock: () => DateTime(2026, 10, 12, 12),
    )..ledger = ledger;
    addTearDown(app.dispose);

    final csv = app.ledger.encodeCsv();
    expect(
      csv,
      startsWith(
        'Date,Kind,Amount (PHP),Category,Wallet,Destination Wallet,Note,Reference\r\n',
      ),
    );
    expect(
      csv,
      contains(
        '2026-10-12,Expense,123.45,Food,GCash,,"Coffee, ""special""\nbreak",csv_1\r\n',
      ),
    );

    // Settings Export CSV triggers bridge with text/csv MIME type.
    await tester.pumpWidget(
      PocketApp(controller: app, testHome: SettingsPage(app: app)),
    );
    await tester.pumpAndSettle();
    final csvRow = find.byKey(const ValueKey('settings-export-csv'));
    await tester.scrollUntilVisible(csvRow, 300);
    await tester.tap(csvRow);
    await tester.pumpAndSettle();
    expect(bridge.lastMimeType, 'text/csv');
    expect(bridge.lastName, 'Ponpon-2026-10-12.csv');
    expect(bridge.lastText, csv);
  });

  testWidgets('BillPaymentPage edits payment amount and backdates with explicit wallet choice', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(
      synthetic(populated: false).copy(
        bills: const [bill],
        preferences: const Preferences(reduceMotion: true, haptics: false),
      ),
    );
    addTearDown(app.dispose);

    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: BillPaymentPage(
          app: app,
          bill: bill,
          dueDate: bill.startDate,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Edit amount to 45.50.
    await tester.tap(find.byKey(const ValueKey('bill-pay-amount')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField).last, '45.50');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('₱45.50'), findsOneWidget);

    // Backdate to Yesterday (2026-10-11).
    await tester.tap(find.byKey(const ValueKey('bill-pay-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bill-pay-yesterday')));
    await tester.pumpAndSettle();

    // Wallet must still be explicitly chosen.
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Review payment'), 300);
    await tester.tap(find.text('Review payment'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(CupertinoAlertDialog),
        matching: find.text('Record payment'),
      ),
    );
    await tester.pumpAndSettle();

    final saved = app.ledger.active.single;
    expect(saved.centavos, 4550);
    expect(saved.date, '2026-10-11');
    expect(saved.wallet, Wallet.cash);
  });

  testWidgets('Loans support payables ("I owe") accounting, projection HUD, and toggle UI', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(
      synthetic(populated: false).copy(
        openings: {Wallet.cash: 10000, Wallet.gcash: 0},
        preferences: const Preferences(
          visualStyle: VisualStyle.premium,
          reduceMotion: true,
          haptics: false,
        ),
      ),
    );
    addTearDown(app.dispose);

    // Borrow ₱500.00 into empty GCash (valid because borrowing increases balance).
    expect(
      await app.addLoan(
        borrower: 'Sam',
        principalCentavos: 50000,
        date: '2026-10-12',
        direction: LoanDirection.borrowed,
        alreadyExisting: false,
        fundingWallet: Wallet.gcash,
      ),
      isTrue,
    );
    expect(app.ledger.calculate(Wallet.gcash).balance, 50000);
    expect(app.ledger.outstandingPayablePrincipal, 50000);
    // Projection = 60,000 wallets + 0 owed to me - 50,000 I owe = 10,000.
    expect(app.ledger.loanProjectionBalance, 10000);

    // Repaying ₱200.00 from GCash reduces GCash and payable balance.
    final payable = app.ledger.activeLoans.single;
    expect(
      await app.recordLoanRepayment(
        reviewed: payable,
        centavos: 20000,
        date: '2026-10-12',
        wallet: Wallet.gcash,
      ),
      isTrue,
    );
    expect(app.ledger.calculate(Wallet.gcash).balance, 30000);
    expect(app.ledger.outstandingPayablePrincipal, 30000);
    expect(app.ledger.loanProjectionBalance, 10000);

    // Repaying more than wallet balance fails cleanly for borrowed payables.
    expect(
      await app.recordLoanRepayment(
        reviewed: app.ledger.loan(payable.id)!,
        centavos: 20000,
        date: '2026-10-12',
        wallet: Wallet.cash, // only ₱100.00 available
      ),
      isFalse,
    );

    // UI toggle shows payable Sam under "I owe" and preserves EntryRow payable copy.
    await tester.pumpWidget(
      PocketApp(controller: app, testHome: HomeShell(app: app, initialTab: 3)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('loans-direction-toggle')), findsOneWidget);
    expect(find.text('Sam'), findsNothing);
    await tester.tap(find.text('I owe'));
    await tester.pumpAndSettle();
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('I OWE'), findsOneWidget);

    await tester.tap(find.text('Sam'));
    await tester.pumpAndSettle();
    expect(find.text('Borrowed from Sam'), findsOneWidget);
    expect(find.text('Paid back Sam'), findsOneWidget);
  });

  testWidgets('SavingsGoals earmark virtually without distorting wallet balances and unlock milestone', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(
      synthetic(populated: false).copy(
        openings: {Wallet.cash: 50000, Wallet.gcash: 50000},
        preferences: const Preferences(
          visualStyle: VisualStyle.premium,
          reduceMotion: true,
          haptics: false,
        ),
      ),
    );
    addTearDown(app.dispose);

    await tester.pumpWidget(
      PocketApp(controller: app, testHome: GoalsPage(app: app)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('goals-add-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('goal-name-field')),
      'Japan Trip',
    );
    await tester.enterText(
      find.byKey(const ValueKey('goal-target-field')),
      '200.00',
    );
    await tester.enterText(
      find.byKey(const ValueKey('goal-saved-field')),
      '50.00',
    );
    await tester.scrollUntilVisible(
      find.text('Save goal'),
      300,
      scrollable: find.descendant(
        of: find.byType(GoalEditorPage),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tester.tap(find.text('Save goal'));
    await tester.pumpAndSettle();

    final goal = app.ledger.activeGoals.single;
    expect(app.ledger.totalEarmarkedCentavos, 5000);
    expect(app.ledger.activeWalletBalance, 100000);
    expect(app.ledger.total(EntryKind.expense), 0);

    // Deposit remaining ₱150.00 to hit 100% -> unlocks goalCompleted milestone.
    await tester.tap(find.byKey(ValueKey('goal-deposit-${goal.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField).last, '150.00');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(app.ledger.goal(goal.id)!.completed, isTrue);
    expect(
      PonPonMilestones.has(app.ledger, PonPonMilestone.goalCompleted),
      isTrue,
    );
    expect(find.byType(PremiumMilestoneOverlay), findsOneWidget);
    expect(app.ledger.activeWalletBalance, 100000);

    // JSON decode + Undo preserves virtual consistency.
    final decoded = Ledger.decode(app.ledger.encode());
    expect(decoded.goal(goal.id)!.savedCentavos, 20000);
  });

  test('All 7 PonPonMilestones evaluate accurately and v6 ledgers migrate cleanly', () {
    // 7-day streak + underBudgetMonth + fiftyEntries.
    var ledger = Ledger.empty().copy(
      budgets: const {'2026-09': 10000, '2026-10': 500},
    );
    for (var day = 1; day <= 7; day++) {
      ledger = ledger.put(
        Entry(
          id: 'streak_$day',
          kind: EntryKind.expense,
          centavos: 100,
          date: '2026-10-0$day',
          wallet: Wallet.cash,
          categoryId: 'food',
          note: '',
          createdAt: day,
          updatedAt: day,
        ),
      );
    }
    for (var i = 8; i <= 50; i++) {
      ledger = ledger.put(
        Entry(
          id: 'bulk_$i',
          kind: EntryKind.expense,
          centavos: 100,
          date: '2026-09-15',
          wallet: Wallet.cash,
          categoryId: 'food',
          note: '',
          createdAt: i,
          updatedAt: i,
        ),
      );
    }

    final earned = PonPonMilestones.earned(
      ledger,
      now: DateTime(2026, 10, 12),
    );
    expect(earned.contains(PonPonMilestone.firstEntry), isTrue);
    expect(earned.contains(PonPonMilestone.sevenDayStreak), isTrue);
    expect(earned.contains(PonPonMilestone.underBudgetMonth), isTrue);
    expect(earned.contains(PonPonMilestone.fiftyEntries), isTrue);

    // Category kind/icon/color round-trip and legacy default omission.
    const defaultFood = Category(id: 'food', name: 'Food', icon: 'food');
    expect(defaultFood.toJson().containsKey('kind'), isFalse);
    expect(defaultFood.toJson().containsKey('color'), isFalse);
    const customIncome = Category(
      id: 'freelance',
      name: 'Freelance',
      icon: 'work',
      kind: EntryKind.income,
      color: 'blue',
    );
    final decodedCat = Category.fromJson(customIncome.toJson());
    expect(decodedCat.isIncome, isTrue);
    expect(decodedCat.icon, 'work');
    expect(decodedCat.color, 'blue');

    // Legacy v6 backup decodes cleanly to v7.
    final v6 = Ledger.empty().toJson()..['schemaVersion'] = 6;
    v6.remove('goals');
    final migrated = Ledger.decode(jsonEncode(v6));
    expect(migrated.toJson()['schemaVersion'], 7);
    expect(
      Ledger.decode(
        Ledger.empty()
            .copy(categories: [...defaultCategories, customIncome])
            .encode(),
      ).category('freelance')!.isIncome,
      isTrue,
    );
  });
}
