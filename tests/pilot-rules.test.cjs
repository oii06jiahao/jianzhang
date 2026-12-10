const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { createHash } = require('node:crypto');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const Book = require('../shared/ledger/book.js');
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
