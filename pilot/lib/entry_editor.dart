import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'account_icons.dart';
import 'ledger.dart';
import 'ledger_icons.dart';
import 'page_ui.dart';

const _typeGlyphs = {
  'expense': LedgerIcons.expense,
  'income': LedgerIcons.income,
  'transfer': LedgerIcons.transfer,
};

class EntryEditor extends StatefulWidget {
  const EntryEditor({
    super.key,
    required this.ledger,
    required this.storage,
    required this.entry,
    required this.initialDraft,
    required this.onDraft,
    required this.onUpdated,
  });

  final Ledger ledger;
  final LedgerStorage storage;
  final Record? entry;
  final Record? initialDraft;
  final ValueChanged<Record?> onDraft;
  final ValueChanged<Ledger> onUpdated;

  @override
  State<EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<EntryEditor> {
  late Ledger _ledger = widget.ledger;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _type, _accountId, _categoryId, _to, _day;
  final _choices = <String, (String, String, String)>{};
  bool _saving = false;
  bool _saved = false;
  String? _error;

  Iterable<Record> get _categories =>
      _ledger.rows('categories').where((row) => row['type'] == _type);
  Map<String, String> get _accounts => _ledger.names('accounts');
  bool get _isTransfer => _type == 'transfer';

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    final draft = widget.initialDraft ?? entry ?? const <String, dynamic>{};
    _type = draft['type'] as String? ?? 'expense';
    _accountId = draft['account'] as String? ?? '';
    _categoryId = draft['category'] as String? ?? '';
    _to = draft['to'] as String? ?? '';
    _day = draft['date'] as String? ?? today;
    _amount = TextEditingController(
      text:
          draft['amount'] as String? ??
          (entry == null ? '' : amountText(entry['cents'] as int)),
    );
    _note = TextEditingController(text: draft['note'] as String? ?? '');
    _normalize();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _normalize() {
    final accounts = _accounts;
    if (!accounts.containsKey(_accountId)) _accountId = accounts.keys.first;
    if (_isTransfer) {
      if (_to == _accountId || !accounts.containsKey(_to)) {
        _to = accounts.keys.where((id) => id != _accountId).firstOrNull ?? '';
      }
    } else if (!_categories.any((row) => row['id'] == _categoryId)) {
      _categoryId = _categories.firstOrNull?['id'] as String? ?? '';
    }
  }

  Record _draft() => {
    'type': _type,
    'account': _accountId,
    'category': _categoryId,
    'to': _to,
    'date': _day,
    'amount': _amount.text,
    'note': _note.text,
  };

  void _change(VoidCallback update) {
    setState(() {
      update();
      _normalize();
      _error = null;
    });
    widget.onDraft(_draft());
  }

  void _selectType(String type) {
    if (type == _type) return;
    _change(() {
      _choices[_type] = (_accountId, _categoryId, _to);
      final defaults = _choices[type] ?? (_accountId, '', '');
      _type = type;
      _accountId = defaults.$1;
      _categoryId = defaults.$2;
      _to = defaults.$3;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await widget.storage.call('save', {
        'draft': _draft(),
        'id': widget.entry?['id'],
      });
      if (!mounted) return;
      widget.onUpdated(updated);
      widget.onDraft(null);
      FocusScope.of(context).unfocus();
      setState(() => _saved = true);
      await Future<void>.delayed(const Duration(milliseconds: 460));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorText(error);
        });
      }
    }
  }

  Future<void> _selectDay() async {
    final date = await chooseDay(context, _day);
    if (mounted && date != null) _change(() => _day = date);
  }

  Widget _accountMenu({required bool target}) {
    final selected = target ? _to : _accountId;
    final label = target
        ? '转入账户'
        : _isTransfer
        ? '转出账户'
        : '账户';
    return choice(
      label,
      selected,
      _accounts.entries.map((entry) => (entry.key, entry.value)).toList(),
      (value) => _change(() {
        if (target) {
          if (value == _accountId) _accountId = _to;
          _to = value;
        } else {
          if (value == _to) _to = _accountId;
          _accountId = value;
        }
      }),
      glyph: accountGlyph(selected),
      optionGlyph: accountGlyph,
    );
  }

  Widget _categoryMenu() => choice(
    '分类',
    _categoryId,
    [
      for (final row in _categories)
        (row['id'] as String, row['name'] as String),
    ],
    (value) => _change(() => _categoryId = value),
    glyph: LedgerIcons.category(_categoryId),
    optionGlyph: LedgerIcons.category,
  );

  void _applyPreset(Record preset) {
    _change(() {
      _type = preset['type'] as String;
      _accountId = preset['account'] as String;
      _categoryId = preset['category'] as String;
      _to = preset['to'] as String;
      final cents = preset['cents'] as int;
      final note = preset['note'] as String;
      if (cents > 0) _amount.text = amountText(cents);
      if (note.isNotEmpty) _note.text = note;
    });
  }

  Future<void> _createPreset() async {
    FocusScope.of(context).unfocus();
    final name = TextEditingController();
    final draft = _draft();
    final saved = await showEditor(
      context,
      title: '存为习惯预设',
      fields: (_, _) => field('预设名称', name),
      save: () =>
          widget.storage.call('preset', {'title': name.text, 'draft': draft}),
      dispose: name.dispose,
    );
    if (mounted && saved is Ledger) {
      setState(() => _ledger = saved);
      widget.onUpdated(saved);
    }
  }

  Widget _presets() => optionMenu(
    tooltip: '习惯预设',
    glyph: LedgerIcons.preset,
    items: () => [
      for (final preset in _ledger.rows('entryPresets'))
        prism.PopupMenuItem(
          label: preset['title'] as String,
          glyph: LedgerIcons.preset,
          onPressed: () => _applyPreset(preset),
        ),
      prism.PopupMenuItem(
        label: '存为习惯预设',
        glyph: LedgerIcons.plus,
        onPressed: _createPreset,
      ),
    ],
  );

  Widget _amountType() => optionMenu(
    tooltip: '收支类型 · ${typeNames[_type]}',
    glyph: _typeGlyphs[_type]!,
    items: () => [
      for (final type in typeNames.entries)
        prism.PopupMenuItem(
          label: type.value,
          glyph: _typeGlyphs[type.key],
          checked: type.key == _type,
          onPressed: () => _selectType(type.key),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final color = prism.Theme.of(context).colorScheme;
    return EditorPage(
      title: widget.entry == null ? '记一笔' : '编辑账目',
      submit: _save,
      saving: _saving,
      saved: _saved,

      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: compactFormField(
                '备注',
                _note,
                key: const ValueKey('entry-note'),
                limit: 240,
                action: _presets(),
                onChanged: (_) => widget.onDraft(_draft()),
              ),
            ),
            Expanded(
              child: compactFormField(
                '金额',
                _amount,
                key: const ValueKey('entry-amount'),
                amount: true,
                action: _amountType(),
                onChanged: (_) => widget.onDraft(_draft()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        roundedGroup(context, [
          if (!_isTransfer) _categoryMenu(),
          _accountMenu(target: false),
          if (_isTransfer) _accountMenu(target: true),
          rowAction(
            title: '日期',
            leading: const GlyphIcon(LedgerIcons.calendar, size: 20),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Text(_day),
                const GlyphIcon(LedgerIcons.right, size: 13),
              ],
            ),
            onTap: _selectDay,
          ),
        ]),
        if (_error case final String error)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: color.error)),
            ),
          ),
      ],
    );
  }
}
