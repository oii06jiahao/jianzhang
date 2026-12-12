const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { createHash } = require('node:crypto');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const Book = require('../shared/ledger/book.js');
const LedgerRules = require('../shared/ledger/ledger-rules.js');
const files = [
  'shared/ledger/ledger-rules.js',
  'shared/ledger/book.js',
  'pilot/android/app/src/main/assets/pilot-rules.js',
];
const root = path.join(__dirname, '..');

function openPilot() {
  let file = '';
  let failNext = false;
  let glass = 'ultra';
  let appearance = 'system';
  let entryPosition = '[1,1]';
  const context = vm.createContext({
    PilotNative: {
      read: () => file,
      write(previous, next) {
        if (failNext || previous !== file) {
          failNext = false;
          return false;
        }
        file = next;
        return true;
      },
      ready() {},
      fingerprint: value => createHash('sha256').update(value).digest('hex'),
      readGlass: () => glass,
      writeGlass: value => (glass = value, true),
      readAppearance: () => appearance,
      writeAppearance: value => (appearance = value, true),
      readEntryPosition: () => entryPosition,
      writeEntryPosition: value => (entryPosition = value, true),
    },
  });
  context.window = context;
  for (const name of files) {
    vm.runInContext(readFileSync(path.join(root, name), 'utf8'), context, { filename: name });
  }
  return {
    call: (...params) => JSON.parse(context.pilotLedger(...params)),
    legacy: () => Book.createStore({ read: () => file, write: value => (file = value, true) }),
    failSave: () => { failNext = true; },
  };
}

const draft = {
  amount: '19.03', date: '2026-12-09', type: 'expense',
  account: 'cash', category: 'e0', to: '', note: '午餐',
};

test('batch import is atomic, deduplicates across edits and backups, and can be undone', () => {
  const { call, legacy, failSave } = openPilot();
  const keyed = (importKey, extra = {}) => ({
    importKey: importKey.repeat(64), type: 'expense', cents: 1903, date: draft.date,
    account: 'wechat', category: 'e0', note: '午餐', ...extra,
  });
  const [one, two] = [keyed('a'), keyed('b', { account: 'alipay', note: '晚餐' })];
  const before = legacy().book;
  assert.match(call('importTransactions', [one, { ...two, account: 'removed' }]).error, /账户/);
  assert.match(call('importTransactions', [one, one]).error, /重复/);
  assert.deepEqual(legacy().book, before);
  failSave();
  assert.match(call('importTransactions', [one, two]).error, /保存失败/);
  assert.deepEqual(legacy().book, before);

  const posted = call('importTransactions', [one, two]);
  assert.equal(posted.changed, true);
  assert.deepEqual(posted.book.entries.map(row => row.importKey), [one.importKey, two.importKey]);
  assert.deepEqual(call('undo', posted.undoToken).book, before);
  const again = call('importTransactions', [one]).book;
  const edit = { ...draft, account: 'bank', note: '新的备注' };
  const updated = call('save', { draft: edit, id: again.entries[0].id }).book;
  assert.equal(updated.entries[0].importKey, one.importKey);
  assert.match(call('importTransactions', [two, one]).error, /重复/);
  assert.deepEqual(legacy().book, updated);

  const incoming = openPilot();
  const exported = legacy().export();
  assert.equal(incoming.call('previewBackup', exported).data.canImport, true);
  assert.equal(incoming.call('importBackup').book.entries[0].importKey, one.importKey);
  assert.match(incoming.call('importTransactions', [one]).error, /重复/);

  legacy().change(book => {
    book.schedules.push({ id: book.seq++, title: '月费', enabled: true, day: 1, type: 'expense',
      account: 'cash', category: 'e0', note: '', cents: 500, last: null });
    while (book.entries.length < 4999) {
      book.entries.push({ id: book.seq++, type: 'expense', cents: 1903,
        date: draft.date, account: 'cash', category: 'e0', note: '', to: '' });
    }
  });
  assert.match(call('importTransactions', [two, keyed('c')]).error, /还可导入 1 笔/);
  assert.equal(legacy().book.entries.length, 4999);
  assert.equal(call('importTransactions', [two]).book.entries.length, 5000);
  assert.equal(call('load').book.entries.length, 5000);
  assert.equal(legacy().book.schedules[0].last, null);
  const added = legacy().book.entries.at(-1);
  call('remove', added.id);
  assert.equal(call('load').book.entries.at(-1).auto, legacy().book.schedules[0].id);
});

test('glass preference accepts all three modes without writing the ledger', () => {
  const { call, legacy } = openPilot();
  assert.equal(call('getGlass').data, 'ultra');
  for (const mode of ['none', 'standard', 'ultra']) {
    assert.equal(call('setGlass', mode).data, mode);
    assert.equal(call('getGlass').data, mode);
  }
  assert.match(call('setGlass', 'unknown').error, /无效/);
  assert.equal(legacy().pristine, true);
});

test('appearance saves device modes independently of the ledger and glass quality', () => {
  const { call, legacy } = openPilot();
  assert.equal(call('getAppearance').data, 'system');
  for (const mode of ['dark', 'light', 'system']) {
    assert.equal(call('setAppearance', mode).data, mode);
    assert.equal(call('getAppearance').data, mode);
  }
  assert.match(call('setAppearance', 'unknown').error, /无效/);
  assert.equal(call('getAppearance').data, 'system');
  assert.equal(call('getGlass').data, 'ultra');
  assert.equal(legacy().pristine, true);
});

test('budget medal display mode survives reload and backup', () => {
  const { call, legacy } = openPilot();
  assert.equal(call('setting', { kind: 'status', mode: 'medal' }).changed, true);
  assert.deepEqual(call('load').book.headerStatus, { mode: 'medal' });
  assert.deepEqual(Book.decodeBackup(legacy().export()).headerStatus, { mode: 'medal' });
  assert.match(call('setting', { kind: 'status', mode: 'unknown' }).error, /无效/);
  assert.equal(call('setting', { kind: 'status', mode: 'page' }).changed, true);
  assert.equal(call('load').book.headerStatus, undefined);
});

test('custom header color is optional for old backups and restricted to the supported palette', () => {
  const { call, legacy } = openPilot();
  const status = { kind: 'status', mode: 'custom', icon: 'moon', text: '旅行中' };
  assert.equal(call('setting', status).book.headerStatus.color, undefined);
  assert.equal(call('setting', { ...status, color: 'teal' }).book.headerStatus.color, 'teal');
  assert.equal(Book.decodeBackup(legacy().export()).headerStatus.color, 'teal');
  assert.match(call('setting', { ...status, color: '#ff00ff' }).error, /文字颜色/);
  assert.equal(call('load').book.headerStatus.color, 'teal');
  assert.equal(call('setting', { ...status, color: 'auto' }).book.headerStatus.color, undefined);
});

test('pilot and legacy share existing data, validation, edit and undo', () => {
  const { call, legacy } = openPilot();
  const first = legacy();
  Book.saveEntry(first, draft);
  assert.equal(call('load').book.entries[0].cents, 1903);
  const edited = call('save', { id: 1, draft: { ...draft, amount: '20.01' } });
  assert.equal(edited.book.entries.length, 1);
  assert.equal(legacy().book.entries[0].cents, 2001);
  assert.match(call('save', { draft: { ...draft, date: '2026-02-30' } }).error, /日期/);
  assert.equal(call('remove', 1).book.entries.length, 0);
  assert.equal(call('undo').book.entries[0].note, '午餐');
});

test('pilot keeps the original file after a failed write and clears stale undo after legacy changes', () => {
  const { call, legacy, failSave } = openPilot();
  call('save', { draft });
  failSave();
  assert.match(call('save', { draft: { ...draft, note: '失败的写入' } }).error, /保存失败/);
  assert.equal(legacy().book.entries.length, 1);
  assert.equal(call('remove', 1).book.entries.length, 0);
  Book.saveEntry(legacy(), { ...draft, note: '旧界面录入' });
  const restored = call('undo');
  assert.equal(restored.changed, false);
  assert.deepEqual(restored.book.entries.map(item => item.note), ['旧界面录入']);
});

test('native group fees use the existing rounding, settlement and undo rules', () => {
  const { call, legacy } = openPilot();
  const created = call('group', { name: '周末', names: {}, additions: '小王\n小李' }).book.groups[0];
  const [alice, bob] = created.members.map(member => member.id);
  const fee = {
    group: created.id, title: '车费', date: '2026-12-09', amount: '10.01',
    payer: alice, mode: 'equal', included: [alice, bob], splitInputs: {},
  };
  assert.deepEqual(call('bill', fee).book.groups[0].bills[0].splits.map(row => row.cents), [501, 500]);
  const [payment] = call('groupSummary', created.id).data.pending;
  assert.deepEqual(payment, { from: bob, to: alice, cents: 500 });
  call('settle', { group: created.id, payment });
  assert.equal(call('groupSummary', created.id).data.pending.length, 0);
  const beforeEdit = call('load').book.groups[0];
  const edit = { id: created.id, name: '旅行', names: { [alice]: '小王', [bob]: '李同学' }, additions: ['小周'] };
  const edited = call('group', edit).book.groups[0];
  assert.deepEqual(edited.members.slice(0, 2), [
    { id: alice, name: '小王' }, { id: bob, name: '李同学' },
  ]);
  assert.equal(edited.members[2].name, '小周');
  assert.deepEqual(edited.bills, beforeEdit.bills);
  assert.deepEqual(edited.settled, beforeEdit.settled);
  assert.match(call('group', {
    ...edit, names: Object.fromEntries(edited.members.map(({ id, name }) => [id, name])), additions: [' 小周 '],
  }).error, /不能重复/);
  assert.deepEqual(call('load').book.groups[0], edited);
  call('removeGroup', created.id);
  assert.equal(legacy().book.groups.length, 0);
  assert.equal(call('undo').book.groups[0].settled[0].cents, 500);
});

test('native backup requires an export before replacing a nonempty book', () => {
  const { call, legacy } = openPilot();
  const incoming = openPilot();
  incoming.call('save', { draft: { ...draft, note: '来自备份' } });
  const backup = incoming.legacy().export();
  call('save', { draft });
  assert.equal(call('previewBackup', backup).data.canImport, false);
  assert.match(call('importBackup').error, /先导出/);
  call('exportBackup');
  call('exportedBackup');
  assert.equal(call('previewBackup', backup).data.canImport, true);
  assert.equal(call('importBackup').changed, true);
  assert.equal(legacy().book.entries[0].note, '来自备份');
  assert.match(call('previewBackup', backup).error, /已导入/);
});

test('personal AA settlements post one cash flow, and cancellation and undo move both together', () => {
  const { call, failSave, legacy } = openPilot();
  const group = call('group', { name: '旅行', names: {}, additions: ['本人', '同伴', '临时'], self: { addition: 0 } }).book.groups[0];
  const [me, friend, spare] = group.members.map(row => row.id);
  assert.equal(group.selfId, me);
  const names = Object.fromEntries(group.members.map(({ id, name }) => [id, name]));
  for (const [payer, type] of [[friend, 'expense'], [me, 'income']]) {
    call('bill', { group: group.id, title: '车费', date: draft.date, amount: '20', payer,
      mode: 'equal', included: [me, friend], splitInputs: {}, advanceAccount: 'bank' });
    const summary = call('groupSummary', group.id).data;
    const args = { group: group.id, payment: summary.pending[0], account: 'bank', version: summary.version };
    const before = call('load').book.entries.length;
    failSave();
    assert.match(call('settle', args).error, /保存失败/);
    assert.equal(call('load').book.entries.length, before);
    const posted = call('settle', args).book;
    const entry = posted.entries.at(-1);
    assert.equal(entry.type, type);
    assert.equal(entry.cents, 1000);
    assert.equal(entry.account, 'bank');
    assert.equal(entry.aaSettlement, posted.groups[0].settled.at(-1).id);
    assert.match(call('settle', args).error, /已变化/);
    assert.match(call('remove', entry.id).error, /AA 账单/);
    assert.match(call('save', { id: entry.id, draft: { ...entry, amount: '11' } }).error, /由原记录决定/);
    assert.equal(call('save', { id: entry.id, draft: { ...entry, amount: '10', account: 'cash' } }).book.entries.at(-1).aaSettlement, entry.aaSettlement);
    assert.equal(call('removeGroupItem', { group: group.id, item: entry.aaSettlement, kind: 'settled' }).book.entries.length, before);
    assert.equal(call('groupSummary', group.id).data.pending.length, 1);
    assert.equal(call('undo').book.entries.at(-1).aaSettlement, entry.aaSettlement);
  }
  assert.match(call('group', { id: group.id, name: group.name, names, additions: [], removed: [friend] }).error, /有费用或结清记录/);
  const edited = call('group', { id: group.id, name: group.name, names, additions: [], removed: [spare], self: { id: friend } }).book;
  assert.equal(edited.groups[0].selfId, friend);
  assert.equal(edited.entries.filter(row => row.aaSettlement).length, 2);
  assert.equal(Book.decodeBackup(legacy().export()).entries.length, 3);
  assert.equal(call('removeGroup', group.id).book.entries.every(row => row.aaSettlement === undefined && row.aaAdvance === undefined), true);
  assert.equal(call('undo').book.entries.filter(row => row.aaSettlement).length, 2);
});

test('fee settlement uses the remaining group balance and keeps its receipt linked to the fee', () => {
  const { call, legacy } = openPilot();
  const { id: group, members } = call('group', {
    name: '旅行', names: {}, additions: ['本人', '同伴'], self: { addition: 0 },
  }).book.groups[0];
  const [me, friend] = members.map(row => row.id);
  const fee = (title, amount, payer) => ({
    group, title, amount, payer, date: draft.date, advanceAccount: 'bank',
    mode: 'equal', included: [me, friend], splitInputs: {},
  });
  const addFee = (...args) => call('bill', fee(...args)).book.groups[0].bills.at(-1).id;
  const old = addFee('火车', '20', friend);
  const aggregate = () => call('groupSummary', group).data;
  const quote = bill => call('billSettlement', { group, bill }).data;
  const earlier = aggregate();
  call('settle', { group, payment: earlier.pending[0], version: earlier.version, account: 'bank' });
  const lodging = addFee('住宿', '12', me);
  const meals = addFee('餐费', '30', me);
  const taxi = addFee('打车', '10', friend);
  assert.deepEqual(quote(old).pending, []);
  assert.deepEqual(quote(taxi).pending, []);
  assert.deepEqual(quote(lodging).pending, [{ from: friend, to: me, cents: 600 }]);
  const { pending: [payment], version } = quote(meals);
  assert.deepEqual(payment, { from: friend, to: me, cents: 1000 });
  const args = { group, billId: meals, payment, version, account: 'bank' };
  const posted = call('settle', args).book;
  const receipt = posted.groups[0].settled.at(-1);
  assert.equal(receipt.billId, meals);
  assert.equal(posted.entries.at(-1).aaSettlement, receipt.id);
  assert.equal(posted.entries.at(-1).type, 'income');
  assert.equal(posted.entries.at(-1).cents, 1000);
  assert.equal(Book.decodeBackup(legacy().export()).groups[0].settled.at(-1).billId, meals);
  assert.match(call('settle', args).error, /已变化/);
  assert.deepEqual(quote(meals).pending, []);
  assert.deepEqual(aggregate().pending, [{ from: friend, to: me, cents: 600 }]);
  assert.match(call('bill', { ...fee('餐费', '31', me), id: meals }).error, /先撤销/);
  assert.match(call('removeGroupItem', { group, item: meals, kind: 'bills' }).error, /先撤销/);
  const removed = call('removeGroupItem', { group, item: receipt.id, kind: 'settled' }).book;
  assert.ok(removed.entries.every(row => row.aaSettlement !== receipt.id));
  assert.deepEqual(quote(meals).pending, [payment]);
  call('undo');
  assert.deepEqual(quote(meals).pending, []);
});

test('standalone AA converts an expense once, snapshots people, and settles each bill independently', () => {
  const { call, legacy, failSave } = openPilot();
  const source = call('save', { draft }).book.entries[0];
  call('aaMember', { name: '小陈' });
  const second = call('aaMember', { name: '小林' }).book;
  const [me, friend] = second.aaMembers.map(row => row.id);
  call('aaSelf', me);
  const fields = { title: '晚餐', date: draft.date, amount: '20', mode: 'equal',
    included: [me, friend], splitInputs: {}, paymentInputs: { [me]: '', [friend]: '' },
    self: me, advanceAccount: 'cash', category: 'e0', note: '晚餐备注' };
  assert.match(call('aa', { ...fields, payer: friend, entryId: source.id }).error, /本人必须/);
  failSave();
  assert.match(call('aa', { ...fields, payer: me, entryId: source.id }).error, /保存失败/);
  assert.equal(call('load').book.entries[0].aaAdvance, undefined);
  const converted = call('aa', { ...fields, payer: me, entryId: source.id }).book;
  const [paid] = converted.aaEntries;
  const [bill] = paid.bills;
  assert.equal(converted.entries.length, 1);
  assert.equal(converted.entries[0].id, source.id);
  assert.equal(converted.entries[0].aaAdvance, bill.id);
  assert.equal(converted.entries[0].category, 'e0');
  assert.equal(converted.entries[0].note, '晚餐备注');
  assert.match(call('aa', { ...fields, payer: me, entryId: source.id }).error, /无法转为 AA/);
  const another = call('aa', { ...fields, title: '电影院', payer: friend }).book.aaEntries.at(-1);
  const quote = group => call('billSettlement', { group: group.id, bill: group.bills[0].id }).data;
  assert.deepEqual(quote(another).pending, [{ from: me, to: friend, cents: 1000 }]);
  const { version, pending: [payment] } = quote(paid);
  assert.deepEqual(payment, { from: friend, to: me, cents: 1000 });
  const args = { group: paid.id, billId: bill.id, payment, version, account: 'bank' };
  const settled = call('settle', args).book;
  const receipt = settled.aaEntries[0].settled[0];
  assert.equal(receipt.billId, bill.id);
  assert.equal(settled.entries.at(-1).aaSettlement, receipt.id);
  assert.equal(settled.entries.at(-1).type, 'income');
  assert.match(call('settle', args).error, /已变化/);
  assert.equal(quote(paid).pending.length, 0);
  assert.equal(quote(another).pending.length, 1);
  assert.match(call('removeAa', paid.id).error, /先撤销/);
  assert.equal(call('removeGroupItem', { group: paid.id, item: receipt.id, kind: 'settled' }).book.entries.length, 1);
  call('aaMember', { id: friend, name: '阿林' });
  call('removeAaMember', friend);
  assert.equal(Book.decodeBackup(legacy().export()).aaEntries[0].members[1].name, '小林');
  assert.equal(call('removeAa', paid.id).book.entries.length, 0);
  assert.equal(call('undo').book.entries[0].aaAdvance, bill.id);
});

test('opening or importing an old book migrates all AA fees and group-wide settlements atomically', () => {
  const { call, legacy, failSave } = openPilot();
  const group = call('group', { name: '旅行', names: {}, additions: ['我', 'A', 'B'],
    self: { addition: 0 } }).book.groups[0];
  const [self, a, b] = group.members.map(row => row.id);
  const expense = (title, amount, payer, included) =>
    call('bill', { group: group.id, title, amount, payer, included,
      mode: 'equal', splitInputs: {}, date: draft.date, advanceAccount: 'bank' });
  expense('房费', '120', self, [self, a, b]);
  const originalQuote = call('groupSummary', group.id).data;
  call('settle', { group: group.id, version: originalQuote.version, payment: originalQuote.pending[0], account: 'bank' });
  expense('车费', '60', a, [self, a]);
  const before = legacy().book;
  const oldBackup = legacy().export();
  const oldBalances = LedgerRules.balances(before.groups[0]).map(row => [row.id, row.balance]);
  failSave();
  assert.match(call('openBook').error, /保存失败/);
  assert.deepEqual(legacy().book, before);
  const upgraded = call('openBook').book;
  assert.deepEqual(upgraded.entries, before.entries);
  assert.deepEqual(upgraded.groups, []);
  assert.deepEqual(upgraded.aaEntries.flatMap(row => row.bills.map(bill => bill.id)),
    before.groups[0].bills.map(bill => bill.id));
  assert.equal(upgraded.aaSelfId, self);
  const carry = upgraded.aaEntries.find(row => row.bills.length === 0);
  assert.ok(carry);
  assert.deepEqual(carry.settled, before.groups[0].settled);
  const actual = new Map(oldBalances.map(([id]) => [id, 0]));
  for (const item of upgraded.aaEntries) {
    for (const row of LedgerRules.balances(item)) actual.set(row.id, actual.get(row.id) + row.balance);
  }
  assert.deepEqual([...actual], oldBalances);
  const { pending, settled } = call('aaMemberFlows', b).data;
  assert.equal(pending.reduce((sum, row) => sum + row.cents, 0), 4000);
  assert.deepEqual(settled, []);
  assert.ok(pending.some(row => row.to === a && row.entryId === carry.id));
  assert.equal(call('openBook').changed, false);
  const destination = openPilot();
  assert.ok(destination.call('previewBackup', oldBackup).data.canImport);
  assert.deepEqual(destination.call('importBackup').book, upgraded);
  const receipt = carry.settled[0];
  assert.equal(call('removeGroupItem', { group: carry.id, item: receipt.id, kind: 'settled' }).changed, true);
  assert.ok(legacy().book.entries.every(row => row.aaSettlement !== receipt.id));
  assert.deepEqual(call('undo').book, upgraded);
});

test('category expansion preserves customized names and runs once on existing books', () => {
  const { call, legacy } = openPilot();
  legacy().change(book => {
    delete book.categoryRevision;
    book.categories = book.categories.filter(row => !['e16', 'i9'].includes(row.id));
    book.categories.push({ id: 'custom', name: '服务', type: 'expense' });
  });
  const expanded = call('openBook').book;
  assert.equal(expanded.categories.filter(row => row.name === '服务').length, 1);
  assert.ok(expanded.categories.some(row => row.id === 'i9' && row.name === '退款'));
  call('removeSetting', { kind: 'categories', id: 'i9' });
  assert.ok(call('openBook').book.categories.every(row => row.id !== 'i9'));
});

test('AA category, amount progress and ledger display preferences preserve cash dates', () => {
  const { call, legacy } = openPilot();
  for (const name of ['我', '甲', '乙']) call('aaMember', { name });
  const [self, payer, other] = legacy().book.aaMembers.map(row => row.id);
  const fields = {
    title: '出行', date: draft.date, amount: '30', payer, included: [self, payer, other],
    mode: 'equal', splitInputs: {}, paymentInputs: {}, self, category: 'e12',
  };
  const added = call('aa', fields);
  const [aa] = added.book.aaEntries;
  const [bill] = aa.bills;
  assert.equal(bill.category, 'e12');
  assert.equal(added.book.entries.length, 0);
  assert.deepEqual(added.aaProgress[aa.id], { pending: 2000, settled: 0 });
  assert.match(call('removeSetting', { kind: 'categories', id: 'e12' }).error, /AA 账目/);
  assert.match(call('aa', { ...fields, group: aa.id, category: 'i0' }).error, /消费类型/);
  const { pending, version } = call('billSettlement', { group: aa.id, bill: bill.id }).data;
  assert.equal(call('aaMemberFlows', null).data.pending.length, 2);
  const args = { group: aa.id, billId: bill.id, payment: pending.find(row => row.from === self), version, account: 'bank' };
  const posted = call('settle', args);
  assert.equal(posted.book.entries[0].category, 'e12');
  assert.deepEqual(posted.aaProgress[aa.id], { pending: 1000, settled: 1000 });
  const actualEntries = posted.book.entries;
  const prefs = { titleMode: 'bill', dateMode: 'both', showOrigin: false };
  const preference = call('setting', { kind: 'aaDisplay', ...prefs });
  assert.deepEqual(preference.book.aaDisplay, prefs);
  assert.deepEqual(preference.book.entries, actualEntries);
  assert.deepEqual(Book.decodeBackup(legacy().export()).aaDisplay, prefs);
  const grouping = { ...prefs, groupMode: 'billDate' };
  assert.deepEqual(call('setting', { kind: 'aaDisplay', ...grouping }).book.aaDisplay, grouping);
  assert.deepEqual(Book.decodeBackup(legacy().export()).aaDisplay, grouping);
  assert.deepEqual(call('load').book.entries, actualEntries);
  assert.match(call('setting', { kind: 'aaDisplay', ...prefs, groupMode: 'invalid' }).error, /显示偏好/);
  assert.match(call('setting', { kind: 'aaDisplay', ...prefs, dateMode: 'invalid' }).error, /显示偏好/);
  const reopened = call('removeGroupItem', { group: aa.id, item: posted.book.aaEntries[0].settled[0].id, kind: 'settled' });
  assert.deepEqual(reopened.aaProgress[aa.id], { pending: 2000, settled: 0 });
  assert.deepEqual(call('undo').aaProgress[aa.id], { pending: 1000, settled: 1000 });
  const advance = call('aa', { ...fields, payer: self, advanceAccount: 'cash' }).book.entries.at(-1);
  const updated = call('save', { id: advance.id, draft: { ...advance, amount: '30', category: 'e1' } }).book;
  assert.equal(updated.aaEntries.at(-1).bills[0].category, 'e1');
});

test('only the personal payment posts, and edits and undo update the same advance entry', () => {
  const { call, failSave } = openPilot();
  const group = call('group', { name: '旅行', names: {}, additions: ['甲', '乙'], self: { addition: 0 } }).book.groups[0];
  const [me, friend] = group.members.map(row => row.id);
  const fee = { group: group.id, title: '车费', date: draft.date, amount: '20', payer: null,
    paymentInputs: { [me]: '12.50', [friend]: '7.50' }, mode: 'equal', included: [me, friend], splitInputs: {} };
  assert.match(call('bill', fee).error, /垫付的账户/);
  const withAccount = { ...fee, advanceAccount: 'bank' };
  failSave();
  assert.match(call('bill', withAccount).error, /保存失败/);
  assert.equal(call('load').book.entries.length, 0);
  const posted = call('bill', withAccount).book;
  const bill = posted.groups[0].bills[0];
  const [entry] = posted.entries;
  assert.equal(bill.advanceMember, me);
  assert.equal(entry.aaAdvance, bill.id);
  assert.equal(entry.cents, 1250);
  assert.equal(entry.account, 'bank');
  const removed = call('removeGroupItem', { group: group.id, item: bill.id, kind: 'bills' }).book;
  assert.equal(removed.entries.length, 0);
  assert.deepEqual(call('undo').book.entries, posted.entries);
  const updated = call('bill', { ...withAccount, id: bill.id, title: '车票', payer: me }).book;
  assert.equal(updated.entries.length, 1);
  assert.equal(updated.entries[0].id, entry.id);
  assert.equal(updated.entries[0].cents, 2000);
  assert.equal(updated.entries[0].note, '车票');
  assert.equal(call('bill', { ...withAccount, id: bill.id, payer: friend }).book.entries.length, 0);
});

test('setting the default AA member backfills their advances once using the selected accounts', () => {
  const { call, legacy, failSave } = openPilot();
  for (const name of ['我', '甲', '乙']) call('aaMember', { name });
  const [me, friend, other] = legacy().book.aaMembers.map(row => row.id);
  const fields = { title: '晚餐', date: draft.date, amount: '30', payer: null,
    included: [me, friend], mode: 'equal', splitInputs: {}, category: 'e0',
    paymentInputs: { [me]: '20', [friend]: '10' } };
  const mixed = call('aa', fields).book.aaEntries.at(-1);
  const ride = call('aa', { ...fields, title: '打车', date: '2026-12-10', payer: me }).book.aaEntries.at(-1);
  const noAdvance = call('aa', { ...fields, title: '车票', payer: friend }).book.aaEntries.at(-1);
  const otherIdentity = call('aa', { ...fields, title: '点心', payer: me, self: friend }).book.aaEntries.at(-1);
  const notPresent = call('aa', { ...fields, title: '午餐', payer: other,
    included: [friend, other] }).book.aaEntries.at(-1);
  const [mixedBill] = mixed.bills;
  const [rideBill] = ride.bills;
  const preview = call('aaAdvancePreview', { member: me }).data;
  assert.deepEqual(preview.rows.map(row => [row.id, row.cents]), [[mixedBill.id, 2000], [rideBill.id, 3000]]);
  assert.match(call('aaSelf', me).error, /确认/);
  const before = legacy().book;
  const args = { member: me, version: preview.version, accounts: { [mixedBill.id]: 'cash', [rideBill.id]: 'bank' } };
  assert.match(call('aaSelf', { ...args, accounts: { [mixedBill.id]: 'cash' } }).error, /垫付的账户/);
  assert.deepEqual(legacy().book, before);
  failSave();
  assert.match(call('aaSelf', args).error, /保存失败/);
  assert.deepEqual(legacy().book, before);

  const posted = call('aaSelf', args).book;
  assert.equal(posted.aaSelfId, me);
  assert.deepEqual(posted.entries.map(({ type, cents, date, account, category, note, aaAdvance }) =>
    [type, cents, date, account, category, note, aaAdvance]), [
    ['expense', 2000, draft.date, 'cash', 'e0', '晚餐', mixedBill.id],
    ['expense', 3000, '2026-12-10', 'bank', 'e0', '打车', rideBill.id],
  ]);
  assert.deepEqual(posted.aaEntries.map(row => [row.id, row.selfId]),
    [[mixed.id, me], [ride.id, me], [noAdvance.id, me], [otherIdentity.id, friend], [notPresent.id, undefined]]);
  assert.deepEqual(posted.aaEntries.slice(0, 2).map(row => row.bills[0].advanceMember), [me, me]);
  assert.deepEqual(call('aaAdvancePreview', { member: me }).data.rows, []);
  assert.equal(call('aaSelf', me).changed, false);
  assert.deepEqual(call('aaSelf', null).book.entries, posted.entries);
});

test('setting the identity on a single AA bill rejects stale previews and keeps old settlements', () => {
  const { call, legacy } = openPilot();
  for (const name of ['我', '朋友']) call('aaMember', { name });
  const [me, friend] = legacy().book.aaMembers.map(row => row.id);
  const fields = { title: '车费', date: draft.date, amount: '20', payer: me,
    included: [me, friend], mode: 'equal', splitInputs: {}, paymentInputs: {}, category: 'e0' };
  const { id, bills: [bill] } = call('aa', fields).book.aaEntries[0];
  const identity = { group: id, member: me };
  const { version: stale } = call('aaAdvancePreview', identity).data;
  call('aa', { ...fields, group: id, amount: '24' });
  assert.match(call('aaIdentity', { ...identity, version: stale, accounts: { [bill.id]: 'cash' } }).error, /已变化/);
  const quote = call('billSettlement', { group: id, bill: bill.id }).data;
  const settled = call('settle', { group: id, billId: bill.id, version: quote.version, payment: quote.pending[0] }).book;
  assert.deepEqual(settled.entries, []);
  const { version } = call('aaAdvancePreview', identity).data;
  const posted = call('aaIdentity', { ...identity, version, accounts: { [bill.id]: 'cash' } }).book;
  assert.equal(posted.aaSelfId, undefined);
  assert.equal(posted.aaEntries[0].selfId, me);
  assert.equal(posted.entries[0].cents, 2400);
  assert.equal(posted.entries[0].aaAdvance, bill.id);
  assert.deepEqual(posted.aaEntries[0].settled, settled.aaEntries[0].settled);
  assert.equal(call('aaIdentity', identity).changed, false);
  assert.match(call('aaIdentity', { group: id, member: friend }).error, /已设定本人/);
});

test('assigning the personal member on a legacy group leaves its fees for explicit backfill', () => {
  const { call } = openPilot();
  const group = call('group', { name: '旧账单', names: {}, additions: ['甲', '乙'] }).book.groups[0];
  const [me, friend] = group.members.map(row => row.id);
  const fee = { group: group.id, title: '车费', date: draft.date, amount: '20', payer: me,
    mode: 'equal', included: [me, friend], splitInputs: {} };
  const old = call('bill', fee).book;
  const id = old.groups[0].bills[0].id;
  assert.equal(old.entries.length, 0);
  call('group', { id: group.id, name: group.name, names: { [me]: '甲', [friend]: '乙' }, additions: [], self: { id: me } });
  assert.equal(call('load').book.entries.length, 0);
  assert.match(call('bill', { ...fee, id }).error, /垫付的账户/);
  const args = { ...fee, id, advanceAccount: 'cash' };
  const posted = call('bill', args).book;
  assert.equal(posted.entries[0].aaAdvance, id);
  assert.equal(posted.entries[0].cents, 2000);
  assert.equal(call('bill', args).book.entries.length, 1);
});

test('entry defaults are independent of composite presets and invalid references cannot replace them', () => {
  const { call, legacy } = openPilot();
  const saved = call('preset', { title: '午餐', draft }).book.entryPresets;
  const setting = { kind: 'entryDefaults', type: 'income', account: 'bank', category: 'i0' };
  const updated = call('setting', setting).book;
  assert.deepEqual(updated.entryDefaults, { type: 'income', account: 'bank', category: 'i0' });
  assert.deepEqual(updated.entryPresets, saved);
  assert.match(call('setting', { ...setting, category: 'e0' }).error, /匹配/);
  assert.deepEqual(Book.decodeBackup(legacy().export()).entryDefaults, updated.entryDefaults);
  assert.equal(call('removeSetting', { kind: 'accounts', id: 'bank' }).book.entryDefaults.account, '');
  assert.equal(call('removeSetting', { kind: 'categories', id: 'i0' }).book.entryDefaults.category, '');
});

test('floating entry position is a device preference and stays in bounds', () => {
  const { call, legacy } = openPilot();
  assert.deepEqual(call('getEntryPosition').data, [1, 1]);
  assert.deepEqual(call('setEntryPosition', [.2, .7]).data, [.2, .7]);
  assert.match(call('setEntryPosition', [-.1, 2]).error, /无效/);
  assert.deepEqual(call('getEntryPosition').data, [.2, .7]);
  assert.equal(legacy().pristine, true);
});
