'use strict';

(() => {
  let raw;
  let store;
  let pendingImport;
  let exportCandidate;
  let exportedPayload;
  let undoRevision = 0;
  let progressBook;
  let progress;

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
      requireValue(!book.entries.some(entry => entry.id === id
        && (entry.aaSettlement !== undefined || entry.aaAdvance !== undefined)), '请在 AA 账单中删除对应记录');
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
    const group = book.groups.find(item => item.id === id) ?? book.aaEntries?.find(item => item.id === id);
    requireValue(group, '账单组已删除');
    return group;
  }

  function saveGroup({ id, name, names, additions, removed = [], self }) {
    return store.change(book => {
      const group = id == null ? null : groupFor(book, id);
      const deleting = new Set(removed);
      const previous = group?.members ?? [];
      requireValue([...deleting].every(id => previous.some(member => member.id === id)), '成员已变更，请重新编辑');
      if (group) {
        requireValue(!group.bills.some(bill => [...bill.payments, ...bill.splits].some(row => deleting.has(row.member))
          || Object.keys(bill.inputs).some(id => deleting.has(id)))
          && !group.settled.some(row => deleting.has(row.from) || deleting.has(row.to)), '有费用或结清记录的成员不能删除');
      }
      const members = previous.filter(member => !deleting.has(member.id)).map(member => ({
        ...member, name: nameValue(names[member.id], '成员姓名'),
      }));
      const newNames = Array.isArray(additions)
        ? additions.map(value => nameValue(value, '成员姓名'))
        : additions.split(/\r?\n/).map(value => value.trim()).filter(Boolean);
      const all = [...members.map(member => member.name), ...newNames];
      requireValue(all.length >= 2 && all.length <= 30, '参与人需为 2–30 人');
      requireValue(all.every(value => value.length <= 40), '成员姓名最多 40 个字符');
      requireValue(new Set(all.map(value => value.toLowerCase())).size === all.length, '成员姓名不能重复');
      const added = newNames.map(value => ({ id: 'm' + book.seq++, name: value }));
      members.push(...added);
      let selfId = group?.selfId;
      if (self === null || deleting.has(selfId)) selfId = undefined;
      if (self != null) {
        selfId = self.id ?? (Number.isInteger(self.addition) && added[self.addition]?.id);
        requireValue(members.some(member => member.id === selfId), '请选择有效的本人');
      }
      const fields = { name: nameValue(name, '组名'), members };
      const target = group ?? { id: book.seq++, bills: [], settled: [] };
      Object.assign(target, fields);
      if (selfId) target.selfId = selfId;
      else delete target.selfId;
      if (!group) book.groups.push(target);
    });
  }

  function aaCategory(book, type) {
    const preferred = type === 'expense' ? 'e6' : 'i2';
    const existing = book.categories.find(row => row.id === preferred && row.type === type)
      ?? book.categories.find(row => row.type === type);
    if (existing) return existing.id;
    const category = { id: 'c' + book.seq++, name: type === 'expense' ? 'AA 支出' : 'AA 收入', type };
    book.categories.push(category);
    return category.id;
  }

  function saveBill({ group, ...fields }) {
    return store.change(book => {
      const target = book.groups.find(row => row.id === group);
      requireValue(target, '历史账单组已删除');
      applyBill(book, target, fields);
    });
  }

  function postAaAdvance(book, bill, payment, account, recorded, note = bill.title) {
    requireValue(book.accounts.some(row => row.id === account), '请选择本人垫付的账户');
    bill.advanceMember = payment.member;
    const entry = { id: recorded?.id ?? book.seq++, type: 'expense', cents: payment.cents,
      date: bill.date, account, category: bill.category ?? aaCategory(book, 'expense'),
      to: '', note, aaAdvance: bill.id };
    if (recorded?.importKey !== undefined) entry.importKey = recorded.importKey;
    replace(book.entries, entry, recorded?.id);
  }

  function applyBill(book, target, { id, title, date, amount, payer, paymentInputs, mode, included, splitInputs, advanceAccount, entryId, category, note }) {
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
    const previous = target.bills.find(row => row.id === id);
    if (previous && target.settled.some(row => row.billId === id)) {
      const allocation = rows => Book.stable(Object.fromEntries(rows.map(row => [row.member, row.cents])));
      requireValue(allocation(previous.payments) === allocation(payments)
        && allocation(previous.splits) === allocation(splits), '请先撤销这笔费用的结清记录，再修改金额或分摊');
    }
    const bill = { id: id ?? book.seq++, title: nameValue(title), date, total, payments, splits, inputs, mode };
    const source = entryId == null ? null : book.entries.find(entry => entry.id === entryId);
    if (entryId != null) requireValue(source?.type === 'expense' && source.auto === undefined
      && source.aaAdvance === undefined && source.aaSettlement === undefined, '这笔账目无法转为 AA');
    const recorded = source ?? book.entries.find(entry => entry.aaAdvance === bill.id);
    const selectedCategory = category || previous?.category || recorded?.category;
    if (selectedCategory != null) {
      requireValue(book.categories.some(row => row.id === selectedCategory && row.type === 'expense'), '请选择有效的消费类型');
      bill.category = selectedCategory;
    }
    const advance = payments.find(row => row.member === (previous?.advanceMember ?? target.selfId));
    if (source) requireValue(advance, '转为 AA 时，本人必须有实际垫付金额');
    if (advance) {
      postAaAdvance(book, bill, advance, advanceAccount || recorded?.account, recorded,
        note ?? (recorded && recorded.note !== previous?.title ? recorded.note : bill.title));
    } else if (recorded) {
      book.entries = book.entries.filter(entry => entry.id !== recorded.id);
    }
    replace(target.bills, bill, id);
    return bill;
  }

  function saveAa({ group, self, ...fields }) {
    return store.change(book => {
      const list = book.aaEntries ?? (book.aaEntries = []);
      const existing = group == null ? null : list.find(row => row.id === group);
      requireValue(group == null || existing, '这笔 AA 账目已删除');
      requireValue(!existing || existing.bills.length === 1, '迁移结余只支持结清或撤销款项');
      const target = existing ?? { id: book.seq++, bills: [], settled: [], members: [] };
      const members = new Map((book.aaMembers ?? []).map(row => [row.id, row]));
      for (const member of target.members) members.set(member.id, member);
      if (!existing && self) requireValue(members.has(self), '请选择有效的本人');
      if (!existing && self) target.selfId = self;
      const used = new Set([...fields.included, fields.payer, target.selfId,
        ...Object.keys(fields.paymentInputs).filter(id => Number(fields.paymentInputs[id]) !== 0 && fields.payer == null),
        ...target.settled.flatMap(row => [row.from, row.to, row.selfId]),
        ...(target.adjustments ?? []).map(row => row.member)]);
      requireValue([...used].every(id => id == null || members.has(id)), '成员名单已更新，请重新选择');
      target.members = [...members.values()].filter(row => used.has(row.id));
      requireValue(target.members.length >= 2, '请选择至少两位参与成员');
      const bill = applyBill(book, target, { ...fields, id: target.bills[0]?.id });
      requireValue(new Set([...bill.payments, ...bill.splits].map(row => row.member)).size >= 2, '请选择至少两位参与成员');
      target.name = bill.title;
      if (!existing) list.push(target);
    });
  }

  function saveAaMember({ id, name }) {
    return store.change(book => {
      const members = book.aaMembers ?? (book.aaMembers = []);
      const value = nameValue(name, '成员姓名');
      requireValue(value.length <= 40, '成员姓名最多 40 个字符');
      requireValue(!members.some(row => row.id !== id && row.name.toLowerCase() === value.toLowerCase()), '成员姓名不能重复');
      replace(members, { id: id ?? 'm' + book.seq++, name: value }, id);
    });
  }

  function aaIdentityPlan(book, { member, group }) {
    const entries = book.aaEntries ?? [];
    const includesMember = entry => entry.members.some(row => row.id === member);
    let targets = [];
    if (group != null) {
      const target = entries.find(row => row.id === group);
      requireValue(target && includesMember(target), '请选择有效的成员');
      requireValue(!target.selfId || target.selfId === member, '这笔账目已设定本人');
      targets = [target];
    } else if (member != null) {
      requireValue((book.aaMembers ?? []).some(row => row.id === member), '请选择有效的成员');
      targets = entries.filter(entry => entry.bills.length && (!entry.selfId || entry.selfId === member)
        && includesMember(entry));
    }
    const pending = [];
    for (const target of targets) {
      for (const bill of target.bills) {
        if (bill.advanceMember !== undefined) continue;
        const payment = bill.payments.find(row => row.member === member && row.cents > 0);
        if (payment) pending.push({ bill, payment });
      }
    }
    const rows = pending.map(({ bill, payment }) => ({
      id: bill.id, title: bill.title, date: bill.date, category: bill.category, cents: payment.cents,
    }));
    return { targets, pending, rows, version: PilotNative.fingerprint(Book.stable(rows)) };
  }

  function setAaSelf(args) {
    const { member, group, version, accounts = {} } = args;
    return store.change(book => {
      const plan = aaIdentityPlan(book, args);
      requireValue((!plan.pending.length && version == null) || version === plan.version,
        '待补记的垫付款已变化，请重新选择本人并确认');
      for (const { bill, payment } of plan.pending) {
        postAaAdvance(book, bill, payment, accounts?.[bill.id]);
      }
      for (const target of plan.targets) target.selfId = member;
      if (group == null) {
        if (member == null) delete book.aaSelfId;
        else book.aaSelfId = member;
      }
    });
  }

  const groupVersion = group => PilotNative.fingerprint(Book.stable(group));

  function upgradeBook(book) {
    LedgerRules.expandCategories(book);
    if (!book.groups.length) return;
    const list = book.aaEntries ?? (book.aaEntries = []);
    const catalog = book.aaMembers ?? (book.aaMembers = []);
    const catalogIds = new Set(catalog.map(row => row.id));
    const usedNames = new Set(catalog.map(row => row.name.trim().toLowerCase()));
    const selves = new Set();
    function applyOpening(target, balances) {
      // Keep the original cash receipts, then carry the difference from the
      // old group's offset calculation without creating any new cash flow.
      target.adjustments = LedgerRules.balances(target).map(row => ({
        member: row.id, cents: (balances.get(row.id) ?? 0) - row.balance,
      })).filter(row => row.cents);
    }
    for (const group of book.groups) {
      if (group.selfId) selves.add(group.selfId);
      for (const member of group.members) {
        if (catalogIds.has(member.id) || catalog.length >= 30) continue;
        const original = member.name.trim();
        let name = original;
        for (let i = 2; usedNames.has(name.toLowerCase()); i++) {
          const suffix = ' (' + i + ')';
          name = original.slice(0, 40 - suffix.length) + suffix;
        }
        catalog.push({ ...member, name });
        catalogIds.add(member.id);
        usedNames.add(name.toLowerCase());
      }
      const identity = group.selfId ? { selfId: group.selfId } : {};
      const { quotes, net } = LedgerRules.feeQuotes(group);
      for (const bill of group.bills) {
        const settled = group.settled.filter(row => row.billId === bill.id);
        const due = new Map();
        for (const row of quotes.get(bill.id) ?? []) {
          due.set(row.from, (due.get(row.from) ?? 0) - row.cents);
          due.set(row.to, (due.get(row.to) ?? 0) + row.cents);
        }
        const members = new Set([
          group.selfId, ...due.keys(), ...bill.payments.map(row => row.member),
          ...bill.splits.map(row => row.member), ...Object.keys(bill.inputs),
          ...settled.flatMap(row => [row.from, row.to, row.selfId]),
        ]);
        // Legacy bills may have only one participant. Retain one more original
        // member so the record remains readable by the existing AA model.
        for (const row of group.members) {
          if ([...members].filter(Boolean).length >= 2) break;
          members.add(row.id);
        }
        const entry = { id: book.seq++, name: bill.title, sourceName: group.name, ...identity,
          members: group.members.filter(row => members.has(row.id)), bills: [bill], settled };
        applyOpening(entry, due);
        list.push(entry);
      }
      const settled = group.settled.filter(row => row.billId === undefined);
      if (settled.length || [...net.values()].some(Boolean)) {
        const date = [...group.bills, ...settled].reduce((latest, row) => row.date > latest ? row.date : latest, '');
        const carry = { id: group.id, name: group.name, date, ...identity,
          members: group.members, bills: [], settled };
        applyOpening(carry, net);
        list.push(carry);
      }
    }
    if (!book.aaSelfId && selves.size === 1) {
      const [id] = selves;
      if (catalogIds.has(id)) book.aaSelfId = id;
    }
    book.groups = [];
    if (!list.length) delete book.aaEntries;
  }

  function aaMemberFlows(id) {
    const matching = payment => id == null || payment.from === id || payment.to === id;
    const pending = [];
    const settled = [];
    for (const entry of store.book.aaEntries ?? []) {
      if (id != null && !entry.members.some(member => member.id === id)) continue;
      const display = new Map(entry.members.map(member => [member.id, member.name]));
      const view = row => ({
        entryId: entry.id, title: entry.name, from: row.from, to: row.to, cents: row.cents,
        fromName: display.get(row.from), toName: display.get(row.to),
        date: row.date ?? entry.bills[0]?.date ?? entry.date,
      });
      pending.push(...LedgerRules.settlements(entry).filter(matching).map(view));
      if (id != null) settled.push(...entry.settled.filter(matching).map(view));
    }
    const newestFirst = (a, b) => b.date.localeCompare(a.date) || b.entryId - a.entryId;
    return { pending: pending.sort(newestFirst), settled: settled.sort(newestFirst) };
  }

  function aaProgress(book) {
    if (book !== progressBook) {
      progress = Object.fromEntries((book.aaEntries ?? []).map(entry => [entry.id, {
        pending: LedgerRules.balances(entry).reduce((sum, row) => sum + Math.max(row.balance, 0), 0),
        settled: entry.settled.reduce((sum, row) => sum + row.cents, 0),
      }]));
      progressBook = book;
    }
    return progress;
  }

  function settle({ group, billId, payment, account, version }) {
    return store.change(book => {
      const current = groupFor(book, group);
      const single = book.aaEntries?.includes(current);
      if (single) billId = current.bills[0]?.id;
      if (single || billId != null || version != null) requireValue(version === groupVersion(current), '结算信息已变化，请重新确认');
      const match = Book.settlements(current, billId).some(row =>
        row.from === payment.from && row.to === payment.to && row.cents === payment.cents);
      requireValue(match, '结清金额已变化，请重新确认');
      const settled = { from: payment.from, to: payment.to, cents: payment.cents, id: book.seq++, date: Book.today() };
      if (billId != null) settled.billId = billId;
      if (current.selfId === settled.from || current.selfId === settled.to) {
        requireValue(version != null, '请重新确认结清');
        requireValue(book.accounts.some(row => row.id === account), '请选择有效的结算账户');
        const type = current.selfId === settled.from ? 'expense' : 'income';
        settled.selfId = current.selfId;
        const counterparty = current.members.find(row => row.id === (type === 'expense' ? settled.to : settled.from));
        const billCategory = current.bills.find(row => row.id === billId)?.category;
        book.entries.push({ id: book.seq++, type, cents: settled.cents, date: settled.date, account,
          category: (type === 'expense' && billCategory) || aaCategory(book, type),
          to: '', note: `AA 结清 · ${current.name} · ${counterparty.name}`, aaSettlement: settled.id });
      }
      current.settled.push(settled);
    });
  }

  function saveSetting({ kind, id, name, opening, type, amount, day, account, category, note, enabled, mode, icon, text, color, titleMode, dateMode, showOrigin, groupMode = 'cash' }) {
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
          else if (mode === 'custom') {
            requireValue(color === undefined || LedgerRules.STATUS_TEXT_COLORS.includes(color), '请选择有效的文字颜色');
            book.headerStatus = { mode, icon, text: text.trim(), ...(color && color !== 'auto' ? { color } : {}) };
          } else book.headerStatus = { mode };
          break;
        case 'entryDefaults':
          requireValue(['expense', 'income', 'transfer'].includes(type), '请选择有效的默认类型');
          requireValue(account === '' || book.accounts.some(row => row.id === account), '请选择有效的默认账户');
          requireValue(category === '' || (type !== 'transfer' && book.categories.some(row => row.id === category && row.type === type)), '请选择与类型匹配的分类');
          if (type === 'expense' && !account && !category) delete book.entryDefaults;
          else book.entryDefaults = { type, account, category };
          break;
        case 'aaDisplay':
          requireValue(['ledger', 'bill', 'flow'].includes(titleMode)
            && ['none', 'cash', 'bill', 'both'].includes(dateMode)
            && ['cash', 'billDate', 'bill'].includes(groupMode)
            && typeof showOrigin === 'boolean', '无效的 AA 显示偏好');
          if (titleMode === 'ledger' && dateMode === 'none' && groupMode === 'cash' && showOrigin) delete book.aaDisplay;
          else book.aaDisplay = { titleMode, dateMode, showOrigin, ...(groupMode === 'cash' ? {} : { groupMode }) };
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
        if (!isAccount) requireValue(![...book.groups, ...(book.aaEntries ?? [])].some(
          group => group.bills.some(used)), '此分类正在被 AA 账目使用');
        requireValue(rows.filter(row => isAccount || row.type === item.type).length > 1, '请至少保留一个同类项目');
        if (!isAccount) delete book.cbudget[id];
        const key = isAccount ? 'account' : 'category';
        if (book.entryDefaults?.[key] === id) book.entryDefaults[key] = '';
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
      aaEntries: next.aaEntries?.length ?? 0,
      settled: [...next.groups, ...(next.aaEntries ?? [])].reduce((sum, group) => sum + group.settled.length, 0),
      overwrite: !store.pristine, canImport: store.pristine || raw === exportedPayload,
    };
  }

  function importTransactions(rows) {
    requireValue(Array.isArray(rows) && rows.length > 0 && rows.length <= LedgerRules.ENTRY_LIMIT, '请选择要导入的账目');
    return store.change(book => {
      const remaining = LedgerRules.ENTRY_LIMIT - book.entries.length;
      requireValue(rows.length <= remaining, `账本还可导入 ${remaining} 笔，请减少勾选数量`);
      const keys = new Set(book.entries.map(row => row.importKey));
      const accounts = new Set(book.accounts.map(row => row.id));
      const categories = new Map(book.categories.map(row => [row.id, row.type]));
      for (const row of rows) {
        const { importKey, type, cents, date, account, category, note } = row ?? {};
        requireValue(typeof importKey === 'string' && /^[a-f0-9]{64}$/.test(importKey), '导入记录缺少有效标识');
        requireValue(!keys.has(importKey), '发现已入账的重复记录，请重新打开导入预览');
        requireValue((type === 'income' || type === 'expense') && Number.isSafeInteger(cents)
          && cents > 0 && LedgerRules.date(date) && typeof note === 'string' && note.length <= 240,
        '请核对要导入的日期、金额和收支类型');
        requireValue(accounts.has(account) && categories.get(category) === type, '账户或分类已变化，请重新选择');
        book.entries.push({ id: book.seq++, importKey, type, cents, date, account, category, note: note.trim(), to: '' });
        keys.add(importKey);
      }
    }, { removable: true });
  }

  const operations = {
    openBook() {
      return !store.fault && store.change(book => {
        upgradeBook(book);
        Book.postSchedules(book, Book.today());
      });
    },
    load() {
      return !store.fault && store.change(book => Book.postSchedules(book, Book.today()));
    },
    save: ({ draft, id }) => Book.saveEntry(store, draft, id),
    importTransactions,
    remove,
    undo: token => (token == null || token === undoRevision) && store.undo(),
    preset: savePreset,
    group: saveGroup,
    bill: saveBill,
    aa: saveAa,
    aaMember: saveAaMember,
    aaMemberFlows,
    aaAdvancePreview: args => {
      const { rows, version } = aaIdentityPlan(store.book, args);
      return { rows, version };
    },
    aaSelf: args => setAaSelf(args && typeof args === 'object' ? { ...args, group: null } : { member: args }),
    aaIdentity: args => {
      requireValue(Number.isInteger(args?.group), '这笔 AA 账目已删除');
      return setAaSelf(args);
    },
    removeAaMember: id => store.change(book => {
      if (!book.aaMembers?.some(row => row.id === id)) return;
      book.aaMembers = book.aaMembers.filter(row => row.id !== id);
      if (book.aaSelfId === id) delete book.aaSelfId;
    }, { removable: true }),
    removeAa: id => store.change(book => {
      const target = book.aaEntries?.find(row => row.id === id);
      if (!target) return;
      requireValue(!target.settled.length, '请先撤销这笔账目的结清记录');
      const bill = target.bills[0];
      if (bill) book.entries = book.entries.filter(entry => entry.aaAdvance !== bill.id);
      book.aaEntries = book.aaEntries.filter(row => row.id !== id);
      if (!book.aaEntries.length) delete book.aaEntries;
    }, { removable: true }),
    settle,
    groupSummary: id => {
      const group = groupFor(store.book, id);
      return { balances: LedgerRules.balances(group), pending: Book.settlements(group), version: groupVersion(group) };
    },
    billSettlement: ({ group, bill }) => {
      const target = groupFor(store.book, group);
      requireValue(target.bills.some(row => row.id === bill), '这笔费用已移除');
      return { pending: Book.settlements(target, bill), version: groupVersion(target) };
    },
    removeGroup: id => store.change(book => {
      const group = book.groups.find(item => item.id === id);
      if (!group) return;
      const settled = new Set(group.settled.map(row => row.id));
      const advances = new Set(group.bills.map(row => row.id));
      for (const entry of book.entries) {
        if (settled.has(entry.aaSettlement)) delete entry.aaSettlement;
        if (advances.has(entry.aaAdvance)) delete entry.aaAdvance;
      }
      book.groups = book.groups.filter(item => item.id !== id);
    }, { removable: true }),
    removeGroupItem: ({ group, item, kind }) => store.change(book => {
      requireValue(kind === 'bills' || kind === 'settled', '无法识别账单记录');
      const target = groupFor(book, group);
      if (!target[kind].some(row => row.id === item)) return;
      if (kind === 'bills') requireValue(!target.settled.some(row => row.billId === item), '请先撤销这笔费用的结清记录，再删除费用');
      target[kind] = target[kind].filter(row => row.id !== item);
      const link = kind === 'settled' ? 'aaSettlement' : 'aaAdvance';
      book.entries = book.entries.filter(entry => entry[link] !== item);
    }, { removable: true }),
    setting: saveSetting,
    removeSetting,
    previewBackup,
    importBackup() {
      const preview = pendingImport;
      pendingImport = null;
      requireValue(preview && preview.previous === raw, '账本已更新，请重新预览');
      const changed = store.import(preview.next, preview.hash, preview.revision,
        raw === exportedPayload ? store.revision : -1, upgradeBook);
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
    getEntryPosition: () => JSON.parse(PilotNative.readEntryPosition()),
    setEntryPosition: position => {
      requireValue(Array.isArray(position) && position.length === 2
        && position.every(value => Number.isFinite(value) && value >= 0 && value <= 1), '无效的悬浮球位置');
      requireValue(PilotNative.writeEntryPosition(JSON.stringify(position)), '保存悬浮球位置失败');
      return position;
    },
  };

  window.pilotLedger = (operation, args) => {
    try {
      reload();
      if (!Object.hasOwn(operations, operation)) throw Error('无法识别账本操作');
      const result = operations[operation](args);
      if (result === true) undoRevision++;
      return JSON.stringify({ book: store.book, fault: store.fault,
        aaProgress: aaProgress(store.book),
        changed: result === true, undoToken: store.canUndo ? undoRevision : undefined,
        data: typeof result === 'object' || typeof result === 'string' ? result : undefined });
    } catch (error) {
      return JSON.stringify({ error: error.message });
    }
  };
  PilotNative.ready();
})();
