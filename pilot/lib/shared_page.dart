import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'ledger.dart';
import 'ledger_icons.dart';
import 'page_ui.dart';

const _splitModes = [
  ('equal', '平均分摊'),
  ('exact', '按金额'),
  ('shares', '按份额'),
  ('percent', '按比例'),
];

class SharedContent extends StatelessWidget {
  const SharedContent({super.key, required this.session, required this.ledger});
  final LedgerSession session;
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final groups = ledger.rows('groups').toList().reversed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        roundedGroup(context, [
          rowAction(
            title: '新建账单组',
            leading: const GlyphIcon(LedgerIcons.plus, size: 21),
            onTap: () => editGroup(context, session),
          ),
        ]),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          roundedGroup(context, [rowAction(title: '暂无账单组')])
        else
          roundedGroup(context, [
            for (final group in groups)
              swipeRemove(
                context,
                key: ValueKey(('groups', group['id'])),
                remove: () => removeWithUndo(
                  context,
                  session,
                  'removeGroup',
                  group['id'],
                  '账单组已删除',
                ),
                child: rowAction(
                  title: group['name'] as String,
                  subtitle:
                      '${records(group['members']).length} 人 · ${records(group['bills']).length} 笔费用',
                  leading: const GlyphIcon(LedgerIcons.aa, size: 21),
                  onTap: () => prism.BaseNavigator.push<void>(
                    context,
                    _GroupPage(session: session, id: group['id'] as int),
                  ),
                ),
              ),
          ]),
      ],
    );
  }
}

void editGroup(BuildContext context, LedgerSession session, [Record? group]) {
  final name = TextEditingController(text: group?['name'] as String?);
  final members = <({String? id, String name})>[
    for (final member in records(group?['members']))
      (id: member['id'] as String, name: member['name'] as String),
  ];
  showEditor(
    context,
    title: group == null ? '新建账单组' : '编辑账单组',
    fields: (page, refresh) {
      Future<void> editMember([int? index]) async {
        if (index == null && members.length >= 30) {
          notice(page, '一个账单组最多 30 位成员', error: true);
          return;
        }
        final current = index == null ? null : members[index];
        FocusScope.of(page).unfocus();
        final updated = await _memberName(page, current?.name, [
          for (final (i, member) in members.indexed)
            if (i != index) member.name,
        ]);
        if (updated == null || !page.mounted) return;
        if (index == null) {
          members.add((id: null, name: updated));
        } else {
          members[index] = (id: current!.id, name: updated);
        }
        refresh();
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section(page, '账单组名称', [
            Padding(
              padding: const EdgeInsets.all(10),
              child: compactFormField(
                '组名',
                name,
                key: const ValueKey('aa-group-name'),
                onChanged: (_) => refresh(),
              ),
            ),
          ]),
          section(page, '成员 · ${members.length} 人', [
            rowAction(
              title: '添加成员',
              leading: const GlyphIcon(plusGlyph, size: 20),
              onTap: editMember,
            ),
            for (final (index, member) in members.indexed)
              rowAction(
                title: member.name,
                onTap: () => editMember(index),
                trailing: member.id == null
                    ? prism.IconButton(
                        tooltip: '移除${member.name}',
                        icon: const GlyphIcon(LedgerIcons.trash, size: 18),
                        onPressed: () {
                          members.removeAt(index);
                          refresh();
                        },
                      )
                    : null,
              ),
          ]),
        ],
      );
    },
    save: () async {
      if (members.length < 2) throw StateError('请至少添加 2 位成员');
      return session.mutate('group', {
        'id': group?['id'],
        'name': name.text,
        'names': {
          for (final member in members)
            if (member.id case final id?) id: member.name,
        },
        'additions': [
          for (final member in members)
            if (member.id == null) member.name,
        ],
      });
    },
    dispose: name.dispose,
  );
}

Future<String?> _memberName(
  BuildContext context,
  String? current,
  List<String> otherNames,
) {
  final name = TextEditingController(text: current);
  final used = {for (final value in otherNames) value.trim().toLowerCase()};
  final route = editorRoute<String>(context, (page) {
    void submit() {
      if (ModalRoute.of(page)?.isCurrent != true) return;
      final value = name.text.trim();
      if (value.isEmpty) {
        notice(page, '请输入成员姓名', error: true);
        return;
      }
      if (value.length > 40) {
        notice(page, '成员姓名最多 40 个字符', error: true);
        return;
      }
      if (value.length > 40) {
        notice(page, '成员姓名最多 40 个字符', error: true);
        return;
      }
      if (used.contains(value.toLowerCase())) {
        notice(page, '成员姓名不能重复', error: true);
        return;
      }
      FocusScope.of(page).unfocus();
      Navigator.of(page).pop(value);
    }

    return EditorPage(
      title: current == null ? '添加成员' : '编辑成员',
      label: current == null ? '添加' : '保存',
      submit: submit,
      children: [
        section(page, '成员姓名', [
          Padding(
            padding: const EdgeInsets.all(10),
            child: prism.TextField(
              key: const ValueKey('aa-member-name'),
              controller: name,
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: const prism.InputDecoration(hintText: '姓名'),
              inputFormatters: [LengthLimitingTextInputFormatter(40)],
              onSubmitted: (_) => submit(),
            ),
          ),
        ]),
      ],
    );
  });
  final opened = Navigator.of(context).push(route);
  route.completed.whenComplete(name.dispose);
  return opened;
}

class _GroupPage extends StatelessWidget {
  const _GroupPage({required this.session, required this.id});
  final LedgerSession session;
  final int id;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Ledger?>(
    valueListenable: session,
    builder: (context, ledger, _) {
      final group = recordAt(ledger?.rows('groups') ?? const [], id);
      if (group == null)
        return const DetailPage(title: 'AA 账单', children: [Text('账单组已删除')]);
      return _GroupDetail(session: session, group: group);
    },
  );
}

class _GroupDetail extends StatefulWidget {
  const _GroupDetail({required this.session, required this.group});
  final LedgerSession session;
  final Record group;
  @override
  State<_GroupDetail> createState() => _GroupDetailState();
}

class _GroupDetailState extends State<_GroupDetail> {
  Record get group => widget.group;
  LedgerSession get session => widget.session;
  late Future<Record> summary = session.storage.request(
    'groupSummary',
    group['id'],
  );

  @override
  void didUpdateWidget(_GroupDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group != group)
      summary = session.storage.request('groupSummary', group['id']);
  }

  Future<void> _settle(Record payment, String text) async {
    if (await confirm(context, '确认结清', text, '结清') != true || !mounted) return;
    try {
      await session.mutate('settle', {
        'group': group['id'],
        'payment': payment,
      });
      if (mounted) notice(context, '已结清');
    } catch (error) {
      if (mounted) notice(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = {
      for (final row in records(group['members']))
        row['id'] as String: row['name'] as String,
    };
    final bills = records(group['bills']).toList()
      ..sort((a, b) {
        final byDate = (b['date'] as String).compareTo(a['date'] as String);
        return byDate != 0
            ? byDate
            : (b['id'] as int).compareTo(a['id'] as int);
      });
    final settled = records(group['settled']).toList().reversed;
    final total = bills.fold<int>(
      0,
      (sum, item) => sum + (item['total'] as int),
    );
    String transfer(Record row) =>
        '${members[row['from']]} → ${members[row['to']]}';
    Future<void> remove(String kind, Record row) => removeWithUndo(
      context,
      session,
      'removeGroupItem',
      {'group': group['id'], 'item': row['id'], 'kind': kind},
      kind == 'bills' ? '费用已删除' : '结清记录已删除',
    );
    return DetailPage(
      title: group['name'] as String,
      action: prism.IconButtonData(
        glyph: plusGlyph,
        tooltip: '添加费用',
        onPressed: () => _editBill(context, session, group),
      ),
      children: [
        roundedGroup(context, [
          rowAction(title: '总费用', trailing: Text(moneyText(total))),
          rowAction(
            title: '成员',
            subtitle: members.values.join('、'),
            onTap: () => editGroup(context, session, group),
          ),
        ]),
        const SizedBox(height: 16),
        FutureBuilder<Record>(
          future: summary,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Text(errorText(snapshot.error!));
            if (!snapshot.hasData)
              return const Center(child: prism.ActivityIndicator());
            final data = snapshot.data!['data'] as Record? ?? const {};
            final payments = records(data['pending']);
            final balances = records(data['balances']);
            return Column(
              children: [
                section(context, '待结清', [
                  if (payments.isEmpty) rowAction(title: '已全部结清'),
                  for (final row in payments)
                    rowAction(
                      title: transfer(row),
                      trailing: Text(moneyText(row['cents'] as int)),
                      onTap: () => _settle(
                        row,
                        '${transfer(row)} · ${moneyText(row['cents'] as int)}',
                      ),
                    ),
                ]),
                if (balances.isNotEmpty)
                  section(context, '成员余额', [
                    for (final row in balances)
                      rowAction(
                        title: row['name'] as String,
                        subtitle:
                            '垫付 ${moneyText(row['paid'] as int)} · 分摊 ${moneyText(row['share'] as int)}',
                        trailing: Text(moneyText(row['balance'] as int)),
                      ),
                  ]),
              ],
            );
          },
        ),
        section(context, '费用', [
          if (bills.isEmpty) rowAction(title: '暂无费用'),
          for (final row in bills)
            swipeRemove(
              context,
              key: ValueKey(('bill', row['id'])),
              remove: () => remove('bills', row),
              child: rowAction(
                title: row['title'] as String,
                subtitle:
                    '${row['date']} · ${records(row['payments']).map((item) => members[item['member']]).join('、')}',
                trailing: Text(moneyText(row['total'] as int)),
                onTap: () => _editBill(context, session, group, row),
              ),
            ),
        ]),
        if (settled.isNotEmpty)
          section(context, '结清记录', [
            for (final row in settled)
              swipeRemove(
                context,
                key: ValueKey(('settled', row['id'])),
                remove: () => remove('settled', row),
                child: rowAction(
                  title: transfer(row),
                  subtitle: row['date'] as String,
                  trailing: Text(moneyText(row['cents'] as int)),
                ),
              ),
          ]),
      ],
    );
  }
}

void _editBill(
  BuildContext context,
  LedgerSession session,
  Record group, [
  Record? bill,
]) {
  final members = [
    for (final person in records(group['members']))
      (person['id'] as String, person['name'] as String),
  ];
  final title = TextEditingController(text: bill?['title'] as String?);
  final amount = TextEditingController(
    text: bill == null ? '' : amountText(bill['total'] as int),
  );
  var day = bill?['date'] as String? ?? today;
  final payments = {
    for (final row in records(bill?['payments']))
      row['member']: row['cents'] as int,
  };
  final splits = {
    for (final row in records(bill?['splits']))
      row['member']: row['cents'] as int,
  };
  final inputs = bill?['inputs'] as Record? ?? const {};
  final included = <String>{
    for (final (id, _) in members)
      if (bill == null || splits.containsKey(id)) id,
  };
  String payer = payments.isEmpty
      ? members.first.$1
      : payments.keys.first as String;
  var multi = payments.length > 1;
  var mode = bill?['mode'] as String? ?? 'equal';
  final pay = <String, TextEditingController>{
    for (final (id, _) in members)
      id: TextEditingController(
        text: payments[id] == null ? '' : amountText(payments[id]!),
      ),
  };
  final split = <String, TextEditingController>{
    for (final (id, _) in members)
      id: TextEditingController(
        text:
            inputs[id] as String? ??
            (mode == 'exact' && splits.containsKey(id)
                ? amountText(splits[id]!)
                : ''),
      ),
  };
  showEditor(
    context,
    title: bill == null ? '添加费用' : '编辑费用',
    fields: (sheet, update) {
      final color = prism.Theme.of(sheet).colorScheme;
      Widget label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Text(
          text,
          style: TextStyle(
            color: color.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      Widget cell(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: child,
      );
      Widget group(List<Widget> rows) => ClipRSuperellipse(
        borderRadius: BorderRadius.circular(18),
        child: ColoredBox(
          color: cardFill(sheet),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < rows.length; i++)
                RowLine(show: i > 0, child: rows[i]),
            ],
          ),
        ),
      );
      Widget input(
        String hint,
        TextEditingController controller, {
        bool numeric = false,
        int limit = 40,
        int lines = 1,
      }) => prism.TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : null,
        decoration: prism.InputDecoration(
          hintText: hint,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
        ),
        inputFormatters: [LengthLimitingTextInputFormatter(limit)],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          group([
            cell(
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: compactFormField(
                      '名称',
                      title,
                      key: const ValueKey('fee-name'),
                    ),
                  ),
                  Expanded(
                    child: compactFormField(
                      '金额',
                      amount,
                      key: const ValueKey('fee-amount'),
                      amount: true,
                    ),
                  ),
                ],
              ),
            ),
            cell(
              rowAction(
                title: '日期',
                leading: const GlyphIcon(calendarGlyph, size: 18),
                trailing: Text(day),
                onTap: () async {
                  final picked = await chooseDay(sheet, day);
                  if (picked != null && sheet.mounted) {
                    day = picked;
                    update();
                  }
                },
              ),
            ),
          ]),
          label('付款'),
          group([
            cell(
              choice(
                '付款方式',
                multi ? 'multiple' : 'one',
                const [('one', '一人垫付'), ('multiple', '多人垫付')],
                (value) {
                  multi = value == 'multiple';
                  update();
                },
              ),
            ),
            if (!multi)
              cell(
                choice('付款人', payer, members, (value) {
                  payer = value;
                  update();
                }),
              ),
            if (multi)
              for (final (id, name) in members)
                cell(input('$name · 垫付金额', pay[id]!, numeric: true, limit: 12)),
          ]),
          label('分摊'),
          group([
            cell(
              choice('分摊方式', mode, _splitModes, (value) {
                mode = value;
                update();
              }),
            ),
            for (final (id, name) in members) ...[
              cell(
                rowAction(
                  title: name,
                  trailing: prism.Checkbox(
                    value: included.contains(id),
                    onChanged: (selected) {
                      if (selected == true) {
                        included.add(id);
                      } else {
                        included.remove(id);
                      }
                      update();
                    },
                  ),
                ),
              ),
              if (mode != 'equal' && included.contains(id))
                cell(
                  input(
                    '$name · ${_splitModes.firstWhere((item) => item.$1 == mode).$2}',
                    split[id]!,
                    numeric: true,
                    limit: 12,
                  ),
                ),
            ],
          ]),
        ],
      );
    },
    save: () => session.mutate('bill', {
      'group': group['id'],
      'id': bill?['id'],
      'title': title.text,
      'date': day,
      'amount': amount.text,
      'payer': multi ? null : payer,
      'paymentInputs': pay.map((id, value) => MapEntry(id, value.text)),
      'mode': mode,
      'included': included.toList(),
      'splitInputs': split.map((id, value) => MapEntry(id, value.text)),
    }),
    dispose: () {
      for (final controller in [
        title,
        amount,
        ...pay.values,
        ...split.values,
      ]) {
        controller.dispose();
      }
    },
  );
}
