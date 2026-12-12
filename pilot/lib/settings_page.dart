import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'account_icons.dart';
import 'bill_import_page.dart';
import 'budget_status.dart';
import 'ledger.dart';
import 'ledger_colors.dart';
import 'ledger_icons.dart';
import 'page_ui.dart';

enum GlassMode {
  none('无', null),
  standard('标准', prism.LiquidGlassQuality.standard),
  ultra('极致', prism.LiquidGlassQuality.ultra);

  const GlassMode(this.label, this.quality);
  final String label;
  final prism.LiquidGlassQuality? quality;

  static GlassMode fromStored(Object? value) =>
      GlassMode.values.where((mode) => mode.name == value).firstOrNull ?? ultra;
}

final glassMode = ValueNotifier(GlassMode.ultra);

enum AppearanceMode {
  system('跟随系统', prism.ThemeMode.system),
  light('浅色', prism.ThemeMode.light),
  dark('深色', prism.ThemeMode.dark);

  const AppearanceMode(this.label, this.theme);
  final String label;
  final prism.ThemeMode theme;

  static AppearanceMode fromStored(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull ?? system;
}

final appearanceMode = ValueNotifier(AppearanceMode.system);

const _labels = {
  'budget': ('预算', LedgerIcons.stats),
  'accounts': ('账户', LedgerIcons.card),
  'categories': ('分类', LedgerIcons.grid),
  'aaDisplay': ('关联账本', LedgerIcons.aa),
  'entryPresets': ('习惯预设', LedgerIcons.preset),
  'schedules': ('定期收支', LedgerIcons.clock),
  'glass': ('液态玻璃', LedgerIcons.drop),
  'status': ('顶栏状态', LedgerIcons.spark),
  'backup': ('备份', LedgerIcons.receipt),
  'import': ('导入账目', LedgerIcons.income),
};
const _groups = [
  ('记账', ['budget', 'accounts', 'categories', 'aaDisplay']),
  ('效率', ['entryPresets', 'schedules']),
  ('外观', ['appearance', 'glass', 'status']),
  ('数据', ['import', 'backup']),
];
const _entryTypes = [('expense', '支出'), ('income', '收入'), ('transfer', '转账')];
const _settingIconSize = 22.0;
const _statusModes = [
  ('page', '页面动态'),
  ('medal', '预算勋章'),
  ('custom', '自定义'),
  ('hidden', '隐藏'),
];
const _statusIcons = [
  ('spark', '星芒'),
  ('sun', '太阳'),
  ('moon', '月亮'),
  ('heart', '爱心'),
  ('clock', '时钟'),
  ('check', '完成'),
];
const _medalLevels = [
  (BudgetStanding.steady, '累计支出未超过当前预算进度'),
  (BudgetStanding.balanced, '支出不超过进度额度的 90%，且已到 7 日、至少 3 天有支出记录'),
  (BudgetStanding.saver, '支出不超过进度额度的 75%，且已到 7 日、至少 3 天有支出记录'),
];
const statusIcons = {
  'spark': LedgerIcons.spark,
  'sun': LedgerIcons.sun,
  'moon': LedgerIcons.moon,
  'heart': LedgerIcons.heart,
  'clock': LedgerIcons.clock,
  'check': LedgerIcons.check,
};

class SettingsContent extends StatelessWidget {
  const SettingsContent({super.key, required this.session});
  final LedgerSession session;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (group, kinds) in _groups)
        section(context, group, [
          for (final kind in kinds)
            if (kind == 'appearance')
              _AppearanceSetting(session: session)
            else if (kind == 'glass')
              _GlassSetting(session: session)
            else
              rowAction(
                title: _labels[kind]!.$1,
                leading: GlyphIcon(_labels[kind]!.$2, size: _settingIconSize),
                onTap: () => openSettings(context, session, kind),
              ),
        ]),
    ],
  );
}

class _AppearanceSetting extends StatelessWidget {
  const _AppearanceSetting({required this.session});
  final LedgerSession session;

  Future<void> _set(BuildContext context, String key) async {
    try {
      await session.storage.request('setAppearance', key);
      appearanceMode.value = AppearanceMode.fromStored(key);
    } catch (error) {
      if (context.mounted) notice(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppearanceMode>(
    valueListenable: appearanceMode,
    builder: (context, mode, _) => choice(
      '外观模式',
      mode.name,
      [for (final option in AppearanceMode.values) (option.name, option.label)],
      (key) => _set(context, key),
      glyph: LedgerIcons.appearance,
      glyphSize: _settingIconSize,
    ),
  );
}

class _GlassSetting extends StatelessWidget {
  const _GlassSetting({required this.session});
  final LedgerSession session;

  Future<void> _set(BuildContext context, String key) async {
    try {
      await session.storage.request('setGlass', key);
      glassMode.value = GlassMode.fromStored(key);
    } catch (error) {
      if (context.mounted) notice(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<GlassMode>(
    valueListenable: glassMode,
    builder: (context, mode, _) => choice(
      _labels['glass']!.$1,
      mode.name,
      [for (final option in GlassMode.values) (option.name, option.label)],
      (key) => _set(context, key),
      glyph: LedgerIcons.drop,
      glyphSize: _settingIconSize,
    ),
  );
}

Future<void> openSettings(
  BuildContext context,
  LedgerSession session,
  String kind,
) async {
  final ledger = session.value;
  if (ledger == null || ledger.fault) return;
  if (kind == 'import') {
    await prism.BaseNavigator.push<void>(
      context,
      BillImportPage(session: session),
    );
    return;
  }
  if (kind == 'aaDisplay') {
    await _editAaDisplay(context, session, ledger.aaDisplay);
    return;
  }
  await prism.BaseNavigator.push<void>(
    context,
    kind == 'status'
        ? _StatusForm(session: session, ledger: ledger)
        : _SettingsDetail(session: session, kind: kind),
  );
}

Future<void> _editAaDisplay(
  BuildContext context,
  LedgerSession session,
  AaDisplay display,
) async {
  var titleMode = display.titleMode;
  var dateMode = display.dateMode;
  var groupMode = display.groupMode;
  var showOrigin = display.showOrigin;
  await showEditor(
    context,
    title: '关联账本',
    fields: (page, refresh) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(page, '预览', [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: _AaArchivePreview(
              display: AaDisplay({
                'titleMode': titleMode,
                'dateMode': dateMode,
                'groupMode': groupMode,
                'showOrigin': showOrigin,
              }),
            ),
          ),
        ]),
        roundedGroup(page, [
          choice(
            '归档分组',
            groupMode,
            const [
              ('cash', '按入账日期'),
              ('billDate', '按 AA 原账日期'),
              ('bill', '按 AA 账单'),
            ],
            (value) {
              groupMode = value;
              refresh();
            },
          ),
          choice(
            '账目名称',
            titleMode,
            const [('ledger', '备注优先'), ('bill', 'AA 账单名称'), ('flow', '收付款说明')],
            (value) {
              titleMode = value;
              refresh();
            },
          ),
          choice(
            '日期说明',
            dateMode,
            const [
              ('none', '隐藏日期说明'),
              ('cash', '显示入账日期'),
              ('bill', '显示 AA 原账日期'),
              ('both', '显示两种日期'),
            ],
            (value) {
              dateMode = value;
              refresh();
            },
          ),
          choice(
            '来源文字',
            showOrigin ? 'yes' : 'no',
            const [('yes', '显示'), ('no', '隐藏')],
            (value) {
              showOrigin = value == 'yes';
              refresh();
            },
          ),
        ]),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: rowSubtitle('归档分组仅用于账本浏览，统计按实际入账日期计算。'),
        ),
      ],
    ),
    save: () => session.mutate('setting', {
      'kind': 'aaDisplay',
      'titleMode': titleMode,
      'dateMode': dateMode,
      'groupMode': groupMode,
      'showOrigin': showOrigin,
    }),
  );
}

class _AaArchivePreview extends StatelessWidget {
  const _AaArchivePreview({required this.display});
  final AaDisplay display;
  static const _entries = [
    {
      'id': 3,
      'type': 'income',
      'note': '小林回款',
      'date': '2026-12-10',
      'cents': 3800,
      'aaSettlement': 31,
    },
    {
      'id': 2,
      'type': 'expense',
      'note': '午餐',
      'date': '2026-12-10',
      'cents': 2200,
    },
    {
      'id': 1,
      'type': 'expense',
      'note': '聚餐垫付',
      'date': '2026-12-08',
      'cents': 7600,
      'aaAdvance': 21,
    },
  ];

  static AaOrigin? _origin(Record row) {
    if (row['aaSettlement'] == null && row['aaAdvance'] == null) return null;
    final refund = row['aaSettlement'] != null;
    return (
      label: refund ? 'AA 结清' : 'AA 垫付',
      title: refund ? '收到小林结清' : '周末聚餐',
      group: '周末聚餐',
      billTitle: '周末聚餐',
      billDate: '2026-12-08',
      singleId: 10,
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('aa-archive-preview'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final group in display.archiveGroups(_entries, _origin)) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 4),
          child: rowSubtitle(group.title, maxLines: 1),
        ),
        for (final row in group.rows)
          RowLine(show: row != group.rows.first, child: _row(context, row)),
      ],
    ],
  );

  Widget _row(BuildContext context, Record row) {
    final origin = _origin(row);
    final note = row['note'] as String;
    final income = row['type'] == 'income';
    final cents = row['cents'] as int;
    return rowAction(
      title: origin == null ? note : display.titleFor(origin, row, note),
      subtitle: origin == null ? null : display.subtitleFor(origin, row),
      leading: GlyphIcon(
        origin == null ? LedgerIcons.category('e0') : LedgerIcons.aa,
        size: 17,
      ),
      trailing: Text(
        income ? '+${moneyText(cents)}' : moneyText(-cents),
        style: TextStyle(color: amountColor(context, row['type'] as String)),
      ),
    );
  }
}

class _SettingsDetail extends StatelessWidget {
  const _SettingsDetail({required this.session, required this.kind});
  final LedgerSession session;
  final String kind;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Ledger?>(
    valueListenable: session,
    builder: (context, ledger, _) {
      if (ledger == null)
        return DetailPage(title: _labels[kind]!.$1, children: const []);
      final canAdd = [
        'accounts',
        'categories',
        'entryPresets',
        'schedules',
      ].contains(kind);
      final title = _labels[kind]!.$1;
      Widget item(Record row) => swipeRemove(
        context,
        key: ValueKey((kind, row['id'])),
        remove: () => removeWithUndo(context, session, 'removeSetting', {
          'kind': kind,
          'id': row['id'],
        }, '已删除'),
        child: rowAction(
          title: (row['name'] ?? row['title']) as String,
          leading: switch (kind) {
            'accounts' => accountIcon(row['id'] as String),
            'categories' => GlyphIcon(
              LedgerIcons.category(row['id'] as String),
            ),
            _ => GlyphIcon(_labels[kind]!.$2),
          },
          subtitle: kind == 'schedules'
              ? '每月 ${row['day']} 日 · ${row['enabled'] == true ? typeNames[row['type']] : '已暂停'}'
              : null,
          trailing: switch (kind) {
            'accounts' => amountTextWidget(
              context,
              ledger.balance(row['id'] as String),
              type: ledger.balance(row['id'] as String) < 0 ? 'expense' : null,
            ),
            'schedules' when row['enabled'] == true => amountTextWidget(
              context,
              row['cents'] as int,
              type: row['type'] as String?,
            ),
            _ => null,
          },
          onTap: () => _editSetting(context, session, kind, row),
        ),
      );
      final body = switch (kind) {
        'budget' => [
          roundedGroup(context, [
            _budgetRow(
              context,
              '总月预算',
              null,
              ledger.book['budget'] as int? ?? 0,
            ),
          ]),
          const SizedBox(height: 16),
          section(context, '分类月预算', [
            for (final row
                in ledger
                    .rows('categories')
                    .where((row) => row['type'] == 'expense'))
              _budgetRow(
                context,
                row['name'] as String,
                row['id'] as String,
                (ledger.book['cbudget'] as Record?)?[row['id']] as int? ?? 0,
              ),
          ]),
        ],
        'categories' => [
          for (final (type, label) in _entryTypes.take(2))
            section(context, label, [
              for (final row
                  in ledger.rows(kind).where((row) => row['type'] == type))
                item(row),
            ]),
        ],
        'backup' => [_BackupSettings(session: session)],
        'entryPresets' => [
          roundedGroup(context, [
            rowAction(
              title: '录入默认值',
              leading: const GlyphIcon(
                LedgerIcons.settings,
                size: _settingIconSize,
              ),
              onTap: () => _editEntryDefaults(context, session, ledger),
            ),
          ]),
          const SizedBox(height: 16),
          section(context, '综合预设', [
            if (ledger.rows(kind).isEmpty) rowAction(title: '暂无综合预设'),
            for (final row in ledger.rows(kind)) item(row),
          ]),
        ],
        _ => [
          roundedGroup(context, [
            if (ledger.rows(kind).isEmpty) rowAction(title: '暂无$title'),
            for (final row in ledger.rows(kind)) item(row),
          ]),
          if (kind == 'schedules' && ledger.rows(kind).isNotEmpty)
            prism.TextButton(
              onPressed: () async {
                try {
                  final result = await session.mutate('load');
                  if (context.mounted)
                    notice(context, result?.changed == true ? '已补记' : '没有到期账目');
                } catch (error) {
                  if (context.mounted)
                    notice(context, errorText(error), error: true);
                }
              },
              child: const Text('补记到期账目'),
            ),
        ],
      };
      return DetailPage(
        title: title,
        children: body,
        action: !canAdd
            ? null
            : prism.IconButtonData(
                glyph: plusGlyph,
                tooltip: '添加$title',
                onPressed: () => _editSetting(context, session, kind),
              ),
      );
    },
  );

  Widget _budgetRow(
    BuildContext context,
    String title,
    String? id,
    int value,
  ) => rowAction(
    title: title,
    leading: id == null ? null : GlyphIcon(LedgerIcons.category(id)),
    trailing: Text(value == 0 ? '未设置' : moneyText(value)),
    onTap: () => _editSetting(context, session, kind, {
      'id': id,
      'name': title,
      'cents': value,
    }),
  );
}

void _editEntryDefaults(
  BuildContext context,
  LedgerSession session,
  Ledger ledger,
) {
  final defaults = ledger.book['entryDefaults'] as Record? ?? const {};
  var type = defaults['type'] as String? ?? 'expense';
  var account = defaults['account'] as String? ?? '';
  var category = defaults['category'] as String? ?? '';
  showEditor(
    context,
    title: '录入默认值',
    fields: (page, update) => roundedGroup(page, [
      choice('默认类型', type, _entryTypes, (value) {
        if (value == type) return;
        type = value;
        category = '';
        update();
      }, glyph: LedgerIcons.transfer),
      choice(
        '默认账户',
        account,
        [
          ('', '自动'),
          for (final entry in ledger.names('accounts').entries)
            (entry.key, entry.value),
        ],
        (value) {
          account = value;
          update();
        },
        glyph: LedgerIcons.card,
        optionGlyph: accountGlyph,
      ),
      if (type != 'transfer')
        choice(
          '默认分类',
          category,
          [
            ('', '自动'),
            for (final row
                in ledger
                    .rows('categories')
                    .where((row) => row['type'] == type))
              (row['id'] as String, row['name'] as String),
          ],
          (value) {
            category = value;
            update();
          },
          glyph: LedgerIcons.grid,
          optionGlyph: LedgerIcons.category,
        ),
    ]),
    save: () => session.mutate('setting', {
      'kind': 'entryDefaults',
      'type': type,
      'account': account,
      'category': category,
    }),
  );
}

void _editSetting(
  BuildContext context,
  LedgerSession session,
  String kind, [
  Record? row,
]) {
  final ledger = session.value!;
  final editing = row?['id'] != null;
  final accountChoices = ledger
      .names('accounts')
      .entries
      .map((item) => (item.key, item.value))
      .toList();
  var type = row?['type'] as String? ?? 'expense';
  var account =
      row?['account'] as String? ?? accountChoices.firstOrNull?.$1 ?? '';
  var target = row?['to'] as String? ?? '';
  var category = row?['category'] as String? ?? '';
  final name = TextEditingController(
    text: (row?['title'] ?? row?['name']) as String?,
  );
  final cents = row?['cents'] as int? ?? 0;
  final amount = TextEditingController(
    text: cents > 0 ? amountText(cents) : '',
  );
  final opening = TextEditingController(
    text: amountText(row?['opening'] as int? ?? 0).replaceFirst('−', '-'),
  );
  final day = TextEditingController(
    text: (row?['day'] ?? DateTime.now().day.clamp(1, 28)).toString(),
  );
  final note = TextEditingController(text: row?['note'] as String?);
  var enabled = row?['enabled'] != false;
  final isPreset = kind == 'entryPresets';
  final isTemplate = isPreset || kind == 'schedules';
  void normalize() {
    final categories = ledger
        .rows('categories')
        .where((item) => item['type'] == type);
    if (recordAt(categories, category) == null)
      category = categories.firstOrNull?['id'] as String? ?? '';
    if (target == account || !accountChoices.any((item) => item.$1 == target)) {
      target =
          accountChoices.where((item) => item.$1 != account).firstOrNull?.$1 ??
          '';
    }
  }

  normalize();
  final title = kind == 'budget'
      ? (row?['name'] as String? ?? '预算')
      : (editing ? '编辑' : '添加') + _labels[kind]!.$1;
  showEditor(
    context,
    title: title,
    fields: (_, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kind != 'budget') field('名称', name),
        if (kind == 'accounts') field('期初余额', opening, amount: true, limit: 13),
        if (kind == 'budget')
          field('金额（0 为关闭）', amount, amount: true, limit: 12),
        if (isTemplate)
          field(isPreset ? '金额（可留空）' : '金额', amount, amount: true, limit: 12),
        if (kind == 'categories' && !editing || isTemplate)
          choice(
            '类型',
            type,
            isPreset ? _entryTypes : _entryTypes.take(2).toList(),
            (value) {
              type = value;
              normalize();
              update();
            },
          ),
        if (isTemplate) ...[
          choice(type == 'transfer' ? '转出账户' : '账户', account, accountChoices, (
            value,
          ) {
            account = value;
            normalize();
            update();
          }, optionGlyph: accountGlyph),
          if (type == 'transfer')
            choice(
              '转入账户',
              target,
              accountChoices.where((item) => item.$1 != account).toList(),
              (value) {
                target = value;
                update();
              },
              optionGlyph: accountGlyph,
            )
          else
            choice(
              '分类',
              category,
              [
                for (final item
                    in ledger
                        .rows('categories')
                        .where((item) => item['type'] == type))
                  (item['id'] as String, item['name'] as String),
              ],
              (value) {
                category = value;
                update();
              },
              optionGlyph: LedgerIcons.category,
            ),
          if (!isPreset) ...[
            field('每月日期（1–28 日）', day, amount: true, limit: 2),
            rowAction(
              title: '启用方案',
              trailing: prism.Switch(
                value: enabled,
                onChanged: (value) {
                  enabled = value;
                  update();
                },
              ),
            ),
          ],
          field('备注', note, limit: 240),
        ],
      ],
    ),
    save: () {
      final values = {
        'kind': kind,
        'id': row?['id'],
        'name': name.text,
        'amount': amount.text,
        'opening': opening.text,
        'type': type,
        'account': account,
        'to': target,
        'category': category,
        'note': note.text,
        'enabled': enabled,
        'day': day.text,
      };
      return isPreset
          ? session.mutate('preset', {
              'id': row?['id'],
              'title': name.text,
              'draft': values,
            })
          : session.mutate('setting', values);
    },
    dispose: () {
      for (final controller in [name, amount, opening, day, note]) {
        controller.dispose();
      }
    },
  );
}

class _StatusForm extends StatefulWidget {
  const _StatusForm({required this.session, required this.ledger});
  final LedgerSession session;
  final Ledger ledger;
  @override
  State<_StatusForm> createState() => _StatusFormState();
}

class _StatusFormState extends State<_StatusForm> {
  Record get settings =>
      widget.ledger.book['headerStatus'] as Record? ?? const {};
  late String mode = settings['mode'] as String? ?? 'page';
  late String icon = settings['icon'] as String? ?? 'spark';
  late String textColor = settings['color'] as String? ?? 'auto';
  late final text = TextEditingController(text: settings['text'] as String?);
  var _saving = false;
  var _saved = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    if (mode == 'custom' && text.text.trim().isEmpty) {
      notice(context, '请输入状态文字', error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final result = await widget.session.mutate('setting', {
        'kind': 'status',
        'mode': mode,
        'icon': icon,
        'text': text.text,
        'color': textColor,
      });
      if (result == null) throw StateError('另一项账本操作正在进行');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = true;
      });
      notice(context, '已保存');
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (mounted) setState(() => _saved = false);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        notice(context, errorText(error), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final budget = mode == 'medal'
        ? BudgetStatus.forMonth(widget.ledger, DateTime.now())
        : null;
    final medalColor = budget == null
        ? null
        : budgetStandingColor(context, budget.standing);
    final count = widget.ledger
        .rows('entries')
        .where((entry) => (entry['date'] as String).startsWith(thisMonth))
        .length;
    final preview = switch (mode) {
      'custom' => text.text.trim().isEmpty ? '状态文字' : text.text.trim(),
      'medal' => budget!.standing.title,
      'hidden' => '',
      _ => '本月 · $count 笔账目',
    };
    return EditorPage(
      title: '顶栏状态',
      submit: _save,
      saving: _saving,
      saved: _saved,
      children: [
        section(context, '预览', [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              key: const ValueKey('header-status-preview'),
              height: 72,
              child: HeaderLabel(
                title: '账本',
                glyph: LedgerIcons.book,
                status: preview,
                statusGlyph: switch (mode) {
                  'custom' => statusIcons[icon],
                  'medal' when budget?.standing.level != null =>
                    LedgerIcons.medal,
                  'medal' => LedgerIcons.info,
                  _ => null,
                },
                statusColor: mode == 'custom'
                    ? statusTextColor(context, textColor)
                    : medalColor,
                statusGlyphColor: medalColor,
              ),
            ),
          ),
        ]),
        prism.SegmentedControl<String>(
          segments: _statusModes,
          value: mode,
          onChanged: (value) => setState(() => mode = value),
        ),
        if (budget != null) ...[
          const SizedBox(height: 18),
          section(context, '本月预算', [
            rowAction(
              title: '支出 / 总预算',
              trailing: Text(
                '${moneyText(budget.spent)} / ${budget.limit > 0 ? moneyText(budget.limit) : "未设置"}',
              ),
            ),
            rowAction(
              title: '本月进度',
              trailing: Text(
                '${budget.monthProgress}% · 支出 ${budget.expenseDays} 天',
              ),
            ),
          ]),
          section(
            context,
            '勋章等级',
            [
              for (final (standing, _) in _medalLevels)
                rowAction(
                  title: standing.title,
                  leading: GlyphIcon(
                    LedgerIcons.medal,
                    size: _settingIconSize,
                    color: budgetStandingColor(context, standing),
                  ),
                  trailing: budget.standing == standing
                      ? const GlyphIcon(LedgerIcons.check, size: 18)
                      : null,
                ),
            ],
            headingAction: prism.IconButton(
              tooltip: '勋章等级说明',
              style: const prism.ButtonStyle(fixedSize: Size.square(32)),
              icon: const GlyphIcon(LedgerIcons.alert, size: 18, fill: 0),
              onPressed: () => chooseAction<bool>(
                context,
                title: '勋章等级说明',
                detail: _medalLevels
                    .map((level) => '${level.$1.title}\n${level.$2}')
                    .join('\n\n'),
                actions: const [(true, '知道了')],
              ),
            ),
          ),
        ],
        if (mode == 'custom') ...[
          const SizedBox(height: 18),
          section(context, '状态文字', [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: prism.TextField(
                key: const ValueKey('status-text'),
                controller: text,
                maxLength: 28,
                buildCounter: (
                  _, {
                  required currentLength,
                  required isFocused,
                  maxLength,
                }) => null,
                onChanged: (_) => setState(() {}),
              ),
            ),
            choice(
              '状态图标',
              icon,
              _statusIcons,
              (value) => setState(() => icon = value),
              glyph: statusIcons[icon],
              optionGlyph: (value) => statusIcons[value]!,
            ),
            choice(
              '文字颜色',
              textColor,
              statusTextColors,
              (value) => setState(() => textColor = value),
            ),
          ]),
        ],
      ],
    );
  }
}

class _BackupSettings extends StatefulWidget {
  const _BackupSettings({required this.session});
  final LedgerSession session;
  @override
  State<_BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends State<_BackupSettings> {
  LedgerSession get session => widget.session;
  bool busy = false;

  Future<bool> _export() async {
    final result = await session.storage.request('exportBackup');
    final saved = await session.storage.writeBackup(result['data'] as String);
    if (saved != true) return false;
    await session.storage.request('exportedBackup');
    if (mounted) notice(context, '备份已导出');
    return true;
  }

  Future<void> _import() async {
    final content = await session.storage.readBackup();
    if (content == null || !mounted) return;
    var preview =
        (await session.storage.request('previewBackup', content))['data']
            as Record;
    if (!mounted) return;
    if (preview['canImport'] != true) {
      if (await confirm(context, '覆盖账本前需要备份', '先导出当前账本，再确认导入。', '导出当前账本') !=
              true ||
          !mounted)
        return;
      if (!await _export() || !mounted) return;
      preview =
          (await session.storage.request('previewBackup', content))['data']
              as Record;
      if (preview['canImport'] != true) throw StateError('账本已更新，请重新导出');
    }
    if (!mounted) return;
    final counts =
        '${preview['entries']} 笔账目 · ${preview['accounts']} 个账户\n'
        '${preview['aaEntries'] ?? 0} 笔 AA 账目 · ${preview['settled']} 条结清记录'
        '${(preview['groups'] as int? ?? 0) > 0 ? '\n${preview['groups']} 个历史账单组' : ''}';
    final overwrite = preview['overwrite'] == true;
    if (await confirm(
              context,
              '导入预览',
              overwrite ? '$counts\n\n此操作将覆盖当前账本。' : counts,
              overwrite ? '确认覆盖' : '导入',
              destructive: overwrite,
            ) !=
            true ||
        !mounted)
      return;
    final result = await session.mutate('importBackup');
    if (mounted && result?.changed == true) notice(context, '备份已导入');
  }

  Future<void> _perform(Future<Object?> Function() operation) async {
    setState(() => busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted) notice(context, errorText(error), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => roundedGroup(context, [
    rowAction(
      title: '导入备份',
      leading: const GlyphIcon(LedgerIcons.income),
      onTap: busy ? null : () => _perform(_import),
    ),
    rowAction(
      title: '导出备份',
      leading: const GlyphIcon(LedgerIcons.expense),
      onTap: busy ? null : () => _perform(_export),
    ),
  ]);
}
