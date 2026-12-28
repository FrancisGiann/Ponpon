import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_entry/app_controller.dart';
import 'package:pocket_entry/data/storage.dart';
import 'package:pocket_entry/domain/ledger.dart';
import 'package:pocket_entry/main.dart';
import 'package:pocket_entry/ui/design.dart';
import 'package:pocket_entry/ui/screens.dart';

import 'ui_test.dart' show configure, loadFonts;

void main() {
  setUpAll(loadFonts);

  testWidgets('Loans tab records an existing loan and final repayment', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = AppController(
      store: MemoryLedgerStore(Ledger.empty()),
      clock: () => DateTime(2026, 11, 16, 12),
    );
    addTearDown(app.dispose);
    app.ledger = Ledger.empty().copy(
      openings: {Wallet.cash: 10000, Wallet.gcash: 0},
      preferences: const Preferences(welcomed: true, reduceMotion: true),
    );

    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: HomeShell(app: app, initialTab: 3),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loans tab, selected'), findsOneWidget);
    expect(find.text('Projected balance'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(LoansPage),
        matching: find.byWidgetPredicate(
          (widget) => widget is Press && widget.label == 'Add loan',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField).at(0), 'Ari');
    await tester.enterText(find.byType(CupertinoTextField).at(1), '50.00');
    await tester.tap(find.text('Already existed'));
    await tester.pumpAndSettle();
    final paidField = find.byType(CupertinoTextField).at(2);
    expect(tester.widget<CupertinoTextField>(paidField).controller!.text, '');
    expect(tester.widget<CupertinoTextField>(paidField).placeholder, '0.00');
    await tester.enterText(paidField, '10.00');
    await tester.tap(find.text('New loan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Already existed'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CupertinoTextField>(paidField).controller!.text,
      '10.00',
    );
    await tester.tap(find.text('Save loan'));
    await tester.pumpAndSettle();

    expect(app.ledger.loans.single.funded, isFalse);
    expect(app.ledger.loans.single.alreadyRepaidCentavos, 1000);
    expect(app.ledger.entries, isEmpty);
    expect(app.ledger.calculate(Wallet.cash).balance, 10000);
    expect(find.text('Ari'), findsOneWidget);
    await tester.tap(find.text('Ari'));
    await tester.pumpAndSettle();
    expect(find.text('₱40.00 remaining · ₱50.00 original'), findsOneWidget);

    await tester.tap(find.text('Record repayment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField).first, '40.00');
    await tester.tap(
      find.descendant(
        of: find.byType(LoanPaymentPage),
        matching: find.widgetWithText(GroupRow, 'Received in'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(
            of: find.byType(SheetFrame).last,
            matching: find.text('GCash'),
          )
          .last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save repayment'));
    await tester.pumpAndSettle();

    expect(app.ledger.loans.single.completed(app.ledger), isTrue);
    expect(app.ledger.calculate(Wallet.gcash).balance, 4000);
    expect(app.ledger.total(EntryKind.income), 0);
    expect(app.celebratedLoanId, app.ledger.loans.single.id);
    expect(find.text('Loan paid in full'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('bill-celebration-completed')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('blank initial repayment saves as zero', (tester) async {
    configure(tester, const Size(390, 844));
    final app = AppController(
      store: MemoryLedgerStore(Ledger.empty()),
      clock: () => DateTime(2026, 11, 16, 12),
    );
    addTearDown(app.dispose);
    app.ledger = Ledger.empty().copy(
      openings: {Wallet.cash: 10000},
      preferences: const Preferences(welcomed: true, reduceMotion: true),
    );

    await tester.pumpWidget(
      PocketApp(
        controller: app,
        testHome: HomeShell(app: app, initialTab: 3),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No loans yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('loans-history-button')));
    await tester.pumpAndSettle();
    expect(find.text('No loan history yet'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(LoansPage),
        matching: find.byWidgetPredicate(
          (widget) => widget is Press && widget.label == 'Add loan',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField).at(0), 'Ari');
    await tester.enterText(find.byType(CupertinoTextField).at(1), '50.00');
    await tester.tap(find.text('Already existed'));
    await tester.pumpAndSettle();
    final paidField = find.byType(CupertinoTextField).at(2);
    expect(tester.widget<CupertinoTextField>(paidField).controller!.text, '');
    expect(tester.widget<CupertinoTextField>(paidField).placeholder, '0.00');

    await tester.tap(find.text('Save loan'));
    await tester.pumpAndSettle();
    expect(app.ledger.loans.single.alreadyRepaidCentavos, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final bills in [true, false]) {
    testWidgets(
      'Adventure history action fits enlarged narrow layout for ${bills ? 'Bills' : 'Loans'}',
      (tester) async {
        configure(tester, const Size(320, 640), scale: 1.5);
        final ledger = Ledger.empty().copy(
          preferences: const Preferences(
            welcomed: true,
            haptics: false,
            reduceMotion: true,
          ).copy(visualStyle: VisualStyle.adventure),
        );
        final app = AppController(store: MemoryLedgerStore(ledger))
          ..ledger = ledger;
        addTearDown(app.dispose);
        await tester.pumpWidget(
          PocketApp(
            controller: app,
            testHome: bills ? BillsPage(app: app) : LoansPage(app: app),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.byKey(
          ValueKey(bills ? 'bills-history-button' : 'loans-history-button'),
        );
        expect(button, findsOneWidget);
        expect(
          find.byType(CupertinoSlidingSegmentedControl<bool>),
          findsNothing,
        );
        expect(tester.getRect(button).right, lessThanOrEqualTo(320));
        final add = find.byWidgetPredicate(
          (widget) =>
              widget is Press &&
              widget.label == (bills ? 'Add bill' : 'Add loan'),
        );
        expect(add, findsOneWidget);
        expect(
          tester.getCenter(button).dy,
          closeTo(tester.getCenter(add).dy, 2),
        );
        expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
        // CupertinoNavigationBar constrains its trailing controls to 44dp.
        expect(
          tester.getSize(button).height,
          greaterThanOrEqualTo(bills ? 44 : 48),
        );
        final summary = bills
            ? find.text('Total to pay')
            : find.byKey(const ValueKey('loan-projection-hud'));
        expect(
          tester.getTopLeft(summary).dy - tester.getBottomLeft(button).dy,
          lessThan(100),
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(
          find.text(bills ? 'No bill history yet' : 'No loan history yet'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(button, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final style in [VisualStyle.original, VisualStyle.adventure]) {
    testWidgets('Loans separate Active and History in $style', (tester) async {
      configure(tester, const Size(390, 844));
      final active = Loan(
        id: 'active_loan',
        borrower: 'Ari',
        principalCentavos: 10000,
        date: '2026-11-01',
        funded: false,
        alreadyRepaidCentavos: 2000,
        createdAt: 1,
        updatedAt: 1,
      );
      final completed = Loan(
        id: 'completed_loan',
        borrower: 'Zara',
        principalCentavos: 10000,
        date: '2026-10-01',
        funded: false,
        alreadyRepaidCentavos: 10000,
        createdAt: 1,
        updatedAt: 1,
      );
      final ledger = Ledger.empty().copy(
        openings: {Wallet.cash: 10000},
        loans: [active, completed],
        preferences: const Preferences(
          welcomed: true,
          haptics: false,
          reduceMotion: true,
        ).copy(visualStyle: style),
      );
      final app = AppController(
        store: MemoryLedgerStore(ledger),
        clock: () => DateTime(2026, 11, 16, 12),
      );
      addTearDown(app.dispose);
      app.ledger = ledger;

      await tester.pumpWidget(
        PocketApp(
          controller: app,
          testHome: HomeShell(app: app, initialTab: 3),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(LoansPage),
          matching: find.byType(CupertinoSlidingSegmentedControl<bool>),
        ),
        findsNothing,
      );
      expect(find.text('Projected balance'), findsOneWidget);
      expect(find.text('Ari'), findsOneWidget);
      expect(find.text('Zara'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('loans-history-button')));
      await tester.pumpAndSettle();
      expect(find.text('Projected balance'), findsNothing);
      expect(find.text('Zara'), findsOneWidget);
      expect(find.text('Ari'), findsNothing);

      expect(
        await app.recordLoanRepayment(
          reviewed: active,
          centavos: 8000,
          date: '2026-11-16',
          wallet: Wallet.cash,
        ),
        isTrue,
        reason: app.storageError,
      );
      await tester.pumpAndSettle();
      expect(find.text('Ari'), findsOneWidget);
      expect(find.text('Zara'), findsOneWidget);

      expect(await app.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Ari'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Ari'), findsOneWidget);
      expect(find.text('Zara'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
