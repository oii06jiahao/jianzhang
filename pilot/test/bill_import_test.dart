import 'dart:typed_data';
import 'dart:ui';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang_pilot/bill_import_data.dart';

void main() {
  test('recognizes provider headers, CSV quoting and overlapping transaction ids', () {
    final first = readBillDocuments([
      {
        'csv':
            '\ufeff微信支付账单明细\r\n导出范围\r\n'
            '交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,备注\r\n'
            '2026-12-09 12:30:00,商户消费,小店,"午餐, 加饮料",支出,¥19.03,零钱,支付成功,119900001234567890,\r\n'
            '2026-12-09 14:00:00,零钱提现,银行,提现,/,10.00,零钱,成功,1199000099,\r\n'
            '2026-12-09 15:00:00,商户消费,小店,两杯咖啡,支出,30.00,零钱,支付失败,1199000012,\r\n',
      },
    ]);
    final second = readBillDocuments([
      {
        'csv':
            '交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态,交易订单号\n'
            '2026-12-09 12:30:00,餐饮美食,小店,退款,收入,19.03,余额,退款成功,119900001234567890\n',
      },
    ]);
    expect(first.rows.single.note, '午餐, 加饮料 · 小店');
    expect(first.rows.single.cents, 1903);
    expect(first.rows.single.date, '2026-12-09');
    expect(first.rows.single.source, BillSource.wechat);
    expect(first.skipped, 2);
    expect(second.rows.single.source, BillSource.alipay);
    expect(second.rows.single.type, 'income');
    expect(second.rows.single.categoryHint, '退款');
    expect(second.rows.single.refundRelated, isTrue);
    expect(second.rows.single.key, isNot(first.rows.single.key));

    final workbook = Excel.createExcel();
    workbook['Sheet1'].appendRow([TextCellValue('账单明细')]);
    workbook['Sheet1'].appendRow([
      for (final title in ['交易时间', '交易对方', '商品', '收/支', '金额', '交易单号'])
        TextCellValue(title),
    ]);
    workbook['Sheet1'].appendRow([
      DateTimeCellValue.fromDateTime(DateTime(2026, 12, 9, 12, 30)),
      TextCellValue('小店'),
      TextCellValue('午餐'),
      TextCellValue('支出'),
      const DoubleCellValue(19.03),
      TextCellValue('119900001234567890'),
    ]);
    final excel = readBillDocuments([
      {'xlsx': Uint8List.fromList(workbook.encode()!)},
    ]);
    expect(excel.rows.single.key, first.rows.single.key);
    expect(excel.rows.single.date, first.rows.single.date);
    expect(excel.rows.single.cents, 1903);
  });

  test('OCR combines screen columns, ignores summaries and preserves uncertain fields', () {
    final lines = billImageRows([
      (text: '2026年12月', box: const Rect.fromLTWH(10, 10, 120, 16)),
      (text: '本月支出 ¥260.00', box: const Rect.fromLTWH(10, 35, 140, 16)),
      (text: '-28.50', box: const Rect.fromLTWH(220, 60, 60, 16)),
      (text: '午餐', box: const Rect.fromLTWH(10, 61, 60, 16)),
      (text: '12月9日 11:00', box: const Rect.fromLTWH(10, 80, 130, 16)),
      (text: '退款   +12.00', box: const Rect.fromLTWH(10, 110, 135, 16)),
      (text: '12月8日 10:01', box: const Rect.fromLTWH(10, 130, 135, 16)),
    ]);
    final rows = readBillImage(lines, 'same-image');
    expect(rows.map((row) => row.note), ['午餐', '退款']);
    expect(rows.map((row) => row.cents), [2850, 1200]);
    expect(rows.map((row) => row.type), ['expense', 'income']);
    expect(rows.map((row) => row.date), ['2026-12-09', '2026-12-08']);
    expect(readBillImage(lines, 'same-image').first.key, rows.first.key);
    final incomplete = readBillImage([
      '交易详情',
      '金额 ¥19.03',
    ], 'another-image').single;
    expect(incomplete.type, isNull);
    expect(incomplete.date, isNull);
    final details = readBillImage([
      '支付宝',
      '交易详情',
      '19.03',
      '支付成功',
      '交易时间 2026-12-09 14:05:30',
    ], 'detail-image').single;
    expect(details.type, 'expense');
    expect(details.date, '2026-12-09');
  });
}
