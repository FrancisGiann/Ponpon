part of 'screens.dart';

class LoansPage extends StatefulWidget {
  const LoansPage({super.key, required this.app});
  final AppController app;
  @override
  State<LoansPage> createState() => _LoansPageState();
}

class _LoansPageState extends State<LoansPage> {
  LoanDirection direction = LoanDirection.lent;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final app = widget.app;
      final ledger = app.ledger;
      final active = ledger.activeLoans
          .where((loan) => loan.direction == direction)
          .toList()
        ..sort(
          (a, b) =>
              a.borrower.toLowerCase().compareTo(b.borrower.toLowerCase()),
        );
      final outstanding = active
          .where((loan) => !loan.completed(ledger))
          .toList();
      final p = Palette.of(context);
      final payable = direction == LoanDirection.borrowed;
      if (p.premium) {
        return _premiumLoans(
          context,
          ledger,
          outstanding,
          active.isNotEmpty,
          p,
        );
      }
      return ListView(
        key: const ValueKey('loans-scroll'),
        padding: EdgeInsets.zero,
        children: [
          PageHeading(
            'Loans',
            subtitle: payable ? 'Money you owe' : 'Money owed to you',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HistoryAction(
                  buttonKey: const ValueKey('loans-history-button'),
                  onPressed: () =>
                      pushPocket<void>(context, LoanHistoryPage(app: app)),
                ),
                Press(
                  label: 'Add loan',
                  onPressed: app.busy
                      ? null
                      : () => pushPocket<void>(
                          context,
                          LoanEditorPage(
                            app: app,
                            initialDirection: direction,
                          ),
                          modal: true,
                        ),
                  padding: const EdgeInsets.all(10),
                  child: Icon(CupertinoIcons.plus, color: p.accent, size: 22),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Projected balance',
                    style: textStyle(context, size: 14, color: p.secondary),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    money(ledger.loanProjectionBalance),
                    style: textStyle(
                      context,
                      size: 30,
                      weight: FontWeight.w700,
                      tabular: true,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    ledger.outstandingPayablePrincipal > 0
                        ? '${money(ledger.activeWalletBalance)} in wallets + ${money(ledger.outstandingReceivablePrincipal)} owed to you − ${money(ledger.outstandingPayablePrincipal)} you owe'
                        : '${money(ledger.activeWalletBalance)} in wallets + ${money(ledger.outstandingReceivablePrincipal)} owed to you',
                    style: textStyle(context, size: 12, color: p.secondary),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<LoanDirection>(
                key: const ValueKey('loans-direction-toggle'),
                groupValue: direction,
                children: const {
                  LoanDirection.lent: SegmentLabel('Owed to me'),
                  LoanDirection.borrowed: SegmentLabel('I owe'),
                },
                onValueChanged: (value) {
                  if (value != null && value != direction) {
                    unawaited(app.selectionHapticIfEnabled());
                    setState(() => direction = value);
                  }
                },
              ),
            ),
          ),
          if (outstanding.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: QuietMessage(
                active.isEmpty
                    ? (payable ? 'No debts recorded' : 'No loans yet')
                    : (payable ? 'No active payables' : 'No active loans'),
                active.isEmpty
                    ? (payable
                          ? 'Track money you owe and record payments back as you settle them.'
                          : 'Track money someone owes you and record repayments as they arrive.')
                    : 'Fully repaid loans are in History.',
              ),
            )
          else ...[
            _LoanSectionTitle('${outstanding.length} outstanding'),
            for (final loan in outstanding)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                child: _LoanRow(
                  loan: loan,
                  ledger: ledger,
                  onTap: () => pushPocket<void>(
                    context,
                    LoanDetailPage(app: app, id: loan.id),
                  ),
                ),
              ),
          ],
          SizedBox(height: MediaQuery.paddingOf(context).bottom + 110),
        ],
      );
    },
  );

  Widget _premiumLoans(
    BuildContext context,
    Ledger ledger,
    List<Loan> outstanding,
    bool hasLoans,
    Palette p,
  ) {
    final app = widget.app;
    final payable = direction == LoanDirection.borrowed;
    return ListView(
      key: const ValueKey('premium-loans-scroll'),
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        MediaQuery.paddingOf(context).bottom + 104,
      ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Loans',
                    style: textStyle(context, size: 30, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    payable ? 'Money you owe' : 'Money owed to you',
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                ],
              ),
            ),
            _HistoryAction(
              buttonKey: const ValueKey('loans-history-button'),
              onPressed: () =>
                  pushPocket<void>(context, LoanHistoryPage(app: app)),
            ),
            const SizedBox(width: 6),
            Press(
              label: 'Add loan',
              onPressed: app.busy
                  ? null
                  : () => pushPocket<void>(
                      context,
                      LoanEditorPage(
                        app: app,
                        initialDirection: direction,
                      ),
                      modal: true,
                    ),
              color: p.surface,
              radius: 24,
              padding: const EdgeInsets.all(12),
              child: Icon(CupertinoIcons.plus, color: p.accent, size: 22),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Surface(
          key: const ValueKey('loan-projection-hud'),
          elevated: true,
          backgroundDetail: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Projected balance',
                style: textStyle(
                  context,
                  size: 13,
                  weight: FontWeight.w600,
                  color: p.secondary,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  money(ledger.loanProjectionBalance),
                  key: const ValueKey('loan-projection-balance'),
                  style: textStyle(
                    context,
                    size: 34,
                    weight: FontWeight.w700,
                    tabular: true,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Rule(),
              const SizedBox(height: 12),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  _ProjectionFact(
                    label: 'IN WALLETS',
                    value: money(ledger.activeWalletBalance),
                    labelColor: p.secondary,
                    valueColor: p.ink,
                  ),
                  _ProjectionFact(
                    label: 'OWED TO YOU',
                    value: money(ledger.outstandingReceivablePrincipal),
                    labelColor: p.secondary,
                    valueColor: p.accent,
                  ),
                  if (ledger.outstandingPayablePrincipal > 0 || payable)
                    _ProjectionFact(
                      label: 'I OWE',
                      value: money(ledger.outstandingPayablePrincipal),
                      labelColor: p.secondary,
                      valueColor: p.danger,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<LoanDirection>(
            key: const ValueKey('loans-direction-toggle'),
            groupValue: direction,
            backgroundColor: p.tint,
            thumbColor: p.surface,
            children: const {
              LoanDirection.lent: SegmentLabel('Owed to me'),
              LoanDirection.borrowed: SegmentLabel('I owe'),
            },
            onValueChanged: (value) {
              if (value != null && value != direction) {
                unawaited(app.selectionHapticIfEnabled());
                setState(() => direction = value);
              }
            },
          ),
        ),
        if (outstanding.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Surface(
              elevated: true,
              child: QuietMessage(
                !hasLoans
                    ? (payable ? 'No debts recorded' : 'No loans yet')
                    : (payable ? 'No active payables' : 'No active loans'),
                !hasLoans
                    ? (payable
                          ? 'Track money you owe and record payments back as you settle them.'
                          : 'Track money someone owes you and record repayments as they arrive.')
                    : 'Fully repaid loans are in History.',
                icon: CupertinoIcons.person_2,
                action: !hasLoans
                    ? PrimaryButton(
                        payable ? 'Add first payable' : 'Add first loan',
                        icon: CupertinoIcons.add,
                        onPressed: app.busy
                            ? null
                            : () => pushPocket<void>(
                                context,
                                LoanEditorPage(
                                  app: app,
                                  initialDirection: direction,
                                ),
                                modal: true,
                              ),
                      )
                    : null,
              ),
            ),
          )
        else ...[
          _LoanSectionTitle('${outstanding.length} outstanding'),
          for (final loan in outstanding)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _LoanRow(
                loan: loan,
                ledger: ledger,
                onTap: () => pushPocket<void>(
                  context,
                  LoanDetailPage(app: app, id: loan.id),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class LoanHistoryPage extends StatelessWidget {
  const LoanHistoryPage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) {
      final ledger = app.ledger;
      final completed =
          ledger.activeLoans.where((loan) => loan.completed(ledger)).toList()
            ..sort(
              (a, b) =>
                  a.borrower.toLowerCase().compareTo(b.borrower.toLowerCase()),
            );
      return PocketPage(
        'Loan history',
        transitionBetweenRoutes: false,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (completed.isEmpty)
              const QuietMessage(
                'No loan history yet',
                'Fully repaid loans will appear here.',
              )
            else ...[
              _LoanSectionTitle('Completed · ${completed.length}'),
              for (final loan in completed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LoanRow(
                    loan: loan,
                    ledger: ledger,
                    onTap: () => pushPocket<void>(
                      context,
                      LoanDetailPage(app: app, id: loan.id),
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}

class _ProjectionFact extends StatelessWidget {
  const _ProjectionFact({
    required this.label,
    required this.value,
    required this.labelColor,
    this.valueColor,
  });
  final String label, value;
  final Color labelColor;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textStyle(
            context,
            size: 10,
            weight: FontWeight.w700,
            color: labelColor,
          ).copyWith(letterSpacing: .6),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: textStyle(
            context,
            size: 14,
            weight: FontWeight.w700,
            color: valueColor ?? p.ink,
            tabular: true,
          ),
        ),
      ],
    );
  }
}

class _LoanSectionTitle extends StatelessWidget {
  const _LoanSectionTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(p.premium ? 4 : 24, 22, p.premium ? 4 : 24, 10),
      child: Text(
        title,
        style: textStyle(context, size: 17, weight: FontWeight.w700),
      ),
    );
  }
}

class _LoanRow extends StatelessWidget {
  const _LoanRow({
    required this.loan,
    required this.ledger,
    required this.onTap,
  });
  final Loan loan;
  final Ledger ledger;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final remaining = loan.remainingCentavos(ledger);
    final progress = loan.paidCentavos(ledger) / loan.principalCentavos;
    final p = Palette.of(context);
    return Surface(
      padding: EdgeInsets.zero,
      color: p.premium && loan.completed(ledger) ? p.greenTint : null,
      edgeColor: p.premium && loan.completed(ledger) ? p.green : null,
      elevated: p.premium,
      child: Press(
        onPressed: onTap,
        label: '${loan.borrower}, ${money(remaining)} remaining',
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    loan.borrower,
                    style: textStyle(
                      context,
                      size: 16,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  loan.completed(ledger) ? 'Paid' : money(remaining),
                  style: textStyle(
                    context,
                    size: 15,
                    weight: FontWeight.w600,
                    color: loan.completed(ledger) ? p.green : p.ink,
                    tabular: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '${money(loan.paidCentavos(ledger))} paid of ${money(loan.principalCentavos)}',
              style: textStyle(context, size: 13, color: p.secondary),
            ),
            const SizedBox(height: 12),
            _LoanProgress(value: progress, fillKey: 'loan-progress-list-fill'),
          ],
        ),
      ),
    );
  }
}

class _LoanProgress extends StatelessWidget {
  const _LoanProgress({required this.value, required this.fillKey});
  final double value;
  final String fillKey;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final progress = value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        key: ValueKey(fillKey.replaceFirst('fill', 'track')),
        width: double.infinity,
        height: 7,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: p.tint),
            Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: Duration(
                  milliseconds: MotionScope.of(context) ? 0 : 300,
                ),
                curve: Curves.easeOutCubic,
                widthFactor: progress,
                heightFactor: 1,
                child: ColoredBox(key: ValueKey(fillKey), color: p.green),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoanEditorPage extends StatefulWidget {
  const LoanEditorPage({
    super.key,
    required this.app,
    this.loan,
    this.initialDirection = LoanDirection.lent,
  });
  final AppController app;
  final Loan? loan;
  final LoanDirection initialDirection;
  @override
  State<LoanEditorPage> createState() => _LoanEditorPageState();
}

class _LoanEditorPageState extends State<LoanEditorPage> {
  late LoanDirection direction =
      widget.loan?.direction ?? widget.initialDirection;
  late final borrower = TextEditingController(
    text: widget.loan?.borrower ?? '',
  );
  late final principal = TextEditingController(
    text: widget.loan == null ? '' : moneyInput(widget.loan!.principalCentavos),
  );
  late final alreadyRepaid = TextEditingController(
    text: widget.loan == null || widget.loan!.funded
        ? ''
        : widget.loan!.alreadyRepaidCentavos == 0
        ? ''
        : moneyInput(widget.loan!.alreadyRepaidCentavos),
  );
  late final note = TextEditingController(text: widget.loan?.note ?? '');
  late String date = widget.loan?.date ?? dayKey(widget.app.clock());
  late String? dueDate = widget.loan?.dueDate;
  late bool existing = widget.loan?.funded == false;
  Wallet? fundingWallet;
  String? error;
  bool submitting = false;

  @override
  void dispose() {
    borrower.dispose();
    principal.dispose();
    alreadyRepaid.dispose();
    note.dispose();
    super.dispose();
  }

  Future<String?> _pickDate(
    String current,
    String title, {
    bool optional = false,
  }) async {
    var selected = localDay(current);
    final value = await showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: title,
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
            if (optional)
              GroupRow('No due date', onTap: () => Navigator.pop(ctx, '')),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: selected,
                minimumDate: DateTime(1900),
                maximumDate: DateTime(2200, 12, 31),
                onDateTimeChanged: (value) => selected = value,
              ),
            ),
          ],
        ),
      ),
    );
    return value;
  }

  Future<void> save() async {
    if (submitting || widget.app.busy) return;
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      final name = borrower.text.trim();
      final amount = parseMoney(principal.text);
      final initialPaid = existing
          ? alreadyRepaid.text.trim().isEmpty
                ? 0
                : parseMoney(alreadyRepaid.text, allowZero: true)
          : 0;
      final loan = widget.loan;
      bool success;
      if (loan == null) {
        success = await widget.app.addLoan(
          borrower: name,
          principalCentavos: amount,
          date: date,
          direction: direction,
          dueDate: dueDate,
          note: note.text,
          alreadyExisting: existing,
          alreadyRepaidCentavos: initialPaid,
          fundingWallet: fundingWallet,
        );
      } else {
        success = await widget.app.updateLoan(
          loan,
          loan.copy(
            borrower: name,
            principalCentavos: amount,
            date: date,
            dueDate: dueDate,
            note: note.text.trim(),
            updatedAt: widget.app.clock().millisecondsSinceEpoch,
          ),
        );
      }
      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop();
      } else {
        setState(
          () => error = widget.app.storageError ?? 'Loan could not be saved.',
        );
      }
    } on LedgerException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loan = widget.loan;
    final wallets = widget.app.ledger.availableWallets;
    final fundedOriginalLocked = loan?.funded == true;
    final payable = direction == LoanDirection.borrowed;
    return PocketPage(
      loan == null ? 'Add loan' : 'Edit loan',
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          if (loan == null) ...[
            SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<LoanDirection>(
                key: const ValueKey('loan-editor-direction'),
                groupValue: direction,
                children: const {
                  LoanDirection.lent: Text('Owed to me'),
                  LoanDirection.borrowed: Text('I owe'),
                },
                onValueChanged: (value) {
                  if (value != null && value != direction) {
                    unawaited(widget.app.selectionHapticIfEnabled());
                    setState(() => direction = value);
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            payable ? 'Lender' : 'Borrower',
            style: textStyle(
              context,
              size: 14,
              color: Palette.of(context).secondary,
            ),
          ),
          const SizedBox(height: 6),
          PocketTextField(
            controller: borrower,
            placeholder: 'Name',
            maxLength: 60,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          Text(
            'Original amount',
            style: textStyle(
              context,
              size: 14,
              color: Palette.of(context).secondary,
            ),
          ),
          const SizedBox(height: 6),
          if (fundedOriginalLocked)
            Surface(
              child: Text(
                money(loan!.principalCentavos),
                style: textStyle(context, size: 20, weight: FontWeight.w600),
              ),
            )
          else
            PocketTextField(
              controller: principal,
              placeholder: '0.00',
              money: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          if (loan == null) ...[
            const SizedBox(height: 12),
            Text(
              'Loan source',
              style: textStyle(
                context,
                size: 14,
                color: Palette.of(context).secondary,
              ),
            ),
            const SizedBox(height: 6),
            CupertinoSlidingSegmentedControl<bool>(
              groupValue: existing,
              children: const {
                false: Text('New loan'),
                true: Text('Already existed'),
              },
              onValueChanged: (value) =>
                  setState(() => existing = value ?? false),
            ),
            const SizedBox(height: 8),
            Text(
              existing
                  ? 'Record the amount already repaid. Wallet balances will not change.'
                  : payable
                  ? 'Choose where the borrowed money enters your wallets.'
                  : 'Choose where the money leaves your wallets.',
              style: textStyle(
                context,
                size: 12,
                color: Palette.of(context).secondary,
              ),
            ),
            if (existing) ...[
              const SizedBox(height: 10),
              PocketTextField(
                controller: alreadyRepaid,
                placeholder: '0.00',
                money: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ] else if (wallets.isNotEmpty) ...[
              const SizedBox(height: 10),
              GroupRow(
                payable ? 'Receiving wallet' : 'Funding wallet',
                subtitle: fundingWallet?.label ?? wallets.first.label,
                icon: walletIcon(fundingWallet?.icon ?? wallets.first.icon),
                onTap: () async {
                  final chosen = await chooseWallet(
                    context,
                    wallets,
                    title: payable ? 'Receiving wallet' : 'Funding wallet',
                  );
                  if (chosen != null && mounted) {
                    setState(() => fundingWallet = chosen);
                  }
                },
              ),
            ],
          ],
          const SizedBox(height: 12),
          GroupRow(
            'Loan date',
            subtitle: shortDate(date),
            icon: CupertinoIcons.calendar,
            onTap: () async {
              final value = await _pickDate(date, 'Loan date');
              if (value != null && mounted) setState(() => date = value);
            },
          ),
          const SizedBox(height: 6),
          GroupRow(
            'Due date',
            subtitle: dueDate == null ? 'Optional' : shortDate(dueDate!),
            icon: CupertinoIcons.calendar,
            onTap: () async {
              final value = await _pickDate(
                dueDate ?? date,
                'Due date',
                optional: true,
              );
              if (value != null && mounted) {
                setState(() => dueDate = value.isEmpty ? null : value);
              }
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Note',
            style: textStyle(
              context,
              size: 14,
              color: Palette.of(context).secondary,
            ),
          ),
          const SizedBox(height: 6),
          PocketTextField(
            controller: note,
            placeholder: 'Optional details',
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 14),
          PrimaryButton('Save loan', onPressed: submitting ? null : save),
          ErrorLine(error ?? widget.app.storageError),
        ],
      ),
    );
  }
}

class LoanPaymentPage extends StatefulWidget {
  const LoanPaymentPage({
    super.key,
    required this.app,
    required this.loan,
    this.entry,
  });
  final AppController app;
  final Loan loan;
  final Entry? entry;
  @override
  State<LoanPaymentPage> createState() => _LoanPaymentPageState();
}

class _LoanPaymentPageState extends State<LoanPaymentPage> {
  late final amount = TextEditingController(
    text: widget.entry == null ? '' : moneyInput(widget.entry!.centavos),
  );
  late final note = TextEditingController(text: widget.entry?.note ?? '');
  late String date = widget.entry?.date ?? dayKey(widget.app.clock());
  late Wallet? wallet = widget.entry == null
      ? null
      : widget.app.ledger.wallet(widget.entry!.wallet);
  String? error;
  bool submitting = false;
  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<String?> pickDate() async {
    var selected = localDay(date);
    return showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Repayment date',
        height: 390,
        action: Press(
          label: 'Apply selected date',
          onPressed: () => Navigator.pop(ctx, dayKey(selected)),
          child: Text(
            'Done',
            style: textStyle(ctx, color: Palette.of(ctx).accent),
          ),
        ),
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.date,
          initialDateTime: selected,
          minimumDate: DateTime(1900),
          maximumDate: DateTime(2200, 12, 31),
          onDateTimeChanged: (value) => selected = value,
        ),
      ),
    );
  }

  Future<void> save() async {
    if (submitting || widget.app.busy || wallet == null) return;
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      final cents = parseMoney(amount.text);
      final success = widget.entry == null
          ? await widget.app.recordLoanRepayment(
              reviewed: widget.loan,
              centavos: cents,
              date: date,
              wallet: wallet!,
              note: note.text,
            )
          : await widget.app.correctLoanRepayment(
              previous: widget.entry!,
              centavos: cents,
              date: date,
              wallet: wallet!,
              note: note.text,
            );
      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop();
      } else {
        setState(
          () => error =
              widget.app.storageError ?? 'Repayment could not be saved.',
        );
      }
    } on LedgerException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallets = widget.app.ledger.availableWallets;
    return PocketPage(
      widget.entry == null ? 'Record repayment' : 'Correct repayment',
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            widget.loan.borrower,
            style: textStyle(context, size: 22, weight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            '${money(widget.loan.remainingCentavos(widget.app.ledger))} remaining',
            style: textStyle(
              context,
              size: 14,
              color: Palette.of(context).secondary,
            ),
          ),
          const SizedBox(height: 20),
          PocketTextField(
            controller: amount,
            placeholder: 'Amount',
            money: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          GroupRow(
            widget.loan.isPayable ? 'Date paid' : 'Date received',
            subtitle: shortDate(date),
            icon: CupertinoIcons.calendar,
            onTap: () async {
              final value = await pickDate();
              if (value != null && mounted) setState(() => date = value);
            },
          ),
          const SizedBox(height: 8),
          GroupRow(
            widget.loan.isPayable ? 'Paid from' : 'Received in',
            subtitle: wallet?.label ?? 'Choose a wallet',
            icon: walletIcon(wallet?.icon ?? 'wallet'),
            onTap: () async {
              final value = await chooseWallet(
                context,
                wallets,
                title: widget.loan.isPayable ? 'Paid from' : 'Received in',
              );
              if (value != null && mounted) setState(() => wallet = value);
            },
          ),
          const SizedBox(height: 16),
          PocketTextField(
            controller: note,
            placeholder: 'Note (optional)',
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            'Save repayment',
            onPressed: submitting || wallet == null ? null : save,
          ),
          ErrorLine(error ?? widget.app.storageError),
        ],
      ),
    );
  }
}

class LoanDetailPage extends StatefulWidget {
  const LoanDetailPage({super.key, required this.app, required this.id});
  final AppController app;
  final String id;
  @override
  State<LoanDetailPage> createState() => _LoanDetailPageState();
}

class _LoanDetailPageState extends State<LoanDetailPage> {
  Future<void> edit(Loan loan) async {
    await pushPocket<void>(
      context,
      LoanEditorPage(app: widget.app, loan: loan),
      modal: true,
    );
  }

  Future<void> remove(Loan loan) async {
    final approved = await confirm(
      context,
      title: 'Remove this loan?',
      message: 'The loan and all linked wallet movements and repayments will be removed together. You can undo this change.',
      action: 'Remove loan',
      destructive: true,
    );
    if (!approved || !mounted) return;
    final success = await widget.app.removeLoan(loan.id);
    if (success && mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    final app = widget.app;
    final id = widget.id;
    if (app.celebratedLoanId == id) {
      // Notify listeners after the current widget tree has finished unmounting.
      Future<void>.microtask(() => app.clearLoanCelebration(id));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final ledger = widget.app.ledger;
      final loan = ledger.loan(widget.id);
      if (loan == null || loan.deleted) {
        return const PocketPage(
          'Loan',
          child: QuietMessage('Loan unavailable', 'This loan was removed.'),
        );
      }
      final remaining = loan.remainingCentavos(ledger);
      final paid = loan.paidCentavos(ledger);
      final allActivity =
          ledger.entries.where((entry) => entry.loanId == loan.id).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
      final finalCelebration = widget.app.celebratedLoanId == loan.id;
      final p = Palette.of(context);
      return PocketPage(
        loan.borrower,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (finalCelebration) ...[
              Center(
                child: _BillCelebration(
                  completed: true,
                  reducedMotion: MotionScope.of(context),
                ),
              ),
              Text(
                'Loan paid in full',
                textAlign: TextAlign.center,
                style: textStyle(
                  context,
                  size: 20,
                  weight: FontWeight.w700,
                  color: p.green,
                ),
              ),
              const SizedBox(height: 18),
            ],
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Paid',
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    money(paid),
                    style: textStyle(
                      context,
                      size: 32,
                      weight: FontWeight.w700,
                      tabular: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${money(remaining)} remaining · ${money(loan.principalCentavos)} original',
                    style: textStyle(context, size: 14, color: p.secondary),
                  ),
                  const SizedBox(height: 14),
                  _LoanProgress(
                    value: paid / loan.principalCentavos,
                    fillKey: 'loan-progress-detail-fill',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  EntryFact('Loan date', shortDate(loan.date)),
                  if (loan.dueDate != null)
                    EntryFact('Due date', shortDate(loan.dueDate!)),
                  EntryFact(
                    'Loan type',
                    loan.funded
                        ? 'New loan · wallet funded'
                        : 'Existing loan · balance carried in',
                  ),
                  EntryFact(
                    'Note',
                    loan.note.isEmpty ? 'No note added' : loan.note,
                    last: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (!loan.completed(ledger)) ...[
              PrimaryButton(
                'Record repayment',
                icon: CupertinoIcons.arrow_down_circle,
                onPressed: widget.app.busy
                    ? null
                    : () => pushPocket<void>(
                        context,
                        LoanPaymentPage(app: widget.app, loan: loan),
                        modal: true,
                      ),
              ),
              const SizedBox(height: 10),
            ],
            SecondaryButton(
              'Edit loan',
              icon: CupertinoIcons.pencil,
              onPressed: widget.app.busy ? null : () => edit(loan),
            ),
            const SizedBox(height: 10),
            Press(
              onPressed: widget.app.busy ? null : () => remove(loan),
              child: Text(
                'Remove loan',
                textAlign: TextAlign.center,
                style: textStyle(context, color: p.danger),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Activity',
              style: textStyle(context, size: 18, weight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            if (allActivity.isEmpty)
              Surface(
                child: Text(
                  'No wallet activity. This loan was already in progress when you added it.',
                  style: textStyle(context, size: 14, color: p.secondary),
                ),
              ),
            for (final entry in allActivity) ...[
              Surface(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    EntryRow(entry: entry, ledger: ledger),
                    if (entry.deleted &&
                        entry.loanAction == LoanAction.repayment)
                      Press(
                        onPressed: widget.app.busy
                            ? null
                            : () => widget.app.restoreLoanRepayment(entry),
                        child: Text(
                          'Restore repayment',
                          style: textStyle(context, color: p.accent),
                        ),
                      ),
                    if (!entry.deleted &&
                        entry.loanAction == LoanAction.repayment)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: SecondaryButton(
                                'Correct',
                                onPressed: widget.app.busy
                                    ? null
                                    : () => pushPocket<void>(
                                        context,
                                        LoanPaymentPage(
                                          app: widget.app,
                                          loan: loan,
                                          entry: entry,
                                        ),
                                        modal: true,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SecondaryButton(
                                'Remove',
                                onPressed: widget.app.busy
                                    ? null
                                    : () async {
                                        final yes = await confirm(
                                          context,
                                          title: 'Remove repayment?',
                                          message: 'This restores the amount due and reverses the wallet credit.',
                                          action: 'Remove',
                                        );
                                        if (yes) {
                                          await widget.app.removeLoanRepayment(
                                            entry,
                                          );
                                        }
                                      },
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            ErrorLine(widget.app.storageError),
          ],
        ),
      );
    },
  );
}
