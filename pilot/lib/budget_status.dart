import 'ledger.dart';

enum BudgetStanding {
  needsBudget('未设总预算'),
  needsExpenses('本月暂无支出'),
  aheadOfPace('本月支出偏快'),
  overBudget('本月预算已超额'),
  steady('预算稳健', 1),
  balanced('消费有度', 2),
  saver('省钱达人', 3);

  const BudgetStanding(this.label, [this.level]);

  final String label;
  final int? level;

  String get title => level == null ? label : 'Lv.$level · $label';
}

class BudgetStatus {
  const BudgetStatus._({
    required this.standing,
    required this.limit,
    required this.spent,
    required this.expenseDays,
    required this.monthProgress,
  });

  factory BudgetStatus.forMonth(Ledger ledger, DateTime now) {
    final day = dateKey(now);
    final month = day.substring(0, 7);
    final monthDays = DateTime(now.year, now.month + 1, 0).day;
    final limit = ledger.book['budget'] as int? ?? 0;
    final days = <String>{};
    var spent = 0;
    for (final entry in ledger.rows('entries')) {
      final posted = entry['date'] as String;
      if (entry['type'] != 'expense' ||
          !posted.startsWith(month) ||
          posted.compareTo(day) > 0) {
        continue;
      }
      spent += entry['cents'] as int;
      days.add(posted);
    }

    final pacedLimit = limit * now.day / monthDays;
    final enoughHistory = now.day >= 7 && days.length >= 3;
    final standing = switch (spent) {
      _ when limit <= 0 => BudgetStanding.needsBudget,
      0 => BudgetStanding.needsExpenses,
      _ when spent > limit => BudgetStanding.overBudget,
      _ when spent > pacedLimit => BudgetStanding.aheadOfPace,
      _ when enoughHistory && spent <= pacedLimit * .75 => BudgetStanding.saver,
      _ when enoughHistory && spent <= pacedLimit * .90 =>
        BudgetStanding.balanced,
      _ => BudgetStanding.steady,
    };
    return BudgetStatus._(
      standing: standing,
      limit: limit,
      spent: spent,
      expenseDays: days.length,
      monthProgress: (now.day * 100 / monthDays).round(),
    );
  }

  final BudgetStanding standing;
  final int limit;
  final int spent;
  final int expenseDays;
  final int monthProgress;
}
