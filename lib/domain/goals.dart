part of 'ledger.dart';

const maxGoals = 100;

class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetCentavos,
    required this.savedCentavos,
    required this.createdAt,
    required this.updatedAt,
    this.targetDate,
    this.icon = 'savings',
    this.color = 'plum',
    this.archived = false,
    this.deletedAt,
  });

  final String id;
  final String name;
  final int targetCentavos;
  final int savedCentavos;
  final String? targetDate;
  final String icon;
  final String color;
  final bool archived;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  bool get deleted => deletedAt != null;
  bool get completed => savedCentavos >= targetCentavos;
  int get remainingCentavos => max(0, targetCentavos - savedCentavos);
  double get progress => targetCentavos <= 0
      ? 0.0
      : (savedCentavos / targetCentavos).clamp(0.0, 1.0);

  SavingsGoal copy({
    String? name,
    int? targetCentavos,
    int? savedCentavos,
    Object? targetDate = _keepGoalTargetDate,
    String? icon,
    String? color,
    bool? archived,
    int? updatedAt,
    Object? deletedAt = _keepGoalDeletedAt,
  }) => SavingsGoal(
    id: id,
    name: name ?? this.name,
    targetCentavos: targetCentavos ?? this.targetCentavos,
    savedCentavos: savedCentavos ?? this.savedCentavos,
    targetDate: identical(targetDate, _keepGoalTargetDate)
        ? this.targetDate
        : targetDate as String?,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    archived: archived ?? this.archived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: identical(deletedAt, _keepGoalDeletedAt)
        ? this.deletedAt
        : deletedAt as int?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'targetCentavos': targetCentavos,
    'savedCentavos': savedCentavos,
    if (targetDate != null) 'targetDate': targetDate,
    'icon': icon,
    'color': color,
    'archived': archived,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    if (deletedAt != null) 'deletedAt': deletedAt,
  };

  factory SavingsGoal.fromJson(dynamic value) {
    final map = object(value);
    final id = idField(map, 'id');
    final name = stringField(map, 'name', max: 40).trim();
    final targetCentavos = intField(map, 'targetCentavos', min: 1);
    final savedCentavos = intField(map, 'savedCentavos', min: 0);
    final targetDate = map['targetDate'] == null
        ? null
        : stringField(map, 'targetDate', max: 10);
    if (targetDate != null) localDay(targetDate);
    final icon = map['icon'] == null
        ? 'savings'
        : stringField(map, 'icon', max: 30);
    if (!categoryIcons.contains(icon)) {
      throw const LedgerException('A goal icon is unknown.');
    }
    final color = map['color'] == null
        ? 'plum'
        : stringField(map, 'color', max: 20);
    if (!walletColors.contains(color)) {
      throw const LedgerException('A goal color is invalid.');
    }
    final archived = map['archived'] == null
        ? false
        : boolField(map, 'archived');
    final createdAt = intField(map, 'createdAt', max: 9000000000000000);
    final updatedAt = intField(map, 'updatedAt', max: 9000000000000000);
    final deletedAt = map['deletedAt'] == null
        ? null
        : intField(map, 'deletedAt', max: 9000000000000000);
    if (id.length > 32 || name.isEmpty || updatedAt < createdAt) {
      throw const LedgerException('A savings goal has invalid details.');
    }
    return SavingsGoal(
      id: id,
      name: name,
      targetCentavos: targetCentavos,
      savedCentavos: savedCentavos,
      targetDate: targetDate,
      icon: icon,
      color: color,
      archived: archived,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }
}

bool sameGoal(SavingsGoal? a, SavingsGoal? b) =>
    jsonEncode(a?.toJson()) == jsonEncode(b?.toJson());
