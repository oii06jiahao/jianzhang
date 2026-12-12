/* The ledger and AA use integer cents for validation, totals and allocation. */
(function (root) {
  const MAX_CENTS = 99999999999;
  const ENTRY_LIMIT = 5000;
  const BOOK_TYPES = ['income', 'expense'];
  const SPLIT_MODES = ['equal', 'exact', 'shares', 'percent'];
  const STATUS_ICONS = ['spark', 'sun', 'moon', 'heart', 'clock', 'check'];
  const STATUS_TEXT_COLORS = ['auto', 'blue', 'teal', 'violet', 'rose'];
  const PRESET_LIMIT = 24;
  const CURRENCY = /^\d{1,9}(?:\.\d{1,2})?$/;
  const SIGNED_CURRENCY = /^-?\d{1,9}(?:\.\d{1,2})?$/;

  const isObject = value => value && typeof value === 'object' && !Array.isArray(value);
  const isAmount = value => Number.isSafeInteger(value) && value >= 0 && value <= MAX_CENTS;
  const isName = value => typeof value === 'string' && value.trim().length > 0 && value.length <= 40;
  const isNote = value => typeof value === 'string' && value.length <= 240;
  const unique = (rows, key) => new Set(rows.map(row => row[key])).size === rows.length;
  const categoryAdditions = [
    ['e16', '服务', 'expense'], ['e17', '生活缴费', 'expense'],
    ['e18', '保险', 'expense'], ['e19', '公益', 'expense'],
    ['e20', '发红包', 'expense'], ['e21', '款项退还', 'expense'],
    ['i6', '生意', 'income'], ['i7', '收转账', 'income'],
    ['i8', '商家转账', 'income'], ['i9', '退款', 'income'],
    ['i10', '人情收入', 'income'],
  ].map(([id, name, type]) => ({ id, name, type }));

  function expandCategories(book) {
    if (book.categoryRevision === 1) return;
    for (const category of categoryAdditions) {
      if (book.categories.length >= 80) break;
      if (!book.categories.some(row => row.id === category.id
          || (row.type === category.type && row.name.trim() === category.name))) {
        book.categories.push({ ...category });
      }
    }
    book.categoryRevision = 1;
  }

  function date(value) {
    if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
    const day = new Date(value + 'T00:00:00Z');
    return !Number.isNaN(day.getTime()) && day.toISOString().slice(0, 10) === value;
  }

  function money(value, signed = false) {
    const text = String(value ?? '').trim();
    if (!(signed ? SIGNED_CURRENCY : CURRENCY).test(text)) return null;
    const negative = text.startsWith('-');
    const [whole, decimal = ''] = (negative ? text.slice(1) : text).split('.');
    const cents = Number(whole) * 100 + Number(decimal.padEnd(2, '0'));
    return isAmount(cents) ? cents * (negative ? -1 : 1) : null;
  }

  function empty() {
    const book = {
      v: 1, seq: 1, budget: 0,
      accounts: [
        { id: 'cash', name: '现金', opening: 0 },
        { id: 'wechat', name: '微信', opening: 0 },
        { id: 'alipay', name: '支付宝', opening: 0 },
        { id: 'bank', name: '银行卡', opening: 0 },
      ],
      categories: [
        { id: 'e0', name: '餐饮', type: 'expense' },
        { id: 'e1', name: '交通', type: 'expense' },
        { id: 'e2', name: '购物', type: 'expense' },
        { id: 'e3', name: '居住', type: 'expense' },
        { id: 'e4', name: '娱乐', type: 'expense' },
        { id: 'e5', name: '医疗健康', type: 'expense' },
        { id: 'e7', name: '日用百货', type: 'expense' },
        { id: 'e8', name: '服饰美容', type: 'expense' },
        { id: 'e9', name: '通讯网络', type: 'expense' },
        { id: 'e10', name: '教育学习', type: 'expense' },
        { id: 'e11', name: '人情往来', type: 'expense' },
        { id: 'e12', name: '旅行出游', type: 'expense' },
        { id: 'e13', name: '运动健身', type: 'expense' },
        { id: 'e14', name: '数码电器', type: 'expense' },
        { id: 'e15', name: '宠物', type: 'expense' },
        { id: 'e6', name: '其他支出', type: 'expense' },
        { id: 'i0', name: '工资', type: 'income' },
        { id: 'i1', name: '奖金', type: 'income' },
        { id: 'i3', name: '兼职', type: 'income' },
        { id: 'i4', name: '理财收益', type: 'income' },
        { id: 'i5', name: '红包礼金', type: 'income' },
        { id: 'i2', name: '其他收入', type: 'income' },
      ],
      entries: [], groups: [], schedules: [], cbudget: {},
    };
    expandCategories(book);
    return book;
  }

  function validAllocation(rows, memberIds, total, payment = false) {
    return Array.isArray(rows) && rows.length > 0 && rows.length <= 30 && unique(rows, 'member')
      && rows.every(row => isObject(row) && memberIds.has(row.member) && isAmount(row.cents) && (!payment || row.cents > 0))
      && rows.reduce((sum, row) => sum + row.cents, 0) === total;
  }

  function valid(book) {
    try {
      if (!isObject(book) || book.v !== 1 || !isAmount(book.seq) || book.seq < 1 || !isAmount(book.budget)) return false;
      if (!Array.isArray(book.accounts) || !book.accounts.length || book.accounts.length > 30 || !unique(book.accounts, 'id')) return false;
      if (!book.accounts.every(account => isObject(account) && isName(account.id) && isName(account.name)
          && Number.isSafeInteger(account.opening) && Math.abs(account.opening) <= MAX_CENTS)) return false;
      if (!Array.isArray(book.categories) || !book.categories.length || book.categories.length > 80 || !unique(book.categories, 'id')) return false;
      if (!book.categories.every(category => isObject(category) && isName(category.id) && isName(category.name)
          && BOOK_TYPES.includes(category.type))) return false;

      const accountIds = new Set(book.accounts.map(account => account.id));
      const categoryTypes = new Map(book.categories.map(category => [category.id, category.type]));
      const ids = [];
      if (book.entryDefaults !== undefined) {
        const d = book.entryDefaults;
        if (!isObject(d) || !['expense', 'income', 'transfer'].includes(d.type)
            || (d.account !== '' && !accountIds.has(d.account))
            || (d.category !== '' && (!BOOK_TYPES.includes(d.type) || categoryTypes.get(d.category) !== d.type))) return false;
      }
      if (book.headerStatus !== undefined) {
        const status = book.headerStatus;
        if (!isObject(status) || !['custom', 'hidden', 'medal'].includes(status.mode)) return false;
        if (status.mode === 'custom' && (!STATUS_ICONS.includes(status.icon) || !isName(status.text) || status.text.length > 28
            || (status.color !== undefined && !STATUS_TEXT_COLORS.includes(status.color)))) return false;
      }
      if (book.aaDisplay !== undefined) {
        const view = book.aaDisplay;
        if (!isObject(view) || !['ledger', 'bill', 'flow'].includes(view.titleMode)
            || !['none', 'cash', 'bill', 'both'].includes(view.dateMode)
            || (view.groupMode !== undefined && !['cash', 'billDate', 'bill'].includes(view.groupMode))
            || typeof view.showOrigin !== 'boolean') return false;
      }
      if (book.entryPresets !== undefined) {
        if (!Array.isArray(book.entryPresets) || book.entryPresets.length > PRESET_LIMIT) return false;
        for (const preset of book.entryPresets) {
          if (!isObject(preset) || !isAmount(preset.id) || !preset.id || !isName(preset.title)
              || !isAmount(preset.cents) || !accountIds.has(preset.account) || !isNote(preset.note)) return false;
          if (BOOK_TYPES.includes(preset.type)) {
            if (categoryTypes.get(preset.category) !== preset.type || preset.to !== '') return false;
          } else if (preset.type !== 'transfer' || !accountIds.has(preset.to) || preset.to === preset.account || preset.category !== '') return false;
          ids.push(preset.id);
        }
      }
      if (!Array.isArray(book.entries) || book.entries.length > ENTRY_LIMIT) return false;
      const linkedSettlements = new Map();
      const linkedAdvances = new Map();
      const importKeys = new Set();
      for (const entry of book.entries) {
        if (!isObject(entry) || !isAmount(entry.id) || !entry.id || !isAmount(entry.cents) || !entry.cents
            || !date(entry.date) || !isNote(entry.note) || !accountIds.has(entry.account)
            || (entry.auto !== undefined && !isAmount(entry.auto))) return false;
        const validType = BOOK_TYPES.includes(entry.type)
          ? categoryTypes.get(entry.category) === entry.type
          : entry.type === 'transfer' && accountIds.has(entry.to) && entry.to !== entry.account;
        if (!validType) return false;
        if (entry.importKey !== undefined) {
          if (typeof entry.importKey !== 'string' || !/^[a-f0-9]{64}$/.test(entry.importKey)
              || importKeys.has(entry.importKey)) return false;
          importKeys.add(entry.importKey);
        }
        if (entry.aaSettlement !== undefined) {
          const link = entry.aaSettlement;
          if (!isAmount(link) || !link || linkedSettlements.has(link) || entry.auto !== undefined) return false;
          linkedSettlements.set(link, entry);
        }
        if (entry.aaAdvance !== undefined) {
          const link = entry.aaAdvance;
          if (!isAmount(link) || !link || linkedAdvances.has(link) || entry.auto !== undefined || entry.aaSettlement !== undefined) return false;
          linkedAdvances.set(link, entry);
        }
        ids.push(entry.id);
      }

      if (!Array.isArray(book.groups) || book.groups.length > 100) return false;
      const aaEntries = book.aaEntries ?? [];
      const aaMembers = book.aaMembers ?? [];
      if (!Array.isArray(aaEntries) || aaEntries.length > 52100
          || !aaEntries.every(group => (group.bills?.length === 1 && group.settled?.every(row => row.billId === group.bills[0].id))
            || (group.bills?.length === 0 && date(group.date) && Array.isArray(group.adjustments)
              && group.settled?.every(row => row.billId === undefined)))
          || !Array.isArray(aaMembers) || aaMembers.length > 30 || !unique(aaMembers, 'id')
          || !aaMembers.every(member => isObject(member) && isName(member.id) && isName(member.name) && member.name.length <= 40)
          || new Set(aaMembers.map(row => row.name.trim().toLowerCase())).size !== aaMembers.length
          || (book.aaSelfId !== undefined && !aaMembers.some(row => row.id === book.aaSelfId))) return false;
      for (const group of [...book.groups, ...aaEntries]) {
        if (!isObject(group) || !isAmount(group.id) || !isName(group.name) || !Array.isArray(group.members)
            || group.members.length < 2 || group.members.length > 30 || !unique(group.members, 'id')
            || !group.members.every(member => isObject(member) && isName(member.id) && isName(member.name))
            || new Set(group.members.map(member => member.name.trim().toLowerCase())).size !== group.members.length) return false;
        ids.push(group.id);
        const memberIds = new Set(group.members.map(member => member.id));
        if (group.selfId !== undefined && !memberIds.has(group.selfId)) return false;
        if (group.adjustments !== undefined && (!Array.isArray(group.adjustments)
            || group.adjustments.length > 30 || !unique(group.adjustments, 'member')
            || !group.adjustments.every(row => memberIds.has(row.member)
              && Number.isSafeInteger(row.cents) && Math.abs(row.cents) <= MAX_CENTS * 1000)
            || group.adjustments.reduce((sum, row) => sum + row.cents, 0) !== 0)) return false;

        if (!Array.isArray(group.bills) || group.bills.length > 500) return false;
        for (const bill of group.bills) {
          if (!isObject(bill) || !isAmount(bill.id) || !bill.id || !isName(bill.title) || !date(bill.date)
              || !isAmount(bill.total) || !bill.total || !SPLIT_MODES.includes(bill.mode)
              || (bill.category !== undefined && categoryTypes.get(bill.category) !== 'expense')
              || !validAllocation(bill.payments, memberIds, bill.total, true)
              || !validAllocation(bill.splits, memberIds, bill.total) || !isObject(bill.inputs)
              || !Object.entries(bill.inputs).every(([id, value]) => memberIds.has(id) && typeof value === 'string' && value.length <= 20)) return false;
          const entry = linkedAdvances.get(bill.id);
          if (bill.advanceMember !== undefined || entry) {
            const payment = bill.payments.find(row => row.member === bill.advanceMember);
            if (!entry || !payment || entry.type !== 'expense' || entry.cents !== payment.cents || entry.date !== bill.date) return false;
            linkedAdvances.delete(bill.id);
          }
          ids.push(bill.id);
        }

        if (!Array.isArray(group.settled) || group.settled.length > 500) return false;
        const billIds = new Set(group.bills.map(bill => bill.id));
        for (const payment of group.settled) {
          if (!isObject(payment) || !isAmount(payment.id) || !payment.id || !memberIds.has(payment.from)
              || !memberIds.has(payment.to) || payment.from === payment.to
              || (payment.billId !== undefined && !billIds.has(payment.billId))
              || !isAmount(payment.cents) || !payment.cents || !date(payment.date)) return false;
          const entry = linkedSettlements.get(payment.id);
          if (payment.selfId !== undefined || entry) {
            if (!entry || (payment.selfId !== payment.from && payment.selfId !== payment.to)
                || entry.type !== (payment.from === payment.selfId ? 'expense' : 'income')
                || entry.cents !== payment.cents || entry.date !== payment.date) return false;
            linkedSettlements.delete(payment.id);
          }
          ids.push(payment.id);
        }
      }
      if (linkedSettlements.size || linkedAdvances.size) return false;

      const schedules = book.schedules === undefined ? [] : book.schedules;
      if (!Array.isArray(schedules) || schedules.length > 60) return false;
      for (const schedule of schedules) {
        if (!isObject(schedule) || !isAmount(schedule.id) || !schedule.id || !isName(schedule.title)
            || !isAmount(schedule.cents) || !schedule.cents || !BOOK_TYPES.includes(schedule.type)
            || !isAmount(schedule.day) || schedule.day < 1 || schedule.day > 28 || !accountIds.has(schedule.account)
            || categoryTypes.get(schedule.category) !== schedule.type || (schedule.last !== null && !date(schedule.last))
            || typeof schedule.enabled !== 'boolean' || !isNote(schedule.note)) return false;
        ids.push(schedule.id);
      }

      if (book.cbudget !== undefined) {
        if (!isObject(book.cbudget)) return false;
        const budgets = Object.entries(book.cbudget);
        if (budgets.length > 80 || budgets.some(([id, cents]) => categoryTypes.get(id) !== 'expense' || !isAmount(cents) || !cents)) return false;
      }
      const scheduleIds = new Set(schedules.map(schedule => schedule.id));
      if (book.entries.some(entry => entry.auto !== undefined && !scheduleIds.has(entry.auto))) return false;
      return ids.every(id => id < book.seq) && new Set(ids).size === ids.length;
    } catch {
      return false;
    }
  }

  function split(total, members, mode = 'equal', inputs = {}) {
    if (!isAmount(total) || !total || !members.length || members.length > 30 || new Set(members).size !== members.length) {
      throw Error('请填写有效金额与参与人');
    }
    if (mode === 'exact') {
      const rows = members.map(member => ({ member, cents: money(inputs[member]) }));
      if (rows.some(row => row.cents === null) || rows.reduce((sum, row) => sum + row.cents, 0) !== total) {
        throw Error('分摊金额合计须等于总金额');
      }
      return rows;
    }
    if (!SPLIT_MODES.includes(mode)) throw Error('分摊方式无效');

    const weights = members.map(member => mode === 'equal' ? 100 : money(inputs[member]));
    if (weights.some(weight => weight === null) || !weights.some(Boolean)) throw Error('请填写有效份额');
    const sum = weights.reduce((left, right) => left + right, 0);
    if (mode === 'percent' && sum !== 10000) throw Error('百分比合计须为100%');

    const divisor = BigInt(sum);
    const rows = members.map((member, index) => {
      const numerator = BigInt(total) * BigInt(weights[index]);
      return { member, cents: Number(numerator / divisor), remainder: numerator % divisor, index };
    });
    const ranked = rows.slice().sort((left, right) => {
      if (left.remainder === right.remainder) return left.index - right.index;
      return left.remainder > right.remainder ? -1 : 1;
    });
    let remainingCents = total - rows.reduce((allocated, row) => allocated + row.cents, 0);
    for (const row of ranked) {
      if (!remainingCents) break;
      row.cents++;
      remainingCents--;
    }
    return rows.map(({ member, cents }) => ({ member, cents }));
  }

  function balances(group) {
    const rows = group.members.map(member => ({ ...member, paid: 0, share: 0, balance: 0 }));
    const members = new Map(rows.map(member => [member.id, member]));
    for (const bill of group.bills) {
      for (const payment of bill.payments) members.get(payment.member).paid += payment.cents;
      for (const share of bill.splits) members.get(share.member).share += share.cents;
    }
    for (const member of rows) member.balance = member.paid - member.share;
    for (const adjustment of group.adjustments ?? []) members.get(adjustment.member).balance += adjustment.cents;
    for (const payment of group.settled) {
      members.get(payment.from).balance += payment.cents;
      members.get(payment.to).balance -= payment.cents;
    }
    return rows;
  }

  function settlements(group) {
    return pairBalances(balances(group));
  }

  function pairBalances(rows) {
    const debtors = rows.filter(row => row.balance < 0).map(row => ({ id: row.id, left: -row.balance }));
    const creditors = rows.filter(row => row.balance > 0).map(row => ({ id: row.id, left: row.balance }));
    const payments = [];
    let debtorIndex = 0;
    let creditorIndex = 0;
    while (debtorIndex < debtors.length && creditorIndex < creditors.length) {
      const debtor = debtors[debtorIndex];
      const creditor = creditors[creditorIndex];
      const cents = Math.min(debtor.left, creditor.left);
      payments.push({ from: debtor.id, to: creditor.id, cents });
      debtor.left -= cents;
      creditor.left -= cents;
      if (!debtor.left) debtorIndex++;
      if (!creditor.left) creditorIndex++;
    }
    return payments;
  }

  function feeQuotes(group) {
    const bills = [...group.bills].sort((a, b) => a.id - b.id);
    const remaining = bills.map(bill => new Map(balances({
      ...group,
      bills: [bill],
      settled: group.settled.filter(payment => payment.billId === bill.id),
    }).map(row => [row.id, row.balance])));

    // Older group-level payments count against the earliest remaining shares
    // for each member, even when the group transfer paired different members.
    function applyGroupPayment(member, cents, sign) {
      for (const shares of remaining) {
        const balance = shares.get(member);
        const applied = Math.min(cents, Math.max(0, sign * balance));
        shares.set(member, balance - sign * applied);
        cents -= applied;
        if (!cents) break;
      }
    }
    for (const payment of group.settled) {
      if (payment.billId !== undefined) continue;
      applyGroupPayment(payment.from, payment.cents, -1);
      applyGroupPayment(payment.to, payment.cents, 1);
    }

    // Each fee can use only its part of the outstanding group balance.
    // Allocate that balance in creation order so quotes never overlap.
    const net = new Map(balances(group).map(row => [row.id, row.balance]));
    const quotes = new Map();
    for (const [index, bill] of bills.entries()) {
      const quote = pairBalances([...remaining[index]].map(([member, balance]) => {
        const available = net.get(member);
        return { id: member, balance: balance < 0
          ? Math.max(balance, Math.min(available, 0))
          : Math.min(balance, Math.max(available, 0)) };
      }));
      quotes.set(bill.id, quote);
      for (const payment of quote) {
        net.set(payment.from, net.get(payment.from) + payment.cents);
        net.set(payment.to, net.get(payment.to) - payment.cents);
      }
    }
    return { quotes, net };
  }

  function feeSettlements(group, id) {
    if (group.bills.length === 1 && group.bills[0].id === id
        && (group.adjustments !== undefined || group.settled.every(row => row.billId !== undefined))) {
      // A standalone bill's migration adjustments and payments already apply
      // to the whole bill, including any carried balance.
      return settlements(group);
    }
    return feeQuotes(group).quotes.get(id) ?? [];
  }

  function totals(book, month) {
    let income = 0;
    let expense = 0;
    let count = 0;
    for (const entry of book.entries) {
      if (month && !entry.date.startsWith(month)) continue;
      count++;
      if (entry.type === 'income') income += entry.cents;
      if (entry.type === 'expense') expense += entry.cents;
    }
    return { income, expense, net: income - expense, count };
  }

  const rules = { empty, valid, money, split, balances, settlements, feeSettlements, feeQuotes, expandCategories, totals, date, STATUS_ICONS, STATUS_TEXT_COLORS, PRESET_LIMIT, ENTRY_LIMIT };
  if (typeof module === 'object' && module.exports) module.exports = rules;
  else root.LedgerRules = rules;
})(globalThis);
