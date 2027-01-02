import 'dart:async';

import 'package:flutter/cupertino.dart';

import '../app_controller.dart';
import '../domain/ledger.dart';
import '../domain/transfer_preview.dart';
import 'design.dart';
import 'screens.dart' show DirectEntryButtonsPage, WalletsPage;
import 'wallet_card.dart';

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.controller});
  final AppController controller;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  AppController get app => widget.controller;
  Draft get draft => app.draft!;
  List<Wallet> get selectableWallets {
    final old = app.ledger.entry(draft.editingId ?? '');
    return [
      ...app.ledger.availableWallets,
      if (old != null)
        for (final w in app.ledger.wallets.where(
          (w) => w.archived && (w == old.wallet || w == old.toWallet),
        ))
          w,
    ];
  }

  bool submitting = false;
  final selectedCategoryKey = GlobalKey();
  String? pendingOp;
  String pendingOperand = '';

  bool _evaluatePending({bool allowZero = true}) {
    final op = pendingOp;
    if (op == null) return true;
    final lhs = draft.amount.isEmpty
        ? 0
        : parseMoney(draft.amount, allowZero: true);
    final rhs = pendingOperand.isEmpty
        ? 0
        : parseMoney(pendingOperand, allowZero: true);
    final result = op == '+' ? lhs + rhs : lhs - rhs;
    if (result < 0 || result > maxCentavos) {
      setState(() {
        app.draftError = result < 0
            ? 'Amount must be greater than zero.'
            : 'Amount is too large.';
      });
      return false;
    }
    setState(() {
      draft.amount = result == 0 ? (allowZero ? '' : '0') : moneyInput(result);
      pendingOp = null;
      pendingOperand = '';
      app.draftError = null;
    });
    app.updateDraft();
    return true;
  }

  void _quickAdd(int centavosToAdd) {
    if (app.busy || submitting || app.draft == null) return;
    if (!_evaluatePending()) return;
    final current = draft.amount.isEmpty
        ? 0
        : parseMoney(draft.amount, allowZero: true);
    final next = (current + centavosToAdd).clamp(0, maxCentavos);
    change(() => draft.amount = moneyInput(next));
    unawaited(app.selectionHapticIfEnabled());
  }

  void showSelectedCategory() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = selectedCategoryKey.currentContext;
      if (mounted && context != null) {
        // Reveal the selected chip only within its horizontal category strip.
        // Scrolling ancestor pages would move the landscape header off screen.
        Scrollable.of(context).position.ensureVisible(
          context.findRenderObject()!,
          duration: Duration.zero,
          alignment: .5,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    app.entryVisible = true;
    showSelectedCategory();
  }

  @override
  void dispose() {
    app.entryVisible = false;
    super.dispose();
  }

  void change(VoidCallback update) {
    if (app.busy || submitting || app.draft == null) return;
    setState(() {
      update();
      app.storageError = null;
    });
    app.updateDraft();
    showSelectedCategory();
  }

  void digit(String key) {
    if (app.busy || submitting || app.draft == null) return;
    if (key == '+' || key == '−') {
      if (pendingOp != null && pendingOperand.isNotEmpty) {
        if (!_evaluatePending()) return;
      }
      change(() {
        if (draft.amount.isEmpty) draft.amount = '0';
        pendingOp = key;
        app.draftError = null;
      });
      unawaited(app.selectionHapticIfEnabled());
      return;
    }
    if (key == '=') {
      if (pendingOp == null) return;
      _evaluatePending();
      unawaited(app.selectionHapticIfEnabled());
      return;
    }
    if (pendingOp != null) {
      if (key == '⌫' && pendingOperand.isEmpty) {
        change(() {
          pendingOp = null;
          app.draftError = null;
        });
        unawaited(app.hapticIfEnabled());
        return;
      }
      final parts = pendingOperand.split('.');
      final canAppendDigit =
          key.length == 1 &&
          '0123456789'.contains(key) &&
          !(parts.length == 2 && parts[1].length >= 2 ||
              parts.length == 1 && parts[0].length >= 9);
      final nextOperand = switch (key) {
        '⌫' => pendingOperand.substring(0, pendingOperand.length - 1),
        '.' => pendingOperand.contains('.')
            ? null
            : '${pendingOperand.isEmpty ? '0' : pendingOperand}.',
        _ when canAppendDigit =>
          pendingOperand == '0' ? key : '$pendingOperand$key',
        _ => null,
      };
      if (nextOperand == null) return;
      setState(() {
        pendingOperand = nextOperand;
        app.draftError = null;
      });
      unawaited(app.hapticIfEnabled());
      return;
    }
    final amount = draft.amount;
    final parts = amount.split('.');
    final canAppendDigit =
        key.length == 1 &&
        '0123456789'.contains(key) &&
        !(parts.length == 2 && parts[1].length >= 2 ||
            parts.length == 1 && parts[0].length >= 9);
    final nextAmount = switch (key) {
      '⌫' => amount.isEmpty ? null : amount.substring(0, amount.length - 1),
      '.' => amount.contains('.') ? null : '${amount.isEmpty ? '0' : amount}.',
      _ when canAppendDigit => amount == '0' ? key : '$amount$key',
      _ => null,
    };
    if (nextAmount == null) return;
    change(() => draft.amount = nextAmount);
    unawaited(app.hapticIfEnabled());
  }

  Future<void> save(Wallet wallet) async {
    if (submitting || app.busy) return;
    if (pendingOp != null && !_evaluatePending(allowZero: false)) return;
    setState(() => submitting = true);
    final result = await app.saveDraft(wallet);
    if (!mounted) return;
    if (result) {
      Navigator.of(context).pop();
    } else {
      setState(() => submitting = false);
    }
  }

  Future<void> chooseDate() async {
    var date = localDay(draft.date);
    final now = app.clock();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    await showPocketSheet<void>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Entry date',
        height: 390,
        action: Press(
          onPressed: () {
            change(() => draft.date = dayKey(date));
            Navigator.pop(ctx);
          },
          child: Text(
            'Done',
            style: textStyle(
              ctx,
              color: Palette.of(ctx).accent,
              weight: FontWeight.w600,
            ),
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Press(
                      key: const ValueKey('entry-date-today'),
                      color: Palette.of(ctx).tint,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      onPressed: () {
                        change(() => draft.date = dayKey(now));
                        Navigator.pop(ctx);
                      },
                      child: Text(
                        'Today',
                        style: textStyle(
                          ctx,
                          size: 14,
                          weight: FontWeight.w600,
                          color: Palette.of(ctx).accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Press(
                      key: const ValueKey('entry-date-yesterday'),
                      color: Palette.of(ctx).surface,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      onPressed: () {
                        change(() => draft.date = dayKey(yesterday));
                        Navigator.pop(ctx);
                      },
                      child: Text(
                        'Yesterday',
                        style: textStyle(
                          ctx,
                          size: 14,
                          weight: FontWeight.w600,
                          color: Palette.of(ctx).accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: date.isAfter(now) ? now : date,
                minimumDate: DateTime(1900),
                maximumDate: DateTime(now.year, now.month, now.day, 23, 59),
                onDateTimeChanged: (value) => date = value,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> chooseTransferWallet({required bool source}) async {
    final wallet = await chooseWallet(
      context,
      selectableWallets,
      title: source ? 'Transfer from' : 'Transfer to',
    );
    if (wallet == null || !mounted) return;
    change(() {
      if (source) {
        draft.from = wallet;
      } else {
        draft.to = wallet;
      }
    });
  }

  Future<void> chooseRepeatWallet() async {
    final wallet = await chooseWallet(
      context,
      app.ledger.availableWallets,
      title: entryAction(draft.kind),
    );
    if (wallet == null || !mounted) return;
    change(() {
      draft.preferredWallet = app.ledger.availableWallets
          .where((candidate) => candidate == wallet)
          .firstOrNull;
    });
  }

  void reverseTransfer() => change(() {
    final from = draft.from;
    draft.from = draft.to;
    draft.to = from;
  });

  Future<void> chooseCategory() async {
    final categories = app.ledger.categoriesFor(draft.kind);
    final chosen = await showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Choose a category',
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < categories.length; i++)
                    Builder(
                      builder: (ctx) {
                        final c = categories[i];
                        return GroupRow(
                          c.name,
                          icon: categoryIcon(c.icon),
                          iconColor: categoryDisplayColor(ctx, c),
                          last: i == categories.length - 1,
                          selected: c.id == draft.categoryId,
                          onTap: () => Navigator.pop(ctx, c.id),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) {
      change(() {
        draft.categoryId = chosen;
        if (draft.repeatEntry) draft.repeatCategoryExplicit = true;
      });
    }
  }

  Future<void> note() async {
    final original = draft.note;
    final result = await textPrompt(
      context,
      title: 'A note, if you need it',
      value: original,
      hint: 'What was this for?',
      maxLength: 500,
      onChanged: (value) => change(() => draft.note = value),
    );
    if (mounted && app.draft != null) {
      change(() => draft.note = result?.trim() ?? original);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) {
      if (app.draft == null) {
        return CupertinoPageScaffold(
          child: Center(
            child: CupertinoActivityIndicator(
              color: Palette.of(context).accent,
            ),
          ),
        );
      }
      final p = Palette.of(context);
      final isTransfer = draft.kind == EntryKind.transfer;
      final transferPreview = isTransfer
          ? previewTransfer(
              app.ledger,
              source: draft.from,
              destination: draft.to,
              amount: draft.amount,
              editingId: draft.editingId,
            )
          : null;
      final categories = app.ledger.categoriesFor(draft.kind);
      final repeatWallet = draft.repeatEntry && !isTransfer
          ? app.ledger.availableWallets
                .where((wallet) => wallet == draft.preferredWallet)
                .firstOrNull
          : null;
      final quickCategories = categories;
      final chosen = categories
          .where((c) => c.id == draft.categoryId)
          .firstOrNull;
      final isToday = draft.date == dayKey(app.clock().toLocal());
      return CupertinoPageScaffold(
        backgroundColor: p.background,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    MediaQuery.sizeOf(context).width >
                        MediaQuery.sizeOf(context).height
                    ? 920
                    : 520,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final small =
                      constraints.maxHeight < 680 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.25;
                  final compactKeypad =
                      small ||
                      isTransfer ||
                      app.ledger.quickWallets.length == 4;
                  final landscape =
                      constraints.maxHeight < 480 &&
                      constraints.maxWidth >= 620;
                  final content = Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
                        child: Row(
                          children: [
                            Press(
                              onPressed: submitting
                                  ? null
                                  : () => Navigator.pop(context),
                              label: 'Close entry, keep unfinished amount',
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Icon(
                                CupertinoIcons.xmark_circle_fill,
                                color: p.secondary,
                                size: 27,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                draft.editingId == null
                                    ? 'New entry'
                                    : 'Edit entry',
                                textAlign: TextAlign.center,
                                style: textStyle(
                                  context,
                                  size: 17,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Press(
                              label: draft.note.isEmpty
                                  ? 'Add a note'
                                  : 'Edit note',
                              onPressed: app.busy ? null : note,
                              padding: const EdgeInsets.all(12),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(
                                    CupertinoIcons.pencil,
                                    size: 21,
                                    color: p.accent,
                                  ),
                                  if (draft.note.trim().isNotEmpty)
                                    Positioned(
                                      right: -2,
                                      top: -2,
                                      child: Container(
                                        key: const ValueKey('entry-note-badge'),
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
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                        child: SizedBox(
                          width: double.infinity,
                          child: CupertinoSlidingSegmentedControl<EntryKind>(
                            proportionalWidth: true,
                            groupValue: draft.kind,
                            backgroundColor: p.premium
                                ? p.tint
                                : p.line.withValues(alpha: .55),
                            thumbColor: p.surface,
                            padding: const EdgeInsets.all(4),
                            onValueChanged: (value) {
                              if (!submitting && !app.busy && value != null) {
                                unawaited(app.selectionHapticIfEnabled());
                                change(() {
                                  pendingOp = null;
                                  pendingOperand = '';
                                  app.changeDraftKind(value);
                                });
                              }
                            },
                            disabledChildren:
                                app.ledger
                                        .entry(draft.editingId ?? '')
                                        ?.billId !=
                                    null
                                ? {EntryKind.income, EntryKind.transfer}
                                : const {},
                            children: {
                              for (final kind in EntryKind.values)
                                kind: SegmentLabel(
                                  switch (kind) {
                                    EntryKind.expense => 'Expense',
                                    EntryKind.income => 'Income',
                                    EntryKind.transfer => 'Transfer',
                                  },
                                  key: ValueKey('entry-kind-${kind.name}'),
                                ),
                            },
                          ),
                        ),
                      ),
                      Flexible(
                        fit: isTransfer ? FlexFit.loose : FlexFit.tight,
                        child: LayoutBuilder(
                          builder: (context, amountBounds) {
                            final mathButtons = <Widget>[
                              for (final (keyId, opLabel) in const [
                                ('key-math-plus', '+'),
                                ('key-math-minus', '−'),
                              ])
                                Press(
                                  key: ValueKey(keyId),
                                  label: opLabel == '+'
                                      ? 'Add amount'
                                      : 'Subtract amount',
                                  color: pendingOp == opLabel
                                      ? p.accent
                                      : p.tint,
                                  radius: 14,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: small ? 10 : 12,
                                    vertical: small ? 4 : 5,
                                  ),
                                  onPressed: submitting || app.busy
                                      ? null
                                      : () => digit(opLabel),
                                  child: Text(
                                    opLabel,
                                    style: textStyle(
                                      context,
                                      size: small ? 13 : 14,
                                      weight: FontWeight.w700,
                                      color: pendingOp == opLabel
                                          ? p.onAccent
                                          : p.accent,
                                    ),
                                  ),
                                ),
                              if (pendingOp != null)
                                Press(
                                  key: const ValueKey('key-math-equals'),
                                  label: 'Evaluate amount',
                                  color: p.accent,
                                  radius: 14,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: small ? 10 : 12,
                                    vertical: small ? 4 : 5,
                                  ),
                                  onPressed: submitting || app.busy
                                      ? null
                                      : () => digit('='),
                                  child: Text(
                                    '=',
                                    style: textStyle(
                                      context,
                                      size: small ? 13 : 14,
                                      weight: FontWeight.w700,
                                      color: p.onAccent,
                                    ),
                                  ),
                                ),
                            ];
                            return SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: isTransfer
                                      ? 0
                                      : amountBounds.maxHeight,
                                ),
                                child: Column(
                                  mainAxisAlignment: isTransfer
                                      ? MainAxisAlignment.start
                                      : MainAxisAlignment.center,
                                  children: [
                                    SizedBox(height: isTransfer ? 1 : 8),
                                    Semantics(
                                      label:
                                          'Amount in Philippine pesos, ${draft.amount.isEmpty ? 'zero' : draft.amount}',
                                      liveRegion: true,
                                      child: ExcludeSemantics(
                                        child: SizedBox(
                                          height: small
                                              ? (amountBounds.maxHeight - 58)
                                                    .clamp(24.0, 58.0)
                                              : isTransfer
                                              ? 58
                                              : 84,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              FittedBox(
                                                child: Text(
                                                  '₱',
                                                  style: textStyle(
                                                    context,
                                                    size: 29,
                                                    weight: FontWeight.w500,
                                                    color: p.premium
                                                        ? p.accent
                                                        : p.secondary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Flexible(
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    pendingOp != null
                                                        ? '${draft.amount.isEmpty ? '0' : draft.amount} $pendingOp $pendingOperand'
                                                        : draft.amount.isEmpty
                                                        ? '0'
                                                        : draft.amount,
                                                    key: const ValueKey(
                                                      'entry-amount-value',
                                                    ),
                                                    style: textStyle(
                                                      context,
                                                      size: isTransfer
                                                          ? small
                                                                ? 44
                                                                : 58
                                                          : small
                                                          ? 54
                                                          : 72,
                                                      weight: FontWeight.w500,
                                                      tabular: true,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Press(
                                            key: const ValueKey('entry-date'),
                                            onPressed: app.busy
                                                ? null
                                                : chooseDate,
                                            padding: EdgeInsets.symmetric(
                                              horizontal: small ? 10 : 14,
                                              vertical: isTransfer ? 4 : 10,
                                            ),
                                            label:
                                                'Edit date, ${shortDate(draft.date)}',
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  CupertinoIcons.calendar,
                                                  size: 16,
                                                  color: p.secondary,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  '${isToday ? 'Today, ' : ''}${shortDate(draft.date)}',
                                                  style: textStyle(
                                                    context,
                                                    size: 13,
                                                    color: p.secondary,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Icon(
                                                  CupertinoIcons.chevron_down,
                                                  size: 11,
                                                  color: p.secondary,
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (small &&
                                              !isTransfer &&
                                              !landscape) ...[
                                            const SizedBox(width: 4),
                                            for (final b in mathButtons) ...[
                                              b,
                                              const SizedBox(width: 4),
                                            ],
                                          ],
                                        ],
                                      ),
                                    ),
                                    AnimatedSwitcher(
                                      duration: Duration(
                                        milliseconds: MotionScope.of(context)
                                            ? 0
                                            : 170,
                                      ),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeOutCubic,
                                      child: transferPreview == null
                                          ? const SizedBox.shrink()
                                          : Padding(
                                              key: const ValueKey(
                                                'transfer-balances-panel',
                                              ),
                                              padding: const EdgeInsets.only(
                                                top: 1,
                                              ),
                                              child: _TransferBalances(
                                                preview: transferPreview,
                                                disabled:
                                                    submitting || app.busy,
                                                onChooseSource: () =>
                                                    chooseTransferWallet(
                                                      source: true,
                                                    ),
                                                onChooseDestination: () =>
                                                    chooseTransferWallet(
                                                      source: false,
                                                    ),
                                                onReverse: reverseTransfer,
                                                onTransferAll: () => change(() {
                                                  draft.amount = moneyInput(
                                                    transferPreview
                                                        .transferAllCentavos,
                                                  );
                                                }),
                                              ),
                                            ),
                                    ),
                                    if (!isTransfer && !landscape && !small) ...[
                                      const SizedBox(height: 2),
                                      Wrap(
                                        alignment: WrapAlignment.center,
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          ...mathButtons,
                                          for (final (cents, label) in const [
                                            (5000, '+50'),
                                            (10000, '+100'),
                                            (50000, '+500'),
                                          ])
                                              Press(
                                                key: ValueKey(
                                                  'quick-add-${cents ~/ 100}',
                                                ),
                                                label: 'Add $label pesos',
                                                color: p.surface,
                                                radius: 14,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 5,
                                                    ),
                                                onPressed:
                                                    submitting || app.busy
                                                    ? null
                                                    : () => _quickAdd(cents),
                                                child: Text(
                                                  label,
                                                  style: textStyle(
                                                    context,
                                                    size: 12,
                                                    weight: FontWeight.w600,
                                                    tabular: true,
                                                    color: p.secondary,
                                                  ),
                                                ),
                                              ),
                                        ],
                                      ),
                                    ],
                                    if (!small) const SizedBox(height: 2),
                                    if (!small && !isTransfer)
                                      Press(
                                        onPressed: app.busy ? null : note,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                          horizontal: 12,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              CupertinoIcons.pencil,
                                              color: p.secondary,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                draft.note.isEmpty
                                                    ? 'Add a note'
                                                    : draft.note,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: textStyle(
                                                  context,
                                                  size: 13,
                                                  color: p.secondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ErrorLine(
                                      app.storageError ?? app.draftError,
                                    ),
                                    if (draft.repeatEntry &&
                                        !isTransfer &&
                                        chosen == null)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          'Choose an active category before recording this repeat.',
                                          style: textStyle(
                                            context,
                                            size: 14,
                                            color: p.secondary,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 4,
                        ),
                        child: AnimatedSwitcher(
                          duration: Duration(
                            milliseconds: MotionScope.of(context) ? 0 : 170,
                          ),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          child: isTransfer
                              ? const SizedBox.shrink(
                                  key: ValueKey('category-strip-empty'),
                                )
                              : Row(
                                  key: ValueKey(
                                    'category-strip-${draft.kind.name}',
                                  ),
                                  children: [
                                    Expanded(
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: quickCategories
                                              .map(
                                                (c) => Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        right: 8,
                                                      ),
                                                  child: Press(
                                                    key:
                                                        c.id == draft.categoryId
                                                        ? selectedCategoryKey
                                                        : null,
                                                    onPressed: app.busy
                                                        ? null
                                                        : () {
                                                            unawaited(
                                                              app.selectionHapticIfEnabled(),
                                                            );
                                                            change(() {
                                                              draft.categoryId =
                                                                  c.id;
                                                              if (draft
                                                                  .repeatEntry) {
                                                                draft.repeatCategoryExplicit =
                                                                    true;
                                                              }
                                                            });
                                                          },
                                                  color:
                                                      c.id == draft.categoryId
                                                      ? categoryColor(
                                                          context,
                                                          c.icon,
                                                          colorOverride:
                                                              c.color,
                                                        ).withValues(alpha: .14)
                                                      : p.surface,
                                                  label:
                                                      '${c.name} category${c.id == draft.categoryId ? ', selected' : ''}',
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 12,
                                                        vertical: 12,
                                                      ),
                                                  radius: p.premium
                                                      ? 20
                                                      : p.controlCorner(14),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        categoryIcon(c.icon),
                                                        size: 18,
                                                        color: categoryColor(
                                                          context,
                                                          c.icon,
                                                          colorOverride:
                                                              c.color,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        c.name,
                                                        style: textStyle(
                                                          context,
                                                          size: 13,
                                                          weight:
                                                              FontWeight.w600,
                                                          color:
                                                              categoryDisplayColor(
                                                                context,
                                                                c,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ),
                                  ),
                                  Press(
                                    label: 'All categories',
                                    onPressed: app.busy ? null : chooseCategory,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 12,
                                    ),
                                    child: Icon(
                                      CupertinoIcons.ellipsis,
                                      color: p.accent,
                                    ),
                                  ),
                                ],
                              ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          compactKeypad ? 2 : 4,
                          24,
                          compactKeypad ? 6 : 8,
                        ),
                        child: Column(
                          children: [
                            for (final row in const [
                              ['1', '2', '3'],
                              ['4', '5', '6'],
                              ['7', '8', '9'],
                              ['.', '0', '⌫'],
                            ])
                              Row(
                                children: row
                                    .map(
                                      (key) => Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.all(
                                            compactKeypad ? 3 : 4,
                                          ),
                                          child: Press(
                                            key: ValueKey('key-$key'),
                                            onPressed: submitting || app.busy
                                                ? null
                                                : () => digit(key),
                                            padding: EdgeInsets.symmetric(
                                              vertical: compactKeypad ? 0 : 12,
                                            ),
                                            radius: p.premium
                                                ? 22
                                                : p.style ==
                                                      VisualStyle.original
                                                ? 18
                                                : p.controlRadius,
                                            color: p.premium && key == '⌫'
                                                ? p.tint
                                                : p.surface,
                                            label: key == '⌫'
                                                ? 'Delete last digit'
                                                : key == '.'
                                                ? 'Decimal point'
                                                : 'Digit $key',
                                            child: key == '⌫'
                                                ? Icon(
                                                    CupertinoIcons.delete_left,
                                                    size: 24,
                                                    color: p.premium
                                                        ? p.accent
                                                        : p.ink,
                                                  )
                                                : Text(
                                                    key,
                                                    style: textStyle(
                                                      context,
                                                      size: compactKeypad
                                                          ? 24
                                                          : 30,
                                                      weight: p.premium
                                                          ? FontWeight.w500
                                                          : FontWeight.w400,
                                                      tabular: true,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(24, 0, 24, small ? 6 : 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isTransfer && selectableWallets.length < 2)
                              PrimaryButton(
                                'Add or restore wallets',
                                onPressed: app.busy
                                    ? null
                                    : () => pushPocket<void>(
                                        context,
                                        WalletsPage(app: app),
                                      ),
                              )
                            else if (isTransfer)
                              Semantics(
                                label: transferPreview?.canTransfer == true
                                    ? 'Transfer ${money(transferPreview!.centavos!)} from ${app.ledger.wallet(draft.from)?.label ?? "From"} to ${app.ledger.wallet(draft.to)?.label ?? "To"}'
                                    : null,
                                child: PrimaryButton(
                                  key: const ValueKey('transfer-save-action'),
                                  transferPreview?.canTransfer == true
                                      ? 'Transfer ${money(transferPreview!.centavos!)}'
                                      : transferPreview?.error != null
                                      ? transferPreview!.error!.startsWith(
                                              'Not enough',
                                            )
                                            ? 'Not enough available'
                                            : 'Check transfer details'
                                      : 'Enter transfer amount',
                                  icon: CupertinoIcons.arrow_right_arrow_left,
                                  onPressed:
                                      submitting ||
                                          app.busy ||
                                          transferPreview?.canTransfer != true
                                      ? null
                                      : () => save(draft.from),
                                ),
                              )
                            else if (draft.repeatEntry)
                              if (app.ledger.availableWallets.isEmpty)
                                PrimaryButton(
                                  'Add or restore a wallet',
                                  icon: CupertinoIcons.add,
                                  onPressed: app.busy
                                      ? null
                                      : () => pushPocket<void>(
                                          context,
                                          WalletsPage(app: app),
                                        ),
                                )
                              else
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SecondaryButton(
                                      key: const ValueKey(
                                        'repeat-select-wallet',
                                      ),
                                      repeatWallet == null
                                          ? 'Choose an active wallet'
                                          : '${entryAction(draft.kind)} ${repeatWallet.label} · Change',
                                      icon: CupertinoIcons.square_grid_2x2,
                                      onPressed: submitting || app.busy
                                          ? null
                                          : chooseRepeatWallet,
                                    ),
                                    const SizedBox(height: 8),
                                    PrimaryButton(
                                      key: const ValueKey('repeat-save-entry'),
                                      repeatWallet == null
                                          ? 'Choose a wallet to continue'
                                          : 'Record ${draft.kind.name} in ${repeatWallet.label}',
                                      icon: CupertinoIcons.check_mark,
                                      onPressed:
                                          submitting ||
                                              app.busy ||
                                              repeatWallet == null
                                          ? null
                                          : () => save(repeatWallet),
                                    ),
                                  ],
                                )
                            else
                              _DirectWalletActions(
                                key: ValueKey(
                                  app.ledger.preferences.quickWallets.join(','),
                                ),
                                app: app,
                                kind: draft.kind,
                                compact: small,
                                landscape: landscape,
                                wallets: selectableWallets,
                                disabled: submitting || app.busy,
                                onSave: save,
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                  if (constraints.maxHeight < 480 &&
                      constraints.maxWidth >= 620) {
                    // Two working columns keep typing and final wallet actions
                    // in the first landscape viewport, with full touch targets.
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Column(
                            children: content.children.take(4).toList(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Container(width: .5, color: p.line),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: content.children.skip(4).toList(),
                          ),
                        ),
                      ],
                    );
                  }
                  final enlarged =
                      MediaQuery.textScalerOf(context).scale(1) > 1.25;
                  final transferScroll =
                      isTransfer && (enlarged || constraints.maxWidth < 360);
                  final contentHeight = transferScroll
                      ? enlarged
                            ? 1120.0
                            : 950.0
                      : enlarged
                      ? 700.0
                      : 680.0;
                  final needsScroll =
                      transferScroll ||
                      constraints.maxHeight < 480 ||
                      constraints.maxHeight < 640 &&
                          (enlarged ||
                              app.ledger.quickWallets.length > 2 ||
                              app.ledger.quickWallets.any(
                                (w) => w.label.length > 18,
                              ));
                  return needsScroll
                      ? SingleChildScrollView(
                          child: SizedBox(
                            height: contentHeight,
                            child: content,
                          ),
                        )
                      : content;
                },
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SaveWallet extends StatelessWidget {
  const _SaveWallet({
    required this.wallet,
    required this.kind,
    required this.showIcon,
    required this.compact,
    this.navigationHint,
    this.onPressed,
  });
  final Wallet wallet;
  final EntryKind kind;
  final bool showIcon, compact;
  final String? navigationHint;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final preset = p.premium
        ? walletCardPreset(resolveWalletCardStyle(wallet))
        : null;
    final foreground = preset != null
        ? preset.foreground
        : p.dark
        ? p.background
        : const Color(0xFFFFFFFF);
    return Press(
      key: ValueKey('save-${wallet.name}'),
      label: '${entryAction(kind)} ${wallet.label}',
      color: preset != null ? preset.gradient[1] : walletColor(context, wallet),
      onPressed: onPressed,
      radius: p.premium ? 18 : null,
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: compact ? 6 : 12,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            navigationHint ?? entryAction(kind),
            style: textStyle(
              context,
              size: 12,
              weight: FontWeight.w500,
              color: foreground,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (showIcon) ...[
                Icon(walletIcon(wallet.icon), color: foreground, size: 19),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  wallet.label,
                  textAlign: TextAlign.center,
                  style: textStyle(
                    context,
                    size: 17,
                    weight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DirectWalletActions extends StatefulWidget {
  const _DirectWalletActions({
    super.key,
    required this.app,
    required this.kind,
    required this.compact,
    required this.landscape,
    required this.wallets,
    required this.disabled,
    required this.onSave,
  });
  final AppController app;
  final EntryKind kind;
  final bool compact, landscape;
  final List<Wallet> wallets;
  final bool disabled;
  final Future<void> Function(Wallet) onSave;
  @override
  State<_DirectWalletActions> createState() => _DirectWalletActionsState();
}

class _DirectWalletActionsState extends State<_DirectWalletActions> {
  final rail = ScrollController();
  int first = 0;
  bool atStart = true, atEnd = false;
  double extent = 1;
  int step = 1;
  @override
  void dispose() {
    rail.dispose();
    super.dispose();
  }

  Future<void> picker() async {
    final selected = await chooseWallet(
      context,
      widget.wallets,
      title: entryAction(widget.kind),
      manageButtons: () {
        if (mounted) {
          pushPocket<void>(context, DirectEntryButtonsPage(app: widget.app));
        }
      },
    );
    if (selected != null && mounted) await widget.onSave(selected);
  }

  double labelHeight(Wallet wallet, double width, bool icon) {
    final painter = TextPainter(
      text: TextSpan(
        text: wallet.label,
        style: textStyle(context, size: 17, weight: FontWeight.w600),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    painter.layout(
      maxWidth: (width - 24 - (icon ? 26 : 0)).clamp(1, double.infinity),
    );
    final height = painter.height;
    painter.dispose();
    return height;
  }

  bool namesFit(
    List<Wallet> wallets,
    double width,
    bool icon, {
    int lines = 1,
  }) {
    final line = MediaQuery.textScalerOf(context).scale(17) * 1.3;
    return wallets.every(
      (wallet) => labelHeight(wallet, width, icon) <= line * lines + .1,
    );
  }

  void move(bool forward) {
    if (!rail.hasClients || widget.disabled) return;
    final target = (rail.offset + (forward ? 1 : -1) * extent * step).clamp(
      0.0,
      rail.position.maxScrollExtent,
    );
    if (MotionScope.of(context)) {
      rail.jumpTo(target);
    } else {
      rail.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallets = widget.app.ledger.quickWallets, p = Palette.of(context);
    if (widget.wallets.isEmpty) {
      return PrimaryButton(
        'Add or restore a wallet',
        icon: CupertinoIcons.add,
        onPressed: widget.disabled
            ? null
            : () => pushPocket<void>(context, WalletsPage(app: widget.app)),
      );
    }
    if (wallets.isEmpty) {
      return PrimaryButton(
        key: const ValueKey('choose-save-wallet'),
        'Choose wallet to save',
        icon: CupertinoIcons.square_grid_2x2,
        onPressed: widget.disabled ? null : picker,
      );
    }
    return LayoutBuilder(
      builder: (context, bounds) {
        const gap = 10.0;
        final width = bounds.maxWidth - (widget.landscape ? 56 : 0);
        final large = MediaQuery.textScalerOf(context).scale(1) > 1.25;
        final columns = wallets.length <= 3 ? wallets.length : 2;
        final slotWidth = (width - gap * (columns - 1)) / columns;
        final inlineIcon = columns < 3 && !large;
        final inline =
            wallets.length <= 3 &&
            namesFit(
              wallets,
              slotWidth,
              inlineIcon,
              lines: wallets.length < 3 ? 2 : 1,
            );
        final grid =
            wallets.length == 4 &&
            !widget.compact &&
            namesFit(wallets, slotWidth, inlineIcon, lines: 2);
        final scrolling = !inline && !grid;
        final preferred = (large ? 220.0 : 176.0).clamp(0.0, width);
        final railWidth = namesFit(wallets, preferred, !large, lines: 2)
            ? preferred
            : width;
        final cardWidth = scrolling ? railWidth : slotWidth;
        final icon = scrolling ? !large : inlineIcon;
        final nameHeight = wallets
            .map((w) => labelHeight(w, cardWidth, icon))
            .reduce((a, b) => a > b ? a : b);
        final buttonHeight =
            (MediaQuery.textScalerOf(context).scale(12) * 1.3 +
                    4 +
                    nameHeight +
                    (widget.compact ? 12 : 24))
                .clamp(68.0, double.infinity)
                .ceilToDouble();
        extent = cardWidth + gap;
        step = (width / extent).floor().clamp(1, wallets.length);
        Widget action(Wallet wallet) => SizedBox(
          width: cardWidth,
          height: buttonHeight,
          child: _SaveWallet(
            wallet: wallet,
            kind: widget.kind,
            showIcon: icon,
            compact: widget.compact,
            navigationHint: widget.landscape && scrolling
                ? '${entryAction(widget.kind)} · Swipe ${wallets.indexOf(wallet) + 1} of ${wallets.length}'
                : null,
            onPressed: widget.disabled ? null : () => widget.onSave(wallet),
          ),
        );
        Widget row(Iterable<Wallet> items) => Row(
          children: [
            for (final indexed in items.indexed) ...[
              if (indexed.$1 > 0) const SizedBox(width: gap),
              action(indexed.$2),
            ],
          ],
        );
        final buttons = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (scrolling)
              SizedBox(
                height: buttonHeight,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (event) {
                    if (event.metrics.axis == Axis.horizontal) {
                      final value = (event.metrics.pixels / extent)
                          .floor()
                          .clamp(0, wallets.length - 1);
                      final start = event.metrics.extentBefore <= .5;
                      final end = event.metrics.extentAfter <= .5;
                      if (value != first || start != atStart || end != atEnd) {
                        setState(() {
                          first = value;
                          atStart = start;
                          atEnd = end;
                        });
                      }
                    }
                    return false;
                  },
                  child: ListView.separated(
                    key: const ValueKey('direct-wallet-pages'),
                    controller: rail,
                    scrollDirection: Axis.horizontal,
                    itemCount: wallets.length,
                    separatorBuilder: (_, _) => const SizedBox(width: gap),
                    itemBuilder: (_, index) => action(wallets[index]),
                  ),
                ),
              )
            else if (grid)
              Column(
                children: [
                  row(wallets.take(2)),
                  const SizedBox(height: gap),
                  row(wallets.skip(2)),
                ],
              )
            else
              row(wallets),
          ],
        );
        if (widget.landscape) {
          return Row(
            children: [
              SizedBox(width: width, child: buttons),
              const SizedBox(width: 8),
              Press(
                key: const ValueKey('more-wallets'),
                label: 'All wallets and direct entry buttons',
                onPressed: widget.disabled ? null : picker,
                padding: const EdgeInsets.all(12),
                child: Icon(
                  CupertinoIcons.square_grid_2x2,
                  color: p.accent,
                  size: 22,
                ),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            buttons,
            Row(
              children: [
                Press(
                  key: const ValueKey('more-wallets'),
                  label: 'All wallets and direct entry buttons',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 8,
                  ),
                  onPressed: widget.disabled ? null : picker,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.square_grid_2x2,
                        color: p.accent,
                        size: 16,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'All wallets',
                        style: textStyle(
                          context,
                          size: 13,
                          weight: FontWeight.w600,
                          color: p.accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (scrolling) ...[
                  Text(
                    '${first + 1}/${wallets.length}',
                    style: textStyle(
                      context,
                      size: 11,
                      color: p.secondary,
                      tabular: true,
                    ),
                  ),
                  Press(
                    key: const ValueKey('previous-direct-wallets'),
                    label: 'Previous direct entry wallets',
                    onPressed: widget.disabled || atStart
                        ? null
                        : () => move(false),
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      CupertinoIcons.chevron_left,
                      size: 18,
                      color: widget.disabled || atStart
                          ? p.secondary.withValues(alpha: .45)
                          : p.accent,
                    ),
                  ),
                  Press(
                    key: const ValueKey('next-direct-wallets'),
                    label: 'Next direct entry wallets',
                    onPressed: widget.disabled || atEnd
                        ? null
                        : () => move(true),
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      CupertinoIcons.chevron_right,
                      size: 18,
                      color: widget.disabled || atEnd
                          ? p.secondary.withValues(alpha: .45)
                          : p.accent,
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TransferBalances extends StatelessWidget {
  const _TransferBalances({
    required this.preview,
    required this.disabled,
    required this.onChooseSource,
    required this.onChooseDestination,
    required this.onReverse,
    required this.onTransferAll,
  });

  final TransferPreview preview;
  final bool disabled;
  final VoidCallback onChooseSource;
  final VoidCallback onChooseDestination;
  final VoidCallback onReverse;
  final VoidCallback onTransferAll;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.25;

    Widget heading(String direction, {Widget? trailing, Key? key}) {
      final label = Text(
        direction,
        style: textStyle(
          context,
          size: 12,
          weight: FontWeight.w800,
          color: p.secondary,
        ),
      );
      if (trailing != null && largeText) {
        return Column(
          key: key,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label,
            Align(alignment: Alignment.centerRight, child: trailing),
          ],
        );
      }
      return Row(key: key, children: [label, const Spacer(), ?trailing]);
    }

    Widget picker({
      required Key key,
      required String direction,
      required Wallet wallet,
      required VoidCallback onChoose,
    }) => Container(
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(p.controlRadius),
        border: Border.all(color: p.line),
      ),
      child: Press(
        key: key,
        label:
            'Choose ${direction.toLowerCase() == 'from' ? 'source' : 'destination'} wallet, ${wallet.label}',
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        onPressed: disabled ? null : onChoose,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(walletIcon(wallet.icon), color: p.accent, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    direction.toUpperCase(),
                    style: textStyle(
                      context,
                      size: 10,
                      weight: FontWeight.w800,
                      color: p.secondary,
                    ),
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_down,
                  size: 14,
                  color: disabled ? p.secondary : p.accent,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      wallet.label,
                      key: ValueKey('transfer-wallet-${wallet.id}'),
                      maxLines: 1,
                      softWrap: false,
                      style: textStyle(
                        context,
                        size: 18,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    Widget balanceValues({
      required Wallet wallet,
      required bool source,
      required int before,
      required int available,
      required int? after,
    }) {
      final sourceEditing = source && before != available;
      final availableLabel = sourceEditing
          ? 'Available for replacement'
          : 'Available now';
      final semanticLabel = source
          ? sourceEditing
                ? '${wallet.label}. Current ${money(before)}. Available for replacement ${money(available)}. After transfer ${after == null ? 'unavailable' : money(after)}.'
                : '${wallet.label}. $availableLabel ${money(available)}. After transfer ${after == null ? 'unavailable' : money(after)}.'
          : '${wallet.label}. Current ${money(before)}. After transfer ${after == null ? 'unavailable' : money(after)}.';

      Widget amount(String value, Key key, {bool projected = false}) =>
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              key: key,
              maxLines: 1,
              style: textStyle(
                context,
                size: 18,
                weight: FontWeight.w700,
                color: projected && after != null ? p.accent : p.ink,
                tabular: true,
              ),
            ),
          );

      Widget stackedLine(String label, Widget value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle(context, size: 12, color: p.secondary),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Align(alignment: Alignment.centerRight, child: value),
            ),
          ],
        ),
      );

      return Semantics(
        label: semanticLabel,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final stacked = largeText || bounds.maxWidth < 270;
                final currentLabel = source && !sourceEditing
                    ? 'Available'
                    : 'Current';
                final current = amount(
                  money(before),
                  ValueKey('transfer-before-${wallet.id}'),
                );
                final projected = amount(
                  after == null ? '—' : money(after),
                  ValueKey('transfer-after-${wallet.id}'),
                  projected: true,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (stacked) ...[
                      stackedLine(currentLabel, current),
                      stackedLine('After transfer', projected),
                    ] else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              currentLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyle(
                                context,
                                size: 12,
                                color: p.secondary,
                              ),
                            ),
                          ),
                          Expanded(flex: 3, child: current),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(
                              CupertinoIcons.arrow_right,
                              size: 15,
                              color: p.secondary,
                            ),
                          ),
                          Flexible(
                            flex: 2,
                            child: Text(
                              'After',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyle(
                                context,
                                size: 12,
                                color: p.secondary,
                              ),
                            ),
                          ),
                          Expanded(flex: 3, child: projected),
                        ],
                      ),
                    ],
                    if (sourceEditing) ...[
                      stackedLine(
                        'Available for replacement',
                        amount(
                          money(available),
                          const ValueKey('transfer-source-available'),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      );
    }

    final transferAll = Press(
      key: const ValueKey('transfer-all'),
      label: 'Transfer all available funds',
      color: preview.canTransferAll ? p.tint : p.background,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      onPressed: disabled || !preview.canTransferAll ? null : onTransferAll,
      child: Text(
        'Transfer all',
        style: textStyle(
          context,
          size: 14,
          weight: FontWeight.w700,
          color: disabled || !preview.canTransferAll ? p.secondary : p.accent,
        ),
      ),
    );

    Widget swapButton({required bool compact}) => Press(
      key: const ValueKey('transfer-reverse'),
      label: 'Reverse transfer direction',
      onPressed: disabled ? null : onReverse,
      padding: const EdgeInsets.all(10),
      child: compact
          ? Icon(
              CupertinoIcons.arrow_right_arrow_left,
              color: disabled ? p.secondary : p.accent,
              size: 18,
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.arrow_right_arrow_left,
                  color: disabled ? p.secondary : p.accent,
                  size: 18,
                ),
                const SizedBox(width: 5),
                Text(
                  'Swap wallets',
                  style: textStyle(
                    context,
                    size: 12,
                    weight: FontWeight.w600,
                    color: disabled ? p.secondary : p.accent,
                  ),
                ),
              ],
            ),
    );

    return Container(
      key: const ValueKey('transfer-balance-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(p.cardRadius),
        border: Border.all(color: p.surfaceEdge),
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final horizontal = bounds.maxWidth >= 300 && !largeText;
          final source = picker(
            key: const ValueKey('transfer-from'),
            direction: 'From',
            wallet: preview.source,
            onChoose: onChooseSource,
          );
          final destination = picker(
            key: const ValueKey('transfer-to'),
            direction: 'To',
            wallet: preview.destination,
            onChoose: onChooseDestination,
          );
          final sourceBalance = balanceValues(
            wallet: preview.source,
            source: true,
            before: preview.sourceCurrent,
            available: preview.sourceAvailable,
            after: preview.sourceAfter,
          );
          final destinationBalance = balanceValues(
            wallet: preview.destination,
            source: false,
            before: preview.destinationCurrent,
            available: preview.destinationCurrent,
            after: preview.destinationAfter,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(
                'TRANSFER ROUTE',
                trailing: transferAll,
                key: const ValueKey('transfer-source-header'),
              ),
              const SizedBox(height: 5),
              if (horizontal) ...[
                Row(
                  key: const ValueKey('transfer-route-row'),
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: source),
                    const SizedBox(width: 3),
                    swapButton(compact: true),
                    const SizedBox(width: 3),
                    Expanded(child: destination),
                  ],
                ),
                sourceBalance,
                destinationBalance,
              ] else ...[
                source,
                sourceBalance,
                Align(
                  alignment: Alignment.center,
                  child: swapButton(compact: false),
                ),
                destination,
                destinationBalance,
              ],
              if (preview.error != null) ...[
                const SizedBox(height: 6),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    preview.error!.startsWith('Not enough')
                        ? 'Amount exceeds available funds.'
                        : preview.error!,
                    softWrap: true,
                    style: textStyle(context, size: 16, color: p.danger),
                  ),
                ),
              ],
              if (preview.transferAllWasCapped) ...[
                const SizedBox(height: 6),
                Text(
                  'One transfer is limited to ${money(maxCentavos)}. Split a larger balance across transfers.',
                  softWrap: true,
                  style: textStyle(context, size: 15, color: p.secondary),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
