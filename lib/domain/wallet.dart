part of 'ledger.dart';

class Wallet {
  const Wallet({
    required this.id,
    required this.label,
    this.icon = 'wallet',
    this.color = 'plum',
    this.cardStyle,
    this.archived = false,
    this.removed = false,
  });
  const Wallet.reference(this.id)
    : label = id,
      icon = 'wallet',
      color = 'plum',
      cardStyle = null,
      archived = false,
      removed = false;
  static const cash = Wallet(id: 'cash', label: 'Cash', icon: 'cash');
  static const gcash = Wallet(
    id: 'gcash',
    label: 'GCash',
    icon: 'phone',
    color: 'blue',
  );
  static const values = [cash, gcash];
  final String id, label, icon, color;
  final String? cardStyle;
  final bool archived, removed;
  String get name => id;
  Wallet copy({
    String? label,
    String? icon,
    String? color,
    String? cardStyle,
    bool clearCardStyle = false,
    bool? archived,
    bool? removed,
  }) => Wallet(
    id: id,
    label: label ?? this.label,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    cardStyle: clearCardStyle ? null : (cardStyle ?? this.cardStyle),
    archived: archived ?? this.archived,
    removed: removed ?? this.removed,
  );
  @override
  bool operator ==(Object other) => other is Wallet && id == other.id;
  @override
  int get hashCode => id.hashCode;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': label,
    'icon': icon,
    'color': color,
    if (cardStyle != null) 'cardStyle': cardStyle,
    'archived': archived,
    'removed': removed,
  };
  factory Wallet.fromJson(dynamic value) {
    final m = object(value);
    final label = stringField(m, 'name', max: 30).trim();
    final icon = stringField(m, 'icon', max: 20),
        color = stringField(m, 'color', max: 20);
    final rawCardStyle = m['cardStyle'];
    if (rawCardStyle != null &&
        (rawCardStyle is! String || !walletCardStyles.contains(rawCardStyle))) {
      throw const LedgerException('A wallet has an invalid card design.');
    }
    if (boolField(m, 'removed', fallback: false) && !boolField(m, 'archived') ||
        label.isEmpty ||
        !walletIcons.contains(icon) ||
        !walletColors.contains(color)) {
      throw const LedgerException(
        'A wallet has an invalid name, icon or color.',
      );
    }
    return Wallet(
      id: idField(m, 'id'),
      label: label,
      icon: icon,
      color: color,
      cardStyle: rawCardStyle as String?,
      archived: boolField(m, 'archived'),
      removed: boolField(m, 'removed', fallback: false),
    );
  }
}

const walletIcons = ['cash', 'phone', 'card', 'bank', 'wallet'];
const walletColors = ['plum', 'blue', 'green', 'amber', 'rose', 'slate'];

const walletCardStyles = [
  'gcash',
  'maya',
  'maribank',
  'gotyme',
  'bpi',
  'bdo',
  'unionbank',
  'cash',
  'obsidian',
  'pearl',
  'roseGold',
  'emerald',
  'cobalt',
  'amber',
];

String walletCardStyleName(String style) => switch (style) {
  'gcash' => 'GCash',
  'maya' => 'Maya',
  'maribank' => 'MariBank',
  'gotyme' => 'GoTyme',
  'bpi' => 'BPI',
  'bdo' => 'BDO',
  'unionbank' => 'UnionBank',
  'cash' => 'Cash',
  'obsidian' => 'Obsidian',
  'pearl' => 'Pearl',
  'roseGold' => 'Rose Gold',
  'emerald' => 'Emerald',
  'cobalt' => 'Cobalt',
  'amber' => 'Amber',
  _ => 'Card',
};

/// Resolves the physical card preset for [wallet], auto-detecting PH banks,
/// e-wallets, and cash from [wallet.label] when `cardStyle` is null.
String resolveWalletCardStyle(Wallet wallet) {
  final explicit = wallet.cardStyle;
  if (explicit != null && walletCardStyles.contains(explicit)) {
    return explicit;
  }
  final name = wallet.label.trim().toLowerCase();
  if (name.contains('gcash')) return 'gcash';
  if (name.contains('maya')) return 'maya';
  if (name.contains('maribank') || name.contains('seabank')) return 'maribank';
  if (name.contains('gotyme')) return 'gotyme';
  if (RegExp(r'\bbpi\b').hasMatch(name)) return 'bpi';
  if (RegExp(r'\bbdo\b').hasMatch(name)) return 'bdo';
  if (name.contains('unionbank') ||
      name.contains('union bank') ||
      RegExp(r'\bubp\b').hasMatch(name)) {
    return 'unionbank';
  }
  if (name.contains('cash') || wallet.id == 'cash') return 'cash';
  return switch (wallet.color) {
    'blue' => 'cobalt',
    'green' => 'emerald',
    'amber' => 'amber',
    'rose' => 'roseGold',
    'slate' => 'pearl',
    _ => 'obsidian',
  };
}

String entryAction(EntryKind kind) =>
    kind == EntryKind.income ? 'Received in' : 'Paid with';
