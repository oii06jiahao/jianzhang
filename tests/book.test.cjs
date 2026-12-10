const { test } = require('node:test');
const assert = require('node:assert/strict');
const R = require('../shared/ledger/ledger-rules.js');
const H = require('../shared/ledger/book.js');

function storage() {
  let raw = '';
  return {
    fail: false,
    read: () => raw,
    write(value) {
      if (this.fail) return false;
      raw = value;
      return true;
    },
  };
}

function addSchedule(book, last = null) {
  book.schedules.push({ id: book.seq++, type: 'expense', title: '月租', day: 28, cents: 10001,
    account: 'cash', category: 'e3', enabled: true, last, note: '' });
}

test('status and presets round-trip in backups and validate their ledger references', () => {
  const store = H.createStore(storage());
  const preview = H.decodeBackup(JSON.stringify({ app: 'Jianzhang', format: 1, book: R.empty() }));
  assert.equal(preview.entryPresets, undefined);
  store.change(book => {
    book.headerStatus = { mode: 'custom', icon: 'moon', text: '认真记账' };
    book.entryPresets = [{ id: book.seq++, title: '午餐', type: 'expense', cents: 1800, account: 'wechat',
      to: '', category: 'e0', note: '工作日午餐' }];
  });
  const backup = H.decodeBackup(store.export());
  assert.deepEqual(backup.headerStatus, store.book.headerStatus);
  assert.deepEqual(backup.entryPresets, store.book.entryPresets);
  assert.equal(backup.entries.length, 0);
  assert.equal(R.valid({ ...backup, accounts: backup.accounts.filter(account => account.id !== 'wechat') }), false);
});

test('applying a preset keeps the date and leaves unspecified values in the draft', () => {
  const draft = { type: 'income', account: 'cash', category: 'i0', to: '', date: '2026-12-08', amount: '6', note: '随手记录' };
  const preset = { type: 'transfer', account: 'bank', to: 'cash', category: '', cents: 0, note: '' };
  assert.deepEqual(H.applyEntryPreset(draft, preset), { ...draft, type: 'transfer', account: 'bank', to: 'cash', category: '' });
  assert.equal(H.applyEntryPreset(draft, { ...preset, cents: 1650, note: '余额转存' }).amount, '16.50');
});

test('auto-post preserves the newest due date across years and invalidates prior undo', () => {
  const disk = storage();
  const store = H.createStore(disk);
  store.change(book => addSchedule(book));
  assert.equal(store.change(book => H.postSchedules(book, '2027-01-01')), true);
  assert.equal(store.book.entries[0].date, '2026-12-28');
  assert.equal(store.change(book => H.postSchedules(book, '2027-01-26')), false);
  store.change(book => { book.entries = []; }, { removable: true });
  assert.equal(store.canUndo, true);
  assert.equal(store.change(book => H.postSchedules(book, '2027-01-28')), true);
  assert.equal(store.book.entries[0].date, '2027-01-28');
  assert.equal(store.undo(), false);
  store.change(book => H.deleteSchedule(book, 1), { removable: true });
  assert.equal(store.book.entries[0].auto, undefined);
  assert.equal(store.book.entries[0].note, '月租');
  assert.equal(store.undo(), true);
  assert.equal(H.createStore(disk).book.entries[0].auto, 1);
});

test('imports old v1, keeps IDs and balances, and rejects repeated, stale and failed writes', async () => {
  const disk = storage();
  const store = H.createStore(disk);
  const old = R.empty();
  old.entries.push({ id: old.seq++, type: 'transfer', cents: 1, date: '2026-12-08',
    account: 'cash', to: 'bank', category: '', note: '' });
  delete old.schedules;
  delete old.cbudget;
  const raw = JSON.stringify({ app: 'FunLite', format: 1, entries: { ledger: JSON.stringify(old), other: 'ignore' } });
  const incoming = H.decodeBackup(raw);
  const hash = await H.fingerprint(incoming);
  disk.fail = true;
  assert.throws(() => store.import(incoming, hash, 0, -1), /保存失败/);
  assert.equal(store.pristine, true);
  assert.equal(store.hasImport(hash), false);
  disk.fail = false;
  assert.equal(store.import(incoming, hash, 0, -1), true);
  assert.equal(store.book.seq, 2);
  assert.equal(H.accountBalances(store.book).get('cash'), -1);
  assert.equal(H.accountBalances(store.book).get('bank'), 1);
  assert.equal(R.totals(store.book, '2026-12').net, 0);
  const reopened = H.createStore(disk);
  assert.equal(reopened.import(incoming, hash, 0, 0), false);
  assert.deepEqual(H.decodeBackup(reopened.export()), incoming);
  assert.throws(() => reopened.import(incoming, 'different', 0, -1), /先导出/);
  reopened.change(book => { book.budget = 100; });
  assert.throws(() => reopened.import(incoming, 'different', 0, 0), /已更新/);
  assert.throws(() => H.decodeBackup('{"app":"FunLite","format":1,"entries":{}}'), /没有记账数据/);
  assert.throws(() => H.decodeBackup(raw.replace('2026-12-08', '2026-12-99')), /校验失败/);
});

test('a failed save keeps the persisted ledger and valid undo available', () => {
  const disk = storage();
  const store = H.createStore(disk);
  store.change(book => { book.budget = 200; });
  store.change(book => { book.budget = 0; }, { removable: true });
  disk.fail = true;
  assert.throws(() => store.change(book => { book.budget = 999; }), /保存失败/);
  assert.equal(store.revision, 2);
  assert.equal(store.canUndo, true);
  assert.equal(H.createStore(disk).book.budget, 0);
  disk.fail = false;
  assert.equal(store.undo(), true);
  assert.equal(H.createStore(disk).book.budget, 200);
});
