import 'dart:convert';
import 'dart:math';

part 'wallet.dart';
part 'allowance.dart';
part 'bills.dart';
part 'loans.dart';
part 'goals.dart';

const schemaVersion = 7;
const _keepAllowance = Object();
const _keepBillPaymentCount = Object();
const _keepBillDeletedAt = Object();
const _keepLoanDueDate = Object();
const _keepLoanDeletedAt = Object();
const _keepGoalTargetDate = Object();
const _keepGoalDeletedAt = Object();
const _keepCategoryColor = Object();
const maxCentavos = 99999999999;
const maxBackupBytes = 5 * 1024 * 1024;

class LedgerException implements Exception {
  const LedgerException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum EntryKind { expense, income, transfer }

String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

int parseMoney(String input, {bool signed = false, bool allowZero = false}) {
  final value = input.trim();
  final pattern = signed
      ? r'^-?\d{1,9}(?:\.\d{0,2})?$'
      : r'^\d{1,9}(?:\.\d{0,2})?$';
  if (!RegExp(pattern).hasMatch(value)) {
    throw const LedgerException(
      'Enter an amount with at most two decimal places.',
    );
  }
  final negative = value.startsWith('-');
  final parts = (negative ? value.substring(1) : value).split('.');
  final cents =
      int.parse(parts[0]) * 100 +
      int.parse(parts.length == 1 ? '00' : parts[1].padRight(2, '0'));
  if (cents > maxCentavos || (!allowZero && cents == 0)) {
    throw const LedgerException(
      'Enter an amount greater than zero, up to ₱999,999,999.99.',
    );
  }
  return negative ? -cents : cents;
}

String money(int cents, {bool symbol = true}) {
  final absolute = cents.abs();
  final whole = (absolute ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '${cents < 0 ? '−' : ''}${symbol ? '₱' : ''}$whole.${(absolute % 100).toString().padLeft(2, '0')}';
}

String moneyInput(int cents) =>
    '${cents < 0 ? '-' : ''}${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String monthKey(DateTime date) => dayKey(date).substring(0, 7);
DateTime localDay(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    throw const LedgerException('A transaction date is invalid.');
  }
  final parts = value.split('-').map(int.parse).toList();
  final result = DateTime(parts[0], parts[1], parts[2]);
  if (dayKey(result) != value || result.year < 1900 || result.year > 2200) {
    throw const LedgerException('A transaction date is invalid.');
  }
  return result;
}

const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
String shortDate(String value) {
  final date = localDay(value);
  return '${date.day} ${monthNames[date.month - 1].substring(0, 3)} ${date.year}';
}

Map<String, dynamic> object(dynamic value) {
  if (value is! Map<String, dynamic>) {
    throw const LedgerException('The backup contains an invalid record.');
  }
  return value;
}

String stringField(Map<String, dynamic> map, String key, {int max = 500}) {
  final value = map[key];
  if (value is! String || value.length > max || value.contains('\u0000')) {
    throw LedgerException('The backup contains an invalid $key.');
  }
  return value;
}

int intField(
  Map<String, dynamic> map,
  String key, {
  int min = 0,
  int max = maxCentavos,
}) {
  final value = map[key];
  if (value is! int || value < min || value > max) {
    throw LedgerException('The backup contains an invalid $key.');
  }
  return value;
}

String idField(Map<String, dynamic> map, String key) {
  final value = stringField(map, key, max: 80);
  if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(value)) {
    throw const LedgerException('The backup contains an invalid identifier.');
  }
  return value;
}

bool boolField(Map<String, dynamic> map, String key, {bool fallback = false}) {
  if (map[key] == null) return fallback;
  if (map[key] is! bool) {
    throw LedgerException('The backup contains an invalid $key.');
  }
  return map[key] as bool;
}

Wallet walletField(dynamic value) {
  if (value is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(value)) {
    throw const LedgerException(
      'The backup contains an invalid wallet identifier.',
    );
  }
  return Wallet.reference(value);
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    this.archived = false,
    EntryKind? kind,
    this.color,
    // ignore: prefer_initializing_formals
  }) : _kind = kind;
  final String id;
  final String name;
  final String icon;
  final bool archived;
  final EntryKind? _kind;
  final String? color;
  EntryKind get kind =>
      _kind ??
      ((id == 'income' || icon == 'income')
          ? EntryKind.income
          : EntryKind.expense);
  // Preserves v6 category IDs/icons while letting new income categories pick any icon.
  bool get isIncome => kind == EntryKind.income;
  Category copy({
    String? name,
    String? icon,
    bool? archived,
    EntryKind? kind,
    Object? color = _keepCategoryColor,
  }) => Category(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    archived: archived ?? this.archived,
    kind: kind ?? this.kind,
    color: identical(color, _keepCategoryColor) ? this.color : color as String?,
  );
  Map<String, dynamic> toJson() {
    final legacyIncome = id == 'income' || icon == 'income';
    return {
      'id': id,
      'name': name,
      'icon': icon,
      'archived': archived,
      if (isIncome != legacyIncome) 'kind': kind.name,
      if (color != null) 'color': color,
    };
  }
  factory Category.fromJson(dynamic value) {
    final map = object(value);
    final name = stringField(map, 'name', max: 30).trim();
    if (name.isEmpty) throw const LedgerException('A category needs a name.');
    final icon = stringField(map, 'icon', max: 30);
    if (!categoryIcons.contains(icon)) {
      throw const LedgerException('A category icon is unknown.');
    }
    final rawKind = map['kind'];
    final EntryKind? kind;
    if (rawKind == null) {
      kind = null;
    } else if (rawKind == EntryKind.expense.name) {
      kind = EntryKind.expense;
    } else if (rawKind == EntryKind.income.name) {
      kind = EntryKind.income;
    } else {
      throw const LedgerException('A category kind is invalid.');
    }
    final color = map['color'] == null
        ? null
        : stringField(map, 'color', max: 20);
    if (color != null && !walletColors.contains(color)) {
      throw const LedgerException('A category color is invalid.');
    }
    return Category(
      id: idField(map, 'id'),
      name: name,
      icon: icon,
      archived: boolField(map, 'archived'),
      kind: kind,
      color: color,
    );
  }
}

const categoryIcons = [
  'food',
  'coffee',
  'travel',
  'bills',
  'utilities',
  'shopping',
  'health',
  'fitness',
  'fun',
  'home',
  'school',
  'work',
  'tech',
  'pets',
  'gift',
  'savings',
  'income',
  'other',
];
List<String> categoryIconsFor(Category category) => categoryIcons;
const schoolSuppliesCategory = Category(
  id: 'school_supplies',
  name: 'School supplies',
  icon: 'school',
);
const defaultIncomeCategories = [
  Category(id: 'income', name: 'General income', icon: 'income'),
  Category(id: 'income_allowance', name: 'Allowance', icon: 'income'),
  Category(id: 'income_salary', name: 'Salary', icon: 'income'),
  Category(id: 'income_gift', name: 'Gift', icon: 'income'),
  Category(id: 'income_other', name: 'Other income', icon: 'income'),
];
const defaultCategories = [
  Category(id: 'food', name: 'Food', icon: 'food'),
  Category(id: 'travel', name: 'Travel', icon: 'travel'),
  Category(id: 'bills', name: 'Bills', icon: 'bills'),
  Category(id: 'shopping', name: 'Shopping', icon: 'shopping'),
  Category(id: 'health', name: 'Health', icon: 'health'),
  Category(id: 'fun', name: 'Leisure', icon: 'fun'),
  ...defaultIncomeCategories,
  schoolSuppliesCategory,
  Category(id: 'other', name: 'Other', icon: 'other'),
];

// Stable display-only partition: preserve every other category's relative order.
// Match identity/type so renamed Other stays last and income choices stay intact.
List<T> otherExpenseLast<T>(
  Iterable<T> items,
  Category Function(T) categoryOf,
) {
  final values = items.toList();
  bool isOther(T item) {
    final category = categoryOf(item);
    return category.id == 'other' && !category.isIncome;
  }

  return [...values.where((item) => !isOther(item)), ...values.where(isOther)];
}

class Entry {
  const Entry({
    required this.id,
    required this.kind,
    required this.centavos,
    required this.date,
    required this.wallet,
    required this.createdAt,
    required this.updatedAt,
    this.toWallet,
    this.categoryId,
    this.note = '',
    this.deletedAt,
    this.scheduleId,
    this.occurrenceDate,
    this.billId,
    this.billDueDate,
    this.adjustment,
    this.loanId,
    this.loanAction,
  });
  final String id;
  final EntryKind kind;
  final int centavos;
  final String date;
  final Wallet wallet;
  final Wallet? toWallet;
  final String? categoryId;
  final String note;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String? scheduleId, occurrenceDate;
  final String? billId, billDueDate;
  final BalanceAdjustment? adjustment;
  final String? loanId;
  final LoanAction? loanAction;
  bool get deleted => deletedAt != null;
  Entry withDeletion(
    int? timestamp, {
    int? updatedAt,
    bool preserveUpdatedAt = false,
  }) => Entry(
    id: id,
    kind: kind,
    centavos: centavos,
    date: date,
    wallet: wallet,
    toWallet: toWallet,
    categoryId: categoryId,
    note: note,
    createdAt: createdAt,
    updatedAt:
        updatedAt ??
        (preserveUpdatedAt
            ? this.updatedAt
            : timestamp ?? DateTime.now().millisecondsSinceEpoch),
    deletedAt: timestamp,
    scheduleId: scheduleId,
    occurrenceDate: occurrenceDate,
    billId: billId,
    billDueDate: billDueDate,
    adjustment: adjustment,
    loanId: loanId,
    loanAction: loanAction,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'centavos': centavos,
    'date': date,
    'wallet': wallet.name,
    'toWallet': toWallet?.name,
    'categoryId': categoryId,
    'note': note,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
    'scheduleId': scheduleId,
    'occurrenceDate': occurrenceDate,
    if (billId != null) 'billId': billId,
    if (billDueDate != null) 'billDueDate': billDueDate,
    if (adjustment != null) 'adjustment': adjustment!.toJson(),
    if (loanId != null) 'loanId': loanId,
    if (loanAction != null) 'loanAction': loanAction!.name,
  };
  String get billUndoFingerprint {
    final stableFields = toJson()
      ..remove('updatedAt')
      ..remove('deletedAt');
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(jsonEncode(stableFields))) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  factory Entry.fromJson(dynamic value) {
    final map = object(value);
    final kindValue = stringField(map, 'kind', max: 10);
    final kind = EntryKind.values.where((k) => k.name == kindValue).firstOrNull;
    if (kind == null) {
      throw const LedgerException(
        'The backup contains an unknown transaction type.',
      );
    }
    final date = stringField(map, 'date', max: 10);
    localDay(date);
    final wallet = walletField(map['wallet']);
    final toWallet = map['toWallet'] == null
        ? null
        : walletField(map['toWallet']);
    final category = map['categoryId'] == null
        ? null
        : idField(map, 'categoryId');
    final adjustment = map['adjustment'] == null
        ? null
        : BalanceAdjustment.fromJson(map['adjustment']);
    final loanId = map['loanId'] == null ? null : idField(map, 'loanId');
    final loanAction = LoanAction.values
        .where((action) => action.name == map['loanAction'])
        .firstOrNull;
    if ((loanId == null) != (map['loanAction'] == null) ||
        loanId != null && loanAction == null) {
      throw const LedgerException('A loan activity link is invalid.');
    }
    if (kind == EntryKind.transfer
        ? (toWallet == null ||
              wallet == toWallet ||
              category != null ||
              adjustment != null ||
              loanId != null)
        : loanId != null
        ? (toWallet != null || category != null || adjustment != null)
        : (toWallet != null ||
              (adjustment == null ? category == null : category != null))) {
      throw const LedgerException(
        'A transaction has invalid category or transfer wallets.',
      );
    }
    final createdAt = intField(map, 'createdAt', max: 9000000000000000);
    final updatedAt = intField(map, 'updatedAt', max: 9000000000000000);
    if (updatedAt < createdAt) {
      throw const LedgerException('A transaction has invalid change dates.');
    }
    final origin = map['scheduleId'] == null
        ? null
        : idField(map, 'scheduleId');
    final occurrence = map['occurrenceDate'] == null
        ? null
        : stringField(map, 'occurrenceDate', max: 10);
    if ((origin == null) != (occurrence == null)) {
      throw const LedgerException('An allowance occurrence is invalid.');
    }
    if (origin != null) {
      localDay(occurrence!);
      if (origin.length > 32 ||
          map['id'] != 'allow_${origin}_${occurrence.replaceAll('-', '')}') {
        throw const LedgerException(
          'An allowance occurrence identifier is invalid.',
        );
      }
    }
    final billId = map['billId'] == null ? null : idField(map, 'billId');
    final billDate = map['billDueDate'] == null
        ? null
        : stringField(map, 'billDueDate', max: 10);
    if ((billId == null) != (billDate == null)) {
      throw const LedgerException('A bill payment origin is invalid.');
    }
    if (billId != null) {
      localDay(billDate!);
      if (billId.length > 32 ||
          kind != EntryKind.expense ||
          adjustment != null ||
          loanId != null ||
          origin != null ||
          map['id'] != 'bill_${billId}_${billDate.replaceAll('-', '')}') {
        throw const LedgerException('A bill payment identifier is invalid.');
      }
    }
    if (adjustment != null &&
        (origin != null ||
            loanId != null ||
            intField(map, 'centavos', min: 1) != adjustment.difference.abs() ||
            kind !=
                (adjustment.difference > 0
                    ? EntryKind.income
                    : EntryKind.expense))) {
      throw const LedgerException('A balance adjustment is inconsistent.');
    }
    if (loanId != null &&
        (loanId.length > 32 ||
            (kind != EntryKind.expense && kind != EntryKind.income) ||
            origin != null ||
            billId != null ||
            adjustment != null)) {
      throw const LedgerException('A loan movement is inconsistent.');
    }
    return Entry(
      billId: billId,
      billDueDate: billDate,
      adjustment: adjustment,
      scheduleId: origin,
      occurrenceDate: occurrence,
      id: idField(map, 'id'),
      kind: kind,
      centavos: intField(map, 'centavos', min: 1),
      date: date,
      wallet: wallet,
      toWallet: toWallet,
      categoryId: category,
      note: stringField(map, 'note'),
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: map['deletedAt'] == null
          ? null
          : intField(map, 'deletedAt', max: 9000000000000000),
      loanId: loanId,
      loanAction: loanAction,
    );
  }
}

enum VisualStyle {
  original,
  powderBlue,
  notebook,
  midnight,
  moss,
  clay,
  graphite,
  premium,
}

class Preferences {
  const Preferences({
    this.welcomed = false,
    this.theme = 'system',
    this.visualStyle = VisualStyle.original,
    this.reduceMotion = false,
    this.haptics = false,
    this.privatePreview = true,
    this.balanceWidgetVisible = false,
    this.widgetCategories = const ['food', 'travel', 'bills', 'shopping'],
    this.quickWallets = const ['cash', 'gcash'],
  });
  final bool welcomed;
  final String theme;
  final VisualStyle visualStyle;
  String get effectiveTheme =>
      visualStyle == VisualStyle.midnight || visualStyle == VisualStyle.graphite
      ? 'dark'
      : theme;
  final bool reduceMotion;
  final bool haptics;
  final bool privatePreview;
  final bool balanceWidgetVisible;
  final List<String> widgetCategories, quickWallets;
  Preferences copy({
    bool? welcomed,
    String? theme,
    VisualStyle? visualStyle,
    bool? reduceMotion,
    bool? haptics,
    bool? privatePreview,
    bool? balanceWidgetVisible,
    List<String>? widgetCategories,
    List<String>? quickWallets,
  }) => Preferences(
    welcomed: welcomed ?? this.welcomed,
    theme: theme ?? this.theme,
    visualStyle: visualStyle ?? this.visualStyle,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    haptics: haptics ?? this.haptics,
    privatePreview: privatePreview ?? this.privatePreview,
    balanceWidgetVisible: balanceWidgetVisible ?? this.balanceWidgetVisible,
    quickWallets: List.unmodifiable(quickWallets ?? this.quickWallets),
    widgetCategories: List.unmodifiable(
      widgetCategories ?? this.widgetCategories,
    ),
  );
  Map<String, dynamic> toJson() => {
    'welcomed': welcomed,
    'theme': theme,
    if (visualStyle != VisualStyle.original) 'visualStyle': visualStyle.name,
    'reduceMotion': reduceMotion,
    'haptics': haptics,
    'privatePreview': privatePreview,
    'balanceWidgetVisible': balanceWidgetVisible,
    'widgetCategories': widgetCategories,
    'quickWallets': quickWallets,
  };
  factory Preferences.fromJson(dynamic value) {
    final map = object(value);
    final theme = stringField(map, 'theme', max: 10);
    if (!['system', 'light', 'dark'].contains(theme)) {
      throw const LedgerException('The backup theme is invalid.');
    }
    final ids = map['widgetCategories'];
    if (ids is! List ||
        ids.length > 4 ||
        ids.any((id) => id is! String) ||
        ids.toSet().length != ids.length) {
      throw const LedgerException('The widget category selection is invalid.');
    }
    final quick = map['quickWallets'] ?? ['cash', 'gcash'];
    if (quick is! List ||
        quick.length > 20 ||
        quick.any((id) => id is! String) ||
        quick.toSet().length != quick.length) {
      throw const LedgerException('The preferred wallets are invalid.');
    }
    final rawStyle = map['visualStyle'];
    final mappedStyle = rawStyle == 'adventure' ? 'premium' : rawStyle;
    return Preferences(
      quickWallets: List<String>.unmodifiable(quick),
      welcomed: boolField(map, 'welcomed'),
      theme: theme,
      visualStyle:
          VisualStyle.values
              .where((style) => style.name == mappedStyle)
              .firstOrNull ??
          VisualStyle.original,
      reduceMotion: boolField(map, 'reduceMotion'),
      haptics: boolField(map, 'haptics', fallback: false),
      privatePreview: boolField(map, 'privatePreview', fallback: true),
      balanceWidgetVisible: boolField(
        map,
        'balanceWidgetVisible',
        fallback: false,
      ),
      widgetCategories: List<String>.unmodifiable(ids),
    );
  }
}

bool sameEntry(Entry? a, Entry? b) =>
    jsonEncode(a?.toJson()) == jsonEncode(b?.toJson());

bool sameLoan(Loan? a, Loan? b) =>
    jsonEncode(a?.toJson()) == jsonEncode(b?.toJson());

bool sameBill(Bill? a, Bill? b) =>
    jsonEncode(a?.toJson()) == jsonEncode(b?.toJson());

class Change {
  const Change({
    this.after,
    this.before,
    this.beforeLoan,
    this.afterLoan,
    this.loanEntryIds = const [],
    this.beforeBill,
    this.afterBill,
    this.billPaymentCount = 0,
    this.billPaymentFingerprint,
    this.beforeGoal,
    this.afterGoal,
  });
  final Entry? before;
  final Entry? after;
  final Loan? beforeLoan, afterLoan;
  final List<String> loanEntryIds;
  final Bill? beforeBill, afterBill;
  final int billPaymentCount;
  final String? billPaymentFingerprint;
  final SavingsGoal? beforeGoal, afterGoal;
  bool get isLoanChange => beforeLoan != null || afterLoan != null;
  bool get isBillChange => beforeBill != null || afterBill != null;
  bool get isGoalChange => beforeGoal != null || afterGoal != null;
  Map<String, dynamic> toJson() => {
    if (isLoanChange) 'type': 'loan',
    if (isBillChange) 'type': 'bill',
    if (isGoalChange) 'type': 'goal',
    'before': before?.toJson(),
    'after': after?.toJson(),
    if (beforeLoan != null) 'beforeLoan': beforeLoan!.toJson(),
    if (afterLoan != null) 'afterLoan': afterLoan!.toJson(),
    if (loanEntryIds.isNotEmpty) 'loanEntryIds': loanEntryIds,
    if (beforeBill != null) 'beforeBill': beforeBill!.toJson(),
    if (afterBill != null) 'afterBill': afterBill!.toJson(),
    if (isBillChange) 'billPaymentCount': billPaymentCount,
    if (billPaymentFingerprint != null)
      'billPaymentFingerprint': billPaymentFingerprint,
    if (beforeGoal != null) 'beforeGoal': beforeGoal!.toJson(),
    if (afterGoal != null) 'afterGoal': afterGoal!.toJson(),
  };
  factory Change.fromJson(dynamic value) {
    final map = object(value);
    if (map['type'] == 'bill') {
      final beforeBill = map['beforeBill'] == null
          ? null
          : Bill.fromJson(map['beforeBill']);
      final afterBill = map['afterBill'] == null
          ? null
          : Bill.fromJson(map['afterBill']);
      final paymentCount = intField(
        map,
        'billPaymentCount',
        min: 0,
        max: 20000,
      );
      final paymentFingerprint = stringField(
        map,
        'billPaymentFingerprint',
        max: 8,
      );
      if (beforeBill == null ||
          afterBill == null ||
          beforeBill.id != afterBill.id ||
          beforeBill.deleted ||
          !afterBill.deleted ||
          afterBill.enabled ||
          afterBill.remind ||
          !RegExp(r'^[0-9a-f]{8}$').hasMatch(paymentFingerprint)) {
        throw const LedgerException('A bill change record is invalid.');
      }
      return Change(
        beforeBill: beforeBill,
        afterBill: afterBill,
        billPaymentCount: paymentCount,
        billPaymentFingerprint: paymentFingerprint,
      );
    }
    if (map['type'] == 'loan') {
      final beforeLoan = map['beforeLoan'] == null
          ? null
          : Loan.fromJson(map['beforeLoan']);
      final afterLoan = map['afterLoan'] == null
          ? null
          : Loan.fromJson(map['afterLoan']);
      final rawIds = map['loanEntryIds'] ?? const <dynamic>[];
      if ((beforeLoan == null && afterLoan == null) ||
          rawIds is! List ||
          rawIds.length > 20000 ||
          rawIds.any((id) => id is! String || id.isEmpty || id.length > 32) ||
          rawIds.toSet().length != rawIds.length) {
        throw const LedgerException('A loan change record is invalid.');
      }
      return Change(
        beforeLoan: beforeLoan,
        afterLoan: afterLoan,
        loanEntryIds: List.unmodifiable(rawIds.cast<String>()),
      );
    }
    if (map['type'] == 'goal') {
      final beforeGoal = map['beforeGoal'] == null
          ? null
          : SavingsGoal.fromJson(map['beforeGoal']);
      final afterGoal = map['afterGoal'] == null
          ? null
          : SavingsGoal.fromJson(map['afterGoal']);
      if (afterGoal == null ||
          (beforeGoal != null && beforeGoal.id != afterGoal.id)) {
        throw const LedgerException('A savings goal change record is invalid.');
      }
      return Change(beforeGoal: beforeGoal, afterGoal: afterGoal);
    }
    if (map.containsKey('type')) {
      throw const LedgerException('A change record type is invalid.');
    }
    final after = map['after'] == null ? null : Entry.fromJson(map['after']);
    final before = map['before'] == null ? null : Entry.fromJson(map['before']);
    if (after == null || before != null && before.id != after.id) {
      throw const LedgerException('A change record is invalid.');
    }
    return Change(before: before, after: after);
  }
}

String billPaymentFingerprint(Iterable<Entry> payments) {
  final snapshots = payments.toList()..sort((a, b) => a.id.compareTo(b.id));
  final data = [
    for (final payment in snapshots)
      [payment.id, payment.updatedAt, payment.billUndoFingerprint],
  ];
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(jsonEncode(data))) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

class WalletCalculation {
  const WalletCalculation(
    this.opening,
    this.income,
    this.expenses,
    this.incoming,
    this.outgoing, [
    this.adjustments = 0,
    this.loaned = 0,
    this.repaid = 0,
  ]);
  final int opening,
      income,
      expenses,
      incoming,
      outgoing,
      adjustments,
      loaned,
      repaid;
  int get balance =>
      opening +
      income -
      expenses +
      incoming -
      outgoing +
      adjustments -
      loaned +
      repaid;
}

class Ledger {
  Ledger({
    required List<Category> categories,
    required List<Entry> entries,
    required Map<Wallet, int> openings,
    required Map<String, int> budgets,
    Preferences? preferences,
    List<Change> changes = const [],
    List<Wallet> wallets = Wallet.values,
    List<Bill> bills = const [],
    List<Loan> loans = const [],
    List<SavingsGoal> goals = const [],
    this.allowance,
  }) : categories = List.unmodifiable(categories),
       entries = List.unmodifiable(entries),
       openings = Map.unmodifiable(openings),
       budgets = Map.unmodifiable(budgets),
       preferences = preferences ?? const Preferences(),
       changes = List.unmodifiable(changes),
       wallets = List.unmodifiable(wallets),
       bills = List.unmodifiable(bills),
       loans = List.unmodifiable(loans),
       goals = List.unmodifiable(goals);
  factory Ledger.empty() => Ledger(
    categories: defaultCategories,
    entries: [],
    openings: {Wallet.cash: 0, Wallet.gcash: 0},
    budgets: {},
  );
  final List<Category> categories;
  final List<Entry> entries;
  final Map<Wallet, int> openings;
  final Map<String, int> budgets;
  final Preferences preferences;
  final List<Change> changes;
  final List<Wallet> wallets;
  final AllowanceSchedule? allowance;
  final List<Bill> bills;
  final List<Loan> loans;
  final List<SavingsGoal> goals;
  Bill? bill(String id) => bills.where((b) => b.id == id).firstOrNull;
  Loan? loan(String id) => loans.where((value) => value.id == id).firstOrNull;
  SavingsGoal? goal(String id) => goals.where((g) => g.id == id).firstOrNull;
  late final List<Loan> activeLoans = List.unmodifiable(
    loans.where((l) => !l.deleted),
  );
  late final List<SavingsGoal> activeGoals = List.unmodifiable(
    goals.where((g) => !g.deleted),
  );
  int get totalEarmarkedCentavos => activeGoals
      .where((g) => !g.archived)
      .fold(0, (sum, g) => sum + g.savedCentavos);
  int get unallocatedBalance => activeWalletBalance - totalEarmarkedCentavos;
  int get outstandingReceivablePrincipal => activeLoans
      .where((loan) => loan.direction == LoanDirection.lent)
      .fold(0, (sum, loan) => sum + loan.remainingCentavos(this));
  int get outstandingPayablePrincipal => activeLoans
      .where((loan) => loan.direction == LoanDirection.borrowed)
      .fold(0, (sum, loan) => sum + loan.remainingCentavos(this));
  int get outstandingLoanPrincipal => outstandingReceivablePrincipal;
  int get loanProjectionBalance =>
      activeWalletBalance +
      outstandingReceivablePrincipal -
      outstandingPayablePrincipal;
  late final Map<String, Set<String>> _paidBillDates = () {
    final dates = <String, Set<String>>{};
    for (final entry in active) {
      if (entry.billId != null && entry.billDueDate != null) {
        dates
            .putIfAbsent(entry.billId!, () => <String>{})
            .add(entry.billDueDate!);
      }
    }
    return dates;
  }();
  Set<String> billPaidDates(String id) =>
      Set.unmodifiable(_paidBillDates[id] ?? const <String>{});
  // Ledger snapshots are immutable. Derived indexes belong to one snapshot and
  // disappear naturally when an edit/restore creates its replacement.
  late final Map<String, Wallet> _walletIndex = {
    for (final w in wallets) w.id: w,
  };
  late final Map<String, Category> _categoryIndex = {
    for (final c in categories) c.id: c,
  };
  late final Map<String, Entry> _entryIndex = {
    for (final e in entries) e.id: e,
  };
  Wallet? wallet(Wallet? ref) => _walletIndex[ref?.id];
  bool hasWalletHistory(Wallet wallet) =>
      (openings[wallet] ?? 0) != 0 ||
      allowance?.wallet == wallet ||
      entries.any((e) => e.wallet == wallet || e.toWallet == wallet) ||
      changes.any(
        (c) =>
            c.after?.wallet == wallet ||
            c.after?.toWallet == wallet ||
            c.before?.wallet == wallet ||
            c.before?.toWallet == wallet ||
            c.afterLoan != null &&
                c.loanEntryIds.any((id) => entry(id)?.wallet == wallet),
      );
  late final List<Wallet> availableWallets = List.unmodifiable(
    wallets.where((w) => !w.archived),
  );
  late final int activeWalletBalance = availableWallets.fold(
    0,
    (sum, wallet) => sum + calculate(wallet).balance,
  );
  late final List<Wallet> quickWallets = List.unmodifiable(
    preferences.quickWallets
        .map((id) => _walletIndex[id])
        .whereType<Wallet>()
        .where((w) => !w.archived),
  );
  late final List<Entry> active = List.unmodifiable(
    entries.where((e) => !e.deleted).toList()..sort((a, b) {
      final date = b.date.compareTo(a.date);
      return date == 0 ? b.createdAt.compareTo(a.createdAt) : date;
    }),
  );
  late final List<Category> availableCategories = List.unmodifiable(
    otherExpenseLast(categories.where((c) => !c.archived), (c) => c),
  );

  /// The persisted quick-category selection, filtered for display only.
  /// Selection order and IDs remain untouched in preferences.
  late final List<Category> quickCategories = List.unmodifiable(
    otherExpenseLast(
      preferences.widgetCategories
          .map(category)
          .whereType<Category>()
          .where((c) => !c.archived)
          .take(4),
      (c) => c,
    ),
  );
  Category? category(String? id) => _categoryIndex[id];
  List<Category> categoriesFor(EntryKind kind) {
    if (kind == EntryKind.transfer) return const [];
    if (kind == EntryKind.expense) {
      return otherExpenseLast([
        ...availableCategories.where((c) => !c.isIncome),
        if (category(schoolSuppliesCategory.id) == null) schoolSuppliesCategory,
      ], (c) => c);
    }
    // Missing built-ins are offered to older ledgers and inserted atomically
    // with a saved entry. Merely changing type never changes ledger history.
    return [
      for (final builtin in defaultIncomeCategories)
        if (category(builtin.id) == null)
          builtin
        else if (!category(builtin.id)!.archived &&
            category(builtin.id)!.isIncome)
          category(builtin.id)!.name == 'Income' && builtin.id == 'income'
              ? category(builtin.id)!.copy(name: 'General income')
              : category(builtin.id)!,
      ...availableCategories.where(
        (c) => c.isIncome && !defaultIncomeCategories.any((b) => b.id == c.id),
      ),
    ];
  }

  Entry? entry(String id) => _entryIndex[id];
  final Map<Wallet, WalletCalculation> _walletCalculations = {};
  final Map<(EntryKind, String?, String?, String?), int> _totals = {};
  Ledger copy({
    List<Category>? categories,
    List<Entry>? entries,
    Map<Wallet, int>? openings,
    Map<String, int>? budgets,
    Preferences? preferences,
    List<Change>? changes,
    List<Wallet>? wallets,
    List<Bill>? bills,
    List<Loan>? loans,
    List<SavingsGoal>? goals,
    Object? allowance = _keepAllowance,
  }) => Ledger(
    categories: categories ?? this.categories,
    entries: entries ?? this.entries,
    openings: openings ?? this.openings,
    budgets: budgets ?? this.budgets,
    preferences: preferences ?? this.preferences,
    changes: changes ?? this.changes,
    wallets: wallets ?? this.wallets,
    bills: bills ?? this.bills,
    loans: loans ?? this.loans,
    goals: goals ?? this.goals,
    allowance: identical(allowance, _keepAllowance)
        ? this.allowance
        : allowance as AllowanceSchedule?,
  );

  Ledger withoutBillReminders() => copy(
    bills: [for (final bill in bills) bill.copy(remind: false)],
    changes: [
      for (final change in changes)
        if (change.isBillChange)
          Change(
            beforeBill: change.beforeBill?.copy(remind: false),
            afterBill: change.afterBill?.copy(enabled: false, remind: false),
            billPaymentCount: change.billPaymentCount,
            billPaymentFingerprint: change.billPaymentFingerprint,
          )
        else
          change,
    ],
  );
  WalletCalculation calculate(Wallet wallet) =>
      _walletCalculations.putIfAbsent(wallet, () {
        var income = 0,
            expenses = 0,
            incoming = 0,
            outgoing = 0,
            adjustments = 0,
            loaned = 0,
            repaid = 0;
        for (final e in entries.where((e) => !e.deleted)) {
          if (e.loanId != null) {
            if (e.wallet == wallet) {
              if (e.kind == EntryKind.expense) loaned += e.centavos;
              if (e.kind == EntryKind.income) repaid += e.centavos;
            }
          } else if (e.adjustment != null) {
            if (e.wallet == wallet) adjustments += e.adjustment!.difference;
          } else if (e.kind == EntryKind.transfer) {
            if (e.wallet == wallet) outgoing += e.centavos;
            if (e.toWallet == wallet) incoming += e.centavos;
          } else if (e.wallet == wallet) {
            if (e.kind == EntryKind.income) {
              income += e.centavos;
            } else {
              expenses += e.centavos;
            }
          }
        }
        return WalletCalculation(
          openings[wallet] ?? 0,
          income,
          expenses,
          incoming,
          outgoing,
          adjustments,
          loaned,
          repaid,
        );
      });

  int total(EntryKind kind, {String? month, String? date, String? categoryId}) {
    if (_totals.length >= 512) _totals.clear();
    return _totals.putIfAbsent(
      (kind, month, date, categoryId),
      () => entries
          .where(
            (e) =>
                !e.deleted &&
                e.loanId == null &&
                e.adjustment == null &&
                e.kind == kind &&
                (month == null || e.date.startsWith(month)) &&
                (date == null || e.date == date) &&
                (categoryId == null || e.categoryId == categoryId),
          )
          .fold(0, (sum, e) => sum + e.centavos),
    );
  }

  Ledger put(
    Entry next, {
    bool editing = false,
    bool restoringPayment = false,
    bool loanCorrection = false,
  }) {
    Entry.fromJson(next.toJson());
    if (next.loanId != null &&
        (!loanCorrection || next.loanAction != LoanAction.repayment)) {
      throw const LedgerException('Save loan activity from its loan details.');
    }
    final previous = entry(next.id);
    if (next.loanId != null) {
      final origin = loan(next.loanId!);
      final paidElsewhere = origin == null
          ? 0
          : origin.alreadyRepaidCentavos +
                active
                    .where(
                      (e) =>
                          e.id != next.id &&
                          e.loanId == origin.id &&
                          e.loanAction == LoanAction.repayment,
                    )
                    .fold(0, (sum, e) => sum + e.centavos);
      if (origin == null ||
          origin.deleted ||
          next.kind != origin.repaymentKind ||
          paidElsewhere + next.centavos > origin.principalCentavos ||
          previous != null && previous.loanId != next.loanId) {
        throw const LedgerException(
          'This loan changed or the repayment is invalid.',
        );
      }
    }
    final retainsWallets =
        editing &&
        previous != null &&
        next.kind == previous.kind &&
        next.wallet == previous.wallet &&
        next.toWallet == previous.toWallet;
    if (wallet(next.wallet) == null ||
        next.toWallet != null && wallet(next.toWallet) == null ||
        !retainsWallets &&
            (wallet(next.wallet)?.archived != false ||
                (next.toWallet != null &&
                    wallet(next.toWallet)?.archived != false))) {
      throw const LedgerException('Choose active wallets before saving.');
    }
    if (restoringPayment) {
      final origin = next.billId == null ? null : bill(next.billId!);
      if (previous == null ||
          !previous.deleted ||
          next.billId == null ||
          previous.billId != next.billId ||
          previous.billDueDate != next.billDueDate ||
          origin == null ||
          origin.deleted ||
          !origin.enabled ||
          !origin.containsDue(next.billDueDate!) ||
          origin.paymentId(next.billDueDate!) != next.id) {
        throw const LedgerException(
          'This bill payment cannot be recorded again.',
        );
      }
    }
    if (restoringPayment &&
        entries.any(
          (entry) =>
              entry.id != next.id &&
              !entry.deleted &&
              entry.billId == next.billId &&
              entry.billDueDate == next.billDueDate,
        )) {
      throw const LedgerException('This bill payment is already recorded.');
    }
    if (previous != null && !editing && !restoringPayment) {
      if (sameEntry(previous, next)) return this;
      throw const LedgerException(
        'This entry was already saved. Open History to edit it.',
      );
    }
    if (editing && (previous == null || previous.deleted)) {
      throw const LedgerException('This entry is no longer available to edit.');
    }
    if (next.categoryId != null &&
        (category(next.categoryId) == null ||
            category(next.categoryId)!.archived)) {
      throw const LedgerException('Choose an available category.');
    }
    if (entries.length >= 20000 && previous == null) {
      throw const LedgerException(
        'This ledger is full. Export a backup before starting another ledger.',
      );
    }
    return copy(
      entries: [...entries.where((e) => e.id != next.id), next],
      changes: [
        ...changes,
        Change(before: previous, after: next),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger saveLoan(Loan value, {Entry? issuance, bool editing = false}) {
    Loan.fromJson(value.toJson());
    final previous = loan(value.id);
    if (editing) {
      if (previous == null ||
          previous.deleted ||
          issuance != null ||
          value.direction != previous.direction ||
          value.funded != previous.funded ||
          value.alreadyRepaidCentavos != previous.alreadyRepaidCentavos) {
        throw const LedgerException(
          'This loan is no longer available to edit.',
        );
      }
      if (previous.paidCentavos(this) > value.principalCentavos) {
        throw const LedgerException(
          'The original amount cannot be below repayments.',
        );
      }
    } else if (previous != null ||
        loans.length >= maxLoans ||
        value.funded != (issuance != null)) {
      throw const LedgerException('This loan cannot be added.');
    }
    if (!editing && entries.length + (issuance == null ? 0 : 1) > 20000) {
      throw const LedgerException(
        'This ledger is full. Export a backup before starting another ledger.',
      );
    }
    if (issuance != null) {
      Entry.fromJson(issuance.toJson());
      if (issuance.loanId != value.id ||
          issuance.loanAction != LoanAction.issued ||
          issuance.kind != value.issuanceKind ||
          issuance.centavos != value.principalCentavos ||
          issuance.date != value.date ||
          wallet(issuance.wallet)?.archived != false ||
          (value.direction == LoanDirection.lent &&
              calculate(issuance.wallet).balance < issuance.centavos)) {
        throw const LedgerException(
          'Choose a wallet with enough funds for this loan.',
        );
      }
    }
    return copy(
      loans: [...loans.where((loan) => loan.id != value.id), value],
      entries: issuance == null ? entries : [...entries, issuance],
      changes: [
        ...changes,
        Change(
          beforeLoan: previous,
          afterLoan: value,
          loanEntryIds: issuance == null ? const [] : [issuance.id],
        ),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger removeBill(Bill reviewed, List<Entry> reviewedPayments, int now) {
    final before = bill(reviewed.id);
    if (before == null || before.deleted || !sameBill(before, reviewed)) {
      throw const LedgerException(
        'This bill changed. Review it again before deleting.',
      );
    }
    final payments = entries
        .where((entry) => entry.billId == before.id && !entry.deleted)
        .toList();
    final reviewedById = {
      for (final entry in reviewedPayments) entry.id: entry,
    };
    if (reviewedById.length != reviewedPayments.length ||
        reviewedById.length != payments.length ||
        payments.any((entry) => !sameEntry(reviewedById[entry.id], entry)) ||
        reviewedPayments.any(
          (entry) => entry.billId != before.id || entry.deleted,
        )) {
      throw const LedgerException(
        'A payment changed. Review the bill and its wallet credits again.',
      );
    }
    var lastBillDeletion = 0;
    for (final entry in entries) {
      if (entry.billId == before.id && entry.deletedAt != null) {
        lastBillDeletion = max(lastBillDeletion, entry.deletedAt!);
      }
    }
    if (lastBillDeletion >= 9000000000000000) {
      throw const LedgerException('This bill cannot be deleted right now.');
    }
    var deletedAt = max(now, before.deletedAt ?? 0);
    for (final payment in payments) {
      deletedAt = max(deletedAt, payment.updatedAt);
    }
    deletedAt = max(deletedAt, lastBillDeletion + 1);
    if (deletedAt > 9000000000000000) {
      throw const LedgerException('This bill cannot be deleted right now.');
    }
    final after = before.copy(
      enabled: false,
      remind: false,
      deletedAt: deletedAt,
    );
    final byId = {
      for (final payment in payments)
        payment.id: payment.withDeletion(deletedAt, preserveUpdatedAt: true),
    };
    return copy(
      bills: [...bills.where((bill) => bill.id != before.id), after],
      entries: [for (final entry in entries) byId[entry.id] ?? entry],
      changes: [
        ...changes,
        Change(
          beforeBill: before,
          afterBill: after,
          billPaymentCount: payments.length,
          billPaymentFingerprint: billPaymentFingerprint(payments),
        ),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger removeLoan(String id, int now) {
    final before = loan(id);
    if (before == null || before.deleted) return this;
    final activities = active.where((entry) => entry.loanId == id).toList();
    final after = before.copy(
      updatedAt: max(now, before.updatedAt),
      deletedAt: max(now, before.updatedAt),
    );
    final changed = {
      for (final entry in activities)
        entry.id: entry.withDeletion(max(now, entry.updatedAt)),
    };
    return copy(
      loans: [...loans.where((loan) => loan.id != id), after],
      entries: [for (final entry in entries) changed[entry.id] ?? entry],
      changes: [
        ...changes,
        Change(
          beforeLoan: before,
          afterLoan: after,
          loanEntryIds: activities.map((entry) => entry.id).toList(),
        ),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger putLoanRepayment(Loan reviewed, Entry repayment) {
    final current = loan(reviewed.id);
    final existing = entry(repayment.id);
    if (current == null ||
        current.deleted ||
        !sameLoan(current, reviewed) ||
        repayment.loanId != current.id ||
        repayment.loanAction != LoanAction.repayment ||
        repayment.kind != current.repaymentKind ||
        repayment.centavos >
            current.remainingCentavos(this) +
                (existing?.deleted == false ? existing!.centavos : 0) ||
        wallet(repayment.wallet)?.archived != false) {
      throw const LedgerException(
        'This loan changed or the repayment is invalid.',
      );
    }
    if (current.isPayable) {
      final walletBefore = calculate(repayment.wallet).balance +
          (existing != null &&
                  !existing.deleted &&
                  existing.wallet == repayment.wallet
              ? existing.centavos
              : 0);
      if (walletBefore < repayment.centavos) {
        throw const LedgerException(
          'Choose a wallet with enough funds for this repayment.',
        );
      }
    }
    return put(
      repayment,
      editing: existing != null,
      loanCorrection: true,
    );
  }

  Ledger deleteLoanRepayment(String id, int now) {
    final before = entry(id);
    if (before == null ||
        before.deleted ||
        before.loanId == null ||
        before.loanAction != LoanAction.repayment ||
        loan(before.loanId!)?.deleted != false) {
      return this;
    }
    final after = before.withDeletion(max(now, before.updatedAt));
    return copy(
      entries: [
        for (final value in entries)
          if (value.id == id) after else value,
      ],
      changes: [
        ...changes,
        Change(before: before, after: after),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger restoreLoanRepayment(String id, int now) {
    final before = entry(id);
    if (before == null ||
        !before.deleted ||
        before.loanId == null ||
        before.loanAction != LoanAction.repayment) {
      return this;
    }
    final origin = loan(before.loanId!);
    if (origin == null ||
        origin.deleted ||
        before.kind != origin.repaymentKind ||
        origin.remainingCentavos(this) < before.centavos ||
        wallet(before.wallet)?.archived != false ||
        (origin.isPayable &&
            calculate(before.wallet).balance < before.centavos)) {
      throw const LedgerException('This repayment cannot be restored.');
    }
    final after = before.withDeletion(null);
    return copy(
      entries: [
        for (final value in entries)
          if (value.id == id) after else value,
      ],
      changes: [
        ...changes,
        Change(before: before, after: after),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger delete(String id, int now) {
    final before = entry(id);
    if (before == null || before.deleted) return this;
    if (before.loanId != null) {
      throw const LedgerException(
        'Correct loan activity from its loan details.',
      );
    }
    final after = before.withDeletion(max(now, before.updatedAt));
    return copy(
      entries: [
        for (final e in entries)
          if (e.id == id) after else e,
      ],
      changes: [
        ...changes,
        Change(before: before, after: after),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger restoreDeleted(String id, int now) {
    final before = entry(id);
    if (before == null || !before.deleted) return this;
    if (before.loanId != null) {
      throw const LedgerException(
        'Restore loan activity from its loan details.',
      );
    }
    if (before.billId != null) {
      final origin = bill(before.billId!);
      final dueDate = before.billDueDate;
      if (origin == null ||
          origin.deleted ||
          dueDate == null ||
          !origin.containsDue(dueDate) ||
          origin.paymentId(dueDate) != before.id) {
        throw const LedgerException(
          'A payment under a deleted bill cannot be restored by itself. Undo the bill deletion.',
        );
      }
      if (entries.any(
        (entry) =>
            entry.id != before.id &&
            !entry.deleted &&
            entry.billId == before.billId &&
            entry.billDueDate == dueDate,
      )) {
        throw const LedgerException('This bill payment is already recorded.');
      }
    }
    final after = Entry(
      id: before.id,
      kind: before.kind,
      centavos: before.centavos,
      date: before.date,
      wallet: before.wallet,
      toWallet: before.toWallet,
      categoryId: before.categoryId,
      note: before.note,
      createdAt: before.createdAt,
      updatedAt: max(now, before.updatedAt),
      scheduleId: before.scheduleId,
      occurrenceDate: before.occurrenceDate,
      billId: before.billId,
      billDueDate: before.billDueDate,
      adjustment: before.adjustment,
      loanId: before.loanId,
      loanAction: before.loanAction,
    );
    return copy(
      entries: [
        for (final e in entries)
          if (e.id == id) after else e,
      ],
      changes: [
        ...changes,
        Change(before: before, after: after),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger undo(int now) {
    if (changes.isEmpty) {
      throw const LedgerException('There is no transaction change to undo.');
    }
    final change = changes.last;
    if (change.isGoalChange) {
      final afterGoal = change.afterGoal!;
      if (!sameGoal(goal(afterGoal.id), afterGoal)) {
        throw const LedgerException(
          'This savings goal changed again. Review it in Goals.',
        );
      }
      final restored =
          change.beforeGoal ??
          afterGoal.copy(
            updatedAt: max(now, afterGoal.updatedAt),
            deletedAt: max(now, afterGoal.updatedAt),
          );
      return copy(
        goals: [...goals.where((g) => g.id != afterGoal.id), restored],
        changes: changes.sublist(0, changes.length - 1),
      );
    }
    if (change.isLoanChange) {
      final afterLoan = change.afterLoan;
      if (afterLoan == null || !sameLoan(loan(afterLoan.id), afterLoan)) {
        throw const LedgerException(
          'This loan changed again. Review its details.',
        );
      }
      final previous = change.beforeLoan;
      final restoredLoan =
          previous ??
          afterLoan.copy(
            updatedAt: max(now, afterLoan.updatedAt),
            deletedAt: max(now, afterLoan.updatedAt),
          );
      final targetEntries = <String, Entry>{
        for (final activityId in change.loanEntryIds)
          if (entry(activityId) case final activity?)
            activityId: activity.withDeletion(
              previous == null ? max(now, activity.updatedAt) : null,
            ),
      };
      return copy(
        loans: [
          ...loans.where((value) => value.id != afterLoan.id),
          restoredLoan,
        ],
        entries: [
          for (final value in entries) targetEntries[value.id] ?? value,
        ],
        changes: changes.sublist(0, changes.length - 1),
      );
    }
    if (change.isBillChange) {
      final afterBill = change.afterBill!;
      final beforeBill = change.beforeBill!;
      final deletedAt = afterBill.deletedAt!;
      if (!sameBill(bill(afterBill.id), afterBill) ||
          entries.any(
            (entry) => entry.billId == afterBill.id && !entry.deleted,
          )) {
        throw const LedgerException(
          'This bill changed again. Review its payment history.',
        );
      }
      final restoredPayments = <String, Entry>{};
      final paymentSnapshot = entries
          .where(
            (entry) =>
                entry.billId == afterBill.id && entry.deletedAt == deletedAt,
          )
          .toList();
      if (paymentSnapshot.length != change.billPaymentCount ||
          billPaymentFingerprint(paymentSnapshot) !=
              change.billPaymentFingerprint) {
        throw const LedgerException(
          'A bill payment changed again. Review its wallet history.',
        );
      }
      for (final current in paymentSnapshot) {
        final dueDate = current.billDueDate;
        if (!current.deleted ||
            current.billId != afterBill.id ||
            current.updatedAt > deletedAt ||
            dueDate == null ||
            !beforeBill.containsDue(dueDate) ||
            beforeBill.paymentId(dueDate) != current.id) {
          throw const LedgerException(
            'A bill payment changed again. Review its wallet history.',
          );
        }
        restoredPayments[current.id] = current.withDeletion(
          null,
          preserveUpdatedAt: true,
        );
      }
      return copy(
        bills: [...bills.where((bill) => bill.id != afterBill.id), beforeBill],
        entries: [
          for (final value in entries) restoredPayments[value.id] ?? value,
        ],
        changes: changes.sublist(0, changes.length - 1),
      );
    }
    final afterEntry = change.after!;
    if (!sameEntry(entry(afterEntry.id), afterEntry)) {
      throw const LedgerException(
        'This entry changed again. Review it in History.',
      );
    }
    final restored =
        change.before ??
        afterEntry.withDeletion(max(now, afterEntry.updatedAt));
    return copy(
      entries: [
        for (final e in entries)
          if (e.id == restored.id) restored else e,
      ],
      changes: changes.sublist(0, changes.length - 1),
    );
  }

  Ledger saveGoal(SavingsGoal value, {bool editing = false}) {
    SavingsGoal.fromJson(value.toJson());
    final previous = goal(value.id);
    if (editing) {
      if (previous == null || previous.deleted) {
        throw const LedgerException(
          'This savings goal is no longer available.',
        );
      }
    } else if (previous != null || activeGoals.length >= maxGoals) {
      throw const LedgerException(
        'Keep up to 100 active savings goals.',
      );
    }
    return copy(
      goals: [...goals.where((g) => g.id != value.id), value],
      changes: [
        ...changes,
        Change(beforeGoal: previous, afterGoal: value),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Ledger removeGoal(String id, int now) {
    final before = goal(id);
    if (before == null || before.deleted) return this;
    final after = before.copy(
      updatedAt: max(now, before.updatedAt),
      deletedAt: max(now, before.updatedAt),
    );
    return copy(
      goals: [
        for (final g in goals)
          if (g.id == id) after else g,
      ],
      changes: [
        ...changes,
        Change(beforeGoal: before, afterGoal: after),
      ].reversed.take(30).toList().reversed.toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'application': 'pocket_entry',
    'schemaVersion': schemaVersion,
    'currency': 'PHP',
    'categories': categories.map((c) => c.toJson()).toList(),
    'entries': entries.map((e) => e.toJson()).toList(),
    'wallets': wallets.map((w) => w.toJson()).toList(),
    'allowance': allowance?.toJson(),
    'bills': bills.map((b) => b.toJson()).toList(),
    'loans': loans.map((loan) => loan.toJson()).toList(),
    if (goals.isNotEmpty) 'goals': goals.map((g) => g.toJson()).toList(),
    'openings': {for (final w in wallets) w.name: openings[w] ?? 0},
    'budgets': budgets,
    'preferences': preferences.toJson(),
    'changes': changes.map((c) => c.toJson()).toList(),
  };
  String encode() => jsonEncode(toJson());

  static String _csvCell(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  String encodeCsv({Iterable<Entry>? entries}) {
    final rows = entries ?? active;
    final out = StringBuffer(
      'Date,Kind,Amount (PHP),Category,Wallet,Destination Wallet,Note,Reference\r\n',
    );
    for (final e in rows) {
      final kindLabel = switch (e.kind) {
        EntryKind.expense => 'Expense',
        EntryKind.income => 'Income',
        EntryKind.transfer => 'Transfer',
      };
      final loanOrigin = e.loanId == null ? null : loan(e.loanId!);
      final categoryLabel = loanOrigin != null
          ? (e.loanAction == LoanAction.issued
                ? (loanOrigin.isPayable
                      ? 'Borrowed from ${loanOrigin.borrower}'
                      : 'Loan to ${loanOrigin.borrower}')
                : (loanOrigin.isPayable
                      ? 'Paid back ${loanOrigin.borrower}'
                      : 'Repayment from ${loanOrigin.borrower}'))
          : e.adjustment != null
          ? 'Balance adjustment'
          : e.kind == EntryKind.transfer
          ? 'Transfer'
          : (category(e.categoryId)?.name ?? '');
      final walletLabel = wallet(e.wallet)?.label ?? e.wallet.id;
      final destLabel = e.toWallet == null
          ? ''
          : (wallet(e.toWallet)?.label ?? e.toWallet!.id);
      final amountText = (e.centavos / 100).toStringAsFixed(2);
      out.write(
        [
          _csvCell(e.date),
          _csvCell(kindLabel),
          _csvCell(amountText),
          _csvCell(categoryLabel),
          _csvCell(walletLabel),
          _csvCell(destLabel),
          _csvCell(e.note),
          _csvCell(e.id),
        ].join(','),
      );
      out.write('\r\n');
    }
    return out.toString();
  }

  factory Ledger.decode(String text) {
    if (utf8.encode(text).length > maxBackupBytes) {
      throw const LedgerException('Choose a Ponpon backup smaller than 5 MB.');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const LedgerException(
        'This file is not valid JSON. Choose a Ponpon backup.',
      );
    }
    var map = object(decoded);
    if (map['application'] != 'pocket_entry' || map['currency'] != 'PHP') {
      throw const LedgerException('Choose a PHP backup made by Ponpon.');
    }
    final version = map['schemaVersion'];
    if (version is! int) {
      throw const LedgerException('The backup schema version is invalid.');
    }
    if (version == 1) map = migrateV1(map);
    if (version == 1 || version == 2) {
      map = migrateV2(map);
    } else if (version == 5 || version == 6) {
      map = {
        ...map,
        'schemaVersion': schemaVersion,
        'loans': map['loans'] ?? <dynamic>[],
        'goals': map['goals'] ?? <dynamic>[],
      };
    } else if (version != 3 && version != 4 && version != schemaVersion) {
      throw const LedgerException(
        'This backup version is not supported. Your current data is unchanged.',
      );
    }
    final rawWallets = map['wallets'];
    if (rawWallets is! List || rawWallets.isEmpty || rawWallets.length > 20) {
      throw const LedgerException('Keep one to twenty wallets.');
    }
    final wallets = rawWallets.map(Wallet.fromJson).toList();
    final walletIds = wallets.map((w) => w.id).toSet();
    if (wallets.map((w) => w.label.toLowerCase()).toSet().length !=
        wallets.length) {
      throw const LedgerException('Wallet names must be distinct.');
    }
    if (walletIds.length != wallets.length) {
      throw const LedgerException(
        'Wallet identifiers or active wallets are invalid.',
      );
    }
    final allowance = map['allowance'] == null
        ? null
        : AllowanceSchedule.fromJson(map['allowance']);
    if (allowance != null &&
        (!walletIds.contains(allowance.wallet.id) ||
            allowance.enabled &&
                wallets.where((w) => w == allowance.wallet).single.archived)) {
      throw const LedgerException(
        'The allowance wallet is missing or archived.',
      );
    }
    final rawCategories = map['categories'],
        rawEntries = map['entries'],
        rawChanges = map['changes'];
    if (rawCategories is! List ||
        rawCategories.isEmpty ||
        rawCategories.length > 100 ||
        rawEntries is! List ||
        rawEntries.length > 20000 ||
        rawChanges is! List ||
        rawChanges.length > 30) {
      throw const LedgerException(
        'The backup has invalid or excessive records.',
      );
    }
    final rawBills = map['bills'] ?? <dynamic>[];
    if (rawBills is! List || rawBills.length > maxBillRecords) {
      throw const LedgerException('The backup contains too many bill records.');
    }
    final bills = rawBills.map(Bill.fromJson).toList();
    final billsById = {for (final bill in bills) bill.id: bill};
    if (bills.map((b) => b.id).toSet().length != bills.length) {
      throw const LedgerException('The backup contains duplicate bills.');
    }
    if (bills.where((bill) => !bill.deleted).length > maxActiveBills) {
      throw const LedgerException('Keep up to 100 active or paused bills.');
    }
    final categories = rawCategories.map(Category.fromJson).toList();
    final entries = rawEntries.map(Entry.fromJson).toList();
    final entriesById = {for (final entry in entries) entry.id: entry};
    final changes = rawChanges.map(Change.fromJson).toList();
    final rawLoans = map['loans'] ?? <dynamic>[];
    if (rawLoans is! List || rawLoans.length > maxLoans) {
      throw const LedgerException(
        'Keep up to 100 loans, including completed loans.',
      );
    }
    final loans = rawLoans.map(Loan.fromJson).toList();
    if (loans.map((loan) => loan.id).toSet().length != loans.length) {
      throw const LedgerException('The backup contains duplicate loans.');
    }
    final rawGoals = map['goals'] ?? <dynamic>[];
    if (rawGoals is! List || rawGoals.length > 500) {
      throw const LedgerException('The backup has too many savings goal records.');
    }
    final goals = rawGoals.map(SavingsGoal.fromJson).toList();
    if (goals.map((g) => g.id).toSet().length != goals.length) {
      throw const LedgerException('The backup contains duplicate savings goals.');
    }
    if (goals.where((g) => !g.deleted).length > maxGoals) {
      throw const LedgerException('Keep up to 100 active savings goals.');
    }
    final goalIds = goals.map((g) => g.id).toSet();
    if (categories.map((c) => c.id).toSet().length != categories.length ||
        entries.map((e) => e.id).toSet().length != entries.length) {
      throw const LedgerException('The backup contains duplicate identifiers.');
    }
    if (!categories.any((c) => !c.archived)) {
      throw const LedgerException('Keep at least one available category.');
    }
    final categoryIds = categories.map((c) => c.id).toSet();
    for (final e in [
      ...entries,
      ...changes.expand(
        (c) => [if (c.before != null) c.before!, if (c.after != null) c.after!],
      ),
    ]) {
      if (!walletIds.contains(e.wallet.id) ||
          e.toWallet != null && !walletIds.contains(e.toWallet!.id)) {
        throw const LedgerException(
          'A transaction references a missing wallet.',
        );
      }
      if (e.billId != null) {
        final origin = billsById[e.billId];
        if (origin == null || !origin.containsDue(e.billDueDate!)) {
          throw const LedgerException(
            'A bill payment origin is missing or invalid.',
          );
        }
      }
      if (e.scheduleId != null && e.scheduleId != allowance?.id) {
        throw const LedgerException('An allowance origin is missing.');
      }
      if (e.categoryId != null && !categoryIds.contains(e.categoryId)) {
        throw const LedgerException(
          'A transaction references a missing category.',
        );
      }
    }
    if (changes.any(
      (c) => c.after != null && !entriesById.containsKey(c.after!.id),
    )) {
      throw const LedgerException('A change references a missing transaction.');
    }
    final activeBillPaymentCounts = <String, int>{};
    for (final entry in entries) {
      if (entry.billId != null && !entry.deleted) {
        activeBillPaymentCounts.update(
          entry.billId!,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    for (final bill in bills.where((bill) => bill.deleted)) {
      if (bill.enabled || bill.remind) {
        throw const LedgerException('A deleted bill must be inactive.');
      }
      if (activeBillPaymentCounts.containsKey(bill.id)) {
        throw const LedgerException('A deleted bill has an active payment.');
      }
    }
    final billPaymentsByMarker = <(String, int), List<Entry>>{};
    for (final entry in entries) {
      if (entry.billId != null && entry.deletedAt != null) {
        billPaymentsByMarker
            .putIfAbsent((entry.billId!, entry.deletedAt!), () => <Entry>[])
            .add(entry);
      }
    }
    for (final change in changes.where((change) => change.isBillChange)) {
      final afterBill = change.afterBill!;
      final currentBill = billsById[afterBill.id];
      if (currentBill == null || !sameBill(currentBill, afterBill)) {
        throw const LedgerException('A bill change references a missing bill.');
      }
      final marker = afterBill.deletedAt!;
      final payments = billPaymentsByMarker[(afterBill.id, marker)] ?? const [];
      if (payments.length != change.billPaymentCount ||
          billPaymentFingerprint(payments) != change.billPaymentFingerprint) {
        throw const LedgerException(
          'A bill change references an invalid payment set.',
        );
      }
      for (final current in payments) {
        final dueDate = current.billDueDate;
        if (!current.deleted ||
            current.updatedAt > marker ||
            dueDate == null ||
            !afterBill.containsDue(dueDate) ||
            afterBill.paymentId(dueDate) != current.id) {
          throw const LedgerException(
            'A bill change references an invalid payment.',
          );
        }
      }
    }
    final loanIds = loans.map((loan) => loan.id).toSet();
    for (final loan in loans) {
      final activity = entries
          .where((entry) => entry.loanId == loan.id)
          .toList();
      final issued = activity
          .where((entry) => entry.loanAction == LoanAction.issued)
          .toList();
      if (loan.funded &&
              (issued.length != 1 ||
                  issued.single.centavos != loan.principalCentavos ||
                  issued.single.date != loan.date ||
                  issued.single.kind != loan.issuanceKind) ||
          !loan.funded && issued.isNotEmpty ||
          activity.any(
            (entry) =>
                entry.loanAction == LoanAction.repayment &&
                entry.kind != loan.repaymentKind,
          ) ||
          loan.deleted && activity.any((entry) => !entry.deleted)) {
        throw const LedgerException('A loan has inconsistent activity.');
      }
      final paid = activity
          .where(
            (entry) =>
                entry.loanAction == LoanAction.repayment && !entry.deleted,
          )
          .fold(
            loan.alreadyRepaidCentavos,
            (sum, entry) => sum + entry.centavos,
          );
      if (paid > loan.principalCentavos) {
        throw const LedgerException(
          'Loan repayments exceed the original amount.',
        );
      }
    }
    for (final entry in entries.where((entry) => entry.loanId != null)) {
      if (!loanIds.contains(entry.loanId)) {
        throw const LedgerException('A transaction references a missing loan.');
      }
    }
    for (final change in changes.where((change) => change.isLoanChange)) {
      final id = (change.afterLoan ?? change.beforeLoan)!.id;
      if (!loanIds.contains(id) ||
          change.loanEntryIds.any(
            (entryId) => !entries.any(
              (entry) => entry.id == entryId && entry.loanId == id,
            ),
          )) {
        throw const LedgerException(
          'A change references a missing loan activity.',
        );
      }
    }
    for (final change in changes.where((change) => change.isGoalChange)) {
      if (!goalIds.contains(change.afterGoal!.id)) {
        throw const LedgerException('A change references a missing goal.');
      }
    }
    final openingMap = object(map['openings']);
    if (openingMap.keys.toSet().difference(walletIds).isNotEmpty) {
      throw const LedgerException(
        'The backup contains an unknown opening wallet.',
      );
    }
    final openings = {
      for (final w in wallets)
        w: intField(openingMap, w.name, min: -maxCentavos),
    };
    final budgetMap = object(map['budgets']);
    if (budgetMap.length > 3600) {
      throw const LedgerException('The backup has too many budgets.');
    }
    final budgets = <String, int>{};
    for (final key in budgetMap.keys) {
      if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(key)) {
        throw const LedgerException('A budget month is invalid.');
      }
      localDay('$key-01');
      budgets[key] = intField(budgetMap, key);
    }
    final preferences = Preferences.fromJson(map['preferences']);
    if (preferences.widgetCategories.any((id) => !categoryIds.contains(id))) {
      throw const LedgerException('A widget category is missing.');
    }
    if (preferences.quickWallets.any(
      (id) => !wallets.any((w) => w.id == id && !w.archived),
    )) {
      throw const LedgerException('A preferred wallet is missing or archived.');
    }
    return Ledger(
      wallets: wallets,
      allowance: allowance,
      bills: bills,
      loans: loans,
      goals: goals,
      categories: categories,
      entries: entries,
      openings: openings,
      budgets: budgets,
      preferences: preferences,
      changes: changes,
    );
  }
}

Map<String, dynamic> migrateV1(Map<String, dynamic> old) {
  final migrated = Map<String, dynamic>.from(old);
  migrated['schemaVersion'] = 2;
  migrated['changes'] = <dynamic>[];
  migrated['preferences'] =
      migrated['preferences'] ?? const Preferences().toJson();
  if (old['entries'] is List) {
    migrated['entries'] = (old['entries'] as List).map((value) {
      final entry = Map<String, dynamic>.from(object(value));
      entry.putIfAbsent('deletedAt', () => null);
      entry['updatedAt'] = entry['updatedAt'] ?? entry['createdAt'];
      return entry;
    }).toList();
  }
  if (old['categories'] is List) {
    migrated['categories'] = (old['categories'] as List).map((value) {
      final category = Map<String, dynamic>.from(object(value));
      category['archived'] = category['archived'] ?? false;
      return category;
    }).toList();
  }
  return migrated;
}

Map<String, dynamic> migrateV2(Map<String, dynamic> old) => {
  ...old,
  'schemaVersion': 3,
  'wallets': Wallet.values.map((w) => w.toJson()).toList(),
  'allowance': null,
};

class RestorePreview {
  const RestorePreview({
    required this.ledger,
    required this.added,
    required this.skipped,
    required this.base,
  });
  final Ledger ledger;
  final int added, skipped;
  final String base;
}

RestorePreview previewRestore(Ledger current, Ledger imported) {
  final currentCategories = jsonEncode(
    current.categories.map((c) => c.toJson()).toList(),
  );
  final defaultCategorySets = [
    jsonEncode(defaultCategories.map((c) => c.toJson()).toList()),
    jsonEncode(
      defaultCategories
          .where((c) => c.id != schoolSuppliesCategory.id)
          .map((c) => c.toJson())
          .toList(),
    ),
  ];
  final pristine =
      current.entries.isEmpty &&
      current.loans.isEmpty &&
      current.goals.isEmpty &&
      current.allowance == null &&
      current.bills.isEmpty &&
      jsonEncode(current.wallets.map((w) => w.toJson()).toList()) ==
          jsonEncode(Wallet.values.map((w) => w.toJson()).toList()) &&
      current.budgets.isEmpty &&
      current.openings.values.every((v) => v == 0) &&
      defaultCategorySets.contains(currentCategories);
  if (pristine) {
    return RestorePreview(
      ledger: imported.copy(
        preferences: imported.preferences.copy(
          welcomed: current.preferences.welcomed,
          balanceWidgetVisible: current.preferences.balanceWidgetVisible,
        ),
        allowance: imported.allowance?.copy(enabled: false),
        bills: imported.bills.map((bill) => bill.copy(remind: false)).toList(),
        changes: imported.withoutBillReminders().changes,
      ),
      added: imported.entries.length,
      skipped: 0,
      base: current.encode(),
    );
  }
  final categories = [...current.categories];
  for (final c in imported.categories) {
    final existing = current.category(c.id);
    if (existing == null) {
      categories.add(c);
    } else if (jsonEncode(existing.toJson()) != jsonEncode(c.toJson())) {
      throw const LedgerException(
        'A category changed since this backup. Use a fresh backup; nothing has been restored.',
      );
    }
  }
  final entries = [...current.entries];
  var skipped = 0, added = 0;
  for (final e in imported.entries) {
    final existing = current.entry(e.id);
    if (existing == null) {
      entries.add(e);
      added++;
    } else if (sameEntry(existing, e)) {
      skipped++;
    } else {
      throw const LedgerException(
        'An entry changed since this backup. It will not be duplicated or overwritten. Use a fresh backup.',
      );
    }
  }
  final wallets = [...current.wallets];
  final openings = {...current.openings};
  for (final w in imported.wallets) {
    final old = current.wallet(w);
    if (old == null) {
      wallets.add(w);
      openings[w] = imported.openings[w]!;
    } else if (jsonEncode(old.toJson()) != jsonEncode(w.toJson()) ||
        current.openings[w] != imported.openings[w]) {
      throw const LedgerException(
        'A wallet or opening balance differs. Nothing has been restored.',
      );
    }
  }
  var allowance = current.allowance;
  if (imported.allowance != null) {
    if (allowance == null) {
      allowance = imported.allowance!.copy(enabled: false);
    } else if (jsonEncode(allowance.toJson()) !=
        jsonEncode(imported.allowance!.toJson())) {
      throw const LedgerException(
        'Allowance schedules differ. Nothing has been restored.',
      );
    }
  }
  final bills = [...current.bills];
  for (final bill in imported.bills) {
    final existing = current.bill(bill.id);
    if (existing == null) {
      bills.add(bill.copy(remind: false));
    } else if (jsonEncode(existing.copy(remind: false).toJson()) !=
        jsonEncode(bill.copy(remind: false).toJson())) {
      throw const LedgerException(
        'Bill schedules differ. Nothing has been restored.',
      );
    }
  }
  final loans = [...current.loans];
  for (final value in imported.loans) {
    final existing = current.loan(value.id);
    if (existing == null) {
      loans.add(value);
    } else if (!sameLoan(existing, value)) {
      throw const LedgerException(
        'A loan differs from this backup. Nothing has been restored.',
      );
    }
  }
  final goals = [...current.goals];
  for (final value in imported.goals) {
    final existing = current.goal(value.id);
    if (existing == null) {
      goals.add(value);
    } else if (!sameGoal(existing, value)) {
      throw const LedgerException(
        'A savings goal differs from this backup. Nothing has been restored.',
      );
    }
  }
  final budgets = {...current.budgets};
  for (final item in imported.budgets.entries) {
    if (budgets.containsKey(item.key) && budgets[item.key] != item.value) {
      throw const LedgerException(
        'A budget differs from this backup. Nothing has been restored.',
      );
    }
    budgets[item.key] = item.value;
  }
  final merged = current.copy(
    categories: categories,
    entries: entries,
    budgets: budgets,
    wallets: wallets,
    openings: openings,
    allowance: allowance,
    bills: bills,
    loans: loans,
    goals: goals,
  );
  Ledger.decode(merged.encode());
  return RestorePreview(
    ledger: merged,
    added: added,
    skipped: skipped,
    base: current.encode(),
  );
}

class Draft {
  Draft({
    String? id,
    this.amount = '',
    this.kind = EntryKind.expense,
    String? date,
    this.categoryId,
    this.note = '',
    this.from = Wallet.cash,
    this.to = Wallet.gcash,
    this.editingId,
    this.repeatEntry = false,
    this.repeatCategoryExplicit = false,
    this.preferredWallet,
  }) : id = id ?? newId(),
       date = date ?? dayKey(DateTime.now());
  final String id;
  String amount;
  EntryKind kind;
  String date;
  String? categoryId;
  String note;
  Wallet from, to;
  String? editingId;
  bool repeatEntry;
  bool repeatCategoryExplicit;
  Wallet? preferredWallet;
  bool get dirty => amount.isNotEmpty || note.isNotEmpty || editingId != null;
  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'kind': kind.name,
    'date': date,
    'categoryId': categoryId,
    'note': note,
    'from': from.name,
    'to': to.name,
    'editingId': editingId,
    'repeatEntry': repeatEntry,
    'repeatCategoryExplicit': repeatCategoryExplicit,
    'preferredWallet': preferredWallet?.name,
  };
  factory Draft.fromEntry(Entry e) => Draft(
    id: e.id,
    amount: moneyInput(e.centavos),
    kind: e.kind,
    date: e.date,
    categoryId: e.categoryId,
    note: e.note,
    from: e.wallet,
    to: e.toWallet ?? Wallet.gcash,
    editingId: e.id,
  );
  factory Draft.fromJson(dynamic value) {
    final map = object(value);
    final date = stringField(map, 'date', max: 10);
    localDay(date);
    final amount = stringField(map, 'amount', max: 12);
    if (amount.isNotEmpty &&
        !RegExp(r'^\d{0,9}(?:\.\d{0,2})?$').hasMatch(amount)) {
      throw const LedgerException('The saved amount is invalid.');
    }
    final kind = EntryKind.values
        .where((k) => k.name == map['kind'])
        .firstOrNull;
    if (kind == null) {
      throw const LedgerException('The saved entry type is invalid.');
    }
    return Draft(
      id: idField(map, 'id'),
      amount: amount,
      kind: kind,
      date: date,
      categoryId: map['categoryId'] == null ? null : idField(map, 'categoryId'),
      note: stringField(map, 'note'),
      from: walletField(map['from']),
      to: walletField(map['to'] ?? (map['from'] == 'cash' ? 'gcash' : 'cash')),
      editingId: map['editingId'] == null ? null : idField(map, 'editingId'),
      repeatEntry: boolField(map, 'repeatEntry'),
      repeatCategoryExplicit: boolField(map, 'repeatCategoryExplicit'),
      preferredWallet: map['preferredWallet'] == null
          ? null
          : walletField(map['preferredWallet']),
    );
  }
}
