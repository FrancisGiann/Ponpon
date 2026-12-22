import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../app_controller.dart';
import '../data/native_bridge.dart';
import '../domain/ledger.dart';
import 'adventure.dart';
import 'design.dart';
import 'entry_page.dart';
import 'pixel_adventure.dart';

part 'wallet_screens.dart';
part 'allowance_page.dart';
part 'bills_balance.dart';
part 'style_page.dart';
part 'widget_settings.dart';
part 'loan_pages.dart';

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

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) {
      final p = Palette.of(context);
      final largeType = MediaQuery.textScalerOf(context).scale(1) > 1.25;
      return CupertinoPageScaffold(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Image.asset(
                                  'assets/branding/ponpon-icon.png',
                                  width: largeType ? 56 : 80,
                                  height: largeType ? 56 : 80,
                                  cacheWidth: 160,
                                  semanticLabel: 'Ponpon wallet app icon',
                                ),
                              ),
                              SizedBox(height: largeType ? 14 : 28),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Ponpon',
                                  textAlign: TextAlign.center,
                                  style: textStyle(
                                    context,
                                    size: 35,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Budget & Expenses',
                                textAlign: TextAlign.center,
                                style: textStyle(
                                  context,
                                  size: largeType ? 17 : 21,
                                  color: p.secondary,
                                ),
                              ),
                              SizedBox(height: largeType ? 20 : 34),
                              Surface(
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    GroupRow(
                                      'Record it in a moment',
                                      subtitle: 'Enter an amount. Tap Paid with Cash or Paid with GCash to finish.',
                                      icon: CupertinoIcons.hand_draw,
                                    ),
                                    GroupRow(
                                      'Start from your home screen',
                                      subtitle: 'A category widget takes you straight to the keypad.',
                                      icon: CupertinoIcons.square_grid_2x2,
                                    ),
                                    GroupRow(
                                      'Private by design',
                                      subtitle: 'Offline records. No account or wallet login.',
                                      icon: CupertinoIcons.lock,
                                      last: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ErrorLine(app.storageError),
                    PrimaryButton(
                      'Get started',
                      onPressed: app.busy
                          ? null
                          : () => app.preferences(
                              app.ledger.preferences.copy(welcomed: true),
                            ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Philippine pesos · Manual wallet tracking',
                      textAlign: TextAlign.center,
                      style: textStyle(context, size: 12, color: p.secondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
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
        duration: const Duration(milliseconds: 220),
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
    if (!p.adventure) return IndexedStack(index: tab, children: pages);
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
                key: ValueKey('adventure-page-$index'),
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
                        ? direction * (1 - progress) * 18
                        : isLeaving
                        ? -direction * progress * 12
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
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  Expanded(child: _tabPages(context, p)),
                  Builder(
                    builder: (context) {
                      final navigation = Row(
                        children: [
                          for (var i = 0; i < 4; i++)
                            Expanded(
                              child: Press(
                                onPressed: () => selectTab(i),
                                color: tab == i
                                    ? p.adventure
                                          ? p.accent
                                          : p.tint
                                    : p.adventure
                                    ? p.ink
                                    : null,
                                raised: p.adventure && tab == i,
                                label:
                                    '${['Today', 'History', 'Plan', 'Loans'][i]} tab${tab == i ? ', selected' : ''}',
                                padding: EdgeInsets.symmetric(
                                  vertical: p.adventure ? 4 : 8,
                                  horizontal: 4,
                                ),
                                radius: p.adventure ? 0 : p.controlCorner(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      [
                                        CupertinoIcons.house,
                                        CupertinoIcons.list_bullet,
                                        CupertinoIcons.chart_bar,
                                        CupertinoIcons.person_2,
                                      ][i],
                                      color: p.adventure
                                          ? tab == i
                                                ? p.onAccent
                                                : p.surface
                                          : tab == i
                                          ? p.accent
                                          : p.secondary,
                                      size: p.adventure ? 20 : 23,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ['Today', 'History', 'Plan', 'Loans'][i],
                                      style: textStyle(
                                        context,
                                        size: p.adventure ? 10 : 11,
                                        weight: tab == i
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: p.adventure
                                            ? tab == i
                                                  ? p.onAccent
                                                  : p.surface
                                            : tab == i
                                            ? p.accent
                                            : p.secondary,
                                      ),
                                    ),
                                    if (p.adventure)
                                      AnimatedContainer(
                                        duration: Duration(
                                          milliseconds: MotionScope.of(context)
                                              ? 0
                                              : 180,
                                        ),
                                        width: tab == i ? 18 : 4,
                                        height: 3,
                                        margin: const EdgeInsets.only(top: 2),
                                        color: tab == i
                                            ? p.pixelGold
                                            : p.line.withValues(alpha: .5),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                      if (p.adventure) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                          child: PixelFrame(
                            key: const ValueKey('home-tab-bar'),
                            fillColor: p.ink,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 4,
                            ),
                            child: navigation,
                          ),
                        );
                      }
                      return Container(
                        key: const ValueKey('home-tab-bar'),
                        margin: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(p.navRadius),
                          border: p.border,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: navigation,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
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
    if (p.adventure) {
      return _adventureToday(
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
      padding: EdgeInsets.zero,
      children: [
        PageHeading(
          'Today',
          subtitle: shortDate(dayKey(now)),
          trailing: Press(
            label: 'Settings',
            color: p.surface,
            padding: const EdgeInsets.all(12),
            radius: p.controlCorner(24),
            onPressed: () => pushPocket<void>(context, SettingsPage(app: app)),
            child: Icon(CupertinoIcons.gear_alt, color: p.ink, size: 22),
          ),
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
              const SizedBox(height: 20),
              PrimaryButton(
                'Add an entry',
                icon: CupertinoIcons.plus,
                onPressed: () => openEntry(context, app),
              ),
              if (app.draft?.dirty == true)
                Press(
                  onPressed: () => openEntry(context, app),
                  child: Text(
                    'Resume unfinished entry',
                    style: textStyle(context, size: 13, color: p.accent),
                  ),
                ),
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
                                    color: categoryColor(context, c.icon),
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
                        EntryRow(
                          entry: recent[i],
                          ledger: l,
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
              const SizedBox(height: 28),
            ],
          ),
        ),
      ],
    );
  }

  Widget _adventureToday(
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
    return ListView(
      key: const ValueKey('adventure-today-scroll'),
      padding: EdgeInsets.zero,
      children: [
        PixelAdventureHero(
          app: app,
          ledger: ledger,
          onSettings: () => pushPocket<void>(context, SettingsPage(app: app)),
          onWallets: () => balances.showWallets(context),
          onAdd: () => openEntry(context, app),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: UpcomingBillsCard(app: app),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 0),
          child: Column(
            children: [
              _AdventureDestinationRow(
                key: const ValueKey('adventure-destination-plan'),
                title: 'Plan',
                subtitle: 'Budgets, spending and bill progress',
                asset: 'assets/adventure/pixel_bills.png',
                semanticsLabel: 'Open monthly plan and bill progress',
                onPressed: () => onNavigate(2),
              ),
              const SizedBox(height: 8),
              _AdventureDestinationRow(
                key: const ValueKey('adventure-destination-loans'),
                title: 'Loans',
                subtitle: 'Borrower balances and repayments',
                asset: 'assets/adventure/pixel_loans.png',
                semanticsLabel: 'Open loan repayment tracker',
                onPressed: () => onNavigate(3),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _AdventureFinanceDetails(
            initiallyExpanded: app.notice != null,
            summary: 'Quick categories · recent activity · monthly budget',
            child: Column(
              children: [
                if (app.notice != null) ...[
                  Surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(app.notice!, style: textStyle(context, size: 14)),
                        SecondaryButton(
                          'Got it',
                          onPressed: () {
                            app.notice = null;
                            app.publish();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                _AdventureQuickCategories(
                  shortcuts: shortcuts,
                  onManage: () =>
                      pushPocket<void>(context, CategoriesPage(app: app)),
                  onAdd: (id) => openEntry(context, app, categoryId: id),
                ),
                const SizedBox(height: 10),
                _AdventureRecentEntries(
                  app: app,
                  recent: recent,
                  spentToday: ledger.total(EntryKind.expense, date: today),
                  onHistory: onHistory,
                ),
                const SizedBox(height: 10),
                Surface(
                  key: const ValueKey('adventure-monthly-budget'),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Image.asset(
                            'assets/adventure/pixel_bills.png',
                            width: 30,
                            height: 30,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${monthNames[now.month - 1]} spending',
                              style: textStyle(
                                context,
                                size: 16,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            money(spent),
                            style: textStyle(
                              context,
                              size: 15,
                              weight: FontWeight.w700,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (budget > 0) ...[
                        BudgetBar(spent: spent, budget: budget),
                        const SizedBox(height: 6),
                        Text(
                          spent <= budget
                              ? '${money(budget - spent)} left of ${money(budget)}'
                              : '${money(spent - budget)} over your budget',
                          style: textStyle(
                            context,
                            size: 12,
                            color: spent <= budget ? p.secondary : p.danger,
                          ),
                        ),
                      ] else
                        Text(
                          'Set a monthly budget in Plan whenever you’re ready.',
                          style: textStyle(
                            context,
                            size: 12,
                            color: p.secondary,
                          ),
                        ),
                      const SizedBox(height: 8),
                      SecondaryButton(
                        'Open monthly plan',
                        icon: CupertinoIcons.chart_bar,
                        onPressed: () => onNavigate(2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _AdventureDestinationRow extends StatelessWidget {
  const _AdventureDestinationRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.asset,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String title, subtitle, asset, semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return PixelFrame(
      fillColor: p.surface,
      child: Press(
        label: semanticsLabel,
        onPressed: onPressed,
        color: p.surface,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Row(
          children: [
            Image.asset(
              asset,
              width: 42,
              height: 42,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: textStyle(
                      context,
                      size: 17,
                      weight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle(context, size: 11, color: p.secondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(CupertinoIcons.chevron_right, color: p.ink, size: 20),
          ],
        ),
      ),
    );
  }
}

class _AdventureFinanceDetails extends StatefulWidget {
  const _AdventureFinanceDetails({
    required this.child,
    required this.summary,
    this.initiallyExpanded = false,
  });

  final Widget child;
  final String summary;
  final bool initiallyExpanded;

  @override
  State<_AdventureFinanceDetails> createState() =>
      _AdventureFinanceDetailsState();
}

class _AdventureFinanceDetailsState extends State<_AdventureFinanceDetails> {
  late bool expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return PixelFrame(
      fillColor: p.surface,
      padding: const EdgeInsets.all(3),
      child: Column(
        children: [
          Press(
            key: const ValueKey('adventure-finance-details-toggle'),
            label: expanded
                ? 'Hide finance details'
                : 'Show finance details. ${widget.summary}',
            onPressed: () => setState(() => expanded = !expanded),
            color: p.surface,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(CupertinoIcons.square_grid_2x2, color: p.accent, size: 23),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FINANCE DETAILS',
                        style: textStyle(
                          context,
                          size: 12,
                          weight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      Text(
                        widget.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle(context, size: 10, color: p.secondary),
                      ),
                    ],
                  ),
                ),
                Icon(
                  expanded
                      ? CupertinoIcons.chevron_up
                      : CupertinoIcons.chevron_down,
                  color: p.ink,
                  size: 20,
                ),
              ],
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: widget.child,
            ),
        ],
      ),
    );
  }
}

class _AdventureQuickCategories extends StatelessWidget {
  const _AdventureQuickCategories({
    required this.shortcuts,
    required this.onManage,
    required this.onAdd,
  });
  final List<Category> shortcuts;
  final VoidCallback onManage;
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Surface(
      key: const ValueKey('adventure-quick-categories'),
      padding: const EdgeInsets.all(12),
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'QUICK CATEGORIES',
                  style: textStyle(context, size: 12, weight: FontWeight.w800),
                ),
              ),
              Press(
                label: 'Manage quick categories',
                onPressed: onManage,
                color: p.surface,
                raised: true,
                radius: 2,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Manage',
                  style: textStyle(context, size: 11, color: p.accent),
                ),
              ),
            ],
          ),
          if (shortcuts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Choose up to four categories in Manage for quick entry.',
                style: textStyle(context, size: 12, color: p.secondary),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final large = MediaQuery.textScalerOf(context).scale(1) > 1.25;
                final columns = large ? 2 : 4;
                const spacing = 6.0;
                final width =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final category in shortcuts)
                      SizedBox(
                        width: width,
                        child: Press(
                          key: ValueKey('quick-category-${category.id}'),
                          label: 'Add ${category.name} entry',
                          onPressed: () => onAdd(category.id),
                          color: p.surface,
                          raised: true,
                          radius: 2,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 8,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconTile(
                                categoryIcon(category.icon),
                                color: categoryColor(context, category.icon),
                                size: 34,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                category.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textStyle(
                                  context,
                                  size: 10,
                                  weight: FontWeight.w700,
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
        ],
      ),
    );
  }
}

class _AdventureRecentEntries extends StatelessWidget {
  const _AdventureRecentEntries({
    required this.app,
    required this.recent,
    required this.spentToday,
    required this.onHistory,
  });
  final AppController app;
  final List<Entry> recent;
  final int spentToday;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Surface(
      key: const ValueKey('adventure-recent-entries'),
      padding: EdgeInsets.zero,
      elevated: true,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 4),
            child: Row(
              children: [
                Image.asset(
                  'assets/adventure/pixel_entry.png',
                  width: 30,
                  height: 30,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Recent entries',
                    style: textStyle(
                      context,
                      size: 15,
                      weight: FontWeight.w800,
                    ),
                  ),
                ),
                Press(
                  label: 'View all entries in History',
                  onPressed: onHistory,
                  color: p.surface,
                  raised: true,
                  radius: 2,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  child: Text(
                    'See all',
                    style: textStyle(context, size: 11, color: p.accent),
                  ),
                ),
              ],
            ),
          ),
          if (recent.isEmpty)
            const Padding(
              padding: EdgeInsets.all(10),
              child: QuietMessage(
                'A fresh start',
                'Add an entry to see your recent activity here.',
                icon: CupertinoIcons.square_pencil,
              ),
            )
          else ...[
            const Rule(),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Spent today',
                      style: textStyle(context, size: 12, color: p.secondary),
                    ),
                  ),
                  Text(
                    money(spentToday),
                    style: textStyle(
                      context,
                      size: 14,
                      weight: FontWeight.w700,
                      tabular: true,
                    ),
                  ),
                ],
              ),
            ),
            for (var index = 0; index < recent.length; index++) ...[
              if (index > 0)
                const Padding(
                  padding: EdgeInsets.only(left: 64),
                  child: Rule(),
                ),
              EntryRow(
                entry: recent[index],
                ledger: app.ledger,
                onTap: () => pushPocket<void>(
                  context,
                  recent[index].loanId == null
                      ? EntryDetailPage(app: app, id: recent[index].id)
                      : LoanDetailPage(app: app, id: recent[index].loanId!),
                ),
              ),
            ],
          ],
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
          child: FractionallySizedBox(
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
    return Surface(
      key: const ValueKey('home-balances'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 8, 0),
            child: Row(
              children: [
                if (p.adventure) ...[
                  IconTile(
                    CupertinoIcons.creditcard_fill,
                    color: p.accent,
                    size: 34,
                  ),
                  const SizedBox(width: 8),
                ],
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
                  : 'Total tracked balance ${money(l.activeWalletBalance)} across ${wallets.length} active wallets. Calculated from manual records.',
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          wallets.isEmpty ? '—' : money(l.activeWalletBalance),
                          key: const ValueKey('home-total-balance'),
                          style: textStyle(
                            context,
                            size: large ? 36 : 44,
                            weight: FontWeight.w600,
                            tabular: true,
                            color: l.activeWalletBalance < 0 ? p.danger : p.ink,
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
    return Column(
      children: [
        Press(
          key: ValueKey('home-wallet-${wallet.id}'),
          label:
              '${wallet.label} tracked balance ${money(balance)}. $actionLabel.',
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
                      money(balance),
                      key: ValueKey('home-wallet-value-${wallet.id}'),
                      style: textStyle(
                        context,
                        size: 17,
                        weight: FontWeight.w600,
                        tabular: true,
                        color: balance < 0 ? p.danger : p.ink,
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

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.app});
  final AppController app;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const pageSize = 20;
  final ScrollController historyScroll = ScrollController();
  EntryKind? kind;
  Wallet? wallet;
  String? dateFilter;
  String? categoryFilter;
  String query = '';
  int page = 0;

  @override
  void dispose() {
    historyScroll.dispose();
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

  Future<void> chooseHistoryDate() async {
    var selected = dateFilter == null
        ? widget.app.clock()
        : localDay(dateFilter!);
    final now = widget.app.clock();
    final choice = await showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Filter by date',
        height: 390,
        action: Press(
          label: 'Apply selected date',
          onPressed: () => Navigator.pop(ctx, dayKey(selected)),
          child: Text(
            'Done',
            style: textStyle(ctx, color: Palette.of(ctx).accent),
          ),
        ),
        child: Column(
          children: [
            GroupRow('All dates', onTap: () => Navigator.pop(ctx, '')),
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
      ),
    );
    if (choice != null && mounted) {
      changeFilter(() => dateFilter = choice.isEmpty ? null : choice);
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

  Future<void> chooseHistoryFilters() async {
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
                  : shortDate(dateFilter!),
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
              (dateFilter == null || dateFilter == e.date) &&
              (categoryFilter == null || categoryFilter == e.categoryId) &&
              ('${e.loanId == null ? '' : l.loan(e.loanId!)?.borrower ?? ''} ${e.adjustment != null ? 'Balance adjustment' : l.category(e.categoryId)?.name ?? 'Transfer'} ${e.note} ${money(e.centavos)} ${moneyInput(e.centavos)} ${l.wallet(e.wallet)!.label} ${l.wallet(e.toWallet)?.label ?? ''}'
                  .toLowerCase()
                  .contains(query.toLowerCase())),
        )
        .toList();
    final lastPage = entries.isEmpty ? 0 : (entries.length - 1) ~/ pageSize;
    if (page > lastPage) page = lastPage;
    final shownPage = page;
    final start = shownPage * pageSize;
    final pageEntries = entries.skip(start).take(pageSize).toList();
    final appliedFilters = [
      if (wallet != null) wallet!.label,
      if (dateFilter != null) shortDate(dateFilter!),
      if (categoryFilter != null)
        l.category(categoryFilter!)?.name ?? categoryFilter!,
    ];
    if (p.adventure) {
      return _adventureJournal(
        context,
        ledger: l,
        entries: entries,
        pageEntries: pageEntries,
        start: start,
        shownPage: shownPage,
        lastPage: lastPage,
        appliedFilters: appliedFilters,
      );
    }
    return Column(
      children: [
        if (p.adventure)
          AdventureSectionHeader(
            title: 'History',
            eyebrow: 'TRANSACTION JOURNAL',
            subtitle:
                kind == null &&
                    wallet == null &&
                    dateFilter == null &&
                    categoryFilter == null &&
                    query.isEmpty
                ? '${l.active.length} entries · newest first'
                : '${entries.length} of ${l.active.length} entries match',
            asset: 'assets/adventure/pixel_entry.png',
            trailing: Press(
              label: 'Add entry from History',
              onPressed: () => openEntry(context, widget.app),
              color: p.ink,
              raised: true,
              radius: 2,
              padding: const EdgeInsets.all(8),
              child: Icon(CupertinoIcons.plus, color: p.pixelGold, size: 21),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'History',
                              style: textStyle(
                                context,
                                size: 26,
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
                    ],
                  ),
                ),
                Press(
                  label: 'Add entry from History',
                  onPressed: () => openEntry(context, widget.app),
                  padding: const EdgeInsets.all(10),
                  child: Icon(CupertinoIcons.plus, color: p.accent, size: 22),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: CupertinoSearchTextField(
            placeholder: 'Search entries',
            placeholderStyle: textStyle(context, size: 15, color: p.secondary),
            style: textStyle(context, size: 15),
            decoration: BoxDecoration(
              color: p.surface,
              border: p.border,
              borderRadius: BorderRadius.circular(p.controlCorner(9)),
            ),
            itemColor: p.secondary,
            onChanged: (value) => changeFilter(() => query = value),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final choice in [null, ...EntryKind.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Press(
                      onPressed: () => changeFilter(() => kind = choice),
                      color: kind == choice ? p.tint : null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      radius: p.controlCorner(12),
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
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
          child: Press(
            key: const ValueKey('history-filters'),
            label: appliedFilters.isEmpty
                ? 'Filters'
                : 'Filters: ${appliedFilters.join(', ')}',
            onPressed: chooseHistoryFilters,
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
        Expanded(
          child: entries.isEmpty
              ? SingleChildScrollView(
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
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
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
                              EntryRow(
                                entry: e,
                                ledger: l,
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
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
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

  Widget _adventureJournal(
    BuildContext context, {
    required Ledger ledger,
    required List<Entry> entries,
    required List<Entry> pageEntries,
    required int start,
    required int shownPage,
    required int lastPage,
    required List<String> appliedFilters,
  }) {
    final p = Palette.of(context);
    final groups = <(String, List<Entry>)>[];
    for (final entry in pageEntries) {
      if (groups.isEmpty || groups.last.$1 != entry.date) {
        groups.add((entry.date, <Entry>[entry]));
      } else {
        groups.last.$2.add(entry);
      }
    }
    return Column(
      key: const ValueKey('adventure-journal'),
      children: [
        AdventureSectionHeader(
          title: 'History',
          eyebrow: 'JOURNAL',
          subtitle: appliedFilters.isEmpty
              ? '${ledger.active.length} entries · grouped by date'
              : '${entries.length} of ${ledger.active.length} entries match',
          asset: 'assets/adventure/pixel_entry.png',
          trailing: Press(
            label: 'Add entry from History',
            onPressed: () => openEntry(context, widget.app),
            color: p.accent,
            padding: const EdgeInsets.all(8),
            child: Icon(CupertinoIcons.add, color: p.surface, size: 20),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: PixelFrame(
            fillColor: p.surface,
            child: CupertinoSearchTextField(
              placeholder: 'Find a note, wallet or amount',
              placeholderStyle: textStyle(
                context,
                size: 14,
                color: p.secondary,
              ),
              style: textStyle(context, size: 15),
              decoration: BoxDecoration(color: p.surface),
              itemColor: p.accent,
              onChanged: (value) => changeFilter(() => query = value),
            ),
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            children: [
              for (final choice in [null, ...EntryKind.values])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: PixelFrame(
                    fillColor: kind == choice ? p.accent : p.surface,
                    child: Press(
                      label:
                          '${choice == null ? 'All' : switch (choice) {
                                  EntryKind.expense => 'Expenses',
                                  EntryKind.income => 'Income',
                                  EntryKind.transfer => 'Transfers',
                                }} filter${kind == choice ? ', selected' : ''}',
                      onPressed: () => changeFilter(() => kind = choice),
                      color: kind == choice ? p.accent : p.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 3,
                      ),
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
                          size: 12,
                          weight: FontWeight.w700,
                          color: kind == choice ? p.surface : p.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PixelFrame(
                  fillColor: p.surface,
                  child: Press(
                    key: const ValueKey('history-filters'),
                    label: appliedFilters.isEmpty
                        ? 'Filter by date, category or wallet'
                        : 'Filters: ${appliedFilters.join(', ')}',
                    onPressed: chooseHistoryFilters,
                    color: p.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 3,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          CupertinoIcons.slider_horizontal_3,
                          size: 16,
                          color: p.accent,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          appliedFilters.isEmpty
                              ? 'Filter'
                              : appliedFilters.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textStyle(
                            context,
                            size: 12,
                            weight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: groups.isEmpty
              ? SingleChildScrollView(
                  child: QuietMessage(
                    ledger.active.isEmpty
                        ? 'The journal is empty'
                        : 'No matching entries',
                    ledger.active.isEmpty
                        ? 'Recorded entries will be collected here by date.'
                        : 'Change a filter or search another term.',
                    icon: CupertinoIcons.book,
                    action: ledger.active.isEmpty
                        ? PrimaryButton(
                            'Record an entry',
                            onPressed: () => openEntry(context, widget.app),
                          )
                        : null,
                  ),
                )
              : ListView.builder(
                  controller: historyScroll,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  itemCount: groups.length,
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    final date = group.$1;
                    final today = date == dayKey(widget.app.clock());
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PixelFrame(
                        fillColor: p.surface,
                        padding: const EdgeInsets.all(3),
                        child: Column(
                          children: [
                            Container(
                              color: p.ink,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.calendar,
                                    color: p.pixelGold,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      today ? 'TODAY' : shortDate(date),
                                      style: textStyle(
                                        context,
                                        size: 12,
                                        weight: FontWeight.w800,
                                        color: p.surface,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${group.$2.length} ${group.$2.length == 1 ? 'entry' : 'entries'}',
                                    style: textStyle(
                                      context,
                                      size: 11,
                                      color: p.pixelGold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            for (var i = 0; i < group.$2.length; i++) ...[
                              EntryRow(
                                entry: group.$2[i],
                                ledger: ledger,
                                onTap: () {
                                  final entry = group.$2[i];
                                  pushPocket<void>(
                                    context,
                                    entry.loanId == null
                                        ? EntryDetailPage(
                                            app: widget.app,
                                            id: entry.id,
                                          )
                                        : LoanDetailPage(
                                            app: widget.app,
                                            id: entry.loanId!,
                                          ),
                                  );
                                },
                              ),
                              if (i < group.$2.length - 1)
                                const Padding(
                                  padding: EdgeInsets.only(left: 70),
                                  child: Rule(),
                                ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (entries.length > pageSize)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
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
    final key = monthKey(month);
    final spent = l.total(EntryKind.expense, month: key);
    final budget = l.budgets[key] ?? 0;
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
    if (p.adventure) {
      return _adventurePlan(
        context,
        p: p,
        key: key,
        spent: spent,
        budget: budget,
        categories: categories,
      );
    }
    return ListView(
      key: const ValueKey('plan-scroll'),
      padding: EdgeInsets.zero,
      children: [
        if (p.adventure)
          AdventureSectionHeader(
            title: 'Plan',
            eyebrow: 'MONTHLY BUDGET',
            subtitle: 'Set a clear limit and follow bill progress.',
            asset: 'assets/adventure/pixel_bills.png',
          )
        else
          const PageHeading(
            'Plan',
            subtitle: 'A simple limit. A clearer month.',
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Press(
                    label: 'Previous month',
                    onPressed: month.year > 1900 || month.month > 1
                        ? () => setState(
                            () => month = DateTime(month.year, month.month - 1),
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
                    child: Text(
                      '${monthNames[month.month - 1]} ${month.year}',
                      textAlign: TextAlign.center,
                      style: textStyle(
                        context,
                        size: 17,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Press(
                    label: 'Next month',
                    onPressed: month.year < 2200 || month.month < 12
                        ? () => setState(
                            () => month = DateTime(month.year, month.month + 1),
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
              const SizedBox(height: 16),
              Surface(
                key: const ValueKey('plan-spending-card'),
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
                      const SizedBox(height: 12),
                    ],
                    SecondaryButton(
                      budget > 0 ? 'Edit budget' : 'Set a monthly budget',
                      icon: CupertinoIcons.slider_horizontal_3,
                      onPressed: widget.app.busy ? null : edit,
                    ),
                  ],
                ),
              ),
              if (p.adventure) ...[
                const SizedBox(height: 14),
                AdventureBillsProgress(ledger: l),
              ],
              ErrorLine(error),
              const SizedBox(height: 24),
              Text(
                'Where it went',
                style: textStyle(context, size: 19, weight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              if (categories.isEmpty)
                const QuietMessage(
                  'Room to begin',
                  'Recorded expenses will appear here by category.',
                  icon: CupertinoIcons.chart_bar,
                )
              else
                Surface(
                  key: const ValueKey('plan-category-card'),
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < categories.length; i++)
                        GroupRow(
                          categories[i].$1.name,
                          icon: categoryIcon(categories[i].$1.icon),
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

  Widget _adventurePlan(
    BuildContext context, {
    required Palette p,
    required String key,
    required int spent,
    required int budget,
    required List<(Category, int)> categories,
  }) {
    final ledger = widget.app.ledger;
    final monthLabel = '${monthNames[month.month - 1]} ${month.year}';
    final remaining = budget - spent;
    return ListView(
      key: const ValueKey('adventure-plan-dashboard'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
      children: [
        AdventureSectionHeader(
          title: 'Plan',
          eyebrow: 'MONTHLY GOAL BOARD',
          subtitle: 'Budget target and fixed-term bill progress',
          asset: 'assets/adventure/pixel_bills.png',
        ),
        PixelFrame(
          fillColor: p.ink,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            children: [
              Press(
                label: 'Previous month',
                onPressed: month.year > 1900 || month.month > 1
                    ? () => setState(
                        () => month = DateTime(month.year, month.month - 1),
                      )
                    : null,
                color: p.ink,
                padding: const EdgeInsets.all(10),
                child: Icon(CupertinoIcons.chevron_left, color: p.pixelGold),
              ),
              Expanded(
                child: Text(
                  monthLabel,
                  textAlign: TextAlign.center,
                  style: textStyle(
                    context,
                    size: 16,
                    weight: FontWeight.w800,
                    color: p.surface,
                  ),
                ),
              ),
              Press(
                label: 'Next month',
                onPressed: month.year < 2200 || month.month < 12
                    ? () => setState(
                        () => month = DateTime(month.year, month.month + 1),
                      )
                    : null,
                color: p.ink,
                padding: const EdgeInsets.all(10),
                child: Icon(CupertinoIcons.chevron_right, color: p.pixelGold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        PixelFrame(
          key: const ValueKey('plan-spending-card'),
          fillColor: p.ink,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SPENT THIS MONTH',
                          style: textStyle(
                            context,
                            size: 10,
                            weight: FontWeight.w800,
                            color: p.pixelGold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            money(spent),
                            style: textStyle(
                              context,
                              size: 31,
                              weight: FontWeight.w800,
                              color: p.surface,
                              tabular: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Image.asset(
                    'assets/adventure/pixel_bills.png',
                    width: 54,
                    height: 54,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      budget == 0
                          ? 'NO LIMIT SET'
                          : remaining >= 0
                          ? '${money(remaining)} LEFT OF ${money(budget)}'
                          : '${money(-remaining)} OVER ${money(budget)}',
                      style: textStyle(
                        context,
                        size: 11,
                        weight: FontWeight.w800,
                        color: remaining < 0 ? p.danger : p.surface,
                      ),
                    ),
                  ),
                  Press(
                    key: const ValueKey('adventure-edit-budget'),
                    label: budget > 0
                        ? 'Edit monthly budget'
                        : 'Set monthly budget',
                    onPressed: widget.app.busy ? null : edit,
                    color: p.pixelGold,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: Text(
                      budget > 0 ? 'EDIT' : 'SET GOAL',
                      style: textStyle(
                        context,
                        size: 10,
                        weight: FontWeight.w900,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
              if (budget > 0) ...[
                const SizedBox(height: 11),
                BudgetBar(
                  spent: spent,
                  budget: budget,
                  trackColor: p.secondary.withValues(alpha: .42),
                  fillColor: spent > budget ? p.danger : p.pixelGold,
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 7),
                ErrorLine(error),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        PixelFrame(
          fillColor: p.surface,
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'FIXED-TERM BILLS',
                      style: textStyle(
                        context,
                        size: 12,
                        weight: FontWeight.w900,
                        color: p.ink,
                      ),
                    ),
                  ),
                  Text(
                    '${ledger.bills.where((bill) => !bill.deleted && bill.paymentCount != null).length} TRACKED',
                    style: textStyle(
                      context,
                      size: 9,
                      weight: FontWeight.w800,
                      color: p.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              AdventureBillsProgress(ledger: ledger),
              if (!ledger.bills.any(
                (bill) => !bill.deleted && bill.paymentCount != null,
              ))
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Text(
                    'Fixed-term payment progress will appear here.',
                    style: textStyle(context, size: 12, color: p.secondary),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        PixelFrame(
          key: const ValueKey('plan-category-card'),
          fillColor: p.surface,
          child: Column(
            children: [
              Press(
                key: const ValueKey('adventure-plan-breakdown-toggle'),
                label: breakdownExpanded
                    ? 'Hide expense breakdown'
                    : 'Show expense breakdown',
                onPressed: () =>
                    setState(() => breakdownExpanded = !breakdownExpanded),
                color: p.surface,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    Icon(CupertinoIcons.chart_pie, color: p.accent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Expense breakdown',
                        style: textStyle(
                          context,
                          size: 14,
                          weight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '${categories.length} categories',
                      style: textStyle(context, size: 11, color: p.secondary),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      breakdownExpanded
                          ? CupertinoIcons.chevron_up
                          : CupertinoIcons.chevron_down,
                      size: 15,
                      color: p.accent,
                    ),
                  ],
                ),
              ),
              if (breakdownExpanded)
                if (categories.isEmpty)
                  const QuietMessage(
                    'No expenses yet',
                    'Recorded expenses will appear by category.',
                    icon: CupertinoIcons.chart_bar,
                  )
                else
                  for (var i = 0; i < categories.length; i++)
                    GroupRow(
                      categories[i].$1.name,
                      icon: categoryIcon(categories[i].$1.icon),
                      trailing: Text(
                        money(categories[i].$2),
                        style: textStyle(
                          context,
                          size: 14,
                          weight: FontWeight.w700,
                          tabular: true,
                        ),
                      ),
                      last: i == categories.length - 1,
                    ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 9, 4, 0),
          child: Text(
            'Only expenses count toward the goal. Income and transfers stay separate.',
            style: textStyle(context, size: 11, color: p.surface),
          ),
        ),
      ],
    );
  }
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
                      : categoryColor(context, category?.icon),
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
                  final summary = Row(
                    children: [
                      Expanded(
                        child: Text(
                          wallet.label,
                          style: textStyle(
                            context,
                            size: 20,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          money(calc.balance),
                          style: textStyle(
                            context,
                            size: 24,
                            weight: FontWeight.w600,
                            tabular: true,
                          ),
                        ),
                      ),
                      if (!isScoped) ...[
                        const SizedBox(width: 6),
                        Icon(
                          CupertinoIcons.chevron_right,
                          size: 16,
                          color: p.secondary,
                        ),
                      ],
                    ],
                  );
                  final summaryHeader = isScoped
                      ? Padding(
                          padding: const EdgeInsets.all(18),
                          child: summary,
                        )
                      : Press(
                          key: ValueKey('wallet-open-manage-${wallet.id}'),
                          label: 'Manage ${wallet.label}',
                          radius: 0,
                          padding: const EdgeInsets.all(18),
                          onPressed: () => pushPocket<void>(
                            context,
                            WalletsPage(app: widget.app, wallet: wallet),
                          ),
                          child: summary,
                        );
                  return Surface(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        summaryHeader,
                        const Rule(),
                        GroupRow(
                          'Wallet settings',
                          subtitle: wallet.archived
                              ? 'Archived · history is kept'
                              : 'Name, icon, color and quick entry',
                          icon: walletIcon(wallet.icon),
                          onTap: () => pushPocket<void>(
                            context,
                            WalletEditorPage(app: widget.app, wallet: wallet),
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
                            style: textStyle(context, size: 14, tabular: true),
                          ),
                          onTap: widget.app.busy ? null : () => opening(wallet),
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
                            style: textStyle(context, size: 14, tabular: true),
                          ),
                        ),
                        GroupRow(
                          'Transfers in',
                          trailing: Text(
                            '+${money(calc.incoming)}',
                            style: textStyle(context, size: 14, tabular: true),
                          ),
                        ),
                        GroupRow(
                          'Transfers out',
                          trailing: Text(
                            '−${money(calc.outgoing)}',
                            style: textStyle(context, size: 14, tabular: true),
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
                  );
                },
              ),
              const SizedBox(height: 18),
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
                                    color: categoryColor(
                                      context,
                                      category.icon,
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
                                      color: categoryColor(
                                        context,
                                        category.icon,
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

  Future<void> restore() async {
    if (fileBusy) return;
    setState(() {
      fileBusy = true;
      error = null;
    });
    try {
      final bridge = widget.app.bridge;
      if (bridge == null) {
        throw const LedgerException(
          'Backup restore is available in the Android app.',
        );
      }
      final text = await bridge.pickBackup();
      if (text == null || !mounted) return;
      final imported = Ledger.decode(text);
      final preview = previewRestore(widget.app.ledger, imported);
      final approved = await confirm(
        context,
        title: 'Restore this backup?',
        message:
            '${preview.added} entries to add. ${preview.skipped} already present.\n${preview.ledger.wallets.map((w) => '${w.label}: ${money(preview.ledger.calculate(w).balance)}').join(' · ')}\nImported allowance schedules are paused for review.\nChanged entries are never overwritten. A local recovery copy will be kept.',
        action: 'Restore backup',
      );
      if (approved) {
        await widget.app.restore(preview);
        if (mounted) setState(() => error = widget.app.storageError);
      }
    } on LedgerException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not read that file. Choose a valid Ponpon JSON backup.',
        );
      }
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
                    icon: CupertinoIcons.calendar,
                    onTap: () =>
                        pushPocket<void>(context, AllowancePage(app: app)),
                  ),
                  GroupRow(
                    'Upcoming bills',
                    subtitle: 'Due dates, reminders and recorded payments',
                    icon: CupertinoIcons.calendar,
                    onTap: () => pushPocket<void>(context, BillsPage(app: app)),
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
              child: GroupRow(
                'Visual style',
                subtitle: visualStyleName(prefs.visualStyle),
                icon: CupertinoIcons.paintbrush,
                last: true,
                onTap: () =>
                    pushPocket<void>(context, VisualStylePage(app: app)),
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
                        if (prefs.visualStyle == VisualStyle.midnight) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Midnight uses dark appearance. Your previous choice is kept.',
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
                                prefs.visualStyle == VisualStyle.midnight
                                ? 'dark'
                                : prefs.theme,
                            disabledChildren:
                                prefs.visualStyle == VisualStyle.midnight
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
                          : (value) =>
                                app.preferences(prefs.copy(haptics: value)),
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
                          : (value) => app.preferences(
                              prefs.copy(reduceMotion: value),
                            ),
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
                          : (value) => app.preferences(
                              prefs.copy(privatePreview: value),
                            ),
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
                          : null,
                      icon: categoryIcon(managedCategories[i].icon),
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
