part of 'screens.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => OnboardingPage(app: app);
}

class _OnboardingWalletPreset {
  const _OnboardingWalletPreset({
    required this.cardStyle,
    required this.label,
    required this.color,
    this.icon = 'wallet',
  });

  final String cardStyle;
  final String label;
  final String color;
  final String icon;
}

const _onboardingWalletPresets = <_OnboardingWalletPreset>[
  _OnboardingWalletPreset(
    cardStyle: 'cash',
    label: 'Cash',
    color: 'green',
    icon: 'cash',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'gcash',
    label: 'GCash',
    color: 'blue',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'maya',
    label: 'Maya',
    color: 'green',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'maribank',
    label: 'MariBank',
    color: 'amber',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'gotyme',
    label: 'GoTyme',
    color: 'blue',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'bpi',
    label: 'BPI',
    color: 'rose',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'bdo',
    label: 'BDO',
    color: 'blue',
  ),
  _OnboardingWalletPreset(
    cardStyle: 'unionbank',
    label: 'UnionBank',
    color: 'amber',
  ),
];

/// Four-step guided onboarding flow, also replayable from Settings.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.app,
    this.replay = false,
    this.initialStep = 0,
  });

  final AppController app;
  final bool replay;
  final int initialStep;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const int _totalSteps = 4;

  late int _step = widget.initialStep.clamp(0, _totalSteps - 1);
  final ScrollController _scroll = ScrollController();
  final Map<String, TextEditingController> _openingControllers = {};
  final Set<String> _dirtyOpenings = {};
  String? _walletError;
  bool? _notificationsGranted;
  String? _notificationStatus;
  bool _notifBusy = false;

  @override
  void dispose() {
    _scroll.dispose();
    for (final controller in _openingControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _openingControllerFor(Wallet wallet) {
    final existing = _openingControllers[wallet.id];
    if (existing != null) return existing;
    final cents = widget.app.ledger.openings[wallet] ?? 0;
    final controller = TextEditingController(
      text: cents > 0 ? (cents / 100).toStringAsFixed(2) : '',
    );
    _openingControllers[wallet.id] = controller;
    return controller;
  }

  int _previewOpeningFor(Wallet wallet) {
    final raw = _openingControllers[wallet.id]?.text.trim();
    if (raw != null && raw.isNotEmpty) {
      try {
        return parseMoney(raw, allowZero: true);
      } on LedgerException {
        return widget.app.ledger.openings[wallet] ?? 0;
      }
    }
    return widget.app.ledger.openings[wallet] ?? 0;
  }

  Future<bool> _commitOpeningBalances() async {
    if (_dirtyOpenings.isEmpty) return true;
    setState(() => _walletError = null);
    for (final wallet in widget.app.ledger.availableWallets) {
      if (!_dirtyOpenings.contains(wallet.id)) continue;
      final raw = _openingControllers[wallet.id]?.text.trim() ?? '';
      try {
        final cents = raw.isEmpty ? 0 : parseMoney(raw, allowZero: true);
        if ((widget.app.ledger.openings[wallet] ?? 0) != cents) {
          final ok = await widget.app.setOpening(wallet, cents);
          widget.app.clearFeedback();
          if (!ok) {
            if (mounted) {
              setState(() => _walletError = widget.app.storageError);
            }
            return false;
          }
        }
        _dirtyOpenings.remove(wallet.id);
      } on LedgerException catch (e) {
        if (mounted) {
          setState(
            () => _walletError = '${wallet.label}: ${e.message}',
          );
        }
        return false;
      }
    }
    return true;
  }

  Wallet? _matchingWallet(_OnboardingWalletPreset preset) {
    final lower = preset.label.toLowerCase();
    for (final w in widget.app.ledger.availableWallets) {
      if (w.label.toLowerCase() == lower ||
          resolveWalletCardStyle(w) == preset.cardStyle) {
        return w;
      }
    }
    return null;
  }

  Future<void> _togglePresetWallet(_OnboardingWalletPreset preset) async {
    if (widget.app.busy) return;
    setState(() => _walletError = null);
    await widget.app.selectionHapticIfEnabled();
    final existing = _matchingWallet(preset);
    if (existing != null) {
      if (widget.app.ledger.availableWallets.length <= 1) {
        setState(
          () => _walletError = 'Keep at least one active wallet.',
        );
        return;
      }
      final ok = await widget.app.removeWallet(existing, pauseAllowance: true);
      widget.app.clearFeedback();
      if (!ok && mounted) {
        setState(() => _walletError = widget.app.storageError);
      }
      return;
    }

    // Re-activate an archived match if present so names stay clean.
    for (final archived in widget.app.ledger.wallets) {
      if (archived.archived &&
          archived.label.toLowerCase() == preset.label.toLowerCase()) {
        final ok = await widget.app.restoreWallet(archived);
        widget.app.clearFeedback();
        if (!ok && mounted) {
          setState(() => _walletError = widget.app.storageError);
        }
        return;
      }
    }

    final wallet = Wallet(
      id: newId(),
      label: preset.label,
      icon: preset.icon,
      color: preset.color,
      cardStyle: preset.cardStyle,
    );
    final ok = await widget.app.setWallet(wallet);
    widget.app.clearFeedback();
    if (!ok && mounted) {
      setState(() => _walletError = widget.app.storageError);
    }
  }

  Future<void> _goToStep(int target) async {
    if (_step == 2 && target != 2) {
      final saved = await _commitOpeningBalances();
      if (!saved || !mounted) return;
    }
    await widget.app.selectionHapticIfEnabled();
    if (!mounted) return;
    widget.app.clearFeedback();
    setState(() => _step = target.clamp(0, _totalSteps - 1));
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  Future<void> _finish() async {
    if (_step == 2) {
      final saved = await _commitOpeningBalances();
      if (!saved || !mounted) return;
    }
    await widget.app.selectionHapticIfEnabled();
    if (widget.replay) {
      if (mounted) Navigator.pop(context);
      return;
    }
    await widget.app.preferences(
      widget.app.ledger.preferences.copy(welcomed: true),
    );
  }

  Future<void> _enableNotifications() async {
    if (_notifBusy || widget.app.busy) return;
    setState(() => _notifBusy = true);
    try {
      final bridge = widget.app.bridge;
      if (bridge == null) {
        if (mounted) {
          setState(() {
            _notificationsGranted = false;
            _notificationStatus =
                'Notifications are available on Android devices. You can configure them later in Settings.';
          });
        }
        return;
      }
      final granted = await bridge.requestReminderPermission();
      if (granted) {
        await bridge.setReminder(enabled: true, minuteOfDay: 20 * 60);
        await widget.app.confirmHapticIfEnabled();
        if (mounted) {
          setState(() {
            _notificationsGranted = true;
            _notificationStatus =
                'Enabled! Daily reminder set for 8:00 PM alongside bill due alerts.';
          });
        }
      } else if (mounted) {
        setState(() {
          _notificationsGranted = false;
          _notificationStatus =
              'Not enabled yet — you can turn this on anytime in Settings.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _notificationsGranted = false;
          _notificationStatus =
              'Not enabled yet — you can change this anytime in Settings.';
        });
      }
    } finally {
      if (mounted) setState(() => _notifBusy = false);
    }
  }

  Widget _stepDots(BuildContext context, Palette p) {
    final reduced = MotionScope.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < _totalSteps; i++) ...[
          AnimatedContainer(
            duration: Duration(milliseconds: reduced ? 0 : 180),
            curve: Curves.easeOutCubic,
            width: i == _step ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == _step
                  ? p.accent
                  : i < _step
                  ? p.accent.withValues(alpha: .42)
                  : p.line,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          if (i < _totalSteps - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }

  Widget _buildWelcomeStep(BuildContext context, Palette p) {
    final largeType = MediaQuery.textScalerOf(context).scale(1) > 1.25;
    return Column(
      key: const ValueKey('onboarding-step-0'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset(
              'assets/branding/ponpon-icon.png',
              width: largeType ? 56 : 78,
              height: largeType ? 56 : 78,
              cacheWidth: 160,
              semanticLabel: 'Ponpon wallet app icon',
            ),
          ),
        ),
        SizedBox(height: largeType ? 14 : 22),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Ponpon',
            textAlign: TextAlign.center,
            style: textStyle(context, size: 35, weight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Budget & Expenses',
          textAlign: TextAlign.center,
          style: textStyle(
            context,
            size: largeType ? 17 : 20,
            color: p.secondary,
          ),
        ),
        SizedBox(height: largeType ? 18 : 26),
        Surface(
          padding: EdgeInsets.zero,
          child: Column(
            children: const [
              GroupRow(
                'Record it in a moment',
                subtitle:
                    'Enter an amount. Tap Paid with Cash or Paid with GCash to finish.',
                icon: CupertinoIcons.hand_draw,
              ),
              GroupRow(
                'Start from your home screen',
                subtitle:
                    'A category widget takes you straight to the keypad.',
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
        const SizedBox(height: 22),
        ErrorLine(widget.app.storageError),
        PrimaryButton(
          widget.replay ? 'Next' : 'Get started',
          key: const ValueKey('onboarding-next'),
          onPressed: widget.app.busy ? null : () => _goToStep(1),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Press(
              key: const ValueKey('welcome-opening-balances'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              onPressed: widget.app.busy ? null : () => _goToStep(2),
              child: Text(
                'Set opening balances',
                style: textStyle(
                  context,
                  size: 13,
                  weight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
            Press(
              key: const ValueKey('welcome-restore-backup'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              onPressed: widget.app.busy
                  ? null
                  : () async {
                      final err = await runBackupRestore(
                        context,
                        widget.app,
                        markWelcomed: !widget.replay,
                      );
                      if (err != null) {
                        widget.app.notifyFeedback(
                          err,
                          tone: FeedbackTone.warning,
                        );
                      }
                    },
              child: Text(
                'Restore a backup',
                style: textStyle(
                  context,
                  size: 13,
                  weight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Philippine pesos · Manual wallet tracking',
          textAlign: TextAlign.center,
          style: textStyle(context, size: 12, color: p.secondary),
        ),
      ],
    );
  }

  Widget _buildStyleStep(BuildContext context, Palette p) {
    final prefs = widget.app.ledger.preferences;
    final darkLocked =
        prefs.visualStyle == VisualStyle.midnight ||
        prefs.visualStyle == VisualStyle.graphite;
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;

    return Column(
      key: const ValueKey('onboarding-step-1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pick your look',
          style: textStyle(context, size: 28, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Tap any style to preview it live. You can switch themes anytime in Settings.',
          style: textStyle(context, size: 15, color: p.secondary),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<String>(
            key: const ValueKey('onboarding-theme-mode'),
            groupValue: darkLocked ? 'dark' : prefs.theme,
            disabledChildren: darkLocked
                ? const {'system', 'light', 'dark'}
                : const {},
            onValueChanged: (value) {
              if (!widget.app.busy && value != null) {
                unawaited(widget.app.selectionHapticIfEnabled());
                widget.app.preferences(prefs.copy(theme: value));
              }
            },
            children: {
              for (final value in ['system', 'light', 'dark'])
                value: SegmentLabel(
                  value[0].toUpperCase() + value.substring(1),
                ),
            },
          ),
        ),
        if (darkLocked) ...[
          const SizedBox(height: 8),
          Text(
            '${visualStyleName(prefs.visualStyle)} always uses dark appearance.',
            style: textStyle(context, size: 12, color: p.secondary),
          ),
        ],
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol =
                constraints.maxWidth >= 340 &&
                MediaQuery.textScalerOf(context).scale(1) <= 1.35;
            final cardWidth = twoCol
                ? (constraints.maxWidth - 10) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final style in VisualStyle.values)
                  SizedBox(
                    width: cardWidth,
                    child: _OnboardingStyleCard(
                      style: style,
                      selected: prefs.visualStyle == style,
                      dark:
                          style == VisualStyle.midnight ||
                          style == VisualStyle.graphite ||
                          prefs.theme == 'dark' ||
                          (prefs.theme == 'system' && platformDark),
                      onTap: widget.app.busy
                          ? null
                          : () {
                              unawaited(widget.app.selectionHapticIfEnabled());
                              widget.app.preferences(
                                prefs.copy(visualStyle: style),
                              );
                            },
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          'Continue',
          key: const ValueKey('onboarding-next'),
          onPressed: widget.app.busy ? null : () => _goToStep(2),
        ),
      ],
    );
  }

  Widget _buildWalletsStep(BuildContext context, Palette p) {
    final wallets = widget.app.ledger.availableWallets;
    return Column(
      key: const ValueKey('onboarding-step-2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Your wallets',
          style: textStyle(context, size: 28, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Tap the wallets you use. Opening balances are optional.',
          style: textStyle(context, size: 15, color: p.secondary),
        ),
        const SizedBox(height: 16),
        if (wallets.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < wallets.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  SizedBox(
                    width: 244,
                    child: WalletCard(
                      wallet: wallets[i],
                      balance:
                          widget.app.ledger.calculate(wallets[i]).balance -
                          (widget.app.ledger.openings[wallets[i]] ?? 0) +
                          _previewOpeningFor(wallets[i]),
                      compact: true,
                      showFooter: false,
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'POPULAR WALLETS',
          style: textStyle(
            context,
            size: 11,
            weight: FontWeight.w700,
            color: p.secondary,
          ).copyWith(letterSpacing: 1.0),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in _onboardingWalletPresets)
              Builder(
                builder: (context) {
                  final active = _matchingWallet(preset) != null;
                  final swatch = walletCardPreset(preset.cardStyle).swatchColor;
                  return Press(
                    key: ValueKey('onboarding-wallet-${preset.cardStyle}'),
                    label:
                        '${preset.label}${active ? ', added' : ', tap to add'}',
                    color: active ? p.tint : p.surface,
                    radius: 20,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    onPressed: widget.app.busy
                        ? null
                        : () => _togglePresetWallet(preset),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: swatch,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          preset.label,
                          style: textStyle(
                            context,
                            size: 13,
                            weight: active ? FontWeight.w700 : FontWeight.w500,
                            color: active ? p.accent : p.ink,
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 4),
                          Icon(
                            CupertinoIcons.checkmark_circle_fill,
                            size: 14,
                            color: p.accent,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'OPENING BALANCES (OPTIONAL)',
          style: textStyle(
            context,
            size: 11,
            weight: FontWeight.w700,
            color: p.secondary,
          ).copyWith(letterSpacing: 1.0),
        ),
        const SizedBox(height: 8),
        Surface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < wallets.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: walletCardSwatchColor(wallets[i]),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          wallets[i].label,
                          style: textStyle(
                            context,
                            size: 15,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '₱',
                        style: textStyle(
                          context,
                          size: 15,
                          color: p.secondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 124,
                        child: PocketTextField(
                          key: ValueKey('onboarding-opening-${wallets[i].id}'),
                          controller: _openingControllerFor(wallets[i]),
                          placeholder: '0.00',
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: i == wallets.length - 1
                              ? TextInputAction.done
                              : TextInputAction.next,
                          onChanged: (_) {
                            _dirtyOpenings.add(wallets[i].id);
                            setState(() => _walletError = null);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < wallets.length - 1)
                  const Padding(
                    padding: EdgeInsets.only(left: 34),
                    child: Rule(),
                  ),
              ],
            ],
          ),
        ),
        ErrorLine(_walletError),
        const SizedBox(height: 16),
        PrimaryButton(
          'Continue',
          key: const ValueKey('onboarding-next'),
          onPressed: widget.app.busy ? null : () => _goToStep(3),
        ),
      ],
    );
  }

  Widget _buildNotificationsStep(BuildContext context, Palette p) {
    return Column(
      key: const ValueKey('onboarding-step-3'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Reminders & quick tips',
          style: textStyle(context, size: 28, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Optional on-device notifications and three gestures to know.',
          style: textStyle(context, size: 15, color: p.secondary),
        ),
        const SizedBox(height: 16),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(
                    _notificationsGranted == true
                        ? CupertinoIcons.bell_fill
                        : CupertinoIcons.bell,
                    color: _notificationsGranted == true ? p.green : p.accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bill & daily reminders',
                          style: textStyle(
                            context,
                            size: 16,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Get due-date nudges and an optional 8:00 PM check-in. 100% local.',
                          style: textStyle(
                            context,
                            size: 13,
                            color: p.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Press(
                key: const ValueKey('onboarding-enable-notifications'),
                color: _notificationsGranted == true ? p.tint : p.accent,
                radius: p.controlCorner(14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onPressed: _notifBusy || widget.app.busy
                    ? null
                    : _enableNotifications,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _notificationsGranted == true
                          ? CupertinoIcons.checkmark_circle_fill
                          : CupertinoIcons.bell,
                      size: 17,
                      color: _notificationsGranted == true
                          ? p.accent
                          : p.onAccent,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _notificationsGranted == true
                            ? 'Notifications enabled'
                            : 'Enable notifications & daily reminder',
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: textStyle(
                          context,
                          size: 14,
                          weight: FontWeight.w600,
                          color: _notificationsGranted == true
                              ? p.accent
                              : p.onAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_notificationStatus != null) ...[
                const SizedBox(height: 10),
                Text(
                  _notificationStatus!,
                  style: textStyle(
                    context,
                    size: 13,
                    color: _notificationsGranted == true
                        ? p.green
                        : p.secondary,
                  ),
                ),
              ] else ...[
                const SizedBox(height: 6),
                Center(
                  child: Press(
                    key: const ValueKey('onboarding-notifications-later'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    onPressed: widget.app.busy ? null : _finish,
                    child: Text(
                      'Maybe later',
                      style: textStyle(
                        context,
                        size: 13,
                        weight: FontWeight.w600,
                        color: p.secondary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Surface(
          padding: EdgeInsets.zero,
          child: Column(
            children: const [
              GroupRow(
                'Tap + from any tab',
                subtitle: 'Log fast with inline + and − math.',
                icon: CupertinoIcons.plus_circle,
              ),
              GroupRow(
                'Swipe wallet cards up or down',
                subtitle: 'Flip through your stacked cards on Home (Premium).',
                icon: CupertinoIcons.rectangle_stack,
              ),
              GroupRow(
                'Swipe any entry left or right',
                subtitle: 'Left to delete with Undo, right to repeat.',
                icon: CupertinoIcons.arrow_left_right,
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          widget.replay ? 'Done' : 'Start using PonPon',
          key: const ValueKey('onboarding-finish'),
          onPressed: widget.app.busy ? null : _finish,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.app,
      builder: (context, _) {
        final p = Palette.of(context);
        final reduced = MotionScope.of(context);
        final Widget content = switch (_step) {
          0 => _buildWelcomeStep(context, p),
          1 => _buildStyleStep(context, p),
          2 => _buildWalletsStep(context, p),
          _ => _buildNotificationsStep(context, p),
        };
        return CupertinoPageScaffold(
          backgroundColor: p.canvas,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _step > 0
                                  ? Press(
                                      key: const ValueKey('onboarding-back'),
                                      label: 'Back',
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                      onPressed: widget.app.busy
                                          ? null
                                          : () => _goToStep(_step - 1),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            CupertinoIcons.back,
                                            size: 18,
                                            color: p.accent,
                                          ),
                                          Flexible(
                                            child: Text(
                                              'Back',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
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
                                    )
                                  : widget.replay
                                  ? Press(
                                      label: 'Close',
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                      onPressed: () => Navigator.pop(context),
                                      child: Text(
                                        'Close',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textStyle(
                                          context,
                                          size: 14,
                                          weight: FontWeight.w600,
                                          color: p.secondary,
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: _stepDots(context, p),
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Press(
                                key: const ValueKey('onboarding-skip'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                onPressed: widget.app.busy ? null : _finish,
                                child: Text(
                                  widget.replay ? 'Done' : 'Skip',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textStyle(
                                    context,
                                    size: 14,
                                    weight: FontWeight.w600,
                                    color: p.secondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                        child: AnimatedSwitcher(
                          duration: Duration(milliseconds: reduced ? 0 : 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) => reduced
                              ? child
                              : FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(.04, 0),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                          child: content,
                        ),
                      ),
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
}

class _OnboardingStyleCard extends StatelessWidget {
  const _OnboardingStyleCard({
    required this.style,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final VisualStyle style;
  final bool selected;
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final preview = Palette(dark, style);
    final tag = switch (style) {
      VisualStyle.premium => 'Cards & glass',
      VisualStyle.original => 'Warm & purple',
      VisualStyle.powderBlue => 'Airy & sky',
      VisualStyle.notebook => 'Paper & ink',
      VisualStyle.midnight => 'Always dark',
      VisualStyle.moss => 'Quiet sage',
      VisualStyle.clay => 'Sand & earth',
      VisualStyle.graphite => 'Smoky gold',
    };
    return Semantics(
      selected: selected,
      button: true,
      child: Press(
        key: ValueKey('onboarding-style-${style.name}'),
        padding: EdgeInsets.zero,
        onPressed: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(p.cardRadius),
            border: Border.all(
              color: selected ? p.accent : p.line,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (final swatch in [
                    preview.canvas,
                    preview.surface,
                    preview.accent,
                    preview.ink,
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.line, width: .8),
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (selected)
                    Icon(
                      CupertinoIcons.checkmark_circle_fill,
                      size: 17,
                      color: p.accent,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                visualStyleName(style),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle(context, size: 15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle(context, size: 12, color: p.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
