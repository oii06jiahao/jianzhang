import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import 'ledger.dart';

const billCapacity = 5000;

enum BillSource {
  wechat('微信支付'),
  alipay('支付宝'),
  image('截图');

  const BillSource(this.label);
  final String label;
}

class BillCandidate {
  const BillCandidate({
    required this.key,
    required this.source,
    required this.cents,
    required this.note,
    required this.date,
    required this.type,
    this.categoryHint = '',
    this.accountHint = '',
    this.refundRelated = false,
  });

  final String key;
  final BillSource source;
  final int cents;
  final String note;
  final String? date;
  final String? type;
  final String categoryHint;
  final String accountHint;
  final bool refundRelated;
}

typedef BillRead = ({List<BillCandidate> rows, int skipped});

String _hash(List<Object?> parts) =>
    sha256.convert(utf8.encode(jsonEncode(parts))).toString();

String _transactionKey(BillSource source, String type, String order) =>
    _hash([source.name, type, order]);

String _clean(String text) => text.replaceAll('\ufeff', '').trim();

String _cell(Object? value) => switch (value) {
  DateTimeCellValue() => value.asDateTimeLocal().toIso8601String(),
  DateCellValue() => value.asDateTimeLocal().toIso8601String(),
  DoubleCellValue() => value.value.toString(),
  FormulaCellValue() => '',
  _ => _clean(value?.toString() ?? ''),
};

final _ymd = RegExp(
  r'(?<!\d)(\d{4})\s*[-/年.]\s*(\d{1,2})\s*[-/月.]\s*(\d{1,2})(?!\d)',
);
final _md = RegExp(r'(?<!\d)(\d{1,2})\s*月\s*(\d{1,2})\s*日');
final _time = RegExp(r'(\d{1,2}):(\d{2})(?::(\d{2}))?');

String? _day(String year, String month, String day) {
  final y = int.parse(year), m = int.parse(month), d = int.parse(day);
  final date = DateTime.utc(y, m, d);
  return y >= 1900 && date.year == y && date.month == m && date.day == d
      ? dateKey(date)
      : null;
}

String? _date(String text, {String? year}) {
  final full = _ymd.firstMatch(text);
  if (full != null) return _day(full[1]!, full[2]!, full[3]!);
  final partial = _md.firstMatch(text);
  return year == null || partial == null
      ? null
      : _day(year, partial[1]!, partial[2]!);
}

int? billCents(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[￥¥,，\s元]'), '');
  if (!RegExp(r'^\d{1,9}(?:\.\d{1,2})?$').hasMatch(cleaned)) return null;
  final parts = cleaned.split('.');
  final cents =
      int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
  return cents > 0 ? cents : null;
}

String _note(Iterable<String> values) {
  final text = values
      .where((value) => value.isNotEmpty && value != '/')
      .toSet()
      .join(' · ');
  return String.fromCharCodes(text.runes.take(120));
}

BillRead readBillDocuments(List<Map<Object?, Object?>> documents) {
  final rows = <BillCandidate>[];
  var skipped = 0;
  var recognized = false;
  for (final document in documents) {
    final tables = switch (document) {
      {'csv': final String content} => [_csv(content)],
      {'xlsx': final Uint8List bytes} => Excel.decodeBytes(
        bytes,
      ).tables.values.map(_sheet),
      _ => throw const FormatException('无法识别账单文件'),
    };
    for (final table in tables) {
      final result = _parseTable(table);
      if (result == null) continue;
      recognized = true;
      rows.addAll(result.rows);
      skipped += result.skipped;
    }
  }
  if (!recognized) throw const FormatException('没有找到微信支付或支付宝个人对账账单的表头');
  return (rows: rows, skipped: skipped);
}

Iterable<List<String>> _sheet(Sheet sheet) sync* {
  if (sheet.maxRows > 25000 || sheet.maxColumns > 128) {
    throw const FormatException('工作表超出读取范围，请缩短导出账单的日期范围');
  }
  for (var index = 0; index < sheet.maxRows; index++) {
    yield sheet.row(index).map((cell) => _cell(cell?.value)).toList();
  }
}

Iterable<List<String>> _csv(String content) {
  final endOfLine = content.contains('\r\n') ? '\r\n' : '\n';
  return CsvToListConverter(
    eol: endOfLine,
    shouldParseNumbers: false,
  ).convert(content).map((row) => row.map(_cell).toList());
}

BillRead? _parseTable(Iterable<List<String>> table) {
  final cursor = table.iterator;
  while (cursor.moveNext()) {
    final header = cursor.current
        .map((cell) => cell.replaceAll(RegExp(r'[\s（）()]'), ''))
        .toList();
    int column(List<String> names) => header.indexWhere(names.contains);
    final timestamp = column(['交易时间', '交易创建时间', '付款时间']);
    final direction = column(['收/支', '收／支', '收支']);
    final amount = column(['金额', '金额元', '交易金额', '交易金额元']);
    final merchant = column(['交易对方']);
    final state = column(['交易状态', '当前状态']);
    final product = column(['商品说明', '商品', '商品名称']);
    final category = column(['交易分类', '交易类型']);
    final payer = column(['收/付款方式', '收／付款方式', '支付方式', '付款方式']);
    final order = column(['交易订单号', '交易单号', '支付宝交易号']);
    final remark = column(['备注']);
    if ([timestamp, direction, amount, merchant].contains(-1)) continue;
    final source =
        header.contains('商品说明') ||
            header.contains('交易订单号') ||
            header.contains('支付宝交易号') ||
            header.contains('交易创建时间') ||
            header.contains('交易分类')
        ? BillSource.alipay
        : BillSource.wechat;

    final rows = <BillCandidate>[];
    var skipped = 0;
    while (cursor.moveNext()) {
      final row = cursor.current;
      String get(int index) =>
          index < 0 || index >= row.length ? '' : row[index];
      final rawDate = get(timestamp);
      final date = _date(rawDate);
      final flow = get(direction);
      if (date == null && flow.isEmpty) continue;
      final type = switch (flow) {
        '收入' || '入账' => 'income',
        '支出' => 'expense',
        _ => null,
      };
      final status = get(state);
      final group = get(category);
      final refundRelated =
          ('$group $status').contains('退款') || get(product).startsWith('退款');
      final refund = type == 'income' && refundRelated;
      final cents = billCents(get(amount).replaceFirst(RegExp(r'^[+\-−]'), ''));
      if (date == null ||
          type == null ||
          cents == null ||
          RegExp(r'失败|关闭|取消|撤销|未支付|处理中|等待|待付款|未到账|已过期|已退回').hasMatch(status) ||
          RegExp(r'提现|充值|信用卡还款|余额宝|零钱通|理财赎回|理财申购|内部转账').hasMatch(group)) {
        skipped++;
        continue;
      }
      final counterparty = get(merchant);
      final item = get(product);
      final id = get(order).replaceFirst(RegExp(r'^[`\x27]'), '').trim();
      final time = _time.firstMatch(rawDate);
      final clock = time == null
          ? ''
          : '${time[1]!.padLeft(2, '0')}:${time[2]}:${time[3] ?? '00'}';
      rows.add(
        BillCandidate(
          key: id.isNotEmpty && id != '/' && id != '-'
              ? refund
                    ? _hash([source.name, 'refund', id, date, clock, cents])
                    : _transactionKey(source, type, id)
              : _hash([
                  source.name,
                  type,
                  date,
                  clock,
                  cents,
                  counterparty,
                  item,
                  get(payer),
                ]),
          source: source,
          cents: cents,
          date: date,
          type: type,
          note: _note([item, counterparty, get(remark)]),
          categoryHint: refund ? '退款' : group,
          accountHint: get(payer),
          refundRelated: refundRelated,
        ),
      );
    }
    return (rows: rows, skipped: skipped);
  }
  return null;
}

typedef BillTextLine = ({String text, Rect box});

List<String> billImageRows(Iterable<BillTextLine> lines) {
  final sorted = lines.toList()
    ..sort((a, b) => a.box.center.dy.compareTo(b.box.center.dy));
  final groups = <List<BillTextLine>>[];
  for (final line in sorted) {
    final previous = groups.lastOrNull?.first.box;
    if (previous != null &&
        (previous.center.dy - line.box.center.dy).abs() <=
            math.min(previous.height, line.box.height) * .5) {
      groups.last.add(line);
    } else {
      groups.add([line]);
    }
  }
  return groups.map((group) {
    group.sort((a, b) => a.box.left.compareTo(b.box.left));
    return group.map((line) => line.text).join('   ');
  }).toList();
}

final _imageAmount = RegExp(
  r'(?<![\d:/.-])(?:([+\-−])\s*[￥¥]?\s*|[￥¥]\s*([+\-−])?\s*|(?:实付|实际支付|支付金额|付款金额|交易金额|收款金额|退款金额)\s*[:：]?\s*[￥¥]?\s*)(\d{1,9}(?:[,，]\d{3})*(?:\.\d{1,2})?)(?![\d.:/\-年月日])',
);
final _bareAmount = RegExp(r'^\s*()()(\d{1,9}(?:\.\d{2}))\s*$');
final _summary = RegExp(
  r'合计|总计|本月支出|本月收入|月度账单|支出统计|收入统计|余额|优惠|原价|优惠券|未支付|已关闭|退款中|还款|提现|充值',
);
final _label = RegExp(
  r'^(交易对方|商户名称|收款方|付款方|商品说明|商品|交易时间|支付时间|付款时间|交易状态|支付方式|付款方式|交易单号|交易订单号|商户单号|订单号)\s*[:：]?\s*',
);

List<BillCandidate> readBillImage(List<String> lines, String fileHash) {
  final sourceText = lines.join('\n');
  final source = sourceText.contains('支付宝')
      ? BillSource.alipay
      : sourceText.contains('微信支付')
      ? BillSource.wechat
      : BillSource.image;
  final found = <({int index, RegExpMatch hit, int cents})>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_summary.hasMatch(line) ||
        RegExp(r'^(支出|收入)\s*[¥￥].*(支出|收入)').hasMatch(line))
      continue;
    final matches = _imageAmount.allMatches(line).toList();
    if (matches.length != 1) continue;
    final cents = billCents(matches.single[3]!);
    if (cents != null) found.add((index: i, hit: matches.single, cents: cents));
  }
  if (found.isEmpty &&
      RegExp(r'交易详情|账单详情|交易单号|支付成功|付款成功').hasMatch(sourceText) &&
      RegExp(r'交易时间|付款时间|支付时间').hasMatch(sourceText) &&
      !_summary.hasMatch(sourceText)) {
    final amounts = lines.indexed
        .where((row) => _bareAmount.hasMatch(row.$2))
        .toList();
    if (amounts.length == 1) {
      final hit = _bareAmount.firstMatch(amounts.single.$2)!;
      final cents = billCents(hit[3]!);
      if (cents != null)
        found.add((index: amounts.single.$1, hit: hit, cents: cents));
    }
  }
  final rows = <BillCandidate>[];
  String? year;
  for (var i = 0; i < found.length; i++) {
    final row = found[i];
    final start = i == 0 ? 0 : found[i - 1].index + 1;
    final end = i + 1 == found.length ? lines.length : found[i + 1].index;
    final before = lines.sublist(start, row.index);
    final after = lines.sublist(row.index + 1, end);
    for (final line in before) {
      final heading = RegExp(r'^(\d{4})\s*年\s*\d{1,2}\s*月\s*$')
          .firstMatch(line);
      year = heading?[1] ?? year;
    }
    final own = lines[row.index];
    final dates = [own, ...after, if (i == 0) ...before.reversed];
    final date = dates
        .map((text) => _date(text, year: year))
        .nonNulls
        .firstOrNull;
    if (date != null) year = date.substring(0, 4);
    final info = [own, if (found.length == 1) ...before, ...after].join('\n');
    final sign = row.hit[1] ?? row.hit[2];
    final type = sign == '+' || RegExp(r'收款金额|退款金额|已退款到账').hasMatch(info)
        ? 'income'
        : sign == '-' ||
              sign == '−' ||
              RegExp(r'实付|支付成功|付款成功|付款金额|付款方式').hasMatch(info)
        ? 'expense'
        : null;
    final inline = own.substring(0, row.hit.start).trim();
    final counterparty = RegExp(
      r'^(?:交易对方|商户名称|收款方|商品说明|商品)\s*[:：]?\s*(.+)$',
      multiLine: true,
    ).firstMatch(info)?[1];
    String? label(String value) =>
        value.isEmpty ||
            _label.hasMatch(value) ||
            _date(value, year: '2000') != null ||
            _summary.hasMatch(value) ||
            RegExp(r'^(支付成功|微信支付|支付宝|账单详情|交易详情|支出|收入)$').hasMatch(value) ||
            !RegExp(r'[\p{L}]', unicode: true).hasMatch(value)
        ? null
        : value;
    final note =
        counterparty ?? label(inline) ?? label(before.lastOrNull ?? '') ?? '';
    final order = RegExp(
      r'^(?:交易(?:订单号|单号)|支付宝交易号)\s*[:：]?\s*(\d{12,})\s*$',
      multiLine: true,
    ).firstMatch(info)?[1];
    final refundRelated = info.contains('退款');
    rows.add(
      BillCandidate(
        key:
            found.length == 1 &&
                order != null &&
                type != null &&
                !refundRelated &&
                source != BillSource.image
            ? _transactionKey(source, type, order)
            : _hash(['image', fileHash, row.index]),
        source: source,
        cents: row.cents,
        date: date,
        type: type,
        note: _note([note]),
        categoryHint: type == 'income' && info.contains('退款') ? '退款' : '',
        refundRelated: refundRelated,
      ),
    );
  }
  return rows;
}
