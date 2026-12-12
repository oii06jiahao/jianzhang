/* Storage, migration and derived values for the standalone ledger. */
(function (root) {
  const rules = root.LedgerRules || (typeof require === 'function' && require('./ledger-rules.js'));
  const max = 99999999999;
  const backupId = 'Jianzhang';
  const copy = value => JSON.parse(JSON.stringify(value));
  const pad = value => String(value).padStart(2, '0');
  const today = (now = new Date()) => `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
  const decimal = cents => (cents / 100).toFixed(2);

  function applyEntryPreset(draft, preset) {
    return { ...draft, type: preset.type, account: preset.account, category: preset.category, to: preset.to,
      amount: preset.cents ? decimal(preset.cents) : draft.amount, note: preset.note || draft.note };
  }

  function saveEntry(store, draft, id = null) {
    const cents = rules.money(draft.amount);
    if (!cents) throw Error('请输入大于 0 的金额，最多两位小数');
    if (!rules.date(draft.date)) throw Error('请选择有效日期');
    const transfer = draft.type === 'transfer';
    if (transfer && (!draft.to || draft.to === draft.account)) throw Error('请选择不同的转出与转入账户');
    if (!transfer && !draft.category) throw Error('请选择分类');
    return store.change(book => {
      const index = id === null ? -1 : book.entries.findIndex(item => item.id === id);
      if (id !== null && index < 0) throw Error('账目已删除');
      const entry = {
        id: id ?? book.seq++, type: draft.type, cents, date: draft.date, account: draft.account,
        to: transfer ? draft.to : '', category: transfer ? '' : draft.category, note: draft.note.trim(),
      };
      if (index < 0) book.entries.push(entry);
      else {
        const original = book.entries[index];
        if (original.importKey !== undefined) entry.importKey = original.importKey;
        if (original.auto !== undefined) entry.auto = original.auto;
        const link = original.aaSettlement !== undefined ? 'aaSettlement'
          : original.aaAdvance !== undefined ? 'aaAdvance' : null;
        if (link) {
          if (entry.type !== original.type || entry.date !== original.date || entry.cents !== original.cents) {
            throw Error('AA 账目的类型、日期和金额由原记录决定');
          }
          entry[link] = original[link];
          if (link === 'aaAdvance' && entry.category !== original.category) {
            for (const record of [...book.groups, ...(book.aaEntries ?? [])]) {
              const bill = record.bills.find(row => row.id === entry.aaAdvance);
              if (bill) {
                bill.category = entry.category;
                break;
              }
            }
          }
        }
        book.entries[index] = entry;
      }
    });
  }

  function shiftMonth(month, offset) {
    const [year, number] = month.split('-').map(Number);
    const ordinal = year * 12 + number - 1 + offset;
    return `${String(Math.floor(ordinal / 12)).padStart(4, '0')}-${pad(ordinal % 12 + 1)}`;
  }

  function dueDate(schedule, day) {
    const month = day.slice(0, 7);
    const target = `${month}-${pad(schedule.day)}`;
    return target <= day ? target : `${shiftMonth(month, -1)}-${pad(schedule.day)}`;
  }

  function postSchedules(book, day) {
    for (const schedule of book.schedules) {
      if (book.entries.length >= rules.ENTRY_LIMIT) break;
      if (!schedule.enabled) continue;
      const date = dueDate(schedule, day);
      if (schedule.last && schedule.last >= date) continue;
      if (!rules.date(date)) continue;
      book.entries.push({
        id: book.seq++, type: schedule.type, cents: schedule.cents, date,
        account: schedule.account, to: '', category: schedule.category,
        note: schedule.note || schedule.title, auto: schedule.id,
      });
      schedule.last = date;
    }
  }

  function deleteSchedule(book, id) {
    book.schedules = book.schedules.filter(schedule => schedule.id !== id);
    for (const entry of book.entries) {
      if (entry.auto === id) delete entry.auto;
    }
  }

  function normalize(book) {
    if (!rules.valid(book)) throw Error('账本损坏或格式不受支持');
    return { ...book, schedules: book.schedules ?? [], cbudget: book.cbudget ?? {} };
  }

  function stable(value) {
    if (Array.isArray(value)) return '[' + value.map(stable).join(',') + ']';
    if (value && typeof value === 'object') {
      return '{' + Object.keys(value).sort().map(key => JSON.stringify(key) + ':' + stable(value[key])).join(',') + '}';
    }
    return JSON.stringify(value);
  }

  function decodeBackup(raw) {
    let file;
    try { file = JSON.parse(raw.replace(/^\uFEFF/, '')); }
    catch { throw Error('无法读取备份 JSON'); }
    if (file?.app === 'FunLite' && file.format === 1) {
      if (file.entries?.ledger === undefined) throw Error('此备份没有记账数据');
      if (typeof file.entries.ledger !== 'string') throw Error('账本格式不受支持');
      try { return normalize(JSON.parse(file.entries.ledger)); }
      catch { throw Error('轻趣备份的账本校验失败'); }
    }
    if (file?.app === backupId && file.format === 1) return normalize(file.book);
    throw Error('请选择简账或轻趣备份');
  }

  async function fingerprint(book) {
    const bytes = new TextEncoder().encode(stable(book));
    const hash = await globalThis.crypto.subtle.digest('SHA-256', bytes);
    return Array.from(new Uint8Array(hash), byte => byte.toString(16).padStart(2, '0')).join('');
  }

  function createStore(adapter) {
    let book = rules.empty();
    let imports = [];
    let revision = 0;
    let undo;
    let fault = false;
    try {
      const raw = adapter.read();
      if (raw) {
        const payload = JSON.parse(raw);
        const restored = normalize(payload.book);
        if (!Array.isArray(payload.imports) || !payload.imports.every(item => /^[a-f\d]{64}$/.test(item))) {
          throw Error('无效的导入记录');
        }
        book = restored;
        imports = payload.imports;
      }
    } catch { fault = true; }

    function commit(next, nextImports = imports) {
      if (fault) throw Error('本地数据读取失败，原数据已保留');
      if (!rules.valid(next)) throw Error('记录无效或达到容量上限');
      const payload = JSON.stringify({ book: next, imports: nextImports });
      if (payload === JSON.stringify({ book, imports })) return false;
      try {
        if (!adapter.write(payload)) throw Error();
      } catch { throw Error('保存失败，原数据与输入已保留'); }
      book = next;
      imports = nextImports;
      revision++;
      undo = null;
      return true;
    }

    return {
      get book() { return book; },
      get fault() { return fault; },
      get revision() { return revision; },
      get canUndo() { return Boolean(undo && undo.revision === revision && undo.until > Date.now()); },
      get pristine() { return !fault && stable(book) === stable(rules.empty()) && !imports.length; },
      hasImport: hash => imports.includes(hash),
      change(apply, { removable = false } = {}) {
        const before = book;
        const next = copy(book);
        apply(next);
        if (!commit(next)) return false;
        if (removable) undo = { book: before, revision, until: Date.now() + 6500 };
        return true;
      },
      undo() {
        if (!this.canUndo) return false;
        return commit(undo.book);
      },
      import(next, hash, expectedRevision, exportedRevision, prepare) {
        if (imports.includes(hash)) return false;
        if (expectedRevision !== revision) throw Error('账本已更新，请重新预览');
        if (!this.pristine && exportedRevision !== revision) throw Error('请先导出当前账本');
        const imported = copy(next);
        prepare?.(imported);
        return commit(imported, [...imports, hash]);
      },
      export() { return JSON.stringify({ app: backupId, format: 1, book }, null, 2); },
    };
  }

  function accountBalances(book) {
    const amounts = new Map(book.accounts.map(account => [account.id, account.opening]));
    for (const entry of book.entries) {
      const delta = entry.type === 'income' ? entry.cents : -entry.cents;
      amounts.set(entry.account, amounts.get(entry.account) + delta);
      if (entry.type === 'transfer') amounts.set(entry.to, amounts.get(entry.to) + entry.cents);
    }
    return amounts;
  }

  function settlements(group, billId) {
    const payments = billId == null ? rules.settlements(group) : rules.feeSettlements(group, billId);
    return payments.map(payment => ({ ...payment, cents: Math.min(payment.cents, max) }));
  }

  const core = { max, copy, today, decimal, applyEntryPreset, saveEntry, shiftMonth, dueDate, postSchedules, deleteSchedule,
    decodeBackup, fingerprint, stable, createStore, accountBalances, settlements };
  if (typeof module === 'object' && module.exports) module.exports = core;
  else root.Book = core;
})(globalThis);
