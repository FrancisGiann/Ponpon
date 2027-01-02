import 'package:flutter/cupertino.dart';

import 'ledger.dart';

enum PonPonMilestone {
  firstEntry,
  finishedBill,
  finalLoanRepayment,
  sevenDayStreak,
  underBudgetMonth,
  goalCompleted,
  fiftyEntries,
}

extension PonPonMilestoneDetails on PonPonMilestone {
  String get title => switch (this) {
    PonPonMilestone.firstEntry => 'First steps',
    PonPonMilestone.finishedBill => 'Bill pathfinder',
    PonPonMilestone.finalLoanRepayment => 'Kind return',
    PonPonMilestone.sevenDayStreak => '7-day streak',
    PonPonMilestone.underBudgetMonth => 'On target',
    PonPonMilestone.goalCompleted => 'Goal reached',
    PonPonMilestone.fiftyEntries => 'Consistent logger',
  };

  String get description => switch (this) {
    PonPonMilestone.firstEntry => 'Record your first everyday entry.',
    PonPonMilestone.finishedBill => 'Finish a fixed-term bill.',
    PonPonMilestone.finalLoanRepayment => 'Record the final loan repayment.',
    PonPonMilestone.sevenDayStreak =>
      'Log entries across 7 consecutive days.',
    PonPonMilestone.underBudgetMonth =>
      'Finish a budgeted month within your spending limit.',
    PonPonMilestone.goalCompleted => 'Reach 100% of a savings goal.',
    PonPonMilestone.fiftyEntries => 'Record 50 active entries in your ledger.',
  };

  IconData get icon => switch (this) {
    PonPonMilestone.firstEntry => CupertinoIcons.sparkles,
    PonPonMilestone.finishedBill => CupertinoIcons.checkmark_seal_fill,
    PonPonMilestone.finalLoanRepayment => CupertinoIcons.heart_circle_fill,
    PonPonMilestone.sevenDayStreak => CupertinoIcons.flame_fill,
    PonPonMilestone.underBudgetMonth => CupertinoIcons.scope,
    PonPonMilestone.goalCompleted => CupertinoIcons.flag_fill,
    PonPonMilestone.fiftyEntries => CupertinoIcons.rosette,
  };
}

/// Milestone progress is derived from the active ledger so restore and undo
/// stay consistent without persisting duplicate achievement state.
class PonPonMilestones {
  static bool _hasSevenDayStreak(Ledger ledger) {
    final days =
        ledger.active
            .where((entry) => entry.adjustment == null)
            .map((entry) => localDay(entry.date))
            .toSet()
            .toList()
          ..sort();
    if (days.length < 7) return false;
    var streak = 1;
    for (var i = 1; i < days.length; i++) {
      if (days[i].difference(days[i - 1]).inDays == 1) {
        streak++;
        if (streak >= 7) return true;
      } else {
        streak = 1;
      }
    }
    return false;
  }

  static bool _hasUnderBudgetPastMonth(Ledger ledger, DateTime now) {
    final currentMonth = monthKey(now);
    for (final entry in ledger.budgets.entries) {
      final month = entry.key;
      final budget = entry.value;
      if (budget <= 0 || month.compareTo(currentMonth) >= 0) continue;
      if (ledger.total(EntryKind.expense, month: month) <= budget) {
        return true;
      }
    }
    return false;
  }

  static Set<PonPonMilestone> earned(Ledger ledger, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    return {
      if (ledger.active.any(
        (entry) =>
            entry.adjustment == null &&
            entry.billId == null &&
            entry.loanId == null,
      ))
        PonPonMilestone.firstEntry,
      if (ledger.bills.any(
        (bill) =>
            !bill.deleted &&
            bill.paymentCount != null &&
            bill.paidInstallments(ledger) >= bill.paymentCount!,
      ))
        PonPonMilestone.finishedBill,
      if (ledger.activeLoans.any((loan) => loan.completed(ledger)))
        PonPonMilestone.finalLoanRepayment,
      if (_hasSevenDayStreak(ledger)) PonPonMilestone.sevenDayStreak,
      if (_hasUnderBudgetPastMonth(ledger, reference))
        PonPonMilestone.underBudgetMonth,
      if (ledger.activeGoals.any((goal) => goal.completed))
        PonPonMilestone.goalCompleted,
      if (ledger.active.where((entry) => entry.adjustment == null).length >= 50)
        PonPonMilestone.fiftyEntries,
    };
  }

  static bool has(Ledger ledger, PonPonMilestone milestone, {DateTime? now}) =>
      earned(ledger, now: now).contains(milestone);
}

enum MilestoneRewardKind { saved, billCompleted, loanCompleted, goalCompleted }

class MilestoneRewardEvent {
  const MilestoneRewardEvent({
    required this.id,
    required this.kind,
    this.milestone,
  });

  final int id;
  final MilestoneRewardKind kind;
  final PonPonMilestone? milestone;

  String get title => switch (kind) {
    MilestoneRewardKind.saved => 'Entry saved',
    MilestoneRewardKind.billCompleted => 'Bill plan complete',
    MilestoneRewardKind.loanCompleted => 'Loan settled',
    MilestoneRewardKind.goalCompleted => 'Goal reached',
  };
}
