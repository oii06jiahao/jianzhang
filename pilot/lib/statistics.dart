import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'ledger.dart';
import 'ledger_colors.dart';
import 'page_ui.dart';

class StatisticsContent extends StatelessWidget {
  const StatisticsContent({
    super.key,
    required this.ledger,
    required this.month,
    required this.rollSummary,
  });
  final Ledger ledger;
  final String month;
  final bool rollSummary;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final anchor = month.isEmpty ? now : DateTime.parse('$month-01');
    final anchorMonth = dateKey(anchor).substring(0, 7);
    final end = anchorMonth == thisMonth
        ? now
        : DateTime(anchor.year, anchor.month + 1, 0);
    final monthly = <String, (int, int)>{
      for (var delta = -11; delta <= 0; delta++)
        if (DateTime(anchor.year, anchor.month + delta).year >= 1)
          dateKey(DateTime(anchor.year, anchor.month + delta))
              .substring(0, 7): (
            0,
            0,
          ),
    };
    final daily = <String, (int, int)>{};
    var lastDay = end.day;
    final monthCategories = <String, int>{};
    final expenseCategories = <String, int>{};
    final expenseAccounts = <String, int>{};
    final incomeCategories = <String, int>{};
    final incomeAccounts = <String, int>{};
    for (final row in ledger.rows('entries')) {
      final date = row['date'] as String;
      final key = date.substring(0, 7);
      final cents = row['cents'] as int;
      final type = row['type'];
      if (type != 'expense' && type != 'income') continue;
      if (key.compareTo(anchorMonth) <= 0) {
        final (income, expense) = monthly[key] ?? (0, 0);
        monthly[key] = (
          income + (type == 'income' ? cents : 0),
          expense + (type == 'expense' ? cents : 0),
        );
      }
      if (key == anchorMonth) {
        lastDay = math.max(lastDay, int.parse(date.substring(8)));
        final (income, expense) = daily[date] ?? (0, 0);
        daily[date] = (
          income + (type == 'income' ? cents : 0),
          expense + (type == 'expense' ? cents : 0),
        );
      }
      final category = row['category'] as String;
      final account = row['account'] as String;
      if (type == 'expense' && key == anchorMonth)
        monthCategories.update(
          category,
          (v) => v + cents,
          ifAbsent: () => cents,
        );
      if (month.isEmpty || key == month) {
        final categories = type == 'expense'
            ? expenseCategories
            : incomeCategories;
        final accounts = type == 'expense' ? expenseAccounts : incomeAccounts;
        categories.update(category, (v) => v + cents, ifAbsent: () => cents);
        accounts.update(account, (v) => v + cents, ifAbsent: () => cents);
      }
    }
    for (var day = 1; day <= lastDay; day++) {
      daily.putIfAbsent(
        dateKey(DateTime(end.year, end.month, day)),
        () => (0, 0),
      );
    }
    final (income, expense) = monthly[anchorMonth]!;
    final categoryNames = ledger.names('categories');
    final accountNames = ledger.names('accounts');
    final limits =
        (ledger.book['cbudget'] as Record? ?? const <String, dynamic>{});
    final totalLimit = ledger.book['budget'] as int? ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SummaryCard(
          month: month,
          income: income,
          expense: expense,
          roll: rollSummary,
        ),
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
        _Breakdown(
          type: 'expense',
          categories: expenseCategories,
          categoryNames: categoryNames,
          accounts: expenseAccounts,
          accountNames: accountNames,
        ),
        _Breakdown(
          type: 'income',
          categories: incomeCategories,
          categoryNames: categoryNames,
          accounts: incomeAccounts,
          accountNames: accountNames,
        ),
        _TrendSection(daily: daily, monthly: monthly, anchorMonth: anchorMonth),
      ],
    );
  }
}

class _SummaryCard extends StatefulWidget {
  const _SummaryCard({
    required this.month,
    required this.income,
    required this.expense,
    required this.roll,
  });
  final String month;
  final int income;
  final int expense;
  final bool roll;

  @override
  State<_SummaryCard> createState() => _SummaryCardState();
}

class _SummaryCardState extends State<_SummaryCard>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    value: 1,
  );
  var _entered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!_entered && widget.roll && !reduced) _motion.forward(from: 0);
    if (reduced) _motion.value = 1;
    _entered = true;
  }

  @override
  void didUpdateWidget(_SummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month ||
        oldWidget.income != widget.income ||
        oldWidget.expense != widget.expense) {
      _motion.value = 1;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = prism.Theme.of(context).colorScheme;
    final balance = widget.income - widget.expense;
    return roundedGroup(context, [
      Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.month.isEmpty ? '本月结余' : '当月结余',
              style: TextStyle(color: color.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            AnimatedBuilder(
              animation: _motion,
              builder: (context, _) {
                final progress = Curves.easeOutCubic.transform(_motion.value);
                Widget subtotal(String type, int cents, Alignment alignment) =>
                    Align(
                      alignment: alignment,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            Text(typeNames[type]!),
                            _RollingMoney(
                              cents,
                              progress,
                              TextStyle(
                                color: cents > 0
                                    ? amountColor(context, type)
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _RollingMoney(
                        balance,
                        progress,
                        TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          color: amountColor(context, balanceType(balance)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: subtotal(
                            'income',
                            widget.income,
                            Alignment.centerLeft,
                          ),
                        ),
                        Expanded(
                          child: subtotal(
                            'expense',
                            widget.expense,
                            Alignment.centerRight,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ]);
  }
}

class _RollingMoney extends StatelessWidget {
  const _RollingMoney(this.cents, this.progress, this.style);
  final int cents;
  final double progress;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = moneyText(cents);
    final figures = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (progress >= 1 || cents == 0) return Text(text, style: figures);
    return Semantics(
      key: const ValueKey('rolling-statistics-amount'),
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final character in text.split(''))
            if (int.tryParse(character) case final digit?)
              _wheel(digit, figures)
            else
              Text(character, style: figures),
        ],
      ),
    );
  }

  Widget _wheel(int digit, TextStyle style) {
    final offset = (10 + digit) * progress;
    final step = offset.floor();
    final part = offset - step;
    return ClipRect(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: 0, child: Text('0', style: style)),
          FractionalTranslation(
            translation: Offset(0, -part),
            child: Text('${step % 10}', style: style),
          ),
          FractionalTranslation(
            translation: Offset(0, 1 - part),
            child: Text('${(step + 1) % 10}', style: style),
          ),
        ],
      ),
    );
  }
}

Widget _budget(BuildContext context, String title, int used, int limit) {
  final theme = prism.Theme.of(context).colorScheme;
  final ratio = used / limit;
  final warning = ratio >= 1 ? amountColor(context, 'expense') : null;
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
                  child: ColoredBox(color: warning ?? theme.primary),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: moneyText(used),
                style: TextStyle(color: warning),
              ),
              TextSpan(text: ' / ${moneyText(limit)} · '),
              TextSpan(
                text: '${(ratio * 100).round()}%',
                style: TextStyle(color: warning),
              ),
            ],
          ),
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

enum _BreakdownBy { category, account }

class _Breakdown extends StatefulWidget {
  const _Breakdown({
    required this.type,
    required this.categories,
    required this.categoryNames,
    required this.accounts,
    required this.accountNames,
  });
  final String type;
  final Map<String, int> categories;
  final Map<String, String> categoryNames;
  final Map<String, int> accounts;
  final Map<String, String> accountNames;

  @override
  State<_Breakdown> createState() => _BreakdownState();
}

class _BreakdownState extends State<_Breakdown> {
  var _by = _BreakdownBy.category;

  @override
  Widget build(BuildContext context) {
    final text = typeNames[widget.type]!;
    final byCategory = _by == _BreakdownBy.category;
    return section(context, '${text}占比', [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: prism.SegmentedControl(
          segments: [
            (_BreakdownBy.category, '${text}分类'),
            (_BreakdownBy.account, widget.type == 'expense' ? '支付方式' : '收款账户'),
          ],
          value: _by,
          onChanged: (value) => setState(() => _by = value),
        ),
      ),
      _chartSwitch(
        context,
        Column(
          key: ValueKey(_by),
          children: [
            ..._breakdownRows(
              '暂无$text',
              byCategory ? widget.categories : widget.accounts,
              byCategory ? widget.categoryNames : widget.accountNames,
              widget.type,
            ),
          ],
        ),
        resize: true,
      ),
    ]);
  }
}

List<Widget> _breakdownRows(
  String empty,
  Map<String, int> values,
  Map<String, String> names,
  String type,
) {
  if (values.isEmpty) return [rowAction(title: empty)];
  final rows = values.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final total = values.values.fold(0, (sum, value) => sum + value);
  return [
    Center(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: SizedBox.square(
          dimension: 144,
          child: _BreakdownRing(
            type: type,
            total: total,
            shares: [for (final row in rows) row.value / total],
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
  ];
}

Widget _chartSwitch(BuildContext context, Widget chart, {bool resize = false}) {
  final duration = MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);
  final switched = AnimatedSwitcher(
    duration: duration,
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: resize
        ? (current, previous) => Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              if (previous.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        maxHeight: double.infinity,
                        minHeight: 0,
                        child: previous.last,
                      ),
                    ),
                  ),
                ),
              if (current != null) current,
            ],
          )
        : AnimatedSwitcher.defaultLayoutBuilder,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: animation.drive(
          Tween(begin: const Offset(0, .04), end: Offset.zero),
        ),
        child: child,
      ),
    ),
    child: chart,
  );
  return resize
      ? AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: switched,
        )
      : switched;
}

class _BreakdownRing extends StatelessWidget {
  const _BreakdownRing({
    required this.type,
    required this.total,
    required this.shares,
  });
  final String type;
  final int total;
  final List<double> shares;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final track = prism.Theme.of(context).colorScheme.outlineVariant
        .withValues(alpha: .6);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 480),
      curve: Curves.easeOutCubic,
      child: Center(
        child: Text(
          moneyText(total),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      builder: (context, reveal, child) => CustomPaint(
        key: ValueKey('$type-breakdown-ring'),
        painter: _Ring(shares, reveal, track),
        child: child,
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.shares, this.reveal, this.track);
  final List<double> shares;
  final double reveal;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(11, 11, size.width - 22, size.height - 22);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;
    canvas.drawOval(rect, paint..color = track);
    var remaining = 2 * math.pi * reveal;
    var start = -math.pi / 2;
    for (var i = 0; i < shares.length && remaining > 0; i++) {
      final angle = shares[i] * 2 * math.pi;
      final visible = math.min(angle, remaining);
      canvas.drawArc(
        rect,
        start,
        visible,
        false,
        paint..color = _palette[i % _palette.length],
      );
      start += angle;
      remaining -= visible;
    }
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.shares != shares || old.reveal != reveal || old.track != track;
}

enum _TrendPeriod { day, month }

class _TrendSection extends StatefulWidget {
  const _TrendSection({
    required this.daily,
    required this.monthly,
    required this.anchorMonth,
  });
  final Map<String, (int, int)> daily;
  final Map<String, (int, int)> monthly;
  final String anchorMonth;

  @override
  State<_TrendSection> createState() => _TrendSectionState();
}

class _TrendSectionState extends State<_TrendSection> {
  var _period = _TrendPeriod.month;
  var _animate = false;

  @override
  Widget build(BuildContext context) {
    final daily = _period == _TrendPeriod.day;
    return section(context, '收支趋势', [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: prism.SegmentedControl<_TrendPeriod>(
          segments: const [(_TrendPeriod.day, '日'), (_TrendPeriod.month, '月')],
          value: _period,
          onChanged: (period) {
            if (_period == period) return;
            setState(() {
              _period = period;
              _animate = true;
            });
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: _chartSwitch(
          context,
          _Trend(
            daily ? widget.daily : widget.monthly,
            key: ValueKey(_period),
            period: _period,
            anchorMonth: widget.anchorMonth,
            animate: _animate,
          ),
        ),
      ),
    ]);
  }
}

class _Trend extends StatelessWidget {
  const _Trend(
    this.points, {
    super.key,
    required this.period,
    required this.anchorMonth,
    required this.animate,
  });
  final Map<String, (int, int)> points;
  final _TrendPeriod period;
  final String anchorMonth;
  final bool animate;

  String _label(String key) {
    if (period == _TrendPeriod.day) {
      return '${int.parse(key.substring(5, 7))}/${int.parse(key.substring(8))}';
    }
    return key.substring(0, 4) == anchorMonth.substring(0, 4)
        ? '${int.parse(key.substring(5))}月'
        : '${key.substring(0, 4)}/${key.substring(5)}';
  }

  @override
  Widget build(BuildContext context) {
    final incomeColor = amountColor(context, 'income')!;
    final expenseColor = amountColor(context, 'expense')!;
    final items = points.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    final top = points.values.fold(
      1,
      (max, item) => math.max(max, math.max(item.$1, item.$2)),
    );
    final draw = animate && !MediaQuery.disableAnimationsOf(context);
    return Column(
      children: [
        SizedBox(
          height: 116,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: draw ? 0 : 1, end: 1),
            duration: draw ? const Duration(milliseconds: 420) : Duration.zero,
            curve: Curves.easeOutCubic,
            builder: (context, progress, _) => ListView.builder(
              key: PageStorageKey(('statistics-trend', period, anchorMonth)),
              primary: false,
              scrollDirection: Axis.horizontal,
              reverse: true,
              padding: EdgeInsets.zero,
              itemExtent: 56,
              itemCount: items.length,
              itemBuilder: (context, index) {
                final entry = items[index];
                final (income, expense) = entry.value;
                return Semantics(
                  label:
                      '${entry.key} 收入 ${moneyText(income)} 支出 ${moneyText(expense)}',
                  excludeSemantics: true,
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
                              key: ValueKey(('trend-income', entry.key)),
                              width: 7,
                              height: 82 * income / top * progress,
                              child: ColoredBox(
                                color: incomeColor.withValues(alpha: .7),
                              ),
                            ),
                            SizedBox(
                              key: ValueKey(('trend-expense', entry.key)),
                              width: 7,
                              height: 82 * expense / top * progress,
                              child: ColoredBox(
                                color: expenseColor.withValues(alpha: .7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: rowSubtitle(_label(entry.key), maxLines: 1),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          children: [
            Text('收入', style: TextStyle(color: incomeColor)),
            Text('支出', style: TextStyle(color: expenseColor)),
          ],
        ),
      ],
    );
  }
}
