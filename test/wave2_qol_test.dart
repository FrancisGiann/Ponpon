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

class _FakeRestoreBridge extends NativeBridge {
  int pickBackupCalls = 0;

  @override
  Future<String?> pickBackup() async {
    pickBackupCalls++;
    return null;
  }
}

void main() {
  setUpAll(loadFonts);

  testWidgets('HomeShell transitions tabs smoothly and honours reduced motion', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(
      synthetic().copy(
        preferences: const Preferences(
          visualStyle: VisualStyle.original,
          reduceMotion: false,
          haptics: false,
        ),
      ),
    );
    addTearDown(app.dispose);

    await tester.pumpWidget(PocketApp(controller: app, testHome: HomeShell(app: app)));
    await tester.pumpAndSettle();

    expect(find.byType(TodayPage), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('History tab'));
    await tester.pump(const Duration(milliseconds: 85));
    expect(find.byType(HistoryPage), findsOneWidget);
    await tester.pumpAndSettle();

    // Reduced motion completes switch synchronously without needing frames.
    await app.preferences(
      app.ledger.preferences.copy(reduceMotion: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Plan tab'));
    await tester.pump();
    expect(find.byType(PlanPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FeedbackBanner shows semantic tone and defers to PremiumMilestoneOverlay on reward',
    (tester) async {
      configure(tester, const Size(390, 844));
      final app = fixture(
        synthetic(populated: false).copy(
          preferences: const Preferences(
            visualStyle: VisualStyle.premium,
            reduceMotion: true,
            haptics: false,
          ),
        ),
      );
      addTearDown(app.dispose);

      await tester.pumpWidget(PocketApp(controller: app, testHome: HomeShell(app: app)));
      await tester.pumpAndSettle();

      app.notifyFeedback(
        'Check local storage space.',
        tone: FeedbackTone.warning,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('feedback-icon-warning')), findsOneWidget);
      expect(find.byKey(const ValueKey('feedback-icon-success')), findsNothing);

      app.clearFeedback();
      await tester.pumpAndSettle();

      // First entry in Premium unlocks milestone overlay and hides duplicate FeedbackBanner.
      app.startDraft(categoryId: 'food');
      app.draft!.amount = '25.00';
      expect(await app.saveDraft(Wallet.cash), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(PremiumMilestoneOverlay), findsOneWidget);
      expect(find.byKey(const ValueKey('feedback-icon-success')), findsNothing);
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(app.ledger.active, isEmpty);
    },
  );

  testWidgets(
    'EntryPage supports inline math, quick-add chips, Yesterday, full category scroll, and compact note badge',
    (tester) async {
      configure(tester, const Size(390, 844));
      final app = fixture(
        synthetic(populated: false).copy(
          preferences: const Preferences(
            visualStyle: VisualStyle.original,
            reduceMotion: true,
            haptics: false,
          ),
        ),
      );
      addTearDown(app.dispose);
      app.startDraft(categoryId: 'food');

      await tester.pumpWidget(
        PocketApp(controller: app, testHome: EntryPage(controller: app)),
      );
      await tester.pumpAndSettle();

      // Inline math: 120 + 45 = 165, then − 15 saved directly -> 150.00.
      await tester.tap(find.byKey(const ValueKey('key-1')));
      await tester.tap(find.byKey(const ValueKey('key-2')));
      await tester.tap(find.byKey(const ValueKey('key-0')));
      await tester.tap(find.byKey(const ValueKey('key-math-plus')));
      await tester.pumpAndSettle();
      expect(app.draft!.amount, '120');

      await tester.tap(find.byKey(const ValueKey('key-4')));
      await tester.tap(find.byKey(const ValueKey('key-5')));
      await tester.tap(find.byKey(const ValueKey('key-math-equals')));
      await tester.pumpAndSettle();
      expect(app.draft!.amount, '165.00');

      // Backspace on empty RHS clears pending operator cleanly.
      await tester.tap(find.byKey(const ValueKey('key-math-minus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('key-⌫')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('key-math-equals')), findsNothing);

      // Quick-add chip +50 -> 215.
      await tester.tap(find.byKey(const ValueKey('quick-add-50')));
      await tester.pumpAndSettle();
      expect(app.draft!.amount, '215.00');

      // Negative subtraction guard does not corrupt Draft.amount.
      await tester.tap(find.byKey(const ValueKey('key-math-minus')));
      await tester.tap(find.byKey(const ValueKey('key-5')));
      await tester.tap(find.byKey(const ValueKey('key-0')));
      await tester.tap(find.byKey(const ValueKey('key-0')));
      await tester.tap(find.byKey(const ValueKey('save-cash')));
      await tester.pumpAndSettle();
      expect(app.ledger.active, isEmpty);
      expect(app.draft!.amount, '215.00');

      // Clear invalid operand & pending operator via backspace, then add + 10.
      await tester.tap(find.byKey(const ValueKey('key-⌫')));
      await tester.tap(find.byKey(const ValueKey('key-⌫')));
      await tester.tap(find.byKey(const ValueKey('key-⌫')));
      await tester.tap(find.byKey(const ValueKey('key-⌫')));
      await tester.tap(find.byKey(const ValueKey('key-math-plus')));
      await tester.tap(find.byKey(const ValueKey('key-1')));
      await tester.tap(find.byKey(const ValueKey('key-0')));
      await tester.tap(find.byKey(const ValueKey('entry-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('entry-date-yesterday')));
      await tester.pumpAndSettle();
      expect(
        app.draft!.date,
        dayKey(app.clock().subtract(const Duration(days: 1))),
      );

      // Horizontal category strip exposes later categories directly (not capped at 4).
      expect(find.text('School supplies'), findsOneWidget);

      // Saving with active expression evaluates 215 + 10 -> 225.00.
      await tester.tap(find.byKey(const ValueKey('save-cash')));
      await tester.pumpAndSettle();
      expect(app.ledger.active.single.centavos, 22500);

      // Verify landscape hides quick-add chips and never overflows.
      configure(tester, const Size(844, 390));
      app.startDraft(categoryId: 'food');
      await tester.pumpWidget(
        PocketApp(
          key: const ValueKey('entry-landscape'),
          controller: app,
          testHome: EntryPage(controller: app),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quick-add-50')), findsNothing);
      expect(tester.takeException(), isNull);

      // Compact portrait shows note badge dot when draft.note is non-empty.
      configure(tester, const Size(320, 568));
      app.draft!.note = 'Milk tea';
      await tester.pumpWidget(
        PocketApp(
          key: const ValueKey('entry-compact'),
          controller: app,
          testHome: EntryPage(controller: app),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('entry-note-badge')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SwipeableEntryRow supports swipe-to-delete with Undo and swipe-to-repeat', (
    tester,
  ) async {
    configure(tester, const Size(390, 844));
    final app = fixture(
      synthetic(populated: true).copy(
        preferences: const Preferences(
          visualStyle: VisualStyle.original,
          reduceMotion: true,
          haptics: false,
        ),
      ),
    );
    addTearDown(app.dispose);
    final initialCount = app.ledger.active.length;
    final firstEntry = app.ledger.active.first;

    await tester.pumpWidget(
      PocketApp(controller: app, testHome: HomeShell(app: app, initialTab: 1)),
    );
    await tester.pumpAndSettle();

    // Swipe right on a repeatable expense entry -> opens repeat EntryPage without deleting.
    await tester.drag(find.byType(EntryRow).at(1), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(app.ledger.active.length, initialCount);
    expect(find.byType(EntryPage), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Close entry')));
    await tester.pumpAndSettle();
    await app.discardDraft();
    await tester.pumpAndSettle();

    // Swipe left -> deletes entry cleanly with Undo banner.
    await tester.drag(find.byType(EntryRow).first, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(app.ledger.active.length, initialCount - 1);
    expect(app.ledger.entry(firstEntry.id)?.deleted, isTrue);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.ledger.active.length, initialCount);
  });

  testWidgets(
    'History keeps search controller synced, applies date-range presets, and keeps totals compact',
    (tester) async {
      configure(tester, const Size(390, 844));
      final app = fixture(
        synthetic(populated: true).copy(
          preferences: const Preferences(
            visualStyle: VisualStyle.original,
            reduceMotion: true,
            haptics: false,
          ),
        ),
      );
      addTearDown(app.dispose);

      await tester.pumpWidget(
        PocketApp(controller: app, testHome: HomeShell(app: app, initialTab: 1)),
      );
      await tester.pumpAndSettle();

      // Totals bar is visible and first EntryRow stays comfortably above y = 500.
      expect(find.byKey(const ValueKey('history-totals-bar')), findsOneWidget);
      expect(tester.getTopLeft(find.byType(EntryRow).first).dy, lessThan(500));

      // Search text remains synced across style rebuilds.
      await tester.enterText(find.byType(CupertinoSearchTextField), 'coffee');
      await tester.pumpAndSettle();
      await app.preferences(
        app.ledger.preferences.copy(visualStyle: VisualStyle.notebook),
      );
      await tester.pumpAndSettle();
      final searchField = tester.widget<CupertinoSearchTextField>(
        find.byType(CupertinoSearchTextField),
      );
      expect(searchField.controller?.text, 'coffee');

      // Clear search and test date-range presets ('Today').
      await tester.enterText(find.byType(CupertinoSearchTextField), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('history-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Date'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SheetFrame),
          matching: find.text('Today'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Filters: Today'), findsOneWidget);
    },
  );

  testWidgets(
    'Plan copies last month budget and taps month label to jump to current month',
    (tester) async {
      configure(tester, const Size(390, 844));
      final base = synthetic(populated: false).copy(
        budgets: const {'2026-09': 1250000},
        preferences: const Preferences(
          visualStyle: VisualStyle.original,
          reduceMotion: true,
          haptics: false,
        ),
      );
      final app = fixture(base);
      addTearDown(app.dispose);

      await tester.pumpWidget(
        PocketApp(controller: app, testHome: HomeShell(app: app, initialTab: 2)),
      );
      await tester.pumpAndSettle();

      // Current month (2026-10) has 0 budget while 2026-09 has 12,500 -> Copy button appears.
      final copyBtn = find.byKey(const ValueKey('plan-copy-prev-budget'));
      expect(copyBtn, findsOneWidget);
      await tester.tap(copyBtn);
      await tester.pumpAndSettle();
      expect(app.ledger.budgets['2026-10'], 1250000);

      // Navigate back to September 2026, then tap month label to jump back to October 2026.
      await tester.tap(find.bySemanticsLabel('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('September 2026'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('plan-month-label')));
      await tester.pumpAndSettle();
      expect(find.text('October 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'Upcoming bills rows launch BillPaymentPage and WelcomePage offers quick-start links',
    (tester) async {
      configure(tester, const Size(390, 844));
      const rent = Bill(
        id: 'rent_due',
        name: 'Rent',
        centavos: 500000,
        frequency: BillFrequency.monthly,
        startDate: '2026-10-13',
        remind: false,
      );
      final app = fixture(
        synthetic(populated: false).copy(
          bills: const [rent],
          preferences: const Preferences(
            visualStyle: VisualStyle.original,
            reduceMotion: true,
            haptics: false,
          ),
        ),
      );
      addTearDown(app.dispose);

      await tester.pumpWidget(
        PocketApp(controller: app, testHome: HomeShell(app: app, initialTab: 0)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('upcoming-bills-details')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SheetFrame),
          matching: find.text('Rent'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BillPaymentPage), findsOneWidget);

      // WelcomePage quick-start links: Opening balances & Restore backup.
      final bridge = _FakeRestoreBridge();
      final unWelcomedLedger = synthetic(populated: false).copy(
        preferences: const Preferences(
          welcomed: false,
          reduceMotion: true,
          haptics: false,
        ),
      );
      final welcomeApp = AppController(
        store: MemoryLedgerStore(unWelcomedLedger),
        bridge: bridge,
        clock: () => DateTime(2026, 10, 12, 12),
      )..ledger = unWelcomedLedger;
      addTearDown(welcomeApp.dispose);

      await tester.pumpWidget(
        PocketApp(
          key: const ValueKey('welcome-app'),
          controller: welcomeApp,
          testHome: WelcomePage(app: welcomeApp),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('welcome-opening-balances')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('welcome-restore-backup')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('welcome-restore-backup')));
      await tester.pumpAndSettle();
      expect(bridge.pickBackupCalls, 1);
    },
  );
}
