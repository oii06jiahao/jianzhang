import test from 'node:test';
import assert from 'node:assert/strict';
import rules from '../shared/ledger/ledger-rules.js';

test('new books seed 22 expense and 11 income categories', () => {
  const book = rules.empty();
  const expense = book.categories.filter(category => category.type === 'expense');
  const income = book.categories.filter(category => category.type === 'income');
  assert.equal(expense.length, 22);
  assert.equal(income.length, 11);
  assert.deepEqual(
    expense.map(category => category.name),
    ['餐饮', '交通', '购物', '居住', '娱乐', '医疗健康',
      '日用百货', '服饰美容', '通讯网络', '教育学习', '人情往来',
      '旅行出游', '运动健身', '数码电器', '宠物', '其他支出',
      '服务', '生活缴费', '保险', '公益', '发红包', '款项退还'],
  );
  assert.deepEqual(
    income.map(category => category.name),
    ['工资', '奖金', '兼职', '理财收益', '红包礼金', '其他收入',
      '生意', '收转账', '商家转账', '退款', '人情收入'],
  );
});

test('money validates integer cents, amount bounds and real calendar dates', () => {
  for (const [value, cents] of [['0.10', 10], ['0.20', 20], ['999999999.99', 99999999999], ['0', 0]]) {
    assert.equal(rules.money(value), cents);
  }
  for (const value of ['1.001', '1e3', 'NaN', '-2', '1,200', '1000000000']) {
    assert.equal(rules.money(value), null);
  }
  assert.equal(rules.money('-12.34', true), -1234);
  assert.equal(rules.date('2026-02-31'), false);
});

test('all four splits conserve cents and award equal remainders in member order', () => {
  const cents = rows => rows.map(row => row.cents);
  assert.deepEqual(cents(rules.split(10000, ['a', 'b', 'c'])), [3334, 3333, 3333]);
  assert.deepEqual(cents(rules.split(1, ['a', 'b', 'c'])), [1, 0, 0]);
  assert.deepEqual(cents(rules.split(101, ['a', 'b'], 'shares', {a: '1', b: '2'})), [34, 67]);
  assert.deepEqual(cents(rules.split(999, ['a', 'b'], 'percent', {a: '25', b: '75'})), [250, 749]);
  assert.deepEqual(cents(rules.split(100, ['a', 'b'], 'exact', {a: '0.20', b: '0.80'})), [20, 80]);
  const large = rules.split(99999999999, ['a', 'b'], 'shares', {a: '999999999.99', b: '999999999.98'});
  assert.equal(cents(large).reduce((sum, value) => sum + value, 0), 99999999999);
  assert.throws(() => rules.split(100, ['a', 'b'], 'exact', {a: '0.5', b: '0.4'}));
  assert.throws(() => rules.split(100, ['a', 'b'], 'percent', {a: '40', b: '50'}));
});

test('old v1 books preserve totals and settlement balances without optional fields', () => {
  const {schedules, cbudget, ...book} = rules.empty();
  const date = '2026-12-01';
  const members = [{id: 'a', name: '甲'}, {id: 'b', name: '乙'}];
  book.seq = 6;
  book.entries = [
    {id: 1, type: 'income', account: 'cash', category: 'i0', cents: 12000, date, note: ''},
    {id: 2, type: 'expense', account: 'cash', category: 'e0', cents: 3000, date, note: ''},
    {id: 3, type: 'transfer', account: 'cash', to: 'bank', cents: 2000, date, note: ''},
  ];
  const bill = {
    id: 5, title: '午饭', date, total: 3001, mode: 'equal', inputs: {},
    payments: [{member: 'a', cents: 3001}],
    splits: [{member: 'a', cents: 1501}, {member: 'b', cents: 1500}],
  };
  const group = {id: 4, name: '周末', members, bills: [bill], settled: []};
  book.groups = [group];

  assert.equal(rules.valid(book), true);
  assert.deepEqual(rules.totals(book, '2026-12'), {income: 12000, expense: 3000, net: 9000, count: 3});
  assert.deepEqual(rules.settlements(group), [{from: 'b', to: 'a', cents: 1500}]);
  book.seq++;
  group.settled.push({id: 6, from: 'b', to: 'a', cents: 1500, date});
  assert.equal(rules.valid(book), true);
  assert.deepEqual(rules.settlements(group), []);
  bill.splits[0].cents++;
  assert.equal(rules.valid(book), false);
});

