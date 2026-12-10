'use strict';

(() => {
  let raw;
  let store;
  let pendingImport;
  let exportCandidate;
  let exportedPayload;
  let undoRevision = 0;

  const adapter = {
    read: () => raw,
    write(value) {
      if (!PilotNative.write(raw, value)) return false;
      raw = value;
      return true;
    },
  };

  function reload() {
    const stored = PilotNative.read();
    if (store && stored === raw) return;
    raw = stored;
    store = Book.createStore(adapter);
    undoRevision++;
  }

  function remove(id) {
    return store.change(book => {
      book.entries = book.entries.filter(entry => entry.id !== id);
    }, { removable: true });
  }

  function requireValue(condition, message) {
    if (!condition) throw Error(message);
  }

  function nameValue(raw, label = '名称') {
    const name = String(raw ?? '').trim();
    requireValue(name && name.length <= 40, '请填写' + label + '，最多 40 个字符');
    return name;
  }

  function centsValue(raw, { zero = false, signed = false } = {}) {
    const cents = LedgerRules.money(raw, signed);
    requireValue(cents !== null && (zero || cents !== 0), zero
      ? '请输入有效金额，最多两位小数' : '请输入大于 0 的金额，最多两位小数');
    return cents;
  }

  function savePreset({ title, draft, id }) {
    const name = nameValue(title, '预设名称');
    const cents = draft.amount.trim() ? centsValue(draft.amount) : 0;
    return store.change(book => {
      const presets = book.entryPresets ??= [];
      requireValue(id != null || presets.length < LedgerRules.PRESET_LIMIT, '习惯预设已达到上限');
      const transfer = draft.type === 'transfer';
      replace(presets, {
        id: id ?? book.seq++, title: name, type: draft.type, account: draft.account,
        category: transfer ? '' : draft.category, to: transfer ? draft.to : '',
        cents, note: draft.note.trim(),
      }, id);
    });
  }

  function replace(items, item, id) {
    if (id == null) items.push(item);
    else {
      const index = items.findIndex(row => row.id === id);
      requireValue(index >= 0, '记录已删除');
      items[index] = item;
    }
  }

  function groupFor(book, id) {
    const group = book.groups.find(item => item.id === id);
    requireValue(group, '账单组已删除');
    return group;
  }

  function saveGroup({ id, name, names, additions }) {
    return store.change(book => {
      const group = id == null ? null : groupFor(book, id);
      const members = (group?.members || []).map(member => ({
        ...member, name: nameValue(names[member.id], '成员姓名'),
      }));
      const newNames = Array.isArray(additions)
        ? additions.map(value => nameValue(value, '成员姓名'))
        : additions.split(/\r?\n/).map(value => value.trim()).filter(Boolean);
      const all = [...members.map(member => member.name), ...newNames];
      requireValue(all.length >= 2 && all.length <= 30, '参与人需为 2–30 人');
      requireValue(all.every(value => value.length <= 40), '成员姓名最多 40 个字符');
      requireValue(new Set(all.map(value => value.toLowerCase())).size === all.length, '成员姓名不能重复');
      for (const value of newNames) members.push({ id: 'm' + book.seq++, name: value });
      const fields = { name: nameValue(name, '组名'), members };
      if (group) Object.assign(group, fields);
      else book.groups.push({ id: book.seq++, ...fields, bills: [], settled: [] });
    });
  }

  function saveBill({ group, id, title, date, amount, payer, paymentInputs, mode, included, splitInputs }) {
    return store.change(book => {
      const target = groupFor(book, group);
      requireValue(LedgerRules.date(date), '请选择有效日期');
      const total = centsValue(amount);
      const payments = payer == null ? target.members.map(({ id: member }) => ({
        member, cents: centsValue(paymentInputs[member] || '0', { zero: true }),
      })).filter(item => item.cents) : [{ member: payer, cents: total }];
      requireValue(payments.reduce((sum, item) => sum + item.cents, 0) === total, '垫付合计须等于总金额');
      const members = target.members.map(member => member.id).filter(member => included.includes(member));
      requireValue(members.length, '请至少选择一位分摊人');
      const inputs = mode === 'equal' ? {} : Object.fromEntries(members.map(member => [member, splitInputs[member] ?? '']));
      const splits = LedgerRules.split(total, members, mode, inputs);
      replace(target.bills, { id: id ?? book.seq++, title: nameValue(title), date, total, payments, splits, inputs, mode }, id);
    });
  }

  function settle({ group, payment }) {
    return store.change(book => {
      const current = groupFor(book, group);
      const match = Book.settlements(current).some(row =>
        row.from === payment.from && row.to === payment.to && row.cents === payment.cents);
      requireValue(match, '结清金额已变化，请重新确认');
      current.settled.push({ from: payment.from, to: payment.to, cents: payment.cents, id: book.seq++, date: Book.today() });
    });
  }

  function saveSetting({ kind, id, name, opening, type, amount, day, account, category, note, enabled, mode, icon, text }) {
    return store.change(book => {
      switch (kind) {
        case 'budget': {
          const cents = centsValue(amount.trim() || '0', { zero: true });
          if (!id) book.budget = cents;
          else if (cents) Object.defineProperty(book.cbudget, id, { value: cents, enumerable: true, configurable: true, writable: true });
          else delete book.cbudget[id];
          break;
        }
        case 'accounts':
          replace(book.accounts, { id: id ?? 'a' + book.seq++, name: nameValue(name), opening: centsValue(opening, { zero: true, signed: true }) }, id);
          break;
        case 'categories': {
          const old = book.categories.find(row => row.id === id);
          replace(book.categories, { id: id ?? 'c' + book.seq++, name: nameValue(name), type: old?.type ?? type }, id);
          break;
        }
        case 'schedules': {
          const old = book.schedules.find(row => row.id === id);
          const date = Number(day);
          requireValue(Number.isInteger(date) && date >= 1 && date <= 28, '请输入 1–28 日');
          replace(book.schedules, { id: id ?? book.seq++, title: nameValue(name), cents: centsValue(amount),
            day: date, type, account, category, note: note.trim(), enabled, last: old?.last ?? null }, id);
          break;
        }
        case 'status':
          requireValue(['page', 'custom', 'hidden', 'medal'].includes(mode), '无效的顶栏状态');
          if (mode === 'page') delete book.headerStatus;
          else book.headerStatus = mode === 'custom' ? { mode, icon, text: text.trim() } : { mode };
          break;
        default: throw Error('无法识别设置项');
      }
    });
  }

  function removeSetting({ kind, id }) {
    return store.change(book => {
      if (kind === 'schedules') return Book.deleteSchedule(book, id);
      requireValue(['accounts', 'categories', 'entryPresets'].includes(kind), '无法识别设置项');
      const rows = book[kind] ?? [];
      if (kind !== 'entryPresets') {
        const item = rows.find(row => row.id === id);
        if (!item) return;
        const isAccount = kind === 'accounts';
        const used = row => isAccount ? row.account === id || row.to === id : row.category === id;
        requireValue(!(book.entryPresets ?? []).some(used), '此项目正在被习惯预设使用');
        requireValue(![...book.entries, ...book.schedules].some(used), '此项目已有记录引用');
        requireValue(rows.filter(row => isAccount || row.type === item.type).length > 1, '请至少保留一个同类项目');
        if (!isAccount) delete book.cbudget[id];
      }
      book[kind] = rows.filter(row => row.id !== id);
    }, { removable: true });
  }

  function previewBackup(content) {
    requireValue(!store.fault, '本地数据读取失败，原数据已保留');
    const next = Book.decodeBackup(content);
    const hash = PilotNative.fingerprint(Book.stable(next));
    requireValue(!store.hasImport(hash), '此备份已导入');
    pendingImport = { next, hash, previous: raw, revision: store.revision };
    return {
      entries: next.entries.length, accounts: next.accounts.length, groups: next.groups.length,
      settled: next.groups.reduce((sum, group) => sum + group.settled.length, 0),
      overwrite: !store.pristine, canImport: store.pristine || raw === exportedPayload,
    };
  }

  const operations = {
    load() {
      return !store.fault && store.change(book => Book.postSchedules(book, Book.today()));
    },
    save: ({ draft, id }) => Book.saveEntry(store, draft, id),
    remove,
    undo: token => (token == null || token === undoRevision) && store.undo(),
    preset: savePreset,
    group: saveGroup,
    bill: saveBill,
    settle,
    groupSummary: id => {
      const group = groupFor(store.book, id);
      return { balances: LedgerRules.balances(group), pending: Book.settlements(group) };
    },
    removeGroup: id => store.change(book => { book.groups = book.groups.filter(item => item.id !== id); }, { removable: true }),
    removeGroupItem: ({ group, item, kind }) => store.change(book => {
      requireValue(kind === 'bills' || kind === 'settled', '无法识别账单记录');
      const target = groupFor(book, group);
      target[kind] = target[kind].filter(row => row.id !== item);
    }, { removable: true }),
    setting: saveSetting,
    removeSetting,
    previewBackup,
    importBackup() {
      const preview = pendingImport;
      pendingImport = null;
      requireValue(preview && preview.previous === raw, '账本已更新，请重新预览');
      const changed = store.import(preview.next, preview.hash, preview.revision,
        raw === exportedPayload ? store.revision : -1);
      if (changed) exportedPayload = undefined;
      return changed;
    },
    exportBackup() {
      requireValue(!store.fault, '本地数据读取失败');
      exportCandidate = raw;
      return store.export();
    },
    exportedBackup() {
      if (exportCandidate === raw) exportedPayload = raw;
      exportCandidate = undefined;
    },
    getGlass: () => PilotNative.readGlass(),
    setGlass: mode => {
      requireValue(['none', 'standard', 'ultra'].includes(mode), '无效的玻璃质量');
      requireValue(PilotNative.writeGlass(mode), '保存玻璃设置失败');
      return mode;
    },
    getAppearance: () => PilotNative.readAppearance(),
    setAppearance: mode => {
      requireValue(['system', 'light', 'dark'].includes(mode), '无效的外观模式');
      requireValue(PilotNative.writeAppearance(mode), '保存外观设置失败');
      return mode;
    },
  };

  window.pilotLedger = (operation, args) => {
    try {
      reload();
      if (!Object.hasOwn(operations, operation)) throw Error('无法识别账本操作');
      const result = operations[operation](args);
      if (result === true) undoRevision++;
      return JSON.stringify({ book: store.book, fault: store.fault,
        changed: result === true, undoToken: store.canUndo ? undoRevision : undefined,
        data: typeof result === 'object' || typeof result === 'string' ? result : undefined });
    } catch (error) {
      return JSON.stringify({ error: error.message });
    }
  };
  PilotNative.ready();
})();
