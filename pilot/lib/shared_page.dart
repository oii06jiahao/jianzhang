import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'account_icons.dart';
import 'ledger.dart';
import 'ledger_colors.dart';
import 'ledger_icons.dart';
import 'page_ui.dart';

const _splitModes = [
  ('equal', '平均分摊'),
  ('exact', '按金额'),
  ('shares', '按份额'),
  ('percent', '按比例'),
];
typedef _Transfer = ({String from, String to});

class _MemberIcon extends StatelessWidget {
  const _MemberIcon({this.self = false});

  final bool self;

  @override
  Widget build(BuildContext context) {
    final icon = Stack(
      clipBehavior: Clip.none,
      children: [
        const GlyphIcon(LedgerIcons.person, size: 21),
        if (self)
          PositionedDirectional(
            top: 1,
            end: -1,
            child: SizedBox.square(
              dimension: 7,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: prism.Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: cardFill(context)),
                ),
              ),
            ),
          ),
      ],
    );
    return self ? Semantics(label: '本人', child: icon) : icon;
  }
}

class SharedContent extends StatelessWidget {
  const SharedContent({super.key, required this.session, required this.ledger});
  final LedgerSession session;
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final entries = ledger.rows('aaEntries').toList()
      ..sort((a, b) {
        final aDate = _aaDate(a);
        final bDate = _aaDate(b);
        final order = bDate.compareTo(aDate);
        return order == 0 ? (b['id'] as int).compareTo(a['id'] as int) : order;
      });
    final pending = <Record>[];
    final settled = <Record>[];
    for (final entry in entries) {
      (ledger.aaProgress(entry['id'] as int)?.isSettled == true
              ? settled
              : pending)
          .add(entry);
    }
    final categories = ledger.names('categories');
    Widget entryRow(Record entry) => _entryRow(
      context,
      entry,
      records(entry['bills']).firstOrNull,
      categories,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        roundedGroup(context, [
          rowAction(
            title: '添加 AA 账目',
            leading: const GlyphIcon(LedgerIcons.plus, size: 20),
            onTap: () => editAaEntry(context, session),
          ),
          rowAction(
            title: '成员管理',
            leading: const GlyphIcon(LedgerIcons.person, size: 20),
            onTap: () => _openMembers(context, session),
          ),
          if (ledger.rows('groups').isNotEmpty)
            rowAction(
              title: '历史 AA',
              leading: const GlyphIcon(LedgerIcons.archive, size: 20),
              onTap: () => prism.BaseNavigator.push<void>(
                context,
                _LegacyAa(session: session),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        section(context, '待结清', [
          if (pending.isEmpty) rowAction(title: '暂无待结清账目'),
          for (final entry in pending) entryRow(entry),
        ]),
        if (settled.isNotEmpty)
          section(context, '已结清', [
            for (final entry in settled) entryRow(entry),
          ]),
      ],
    );
  }

  String _aaDate(Record entry) =>
      (records(entry['bills']).firstOrNull?['date'] ?? entry['date']) as String;

  Widget _entryRow(
    BuildContext context,
    Record entry,
    Record? bill,
    Map<String, String> categories,
  ) {
    final id = entry['id'] as int;
    final progress = ledger.aaProgress(id);
    final participants = {
      for (final row in records(bill?['payments'])) row['member'],
      for (final row in records(bill?['splits'])) row['member'],
    };
    final participantCount = bill == null
        ? records(entry['members']).length
        : participants.length;
    final showsProgress = participantCount >= 3 && progress != null;
    return swipeRemove(
      context,
      key: ValueKey(('aa', id)),
      remove: () async {
        if (records(entry['settled']).isNotEmpty) {
          if (await chooseAction<bool>(
                    context,
                    title: '这笔账目已有结清记录',
                    detail: '先撤销相关结清，才能删除 AA 账目。',
                    actions: const [(false, '取消'), (true, '查看账目')],
                  ) ==
                  true &&
              context.mounted) {
            await openAaEntry(context, session, id);
          }
          return;
        }
        if (bill?['advanceMember'] != null &&
            await confirm(
                  context,
                  '删除 AA 账目',
                  '关联的垫付支出会一并移除。',
                  '删除',
                  destructive: true,
                ) !=
                true)
          return;
        if (context.mounted)
          await removeWithUndo(context, session, 'removeAa', id, 'AA 账目已删除');
      },
      startAction: showsProgress
          ? ('结清进度', () => openAaEntry(context, session, id))
          : progress?.isSettled == true
          ? null
          : ('结清', () => openAaEntry(context, session, id, settleNow: true)),
      startProgress: showsProgress ? progress.percent : null,
      child: rowAction(
        title: entry['name'] as String,
        subtitle: bill == null
            ? '${_aaDate(entry)} · 原组结清'
            : [
                _aaDate(entry),
                '$participantCount 人',
                if (ledger.aaCategory(bill) case final String category)
                  categories[category] ?? '未分类',
              ].join(' · '),
        leading: const GlyphIcon(LedgerIcons.aa, size: 20),
        trailing: bill == null ? null : Text(moneyText(bill['total'] as int)),
        onTap: () => openAaEntry(context, session, id),
      ),
    );
  }
}

Future<void> _openMembers(BuildContext context, LedgerSession session) async {
  await prism.BaseNavigator.push<void>(context, _AaMembers(session: session));
}

Future<Ledger?> _setAaSelf(
  BuildContext context,
  LedgerSession session,
  String? member, {
  int? group,
}) async {
  if (member == null) return session.mutate('aaSelf');
  final args = {'member': member, if (group != null) 'group': group};
  final result = await session.storage.request('aaAdvancePreview', args);
  if (!context.mounted) return null;
  final preview = result['data'] as Record;
  final pending = records(preview['rows']).toList();
  final operation = group == null ? 'aaSelf' : 'aaIdentity';
  if (pending.isEmpty) {
    return session.mutate(operation, group == null ? member : args);
  }
  final accounts = session.value!.names('accounts');
  final options = accounts.entries.map((row) => (row.key, row.value)).toList();
  final selected = <String, String>{};
  final saved = await showEditor(
    context,
    title: '补记本人垫付',
    label: '确认入账',
    fields: (page, refresh) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in pending)
          section(page, row['title'] as String, [
            rowAction(
              title: row['date'] as String,
              trailing: amountTextWidget(
                page,
                row['cents'] as int,
                type: 'expense',
              ),
            ),
            choice(
              '付款账户',
              selected['${row['id']}'] ?? '',
              options,
              (id) {
                selected['${row['id']}'] = id;
                refresh();
              },
              glyph: accountGlyph(selected['${row['id']}'] ?? ''),
              optionGlyph: accountGlyph,
            ),
          ]),
      ],
    ),
    save: () {
      if (selected.length != pending.length) {
        throw StateError('请为每笔垫付选择付款账户');
      }
      return session.mutate(operation, {
        ...args,
        'version': preview['version'],
        'accounts': selected,
      });
    },
  ) as Ledger?;
  if (saved != null && context.mounted) {
    notice(context, '已补记 ${pending.length} 笔垫付');
  }
  return saved;
}

class _AaMembers extends StatelessWidget {
  const _AaMembers({required this.session});
  final LedgerSession session;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Ledger?>(
    valueListenable: session,
    builder: (context, ledger, _) {
      final members = ledger?.rows('aaMembers').toList() ?? const <Record>[];
      final activeIds = members.map((row) => row['id']).toSet();
      final archived = {
        for (final entry in ledger?.rows('aaEntries') ?? const <Record>[])
          for (final member in records(entry['members']))
            if (!activeIds.contains(member['id'])) member['id']: member,
      };
      final self = ledger?.book['aaSelfId'] as String?;
      Future<void> save(String operation, Object? data) async {
        try {
          await session.mutate(operation, data);
        } catch (error) {
          if (context.mounted) notice(context, errorText(error), error: true);
        }
      }

      Future<void> setSelf(String? member) async {
        try {
          await _setAaSelf(context, session, member);
        } catch (error) {
          if (context.mounted) notice(context, errorText(error), error: true);
        }
      }

      Future<void> edit([Record? member]) async {
        final id = member?['id'];
        final current = session.value?.rows('aaMembers') ?? const <Record>[];
        final selected = recordAt(current, id);
        final name = await _memberName(context, selected?['name'] as String?, [
          for (final other in current)
            if (other['id'] != id) other['name'] as String,
        ]);
        if (name != null && context.mounted)
          await save('aaMember', {'id': id, 'name': name});
      }

      return DetailPage(
        title: 'AA 成员',
        action: prism.IconButtonData(
          glyph: plusGlyph,
          tooltip: '添加成员',
          onPressed: edit,
        ),
        children: [
          roundedGroup(context, [
            if (ledger?.rows('aaEntries').isNotEmpty == true)
              rowAction(
                title: '待结清款项',
                leading: const GlyphIcon(LedgerIcons.transfer, size: 20),
                onTap: () => prism.BaseNavigator.push<void>(
                  context,
                  _AaMemberDetail(session: session),
                ),
              ),
            if (members.isNotEmpty)
              choice(
                '当前本人',
                self ?? '',
                [
                  ('', '未设置'),
                  for (final member in members)
                    (member['id'] as String, member['name'] as String),
                ],
                (id) => setSelf(id.isEmpty ? null : id),
                glyph: LedgerIcons.person,
              ),
            if (members.isEmpty) rowAction(title: '添加成员', onTap: edit),
            for (final member in members)
              swipeRemove(
                context,
                key: ValueKey(('aaMember', member['id'])),
                remove: () => removeWithUndo(
                  context,
                  session,
                  'removeAaMember',
                  member['id'],
                  '成员已移除',
                ),
                startAction: (
                  self == member['id'] ? '取消本人' : '设为本人',
                  () => setSelf(
                    self == member['id'] ? null : member['id'] as String,
                  ),
                ),
                child: rowAction(
                  title: member['name'] as String,
                  leading: _MemberIcon(self: self == member['id']),
                  onTap: () => prism.BaseNavigator.push<void>(
                    context,
                    _AaMemberDetail(
                      session: session,
                      member: member,
                      edit: () => edit(member),
                    ),
                  ),
                ),
              ),
          ]),
          if (archived.isNotEmpty) ...[
            const SizedBox(height: 16),
            section(context, '其他历史成员', [
              for (final member in archived.values)
                rowAction(
                  title: member['name'] as String,
                  leading: const _MemberIcon(self: false),
                  onTap: () => prism.BaseNavigator.push<void>(
                    context,
                    _AaMemberDetail(session: session, member: member),
                  ),
                ),
            ]),
          ],
        ],
      );
    },
  );
}

class _AaMemberDetail extends StatefulWidget {
  const _AaMemberDetail({required this.session, this.member, this.edit});
  final LedgerSession session;
  final Record? member;
  final VoidCallback? edit;

  @override
  State<_AaMemberDetail> createState() => _AaMemberDetailState();
}

class _AaMemberDetailState extends State<_AaMemberDetail> {
  String? get id => widget.member?['id'] as String?;
  late Future<Record> flows = _read();
  Future<Record> _read() => widget.session.storage.request('aaMemberFlows', id);
  void _refresh() {
    final next = _read();
    setState(() {
      flows = next;
    });
  }

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.session.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = widget.session.value;
    final names = ledger?.names('aaMembers') ?? const <String, String>{};
    return FutureBuilder<Record>(
      future: flows,
      builder: (context, snapshot) {
        final data = snapshot.data?['data'] as Record? ?? const {};
        final pending = records(data['pending']);
        final settled = records(data['settled']);
        final isOverview = id == null;
        final counterparties =
            <String, ({String name, int outgoing, int incoming})>{};
        for (final row in isOverview ? const <Record>[] : pending) {
          final outgoing = row['from'] == id;
          final other = row[outgoing ? 'to' : 'from'] as String;
          final name =
              names[other] ?? row[outgoing ? 'toName' : 'fromName'] as String;
          final totals = counterparties[other];
          final cents = row['cents'] as int;
          counterparties[other] = (
            name: name,
            outgoing: (totals?.outgoing ?? 0) + (outgoing ? cents : 0),
            incoming: (totals?.incoming ?? 0) + (outgoing ? 0 : cents),
          );
        }
        final due = counterparties.values.fold(
          0,
          (sum, row) => sum + row.outgoing,
        );
        final credit = counterparties.values.fold(
          0,
          (sum, row) => sum + row.incoming,
        );
        String transfer(Record row) =>
            '${names[row['from']] ?? row['fromName']} → ${names[row['to']] ?? row['toName']}';
        Widget flowRow(Record row, {bool canSettle = false}) => rowAction(
          title: transfer(row),
          subtitle: '${row['title']} · ${row['date']}',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              amountTextWidget(
                context,
                row['cents'] as int,
                type: _settlementType(row, id),
              ),
              if (canSettle) const GlyphIcon(LedgerIcons.right, size: 13),
            ],
          ),
          onTap: () => openAaEntry(
            context,
            widget.session,
            row['entryId'] as int,
            settleNow: canSettle,
            selectedTransfer: canSettle
                ? (from: row['from'] as String, to: row['to'] as String)
                : null,
          ),
        );
        return DetailPage(
          title: isOverview
              ? '待结清款项'
              : names[id] ?? widget.member!['name'] as String,
          action: widget.edit == null
              ? null
              : prism.IconButtonData(
                  glyph: LedgerIcons.receipt,
                  tooltip: '编辑成员',
                  onPressed: widget.edit,
                ),
          children: [
            if (snapshot.hasError)
              rowAction(title: errorText(snapshot.error!), onTap: _refresh)
            else if (!snapshot.hasData)
              const Center(child: prism.ActivityIndicator())
            else if (isOverview)
              roundedGroup(context, [
                if (pending.isEmpty) rowAction(title: '暂无待结清款项'),
                for (final row in pending) flowRow(row, canSettle: true),
              ])
            else ...[
              section(context, '待结清总额', [
                rowAction(
                  title: '应收',
                  trailing: amountTextWidget(
                    context,
                    credit,
                    type: credit > 0 ? 'income' : null,
                  ),
                ),
                rowAction(
                  title: '应付',
                  trailing: amountTextWidget(
                    context,
                    due,
                    type: due > 0 ? 'expense' : null,
                  ),
                ),
              ]),
              section(context, '往来成员', [
                if (counterparties.isEmpty) rowAction(title: '暂无待结清款项'),
                for (final row in counterparties.values)
                  rowAction(
                    title: row.name,
                    subtitle: [
                      if (row.incoming > 0) '应收 ${moneyText(row.incoming)}',
                      if (row.outgoing > 0) '应付 ${moneyText(row.outgoing)}',
                    ].join(' · '),
                  ),
              ]),
              if (pending.isNotEmpty)
                section(context, '待结清明细', [
                  for (final row in pending) flowRow(row, canSettle: true),
                ]),
              if (settled.isNotEmpty)
                section(context, '已结清资金流向', [
                  for (final row in settled) flowRow(row),
                ]),
            ],
          ],
        );
      },
    );
  }
}

Future<bool> editAaEntry(
  BuildContext context,
  LedgerSession session, {
  Record? draft,
  int? sourceId,
}) async {
  var ledger = session.value;
  if (ledger == null || ledger.fault) return false;
  if (ledger.rows('aaMembers').length < 2) {
    final manage = await chooseAction<bool>(
      context,
      title: '先添加 AA 成员',
      detail: '一笔 AA 账目至少需要两位参与者。成员添加后可在每笔账目中重复选用。',
      actions: const [(false, '取消'), (true, '去添加')],
    );
    if (manage != true || !context.mounted) return false;
    await _openMembers(context, session);
    ledger = session.value;
    if (!context.mounted ||
        ledger == null ||
        ledger.rows('aaMembers').length < 2)
      return false;
  }
  if (sourceId != null && ledger.book['aaSelfId'] == null) {
    final manage = await chooseAction<bool>(
      context,
      title: '先设置本人',
      detail: '已有支出转为 AA 时，需要确认你的垫付款。在成员管理中选择「新账目的本人」后可继续。',
      actions: const [(false, '取消'), (true, '去设置')],
    );
    if (manage != true || !context.mounted) return false;
    await _openMembers(context, session);
    ledger = session.value;
    if (!context.mounted ||
        ledger == null ||
        ledger.fault ||
        ledger.book['aaSelfId'] == null ||
        ledger.rows('aaMembers').length < 2) {
      return false;
    }
  }
  return await _editBill(
        context,
        session,
        {
          'members': ledger.rows('aaMembers').toList(),
          'selfId': ledger.book['aaSelfId'],
        },
        single: true,
        draft: draft,
        sourceId: sourceId,
      ) !=
      null;
}

Future<void> openAaEntry(
  BuildContext context,
  LedgerSession session,
  int id, {
  bool settleNow = false,
  _Transfer? selectedTransfer,
}) async {
  await prism.BaseNavigator.push<void>(
    context,
    _GroupPage(
      session: session,
      id: id,
      single: true,
      settleNow: settleNow,
      selectedTransfer: selectedTransfer,
    ),
  );
}

class _LegacyAa extends StatelessWidget {
  const _LegacyAa({required this.session});
  final LedgerSession session;

  Future<void> _removeGroup(BuildContext context, Record group) async {
    final hasLinkedEntries =
        records(group['bills']).any((row) => row['advanceMember'] != null) ||
        records(group['settled']).any((row) => row['selfId'] != null);
    if (hasLinkedEntries &&
        await chooseAction<bool>(
              context,
              title: '删除账单组？',
              detail: '费用和分摊记录将从 AA 账单中移除。已入账的收支会留在账本中，并解除关联。',
              actions: const [(false, '保留账单组'), (true, '删除账单组')],
              destructive: true,
            ) !=
            true) {
      return;
    }
    if (!context.mounted) return;
    await removeWithUndo(
      context,
      session,
      'removeGroup',
      group['id'],
      '账单组已删除',
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Ledger?>(
    valueListenable: session,
    builder: (context, ledger, _) {
      final groups =
          ledger?.rows('groups').toList().reversed ?? const <Record>[];
      return DetailPage(
        title: '历史 AA',
        children: [
          if (groups.isEmpty)
            roundedGroup(context, [rowAction(title: '暂无账单组')])
          else
            roundedGroup(context, [
              for (final group in groups)
                swipeRemove(
                  context,
                  key: ValueKey(('groups', group['id'])),
                  remove: () => _removeGroup(context, group),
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
    },
  );
}

void editGroup(BuildContext context, LedgerSession session, [Record? group]) {
  final name = TextEditingController(text: group?['name'] as String?);
  final members = <({String? id, Object key, String name})>[
    for (final member in records(group?['members']))
      (
        id: member['id'] as String,
        key: member['id'] as String,
        name: member['name'] as String,
      ),
  ];
  Object? self = group?['selfId'];
  final originalIds = members.map((member) => member.id!).toSet();
  final referenced = {
    for (final bill in records(group?['bills']))
      for (final allocation in [
        ...records(bill['payments']),
        ...records(bill['splits']),
      ])
        allocation['member'],
    for (final bill in records(group?['bills']))
      ...(bill['inputs'] as Record? ?? const {}).keys,
    for (final payment in records(group?['settled'])) ...[
      payment['from'],
      payment['to'],
    ],
  };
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
          members.add((id: null, key: Object(), name: updated));
        } else {
          members[index] = (id: current!.id, key: current.key, name: updated);
        }
        refresh();
      }

      Future<void> removeMember(int index) async {
        final member = members[index];
        if (referenced.contains(member.id)) {
          notice(page, '有费用或结清记录的成员不能删除', error: true);
          return;
        }
        final wasSelf = self == member.key;
        members.removeAt(index);
        if (wasSelf) self = null;
        refresh();
        notice(
          page,
          '已移除${member.name} · 点击撤销',
          action: () {
            if (!page.mounted || ModalRoute.of(page)?.isCurrent != true) return;
            if (members.length >= 30 ||
                members.any(
                  (row) => row.name.toLowerCase() == member.name.toLowerCase(),
                )) {
              notice(page, '成员名单已变化，无法撤销', error: true);
              return;
            }
            members.insert(index.clamp(0, members.length), member);
            if (wasSelf && self == null) self = member.key;
            refresh();
          },
        );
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
                floatingLabel: false,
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
              swipeRemove(
                page,
                key: ValueKey(member.key),
                remove: () => removeMember(index),
                startAction: (
                  self == member.key ? '取消本人' : '设为本人',
                  () {
                    self = self == member.key ? null : member.key;
                    refresh();
                  },
                ),
                child: rowAction(
                  title: member.name,
                  leading: _MemberIcon(self: self == member.key),
                  onTap: () => editMember(index),
                ),
              ),
          ]),
        ],
      );
    },
    save: () async {
      if (members.length < 2) throw StateError('请至少添加 2 位成员');
      final added = members.where((member) => member.id == null).toList();
      final currentIds = members
          .map((member) => member.id)
          .whereType<String>()
          .toSet();
      final selected = members
          .where((member) => member.key == self)
          .firstOrNull;
      return session.mutate('group', {
        'id': group?['id'],
        'name': name.text,
        'names': {
          for (final member in members)
            if (member.id case final id?) id: member.name,
        },
        'additions': [for (final member in added) member.name],
        'removed': originalIds.difference(currentIds).toList(),
        'self': selected == null
            ? null
            : selected.id != null
            ? {'id': selected.id}
            : {'addition': added.indexOf(selected)},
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

Future<String?> _chooseSelf(
  BuildContext context,
  LedgerSession session,
  Record group, {
  bool single = false,
}) async {
  final members = {
    for (final row in records(group['members']))
      row['id'] as String: row['name'] as String,
  };
  String? selected = group['selfId'] as String?;
  final result = await showEditor(
    context,
    title: '设为本人',
    fields: (page, refresh) => section(page, '选择自己的姓名', [
      for (final entry in members.entries)
        rowAction(
          title: entry.value,
          leading: _MemberIcon(self: selected == entry.key),
          trailing: selected == entry.key
              ? const GlyphIcon(LedgerIcons.check, size: 18)
              : null,
          onTap: () {
            selected = entry.key;
            refresh();
          },
        ),
    ]),
    save: () async {
      if (selected == null) throw StateError('请选择自己的姓名');
      if (single) return selected;
      return session.mutate('group', {
        'id': group['id'],
        'name': group['name'],
        'names': members,
        'additions': const <String>[],
        'self': {'id': selected},
      });
    },
  );
  if (result == null || !context.mounted) return null;
  if (single) {
    try {
      final saved = await _setAaSelf(
        context,
        session,
        selected,
        group: group['id'] as int,
      );
      if (saved == null) return null;
    } catch (error) {
      if (context.mounted) notice(context, errorText(error), error: true);
      return null;
    }
  }
  return selected;
}

String? _settlementType(Record payment, Object? self) => self == payment['from']
    ? 'expense'
    : self == payment['to']
    ? 'income'
    : null;

class _GroupPage extends StatelessWidget {
  const _GroupPage({
    required this.session,
    required this.id,
    this.single = false,
    this.settleNow = false,
    this.selectedTransfer,
  });
  final LedgerSession session;
  final int id;
  final bool single;
  final bool settleNow;
  final _Transfer? selectedTransfer;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Ledger?>(
    valueListenable: session,
    builder: (context, ledger, _) {
      final group = recordAt(
        ledger?.rows(single ? 'aaEntries' : 'groups') ?? const [],
        id,
      );
      if (group == null)
        return DetailPage(
          title: 'AA 账单',
          children: [Text(single ? '这笔 AA 账目已删除' : '账单组已删除')],
        );
      return _GroupDetail(
        session: session,
        group: group,
        single: single,
        settleNow: settleNow,
        selectedTransfer: selectedTransfer,
      );
    },
  );
}

class _GroupDetail extends StatefulWidget {
  const _GroupDetail({
    required this.session,
    required this.group,
    required this.single,
    required this.settleNow,
    required this.selectedTransfer,
  });
  final LedgerSession session;
  final Record group;
  final bool single;
  final bool settleNow;
  final _Transfer? selectedTransfer;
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
  bool _choosingSettlement = false;

  String _transfer(Record row) {
    final members = records(group['members']);
    return "${recordAt(members, row['from'])?['name']} → ${recordAt(members, row['to'])?['name']}";
  }

  @override
  void initState() {
    super.initState();
    if (widget.settleNow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          _settleBill(
            records(group['bills']).firstOrNull,
            _transfer,
            selectedTransfer: widget.selectedTransfer,
          );
      });
    }
  }

  @override
  void didUpdateWidget(_GroupDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group != group)
      summary = session.storage.request('groupSummary', group['id']);
  }

  Future<void> _settle(
    Record payment,
    String text,
    String version, {
    Record? bill,
  }) async {
    final ledger = session.value;
    if (ledger == null || ledger.fault) return;
    final current = recordAt(
      ledger.rows(widget.single ? 'aaEntries' : 'groups'),
      group['id'],
    );
    if (current == null) return;
    final self = current['selfId'];
    if (self == null) {
      final action = await chooseAction<String>(
        context,
        title: '尚未设置本人',
        detail: '选择「仍要结清」时，收付款仅记在 AA 内。设为本人后，涉及你的款项可以关联到账本。',
        actions: const [('continue', '仍要结清'), ('identify', '去设定')],
      );
      if (!mounted || action == null) return;
      if (action == 'identify') {
        if (await _chooseSelf(context, session, group, single: widget.single) ==
                null ||
            !mounted)
          return;
        try {
          final data = await _settlementQuote(bill);
          if (!mounted) return;
          final refreshed = records(data['pending'])
              .where(
                (row) =>
                    row['from'] == payment['from'] &&
                    row['to'] == payment['to'],
              )
              .firstOrNull;
          if (refreshed == null) {
            notice(context, '结清款项已变化，请重新选择');
            return;
          }
          await _settle(refreshed, text, data['version'] as String, bill: bill);
        } catch (error) {
          if (mounted) notice(context, errorText(error), error: true);
        }
        return;
      }
    }
    final type = _settlementType(payment, self);
    final linked = type != null;
    final accounts = ledger.names('accounts');
    final preferred = (ledger.book['entryDefaults'] as Record?)?['account'];
    var account = accounts.containsKey(preferred)
        ? preferred as String
        : accounts.keys.first;
    final saved = await showEditor(
      context,
      title: '确认结清',
      label: '结清',
      fields: (page, update) => roundedGroup(page, [
        if (bill != null) rowAction(title: bill['title'] as String),
        rowAction(
          title: text,
          subtitle: switch (type) {
            'expense' => '计入本人支出',
            'income' => '计入本人收入',
            _ => widget.single ? '仅记录本笔 AA 结清' : '仅记录组内结清',
          },
          trailing: amountTextWidget(page, payment['cents'] as int, type: type),
        ),
        if (linked)
          choice(
            '结算账户',
            account,
            [for (final entry in accounts.entries) (entry.key, entry.value)],
            (id) {
              account = id;
              update();
            },
            glyph: accountGlyph(account),
            optionGlyph: accountGlyph,
          ),
      ]),
      save: () => session.mutate('settle', {
        'group': group['id'],
        'payment': payment,
        'version': version,
        if (bill != null) 'billId': bill['id'],
        if (linked) 'account': account,
      }),
    );
    if (saved != null && mounted) {
      notice(context, linked ? '已结清并入账' : '已结清');
      if (widget.selectedTransfer != null) Navigator.of(context).pop();
    }
  }

  Future<Record> _settlementQuote(Record? bill) async {
    final result = bill == null
        ? await session.storage.request('groupSummary', group['id'])
        : await session.storage.request('billSettlement', {
            'group': group['id'],
            'bill': bill['id'],
          });
    return result['data'] as Record;
  }

  Future<void> _settleBill(
    Record? bill,
    String Function(Record) transfer, {
    _Transfer? selectedTransfer,
  }) async {
    if (_choosingSettlement) return;
    _choosingSettlement = true;
    try {
      final data = await _settlementQuote(bill);
      if (!mounted) return;
      final payments = records(data['pending'])
          .where(
            (row) =>
                selectedTransfer == null ||
                (row['from'] == selectedTransfer.from &&
                    row['to'] == selectedTransfer.to),
          )
          .toList();
      if (payments.isEmpty) {
        notice(
          context,
          selectedTransfer != null
              ? '这笔款项已变化，请查看当前待结清明细'
              : widget.single
              ? '这笔账目已结清'
              : '这笔费用暂无可单独结清的款项',
        );
        return;
      }
      final payment = payments.length == 1
          ? payments.single
          : await Navigator.of(context).push<Record>(
              editorRoute<Record>(
                context,
                (page) => DetailPage(
                  title: (bill?['title'] ?? group['name']) as String,
                  children: [
                    section(page, '选择结清款项', [
                      for (final row in payments)
                        rowAction(
                          title: transfer(row),
                          trailing: amountTextWidget(
                            page,
                            row['cents'] as int,
                            type: _settlementType(row, group['selfId']),
                          ),
                          onTap: () => Navigator.of(page).pop(row),
                        ),
                    ]),
                  ],
                ),
              ),
            );
      if (payment != null && mounted) {
        await _settle(
          payment,
          transfer(payment),
          data['version'] as String,
          bill: bill,
        );
      }
    } catch (error) {
      if (mounted) notice(context, errorText(error), error: true);
    } finally {
      _choosingSettlement = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = {
      for (final row in records(group['members']))
        row['id'] as String: row['name'] as String,
    };
    final self = group['selfId'];
    final bills = records(group['bills']).toList()
      ..sort((a, b) {
        final byDate = (b['date'] as String).compareTo(a['date'] as String);
        return byDate != 0
            ? byDate
            : (b['id'] as int).compareTo(a['id'] as int);
      });
    final settled = records(group['settled']).toList().reversed;
    final billTitles = {for (final bill in bills) bill['id']: bill['title']};
    final singleBill = widget.single ? bills.firstOrNull : null;
    final carry = widget.single && singleBill == null;
    final ledger = session.value;
    final progress = ledger?.aaProgress(group['id'] as int);
    final category = singleBill == null ? null : ledger?.aaCategory(singleBill);
    final categoryName = category == null
        ? null
        : ledger?.names('categories')[category];
    final total = bills.fold<int>(
      0,
      (sum, item) => sum + (item['total'] as int),
    );
    Future<void> remove(String kind, Record row) async {
      final linked = kind == 'settled'
          ? row['selfId'] != null
          : row['advanceMember'] != null;
      if (linked &&
          await confirm(
                context,
                kind == 'settled' ? '撤销结清' : '删除费用',
                '对应的账目也会移除。',
                '删除',
                destructive: true,
              ) !=
              true)
        return;
      if (!mounted) return;
      await removeWithUndo(
        context,
        session,
        'removeGroupItem',
        {'group': group['id'], 'item': row['id'], 'kind': kind},
        linked
            ? (kind == 'settled' ? '结清记录和账目已移除' : '费用和垫付账目已移除')
            : kind == 'bills'
            ? '费用已删除'
            : '结清记录已删除',
      );
    }

    return DetailPage(
      title: group['name'] as String,
      action: singleBill == null
          ? null
          : prism.IconButtonData(
              glyph: LedgerIcons.receipt,
              tooltip: '编辑 AA 账目',
              onPressed: () => _editBill(
                context,
                session,
                group,
                bill: singleBill,
                single: true,
              ),
            ),
      children: [
        roundedGroup(context, [
          if (!carry) rowAction(title: '总费用', trailing: Text(moneyText(total))),
          if (singleBill != null)
            rowAction(title: '日期', trailing: Text(singleBill['date'] as String))
          else if (carry)
            rowAction(title: '原组结清', trailing: Text(group['date'] as String))
          else
            rowAction(
              title: '成员',
              onTap: () => editGroup(context, session, group),
            ),
          if (singleBill != null)
            rowAction(
              title: '消费类型',
              trailing: Text(categoryName ?? '未分类'),
              leading: category == null
                  ? null
                  : GlyphIcon(LedgerIcons.category(category), size: 18),
            ),
          if (widget.single && progress != null)
            rowAction(
              title: '结清进度',
              subtitle:
                  '已结清 ${moneyText(progress.settled)} · 待结清 ${moneyText(progress.pending)}',
              trailing: Text('${progress.percent}%'),
            ),
          if (!widget.single)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 6),
                children: [
                  for (final entry in members.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 14),
                      child: Row(
                        spacing: 5,
                        children: [
                          _MemberIcon(self: entry.key == self),
                          Text(entry.value),
                        ],
                      ),
                    ),
                ],
              ),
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
            final own = self == null
                ? null
                : recordAt(balances, self)?['balance'] as int?;
            return section(context, '待结清', [
              if (own != null && own != 0)
                rowAction(
                  title: own < 0 ? '本人应付' : '本人应收',
                  trailing: amountTextWidget(
                    context,
                    own.abs(),
                    type: balanceType(own),
                  ),
                ),
              if (payments.isEmpty) rowAction(title: '已全部结清'),
              for (final row in payments)
                rowAction(
                  title: _transfer(row),
                  subtitle: row['from'] == self
                      ? '本人付款'
                      : row['to'] == self
                      ? '本人收款'
                      : null,
                  trailing: amountTextWidget(
                    context,
                    row['cents'] as int,
                    type: _settlementType(row, self),
                  ),
                  onTap: () => _settle(
                    row,
                    _transfer(row),
                    data['version'] as String,
                    bill: singleBill,
                  ),
                ),
            ]);
          },
        ),
        if (singleBill != null)
          section(context, '分摊明细', [
            for (final person in members.entries)
              rowAction(
                title: person.value,
                leading: _MemberIcon(self: person.key == self),
                subtitle:
                    '实付 ${moneyText(_amountForMember(singleBill['payments'], person.key))}',
                trailing: Text(
                  moneyText(_amountForMember(singleBill['splits'], person.key)),
                ),
              ),
          ])
        else if (!widget.single)
          section(context, '费用', [
            if (bills.isEmpty) rowAction(title: '暂无费用'),
            for (final row in bills)
              swipeRemove(
                context,
                key: ValueKey(('bill', row['id'])),
                remove: () => remove('bills', row),
                startAction: ('结清', () => _settleBill(row, _transfer)),
                child: rowAction(
                  title: row['title'] as String,
                  subtitle: [
                    row['date'],
                    '${records(row['payments']).map((item) => members[item['member']]).join('、')}垫付',
                    if (row['advanceMember'] != null)
                      '垫付已入账'
                    else if (self != null &&
                        records(row['payments'])
                            .any((item) => item['member'] == self))
                      '待补记垫付',
                  ].join(' · '),
                  trailing: Text(moneyText(row['total'] as int)),
                  onTap: () => _editBill(context, session, group, bill: row),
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
                  title: _transfer(row),
                  subtitle: [
                    row['date'],
                    if (billTitles[row['billId']] case final String title
                        when !widget.single)
                      title,
                    if (row['selfId'] != null) '已入账',
                  ].join(' · '),
                  trailing: amountTextWidget(
                    context,
                    row['cents'] as int,
                    type: _settlementType(row, row['selfId']),
                  ),
                ),
              ),
          ]),
      ],
    );
  }
}

int _amountForMember(Object? rows, String id) =>
    records(rows).where((row) => row['member'] == id).firstOrNull?['cents']
        as int? ??
    0;

Future<Map<String, bool>?> _selectAaParticipants(
  BuildContext context,
  List<(String, String)> members,
  Map<String, bool> current,
  String? self,
) => Navigator.of(context).push(
  editorRoute<Map<String, bool>>(context, (page) {
    final selected = Map<String, bool>.of(current);
    return StatefulBuilder(
      builder: (context, refresh) => EditorPage(
        title: '选择参与成员',
        label: '确认成员',
        submit: () {
          if (selected.length < 2 || selected.length > 30) {
            notice(context, '请选择 2–30 位参与成员', error: true);
            return;
          }
          if (!selected.containsValue(true)) {
            notice(context, '请保留至少一位分摊成员', error: true);
            return;
          }
          Navigator.of(context).pop(Map<String, bool>.of(selected));
        },
        children: [
          roundedGroup(context, [
            for (final (id, name) in members)
              rowAction(
                title: name,
                leading: _MemberIcon(self: id == self),
                onTap: () => refresh(() {
                  if (selected.containsKey(id)) {
                    selected.remove(id);
                  } else {
                    selected[id] = true;
                  }
                }),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected.containsKey(id))
                      optionMenu(
                        label: selected[id]! ? '分摊' : '仅垫付',
                        glyph: LedgerIcons.down,
                        items: () => [
                          for (final (share, label) in const [
                            (true, '参与分摊'),
                            (false, '仅垫付'),
                          ])
                            prism.PopupMenuItem(
                              label: label,
                              checked: selected[id] == share,
                              onPressed: () =>
                                  refresh(() => selected[id] = share),
                            ),
                        ],
                      ),
                    prism.Checkbox(
                      value: selected.containsKey(id),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) {
                          selected[id] = true;
                        } else {
                          selected.remove(id);
                        }
                      }),
                    ),
                  ],
                ),
              ),
          ]),
        ],
      ),
    );
  }),
);

Future<Object?> _editBill(
  BuildContext context,
  LedgerSession session,
  Record group, {
  Record? bill,
  Record? draft,
  int? sourceId,
  bool single = false,
}) async {
  final ledger = session.value;
  if (ledger == null) return null;
  final accounts = ledger.names('accounts');
  final expenseCategories = [
    for (final row
        in ledger.rows('categories').where((row) => row['type'] == 'expense'))
      (row['id'] as String, row['name'] as String),
  ];
  final preferredCategory =
      draft?['category'] ??
      (bill == null ? null : ledger.aaCategory(bill)) ??
      (ledger.book['entryDefaults'] as Record?)?['category'] ??
      'e6';
  var category = expenseCategories.any((row) => row.$1 == preferredCategory)
      ? preferredCategory as String
      : expenseCategories.firstOrNull?.$1 ?? '';
  final self = group['selfId'] as String?;
  final payAs = (bill?['advanceMember'] as String?) ?? self;
  final linkedEntry = bill == null
      ? null
      : ledger
            .rows('entries')
            .where((row) => row['aaAdvance'] == bill['id'])
            .firstOrNull;
  final preferred =
      draft?['account'] ??
      linkedEntry?['account'] ??
      (ledger.book['entryDefaults'] as Record?)?['account'];
  var advanceAccount = bill != null && linkedEntry == null
      ? ''
      : accounts.containsKey(preferred)
      ? preferred as String
      : accounts.keys.first;
  final names = {
    if (single) ...ledger.names('aaMembers'),
    for (final person in records(group['members']))
      person['id'] as String: person['name'] as String,
  };
  final members = [for (final entry in names.entries) (entry.key, entry.value)];
  final draftNote = (draft?['note'] as String?)?.trim() ?? '';
  final title = TextEditingController(
    text:
        bill?['title'] as String? ?? (draftNote.length <= 40 ? draftNote : ''),
  );
  final amount = TextEditingController(
    text: bill == null
        ? (draft?['amount'] as String?)
        : amountText(bill['total'] as int),
  );
  var day = (bill?['date'] ?? draft?['date']) as String? ?? today;
  final payments = {
    for (final row in records(bill?['payments']))
      row['member']: row['cents'] as int,
  };
  final splits = {
    for (final row in records(bill?['splits']))
      row['member']: row['cents'] as int,
  };
  final inputs = bill?['inputs'] as Record? ?? const {};
  var participants = <String, bool>{
    for (final (id, _) in members)
      if (payments.containsKey(id) || splits.containsKey(id))
        id: splits.containsKey(id),
  };
  String? payer = payments.keys.firstOrNull as String?;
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
  bool willPostAdvance() =>
      participants.containsKey(payAs) &&
      (multi
          ? (double.tryParse(pay[payAs]?.text.trim() ?? '') ?? 0) > 0
          : payer == payAs);
  return showEditor(
    context,
    title: single
        ? (bill == null ? 'AA 账目' : '编辑 AA 账目')
        : (bill == null ? '添加费用' : '编辑费用'),
    fields: (sheet, update) {
      final color = prism.Theme.of(sheet).colorScheme;
      final selectedMembers = members
          .where((member) => participants.containsKey(member.$1))
          .toList();
      final sharingMembers = selectedMembers.where(
        (member) => participants[member.$1] == true,
      );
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
      Widget cell(Widget child, {double top = 4}) =>
          Padding(padding: EdgeInsets.fromLTRB(14, top, 14, 4), child: child);
      Widget formGroup(List<Widget> rows) => ClipRSuperellipse(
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
        String name,
        String unit,
        TextEditingController controller, {
        ValueChanged<String>? onChanged,
      }) => _AaNumberField(
        key: ObjectKey(controller),
        name: name,
        unit: unit,
        controller: controller,
        onChanged: onChanged,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sourceId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: rowSubtitle('原账目会按本人实际垫付的金额保留。'),
            ),
          formGroup([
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
              top: 12,
            ),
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
            choice(
              '消费类型',
              category,
              expenseCategories,
              (value) {
                category = value;
                update();
              },
              glyph: LedgerIcons.category(category),
              optionGlyph: LedgerIcons.category,
            ),
          ]),
          const SizedBox(height: 14),
          formGroup([
            rowAction(
              title: '参与成员',
              subtitle: selectedMembers.isEmpty
                  ? null
                  : selectedMembers.map((member) => member.$2).join('、'),
              leading: const GlyphIcon(LedgerIcons.aa, size: 18),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  Text(
                    selectedMembers.isEmpty
                        ? '选择'
                        : '${selectedMembers.length} 人',
                  ),
                  const GlyphIcon(LedgerIcons.right, size: 13),
                ],
              ),
              onTap: () async {
                FocusScope.of(sheet).unfocus();
                final selection = await _selectAaParticipants(
                  sheet,
                  members,
                  participants,
                  self,
                );
                if (selection == null || !sheet.mounted) return;
                for (final id in participants.keys) {
                  if (!selection.containsKey(id)) pay[id]!.clear();
                  if (selection[id] != true) split[id]!.clear();
                }
                participants = selection;
                if (!participants.containsKey(payer)) {
                  payer = participants.containsKey(payAs)
                      ? payAs
                      : members
                            .firstWhere(
                              (member) => participants.containsKey(member.$1),
                            )
                            .$1;
                }
                update();
              },
            ),
          ]),
          if (selectedMembers.length >= 2) ...[
            label('付款'),
            formGroup([
              choice(
                '付款方式',
                multi ? 'multiple' : 'one',
                const [('one', '一人垫付'), ('multiple', '多人垫付')],
                (value) {
                  multi = value == 'multiple';
                  update();
                },
              ),
              if (!multi)
                choice('付款人', payer ?? '', selectedMembers, (value) {
                  payer = value;
                  update();
                }, optionGlyph: (_) => LedgerIcons.person),
              if (multi)
                for (final (id, name) in selectedMembers)
                  rowAction(
                    title: name,
                    leading: _MemberIcon(self: id == self),
                    trailing: input(
                      name,
                      '¥',
                      pay[id]!,
                      onChanged: (_) {
                        if (payAs == id) update();
                      },
                    ),
                  ),
              if (willPostAdvance())
                choice(
                  '垫付入账账户',
                  advanceAccount,
                  [
                    for (final entry in accounts.entries)
                      (entry.key, entry.value),
                  ],
                  (value) {
                    advanceAccount = value;
                    update();
                  },
                  glyph: LedgerIcons.card,
                  optionGlyph: accountGlyph,
                ),
            ]),
            label('分摊'),
            formGroup([
              choice('分摊方式', mode, _splitModes, (value) {
                mode = value;
                update();
              }),
              if (mode != 'equal')
                for (final (id, name) in sharingMembers)
                  rowAction(
                    title: name,
                    leading: _MemberIcon(self: id == self),
                    trailing: input(
                      name,
                      mode == 'exact'
                          ? '¥'
                          : mode == 'shares'
                          ? '份'
                          : '%',
                      split[id]!,
                    ),
                  ),
            ]),
          ],
        ],
      );
    },
    save: () async {
      if (participants.length < 2) throw StateError('请先选择至少两位参与成员');
      if (!multi && !participants.containsKey(payer))
        throw StateError('请选择付款人');
      final onlyPaying = participants.entries.where((entry) => !entry.value);
      if (onlyPaying.any(
        (entry) => multi
            ? (double.tryParse(pay[entry.key]!.text.trim()) ?? 0) <= 0
            : entry.key != payer,
      )) {
        throw StateError('仅垫付成员需填写实际付款');
      }
      final saved = await session.mutate(single ? 'aa' : 'bill', {
        'group': group['id'],
        'id': bill?['id'],
        if (single && bill == null) 'self': self,
        if (sourceId != null) 'entryId': sourceId,
        if (category.isNotEmpty) 'category': category,
        if (draftNote.isNotEmpty) 'note': draftNote,
        'title': title.text,
        'date': day,
        'amount': amount.text,
        'payer': multi ? null : payer,
        'paymentInputs': {
          for (final id in participants.keys) id: pay[id]!.text,
        },
        if (willPostAdvance()) 'advanceAccount': advanceAccount,
        'mode': mode,
        'included': [
          for (final member in participants.entries)
            if (member.value) member.key,
        ],
        'splitInputs': {
          for (final member in participants.entries)
            if (member.value) member.key: split[member.key]!.text,
        },
      });
      if (bill == null && sourceId == null && saved?.changed == true) {
        session.storage.playEntrySound();
      }
      return saved;
    },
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

class _AaNumberField extends StatefulWidget {
  const _AaNumberField({
    super.key,
    required this.name,
    required this.unit,
    required this.controller,
    this.onChanged,
  });

  final String name;
  final String unit;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  @override
  State<_AaNumberField> createState() => _AaNumberFieldState();
}

class _AaNumberFieldState extends State<_AaNumberField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = prism.Theme.of(context).colorScheme;
    return Semantics(
      label: '${widget.name}，${widget.unit}',
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, child) {
          final focused = _focus.hasFocus;
          return Container(
            width: 94,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: ShapeDecoration(
              color: focused ? scheme.primary.withValues(alpha: .08) : null,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: focused ? scheme.primary : scheme.outlineVariant,
                ),
              ),
            ),
            child: child,
          );
        },
        child: Row(
          spacing: 6,
          children: [
            Expanded(
              child: DefaultSelectionStyle(
                selectionColor: scheme.primary.withValues(alpha: .28),
                cursorColor: scheme.primary,
                child: prism.TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  decoration: null,
                  style: const TextStyle(fontSize: 14, height: 1.3),
                  textAlign: TextAlign.end,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [LengthLimitingTextInputFormatter(12)],
                  onChanged: widget.onChanged,
                ),
              ),
            ),
            ExcludeSemantics(child: rowSubtitle(widget.unit, maxLines: 1)),
          ],
        ),
      ),
    );
  }
}
