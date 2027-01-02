import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';

import '../app_controller.dart';
import '../domain/ledger.dart';
import '../domain/milestones.dart';
import 'design.dart';
import 'wallet_card.dart';

Future<void> showMilestonesSheet(BuildContext context, AppController app) =>
    showPocketSheet<void>(
      context: context,
      builder: (ctx) {
        final earned = PonPonMilestones.earned(app.ledger, now: app.clock());
        return SheetFrame(
          title: 'Milestones',
          subtitle:
              '${earned.length} of ${PonPonMilestone.values.length} unlocked',
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              for (final milestone in PonPonMilestone.values) ...[
                _MilestoneRow(
                  milestone: milestone,
                  earned: earned.contains(milestone),
                ),
                if (milestone != PonPonMilestone.values.last)
                  const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );

class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({required this.milestone, required this.earned});
  final PonPonMilestone milestone;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      label:
          '${milestone.title}. ${earned ? 'Earned' : 'Locked'}. ${milestone.description}',
      child: Surface(
        padding: const EdgeInsets.all(14),
        elevated: true,
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: earned ? p.tint : p.background,
                shape: BoxShape.circle,
                border: Border.all(
                  color: earned ? p.accent.withValues(alpha: .35) : p.line,
                ),
              ),
              child: Icon(
                milestone.icon,
                color: earned ? p.accent : p.secondary,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    milestone.title,
                    style: textStyle(context, size: 15, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    milestone.description,
                    style: textStyle(context, size: 13, color: p.secondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              earned
                  ? CupertinoIcons.checkmark_seal_fill
                  : CupertinoIcons.lock,
              color: earned ? p.green : p.secondary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class PremiumBillsProgress extends StatelessWidget {
  const PremiumBillsProgress({super.key, required this.ledger});
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final bills = ledger.bills
        .where((bill) => !bill.deleted && bill.paymentCount != null)
        .toList();
    if (bills.isEmpty) return const SizedBox.shrink();
    final shown = bills.take(3).toList();
    return Surface(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(
                CupertinoIcons.calendar_today,
                color: p.accent,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bill installments',
                      style: textStyle(
                        context,
                        size: 16,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${bills.length} fixed-term ${bills.length == 1 ? 'bill' : 'bills'}',
                      style: textStyle(context, size: 12, color: p.secondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            _PremiumBillProgressRow(bill: shown[i], ledger: ledger),
          ],
          if (bills.length > shown.length) ...[
            const SizedBox(height: 12),
            Text(
              '+${bills.length - shown.length} more fixed-term bills',
              style: textStyle(context, size: 12, color: p.secondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _PremiumBillProgressRow extends StatelessWidget {
  const _PremiumBillProgressRow({required this.bill, required this.ledger});
  final Bill bill;
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final count = bill.paymentCount!;
    final paid = bill.paidInstallments(ledger);
    final progress = count == 0 ? 0.0 : paid / count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                bill.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textStyle(context, size: 14, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$paid of $count',
              style: textStyle(
                context,
                size: 12,
                weight: FontWeight.w600,
                tabular: true,
                color: p.secondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            key: ValueKey('bill-progress-track-${bill.id}'),
            width: double.infinity,
            height: 8,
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
                    widthFactor: progress.clamp(0.0, 1.0).toDouble(),
                    heightFactor: 1,
                    child: ColoredBox(
                      key: ValueKey('bill-progress-fill-${bill.id}'),
                      color: p.green,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Floating frosted-glass bottom navigation bar with an elevated center `+` button.
class PremiumFloatingNavBar extends StatelessWidget {
  const PremiumFloatingNavBar({
    super.key,
    required this.currentTab,
    required this.onSelectTab,
    required this.onAddEntry,
  });

  final int currentTab;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onAddEntry;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final reduced = MotionScope.of(context);
    final glassFill = p.premium
        ? (p.dark ? const Color(0xCC16181F) : const Color(0xE8FFFFFF))
        : p.surface.withValues(alpha: p.dark ? .86 : .92);
    final borderColor = p.premium
        ? (p.dark ? const Color(0x33FFFFFF) : const Color(0xFFDCD8CE))
        : (p.dark ? const Color(0x2EFFFFFF) : p.line.withValues(alpha: .95));
    final barRadius = p.premium ? 32.0 : p.cardRadius.clamp(22.0, 32.0);
    final itemRadius = (barRadius - 10).clamp(14.0, 22.0);

    Widget navItem(int index, IconData icon, IconData activeIcon, String label) {
      final selected = currentTab == index;
      return Expanded(
        child: Press(
          onPressed: () => onSelectTab(index),
          label: '$label tab${selected ? ', selected' : ''}',
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          radius: 24,
          child: AnimatedContainer(
            duration: Duration(milliseconds: reduced ? 0 : 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
            decoration: BoxDecoration(
              color: selected ? p.tint : const Color(0x00000000),
              borderRadius: BorderRadius.circular(itemRadius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? activeIcon : icon,
                  size: 21,
                  color: selected ? p.accent : p.secondary,
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: textStyle(
                      context,
                      size: 10,
                      weight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? p.accent : p.secondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(barRadius),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF000000).withValues(
                      alpha: p.dark ? .46 : .12,
                    ),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(barRadius),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: glassFill,
                      borderRadius: BorderRadius.circular(barRadius),
                      border: Border.all(color: borderColor, width: 1),
                    ),
                    child: Row(
                      children: [
                        navItem(
                          0,
                          CupertinoIcons.house,
                          CupertinoIcons.house_fill,
                          'Home',
                        ),
                        navItem(
                          1,
                          CupertinoIcons.list_bullet,
                          CupertinoIcons.list_bullet_indent,
                          'History',
                        ),
                        const SizedBox(width: 66),
                        navItem(
                          2,
                          CupertinoIcons.chart_bar,
                          CupertinoIcons.chart_bar_fill,
                          'Plan',
                        ),
                        navItem(
                          3,
                          CupertinoIcons.person_2,
                          CupertinoIcons.person_2_fill,
                          'Loans',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            child: _FloatingCenterAddButton(onPressed: onAddEntry),
          ),
        ],
      ),
    );
  }
}

class _FloatingCenterAddButton extends StatefulWidget {
  const _FloatingCenterAddButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_FloatingCenterAddButton> createState() =>
      _FloatingCenterAddButtonState();
}

class _FloatingCenterAddButtonState extends State<_FloatingCenterAddButton> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final reduced = MotionScope.of(context);
    return Semantics(
      button: true,
      label: 'Add an entry',
      onTap: widget.onPressed,
      child: ExcludeSemantics(
        child: Listener(
          onPointerDown: (_) {
            if (mounted) setState(() => pressed = true);
          },
          onPointerUp: (_) {
            if (mounted) setState(() => pressed = false);
          },
          onPointerCancel: (_) {
            if (mounted) setState(() => pressed = false);
          },
          child: GestureDetector(
            key: const ValueKey('premium-add-entry'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: AnimatedScale(
              scale: pressed && !reduced ? .92 : 1,
              duration: Duration(milliseconds: reduced ? 0 : (pressed ? 90 : 220)),
              curve: pressed ? Curves.easeOutCubic : Curves.easeOutBack,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.canvas.withValues(alpha: .94),
                  border: Border.all(
                    color: p.line.withValues(alpha: .45),
                    width: 1,
                  ),
                ),
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: p.premium
                          ? (p.dark
                                ? const [Color(0xFF6BA6FF), Color(0xFF3373F5)]
                                : const [Color(0xFF2B6BFF), Color(0xFF1346CF)])
                          : [
                              Color.lerp(
                                p.accent,
                                const Color(0xFFFFFFFF),
                                p.dark ? .14 : .16,
                              )!,
                              p.accent,
                            ],
                    ),
                    border: Border.all(
                      color: const Color(0x4DFFFFFF),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.accent.withValues(alpha: p.dark ? .42 : .35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    CupertinoIcons.plus,
                    color: p.premium
                        ? (p.dark
                              ? const Color(0xFF071226)
                              : const Color(0xFFFFFFFF))
                        : p.onAccent,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive stacked physical wallet deck on the Premium Home screen.
class WalletCardDeck extends StatefulWidget {
  const WalletCardDeck({
    super.key,
    required this.app,
    required this.wallets,
    required this.onAddWallet,
    required this.onManageWallets,
    required this.onEditWallet,
    required this.onOpenQuickActions,
  });

  final AppController app;
  final List<Wallet> wallets;
  final VoidCallback onAddWallet;
  final VoidCallback onManageWallets;
  final ValueChanged<Wallet> onEditWallet;
  final ValueChanged<Wallet> onOpenQuickActions;

  @override
  State<WalletCardDeck> createState() => _WalletCardDeckState();
}

class _WalletCardDeckState extends State<WalletCardDeck>
    with TickerProviderStateMixin {
  String? focusedId;
  bool spread = false;
  double dragOffsetY = 0;
  double _springFromY = 0;
  bool _cycling = false;
  bool _swapped = false;
  double _cycleStartY = 0;
  double _cycleExitY = 0;
  double _cycleSettleStartY = 0;
  String _cycleTargetId = '';

  late final AnimationController _springController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..addListener(_onSpringTick);

  late final AnimationController _handoffController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )
    ..addListener(_onHandoffTick)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _cycling = false;
          _swapped = false;
          dragOffsetY = 0;
        });
      }
    });

  void _onSpringTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_springController.value);
    setState(() => dragOffsetY = lerpDouble(_springFromY, 0, t) ?? 0);
  }

  void _onHandoffTick() {
    if (!mounted || !_cycling) return;
    final v = _handoffController.value;
    setState(() {
      if (v < 0.46) {
        final t = Curves.easeOutCubic.transform((v / 0.46).clamp(0.0, 1.0));
        dragOffsetY = lerpDouble(_cycleStartY, _cycleExitY, t) ?? 0;
      } else {
        if (!_swapped) {
          _swapped = true;
          focusedId = _cycleTargetId;
        }
        final t = Curves.easeOutCubic.transform(
          ((v - 0.46) / 0.54).clamp(0.0, 1.0),
        );
        dragOffsetY = lerpDouble(_cycleSettleStartY, 0.0, t) ?? 0;
      }
    });
  }

  void _springBack(bool reduced) {
    if (reduced || dragOffsetY.abs() < 0.5) {
      if (dragOffsetY != 0) setState(() => dragOffsetY = 0);
      return;
    }
    _springFromY = dragOffsetY;
    _springController.forward(from: 0);
  }

  void _cycleWallet(
    List<Wallet> wallets,
    String activeFocusedId,
    int delta,
    bool reduced,
  ) {
    if (wallets.length < 2) return;
    final index = wallets.indexWhere((w) => w.id == activeFocusedId);
    final safeIndex = index < 0 ? 0 : index;
    final nextIndex = (safeIndex + delta + wallets.length) % wallets.length;
    final nextId = wallets[nextIndex].id;
    unawaited(widget.app.selectionHapticIfEnabled());
    _springController.stop();
    _handoffController.stop();
    if (reduced) {
      setState(() {
        _cycling = false;
        _swapped = false;
        dragOffsetY = 0;
        focusedId = nextId;
      });
      return;
    }
    setState(() {
      _cycling = true;
      _swapped = false;
      _cycleTargetId = nextId;
      _cycleStartY = dragOffsetY;
      _cycleExitY = delta > 0 ? -116.0 : 116.0;
      _cycleSettleStartY = delta > 0 ? 18.0 : -18.0;
    });
    _handoffController.forward(from: 0);
  }

  @override
  void dispose() {
    _springController.dispose();
    _handoffController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final wallets = widget.wallets;
    final reduced = MotionScope.of(context);

    final activeFocusedId =
        wallets.any((w) => w.id == focusedId) ? focusedId : wallets.firstOrNull?.id;

    // Put background cards first and focused card last (front of stack).
    final ordered = <Wallet>[
      for (final w in wallets)
        if (w.id != activeFocusedId) w,
      for (final w in wallets)
        if (w.id == activeFocusedId) w,
    ];

    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final cardHeight = 188.0 + (scale - 1.0) * 76.0;
    final step = 50.0 + (scale - 1.0) * 18.0;
    final dragProgress = (dragOffsetY.abs() / 110.0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Your cards',
                style: textStyle(context, size: 19, weight: FontWeight.w700),
              ),
            ),
            if (wallets.length > 1) ...[
              Press(
                key: const ValueKey('wallet-deck-spread-toggle'),
                label: spread ? 'Stack cards' : 'Spread all cards',
                color: p.surface,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                radius: 20,
                onPressed: () {
                  unawaited(widget.app.selectionHapticIfEnabled());
                  setState(() => spread = !spread);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      spread
                          ? CupertinoIcons.rectangle_stack
                          : CupertinoIcons.square_stack_3d_up,
                      size: 14,
                      color: p.accent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      spread ? 'Stack' : 'Spread',
                      style: textStyle(
                        context,
                        size: 12,
                        weight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
            ],
            Press(
              key: const ValueKey('wallet-deck-manage'),
              label: 'Manage wallets',
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              onPressed: widget.onManageWallets,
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
        const SizedBox(height: 10),
        if (wallets.isEmpty)
          Press(
            key: const ValueKey('wallet-deck-empty-add'),
            onPressed: widget.onAddWallet,
            padding: EdgeInsets.zero,
            radius: 22,
            child: Surface(
              elevated: true,
              child: Row(
                children: [
                  IconTile(CupertinoIcons.creditcard, color: p.accent, size: 46),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add your first card',
                          style: textStyle(
                            context,
                            size: 16,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Create a Cash, GCash, Maya, or bank card to track balances.',
                          style: textStyle(
                            context,
                            size: 13,
                            color: p.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(CupertinoIcons.plus_circle_fill, color: p.accent, size: 24),
                ],
              ),
            ),
          )
        else
          AnimatedSwitcher(
            duration: Duration(milliseconds: reduced ? 0 : 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            child: spread
                ? Column(
                    key: const ValueKey('wallet-deck-spread'),
                    children: [
                      for (var i = 0; i < ordered.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final w = ordered[i];
                            final calc = widget.app.ledger.calculate(w);
                            return WalletCard(
                              key: ValueKey('wallet-deck-spread-card-${w.id}'),
                              wallet: w,
                              balance: calc.balance,
                              inflow: calc.income + calc.incoming,
                              outflow: calc.expenses + calc.outgoing,
                              masked: widget.app.hideBalances,
                              onTap: () => widget.onOpenQuickActions(w),
                              onLongPress: () => widget.onEditWallet(w),
                            );
                          },
                        ),
                      ],
                    ],
                  )
                : Column(
                    key: const ValueKey('wallet-deck-stacked'),
                    children: [
                      SizedBox(
                        height: (ordered.length - 1) * step + cardHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (var i = 0; i < ordered.length; i++)
                              Builder(
                                builder: (context) {
                                  final w = ordered[i];
                                  final isFront = i == ordered.length - 1;
                                  final calc = widget.app.ledger.calculate(w);
                                  final depthFromFront = ordered.length - 1 - i;
                                  final baseScale =
                                      (1.0 - depthFromFront * .025).clamp(
                                        .88,
                                        1.0,
                                      );
                                  final effectiveScale = isFront
                                      ? (reduced ? 1.0 : 1.0 - dragProgress * .04)
                                      : (baseScale +
                                                (reduced
                                                    ? 0
                                                    : dragProgress *
                                                          (i ==
                                                                  ordered.length -
                                                                      2
                                                              ? .022
                                                              : .010)))
                                            .clamp(.88, 1.0);
                                  final backLift = isFront || reduced
                                      ? 0.0
                                      : dragProgress *
                                            (i == ordered.length - 2
                                                ? 14.0
                                                : 6.0);
                                  Widget card = WalletCard(
                                    key: ValueKey('wallet-deck-card-${w.id}'),
                                    wallet: w,
                                    balance: calc.balance,
                                    inflow: calc.income + calc.incoming,
                                    outflow: calc.expenses + calc.outgoing,
                                    masked: widget.app.hideBalances,
                                    headerShowsBalance: !isFront,
                                    onTap: () {
                                      if (!isFront) {
                                        unawaited(
                                          widget.app.selectionHapticIfEnabled(),
                                        );
                                        _springController.stop();
                                        setState(() {
                                          dragOffsetY = 0;
                                          focusedId = w.id;
                                        });
                                      } else {
                                        widget.onOpenQuickActions(w);
                                      }
                                    },
                                    onLongPress: () => widget.onEditWallet(w),
                                  );
                                  if (isFront &&
                                      ordered.length > 1 &&
                                      activeFocusedId != null) {
                                    final tilt = reduced
                                        ? 0.0
                                        : (dragOffsetY / 130.0) * 0.16;
                                    final dy = reduced
                                        ? dragOffsetY * 0.25
                                        : dragOffsetY;
                                    final frontMatrix = Matrix4.identity()
                                      ..setEntry(3, 2, 0.0012)
                                      ..rotateX(tilt);
                                    card = GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onVerticalDragStart: (_) {
                                        _springController.stop();
                                        _handoffController.stop();
                                        if (_cycling) {
                                          setState(() {
                                            _cycling = false;
                                            _swapped = false;
                                          });
                                        }
                                      },
                                      onVerticalDragUpdate: (details) {
                                        setState(() {
                                          dragOffsetY =
                                              (dragOffsetY + details.delta.dy)
                                                  .clamp(-130.0, 130.0);
                                        });
                                      },
                                      onVerticalDragEnd: (details) {
                                        final v = details.primaryVelocity ?? 0;
                                        if (dragOffsetY < -42 || v < -320) {
                                          _cycleWallet(
                                            wallets,
                                            activeFocusedId,
                                            1,
                                            reduced,
                                          );
                                        } else if (dragOffsetY > 42 ||
                                            v > 320) {
                                          _cycleWallet(
                                            wallets,
                                            activeFocusedId,
                                            -1,
                                            reduced,
                                          );
                                        } else {
                                          _springBack(reduced);
                                        }
                                      },
                                      onVerticalDragCancel: () =>
                                          _springBack(reduced),
                                      child: Transform.translate(
                                        offset: Offset(0, dy),
                                        child: Transform(
                                          alignment: Alignment.center,
                                          transform: frontMatrix,
                                          child: Opacity(
                                            opacity: _cycling && !_swapped
                                                ? (1.0 -
                                                          (_handoffController
                                                                      .value /
                                                                  0.46) *
                                                              0.45)
                                                      .clamp(0.55, 1.0)
                                                : 1.0,
                                            child: card,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                  return AnimatedPositioned(
                                    key: ValueKey('wallet-deck-pos-${w.id}'),
                                    duration: Duration(
                                      milliseconds: reduced
                                          ? 0
                                          : (isFront &&
                                                    dragOffsetY != 0 &&
                                                    !_cycling
                                                ? 60
                                                : 280),
                                    ),
                                    curve: Curves.easeOutCubic,
                                    top: (i * step - backLift).clamp(
                                      0.0,
                                      double.infinity,
                                    ),
                                    left: 0,
                                    right: 0,
                                    child: AnimatedScale(
                                      duration: Duration(
                                        milliseconds: reduced ? 0 : 220,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      scale: effectiveScale,
                                      alignment: Alignment.topCenter,
                                      child: card,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      if (ordered.length > 1) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Swipe up/down or tap a card',
                          textAlign: TextAlign.center,
                          style: textStyle(
                            context,
                            size: 12,
                            color: p.secondary,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
      ],
    );
  }
}

Future<void> showWalletQuickActionsSheet(
  BuildContext context, {
  required AppController app,
  required Wallet wallet,
  required VoidCallback onLogWithWallet,
  required VoidCallback onTransferFromWallet,
  required VoidCallback onViewTransactions,
  required VoidCallback onCheckBalance,
  required VoidCallback onCustomizeCard,
  required VoidCallback onManageWallet,
}) {
  final calc = app.ledger.calculate(wallet);
  return showPocketSheet<void>(
    context: context,
    builder: (ctx) => SheetFrame(
      title: wallet.label,
      subtitle: 'Quick actions · manual records',
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          WalletCard(
            wallet: wallet,
            balance: calc.balance,
            inflow: calc.income + calc.incoming,
            outflow: calc.expenses + calc.outgoing,
            masked: app.hideBalances,
            compact: true,
          ),
          const SizedBox(height: 16),
          Surface(
            padding: EdgeInsets.zero,
            elevated: true,
            child: Column(
              children: [
                GroupRow(
                  'Record entry with ${wallet.label}',
                  icon: CupertinoIcons.plus_circle,
                  onTap: () {
                    Navigator.pop(ctx);
                    onLogWithWallet();
                  },
                ),
                GroupRow(
                  'Transfer from ${wallet.label}',
                  icon: CupertinoIcons.arrow_right_arrow_left,
                  onTap: () {
                    Navigator.pop(ctx);
                    onTransferFromWallet();
                  },
                ),
                GroupRow(
                  'View transactions',
                  subtitle: 'Filter History to ${wallet.label}',
                  icon: CupertinoIcons.list_bullet,
                  onTap: () {
                    Navigator.pop(ctx);
                    onViewTransactions();
                  },
                ),
                GroupRow(
                  'Check balance',
                  icon: CupertinoIcons.checkmark_circle,
                  onTap: () {
                    Navigator.pop(ctx);
                    onCheckBalance();
                  },
                ),
                GroupRow(
                  'Customize card & settings',
                  icon: CupertinoIcons.paintbrush,
                  onTap: () {
                    Navigator.pop(ctx);
                    onCustomizeCard();
                  },
                ),
                GroupRow(
                  'Open wallet details',
                  icon: CupertinoIcons.slider_horizontal_3,
                  last: true,
                  onTap: () {
                    Navigator.pop(ctx);
                    onManageWallet();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class PremiumMilestoneOverlay extends StatefulWidget {
  const PremiumMilestoneOverlay({super.key, required this.app});
  final AppController app;

  @override
  State<PremiumMilestoneOverlay> createState() =>
      _PremiumMilestoneOverlayState();
}

class _PremiumMilestoneOverlayState extends State<PremiumMilestoneOverlay>
    with SingleTickerProviderStateMixin {
  Timer? timer;
  int? activeId;
  int? dismissedId;
  late final AnimationController timeline;
  _ConfettiPainter? confetti;

  @override
  void initState() {
    super.initState();
    timeline = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    widget.app.addListener(changed);
    changed();
  }

  bool get _reducedMotion =>
      widget.app.ledger.preferences.reduceMotion ||
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations;

  void changed() {
    final event = widget.app.milestoneReward;
    if (event == null) {
      timer?.cancel();
      activeId = null;
      timeline.stop();
      timeline.value = 0;
      confetti = null;
      return;
    }
    if (event.id == activeId) return;
    activeId = event.id;
    dismissedId = null;
    timer?.cancel();
    timeline.stop();
    timeline.value = 0;
    final hasMilestone =
        event.milestone != null || event.kind != MilestoneRewardKind.saved;
    timeline.duration = Duration(milliseconds: hasMilestone ? 1300 : 480);
    confetti = hasMilestone
        ? _ConfettiPainter(animation: timeline, seed: event.id)
        : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.app.milestoneReward?.id != event.id) return;
      if (_reducedMotion) {
        timeline.value = 1;
      } else {
        timeline.forward(from: 0);
      }
    });
    timer = Timer(const Duration(milliseconds: 3400), () {
      if (mounted) {
        widget.app.clearMilestoneReward(event.id);
        widget.app.clearFeedback();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.app.removeListener(changed);
    timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.app.milestoneReward;
    if (event == null ||
        dismissedId == event.id ||
        !Palette.of(context).premium) {
      return const SizedBox.shrink();
    }
    final p = Palette.of(context);
    final hasMilestone =
        event.milestone != null || event.kind != MilestoneRewardKind.saved;
    final entryFade = Interval(
      0,
      hasMilestone ? .18 : .14,
      curve: Curves.easeOutCubic,
    );
    return Positioned(
      left: 20,
      right: 20,
      top: MediaQuery.paddingOf(context).top + 56,
      child: Dismissible(
        key: ValueKey('premium-reward-${event.id}'),
        direction: DismissDirection.horizontal,
        movementDuration: MotionScope.of(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        resizeDuration: MotionScope.of(context)
            ? null
            : const Duration(milliseconds: 180),
        onDismissed: (_) {
          setState(() => dismissedId = event.id);
          widget.app.clearMilestoneReward(event.id);
          widget.app.clearFeedback();
        },
        child: Semantics(
          liveRegion: true,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: timeline,
              builder: (context, _) {
                final progress = timeline.value;
                final artScale = hasMilestone
                    ? Curves.easeOutBack.transform(
                        (progress / .55).clamp(0.0, 1.0),
                      )
                    : Curves.easeOutCubic.transform(
                        (progress / .45).clamp(0.0, 1.0),
                      );
                final subtitle = event.milestone == null
                    ? switch (event.kind) {
                        MilestoneRewardKind.saved =>
                          'Your everyday entry is in the ledger.',
                        MilestoneRewardKind.billCompleted =>
                          'Every installment is accounted for.',
                        MilestoneRewardKind.loanCompleted =>
                          'The final repayment is recorded.',
                        MilestoneRewardKind.goalCompleted =>
                          'You reached 100% of your savings goal.',
                      }
                    : 'Milestone · ${event.milestone!.title}';
                return Opacity(
                  opacity: entryFade.transform(progress),
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: p.accent.withValues(alpha: .42),
                        width: 1.2,
                      ),
                      boxShadow: p.cardShadows,
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        Transform.scale(
                          key: const ValueKey('premium-reward-art'),
                          scale: artScale,
                          child: SizedBox(
                            width: 56,
                            height: 56,
                            child: Stack(
                              alignment: Alignment.center,
                              clipBehavior: Clip.none,
                              children: [
                                if (hasMilestone && confetti != null)
                                  RepaintBoundary(
                                    child: CustomPaint(
                                      key: const ValueKey('premium-confetti'),
                                      size: const Size(56, 56),
                                      painter: confetti,
                                    ),
                                  ),
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: hasMilestone
                                        ? p.tint
                                        : p.greenTint,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    event.milestone?.icon ??
                                        CupertinoIcons.checkmark_circle_fill,
                                    size: 26,
                                    color: hasMilestone ? p.accent : p.green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                event.title,
                                style: textStyle(
                                  context,
                                  size: 15,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                style: textStyle(
                                  context,
                                  size: 13,
                                  color: p.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.app.feedbackUndo)
                          Press(
                            label: 'Undo last change',
                            onPressed: widget.app.busy
                                ? null
                                : () async {
                                    if (widget.app.busy ||
                                        !widget.app.feedbackUndo) {
                                      return;
                                    }
                                    await widget.app.undo();
                                  },
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Text(
                              'Undo',
                              style: textStyle(
                                context,
                                size: 14,
                                weight: FontWeight.w600,
                                color: p.accent,
                              ),
                            ),
                          ),
                        Press(
                          label: 'Dismiss milestone celebration',
                          padding: const EdgeInsets.all(12),
                          onPressed: () {
                            widget.app.clearMilestoneReward(event.id);
                            widget.app.clearFeedback();
                          },
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 17,
                            color: p.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Particle {
  const _Particle(this.angle, this.distance, this.size, this.color);
  final double angle, distance, size;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.animation, required int seed})
    : particles = _build(seed),
      super(repaint: animation);

  final Animation<double> animation;
  final List<_Particle> particles;

  static List<_Particle> _build(int seed) {
    final random = math.Random(seed);
    const palette = [
      Color(0xFF1B56E8),
      Color(0xFF34D38B),
      Color(0xFFF3C97A),
      Color(0xFF60A5FA),
    ];
    return List.generate(
      10,
      (i) => _Particle(
        (math.pi * 2 * i) / 10 + (random.nextDouble() - .5) * .3,
        24 + random.nextDouble() * 14,
        2.2 + random.nextDouble() * 1.8,
        palette[i % palette.length],
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final t = Curves.easeOutCubic.transform(animation.value);
    final alpha = (math.sin(math.pi * animation.value)).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    for (final p in particles) {
      final pos = center + Offset(math.cos(p.angle), math.sin(p.angle)) * (p.distance * t);
      canvas.drawCircle(
        pos,
        p.size,
        Paint()..color = p.color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.particles != particles;
}
