import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../app_controller.dart';
import '../data/native_bridge.dart';
import '../domain/ledger.dart';
import '../domain/milestones.dart';
import 'design.dart';
import 'entry_page.dart';
import 'premium_chrome.dart';
import 'wallet_card.dart';

part 'wallet_screens.dart';
part 'allowance_page.dart';
part 'bills_balance.dart';
part 'style_page.dart';
part 'widget_settings.dart';
part 'loan_pages.dart';
part 'goals_page.dart';
part 'onboarding_page.dart';

Future<void> openEntry(
  BuildContext context,
  AppController app, {
  String? categoryId,
  Entry? editing,
}) async {
  if (app.busy || app.repeatOpening) return;
  if (editing != null &&
      app.draft?.dirty == true &&
      app.draft?.editingId != editing.id) {
    final discard = await confirm(
      context,
      title: 'An entry is unfinished',
      message: 'Discard the unfinished entry to edit this one?',
      action: 'Discard entry',
      destructive: true,
    );
    if (!discard || !context.mounted) return;
    await app.discardDraft();
    if (!context.mounted) return;
  }
  if (app.draft == null || !app.draft!.dirty) {
    app.startDraft(categoryId: categoryId, editing: editing);
  }
  if (context.mounted) {
    await pushPocket<void>(context, EntryPage(controller: app), modal: true);
    app.publish();
  }
}

Future<void> openRepeatEntry(
  BuildContext context,
  AppController app, {
  required String sourceId,
}) async {
  if (app.busy || app.repeatOpening || app.entryVisible) return;
  app.repeatOpening = true;
  app.publish();
  try {
    if (app.repeatableEntry(sourceId) == null) return;
    if (app.draft?.dirty == true) {
      final discard = await confirm(
        context,
        title: 'An entry is unfinished',
        message: 'Discard it and repeat this entry?',
        action: 'Discard entry',
        destructive: true,
      );
      if (!discard || !context.mounted) return;
      if (app.repeatableEntry(sourceId) == null) return;
      await app.discardDraft();
      if (!context.mounted) return;
    }
    if (app.busy || app.entryVisible || !context.mounted) return;
    if (!app.startRepeatDraft(sourceId)) return;
    await pushPocket<void>(context, EntryPage(controller: app), modal: true);
    app.publish();
  } finally {
    app.repeatOpening = false;
    app.publish();
  }
}

Future<String?> runBackupRestore(
  BuildContext context,
  AppController app, {
  bool markWelcomed = false,
}) async {
  try {
    final bridge = app.bridge;
    if (bridge == null) {
      throw const LedgerException(
        'Backup restore is available in the Android app.',
      );
    }
    final text = await bridge.pickBackup();
    if (text == null || !context.mounted) return null;
    final imported = Ledger.decode(text);
    final preview = previewRestore(app.ledger, imported);
    final approved = await confirm(
      context,
      title: 'Restore this backup?',
      message:
          '${preview.added} entries to add. ${preview.skipped} already present.\n${preview.ledger.wallets.map((w) => '${w.label}: ${money(preview.ledger.calculate(w).balance)}').join(' · ')}\nImported allowance schedules are paused for review.\nChanged entries are never overwritten. A local recovery copy will be kept.',
      action: 'Restore backup',
    );
    if (approved) {
      final ok = await app.restore(preview);
      if (ok && markWelcomed && !app.ledger.preferences.welcomed) {
        await app.preferences(app.ledger.preferences.copy(welcomed: true));
      }
      return app.storageError;
    }
    return null;
  } on LedgerException catch (e) {
    return e.message;
  } catch (_) {
    return 'Could not read that file. Choose a valid Ponpon JSON backup.';
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.app, this.initialTab = 0});
  final AppController app;
  final int initialTab;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  late int tab = widget.initialTab;

  late final AnimationController tabMotion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 170),
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            mounted &&
            outgoingTab != null) {
          setState(() => outgoingTab = null);
        }
      });
  int? outgoingTab;

  void selectTab(int next) {
    if (next == tab) return;
    unawaited(widget.app.selectionHapticIfEnabled());
    if (MotionScope.of(context)) {
      setState(() {
        tab = next;
        outgoingTab = null;
      });
      tabMotion.value = 1;
      return;
    }
    setState(() {
      outgoingTab = tab;
      tab = next;
    });
    tabMotion.forward(from: 0);
  }

  Widget _tabPages(BuildContext context, Palette p) {
    final pages = [
      TodayPage(
        app: widget.app,
        onHistory: () => selectTab(1),
        onNavigate: selectTab,
      ),
      HistoryPage(app: widget.app),
      PlanPage(app: widget.app),
      LoansPage(app: widget.app),
    ];
    return AnimatedBuilder(
      animation: tabMotion,
      builder: (context, _) {
        final progress = Curves.easeOutCubic.transform(tabMotion.value);
        final direction = (tab > (outgoingTab ?? tab) ? 1.0 : -1.0);
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (var index = 0; index < pages.length; index++)
              Positioned.fill(
                key: ValueKey('tab-page-$index'),
                child: Builder(
                  builder: (context) {
                    final isCurrent = index == tab;
                    final isLeaving = index == outgoingTab;
                    final isVisible = isCurrent || isLeaving;
                    final opacity = isCurrent
                        ? progress
                        : isLeaving
                        ? 1 - progress
                        : 0.0;
                    final dx = isCurrent
                        ? direction * (1 - progress) * 14
                        : isLeaving
                        ? -direction * progress * 10
                        : 0.0;
                    return Offstage(
                      offstage: !isVisible,
                      child: TickerMode(
                        enabled: isVisible,
                        child: IgnorePointer(
                          ignoring: !isCurrent,
                          child: ExcludeSemantics(
                            excluding: !isCurrent,
                            child: Opacity(
                              opacity: opacity,
                              child: Transform.translate(
                                offset: Offset(dx, 0),
                                child: pages[index],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    tabMotion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final p = Palette.of(context);
      return CupertinoPageScaffold(
        backgroundColor: p.canvas,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Stack(
              children: [
                Positioned.fill(
                  child: SafeArea(
                    bottom: false,
                    child: _tabPages(context, p),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: MediaQuery.paddingOf(context).bottom + 10,
                  child: PremiumFloatingNavBar(
                    key: const ValueKey('home-tab-bar'),
                    currentTab: tab,
                    onSelectTab: selectTab,
                    onAddEntry: () => openEntry(context, widget.app),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _HomeQuickActionPill extends StatelessWidget {
  const _HomeQuickActionPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Press(
      label: semanticsLabel ?? label,
      color: p.tint,
      radius: p.premium ? 20 : p.controlCorner(18),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: p.accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: textStyle(
              context,
              size: 13,
              weight: FontWeight.w600,
              color: p.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorialTodayHeader extends StatelessWidget {
  const _EditorialTodayHeader({required this.app, required this.now});

  final AppController app;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final earnedMilestones = PonPonMilestones.earned(app.ledger).length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shortDate(dayKey(now)).toUpperCase(),
                style: textStyle(
                  context,
                  size: 11,
                  weight: FontWeight.w600,
                  color: p.secondary,
                ).copyWith(letterSpacing: 1.0),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  greeting,
                  maxLines: 1,
                  style: textStyle(
                    context,
                    size: 27,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Press(
          key: const ValueKey('premium-milestones-button'),
          label:
              'Milestones, $earnedMilestones of ${PonPonMilestone.values.length} unlocked',
          color: p.surface,
          radius: p.controlCorner(24),
          padding: const EdgeInsets.all(11),
          onPressed: () => showMilestonesSheet(context, app),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(CupertinoIcons.rosette, color: p.ink, size: 21),
              if (earnedMilestones > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Press(
          key: const ValueKey('premium-settings-button'),
          label: 'Settings',
          color: p.surface,
          radius: p.controlCorner(24),
          padding: const EdgeInsets.all(11),
          onPressed: () => pushPocket<void>(context, SettingsPage(app: app)),
          child: Icon(CupertinoIcons.gear_alt, color: p.ink, size: 21),
        ),
      ],
    );
  }
}

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.app,
    required this.onHistory,
    required this.onNavigate,
  });
  final AppController app;
  final VoidCallback onHistory;
  final ValueChanged<int> onNavigate;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context), l = app.ledger, now = app.clock();
    final month = monthKey(now);
    final spent = l.total(EntryKind.expense, month: month);
    final budget = l.budgets[month] ?? 0;
    final recent = l.active.take(4).toList();
    final shortcuts = l.quickCategories;
    if (p.premium) {
      return _premiumToday(
        context,
        p: p,
        ledger: l,
        now: now,
        spent: spent,
        budget: budget,
        recent: recent,
        shortcuts: shortcuts,
      );
    }
    return ListView(
      key: const ValueKey('today-scroll'),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 110),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
          child: _EditorialTodayHeader(app: app, now: now),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (app.notice != null) ...[
                Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.notice!,
                        style: textStyle(context, size: 14, color: p.secondary),
                      ),
                      Press(
                        onPressed: () {
                          app.notice = null;
                          app.publish();
                        },
                        child: const Text('Got it'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              HomeBalances(app: app),
              const SizedBox(height: 10),
              UpcomingBillsCard(app: app),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HomeQuickActionPill(
                    icon: CupertinoIcons.arrow_right_arrow_left,
                    label: 'Transfer',
                    onPressed: () {
                      if (app.draft?.dirty != true) {
                        app.startDraft();
                        app.draft!.kind = EntryKind.transfer;
                        app.updateDraft();
                      }
                      openEntry(context, app);
                    },
                  ),
                  _HomeQuickActionPill(
                    icon: CupertinoIcons.calendar_today,
                    label: app.ledger.upcomingBills(now).duePaymentCount > 0
                        ? 'Bills (${app.ledger.upcomingBills(now).duePaymentCount})'
                        : 'Bills',
                    onPressed: () =>
                        pushPocket<void>(context, BillsPage(app: app)),
                  ),
                  _HomeQuickActionPill(
                    key: const ValueKey('home-quick-wallets'),
                    icon: CupertinoIcons.creditcard,
                    label: 'Wallets',
                    onPressed: () =>
                        pushPocket<void>(context, WalletsPage(app: app)),
                  ),
                ],
              ),
              if (app.draft?.dirty == true) ...[
                const SizedBox(height: 8),
                Press(
                  onPressed: () => openEntry(context, app),
                  child: Text(
                    'Resume unfinished entry',
                    style: textStyle(context, size: 13, color: p.accent),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Quick categories',
                      style: textStyle(
                        context,
                        size: 17,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Press(
                    label: 'Manage quick categories',
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    onPressed: () =>
                        pushPocket<void>(context, CategoriesPage(app: app)),
                    child: Text(
                      'Manage',
                      style: textStyle(context, size: 14, color: p.accent),
                    ),
                  ),
                ],
              ),
              if (shortcuts.isNotEmpty) ...[
                const SizedBox(height: 4),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final large =
                        MediaQuery.textScalerOf(context).scale(1) > 1.25;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in shortcuts)
                          SizedBox(
                            width:
                                (constraints.maxWidth - (large ? 8 : 24)) /
                                (large ? 2 : 4),
                            child: Press(
                              key: ValueKey('quick-category-${c.id}'),
                              label: 'Add ${c.name} entry',
                              padding: const EdgeInsets.symmetric(
                                vertical: 10,
                                horizontal: 2,
                              ),
                              onPressed: () =>
                                  openEntry(context, app, categoryId: c.id),
                              child: Column(
                                children: [
                                  IconTile(
                                    categoryIcon(c.icon),
                                    color: categoryDisplayColor(context, c),
                                    size: 44,
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textStyle(
                                      context,
                                      size: 12,
                                      weight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Choose up to four in Manage to add them here and on your home-screen widgets.',
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent entries',
                      style: textStyle(
                        context,
                        size: 20,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Press(
                    onPressed: onHistory,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 10,
                    ),
                    child: Text(
                      'See all',
                      style: textStyle(context, size: 14, color: p.accent),
                    ),
                  ),
                ],
              ),
              if (recent.isEmpty)
                const QuietMessage(
                  'A fresh start',
                  'Tap a category or add your first entry. Opening balances and a budget can wait.',
                  icon: CupertinoIcons.square_pencil,
                )
              else
                Surface(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Spent today',
                                style: textStyle(
                                  context,
                                  size: 13,
                                  color: p.secondary,
                                ),
                              ),
                            ),
                            Text(
                              money(
                                l.total(EntryKind.expense, date: dayKey(now)),
                              ),
                              style: textStyle(
                                context,
                                size: 15,
                                weight: FontWeight.w600,
                                tabular: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Rule(),
                      for (var i = 0; i < recent.length; i++) ...[
                        SwipeableEntryRow(
                          entry: recent[i],
                          ledger: l,
                          onDelete: app.busy
                              ? null
                              : () => app.delete(recent[i]),
                          onRepeat: app.repeatableEntry(recent[i].id) == null
                              ? null
                              : () => openRepeatEntry(
                                  context,
                                  app,
                                  sourceId: recent[i].id,
                                ),
                          onTap: () => pushPocket<void>(
                            context,
                            recent[i].loanId == null
                                ? EntryDetailPage(app: app, id: recent[i].id)
                                : LoanDetailPage(
                                    app: app,
                                    id: recent[i].loanId!,
                                  ),
                          ),
                        ),
                        if (i < recent.length - 1)
                          const Padding(
                            padding: EdgeInsets.only(left: 70),
                            child: Rule(),
                          ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      monthNames[now.month - 1],
                      style: textStyle(
                        context,
                        size: 20,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    money(spent),
                    style: textStyle(
                      context,
                      size: 17,
                      weight: FontWeight.w600,
                      tabular: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (budget > 0) ...[
                BudgetBar(spent: spent, budget: budget),
                const SizedBox(height: 10),
                Text(
                  spent <= budget
                      ? '${money(budget - spent)} left of ${money(budget)}'
                      : '${money(spent - budget)} over your budget',
                  style: textStyle(
                    context,
                    size: 13,
                    color: spent <= budget ? p.secondary : p.danger,
                  ),
                ),
              ] else
                Text(
                  'Set a monthly budget in Plan whenever you’re ready.',
                  style: textStyle(context, size: 13, color: p.secondary),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _premiumToday(
    BuildContext context, {
    required Palette p,
    required Ledger ledger,
    required DateTime now,
    required int spent,
    required int budget,
    required List<Entry> recent,
    required List<Category> shortcuts,
  }) {
    final today = dayKey(now);
    final balances = HomeBalances(app: app);
    final wallets = balances.displayWallets;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.25;
    final upcomingCount = ledger.upcomingBills(now).duePaymentCount;

    return ListView(
      key: const ValueKey('premium-today-scroll'),
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        MediaQuery.paddingOf(context).bottom + 110,
      ),
      children: [
        _EditorialTodayHeader(app: app, now: now),
        const SizedBox(height: 16),
        if (app.notice != null) ...[
          Surface(
            elevated: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.notice!,
                  style: textStyle(context, size: 14, color: p.secondary),
                ),
                Press(
                  onPressed: () {
                    app.notice = null;
                    app.publish();
                  },
                  child: Text(
                    'Got it',
                    style: textStyle(
                      context,
                      size: 14,
                      weight: FontWeight.w600,
                      color: p.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        // Hero Current Balance Card
        Surface(
          key: const ValueKey('premium-balance-card'),
          elevated: true,
          backgroundDetail: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'CURRENT BALANCE',
                      style: textStyle(
                        context,
                        size: 11,
                        weight: FontWeight.w600,
                        color: p.secondary,
                      ).copyWith(letterSpacing: 1.0),
                    ),
                  ),
                  Press(
                    key: const ValueKey('home-balance-privacy-toggle'),
                    label: app.hideBalances ? 'Show balances' : 'Hide balances',
                    padding: const EdgeInsets.all(8),
                    radius: 16,
                    onPressed: () {
                      unawaited(app.selectionHapticIfEnabled());
                      app.toggleHideBalances();
                    },
                    child: Icon(
                      app.hideBalances
                          ? CupertinoIcons.eye_slash
                          : CupertinoIcons.eye,
                      size: 18,
                      color: p.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Semantics(
                label: wallets.isEmpty
                    ? 'No active wallets.'
                    : app.hideBalances
                    ? 'Current balance hidden across ${wallets.length} active wallets.'
                    : 'Current balance ${money(ledger.activeWalletBalance)} across ${wallets.length} active wallets.',
                child: ExcludeSemantics(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AnimatedMoneyText(
                        ledger.activeWalletBalance,
                        textKey: const ValueKey('home-total-balance'),
                        empty: wallets.isEmpty,
                        masked: app.hideBalances,
                        style: textStyle(
                          context,
                          size: large ? 34 : 40,
                          weight: FontWeight.w700,
                          tabular: true,
                          color:
                              !app.hideBalances && ledger.activeWalletBalance < 0
                              ? p.danger
                              : p.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HomeQuickActionPill(
                    icon: CupertinoIcons.plus,
                    label: 'Add an entry',
                    onPressed: () => openEntry(context, app),
                  ),
                  _HomeQuickActionPill(
                    icon: CupertinoIcons.arrow_right_arrow_left,
                    label: 'Transfer',
                    onPressed: () {
                      if (app.draft?.dirty != true) {
                        app.startDraft();
                        app.draft!.kind = EntryKind.transfer;
                        app.updateDraft();
                      }
                      openEntry(context, app);
                    },
                  ),
                  _HomeQuickActionPill(
                    icon: CupertinoIcons.calendar_today,
                    label: upcomingCount > 0 ? 'Bills ($upcomingCount)' : 'Bills',
                    onPressed: () =>
                        pushPocket<void>(context, BillsPage(app: app)),
                  ),
                  _HomeQuickActionPill(
                    key: const ValueKey('home-view-wallets'),
                    icon: CupertinoIcons.creditcard,
                    label: 'Wallets',
                    semanticsLabel: wallets.isEmpty
                        ? 'Add or restore wallets'
                        : 'View all ${wallets.length} active wallet balances',
                    onPressed: wallets.isEmpty
                        ? () => pushPocket<void>(context, WalletsPage(app: app))
                        : () => balances.showWallets(context),
                  ),
                ],
              ),
              if (!app.hideBalances) ...[
                const SizedBox(height: 14),
                WalletShareBar(ledger: ledger),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        // Interactive Stacked Physical Wallet Deck
        WalletCardDeck(
          app: app,
          wallets: wallets,
          onAddWallet: () =>
              pushPocket<void>(context, WalletEditorPage(app: app)),
          onManageWallets: () =>
              pushPocket<void>(context, WalletsPage(app: app)),
          onEditWallet: (w) =>
              pushPocket<void>(context, WalletEditorPage(app: app, wallet: w)),
          onOpenQuickActions: (w) => showWalletQuickActionsSheet(
            context,
            app: app,
            wallet: w,
            onLogWithWallet: () {
              if (app.draft?.dirty != true) {
                app.startDraft();
                app.draft!.from = w;
                app.updateDraft();
              }
              openEntry(context, app);
            },
            onTransferFromWallet: () {
              if (app.draft?.dirty != true) {
                app.startDraft();
                app.draft!.kind = EntryKind.transfer;
                app.draft!.from = w;
                app.updateDraft();
              }
              openEntry(context, app);
            },
            onViewTransactions: () => pushPocket<void>(
              context,
              PocketPage(
                '${w.label} transactions',
                child: HistoryPage(app: app, initialWallet: w),
              ),
            ),
            onCheckBalance: () => pushPocket<void>(
              context,
              BalanceCheckPage(app: app, wallet: w),
            ),
            onCustomizeCard: () =>
                pushPocket<void>(context, WalletEditorPage(app: app, wallet: w)),
            onManageWallet: () =>
                pushPocket<void>(context, WalletsPage(app: app, wallet: w)),
          ),
        ),
        const SizedBox(height: 18),
        UpcomingBillsCard(app: app),
        const SizedBox(height: 14),
        // Smart Pulse Pill
        _PremiumSmartPulse(
          spent: spent,
          budget: budget,
          monthName: monthNames[now.month - 1],
          spentToday: ledger.total(EntryKind.expense, date: today),
          onOpenPlan: () => onNavigate(2),
        ),
        if (app.draft?.dirty == true) ...[
          const SizedBox(height: 12),
          Press(
            color: p.tint,
            radius: 18,
            onPressed: () => openEntry(context, app),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.pencil, size: 16, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  'Resume unfinished entry',
                  style: textStyle(
                    context,
                    size: 14,
                    weight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        // Quick Categories
        Row(
          children: [
            Expanded(
              child: Text(
                'Quick categories',
                style: textStyle(context, size: 18, weight: FontWeight.w700),
              ),
            ),
            Press(
              label: 'Manage quick categories',
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              onPressed: () =>
                  pushPocket<void>(context, CategoriesPage(app: app)),
              child: Text(
                'Manage',
                style: textStyle(
                  context,
                  size: 14,
                  weight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
          ],
        ),
        if (shortcuts.isNotEmpty) ...[
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in shortcuts)
                    SizedBox(
                      width:
                          (constraints.maxWidth - (large ? 8 : 24)) /
                          (large ? 2 : 4),
                      child: Press(
                        key: ValueKey('quick-category-${c.id}'),
                        label: 'Add ${c.name} entry',
                        color: p.surface,
                        radius: 18,
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 4,
                        ),
                        onPressed: () =>
                            openEntry(context, app, categoryId: c.id),
                        child: Column(
                          children: [
                            IconTile(
                              categoryIcon(c.icon),
                              color: categoryDisplayColor(context, c),
                              size: 40,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyle(
                                context,
                                size: 12,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 22),
        // Recent Activity Card
        Row(
          children: [
            Expanded(
              child: Text(
                'Recent activity',
                style: textStyle(context, size: 19, weight: FontWeight.w700),
              ),
            ),
            Press(
              onPressed: onHistory,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Text(
                'See all',
                style: textStyle(
                  context,
                  size: 14,
                  weight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (recent.isEmpty)
          Surface(
            key: const ValueKey('premium-recent-entries'),
            elevated: true,
            child: QuietMessage(
              'A fresh start',
              'Tap + below or add your first entry.',
              icon: CupertinoIcons.square_pencil,
              action: PrimaryButton(
                'Add an entry',
                icon: CupertinoIcons.plus,
                onPressed: () => openEntry(context, app),
              ),
            ),
          )
        else
          Surface(
            key: const ValueKey('premium-recent-entries'),
            elevated: true,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Spent today',
                          style: textStyle(
                            context,
                            size: 13,
                            color: p.secondary,
                          ),
                        ),
                      ),
                      Text(
                        money(ledger.total(EntryKind.expense, date: today)),
                        style: textStyle(
                          context,
                          size: 15,
                          weight: FontWeight.w700,
                          tabular: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const Rule(),
                for (var i = 0; i < recent.length; i++) ...[
                  SwipeableEntryRow(
                    entry: recent[i],
                    ledger: ledger,
                    onDelete: app.busy ? null : () => app.delete(recent[i]),
                    onRepeat: app.repeatableEntry(recent[i].id) == null
                        ? null
                        : () => openRepeatEntry(
                            context,
                            app,
                            sourceId: recent[i].id,
                          ),
                    onTap: () => pushPocket<void>(
                      context,
                      recent[i].loanId == null
                          ? EntryDetailPage(app: app, id: recent[i].id)
                          : LoanDetailPage(app: app, id: recent[i].loanId!),
                    ),
                  ),
                  if (i < recent.length - 1)
                    const Padding(
                      padding: EdgeInsets.only(left: 70),
                      child: Rule(),
                    ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _PremiumSmartPulse extends StatefulWidget {
  const _PremiumSmartPulse({
    required this.spent,
    required this.budget,
    required this.monthName,
    required this.spentToday,
    required this.onOpenPlan,
  });
  final int spent;
  final int budget;
  final String monthName;
  final int spentToday;
  final VoidCallback onOpenPlan;

  @override
  State<_PremiumSmartPulse> createState() => _PremiumSmartPulseState();
}

class _PremiumSmartPulseState extends State<_PremiumSmartPulse> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final reduced = MotionScope.of(context);
    final hasBudget = widget.budget > 0;
    final over = hasBudget && widget.spent > widget.budget;
    final headline = hasBudget
        ? over
              ? '${money(widget.spent - widget.budget)} over ${widget.monthName} budget'
              : '${money(widget.budget - widget.spent)} left in ${widget.monthName}'
        : '${widget.monthName} spending · ${money(widget.spent)}';
    return Surface(
      key: const ValueKey('premium-smart-pulse'),
      elevated: true,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Press(
            label: '$headline. ${expanded ? 'Collapse' : 'Expand'} pulse',
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
            onPressed: () => setState(() => expanded = !expanded),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: over ? p.danger.withValues(alpha: .12) : p.tint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hasBudget
                        ? CupertinoIcons.chart_pie_fill
                        : CupertinoIcons.sparkles,
                    size: 16,
                    color: over ? p.danger : p.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: textStyle(
                          context,
                          size: 14,
                          weight: FontWeight.w600,
                          color: over ? p.danger : p.ink,
                        ),
                      ),
                      Text(
                        hasBudget
                            ? '${money(widget.spent)} spent of ${money(widget.budget)}'
                            : 'Spent today ${money(widget.spentToday)} · Tap for Plan',
                        style: textStyle(context, size: 12, color: p.secondary),
                      ),
                    ],
                  ),
                ),
                Icon(
                  expanded
                      ? CupertinoIcons.chevron_up
                      : CupertinoIcons.chevron_down,
                  size: 15,
                  color: p.secondary,
                ),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: Duration(milliseconds: reduced ? 0 : 200),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            child: expanded
                ? Padding(
                    key: const ValueKey('smart-pulse-expanded'),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (hasBudget) ...[
                          BudgetBar(spent: widget.spent, budget: widget.budget),
                          const SizedBox(height: 12),
                        ],
                        SecondaryButton(
                          hasBudget
                              ? 'Open monthly plan'
                              : 'Set monthly budget',
                          icon: CupertinoIcons.chart_bar,
                          onPressed: widget.onOpenPlan,
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('smart-pulse-collapsed')),
          ),
        ],
      ),
    );
  }
}

class BudgetBar extends StatelessWidget {
  const BudgetBar({
    super.key,
    required this.spent,
    required this.budget,
    this.trackColor,
    this.fillColor,
  });
  final int spent, budget;
  final Color? trackColor, fillColor;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fraction = budget > 0 ? (spent / budget).clamp(0.0, 1.0) : 0.0;
    return Semantics(
      label: '${money(spent)} spent of ${money(budget)} budget',
      child: Container(
        key: const ValueKey('budget-progress-track'),
        width: double.infinity,
        height: 7,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: trackColor ?? p.line,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: AnimatedFractionallySizedBox(
            duration: Duration(milliseconds: MotionScope.of(context) ? 0 : 300),
            curve: Curves.easeOutCubic,
            widthFactor: fraction,
            heightFactor: 1,
            child: Container(
              key: const ValueKey('budget-progress-fill'),
              color: fillColor ?? (spent > budget ? p.danger : p.accent),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeBalances extends StatelessWidget {
  const HomeBalances({super.key, required this.app});
  final AppController app;
  List<Wallet> get displayWallets {
    final ledger = app.ledger;
    final active = ledger.availableWallets;
    return [
      ...active.where((w) => ledger.calculate(w).balance != 0),
      ...active.where((w) => ledger.calculate(w).balance == 0),
    ];
  }

  Future<void> showWallets(BuildContext context) {
    final wallets = displayWallets;
    return showPocketSheet<void>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Your wallets',
        subtitle: 'Active wallets · balances from manual records',
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < wallets.length; i++)
                    HomeWalletBalanceRow(
                      app: app,
                      wallet: wallets[i],
                      actionLabel: 'Manage ${wallets[i].label}',
                      last: i == wallets.length - 1,
                      onTap: () {
                        Navigator.pop(ctx);
                        pushPocket<void>(
                          context,
                          WalletsPage(app: app, wallet: wallets[i]),
                        );
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              'Manage wallets',
              onPressed: () {
                Navigator.pop(ctx);
                pushPocket<void>(context, WalletsPage(app: app));
              },
            ),
            const SizedBox(height: 12),
            Text(
              'These are tracked records. Check your actual wallets separately. Hidden wallets are excluded here; their history is kept.',
              style: textStyle(ctx, size: 13, color: Palette.of(ctx).secondary),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = app.ledger, p = Palette.of(context), wallets = displayWallets;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.25;
    final visible = wallets
        .take(wallets.length <= 3 ? 3 : (large ? 1 : 2))
        .toList();
    final remaining = wallets.length - visible.length;
    final showDetail =
        p.style == VisualStyle.notebook ||
        p.style == VisualStyle.powderBlue ||
        p.style == VisualStyle.moss ||
        p.style == VisualStyle.clay;
    return Surface(
      key: const ValueKey('home-balances'),
      padding: EdgeInsets.zero,
      backgroundDetail: showDetail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Total tracked balance',
                    style: textStyle(
                      context,
                      size: 16,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                Press(
                  key: const ValueKey('home-balance-privacy-toggle'),
                  label: app.hideBalances ? 'Show balances' : 'Hide balances',
                  padding: const EdgeInsets.all(8),
                  radius: 16,
                  onPressed: () {
                    unawaited(app.selectionHapticIfEnabled());
                    app.toggleHideBalances();
                  },
                  child: Icon(
                    app.hideBalances
                        ? CupertinoIcons.eye_slash
                        : CupertinoIcons.eye,
                    size: 18,
                    color: p.secondary,
                  ),
                ),
                Press(
                  key: const ValueKey('home-view-wallets'),
                  label: wallets.isEmpty
                      ? 'Add or restore wallets'
                      : 'View all ${wallets.length} active wallet balances. $remaining more wallets beyond this preview.',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  onPressed: wallets.isEmpty
                      ? () => pushPocket<void>(context, WalletsPage(app: app))
                      : () => showWallets(context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            wallets.isEmpty ? 'Wallets' : 'View all',
                            style: textStyle(
                              context,
                              size: 14,
                              color: p.accent,
                            ),
                          ),
                          if (remaining > 0)
                            Text(
                              '+$remaining more',
                              style: textStyle(
                                context,
                                size: 11,
                                color: p.secondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 5),
                      Icon(
                        CupertinoIcons.chevron_right,
                        color: p.accent,
                        size: 12,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
            child: Semantics(
              label: wallets.isEmpty
                  ? 'No active wallets. Add or restore a wallet to see a tracked balance.'
                  : app.hideBalances
                  ? 'Total tracked balance hidden across ${wallets.length} active wallets.'
                  : 'Total tracked balance ${money(l.activeWalletBalance)} across ${wallets.length} active wallets. Calculated from manual records.',
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedMoneyText(
                          l.activeWalletBalance,
                          textKey: const ValueKey('home-total-balance'),
                          empty: wallets.isEmpty,
                          masked: app.hideBalances,
                          style: textStyle(
                            context,
                            size: large ? 36 : 44,
                            weight: FontWeight.w600,
                            tabular: true,
                            color: !app.hideBalances && l.activeWalletBalance < 0
                                ? p.danger
                                : p.ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      wallets.isEmpty
                          ? 'No active wallets'
                          : 'Active wallets · manual records',
                      style: textStyle(context, size: 12, color: p.secondary),
                    ),
                    if (!app.hideBalances) ...[
                      const SizedBox(height: 10),
                      WalletShareBar(ledger: l),
                    ],
                  ],
                ),
              ),
            ),
          ),
          for (var i = 0; i < visible.length; i++) ...[
            if (i == 0) const Rule(),
            HomeWalletBalanceRow(
              app: app,
              wallet: visible[i],
              last: i == visible.length - 1,
              actionLabel: 'Manage ${visible[i].label}',
              onTap: () => pushPocket<void>(
                context,
                WalletsPage(app: app, wallet: visible[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class HomeWalletBalanceRow extends StatelessWidget {
  const HomeWalletBalanceRow({
    super.key,
    required this.app,
    required this.wallet,
    required this.onTap,
    this.actionLabel = 'View wallet balances',
    this.last = false,
  });
  final AppController app;
  final Wallet wallet;
  final VoidCallback onTap;
  final String actionLabel;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final balance = app.ledger.calculate(wallet).balance;
    final p = Palette.of(context);
    final hidden = app.hideBalances;
    return Column(
      children: [
        Press(
          key: ValueKey('home-wallet-${wallet.id}'),
          label:
              '${wallet.label} ${hidden ? 'balance hidden' : 'tracked balance ${money(balance)}'}. $actionLabel.',
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          onPressed: onTap,
          radius: 0,
          child: Row(
            children: [
              IconTile(
                walletIcon(wallet.icon),
                color: walletColor(context, wallet),
                size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final stacked =
                        MediaQuery.textScalerOf(context).scale(1) > 1.25 ||
                        wallet.label.length > 18 ||
                        bounds.maxWidth < 230;
                    final name = Text(
                      wallet.label,
                      style: textStyle(
                        context,
                        size: 14,
                        weight: FontWeight.w500,
                      ),
                    );
                    final value = Text(
                      hidden ? '₱••••••' : money(balance),
                      key: ValueKey('home-wallet-value-${wallet.id}'),
                      style: textStyle(
                        context,
                        size: 17,
                        weight: FontWeight.w600,
                        tabular: true,
                        color: !hidden && balance < 0 ? p.danger : p.ink,
                      ),
                    );
                    return stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [name, const SizedBox(height: 5), value],
                          )
                        : Row(
                            children: [
                              Expanded(child: name),
                              const SizedBox(width: 10),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: value,
                                ),
                              ),
                            ],
                          );
                  },
                ),
              ),
            ],
          ),
        ),
        if (!last)
          const Padding(padding: EdgeInsets.only(left: 62), child: Rule()),
      ],
    );
  }
}

class _HistoryDateRange {
  const _HistoryDateRange({
    required this.start,
    required this.end,
    this.presetLabel,
  });

  final String start;
  final String end;
  final String? presetLabel;

  bool contains(String date) =>
      date.compareTo(start) >= 0 && date.compareTo(end) <= 0;

  String get label {
    if (presetLabel != null) return presetLabel!;
    if (start == end) return shortDate(start);
    return '${shortDate(start)} – ${shortDate(end)}';
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.app, this.initialWallet});
  final AppController app;
  final Wallet? initialWallet;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const pageSize = 20;
  final ScrollController historyScroll = ScrollController();
  final TextEditingController searchController = TextEditingController();
  EntryKind? kind;
  late Wallet? wallet = widget.initialWallet;
  _HistoryDateRange? dateFilter;
  String? categoryFilter;
  String query = '';
  int page = 0;

  @override
  void dispose() {
    historyScroll.dispose();
    searchController.dispose();
    super.dispose();
  }

  void changeFilter(VoidCallback update) {
    setState(() {
      update();
      page = 0;
    });
    if (historyScroll.hasClients) historyScroll.jumpTo(0);
  }

  void changePage(int next) {
    setState(() => page = next);
    if (historyScroll.hasClients) historyScroll.jumpTo(0);
  }

  Future<void> _chooseCustomHistoryRange(DateTime now) async {
    var start = dateFilter == null ? now : localDay(dateFilter!.start);
    var end = dateFilter == null ? now : localDay(dateFilter!.end);
    if (start.isAfter(now)) start = now;
    if (end.isAfter(now)) end = now;
    var editingEnd = false;
    final range = await showPocketSheet<_HistoryDateRange>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final pal = Palette.of(ctx);
          final active = editingEnd ? end : start;
          return SheetFrame(
            title: 'Custom date range',
            height: 430,
            action: Press(
              label: 'Apply custom range',
              onPressed: () {
                final orderedStart = start.isAfter(end) ? end : start;
                final orderedEnd = start.isAfter(end) ? start : end;
                Navigator.pop(
                  ctx,
                  _HistoryDateRange(
                    start: dayKey(orderedStart),
                    end: dayKey(orderedEnd),
                  ),
                );
              },
              child: Text(
                'Apply',
                style: textStyle(ctx, color: pal.accent, weight: FontWeight.w600),
              ),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Press(
                          key: const ValueKey('history-range-start'),
                          onPressed: () => setSheet(() => editingEnd = false),
                          color: !editingEnd ? pal.tint : pal.surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'From',
                                style: textStyle(
                                  ctx,
                                  size: 11,
                                  color: !editingEnd
                                      ? pal.accent
                                      : pal.secondary,
                                ),
                              ),
                              Text(
                                shortDate(dayKey(start)),
                                style: textStyle(
                                  ctx,
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: !editingEnd ? pal.accent : pal.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Press(
                          key: const ValueKey('history-range-end'),
                          onPressed: () => setSheet(() => editingEnd = true),
                          color: editingEnd ? pal.tint : pal.surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'To',
                                style: textStyle(
                                  ctx,
                                  size: 11,
                                  color: editingEnd
                                      ? pal.accent
                                      : pal.secondary,
                                ),
                              ),
                              Text(
                                shortDate(dayKey(end)),
                                style: textStyle(
                                  ctx,
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: editingEnd ? pal.accent : pal.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    key: ValueKey('custom-range-${editingEnd ? 'end' : 'start'}'),
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: active.isAfter(now) ? now : active,
                    minimumDate: DateTime(1900),
                    maximumDate: DateTime(now.year, now.month, now.day, 23, 59),
                    onDateTimeChanged: (value) => setSheet(() {
                      if (editingEnd) {
                        end = value;
                      } else {
                        start = value;
                      }
                    }),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (range != null && mounted) {
      unawaited(widget.app.selectionHapticIfEnabled());
      changeFilter(() => dateFilter = range);
    }
  }

  Future<void> chooseHistoryDate() async {
    final now = widget.app.clock();
    final todayDay = DateTime(now.year, now.month, now.day);
    var selected = dateFilter == null ? now : localDay(dateFilter!.end);
    final presets = <(String, _HistoryDateRange)>[
      (
        'Today',
        _HistoryDateRange(
          start: dayKey(todayDay),
          end: dayKey(todayDay),
          presetLabel: 'Today',
        ),
      ),
      (
        'This Week',
        _HistoryDateRange(
          start: dayKey(
            todayDay.subtract(Duration(days: todayDay.weekday - 1)),
          ),
          end: dayKey(todayDay),
          presetLabel: 'This Week',
        ),
      ),
      (
        'This Month',
        _HistoryDateRange(
          start: dayKey(DateTime(todayDay.year, todayDay.month, 1)),
          end: dayKey(todayDay),
          presetLabel: 'This Month',
        ),
      ),
      (
        'Last 30 Days',
        _HistoryDateRange(
          start: dayKey(todayDay.subtract(const Duration(days: 29))),
          end: dayKey(todayDay),
          presetLabel: 'Last 30 Days',
        ),
      ),
    ];

    final choice = await showPocketSheet<Object>(
      context: context,
      builder: (ctx) {
        final pal = Palette.of(ctx);
        return SheetFrame(
          title: 'Filter by date',
          height: 430,
          action: Press(
            label: 'Apply selected date',
            onPressed: () {
              final day = dayKey(selected);
              Navigator.pop(ctx, _HistoryDateRange(start: day, end: day));
            },
            child: Text('Done', style: textStyle(ctx, color: pal.accent)),
          ),
          child: Column(
            children: [
              GroupRow('All dates', onTap: () => Navigator.pop(ctx, 'all')),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Row(
                  children: [
                    for (final (label, range) in presets)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Press(
                          onPressed: () => Navigator.pop(ctx, range),
                          color: dateFilter?.presetLabel == label
                              ? pal.tint
                              : pal.surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            label,
                            style: textStyle(
                              ctx,
                              size: 13,
                              weight: FontWeight.w600,
                              color: dateFilter?.presetLabel == label
                                  ? pal.accent
                                  : pal.ink,
                            ),
                          ),
                        ),
                      ),
                    Press(
                      onPressed: () => Navigator.pop(ctx, 'custom'),
                      color: pal.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        'Custom range…',
                        style: textStyle(
                          ctx,
                          size: 13,
                          weight: FontWeight.w600,
                          color: pal.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: selected.isAfter(now) ? now : selected,
                  minimumDate: DateTime(1900),
                  maximumDate: DateTime(now.year, now.month, now.day, 23, 59),
                  onDateTimeChanged: (value) => selected = value,
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    if (choice == 'all') {
      unawaited(widget.app.selectionHapticIfEnabled());
      changeFilter(() => dateFilter = null);
    } else if (choice == 'custom') {
      await _chooseCustomHistoryRange(now);
    } else if (choice is _HistoryDateRange) {
      unawaited(widget.app.selectionHapticIfEnabled());
      changeFilter(() => dateFilter = choice);
    }
  }

  Future<void> chooseHistoryCategory() async {
    final ledger = widget.app.ledger;
    final ids =
        ledger.active
            .map((entry) => entry.categoryId)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort(
            (a, b) => (ledger.category(a)?.name ?? a).compareTo(
              ledger.category(b)?.name ?? b,
            ),
          );
    final choice = await showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Filter by category',
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            GroupRow(
              'All categories',
              selected: categoryFilter == null,
              onTap: () => Navigator.pop(ctx, ''),
            ),
            for (final id in ids)
              GroupRow(
                ledger.category(id)?.name ?? id,
                selected: categoryFilter == id,
                onTap: () => Navigator.pop(ctx, id),
              ),
          ],
        ),
      ),
    );
    if (choice != null && mounted) {
      changeFilter(() => categoryFilter = choice.isEmpty ? null : choice);
    }
  }

  Future<void> chooseHistoryFilters(List<Entry> matchingEntries) async {
    final ledger = widget.app.ledger;
    final action = await showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Filters',
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            GroupRow(
              'Date',
              subtitle: dateFilter == null
                  ? 'Any date'
                  : dateFilter!.label,
              onTap: () => Navigator.pop(ctx, 'date'),
            ),
            GroupRow(
              'Category',
              subtitle: categoryFilter == null
                  ? 'All categories'
                  : ledger.category(categoryFilter!)?.name ?? categoryFilter!,
              onTap: () => Navigator.pop(ctx, 'category'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
              child: Text(
                'Wallet',
                style: textStyle(
                  ctx,
                  size: 13,
                  color: Palette.of(ctx).secondary,
                ),
              ),
            ),
            GroupRow(
              'All wallets',
              selected: wallet == null,
              onTap: () => Navigator.pop(ctx, 'wallet:'),
            ),
            for (final choice in ledger.wallets)
              GroupRow(
                choice.label,
                selected: wallet == choice,
                onTap: () => Navigator.pop(ctx, 'wallet:${choice.id}'),
              ),
            if (wallet != null || dateFilter != null || categoryFilter != null)
              GroupRow(
                'Clear filters',
                onTap: () => Navigator.pop(ctx, 'clear'),
              ),
            GroupRow(
              'Export matching CSV',
              subtitle:
                  '${matchingEntries.length} ${matchingEntries.length == 1 ? 'entry' : 'entries'}',
              icon: CupertinoIcons.doc_text,
              last: true,
              onTap: () => Navigator.pop(ctx, 'export_csv'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'date') {
      await chooseHistoryDate();
    } else if (action == 'category') {
      await chooseHistoryCategory();
    } else if (action == 'clear') {
      changeFilter(() {
        wallet = null;
        dateFilter = null;
        categoryFilter = null;
      });
    } else if (action == 'export_csv') {
      final bridge = widget.app.bridge;
      if (bridge == null) {
        widget.app.notifyFeedback(
          'CSV export is available in the Android app.',
          tone: FeedbackTone.warning,
        );
        return;
      }
      try {
        final exported = await bridge.export(
          widget.app.ledger.encodeCsv(entries: matchingEntries),
          'Ponpon-filtered-${dayKey(widget.app.clock())}.csv',
          mimeType: 'text/csv',
        );
        if (exported) {
          widget.app.notifyFeedback('CSV exported');
        }
      } catch (_) {
        widget.app.notifyFeedback(
          'Could not export CSV. Try another location.',
          tone: FeedbackTone.warning,
        );
      }
    } else if (action.startsWith('wallet:')) {
      final id = action.substring('wallet:'.length);
      changeFilter(
        () => wallet = id.isEmpty
            ? null
            : ledger.wallets.where((choice) => choice.id == id).firstOrNull,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final l = widget.app.ledger;
    final entries = l.active
        .where(
          (e) =>
              (kind == null || (e.adjustment == null && kind == e.kind)) &&
              (wallet == null || wallet == e.wallet || wallet == e.toWallet) &&
              (dateFilter == null || dateFilter!.contains(e.date)) &&
              (categoryFilter == null || categoryFilter == e.categoryId) &&
              ('${e.loanId == null ? '' : l.loan(e.loanId!)?.borrower ?? ''} ${e.adjustment != null ? 'Balance adjustment' : l.category(e.categoryId)?.name ?? 'Transfer'} ${e.note} ${money(e.centavos)} ${moneyInput(e.centavos)} ${l.wallet(e.wallet)!.label} ${l.wallet(e.toWallet)?.label ?? ''}'
                  .toLowerCase()
                  .contains(query.toLowerCase())),
        )
        .toList();
    var filteredSpent = 0;
    var filteredIncome = 0;
    for (final e in entries) {
      if (e.adjustment != null) continue;
      if (e.kind == EntryKind.expense) filteredSpent += e.centavos;
      if (e.kind == EntryKind.income) filteredIncome += e.centavos;
    }
    final filteredNet = filteredIncome - filteredSpent;
    final lastPage = entries.isEmpty ? 0 : (entries.length - 1) ~/ pageSize;
    if (page > lastPage) page = lastPage;
    final shownPage = page;
    final start = shownPage * pageSize;
    final pageEntries = entries.skip(start).take(pageSize).toList();
    final appliedFilters = [
      if (wallet != null) wallet!.label,
      if (dateFilter != null) dateFilter!.label,
      if (categoryFilter != null)
        l.category(categoryFilter!)?.name ?? categoryFilter!,
    ];
    final bottomInset = widget.initialWallet == null
        ? MediaQuery.paddingOf(context).bottom + 110
        : 24.0;
    return Column(
      children: [
        if (widget.initialWallet == null)
          Padding(
            padding: EdgeInsets.fromLTRB(p.premium ? 20 : 24, 6, p.premium ? 20 : 24, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'History',
                        style: textStyle(
                          context,
                          size: p.premium ? 30 : 26,
                          weight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        kind == null &&
                                wallet == null &&
                                dateFilter == null &&
                                categoryFilter == null &&
                                query.isEmpty
                            ? '${l.active.length} entries · recent first'
                            : '${entries.length} of ${l.active.length} entries match',
                        style: textStyle(
                          context,
                          size: 12,
                          color: p.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Press(
                  label: 'Add entry from History',
                  color: p.premium ? p.surface : null,
                  radius: p.premium ? 24 : null,
                  onPressed: () => openEntry(context, widget.app),
                  padding: const EdgeInsets.all(10),
                  child: Icon(CupertinoIcons.plus, color: p.accent, size: 22),
                ),
              ],
            ),
          )
        else
          const SizedBox(height: 8),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: p.premium ? 20 : 24),
          child: CupertinoSearchTextField(
            controller: searchController,
            placeholder: 'Search entries',
            placeholderStyle: textStyle(context, size: 15, color: p.secondary),
            style: textStyle(context, size: 15),
            decoration: BoxDecoration(
              color: p.surface,
              border: p.border,
              borderRadius: BorderRadius.circular(
                p.premium ? 16 : p.controlCorner(9),
              ),
            ),
            itemColor: p.secondary,
            onChanged: (value) => changeFilter(() => query = value),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: p.premium ? 16 : 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final choice in [null, ...EntryKind.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Press(
                      onPressed: () {
                        unawaited(widget.app.selectionHapticIfEnabled());
                        changeFilter(() => kind = choice);
                      },
                      color: kind == choice
                          ? p.tint
                          : (p.premium ? p.surface : null),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      radius: p.premium ? 18 : p.controlCorner(12),
                      child: Text(
                        choice == null
                            ? 'All'
                            : switch (choice) {
                                EntryKind.expense => 'Expenses',
                                EntryKind.income => 'Income',
                                EntryKind.transfer => 'Transfers',
                              },
                        style: textStyle(
                          context,
                          size: 13,
                          weight: FontWeight.w600,
                          color: kind == choice ? p.accent : p.secondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            p.premium ? 20 : 24,
            0,
            p.premium ? 20 : 24,
            entries.isEmpty ? 4 : 2,
          ),
          child: Press(
            key: const ValueKey('history-filters'),
            label: appliedFilters.isEmpty
                ? 'Filters'
                : 'Filters: ${appliedFilters.join(', ')}',
            onPressed: () => chooseHistoryFilters(entries),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.slider_horizontal_3,
                  color: p.accent,
                  size: 17,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    appliedFilters.isEmpty
                        ? 'Filters'
                        : appliedFilters.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle(
                      context,
                      size: 12,
                      color: appliedFilters.isEmpty ? p.secondary : p.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (entries.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(
              p.premium ? 20 : 24,
              0,
              p.premium ? 20 : 24,
              4,
            ),
            child: Container(
              key: const ValueKey('history-totals-bar'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: p.surface,
                border: p.border,
                borderRadius: BorderRadius.circular(
                  p.premium ? 12 : p.controlCorner(8),
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Spent ${money(filteredSpent)}  ·  Received ${money(filteredIncome)}  ·  Net ${filteredNet < 0 ? '−${money(-filteredNet)}' : (filteredNet > 0 ? '+${money(filteredNet)}' : money(0))}',
                  maxLines: 1,
                  style: textStyle(
                    context,
                    size: 12,
                    weight: FontWeight.w600,
                    color: p.secondary,
                    tabular: true,
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: entries.isEmpty
              ? SingleChildScrollView(
                  padding: EdgeInsets.only(bottom: bottomInset),
                  child: QuietMessage(
                    l.entries.isEmpty
                        ? 'Nothing recorded yet'
                        : 'No matching entries',
                    l.entries.isEmpty
                        ? 'Your first entry will appear here.'
                        : 'Try another filter or search.',
                    action: l.entries.isEmpty
                        ? PrimaryButton(
                            'Add an entry',
                            onPressed: () => openEntry(context, widget.app),
                          )
                        : null,
                  ),
                )
              : ListView.builder(
                  controller: historyScroll,
                  padding: EdgeInsets.fromLTRB(
                    p.premium ? 20 : 24,
                    0,
                    p.premium ? 20 : 24,
                    bottomInset,
                  ),
                  itemCount: pageEntries.length,
                  itemBuilder: (context, i) {
                    final e = pageEntries[i];
                    final heading = i == 0 || pageEntries[i - 1].date != e.date;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (heading)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                            child: Text(
                              e.date == dayKey(widget.app.clock())
                                  ? 'Today'
                                  : shortDate(e.date),
                              style: textStyle(
                                context,
                                size: 13,
                                color: p.secondary,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        Surface(
                          padding: EdgeInsets.zero,
                          roundTop: heading,
                          roundBottom:
                              i == pageEntries.length - 1 ||
                              pageEntries[i + 1].date != e.date,
                          child: Column(
                            children: [
                              SwipeableEntryRow(
                                entry: e,
                                ledger: l,
                                onDelete: widget.app.busy
                                    ? null
                                    : () => widget.app.delete(e),
                                onRepeat:
                                    widget.app.repeatableEntry(e.id) == null
                                    ? null
                                    : () => openRepeatEntry(
                                        context,
                                        widget.app,
                                        sourceId: e.id,
                                      ),
                                onTap: () => pushPocket<void>(
                                  context,
                                  e.loanId == null
                                      ? EntryDetailPage(
                                          app: widget.app,
                                          id: e.id,
                                        )
                                      : LoanDetailPage(
                                          app: widget.app,
                                          id: e.loanId!,
                                        ),
                                ),
                              ),
                              if (i < pageEntries.length - 1 &&
                                  pageEntries[i + 1].date == e.date)
                                const Padding(
                                  padding: EdgeInsets.only(left: 70),
                                  child: Rule(),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
        if (entries.length > pageSize)
          Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              0,
              12,
              widget.initialWallet == null
                  ? MediaQuery.paddingOf(context).bottom + 94
                  : 6,
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Press(
                  key: const ValueKey('history-previous-page'),
                  label: 'Previous history page',
                  onPressed: shownPage == 0
                      ? null
                      : () => changePage(shownPage - 1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  child: const Text('Previous'),
                ),
                Text(
                  '${start + 1}–${start + pageEntries.length} of ${entries.length}',
                  key: const ValueKey('history-page-range'),
                  style: textStyle(context, size: 12, color: p.secondary),
                ),
                Press(
                  key: const ValueKey('history-next-page'),
                  label: 'Next history page',
                  onPressed: shownPage == lastPage
                      ? null
                      : () => changePage(shownPage + 1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  child: const Text('Next'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.app});
  final AppController app;
  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  late DateTime month = DateTime(
    widget.app.clock().year,
    widget.app.clock().month,
  );
  String? error;
  bool breakdownExpanded = false;
  Future<void> edit() async {
    final existing = widget.app.ledger.budgets[monthKey(month)] ?? 0;
    final value = await textPrompt(
      context,
      title: 'Monthly budget',
      value: existing == 0 ? '' : moneyInput(existing),
      hint: 'Amount in PHP',
      amount: true,
      maxLength: 12,
      message:
          'A spending limit for ${monthNames[month.month - 1]}. Enter 0 to remove it.',
    );
    if (value == null || !mounted) return;
    try {
      final cents = parseMoney(value, allowZero: true);
      await widget.app.setBudget(monthKey(month), cents);
      if (mounted) setState(() => error = widget.app.storageError);
    } on LedgerException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final l = widget.app.ledger;
    final now = widget.app.clock();
    final isCurrentMonth = month.year == now.year && month.month == now.month;
    final key = monthKey(month);
    final spent = l.total(EntryKind.expense, month: key);
    final budget = l.budgets[key] ?? 0;
    final prevMonth = DateTime(month.year, month.month - 1);
    final prevBudget = (month.year > 1900 || month.month > 1)
        ? (l.budgets[monthKey(prevMonth)] ?? 0)
        : 0;
    final categories = otherExpenseLast(
      l.categories
          .map(
            (c) =>
                (c, l.total(EntryKind.expense, month: key, categoryId: c.id)),
          )
          .where((item) => item.$2 > 0)
          .toList()
        ..sort((a, b) => b.$2.compareTo(a.$2)),
      (item) => item.$1,
    );
    final showDetail =
        p.premium ||
        p.style == VisualStyle.notebook ||
        p.style == VisualStyle.powderBlue ||
        p.style == VisualStyle.moss ||
        p.style == VisualStyle.clay;
    final hasFixedBills = l.bills.any(
      (bill) => !bill.deleted && bill.paymentCount != null,
    );
    return ListView(
      key: const ValueKey('plan-scroll'),
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 110,
      ),
      children: [
        const PageHeading(
          'Plan',
          subtitle: 'A simple limit. A clearer month.',
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: p.premium ? 20 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: p.premium
                    ? BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: p.border,
                        boxShadow: p.cardShadows,
                      )
                    : null,
                padding: p.premium
                    ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2)
                    : EdgeInsets.zero,
                child: Row(
                  children: [
                    Press(
                      label: 'Previous month',
                      onPressed: month.year > 1900 || month.month > 1
                          ? () => setState(
                              () => month = DateTime(
                                month.year,
                                month.month - 1,
                              ),
                            )
                          : null,
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        CupertinoIcons.chevron_left,
                        size: 18,
                        color: p.accent,
                      ),
                    ),
                    Expanded(
                      child: Press(
                        key: const ValueKey('plan-month-label'),
                        label: isCurrentMonth
                            ? '${monthNames[month.month - 1]} ${month.year}'
                            : 'Jump to current month',
                        onPressed: isCurrentMonth
                            ? null
                            : () {
                                unawaited(
                                  widget.app.selectionHapticIfEnabled(),
                                );
                                setState(
                                  () => month = DateTime(now.year, now.month),
                                );
                              },
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${monthNames[month.month - 1]} ${month.year}',
                              textAlign: TextAlign.center,
                              style: textStyle(
                                context,
                                size: 17,
                                weight: FontWeight.w600,
                              ),
                            ),
                            if (!isCurrentMonth)
                              Text(
                                'Tap for ${monthNames[now.month - 1]}',
                                textAlign: TextAlign.center,
                                style: textStyle(
                                  context,
                                  size: 11,
                                  color: p.accent,
                                  weight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Press(
                      label: 'Next month',
                      onPressed: month.year < 2200 || month.month < 12
                          ? () => setState(
                              () => month = DateTime(
                                month.year,
                                month.month + 1,
                              ),
                            )
                          : null,
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        CupertinoIcons.chevron_right,
                        size: 18,
                        color: p.accent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Surface(
                key: const ValueKey('plan-spending-card'),
                elevated: p.premium,
                backgroundDetail: showDetail,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monthly spending',
                      style: textStyle(context, size: 16, color: p.secondary),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      money(spent),
                      style: textStyle(
                        context,
                        size: 32,
                        weight: FontWeight.w600,
                        tabular: true,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (budget > 0) ...[
                      BudgetBar(spent: spent, budget: budget),
                      const SizedBox(height: 12),
                      Text(
                        spent <= budget
                            ? '${money(budget - spent)} left of ${money(budget)}'
                            : '${money(spent - budget)} over ${money(budget)}',
                        style: textStyle(
                          context,
                          size: 14,
                          color: spent <= budget ? p.secondary : p.danger,
                        ),
                      ),
                      if (isCurrentMonth) ...[
                        const SizedBox(height: 10),
                        Builder(
                          builder: (context) {
                            final daysInMonth = DateTime(
                              month.year,
                              month.month + 1,
                              0,
                            ).day;
                            final daysLeft = math.max(
                              1,
                              daysInMonth - now.day + 1,
                            );
                            final remaining = budget - spent;
                            final dailySafe = remaining <= 0
                                ? 0
                                : remaining ~/ daysLeft;
                            return Container(
                              key: const ValueKey('plan-daily-pace'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: remaining < 0
                                    ? p.danger.withValues(alpha: .10)
                                    : p.tint,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    remaining < 0
                                        ? CupertinoIcons.exclamationmark_circle
                                        : CupertinoIcons.speedometer,
                                    size: 15,
                                    color: remaining < 0 ? p.danger : p.accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      remaining < 0
                                          ? 'Safe to spend today: ₱0.00 · over budget'
                                          : 'Safe to spend today: ${money(dailySafe)}/day · $daysLeft ${daysLeft == 1 ? 'day' : 'days'} left',
                                      style: textStyle(
                                        context,
                                        size: 12,
                                        weight: FontWeight.w600,
                                        color: remaining < 0
                                            ? p.danger
                                            : p.accent,
                                        tabular: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                    SecondaryButton(
                      budget > 0 ? 'Edit budget' : 'Set a monthly budget',
                      icon: CupertinoIcons.slider_horizontal_3,
                      onPressed: widget.app.busy ? null : edit,
                    ),
                    if (budget == 0 && prevBudget > 0) ...[
                      const SizedBox(height: 10),
                      SecondaryButton(
                        key: const ValueKey('plan-copy-prev-budget'),
                        'Copy ${monthNames[prevMonth.month - 1]} budget (${money(prevBudget)})',
                        icon: CupertinoIcons.doc_on_doc,
                        onPressed: widget.app.busy
                            ? null
                            : () async {
                                unawaited(
                                  widget.app.confirmHapticIfEnabled(),
                                );
                                await widget.app.setBudget(key, prevBudget);
                                if (mounted) {
                                  setState(
                                    () => error = widget.app.storageError,
                                  );
                                }
                              },
                      ),
                    ],
                  ],
                ),
              ),
              if (p.premium && hasFixedBills) ...[
                const SizedBox(height: 14),
                PremiumBillsProgress(ledger: l),
              ],
              const SizedBox(height: 14),
              _PlanCashflowCard(ledger: l, monthKeyValue: key, spent: spent),
              const SizedBox(height: 14),
              _SpendingTrendCard(
                ledger: l,
                selectedMonth: month,
                budget: budget,
                onSelectMonth: (target) {
                  unawaited(widget.app.selectionHapticIfEnabled());
                  setState(() => month = target);
                },
              ),
              const SizedBox(height: 14),
              PlanGoalsCard(
                ledger: l,
                onOpenGoals: () =>
                    pushPocket<void>(context, GoalsPage(app: widget.app)),
              ),
              ErrorLine(error),
              const SizedBox(height: 24),
              Text(
                'Where it went',
                style: textStyle(context, size: 19, weight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: Duration(
                  milliseconds: MotionScope.of(context) ? 0 : 180,
                ),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: categories.isEmpty
                    ? QuietMessage(
                        key: ValueKey('plan-empty-$key'),
                        'Room to begin',
                        'Recorded expenses will appear here by category.',
                        icon: CupertinoIcons.chart_bar,
                      )
                    : KeyedSubtree(
                        key: ValueKey('plan-category-month-$key'),
                        child: Surface(
                          key: const ValueKey('plan-category-card'),
                          elevated: p.premium,
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < categories.length; i++)
                                GroupRow(
                                  categories[i].$1.name,
                                  subtitle: spent > 0
                                      ? '${((categories[i].$2 * 100) / spent).round()}% of spending'
                                      : null,
                                  icon: categoryIcon(categories[i].$1.icon),
                                  iconColor: categoryColor(
                                    context,
                                    categories[i].$1.icon,
                                    colorOverride: categories[i].$1.color,
                                  ),
                                  barFraction: spent > 0
                                      ? categories[i].$2 / spent
                                      : 0,
                                  barColor: categoryColor(
                                    context,
                                    categories[i].$1.icon,
                                    colorOverride: categories[i].$1.color,
                                  ),
                                  trailing: Text(
                                    money(categories[i].$2),
                                    style: textStyle(
                                      context,
                                      size: 15,
                                      weight: FontWeight.w600,
                                      tabular: true,
                                    ),
                                  ),
                                  last: i == categories.length - 1,
                                ),
                            ],
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 24),
              Text(
                'Only expenses count toward this budget. Income and transfers are kept separate.',
                style: textStyle(context, size: 13, color: p.secondary),
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanCashflowCard extends StatelessWidget {
  const _PlanCashflowCard({
    required this.ledger,
    required this.monthKeyValue,
    required this.spent,
  });

  final Ledger ledger;
  final String monthKeyValue;
  final int spent;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final income = ledger.total(EntryKind.income, month: monthKeyValue);
    final net = income - spent;
    Widget metric(String label, int centavos, Color valueColor, {bool signed = false}) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: textStyle(
                  context,
                  size: 10,
                  weight: FontWeight.w700,
                  color: p.secondary,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  signed
                      ? (centavos > 0
                            ? '+${money(centavos)}'
                            : centavos < 0
                            ? '−${money(-centavos)}'
                            : money(0))
                      : money(centavos),
                  style: textStyle(
                    context,
                    size: 15,
                    weight: FontWeight.w700,
                    color: valueColor,
                    tabular: true,
                  ),
                ),
              ),
            ],
          ),
        );
    return Surface(
      key: const ValueKey('plan-cashflow-card'),
      elevated: p.premium,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly cashflow',
            style: textStyle(context, size: 15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              metric('INCOME', income, p.green),
              const SizedBox(width: 8),
              metric('EXPENSES', spent, p.ink),
              const SizedBox(width: 8),
              metric('NET', net, net < 0 ? p.danger : p.accent, signed: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpendingTrendCard extends StatelessWidget {
  const _SpendingTrendCard({
    required this.ledger,
    required this.selectedMonth,
    required this.budget,
    required this.onSelectMonth,
  });

  final Ledger ledger;
  final DateTime selectedMonth;
  final int budget;
  final ValueChanged<DateTime> onSelectMonth;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final reduced = MotionScope.of(context);
    final months = [
      for (var i = 5; i >= 0; i--)
        DateTime(selectedMonth.year, selectedMonth.month - i),
    ];
    final totals = [
      for (final m in months)
        ledger.total(EntryKind.expense, month: monthKey(m)),
    ];
    final maxSpent = totals.fold<int>(budget > 0 ? budget : 1, math.max);
    return Surface(
      key: const ValueKey('plan-trend-card'),
      elevated: p.premium,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '6-month spending trend',
                  style: textStyle(context, size: 15, weight: FontWeight.w700),
                ),
              ),
              Text(
                'Tap bar to view',
                style: textStyle(context, size: 11, color: p.secondary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 92,
            child: Stack(
              children: [
                if (budget > 0)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BudgetLinePainter(
                        ratio: (budget / maxSpent).clamp(0.0, 1.0),
                        color: p.accent.withValues(alpha: .35),
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < months.length; i++)
                      Expanded(
                        child: Press(
                          key: ValueKey('plan-trend-${monthKey(months[i])}'),
                          label:
                              '${monthNames[months[i].month - 1]} ${months[i].year}: ${money(totals[i])}',
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 2,
                          ),
                          onPressed: () => onSelectMonth(months[i]),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: AnimatedFractionallySizedBox(
                                    duration: Duration(
                                      milliseconds: reduced ? 0 : 280,
                                    ),
                                    curve: Curves.easeOutCubic,
                                    widthFactor: .72,
                                    heightFactor: maxSpent <= 0
                                        ? 0.08
                                        : (totals[i] / maxSpent).clamp(
                                            0.08,
                                            1.0,
                                          ),
                                    child: AnimatedContainer(
                                      duration: Duration(
                                        milliseconds: reduced ? 0 : 280,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      decoration: BoxDecoration(
                                        color:
                                            months[i].year ==
                                                    selectedMonth.year &&
                                                months[i].month ==
                                                    selectedMonth.month
                                            ? p.accent
                                            : p.tint,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                monthNames[months[i].month - 1].substring(0, 3),
                                style: textStyle(
                                  context,
                                  size: 11,
                                  weight:
                                      months[i].year == selectedMonth.year &&
                                          months[i].month == selectedMonth.month
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color:
                                      months[i].year == selectedMonth.year &&
                                          months[i].month == selectedMonth.month
                                      ? p.accent
                                      : p.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetLinePainter extends CustomPainter {
  const _BudgetLinePainter({required this.ratio, required this.color});
  final double ratio;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final chartHeight = math.max(1.0, size.height - 22.0);
    final y = chartHeight * (1.0 - ratio);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const dash = 5.0;
    const gap = 4.0;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(size.width, x + dash), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BudgetLinePainter oldDelegate) =>
      oldDelegate.ratio != ratio || oldDelegate.color != color;
}

class PocketPage extends StatelessWidget {
  const PocketPage(
    this.title, {
    super.key,
    required this.child,
    this.trailing,
    this.transitionBetweenRoutes = true,
  });
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool transitionBetweenRoutes;
  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: Palette.of(context).background,
    navigationBar: CupertinoNavigationBar(
      transitionBetweenRoutes: transitionBetweenRoutes,
      middle: Text(
        title,
        style: textStyle(context, size: 17, weight: FontWeight.w600),
      ),
      previousPageTitle: 'Back',
      trailing: trailing,
      backgroundColor: Palette.of(context).background,
      border: null,
    ),
    child: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: child,
        ),
      ),
    ),
  );
}

class EntryDetailPage extends StatelessWidget {
  const EntryDetailPage({super.key, required this.app, required this.id});
  final AppController app;
  final String id;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) {
      final e = app.ledger.entry(id);
      final p = Palette.of(context);
      if (e == null || e.deleted) {
        return const PocketPage(
          'Entry',
          child: QuietMessage(
            'This entry was deleted',
            'You can recover it in Settings → Recently deleted.',
          ),
        );
      }
      final category = app.ledger.category(e.categoryId);
      return PocketPage(
        'Entry',
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 12),
            Row(
              children: [
                IconTile(
                  e.kind == EntryKind.transfer
                      ? CupertinoIcons.arrow_right_arrow_left
                      : categoryIcon(category?.icon),
                  color: e.kind == EntryKind.transfer
                      ? p.blue
                      : categoryDisplayColor(context, category),
                  size: 48,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    e.adjustment != null
                        ? 'Balance adjustment'
                        : switch (e.kind) {
                            EntryKind.expense => 'Expense',
                            EntryKind.income => 'Income',
                            EntryKind.transfer => 'Transfer',
                          },
                    style: textStyle(
                      context,
                      size: 20,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  money(e.centavos),
                  style: textStyle(
                    context,
                    size: 40,
                    weight: FontWeight.w600,
                    tabular: true,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EntryFact('Date', shortDate(e.date)),
                  if (category != null) EntryFact('Category', category.name),
                  if (e.adjustment != null) ...[
                    EntryFact(
                      'Previously tracked',
                      money(e.adjustment!.expected),
                    ),
                    EntryFact('Actual at check', money(e.adjustment!.actual)),
                  ],
                  if (e.billId != null)
                    EntryFact('Bill due date', shortDate(e.billDueDate!)),
                  EntryFact(
                    e.adjustment != null
                        ? 'Wallet'
                        : e.kind == EntryKind.transfer
                        ? 'From'
                        : entryAction(e.kind),
                    app.ledger.wallet(e.wallet)?.label ?? 'Unavailable wallet',
                  ),
                  if (e.toWallet != null)
                    EntryFact(
                      'To',
                      app.ledger.wallet(e.toWallet)?.label ??
                          'Unavailable wallet',
                    ),
                  if (e.occurrenceDate != null)
                    EntryFact(
                      'Allowance occurrence',
                      'Originally ${shortDate(e.occurrenceDate!)}. Editing or deleting will not repeat it.',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Note',
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    e.note.isEmpty ? 'No note added' : e.note,
                    style: textStyle(context, size: 16),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (e.adjustment == null && e.kind != EntryKind.transfer)
              LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 320 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.25;
                  final edit = PrimaryButton(
                    'Edit entry',
                    icon: CupertinoIcons.pencil,
                    onPressed: app.busy
                        ? null
                        : () => openEntry(context, app, editing: e),
                  );
                  final repeat = SecondaryButton(
                    'Repeat entry',
                    key: const ValueKey('repeat-entry'),
                    icon: CupertinoIcons.repeat,
                    onPressed: app.busy || app.repeatOpening
                        ? null
                        : () => openRepeatEntry(context, app, sourceId: e.id),
                  );
                  return stacked
                      ? Column(
                          children: [edit, const SizedBox(height: 10), repeat],
                        )
                      : Row(
                          children: [
                            Expanded(child: edit),
                            const SizedBox(width: 10),
                            Expanded(child: repeat),
                          ],
                        );
                },
              )
            else if (e.adjustment == null)
              PrimaryButton(
                'Edit entry',
                icon: CupertinoIcons.pencil,
                onPressed: app.busy
                    ? null
                    : () => openEntry(context, app, editing: e),
              ),
            const SizedBox(height: 12),
            Press(
              onPressed: app.busy
                  ? null
                  : () async {
                      final approved = await confirm(
                        context,
                        title: 'Delete this entry?',
                        message: 'You can undo this or recover it in Recently deleted.',
                        action: 'Delete entry',
                        destructive: true,
                      );
                      if (approved && context.mounted) {
                        final success = await app.delete(e);
                        if (success && context.mounted) Navigator.pop(context);
                      }
                    },
              child: Text(
                'Delete entry',
                style: textStyle(context, color: p.danger),
              ),
            ),
            ErrorLine(app.storageError),
          ],
        ),
      );
    },
  );
}

class EntryFact extends StatelessWidget {
  const EntryFact(this.label, this.value, {super.key, this.last = false});
  final String label, value;
  final bool last;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Semantics(
          label: '$label: $value',
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    MediaQuery.textScalerOf(context).scale(1) > 1.25 ||
                    value.length > 24 ||
                    constraints.maxWidth < 260;
                final caption = Text(
                  label,
                  style: textStyle(
                    context,
                    size: stacked ? 13 : 15,
                    color: Palette.of(context).secondary,
                  ),
                );
                final content = Text(
                  value,
                  key: ValueKey('entry-fact-$label'),
                  textAlign: stacked ? TextAlign.start : TextAlign.end,
                  style: textStyle(context, size: 16, weight: FontWeight.w500),
                );
                return stacked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [caption, const SizedBox(height: 6), content],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 2, child: caption),
                          const SizedBox(width: 18),
                          Expanded(flex: 3, child: content),
                        ],
                      );
              },
            ),
          ),
        ),
      ),
      if (!last)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 18),
          child: Rule(),
        ),
    ],
  );
}

class WalletsPage extends StatefulWidget {
  const WalletsPage({super.key, required this.app, this.wallet});
  final AppController app;
  final Wallet? wallet;
  @override
  State<WalletsPage> createState() => _WalletsPageState();
}

class _WalletsPageState extends State<WalletsPage> {
  String? error;
  Future<void> opening(Wallet wallet) async {
    final value = await textPrompt(
      context,
      title: '${wallet.label} opening balance',
      value: moneyInput(widget.app.ledger.openings[wallet] ?? 0),
      hint: 'Amount in PHP',
      amount: true,
      signed: true,
      maxLength: 13,
      message: 'The balance before your first recorded entry. This changes your tracked balance.',
    );
    if (value == null || !mounted) return;
    try {
      await widget.app.setOpening(
        wallet,
        parseMoney(value, signed: true, allowZero: true),
      );
      if (mounted) setState(() => error = widget.app.storageError);
    } on LedgerException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final p = Palette.of(context);
      final activeWallets = widget.app.ledger.availableWallets;
      final isScoped = widget.wallet != null;
      final scopedWallet = isScoped
          ? activeWallets
                .where((wallet) => wallet.id == widget.wallet!.id)
                .firstOrNull
          : null;
      final displayedWallets = isScoped
          ? (scopedWallet == null ? <Wallet>[] : [scopedWallet])
          : activeWallets;
      return PocketPage(
        scopedWallet?.label ?? (isScoped ? 'Wallet unavailable' : 'Wallets'),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Your money, in view.',
              style: textStyle(context, size: 27, weight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              'These are tracked balances from all recorded entries. Check your actual wallets separately.',
              style: textStyle(context, size: 14, color: p.secondary),
            ),
            const SizedBox(height: 24),
            if (isScoped) ...[
              Surface(
                padding: EdgeInsets.zero,
                child: GroupRow(
                  'Manage all wallets',
                  subtitle:
                      'Return to the complete wallet list and shared settings',
                  icon: CupertinoIcons.square_stack,
                  last: true,
                  onTap: () =>
                      pushPocket<void>(context, WalletsPage(app: widget.app)),
                ),
              ),
              const SizedBox(height: 18),
            ],
            if (!isScoped)
              Surface(
                padding: EdgeInsets.zero,
                child: GroupRow(
                  'Direct entry buttons',
                  subtitle:
                      '${widget.app.ledger.quickWallets.length} selected · choose and arrange',
                  icon: CupertinoIcons.square_grid_2x2,
                  last: true,
                  onTap: () => pushPocket<void>(
                    context,
                    DirectEntryButtonsPage(app: widget.app),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            if (isScoped && scopedWallet == null)
              const QuietMessage(
                'Wallet unavailable',
                'This wallet is no longer active. Open all wallets to manage or restore it.',
              )
            else if (displayedWallets.isEmpty)
              const QuietMessage(
                'No active wallets',
                'Add a wallet or restore one from Hidden wallets to record an entry.',
              ),
            for (final wallet in displayedWallets) ...[
              Builder(
                builder: (context) {
                  final calc = widget.app.ledger.calculate(wallet);
                  final cardWidget = WalletCard(
                    wallet: wallet,
                    balance: calc.balance,
                    inflow: calc.income + calc.incoming,
                    outflow: calc.expenses + calc.outgoing,
                    masked: widget.app.hideBalances,
                    compact: true,
                    footerHint: isScoped ? null : 'Tap to manage',
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isScoped)
                        cardWidget
                      else
                        Press(
                          key: ValueKey('wallet-open-manage-${wallet.id}'),
                          label: 'Manage ${wallet.label}',
                          padding: EdgeInsets.zero,
                          radius: 18,
                          onPressed: () => pushPocket<void>(
                            context,
                            WalletsPage(app: widget.app, wallet: wallet),
                          ),
                          child: cardWidget,
                        ),
                      const SizedBox(height: 10),
                      Surface(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            GroupRow(
                              'View transactions',
                              subtitle: 'Filter History to ${wallet.label}',
                              icon: CupertinoIcons.list_bullet,
                              onTap: () => pushPocket<void>(
                                context,
                                PocketPage(
                                  '${wallet.label} transactions',
                                  child: HistoryPage(
                                    app: widget.app,
                                    initialWallet: wallet,
                                  ),
                                ),
                              ),
                            ),
                            GroupRow(
                              'Wallet settings',
                              subtitle: wallet.archived
                                  ? 'Archived · history is kept'
                                  : 'Name, card design, icon and quick entry',
                              icon: walletIcon(wallet.icon),
                              onTap: () => pushPocket<void>(
                                context,
                                WalletEditorPage(
                                  app: widget.app,
                                  wallet: wallet,
                                ),
                              ),
                            ),
                            GroupRow(
                              'Remove wallet',
                              subtitle: widget.app.ledger.hasWalletHistory(wallet)
                                  ? 'Archive and keep recorded history'
                                  : 'Recoverable from Hidden wallets',
                              icon: CupertinoIcons.minus_circle,
                              onTap: widget.app.busy
                                  ? null
                                  : () async {
                                      final ok = await confirmWalletRemoval(
                                        context,
                                        widget.app,
                                        wallet,
                                      );
                                      if (mounted && !ok) {
                                        setState(
                                          () => error = widget.app.storageError,
                                        );
                                      }
                                    },
                            ),
                            GroupRow(
                              'Check balance',
                              subtitle:
                                  'Compare with the actual amount in this wallet',
                              icon: CupertinoIcons.checkmark_circle,
                              onTap: widget.app.busy
                                  ? null
                                  : () => pushPocket<void>(
                                      context,
                                      BalanceCheckPage(
                                        app: widget.app,
                                        wallet: wallet,
                                      ),
                                    ),
                            ),
                            GroupRow(
                              'Opening balance',
                              subtitle: 'Tap to change',
                              trailing: Text(
                                money(calc.opening),
                                style: textStyle(
                                  context,
                                  size: 14,
                                  tabular: true,
                                ),
                              ),
                              onTap: widget.app.busy
                                  ? null
                                  : () => opening(wallet),
                            ),
                            GroupRow(
                              'Income',
                              trailing: Text(
                                '+${money(calc.income)}',
                                style: textStyle(
                                  context,
                                  size: 14,
                                  color: p.green,
                                  tabular: true,
                                ),
                              ),
                            ),
                            GroupRow(
                              'Expenses',
                              trailing: Text(
                                '−${money(calc.expenses)}',
                                style: textStyle(
                                  context,
                                  size: 14,
                                  tabular: true,
                                ),
                              ),
                            ),
                            GroupRow(
                              'Transfers in',
                              trailing: Text(
                                '+${money(calc.incoming)}',
                                style: textStyle(
                                  context,
                                  size: 14,
                                  tabular: true,
                                ),
                              ),
                            ),
                            GroupRow(
                              'Transfers out',
                              trailing: Text(
                                '−${money(calc.outgoing)}',
                                style: textStyle(
                                  context,
                                  size: 14,
                                  tabular: true,
                                ),
                              ),
                              last: calc.adjustments == 0,
                            ),
                            if (calc.adjustments != 0)
                              GroupRow(
                                'Balance adjustments',
                                trailing: Text(
                                  money(calc.adjustments),
                                  style: textStyle(
                                    context,
                                    size: 14,
                                    tabular: true,
                                  ),
                                ),
                                last: true,
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),
            ],
            Surface(
              padding: EdgeInsets.zero,
              child: GroupRow(
                'Hidden wallets',
                subtitle:
                    '${widget.app.ledger.wallets.where((w) => w.archived).length} archived or removed · restore anytime',
                icon: CupertinoIcons.archivebox,
                last: true,
                onTap: () => pushPocket<void>(
                  context,
                  HiddenWalletsPage(app: widget.app),
                ),
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              'Add a wallet',
              icon: CupertinoIcons.add,
              onPressed: widget.app.busy
                  ? null
                  : () => pushPocket<void>(
                      context,
                      WalletEditorPage(app: widget.app),
                    ),
            ),
            const SizedBox(height: 16),
            ErrorLine(error),
            PrimaryButton(
              'Record a transfer',
              icon: CupertinoIcons.arrow_right_arrow_left,
              onPressed: () {
                if (widget.app.draft?.dirty != true) {
                  widget.app.startDraft();
                  widget.app.draft!.kind = EntryKind.transfer;
                  widget.app.updateDraft();
                }
                openEntry(context, widget.app);
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Opening + income − expenses + transfers in − transfers out + balance adjustments. Wallets are manual records; this app never moves real money.',
              style: textStyle(context, size: 13, color: p.secondary),
            ),
          ],
        ),
      );
    },
  );
}

class WideWidgetPreview extends StatelessWidget {
  const WideWidgetPreview({super.key, required this.ledger, this.height = 148});
  final Ledger ledger;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final largeType = MediaQuery.textScalerOf(context).scale(10) > 12;
    final count = ledger.availableWallets.length;
    final amount = count == 0
        ? '—'
        : ledger.preferences.balanceWidgetVisible
        ? money(ledger.activeWalletBalance)
        : '••••';
    final categories = ledger.quickCategories;
    return Semantics(
      label: 'Wide widget preview',
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: p.style == VisualStyle.original && p.dark
              ? p.surface
              : p.background,
          border: Border.all(color: p.line),
          borderRadius: BorderRadius.circular(p.cardRadius),
        ),
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(height: 14),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  amount,
                                  style: textStyle(
                                    context,
                                    size: largeType ? 18 : 28,
                                    weight: FontWeight.w700,
                                    color:
                                        ledger.activeWalletBalance < 0 &&
                                            ledger
                                                .preferences
                                                .balanceWidgetVisible
                                        ? p.danger
                                        : p.ink,
                                    tabular: true,
                                  ).copyWith(height: 1),
                                ),
                              ),
                              Text(
                                '$count active ${count == 1 ? 'wallet' : 'wallets'}',
                                style: textStyle(
                                  context,
                                  size: largeType ? 9 : 10,
                                  color: p.secondary,
                                ).copyWith(height: 1),
                              ),
                            ],
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Transform.translate(
                            offset: const Offset(0, -24),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Tracked balance',
                                  maxLines: 1,
                                  style: textStyle(
                                    context,
                                    size: largeType ? 9 : 11,
                                    weight: FontWeight.w700,
                                    color: p.secondary,
                                  ).copyWith(height: 1),
                                ),
                                const SizedBox(width: 4),
                                Semantics(
                                  label: ledger.preferences.balanceWidgetVisible
                                      ? 'Hide balance'
                                      : 'Show balance',
                                  child: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Icon(
                                        ledger.preferences.balanceWidgetVisible
                                            ? CupertinoIcons.eye
                                            : CupertinoIcons.eye_slash,
                                        size: 20,
                                        color: p.secondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 2,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(p.controlRadius),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            CupertinoIcons.arrow_down_left,
                            size: 17,
                            color: p.green,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Add entry',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyle(
                                context,
                                size: 10,
                                weight: FontWeight.w700,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 48,
              child: categories.isEmpty
                  ? Center(
                      child: Text(
                        'Choose shortcuts in Categories',
                        style: textStyle(context, size: 11, color: p.secondary),
                      ),
                    )
                  : Row(
                      children: [
                        for (final category in categories)
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                border: Border.all(color: p.line),
                                borderRadius: BorderRadius.circular(
                                  p.controlRadius,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    categoryIcon(category.icon),
                                    size: 20,
                                    color: categoryDisplayColor(
                                      context,
                                      category,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    category.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textStyle(
                                      context,
                                      size: largeType ? 9 : 11,
                                      weight: FontWeight.w700,
                                      color: categoryDisplayColor(
                                        context,
                                        category,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.app});
  final AppController app;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  bool fileBusy = false;
  bool reminderBusy = false;
  ReminderState reminder = const ReminderState();
  String? reminderError;
  String? installedVersion;
  int reminderRead = 0;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    loadReminder();
    loadAppVersion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !reminderBusy) loadReminder();
  }

  Future<void> loadReminder() async {
    final bridge = widget.app.bridge;
    if (bridge == null) return;
    final read = ++reminderRead;
    try {
      final state = await bridge.reminderState();
      if (mounted && !reminderBusy && read == reminderRead) {
        setState(() {
          reminder = state;
          reminderError = state.enabled && !state.permitted
              ? 'Notifications are blocked. Allow Ponpon notifications in Android settings to resume your reminder.'
              : state.enabled && state.nextAtMilliseconds == null
              ? 'The reminder could not be scheduled. Turn it off and try again.'
              : null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => reminderError =
              'Reminder settings could not load. Reopen Settings to retry.',
        );
      }
    }
  }

  Future<void> loadAppVersion() async {
    final bridge = widget.app.bridge;
    if (bridge == null) return;
    try {
      final version = await bridge.appVersion();
      final normalized = version?.trim();
      if (mounted && normalized != null && normalized.isNotEmpty) {
        setState(() => installedVersion = normalized);
      }
    } catch (_) {
      // Keep the app-name-only label when package metadata is unavailable.
    }
  }

  String reminderTime(BuildContext context, int minute) {
    final hour = minute ~/ 60;
    final tail = (minute % 60).toString().padLeft(2, '0');
    if (MediaQuery.alwaysUse24HourFormatOf(context)) {
      return '${hour.toString().padLeft(2, '0')}:$tail';
    }
    final local = CupertinoLocalizations.of(context);
    return '${hour % 12 == 0 ? 12 : hour % 12}:$tail ${hour < 12 ? local.anteMeridiemAbbreviation : local.postMeridiemAbbreviation}';
  }

  Future<int?> chooseReminderTime() async {
    final now = widget.app.clock();
    var minute = reminder.minuteOfDay ?? now.hour * 60 + now.minute;
    final p = Palette.of(context);
    // The wheel's initial position is a placeholder; only Done chooses a time.
    return showPocketSheet<int>(
      context: context,
      builder: (ctx) => Container(
        color: p.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    Expanded(
                      child: Text(
                        'Reminder time',
                        textAlign: TextAlign.center,
                        style: textStyle(
                          ctx,
                          size: 17,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(ctx, minute),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 216,
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  use24hFormat: MediaQuery.alwaysUse24HourFormatOf(ctx),
                  initialDateTime: DateTime(
                    2026,
                    1,
                    1,
                    minute ~/ 60,
                    minute % 60,
                  ),
                  onDateTimeChanged: (value) =>
                      minute = value.hour * 60 + value.minute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> changeReminder(bool enabled, {bool changeTime = false}) async {
    if (reminderBusy || widget.app.busy) return;
    final bridge = widget.app.bridge;
    if (bridge == null) {
      setState(
        () =>
            reminderError = 'Daily reminders are available in the Android app.',
      );
      return;
    }
    setState(() {
      reminderRead++;
      reminderBusy = true;
      reminderError = null;
    });
    try {
      int? minute = reminder.minuteOfDay;
      if (enabled || changeTime) {
        minute = await chooseReminderTime();
        if (minute == null || !mounted) return;
      }
      if (enabled && !await bridge.requestReminderPermission()) {
        if (!mounted) return;
        reminder = await bridge.setReminder(
          enabled: false,
          minuteOfDay: minute,
        );
        if (mounted) {
          setState(
            () => reminderError = 'Notifications are blocked. The reminder stays off. Allow Ponpon notifications in Android settings, then try again.',
          );
        }
        return;
      }
      final state = await bridge.setReminder(
        enabled: enabled,
        minuteOfDay: minute,
      );
      if (mounted) {
        setState(() {
          reminder = state;
          if (enabled && state.nextAtMilliseconds == null) reminderError = 'The reminder could not be scheduled. Turn it off and try again.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => reminderError =
              'The reminder could not be changed. Reopen Settings to retry.',
        );
      }
    } finally {
      if (mounted) setState(() => reminderBusy = false);
    }
  }

  Future<void> export() async {
    if (fileBusy) return;
    setState(() {
      fileBusy = true;
      error = null;
    });
    try {
      final bridge = widget.app.bridge;
      if (bridge == null) {
        throw const LedgerException(
          'File export is available in the Android app.',
        );
      }
      final success = await bridge.export(
        widget.app.ledger.encode(),
        'Ponpon-${dayKey(widget.app.clock())}.json',
      );
      if (success) {
        widget.app.feedback = 'Backup exported';
        widget.app.feedbackUndo = false;
        widget.app.publish();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not export. Choose another location and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => fileBusy = false);
    }
  }

  Future<void> exportCsv() async {
    if (fileBusy) return;
    setState(() {
      fileBusy = true;
      error = null;
    });
    try {
      final bridge = widget.app.bridge;
      if (bridge == null) {
        throw const LedgerException(
          'CSV export is available in the Android app.',
        );
      }
      final success = await bridge.export(
        widget.app.ledger.encodeCsv(),
        'Ponpon-${dayKey(widget.app.clock())}.csv',
        mimeType: 'text/csv',
      );
      if (success) {
        widget.app.notifyFeedback('CSV exported');
      }
    } on LedgerException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not export CSV. Choose another location and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => fileBusy = false);
    }
  }

  Future<void> restore() async {
    if (fileBusy) return;
    setState(() {
      fileBusy = true;
      error = null;
    });
    try {
      final result = await runBackupRestore(context, widget.app);
      if (mounted) setState(() => error = result);
    } finally {
      if (mounted) setState(() => fileBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final app = widget.app;
      final prefs = app.ledger.preferences;
      final p = Palette.of(context);
      return PocketPage(
        'Settings',
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Make it yours',
              style: textStyle(context, size: 27, weight: FontWeight.w700),
            ),
            const SizedBox(height: 22),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  GroupRow(
                    'Wallets & opening balances',
                    icon: CupertinoIcons.money_dollar_circle,
                    onTap: () =>
                        pushPocket<void>(context, WalletsPage(app: app)),
                  ),
                  GroupRow(
                    'Scheduled allowance',
                    subtitle: 'Background recording with app-opening catch-up',
                    icon: CupertinoIcons.repeat,
                    onTap: () =>
                        pushPocket<void>(context, AllowancePage(app: app)),
                  ),
                  GroupRow(
                    'Upcoming bills',
                    subtitle: 'Due dates, reminders and recorded payments',
                    icon: CupertinoIcons.calendar_today,
                    onTap: () => pushPocket<void>(context, BillsPage(app: app)),
                  ),
                  GroupRow(
                    'Savings goals',
                    subtitle: 'Virtual envelopes toward your targets',
                    icon: CupertinoIcons.flag,
                    onTap: () => pushPocket<void>(context, GoalsPage(app: app)),
                  ),
                  GroupRow(
                    'Categories',
                    icon: CupertinoIcons.square_grid_2x2,
                    onTap: () =>
                        pushPocket<void>(context, CategoriesPage(app: app)),
                  ),
                  GroupRow(
                    'Widgets',
                    subtitle: 'Layouts, previews and balance visibility',
                    icon: CupertinoIcons.rectangle_grid_1x2,
                    onTap: () =>
                        pushPocket<void>(context, WidgetsPage(app: app)),
                    last: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Appearance & feel',
              style: textStyle(context, size: 16, weight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  GroupRow(
                    'Visual style',
                    subtitle: visualStyleName(prefs.visualStyle),
                    icon: CupertinoIcons.paintbrush,
                    onTap: () =>
                        pushPocket<void>(context, VisualStylePage(app: app)),
                  ),
                  GroupRow(
                    key: const ValueKey('settings-setup-guide'),
                    'Setup guide & tour',
                    subtitle: 'Revisit theme picker, wallet setup & quick tips.',
                    icon: CupertinoIcons.compass,
                    last: true,
                    onTap: () => pushPocket<void>(
                      context,
                      OnboardingPage(app: app, replay: true),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Appearance', style: textStyle(context)),
                        if (prefs.visualStyle == VisualStyle.midnight ||
                            prefs.visualStyle == VisualStyle.graphite) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${visualStyleName(prefs.visualStyle)} uses dark appearance. Your previous choice is kept.',
                            style: textStyle(
                              context,
                              size: 13,
                              color: p.secondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: CupertinoSlidingSegmentedControl<String>(
                            groupValue:
                                prefs.visualStyle == VisualStyle.midnight ||
                                    prefs.visualStyle == VisualStyle.graphite
                                ? 'dark'
                                : prefs.theme,
                            disabledChildren:
                                prefs.visualStyle == VisualStyle.midnight ||
                                    prefs.visualStyle == VisualStyle.graphite
                                ? {'system', 'light', 'dark'}
                                : {},
                            onValueChanged: (value) {
                              if (!app.busy && value != null) {
                                app.preferences(prefs.copy(theme: value));
                              }
                            },
                            children: {
                              for (final value in ['system', 'light', 'dark'])
                                value: SegmentLabel(
                                  value[0].toUpperCase() + value.substring(1),
                                  key: ValueKey('theme-$value'),
                                ),
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Rule(),
                  GroupRow(
                    'Haptics',
                    subtitle: 'A light tap on the keypad and when you save.',
                    trailing: PocketSwitch(
                      label: 'Haptics',
                      value: prefs.haptics,
                      onChanged: app.busy
                          ? null
                          : (value) async {
                              await app.preferences(
                                prefs.copy(haptics: value),
                              );
                              unawaited(app.selectionHapticIfEnabled());
                            },
                    ),
                  ),
                  GroupRow(
                    'Reduce motion',
                    subtitle: 'Also follows Android’s animation setting.',
                    trailing: PocketSwitch(
                      label: 'Reduce motion',
                      value: prefs.reduceMotion,
                      onChanged: app.busy
                          ? null
                          : (value) {
                              unawaited(app.selectionHapticIfEnabled());
                              app.preferences(
                                prefs.copy(reduceMotion: value),
                              );
                            },
                    ),
                  ),
                  GroupRow(
                    'Private app previews',
                    subtitle: 'Hides app previews and prevents screenshots.',
                    trailing: PocketSwitch(
                      label: 'Private app previews',
                      value: prefs.privatePreview,
                      onChanged: app.busy
                          ? null
                          : (value) {
                              unawaited(app.selectionHapticIfEnabled());
                              app.preferences(
                                prefs.copy(privatePreview: value),
                              );
                            },
                    ),
                    last: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Daily reminder',
              style: textStyle(context, size: 16, weight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  GroupRow(
                    'Remind me to log',
                    subtitle:
                        'Anything to log today? Add your expenses or income.',
                    trailing: PocketSwitch(
                      label: 'Daily reminder',
                      value: reminder.enabled,
                      onChanged: app.busy || reminderBusy
                          ? null
                          : changeReminder,
                    ),
                  ),
                  GroupRow(
                    'Time',
                    subtitle: reminder.minuteOfDay == null
                        ? 'Choose a time when you turn it on.'
                        : '${reminderTime(context, reminder.minuteOfDay!)} · Your device’s local time',
                    icon: CupertinoIcons.clock,
                    onTap: app.busy || reminderBusy
                        ? null
                        : () => changeReminder(
                            reminder.enabled,
                            changeTime: true,
                          ),
                    last: reminder.permitted,
                  ),
                  if (!reminder.permitted)
                    GroupRow(
                      'Allow notifications',
                      subtitle:
                          'Open Ponpon’s notification settings in Android.',
                      icon: CupertinoIcons.bell,
                      onTap: reminderBusy
                          ? null
                          : () async {
                              try {
                                await app.bridge?.openNotificationSettings();
                              } catch (_) {
                                if (mounted) {
                                  setState(
                                    () => reminderError = 'Open Android Settings, then Ponpon notifications.',
                                  );
                                }
                              }
                            },
                      last: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'A quiet reminder, around your chosen time. Android may delay it to save battery. Tapping it opens Add entry; you choose the wallet.',
              style: textStyle(context, size: 12, color: p.secondary),
            ),
            ErrorLine(reminderError),
            const SizedBox(height: 24),
            Text(
              'Your data',
              style: textStyle(context, size: 16, weight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  GroupRow(
                    'Export backup',
                    subtitle: fileBusy
                        ? 'Waiting for your file choice…'
                        : 'Save a complete JSON copy wherever you choose.',
                    icon: CupertinoIcons.square_arrow_up,
                    onTap: fileBusy || app.busy ? null : export,
                  ),
                  GroupRow(
                    key: const ValueKey('settings-export-csv'),
                    'Export CSV',
                    subtitle: 'Spreadsheet of all active entries.',
                    icon: CupertinoIcons.doc_text,
                    onTap: fileBusy || app.busy ? null : exportCsv,
                  ),
                  GroupRow(
                    'Restore backup',
                    subtitle:
                        'Validated merge. Existing entries stay protected.',
                    icon: CupertinoIcons.arrow_down_doc,
                    onTap: fileBusy || app.busy ? null : restore,
                  ),
                  GroupRow(
                    'Recover before last restore',
                    icon: CupertinoIcons.arrow_uturn_left,
                    onTap: app.busy
                        ? null
                        : () async {
                            final approved = await confirm(
                              context,
                              title: 'Recover the earlier ledger?',
                              message: 'Return to the local snapshot from before your last restore. Export the current ledger first if you want to keep newer changes.',
                              action: 'Recover earlier ledger',
                            );
                            if (approved) {
                              await app.recoverBeforeRestore();
                              if (mounted) {
                                setState(() => error = app.storageError);
                              }
                            }
                          },
                  ),
                  GroupRow(
                    'Recently deleted',
                    icon: CupertinoIcons.trash,
                    onTap: () =>
                        pushPocket<void>(context, DeletedPage(app: app)),
                  ),
                  GroupRow(
                    'Undo last transaction change',
                    subtitle: 'Saved across app restarts.',
                    icon: CupertinoIcons.arrow_uturn_left,
                    onTap: app.ledger.changes.isEmpty || app.busy
                        ? null
                        : () => app.undo(),
                    last: true,
                  ),
                ],
              ),
            ),
            ErrorLine(error ?? app.storageError),
            const SizedBox(height: 20),
            Text(
              'Records stay in this app’s private storage. There is no cloud or automatic backup. Uninstalling removes local data. Exported backups are readable JSON; store them somewhere private.',
              style: textStyle(context, size: 12, color: p.secondary),
            ),
            const SizedBox(height: 18),
            Text(
              'Ponpon${installedVersion == null ? '' : ' $installedVersion'} · Budget & Expenses\nPHP · Offline · Manual wallet tracking',
              style: textStyle(context, size: 12, color: p.secondary),
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    },
  );
}

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key, required this.app});
  final AppController app;
  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  String? error;
  Future<void> edit(Category? category) async {
    bool? newCategoryIsIncome;
    if (category == null) {
      newCategoryIsIncome = await showCupertinoModalPopup<bool>(
        context: context,
        builder: (ctx) => CupertinoActionSheet(
          title: const Text('Category type'),
          message: const Text(
            'Choose the kind of entries this category is for.',
          ),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Expense'),
            ),
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Income'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ),
      );
      if (newCategoryIsIncome == null || !mounted) return;
    }
    final name = await textPrompt(
      context,
      title: category == null ? 'New category' : 'Rename category',
      value: category?.name ?? '',
      hint: 'Category name',
      maxLength: 30,
    );
    if (name == null || !mounted) return;
    if (name.trim().isEmpty) {
      setState(() => error = 'Give the category a short name.');
      return;
    }
    final duplicate = widget.app.ledger.categories.any(
      (c) =>
          c.id != category?.id &&
          c.name.toLowerCase() == name.trim().toLowerCase(),
    );
    if (duplicate) {
      setState(() => error = 'A category with this name already exists.');
      return;
    }
    await widget.app.category(
      category?.copy(name: name.trim()) ??
          Category(
            id: newId(),
            name: name.trim(),
            kind: newCategoryIsIncome == true
                ? EntryKind.income
                : EntryKind.expense,
            icon: newCategoryIsIncome == true ? 'income' : 'other',
          ),
    );
    if (mounted) setState(() => error = widget.app.storageError);
  }

  Future<void> options(Category c) async {
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(c.name),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              edit(c);
            },
            child: const Text('Rename'),
          ),
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(ctx);
              final icon = await showCupertinoModalPopup<String>(
                context: context,
                builder: (inner) => CupertinoActionSheet(
                  title: const Text('Category icon'),
                  actions: categoryIconsFor(c)
                      .map(
                        (icon) => CupertinoActionSheetAction(
                          onPressed: () => Navigator.pop(inner, icon),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(categoryIcon(icon), size: 22),
                              const SizedBox(width: 10),
                              Text(icon[0].toUpperCase() + icon.substring(1)),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  cancelButton: CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(inner),
                    child: const Text('Cancel'),
                  ),
                ),
              );
              if (icon != null) await widget.app.category(c.copy(icon: icon));
            },
            child: const Text('Change icon'),
          ),
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(ctx);
              final color = await showCupertinoModalPopup<Object?>(
                context: context,
                builder: (inner) => CupertinoActionSheet(
                  title: const Text('Category color'),
                  actions: [
                    CupertinoActionSheetAction(
                      onPressed: () => Navigator.pop(inner, ''),
                      child: const Text('Default'),
                    ),
                    for (final c in walletColors)
                      CupertinoActionSheetAction(
                        onPressed: () => Navigator.pop(inner, c),
                        child: Text(c[0].toUpperCase() + c.substring(1)),
                      ),
                  ],
                  cancelButton: CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(inner),
                    child: const Text('Cancel'),
                  ),
                ),
              );
              if (color is String) {
                await widget.app.category(
                  c.copy(color: color.isEmpty ? null : color),
                );
              }
            },
            child: const Text('Change color'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: !c.archived,
            onPressed: () async {
              Navigator.pop(ctx);
              await widget.app.category(c.copy(archived: !c.archived));
              if (mounted) setState(() => error = widget.app.storageError);
            },
            child: Text(c.archived ? 'Unarchive' : 'Archive'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final p = Palette.of(context);
      final l = widget.app.ledger;
      final managedCategories = otherExpenseLast([
        ...l.categories,
        if (l.category(schoolSuppliesCategory.id) == null)
          schoolSuppliesCategory,
      ], (c) => c);
      final widgetCategories = otherExpenseLast([
        ...l.availableCategories,
        if (l.category(schoolSuppliesCategory.id) == null)
          schoolSuppliesCategory,
      ], (c) => c);
      return PocketPage(
        'Categories',
        trailing: Press(
          label: 'Create category',
          onPressed: widget.app.busy ? null : () => edit(null),
          padding: const EdgeInsets.all(10),
          child: Icon(CupertinoIcons.plus, color: p.accent, size: 21),
        ),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Keep the familiar ones close.',
              style: textStyle(context, size: 25, weight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              'Create categories here, then add up to four as quick shortcuts below. Archiving hides one from new entries and shortcuts, keeps past entries, and can be undone with Unarchive.',
              style: textStyle(context, size: 14, color: p.secondary),
            ),
            const SizedBox(height: 22),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < managedCategories.length; i++)
                    GroupRow(
                      managedCategories[i].name,
                      subtitle: managedCategories[i].archived
                          ? 'Archived'
                          : managedCategories[i].isIncome
                          ? 'Income category'
                          : null,
                      icon: categoryIcon(managedCategories[i].icon),
                      iconColor: categoryColor(
                        context,
                        managedCategories[i].icon,
                        colorOverride: managedCategories[i].color,
                      ),
                      trailing: Icon(
                        l.preferences.widgetCategories.contains(
                              managedCategories[i].id,
                            )
                            ? CupertinoIcons.pin_fill
                            : CupertinoIcons.pin,
                        size: 18,
                        color: p.secondary,
                      ),
                      onTap: () => options(managedCategories[i]),
                      last: i == managedCategories.length - 1,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Quick categories',
              style: textStyle(context, size: 17, weight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose up to four for Today and home-screen widgets. Category names appear on widgets. Transaction notes are never shown; balance visibility is controlled separately.',
              style: textStyle(context, size: 13, color: p.secondary),
            ),
            const SizedBox(height: 12),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final c in widgetCategories)
                    GroupRow(
                      c.name,
                      trailing: PocketSwitch(
                        label: '${c.name} as a quick category',
                        value: l.preferences.widgetCategories.contains(c.id),
                        onChanged: widget.app.busy
                            ? null
                            : (value) async {
                                final ids = [...l.preferences.widgetCategories];
                                if (value && ids.length >= 4) {
                                  setState(
                                    () => error = 'Choose up to four quick categories. Turn one off first.',
                                  );
                                  return;
                                }
                                if (value) {
                                  ids.add(c.id);
                                } else {
                                  ids.remove(c.id);
                                }
                                await widget.app.preferences(
                                  l.preferences.copy(widgetCategories: ids),
                                );
                                if (mounted) {
                                  setState(
                                    () => error = widget.app.storageError,
                                  );
                                }
                              },
                      ),
                      last: c == widgetCategories.last,
                    ),
                ],
              ),
            ),
            ErrorLine(error),
            const SizedBox(height: 24),
          ],
        ),
      );
    },
  );
}

class DeletedPage extends StatelessWidget {
  const DeletedPage({super.key, required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) {
      final deleted =
          app.ledger.entries
              .where((e) => e.deleted && e.loanId == null)
              .toList()
            ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
      return PocketPage(
        'Recently deleted',
        child: deleted.isEmpty
            ? const QuietMessage(
                'Nothing deleted',
                'Deleted entries stay recoverable here.',
              )
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    'Deleted entries stay here until you restore them. They do not count toward balances or budgets.',
                    style: textStyle(
                      context,
                      size: 14,
                      color: Palette.of(context).secondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  for (final e in deleted) ...[
                    Surface(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          EntryRow(entry: e, ledger: app.ledger),
                          Press(
                            onPressed: app.busy
                                ? null
                                : () => app.restoreDeleted(e),
                            child: Text(
                              'Restore entry',
                              style: textStyle(
                                context,
                                size: 14,
                                color: Palette.of(context).accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ErrorLine(app.storageError),
                ],
              ),
      );
    },
  );
}
