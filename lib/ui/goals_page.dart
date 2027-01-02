part of 'screens.dart';

class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key, required this.app});
  final AppController app;

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  String? error;

  Future<void> _openEditor([SavingsGoal? goal]) async {
    await pushPocket<void>(
      context,
      GoalEditorPage(app: widget.app, goal: goal),
      modal: true,
    );
  }

  Future<void> _adjustFunds(SavingsGoal goal, {required bool deposit}) async {
    final text = await textPrompt(
      context,
      title: deposit ? 'Add to ${goal.name}' : 'Withdraw from ${goal.name}',
      hint: '0.00',
      amount: true,
      maxLength: 12,
      message: deposit
          ? 'Earmark funds virtually toward your goal (${money(goal.remainingCentavos)} left to target).'
          : 'Release earmarked funds back to unallocated balance (${money(goal.savedCentavos)} currently saved).',
    );
    if (text == null || !mounted) return;
    try {
      final cents = parseMoney(text);
      final delta = deposit ? cents : -cents;
      final ok = await widget.app.adjustGoalSaved(
        goal,
        delta,
        message: deposit
            ? '${money(cents)} earmarked for ${goal.name}'
            : '${money(cents)} withdrawn from ${goal.name}',
      );
      if (mounted) setState(() => error = ok ? null : widget.app.storageError);
    } on LedgerException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _toggleArchive(SavingsGoal goal) async {
    unawaited(widget.app.selectionHapticIfEnabled());
    await widget.app.updateGoal(goal, goal.copy(archived: !goal.archived));
    if (mounted) setState(() => error = widget.app.storageError);
  }

  Future<void> _removeGoal(SavingsGoal goal) async {
    final yes = await confirm(
      context,
      title: 'Delete ${goal.name}?',
      message:
          'This removes the virtual goal only. Your wallet balances and entries stay unchanged.',
      action: 'Delete goal',
      destructive: true,
    );
    if (!yes || !mounted) return;
    await widget.app.removeGoal(goal);
    if (mounted) setState(() => error = widget.app.storageError);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final p = Palette.of(context);
      final l = widget.app.ledger;
      final allGoals = [...l.activeGoals]
        ..sort((a, b) {
          if (a.archived != b.archived) return a.archived ? 1 : -1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      final active = allGoals.where((g) => !g.archived).toList();
      final archived = allGoals.where((g) => g.archived).toList();
      final unallocated = l.unallocatedBalance;
      return PocketPage(
        'Savings goals',
        trailing: Press(
          key: const ValueKey('goals-add-button'),
          label: 'Add savings goal',
          onPressed: widget.app.busy ? null : () => _openEditor(),
          padding: const EdgeInsets.all(10),
          child: Icon(CupertinoIcons.plus, color: p.accent, size: 22),
        ),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Surface(
              key: const ValueKey('goals-earmarked-card'),
              elevated: p.premium,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total earmarked',
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    money(l.totalEarmarkedCentavos),
                    style: textStyle(
                      context,
                      size: 30,
                      weight: FontWeight.w700,
                      tabular: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Rule(),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'IN WALLETS',
                            style: textStyle(
                              context,
                              size: 10,
                              weight: FontWeight.w700,
                              color: p.secondary,
                            ),
                          ),
                          Text(
                            money(l.activeWalletBalance),
                            style: textStyle(
                              context,
                              size: 14,
                              weight: FontWeight.w700,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'UNALLOCATED',
                            style: textStyle(
                              context,
                              size: 10,
                              weight: FontWeight.w700,
                              color: p.secondary,
                            ),
                          ),
                          Text(
                            money(unallocated),
                            style: textStyle(
                              context,
                              size: 14,
                              weight: FontWeight.w700,
                              color: unallocated < 0 ? p.danger : p.green,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Virtual envelopes only — wallet balances and monthly spending never change.',
                    style: textStyle(context, size: 12, color: p.secondary),
                  ),
                ],
              ),
            ),
            ErrorLine(error ?? widget.app.storageError),
            const SizedBox(height: 20),
            if (active.isEmpty && archived.isEmpty)
              Surface(
                elevated: p.premium,
                child: QuietMessage(
                  'No savings goals yet',
                  'Set aside a target for emergencies, travel, or a big purchase without moving money.',
                  icon: CupertinoIcons.flag,
                  action: PrimaryButton(
                    'Create a goal',
                    icon: CupertinoIcons.add,
                    onPressed: widget.app.busy ? null : () => _openEditor(),
                  ),
                ),
              )
            else ...[
              for (final goal in active) ...[
                _GoalCard(
                  goal: goal,
                  busy: widget.app.busy,
                  onDeposit: () => _adjustFunds(goal, deposit: true),
                  onWithdraw: goal.savedCentavos > 0
                      ? () => _adjustFunds(goal, deposit: false)
                      : null,
                  onEdit: () => _openEditor(goal),
                  onArchive: () => _toggleArchive(goal),
                  onDelete: () => _removeGoal(goal),
                ),
                const SizedBox(height: 12),
              ],
              if (archived.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Archived',
                  style: textStyle(
                    context,
                    size: 14,
                    weight: FontWeight.w600,
                    color: p.secondary,
                  ),
                ),
                const SizedBox(height: 8),
                Surface(
                  padding: EdgeInsets.zero,
                  elevated: p.premium,
                  child: Column(
                    children: [
                      for (var i = 0; i < archived.length; i++)
                        GroupRow(
                          archived[i].name,
                          subtitle:
                              '${money(archived[i].savedCentavos)} of ${money(archived[i].targetCentavos)}',
                          icon: categoryIcon(archived[i].icon),
                          trailing: Text(
                            'Restore',
                            style: textStyle(
                              context,
                              size: 13,
                              weight: FontWeight.w600,
                              color: p.accent,
                            ),
                          ),
                          last: i == archived.length - 1,
                          onTap: widget.app.busy
                              ? null
                              : () => _toggleArchive(archived[i]),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      );
    },
  );
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.goal,
    required this.busy,
    required this.onDeposit,
    required this.onWithdraw,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
  });

  final SavingsGoal goal;
  final bool busy;
  final VoidCallback onDeposit;
  final VoidCallback? onWithdraw;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final reduced = MotionScope.of(context);
    final accent = goal.completed
        ? p.green
        : categoryColor(context, goal.icon, colorOverride: goal.color);
    final pct = (goal.progress * 100).round();
    return Surface(
      key: ValueKey('goal-card-${goal.id}'),
      elevated: p.premium,
      edgeColor: goal.completed && p.premium ? p.green : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(categoryIcon(goal.icon), color: accent, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      style: textStyle(
                        context,
                        size: 16,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      goal.targetDate == null
                          ? (goal.completed ? 'Goal reached' : '$pct% saved')
                          : '${goal.completed ? 'Goal reached' : '$pct% saved'} · target ${shortDate(goal.targetDate!)}',
                      style: textStyle(
                        context,
                        size: 12,
                        color: goal.completed ? p.green : p.secondary,
                        weight: goal.completed
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Press(
                key: ValueKey('goal-edit-${goal.id}'),
                label: 'Edit ${goal.name}',
                onPressed: busy ? null : onEdit,
                padding: const EdgeInsets.all(8),
                child: Icon(
                  CupertinoIcons.ellipsis,
                  size: 18,
                  color: p.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${money(goal.savedCentavos)} of ${money(goal.targetCentavos)}',
            style: textStyle(
              context,
              size: 15,
              weight: FontWeight.w600,
              tabular: true,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            key: ValueKey('goal-progress-track-${goal.id}'),
            height: 8,
            decoration: BoxDecoration(
              color: p.line.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: Duration(milliseconds: reduced ? 0 : 300),
                curve: Curves.easeOutCubic,
                widthFactor: goal.progress,
                heightFactor: 1,
                child: Container(
                  key: ValueKey('goal-progress-fill-${goal.id}'),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Press(
                key: ValueKey('goal-deposit-${goal.id}'),
                color: p.tint,
                radius: 14,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                onPressed: busy ? null : onDeposit,
                child: Text(
                  '+ Add funds',
                  style: textStyle(
                    context,
                    size: 13,
                    weight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              ),
              if (onWithdraw != null)
                Press(
                  key: ValueKey('goal-withdraw-${goal.id}'),
                  color: p.background,
                  radius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  onPressed: busy ? null : onWithdraw,
                  child: Text(
                    '− Withdraw',
                    style: textStyle(
                      context,
                      size: 13,
                      weight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
              Press(
                label: 'Archive ${goal.name}',
                onPressed: busy ? null : onArchive,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Text(
                  'Archive',
                  style: textStyle(context, size: 12, color: p.secondary),
                ),
              ),
              Press(
                label: 'Delete ${goal.name}',
                onPressed: busy ? null : onDelete,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Text(
                  'Delete',
                  style: textStyle(context, size: 12, color: p.danger),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class GoalEditorPage extends StatefulWidget {
  const GoalEditorPage({super.key, required this.app, this.goal});
  final AppController app;
  final SavingsGoal? goal;

  @override
  State<GoalEditorPage> createState() => _GoalEditorPageState();
}

class _GoalEditorPageState extends State<GoalEditorPage> {
  late final nameController = TextEditingController(
    text: widget.goal?.name ?? '',
  );
  late final targetController = TextEditingController(
    text: widget.goal == null ? '' : moneyInput(widget.goal!.targetCentavos),
  );
  late final savedController = TextEditingController(
    text: widget.goal == null || widget.goal!.savedCentavos == 0
        ? ''
        : moneyInput(widget.goal!.savedCentavos),
  );
  late String? targetDate = widget.goal?.targetDate;
  late String icon = widget.goal?.icon ?? 'savings';
  late String color = widget.goal?.color ?? 'plum';
  String? error;
  bool submitting = false;

  @override
  void dispose() {
    nameController.dispose();
    targetController.dispose();
    savedController.dispose();
    super.dispose();
  }

  Future<void> _pickTargetDate() async {
    final now = widget.app.clock();
    var selected = targetDate == null ? now : localDay(targetDate!);
    final picked = await showPocketSheet<String>(
      context: context,
      builder: (ctx) => SheetFrame(
        title: 'Target date',
        height: 390,
        action: Press(
          label: 'Apply target date',
          onPressed: () => Navigator.pop(ctx, dayKey(selected)),
          child: Text('Done', style: textStyle(ctx, color: Palette.of(ctx).accent)),
        ),
        child: Column(
          children: [
            GroupRow('No target date', onTap: () => Navigator.pop(ctx, '')),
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
    if (picked != null && mounted) {
      setState(() => targetDate = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _save() async {
    if (submitting || widget.app.busy) return;
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      final name = nameController.text.trim();
      final target = parseMoney(targetController.text);
      final saved = savedController.text.trim().isEmpty
          ? 0
          : parseMoney(savedController.text, allowZero: true);
      final goal = widget.goal;
      final ok = goal == null
          ? await widget.app.addGoal(
              name: name,
              targetCentavos: target,
              savedCentavos: saved,
              targetDate: targetDate,
              icon: icon,
              color: color,
            )
          : await widget.app.updateGoal(
              goal,
              goal.copy(
                name: name,
                targetCentavos: target,
                savedCentavos: saved,
                targetDate: targetDate,
                icon: icon,
                color: color,
              ),
            );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(
          () => error = widget.app.storageError ?? 'Goal could not be saved.',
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
    final p = Palette.of(context);
    return PocketPage(
      widget.goal == null ? 'New goal' : 'Edit goal',
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Goal name',
            style: textStyle(context, size: 13, color: p.secondary),
          ),
          const SizedBox(height: 6),
          PocketTextField(
            key: const ValueKey('goal-name-field'),
            controller: nameController,
            placeholder: 'Emergency fund',
            maxLength: 40,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 14),
          Text(
            'Target amount (PHP)',
            style: textStyle(context, size: 13, color: p.secondary),
          ),
          const SizedBox(height: 6),
          PocketTextField(
            key: const ValueKey('goal-target-field'),
            controller: targetController,
            placeholder: '10000.00',
            money: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            maxLength: 12,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
          Text(
            'Starting saved amount (optional)',
            style: textStyle(context, size: 13, color: p.secondary),
          ),
          const SizedBox(height: 6),
          PocketTextField(
            key: const ValueKey('goal-saved-field'),
            controller: savedController,
            placeholder: '0.00',
            money: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            maxLength: 12,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: 14),
          Surface(
            padding: EdgeInsets.zero,
            child: GroupRow(
              'Target date',
              subtitle: targetDate == null ? 'Optional' : shortDate(targetDate!),
              icon: CupertinoIcons.calendar,
              last: true,
              onTap: _pickTargetDate,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Icon',
            style: textStyle(context, size: 13, color: p.secondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in const [
                'savings',
                'home',
                'travel',
                'school',
                'tech',
                'health',
                'gift',
                'pets',
                'other',
              ])
                Press(
                  onPressed: () => setState(() => icon = item),
                  color: icon == item ? p.tint : p.surface,
                  radius: 14,
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    categoryIcon(item),
                    size: 20,
                    color: icon == item ? p.accent : p.secondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Color',
            style: textStyle(context, size: 13, color: p.secondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in walletColors)
                Press(
                  onPressed: () => setState(() => color = c),
                  color: color == c ? p.tint : p.surface,
                  radius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: categoryColor(context, icon, colorOverride: c),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        c[0].toUpperCase() + c.substring(1),
                        style: textStyle(
                          context,
                          size: 13,
                          weight: color == c ? FontWeight.w600 : FontWeight.w400,
                          color: color == c ? p.accent : p.ink,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          ErrorLine(error ?? widget.app.storageError),
          PrimaryButton(
            widget.goal == null ? 'Save goal' : 'Update goal',
            onPressed: submitting ? null : _save,
          ),
        ],
      ),
    );
  }
}

class PlanGoalsCard extends StatelessWidget {
  const PlanGoalsCard({
    super.key,
    required this.ledger,
    required this.onOpenGoals,
  });

  final Ledger ledger;
  final VoidCallback onOpenGoals;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final active = ledger.activeGoals.where((g) => !g.archived).toList();
    return Surface(
      key: const ValueKey('plan-goals-card'),
      elevated: p.premium,
      padding: EdgeInsets.zero,
      child: Press(
        onPressed: onOpenGoals,
        label: 'Savings goals',
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            IconTile(CupertinoIcons.flag_fill, color: p.accent, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Savings goals',
                    style: textStyle(context, size: 15, weight: FontWeight.w700),
                  ),
                  Text(
                    active.isEmpty
                        ? 'Create virtual envelopes for targets'
                        : '${active.length} active · ${money(ledger.totalEarmarkedCentavos)} earmarked',
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_right, size: 16, color: p.secondary),
          ],
        ),
      ),
    );
  }
}
