part of 'screens.dart';

String visualStyleName(VisualStyle style) => switch (style) {
  VisualStyle.premium => 'Premium',
  VisualStyle.original => 'Original',
  VisualStyle.powderBlue => 'Powder Blue',
  VisualStyle.notebook => 'Notebook',
  VisualStyle.midnight => 'Midnight',
  VisualStyle.moss => 'Moss',
  VisualStyle.clay => 'Clay',
  VisualStyle.graphite => 'Graphite',
};

String visualStyleDescription(VisualStyle style) => switch (style) {
  VisualStyle.premium =>
    'Apple-Wallet physical cards, frosted floating bar, and fluid motion.',
  VisualStyle.original => 'Warm neutrals, soft cards and familiar purple.',
  VisualStyle.powderBlue =>
    'Airy blue surfaces, quiet cloud details and generous curves.',
  VisualStyle.notebook => 'Warm paper, fine rules and classic headings.',
  VisualStyle.midnight =>
    'Deep navy, crisp edges and luminous blue details. Always dark.',
  VisualStyle.moss =>
    'Quiet sage surfaces, forest ink and rounded, low-glare controls.',
  VisualStyle.clay =>
    'Warm sand and soft terracotta with matte, balanced surfaces.',
  VisualStyle.graphite =>
    'Charcoal surfaces with smoky gold details. Always dark.',
};

class VisualStylePage extends StatelessWidget {
  const VisualStylePage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) => PocketPage(
      'Visual style',
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'A little more you',
            style: textStyle(context, size: 27, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose a look for every screen. Your entries stay the same.',
            style: textStyle(
              context,
              size: 15,
              color: Palette.of(context).secondary,
            ),
          ),
          const SizedBox(height: 20),
          for (final style in VisualStyle.values) ...[
            _StylePreview(app: app, style: style),
            const SizedBox(height: 16),
          ],
        ],
      ),
    ),
  );
}

class _StylePreview extends StatelessWidget {
  const _StylePreview({required this.app, required this.style});
  final AppController app;
  final VisualStyle style;
  @override
  Widget build(BuildContext context) {
    final selected = app.ledger.preferences.visualStyle == style;
    final dark =
        style == VisualStyle.midnight ||
        style == VisualStyle.graphite ||
        (app.ledger.preferences.theme == 'dark' ||
            (app.ledger.preferences.theme == 'system' &&
                MediaQuery.platformBrightnessOf(context) == Brightness.dark));
    final p = Palette(dark, style);
    return VisualStyleScope(
      style: style,
      child: CupertinoTheme(
        data: CupertinoTheme.of(context).copyWith(
          brightness: dark ? Brightness.dark : Brightness.light,
          primaryColor: p.accent,
          primaryContrastingColor: p.onAccent,
        ),
        child: Builder(
          builder: (context) => Semantics(
            selected: selected,
            child: Press(
              key: ValueKey('style-${style.name}'),
              label:
                  '${visualStyleName(style)}. ${visualStyleDescription(style)}',
              padding: EdgeInsets.zero,
              onPressed: app.busy
                  ? null
                  : () async {
                      final saved = await app.preferences(
                        app.ledger.preferences.copy(visualStyle: style),
                      );
                      if (!saved && context.mounted) {
                        await showCupertinoDialog<void>(
                          context: context,
                          builder: (dialogContext) => CupertinoAlertDialog(
                            title: const Text('Style could not be saved'),
                            content: Text(app.storageError ?? 'Try again.'),
                            actions: [
                              CupertinoDialogAction(
                                onPressed: () => Navigator.pop(dialogContext),
                                child: const Text('OK'),
                              ),
                            ],
                          ),
                        );
                      }
                    },
              child: style == VisualStyle.premium
                  ? _PremiumStyleCard(selected: selected)
                  : Surface(
                      detailBand:
                          style == VisualStyle.powderBlue ||
                          style == VisualStyle.notebook ||
                          style == VisualStyle.moss,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  visualStyleName(style),
                                  style: textStyle(
                                    context,
                                    size: 22,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Icon(
                                selected
                                    ? CupertinoIcons.check_mark_circled_solid
                                    : CupertinoIcons.circle,
                                color: p.accent,
                                size: 24,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            visualStyleDescription(style),
                            style: textStyle(
                              context,
                              size: 14,
                              color: p.secondary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'PREVIEW · DAILY SPENDING',
                            style: textStyle(
                              context,
                              size: 11,
                              weight: FontWeight.w600,
                              color: p.secondary,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '₱250.00',
                            style: textStyle(
                              context,
                              size: 28,
                              weight: FontWeight.w700,
                              tabular: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: p.tint,
                              borderRadius: BorderRadius.circular(
                                p.controlRadius,
                              ),
                            ),
                            child: Text(
                              'Food · Today',
                              style: textStyle(
                                context,
                                size: 14,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PremiumStyleCard extends StatelessWidget {
  const _PremiumStyleCard({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Surface(
      elevated: true,
      edgeColor: selected ? p.accent : p.line,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Premium',
                  style: textStyle(context, size: 22, weight: FontWeight.w700),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: selected ? p.accent : p.tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      selected
                          ? CupertinoIcons.checkmark_circle_fill
                          : CupertinoIcons.sparkles,
                      size: 13,
                      color: selected ? p.onAccent : p.accent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      selected ? 'ACTIVE' : 'FLAGSHIP',
                      style: textStyle(
                        context,
                        size: 10,
                        weight: FontWeight.w700,
                        color: selected ? p.onAccent : p.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            visualStyleDescription(VisualStyle.premium),
            style: textStyle(context, size: 14, color: p.secondary),
          ),
          const SizedBox(height: 14),
          // Illustrative miniature wallet deck & floating bar preview.
          MediaQuery.withNoTextScaling(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.background,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 104,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              top: 0,
                              left: 10,
                              right: 10,
                              child: Container(
                                height: 52,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF0A1411),
                                      Color(0xFF10281F),
                                    ],
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Maya',
                                      style: textStyle(
                                        context,
                                        size: 11,
                                        weight: FontWeight.w700,
                                        color: const Color(0xFFF8FAFC),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'maya',
                                      style: textStyle(
                                        context,
                                        size: 10,
                                        weight: FontWeight.w800,
                                        color: const Color(0xFF22E58A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              top: 26,
                              left: 0,
                              right: 0,
                              child: Container(
                                height: 76,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF0055D4),
                                      Color(0xFF0072F5),
                                      Color(0xFF003B9E),
                                    ],
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x28000000),
                                      blurRadius: 12,
                                      offset: Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'GCash',
                                          style: textStyle(
                                            context,
                                            size: 12,
                                            weight: FontWeight.w700,
                                            color: const Color(0xFFFFFFFF),
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          'E-WALLET',
                                          style: textStyle(
                                            context,
                                            size: 8,
                                            weight: FontWeight.w700,
                                            color: const Color(0xFF7DD3FC),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Spacer(),
                                    Text(
                                      '₱12,480.00',
                                      style: textStyle(
                                        context,
                                        size: 18,
                                        weight: FontWeight.w700,
                                        tabular: true,
                                        color: const Color(0xFFFFFFFF),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: p.surface.withValues(alpha: .92),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: p.line),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(CupertinoIcons.house_fill, size: 15, color: p.accent),
                            Icon(CupertinoIcons.list_bullet, size: 15, color: p.secondary),
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: p.accent,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                CupertinoIcons.plus,
                                size: 14,
                                color: p.onAccent,
                              ),
                            ),
                            Icon(CupertinoIcons.chart_bar, size: 15, color: p.secondary),
                            Icon(CupertinoIcons.person_2, size: 15, color: p.secondary),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
