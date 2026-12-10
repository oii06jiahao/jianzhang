import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'ledger.dart';
import 'page_ui.dart';

class StatisticsContent extends StatelessWidget {
  const StatisticsContent({
    super.key,
    required this.ledger,
    required this.month,
  });
  final Ledger ledger;
  final String month;

  @override
  Widget build(BuildContext context) {
    final anchor = month.isEmpty ? DateTime.now() : DateTime.parse('$month-01');
    final months = [
      for (var delta = -5; delta <= 0; delta++)
        dateKey(DateTime(anchor.year, anchor.month + delta)).substring(0, 7),
    ];
    final recent = <String, (int, int)>{for (final key in months) key: (0, 0)};
    final monthCategories = <String, int>{};
    final categories = <String, int>{};
    final accounts = <String, int>{};
    for (final row in ledger.rows('entries')) {
      final key = (row['date'] as String).substring(0, 7);
      final cents = row['cents'] as int;
      final type = row['type'];
      if (recent[key] case (final income, final expense)) {
        recent[key] = (
          income + (type == 'income' ? cents : 0),
          expense + (type == 'expense' ? cents : 0),
        );
      }
      if (type != 'expense') continue;
      final category = row['category'] as String;
      final account = row['account'] as String;
      if (key == months.last)
        monthCategories.update(
          category,
          (v) => v + cents,
          ifAbsent: () => cents,
        );
      if (month.isEmpty || key == month) {
        categories.update(category, (v) => v + cents, ifAbsent: () => cents);
        accounts.update(account, (v) => v + cents, ifAbsent: () => cents);
      }
    }
    final (income, expense) = recent[months.last]!;
    final categoryNames = ledger.names('categories');
    final accountNames = ledger.names('accounts');
    final limits =
        (ledger.book['cbudget'] as Record? ?? const <String, dynamic>{});
    final totalLimit = ledger.book['budget'] as int? ?? 0;
    final color = prism.Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        roundedGroup(context, [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  month.isEmpty ? '本月结余' : '当月结余',
                  style: TextStyle(color: color.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Text(
                  moneyText(income - expense),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 28,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: Text('收入  ${moneyText(income)}')),
                    Expanded(
                      child: Text(
                        '支出  ${moneyText(expense)}',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 16),
        if (totalLimit > 0 || limits.isNotEmpty)
          section(context, '月预算', [
            if (totalLimit > 0) _budget(context, '总预算', expense, totalLimit),
            for (final entry in limits.entries)
              _budget(
                context,
                categoryNames[entry.key] ?? entry.key,
                monthCategories[entry.key] ?? 0,
                entry.value as int,
              ),
          ]),
        _breakdown(
          context,
          month.isEmpty ? '全期支出占比' : '支出占比',
          categories,
          categoryNames,
        ),
        _breakdown(context, '支付方式占比', accounts, accountNames),
        section(context, '近六个月', [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: _Trend(recent),
          ),
        ]),
      ],
    );
  }
}

Widget _budget(BuildContext context, String title, int used, int limit) {
  final theme = prism.Theme.of(context).colorScheme;
  final ratio = used / limit;
  return Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ColoredBox(
            color: theme.outlineVariant,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: ratio.clamp(0, 1).toDouble(),
                child: SizedBox(
                  height: 6,
                  child: ColoredBox(
                    color: ratio >= 1 ? theme.error : theme.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${moneyText(used)} / ${moneyText(limit)} · ${(ratio * 100).round()}%',
          style: TextStyle(color: theme.onSurfaceVariant),
        ),
      ],
    ),
  );
}

const _palette = [
  Color(0xff3469ad),
  Color(0xff658fca),
  Color(0xff96b8e5),
  Color(0xff274a7d),
  Color(0xff5675a2),
  Color(0xffb1c3ec),
  Color(0xff748bc3),
];

Widget _breakdown(
  BuildContext context,
  String title,
  Map<String, int> values,
  Map<String, String> names,
) {
  if (values.isEmpty)
    return section(context, title, [rowAction(title: '暂无支出')]);
  final rows = values.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final total = values.values.fold(0, (sum, value) => sum + value);
  return section(context, title, [
    Center(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: SizedBox.square(
          dimension: 144,
          child: CustomPaint(
            painter: _Ring(rows.map((row) => row.value / total).toList()),
            child: Center(
              child: Text(
                moneyText(total),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ),
    ),
    for (var i = 0; i < rows.length; i++)
      rowAction(
        title: names[rows[i].key] ?? rows[i].key,
        subtitle: '${(100 * rows[i].value / total).toStringAsFixed(1)}%',
        leading: DecoratedBox(
          decoration: BoxDecoration(
            color: _palette[i % _palette.length],
            shape: BoxShape.circle,
          ),
          child: const SizedBox.square(dimension: 12),
        ),
        trailing: Text(moneyText(rows[i].value)),
      ),
  ]);
}

class _Ring extends CustomPainter {
  _Ring(this.shares);
  final List<double> shares;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(11, 11, size.width - 22, size.height - 22);
    var start = -math.pi / 2;
    for (var i = 0; i < shares.length; i++) {
      final angle = shares[i] * 2 * math.pi;
      canvas.drawArc(
        rect,
        start,
        angle,
        false,
        Paint()
          ..color = _palette[i % _palette.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14,
      );
      start += angle;
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.shares != shares;
}

class _Trend extends StatelessWidget {
  const _Trend(this.months);
  final Map<String, (int, int)> months;
  @override
  Widget build(BuildContext context) {
    final color = prism.Theme.of(context).colorScheme;
    final top = months.values.fold(
      1,
      (max, item) => math.max(max, math.max(item.$1, item.$2)),
    );
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final entry in months.entries)
              Expanded(
                child: Semantics(
                  label:
                      '${entry.key} 收入 ${moneyText(entry.value.$1)} 支出 ${moneyText(entry.value.$2)}',
                  child: Column(
                    children: [
                      SizedBox(
                        height: 82,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          spacing: 3,
                          children: [
                            SizedBox(
                              width: 7,
                              height: 82 * entry.value.$1 / top,
                              child: ColoredBox(color: color.primary),
                            ),
                            SizedBox(
                              width: 7,
                              height: 82 * entry.value.$2 / top,
                              child: ColoredBox(
                                color: color.primary.withValues(alpha: .38),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('${int.parse(entry.key.substring(5))}月'),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          children: [
            Text('收入', style: TextStyle(color: color.primary)),
            Text('支出', style: TextStyle(color: color.onSurfaceVariant)),
          ],
        ),
      ],
    );
  }
}
