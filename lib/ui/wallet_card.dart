import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../domain/ledger.dart';
import 'design.dart';

/// Visual tokens for a physical or metallic [WalletCard].
class WalletCardPreset {
  const WalletCardPreset({
    required this.id,
    required this.name,
    required this.wordmark,
    required this.typeLabel,
    required this.gradient,
    required this.accent,
    required this.foreground,
    required this.swatchColor,
    this.goldChip = false,
    this.isCash = false,
  });

  final String id;
  final String name;
  final String wordmark;
  final String typeLabel;
  final List<Color> gradient;
  final Color accent;
  final Color foreground;
  final Color swatchColor;
  final bool goldChip;
  final bool isCash;

  Color get secondaryForeground => foreground.withValues(alpha: .76);
}

WalletCardPreset walletCardPreset(String id) => switch (id) {
  'gcash' => const WalletCardPreset(
    id: 'gcash',
    name: 'GCash',
    wordmark: 'GCash',
    typeLabel: 'E-Wallet',
    gradient: [Color(0xFF0055D4), Color(0xFF0072F5), Color(0xFF003B9E)],
    accent: Color(0xFF7DD3FC),
    foreground: Color(0xFFFFFFFF),
    swatchColor: Color(0xFF0072F5),
  ),
  'maya' => const WalletCardPreset(
    id: 'maya',
    name: 'Maya',
    wordmark: 'maya',
    typeLabel: 'E-Wallet',
    gradient: [Color(0xFF0A1411), Color(0xFF10281F), Color(0xFF081410)],
    accent: Color(0xFF22E58A),
    foreground: Color(0xFFF8FAFC),
    swatchColor: Color(0xFF14B86E),
    goldChip: true,
  ),
  'maribank' => const WalletCardPreset(
    id: 'maribank',
    name: 'MariBank',
    wordmark: 'MariBank',
    typeLabel: 'Digital Bank',
    gradient: [Color(0xFFA31621), Color(0xFFC42B2B), Color(0xFFB4381E)],
    accent: Color(0xFFFFB48A),
    foreground: Color(0xFFFFFFFF),
    swatchColor: Color(0xFFD93829),
    goldChip: true,
  ),
  'gotyme' => const WalletCardPreset(
    id: 'gotyme',
    name: 'GoTyme',
    wordmark: 'GoTyme',
    typeLabel: 'Digital Bank',
    gradient: [Color(0xFF064857), Color(0xFF076F7D), Color(0xFF055260)],
    accent: Color(0xFF67E8F9),
    foreground: Color(0xFFFFFFFF),
    swatchColor: Color(0xFF088395),
  ),
  'bpi' => const WalletCardPreset(
    id: 'bpi',
    name: 'BPI',
    wordmark: 'BPI',
    typeLabel: 'Bank',
    gradient: [Color(0xFF620D17), Color(0xFF8C1423), Color(0xFF540A13)],
    accent: Color(0xFFE5B95C),
    foreground: Color(0xFFFFFBF5),
    swatchColor: Color(0xFF8C1423),
    goldChip: true,
  ),
  'bdo' => const WalletCardPreset(
    id: 'bdo',
    name: 'BDO',
    wordmark: 'BDO',
    typeLabel: 'Bank',
    gradient: [Color(0xFF0A1F52), Color(0xFF10337F), Color(0xFF081944)],
    accent: Color(0xFFF4C430),
    foreground: Color(0xFFFFFFFF),
    swatchColor: Color(0xFF10337F),
    goldChip: true,
  ),
  'unionbank' => const WalletCardPreset(
    id: 'unionbank',
    name: 'UnionBank',
    wordmark: 'UnionBank',
    typeLabel: 'Bank',
    gradient: [Color(0xFF9E3306), Color(0xFFC4490D), Color(0xFF852804)],
    accent: Color(0xFFFDBA74),
    foreground: Color(0xFFFFFFFF),
    swatchColor: Color(0xFFD95312),
    goldChip: true,
  ),
  'cash' => const WalletCardPreset(
    id: 'cash',
    name: 'Cash',
    wordmark: 'CASH',
    typeLabel: 'Billfold',
    gradient: [Color(0xFF3E3026), Color(0xFF544032), Color(0xFF30241C)],
    accent: Color(0xFFE5C17B),
    foreground: Color(0xFFFAF3E8),
    swatchColor: Color(0xFF6B5342),
    goldChip: true,
    isCash: true,
  ),
  'pearl' => const WalletCardPreset(
    id: 'pearl',
    name: 'Pearl',
    wordmark: 'TITANIUM',
    typeLabel: 'Wallet',
    gradient: [Color(0xFFE4E7EE), Color(0xFFF6F7FA), Color(0xFFD7DCE5)],
    accent: Color(0xFF475569),
    foreground: Color(0xFF141417),
    swatchColor: Color(0xFFD1D6E0),
  ),
  'roseGold' => const WalletCardPreset(
    id: 'roseGold',
    name: 'Rose Gold',
    wordmark: 'ROSE',
    typeLabel: 'Wallet',
    gradient: [Color(0xFF7D423C), Color(0xFF98544D), Color(0xFF6D3833)],
    accent: Color(0xFFF2C6C0),
    foreground: Color(0xFFFFFFFF),
    swatchColor: Color(0xFFB56E66),
    goldChip: true,
  ),
  'emerald' => const WalletCardPreset(
    id: 'emerald',
    name: 'Emerald',
    wordmark: 'EMERALD',
    typeLabel: 'Wallet',
    gradient: [Color(0xFF0A392A), Color(0xFF115942), Color(0xFF072B1F)],
    accent: Color(0xFF6EE7B7),
    foreground: Color(0xFFF2FBF7),
    swatchColor: Color(0xFF11694D),
    goldChip: true,
  ),
  'cobalt' => const WalletCardPreset(
    id: 'cobalt',
    name: 'Cobalt',
    wordmark: 'COBALT',
    typeLabel: 'Wallet',
    gradient: [Color(0xFF112659), Color(0xFF1B3D8F), Color(0xFF0D1D45)],
    accent: Color(0xFF93C5FD),
    foreground: Color(0xFFF5F8FF),
    swatchColor: Color(0xFF1E449E),
  ),
  'amber' => const WalletCardPreset(
    id: 'amber',
    name: 'Amber',
    wordmark: 'AMBER',
    typeLabel: 'Wallet',
    gradient: [Color(0xFF6E3D0B), Color(0xFF965412), Color(0xFF562F07)],
    accent: Color(0xFFFCD34D),
    foreground: Color(0xFFFFF9F0),
    swatchColor: Color(0xFFA85E14),
    goldChip: true,
  ),
  _ => const WalletCardPreset(
    id: 'obsidian',
    name: 'Obsidian',
    wordmark: 'OBSIDIAN',
    typeLabel: 'Wallet',
    gradient: [Color(0xFF14161B), Color(0xFF23262F), Color(0xFF0F1014)],
    accent: Color(0xFF94A3B8),
    foreground: Color(0xFFF5F6FA),
    swatchColor: Color(0xFF22252E),
  ),
};

Color walletCardSwatchColor(Wallet wallet) =>
    walletCardPreset(resolveWalletCardStyle(wallet)).swatchColor;

/// Custom-painted physical wallet / bank / e-wallet card.
class WalletCard extends StatelessWidget {
  const WalletCard({
    super.key,
    required this.wallet,
    required this.balance,
    this.inflow,
    this.outflow,
    this.masked = false,
    this.compact = false,
    this.showFooter = true,
    this.headerShowsBalance = false,
    this.footerHint,
    this.onTap,
    this.onLongPress,
  });

  final Wallet wallet;
  final int balance;
  final int? inflow;
  final int? outflow;
  final bool masked;
  final bool compact;
  final bool showFooter;
  final bool headerShowsBalance;
  final String? footerHint;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final styleId = resolveWalletCardStyle(wallet);
    final preset = walletCardPreset(styleId);
    final balanceText = masked ? '₱••••••' : money(balance);
    final cardRadius = compact ? 18.0 : 22.0;

    final cardBody = Container(
      constraints: BoxConstraints(minHeight: compact ? 148 : 186),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(cardRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: preset.gradient,
        ),
        border: Border.all(
          color: preset.id == 'pearl'
              ? const Color(0x33141417)
              : const Color(0x2EFFFFFF),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: .22),
            blurRadius: compact ? 12 : 22,
            offset: Offset(0, compact ? 5 : 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _WalletCardArtworkPainter(preset: preset),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 20,
              compact ? 13 : 15,
              compact ? 16 : 20,
              compact ? 14 : 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top 46px strip stays legible even when stacked in a deck.
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: preset.accent,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: preset.accent.withValues(alpha: .55),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        wallet.label.isEmpty ? 'New wallet' : wallet.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle(
                          context,
                          size: compact ? 14 : 15,
                          weight: FontWeight.w700,
                          color: preset.foreground,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (headerShowsBalance)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: preset.foreground.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          balanceText,
                          style: textStyle(
                            context,
                            size: 12,
                            weight: FontWeight.w700,
                            tabular: true,
                            color: preset.foreground,
                          ),
                        ),
                      )
                    else
                      Text(
                        preset.wordmark,
                        style: textStyle(
                          context,
                          size: compact ? 12 : 13,
                          weight: FontWeight.w800,
                          color: preset.accent,
                        ).copyWith(letterSpacing: .6),
                      ),
                  ],
                ),
                SizedBox(height: compact ? 12 : 16),
                Row(
                  children: [
                    if (preset.isCash)
                      ExcludeSemantics(
                        child: CustomPaint(
                          size: Size(compact ? 30 : 34, compact ? 30 : 34),
                          painter: _CashMedallionPainter(
                            color: preset.accent,
                            ink: preset.gradient.first,
                          ),
                        ),
                      )
                    else ...[
                      ExcludeSemantics(
                        child: CustomPaint(
                          size: Size(compact ? 34 : 38, compact ? 24 : 27),
                          painter: _EmvChipPainter(gold: preset.goldChip),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExcludeSemantics(
                        child: CustomPaint(
                          size: const Size(18, 18),
                          painter: _ContactlessPainter(
                            color: preset.secondaryForeground,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: preset.foreground.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: preset.foreground.withValues(alpha: .16),
                          width: .7,
                        ),
                      ),
                      child: Text(
                        preset.typeLabel.toUpperCase(),
                        style: textStyle(
                          context,
                          size: 9,
                          weight: FontWeight.w700,
                          color: preset.secondaryForeground,
                        ).copyWith(letterSpacing: .8),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 14 : 18),
                Text(
                  'TRACKED BALANCE',
                  style: textStyle(
                    context,
                    size: 10,
                    weight: FontWeight.w600,
                    color: preset.secondaryForeground,
                  ).copyWith(letterSpacing: .9),
                ),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      balanceText,
                      style: textStyle(
                        context,
                        size: compact ? 22 : 27,
                        weight: FontWeight.w700,
                        tabular: true,
                        color: preset.foreground,
                      ),
                    ),
                  ),
                ),
                if (showFooter && !compact) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (inflow != null && outflow != null)
                        Expanded(
                          child: Text(
                            masked
                                ? 'In •••• · Out ••••'
                                : 'In +${money(inflow!)} · Out −${money(outflow!)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle(
                              context,
                              size: 11,
                              weight: FontWeight.w500,
                              tabular: true,
                              color: preset.secondaryForeground,
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: Text(
                            footerHint ?? preset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle(
                              context,
                              size: 11,
                              weight: FontWeight.w500,
                              color: preset.secondaryForeground,
                            ),
                          ),
                        ),
                      if (onTap != null) ...[
                        const SizedBox(width: 8),
                        Icon(
                          CupertinoIcons.chevron_right,
                          size: 13,
                          color: preset.secondaryForeground,
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null && onLongPress == null) return cardBody;

    return Semantics(
      button: true,
      label:
          '${wallet.label} ${preset.typeLabel} card, ${masked ? 'balance hidden' : balanceText}',
      child: ExcludeSemantics(
        child: _CardPressWrapper(
          onTap: onTap,
          onLongPress: onLongPress,
          child: cardBody,
        ),
      ),
    );
  }
}

class _CardPressWrapper extends StatefulWidget {
  const _CardPressWrapper({required this.child, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  @override
  State<_CardPressWrapper> createState() => _CardPressWrapperState();
}

class _CardPressWrapperState extends State<_CardPressWrapper> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final reduced = MotionScope.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        if (mounted) setState(() => pressed = true);
      },
      onTapUp: (_) {
        if (mounted) setState(() => pressed = false);
      },
      onTapCancel: () {
        if (mounted) setState(() => pressed = false);
      },
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: pressed && !reduced ? .982 : 1,
        duration: Duration(milliseconds: reduced ? 0 : (pressed ? 90 : 220)),
        curve: pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

class _WalletCardArtworkPainter extends CustomPainter {
  const _WalletCardArtworkPainter({required this.preset});
  final WalletCardPreset preset;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle specular edge reflection on every card.
    final topGloss = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFFFFFFFF).withValues(alpha: preset.id == 'pearl' ? .55 : .14),
          const Color(0xFFFFFFFF).withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h * .55));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * .55), topGloss);

    switch (preset.id) {
      case 'gcash':
        final wavePaint = Paint()
          ..color = preset.accent.withValues(alpha: .20)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18;
        for (var i = 0; i < 3; i++) {
          final dy = h * (.25 + i * .22);
          final path = Path()
            ..moveTo(-20, dy)
            ..cubicTo(w * .32, dy - 34, w * .68, dy + 36, w + 20, dy - 12);
          canvas.drawPath(path, wavePaint);
        }
        canvas.drawCircle(
          Offset(w * .86, h * .24),
          46,
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: .08),
        );
      case 'maya':
        final arcPaint = Paint()
          ..color = preset.accent.withValues(alpha: .26)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4;
        for (var i = 0; i < 4; i++) {
          canvas.drawArc(
            Rect.fromCircle(
              center: Offset(w * .84, h * .72),
              radius: 34.0 + i * 24.0,
            ),
            math.pi * .85,
            math.pi * 1.1,
            false,
            arcPaint,
          );
        }
        final glow = Paint()
          ..color = preset.accent.withValues(alpha: .16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24);
        canvas.drawCircle(Offset(w * .84, h * .72), 42, glow);
      case 'maribank':
        final ribbon = Paint()
          ..color = preset.accent.withValues(alpha: .20)
          ..style = PaintingStyle.fill;
        final p1 = Path()
          ..moveTo(w * .46, 0)
          ..quadraticBezierTo(w * .74, h * .48, w, h * .28)
          ..lineTo(w, h)
          ..lineTo(w * .32, h)
          ..quadraticBezierTo(w * .56, h * .55, w * .28, 0)
          ..close();
        canvas.drawPath(p1, ribbon);
        canvas.drawCircle(
          Offset(w * .88, h * .20),
          38,
          Paint()..color = const Color(0xFFFFE4C4).withValues(alpha: .14),
        );
      case 'gotyme':
        final facet1 = Path()
          ..moveTo(w * .52, 0)
          ..lineTo(w, 0)
          ..lineTo(w, h * .65)
          ..close();
        canvas.drawPath(
          facet1,
          Paint()..color = preset.accent.withValues(alpha: .14),
        );
        final facet2 = Path()
          ..moveTo(w * .35, h)
          ..lineTo(w * .78, h * .22)
          ..lineTo(w, h)
          ..close();
        canvas.drawPath(
          facet2,
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: .07),
        );
      case 'bpi':
        final linePaint = Paint()
          ..color = preset.accent.withValues(alpha: .18)
          ..strokeWidth = .9;
        for (double x = -h; x < w + h; x += 14) {
          canvas.drawLine(Offset(x, h), Offset(x + h * .7, 0), linePaint);
        }
        canvas.drawLine(
          Offset(0, h * .18),
          Offset(w, h * .18),
          Paint()
            ..color = preset.accent.withValues(alpha: .35)
            ..strokeWidth = 1.2,
        );
      case 'bdo':
        final goldWave = Path()
          ..moveTo(0, h * .78)
          ..cubicTo(w * .35, h * .55, w * .65, h * .95, w, h * .64)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(
          goldWave,
          Paint()..color = preset.accent.withValues(alpha: .18),
        );
        canvas.drawPath(
          Path()
            ..moveTo(0, h * .78)
            ..cubicTo(w * .35, h * .55, w * .65, h * .95, w, h * .64),
          Paint()
            ..color = preset.accent.withValues(alpha: .42)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      case 'unionbank':
        final prism = Path()
          ..moveTo(w * .60, 0)
          ..lineTo(w, h * .38)
          ..lineTo(w * .72, h)
          ..lineTo(w * .42, h * .56)
          ..close();
        canvas.drawPath(
          prism,
          Paint()..color = preset.accent.withValues(alpha: .16),
        );
      case 'cash':
        final weave = Paint()
          ..color = const Color(0xFFFFFFFF).withValues(alpha: .04)
          ..strokeWidth = 1;
        for (double y = 8; y < h; y += 12) {
          canvas.drawLine(Offset(0, y), Offset(w, y), weave);
        }
        final stitch = Paint()
          ..color = preset.accent.withValues(alpha: .45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        final inset = RRect.fromRectAndRadius(
          Rect.fromLTWH(8, 8, w - 16, h - 16),
          const Radius.circular(14),
        );
        _drawDashedRRect(canvas, inset, stitch);
      default:
        final ring = Paint()
          ..color = preset.accent.withValues(alpha: .14)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawCircle(Offset(w * .85, h * .28), 68, ring);
        canvas.drawCircle(Offset(w * .85, h * .28), 102, ring);
    }

    // Subtle dark vignette at the bottom for guaranteed contrast under text.
    if (preset.id != 'pearl') {
      final vignette = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0x00000000),
            const Color(0xFF000000).withValues(alpha: .20),
          ],
        ).createShader(Rect.fromLTWH(0, h * .45, w, h * .55));
      canvas.drawRect(Rect.fromLTWH(0, h * .45, w, h * .55), vignette);
    }
  }

  void _drawDashedRRect(Canvas canvas, RRect rrect, Paint paint) {
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const dash = 5.0;
      const gap = 4.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_WalletCardArtworkPainter oldDelegate) =>
      oldDelegate.preset.id != preset.id;
}

class _EmvChipPainter extends CustomPainter {
  const _EmvChipPainter({required this.gold});
  final bool gold;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(5));
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gold
            ? const [Color(0xFFF6DF8D), Color(0xFFD4A742), Color(0xFFEBD07A)]
            : const [Color(0xFFE8ECF2), Color(0xFFB5BDC9), Color(0xFFD6DCE5)],
      ).createShader(rect);
    canvas.drawRRect(rrect, fill);

    final line = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: .32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9;
    canvas.drawRRect(rrect, line);
    canvas.drawLine(
      Offset(0, size.height * .38),
      Offset(size.width, size.height * .38),
      line,
    );
    canvas.drawLine(
      Offset(0, size.height * .66),
      Offset(size.width, size.height * .66),
      line,
    );
    canvas.drawLine(
      Offset(size.width * .34, 0),
      Offset(size.width * .34, size.height),
      line,
    );
    canvas.drawLine(
      Offset(size.width * .66, 0),
      Offset(size.width * .66, size.height),
      line,
    );
  }

  @override
  bool shouldRepaint(_EmvChipPainter oldDelegate) => oldDelegate.gold != gold;
}

class _ContactlessPainter extends CustomPainter {
  const _ContactlessPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    final origin = Offset(2, size.height / 2);
    for (var i = 1; i <= 3; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: i * 4.2),
        -math.pi / 4,
        math.pi / 2,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ContactlessPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _CashMedallionPainter extends CustomPainter {
  const _CashMedallionPainter({required this.color, required this.ink});
  final Color color;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = color.withValues(alpha: .28),
    );
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..color = color.withValues(alpha: .72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: '₱',
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size.width * .52,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
    tp.dispose();
  }

  @override
  bool shouldRepaint(_CashMedallionPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.ink != ink;
}

/// Proportional wallet-share bar displayed when 2+ wallets hold positive balance.
class WalletShareBar extends StatelessWidget {
  const WalletShareBar({super.key, required this.ledger, this.height = 6});
  final Ledger ledger;
  final double height;

  @override
  Widget build(BuildContext context) {
    final positive = <(Wallet, int)>[];
    for (final w in ledger.availableWallets) {
      final bal = ledger.calculate(w).balance;
      if (bal > 0) positive.add((w, bal));
    }
    if (positive.length < 2) return const SizedBox.shrink();
    final total = positive.fold<int>(0, (sum, item) => sum + item.$2);
    if (total <= 0) return const SizedBox.shrink();
    final p = Palette.of(context);
    return Semantics(
      label: positive
          .map(
            (e) =>
                '${e.$1.label} ${((e.$2 / total) * 100).round()} percent',
          )
          .join(', '),
      child: ExcludeSemantics(
        child: ClipRRect(
          key: const ValueKey('wallet-share-bar'),
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: Row(
              children: [
                for (var i = 0; i < positive.length; i++) ...[
                  if (i > 0) SizedBox(width: 2, child: ColoredBox(color: p.surface)),
                  Expanded(
                    flex: math.max(1, ((positive[i].$2 * 1000) / total).round()),
                    child: ColoredBox(
                      color: p.premium
                          ? walletCardSwatchColor(positive[i].$1)
                          : walletColor(context, positive[i].$1),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
