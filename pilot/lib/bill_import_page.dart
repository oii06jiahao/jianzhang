import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'account_icons.dart';
import 'bill_import_data.dart';
import 'ledger.dart';
import 'ledger_icons.dart';
import 'page_ui.dart';

class BillImportPage extends StatefulWidget {
  const BillImportPage({super.key, required this.session});
  final LedgerSession session;

  @override
  State<BillImportPage> createState() => _BillImportPageState();
}

class _BillImportPageState extends State<BillImportPage> {
  bool reading = false;

  Future<String?> _password(String? error) {
    final controller = TextEditingController();
    return showEditor(
      context,
      title: '解压账单',
      label: '解压',
      fields: (page, _) => Column(
        children: [
          if (error != null) rowSubtitle(error),
          prism.TextField(
            controller: controller,
            obscureText: true,
            decoration: const prism.InputDecoration(labelText: 'ZIP 解压密码'),
          ),
        ],
      ),
      save: () async {
        if (controller.text.isEmpty) throw StateError('请输入解压密码');
        return controller.text;
      },
      dispose: controller.dispose,
    ).then((value) => value as String?);
  }

  Future<BillRead?> _files(List<PlatformFile> files) async {
    final documents = <Map<Object?, Object?>>[];
    for (final file in files) {
      String? password;
      while (mounted) {
        try {
          final opened = await LedgerStorage.channel
              .invokeListMethod<Map<Object?, Object?>>('readBillFile', {
                'path': file.path,
                'password': password,
              });
          if (opened == null) throw StateError('无法读取账单文件');
          documents.addAll(opened);
          break;
        } on PlatformException catch (error) {
          if (error.code != 'zipPassword') rethrow;
          if (!mounted) return null;
          password = await _password(password == null ? null : error.message);
          if (password == null) return null;
        }
      }
    }
    return mounted ? compute(readBillDocuments, documents) : null;
  }

  Future<BillRead> _images(List<PlatformFile> files) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
    final rows = <BillCandidate>[];
    final seen = <String>{};
    var skipped = 0;
    try {
      for (final image in files) {
        if (!mounted) break;
        final path = image.path;
        if (path == null || image.size > 24 * 1024 * 1024) {
          skipped++;
          continue;
        }
        try {
          final hash = (await sha256.bind(File(path).openRead()).first)
              .toString();
          if (!seen.add(hash)) {
            skipped++;
            continue;
          }
          final text = await recognizer.processImage(
            InputImage.fromFilePath(path),
          );
          final recognized = readBillImage(
            billImageRows([
              for (final block in text.blocks)
                for (final line in block.lines)
                  (text: line.text, box: line.boundingBox),
            ]),
            hash,
          );
          if (recognized.isEmpty) skipped++;
          rows.addAll(recognized);
        } on PlatformException catch (error) {
          if (files.length == 1) {
            throw PlatformException(
              code: error.code,
              message: '无法识别这张图片，请试试清晰的 PNG 或 JPG 截图',
            );
          }
          skipped++;
        } on FileSystemException {
          skipped++;
        }
      }
    } finally {
      await recognizer.close();
    }
    return (rows: rows, skipped: skipped);
  }

  Future<void> _choose({required bool images}) async {
    if (reading) return;
    setState(() => reading = true);
    BillRead? result;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: images ? FileType.image : FileType.custom,
        allowedExtensions: images ? null : ['csv', 'xlsx', 'zip'],
        allowMultiple: images,
      );
      if (picked == null || !mounted) return;
      if (images && picked.count > 20) throw StateError('一次最多识别 20 张图片');
      result = images
          ? await _images(picked.files)
          : await _files(picked.files);
      if (!mounted || result == null) return;
      if (result.rows.isEmpty) {
        throw StateError(
          images
              ? '未找到可识别的金额，请使用包含金额和日期的账单截图'
              : '没有可入账的收支${result.skipped == 0 ? '' : '，已略过 ${result.skipped} 行'}',
        );
      }
    } catch (error) {
      if (mounted)
        notice(
          context,
          error is FormatException
              ? '无法解析账单。${error.message}'
              : errorText(error),
          error: true,
        );
      return;
    } finally {
      try {
        await FilePicker.platform.clearTemporaryFiles();
      } catch (_) {
        // The system may already have evicted the picker cache.
      }
      if (mounted) setState(() => reading = false);
    }
    if (!mounted) return;
    final banner = prism.BannerHost.maybeOf(context);
    final saved = await Navigator.of(context).push<(Ledger, int)>(
      editorRoute<(Ledger, int)>(
        context,
        (_) => _BillReview(
          session: widget.session,
          input: result!,
          images: images,
        ),
      ),
    );
    if (saved != null)
      noticeUndo(banner, widget.session, saved.$1, '已导入 ${saved.$2} 笔账目');
  }

  @override
  Widget build(BuildContext context) => DetailPage(
    title: '导入账目',
    children: [
      roundedGroup(context, [
        rowAction(
          title: '导入平台账单',
          subtitle: '微信支付、支付宝 · CSV、XLSX、ZIP',
          leading: const GlyphIcon(LedgerIcons.receipt, size: 22),
          onTap: reading ? null : () => _choose(images: false),
        ),
        rowAction(
          title: '识别账单截图',
          subtitle: '支持多选 · 在设备上识别',
          leading: const GlyphIcon(LedgerIcons.scan, size: 22),
          onTap: reading ? null : () => _choose(images: true),
        ),
      ]),
      if (reading) rowAction(title: '正在读取…'),
    ],
  );
}

typedef _Draft = ({
  String? type,
  String? date,
  String account,
  String category,
  String note,
  int cents,
});

class _ReviewRow {
  _ReviewRow(this.candidate, this.draft, {required this.possibleDuplicate});
  final BillCandidate candidate;
  final bool possibleDuplicate;
  _Draft draft;

  bool get ready =>
      draft.type != null &&
      draft.date != null &&
      draft.account.isNotEmpty &&
      draft.category.isNotEmpty;

  bool get canSelectInBulk =>
      ready && !possibleDuplicate && !candidate.refundRelated;

  Record get entry => {
    'importKey': candidate.key,
    'type': draft.type,
    'date': draft.date,
    'account': draft.account,
    'category': draft.category,
    'note': draft.note,
    'cents': draft.cents,
  };
}

class _BillReview extends StatefulWidget {
  const _BillReview({
    required this.session,
    required this.input,
    required this.images,
  });
  final LedgerSession session;
  final BillRead input;
  final bool images;

  @override
  State<_BillReview> createState() => _BillReviewState();
}

class _BillReviewState extends State<_BillReview> {
  late final Ledger ledger = widget.session.value!;
  late final accounts = ledger.names('accounts');
  final rows = <_ReviewRow>[];
  final selected = <String>{};
  int duplicates = 0;
  bool saving = false;
  bool saved = false;
  String? error;
  String batchAccount = '';

  int get room => billCapacity - ledger.rows('entries').length;

  List<(String, String)> _categories(String? type) => [
    for (final row in ledger.rows('categories'))
      if (row['type'] == type) (row['id'] as String, row['name'] as String),
  ];

  String _category(String? type, String hint) {
    final categories = _categories(type);
    final exact = categories.where((row) => row.$2 == hint).firstOrNull;
    if (exact != null) return exact.$1;
    final rules = type == 'income'
        ? const [
            ('退款', '退款'),
            ('红包', '收红包'),
            ('转账', '收转账'),
            ('工资', '工资'),
            ('奖金', '奖金'),
          ]
        : const [
            ('餐饮|美食|外卖', '餐饮'),
            ('交通|出行|打车', '交通'),
            ('医疗|医药', '医疗健康'),
            ('服装|服饰', '服饰美容'),
            ('日用|百货', '日用百货'),
            ('生活缴费|水电', '生活缴费'),
            ('教育|培训', '教育学习'),
            ('数码|电器', '数码电器'),
            ('旅行|旅游', '旅行出游'),
            ('红包', '发红包'),
            ('转账|人情', '人情往来'),
            ('购物', '购物'),
          ];
    for (final (pattern, name) in rules) {
      if (RegExp(pattern).hasMatch(hint)) {
        final match = categories.where((row) => row.$2 == name).firstOrNull;
        if (match != null) return match.$1;
      }
    }
    return categories.where((row) => row.$2.startsWith('其他')).firstOrNull?.$1 ??
        '';
  }

  String _account(BillCandidate row) {
    final hint = row.accountHint.replaceAll(RegExp(r'\s'), '');
    for (final account in accounts.entries) {
      if (hint.isNotEmpty &&
          account.value.replaceAll(RegExp(r'\s'), '') == hint)
        return account.key;
    }
    String? preferred;
    if (RegExp(r'银行|信用卡|储蓄卡|借记卡').hasMatch(hint)) {
      preferred = 'bank';
    } else if (RegExp(r'花呗|借呗|亲属卡|亲情卡|多渠道|组合支付').hasMatch(hint)) {
      return '';
    } else if (hint.isEmpty || RegExp(r'零钱|余额|支付宝|微信').hasMatch(hint)) {
      preferred = switch (row.source) {
        BillSource.wechat => 'wechat',
        BillSource.alipay => 'alipay',
        BillSource.image =>
          (ledger.book['entryDefaults'] as Record?)?['account'] as String?,
      };
    }
    return accounts.containsKey(preferred) ? preferred! : '';
  }

  String? _signature(Object? type, Object? date, Object? cents, String note) =>
      type == null || date == null || note.trim().isEmpty
      ? null
      : jsonEncode([type, date, cents, note.replaceAll(RegExp(r'\s'), '')]);

  @override
  void initState() {
    super.initState();
    final existing = ledger.rows('entries');
    final keys = existing
        .map((row) => row['importKey'])
        .whereType<String>()
        .toSet();
    final signatures = {
      for (final row in existing)
        _signature(
          row['type'],
          row['date'],
          row['cents'],
          row['note'] as String,
        ),
    }..remove(null);
    final sorted = widget.input.rows.indexed.toList()
      ..sort((a, b) {
        final byDate = (b.$2.date ?? '').compareTo(a.$2.date ?? '');
        return byDate == 0 ? a.$1.compareTo(b.$1) : byDate;
      });
    for (final (_, candidate) in sorted) {
      if (!keys.add(candidate.key)) {
        duplicates++;
        continue;
      }
      final signature = _signature(
        candidate.type,
        candidate.date,
        candidate.cents,
        candidate.note,
      );
      final possibleDuplicate = signature != null && !signatures.add(signature);
      final row = _ReviewRow(candidate, (
        type: candidate.type,
        date: candidate.date,
        cents: candidate.cents,
        note: candidate.note,
        account: _account(candidate),
        category: _category(candidate.type, candidate.categoryHint),
      ), possibleDuplicate: possibleDuplicate);
      rows.add(row);
      if (!widget.images && row.canSelectInBulk && selected.length < room) {
        selected.add(candidate.key);
      }
    }
  }

  Future<void> _edit(_ReviewRow row) async {
    var draft = row.draft;
    var type = draft.type ?? '';
    var date = draft.date;
    var account = draft.account;
    var category = draft.category;
    final amount = TextEditingController(text: amountText(draft.cents));
    final note = TextEditingController(text: draft.note);
    final edited = await showEditor(
      context,
      title: '核对账目',
      label: '完成',
      fields: (page, update) => Column(
        children: [
          field('金额', amount, amount: true),
          field('备注', note, limit: 240),
          roundedGroup(page, [
            choice('收支', type, const [('expense', '支出'), ('income', '收入')], (
              value,
            ) {
              if (type != value)
                category = _category(value, row.candidate.categoryHint);
              type = value;
              update();
            }),
            rowAction(
              title: '日期',
              subtitle: date ?? '请选择',
              onTap: () async {
                final result = await chooseDay(page, date ?? today);
                if (result != null && page.mounted) {
                  date = result;
                  update();
                }
              },
            ),
            choice(
              '账户',
              account,
              accounts.entries.map((item) => (item.key, item.value)).toList(),
              (value) {
                account = value;
                update();
              },
              optionGlyph: accountGlyph,
            ),
            choice('分类', category, _categories(type), (value) {
              category = value;
              update();
            }, optionGlyph: LedgerIcons.category),
          ]),
        ],
      ),
      save: () async {
        final cents = billCents(amount.text);
        if (cents == null) throw StateError('请输入有效金额，最多两位小数');
        if (type.isEmpty ||
            date == null ||
            account.isEmpty ||
            category.isEmpty) {
          throw StateError('请确认收支、日期、账户和分类');
        }
        return (
          type: type,
          date: date,
          account: account,
          category: category,
          cents: cents,
          note: note.text.trim(),
        );
      },
      dispose: () {
        amount.dispose();
        note.dispose();
      },
    ) as _Draft?;
    if (edited != null && mounted)
      setState(() {
        row.draft = edited;
        if (selected.length < room) selected.add(row.candidate.key);
        error = null;
      });
  }

  void _toggle(_ReviewRow row, bool checked) {
    if (checked && !row.ready) {
      _edit(row);
      return;
    }
    setState(() {
      if (!checked) {
        selected.remove(row.candidate.key);
      } else if (selected.length < room) {
        selected.add(row.candidate.key);
        error = null;
      } else {
        error = '已达账本容量，请减少勾选数量';
      }
    });
  }

  Future<void> _save() async {
    if (saving) return;
    if (selected.isEmpty) {
      setState(() => error = '请勾选要导入的账目');
      return;
    }
    final entries = rows
        .where((row) => selected.contains(row.candidate.key))
        .map((row) => row.entry)
        .toList();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final result = await widget.session.mutate('importTransactions', entries);
      if (result == null || !result.changed) throw StateError('账本暂时无法写入，请重试');
      if (!mounted) return;
      setState(() => saved = true);
      await Future<void>.delayed(const Duration(milliseconds: 460));
      if (mounted) Navigator.of(context).pop((result, entries.length));
    } catch (failure) {
      if (mounted)
        setState(() {
          saving = false;
          error = errorText(failure);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final skipped = widget.input.skipped;
    return EditorPage(
      title: widget.images ? '识别结果' : '导入预览',
      label: '导入 ${selected.length} 笔',
      saving: saving,
      saved: saved,
      submit: _save,
      children: [
        AbsorbPointer(
          absorbing: saving,
          child: section(context, '${rows.length} 笔待核对 · 剩余容量 $room 笔', [
            if (skipped > 0 || duplicates > 0)
              rowAction(
                title: [
                  if (skipped > 0)
                    (widget.images
                        ? '$skipped 张图片未识别或重复'
                        : '$skipped 行不计入收支或资料不足'),
                  if (duplicates > 0) '$duplicates 笔流水重复',
                ].join(' · '),
              ),
            if (error != null)
              rowAction(
                title: error!,
                leading: const GlyphIcon(LedgerIcons.alert),
              ),
            if (rows.isNotEmpty) ...[
              choice(
                '统一入账账户',
                batchAccount,
                accounts.entries.map((item) => (item.key, item.value)).toList(),
                (value) => setState(() {
                  batchAccount = value;
                  for (final row in rows) {
                    final draft = row.draft;
                    row.draft = (
                      type: draft.type,
                      date: draft.date,
                      cents: draft.cents,
                      note: draft.note,
                      category: draft.category,
                      account: value,
                    );
                  }
                }),
                optionGlyph: accountGlyph,
              ),
              rowAction(
                title: selected.isEmpty ? '勾选可入账条目' : '清空勾选',
                onTap: () => setState(() {
                  if (selected.isNotEmpty) {
                    selected.clear();
                  } else {
                    selected.addAll(
                      rows
                          .where((row) => row.canSelectInBulk)
                          .take(room)
                          .map((row) => row.candidate.key),
                    );
                  }
                  error = null;
                }),
              ),
            ],
          ]),
        ),
        for (final row in rows)
          AbsorbPointer(
            key: ValueKey(row.candidate.key),
            absorbing: saving,
            child: rowAction(
              title: row.draft.note.isEmpty
                  ? row.candidate.source.label
                  : row.draft.note,
              subtitle: [
                row.draft.date ?? '待确认日期',
                accounts[row.draft.account] ?? '待选账户',
                if (row.draft.type == null) '待确认收支',
                if (row.draft.category.isEmpty) '待选分类',
                if (row.possibleDuplicate) '疑似重复',
                if (row.candidate.refundRelated) '核对原支出与退款',
              ].join(' · '),
              leading: Semantics(
                label: '勾选账目',
                child: prism.Checkbox(
                  value: selected.contains(row.candidate.key),
                  onChanged: (value) => _toggle(row, value == true),
                ),
              ),
              trailing: amountTextWidget(
                context,
                row.draft.cents,
                type: row.draft.type,
              ),
              onTap: () => _edit(row),
            ),
          ),
      ],
    );
  }
}
