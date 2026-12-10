/* The ledger and AA use integer cents for validation, totals and allocation. */
(function (root) {
  const MAX_CENTS = 99999999999;
  const BOOK_TYPES = ['income', 'expense'];
  const SPLIT_MODES = ['equal', 'exact', 'shares', 'percent'];
  const STATUS_ICONS = ['spark', 'sun', 'moon', 'heart', 'clock', 'check'];
  const PRESET_LIMIT = 24;
  const CURRENCY = /^\d{1,9}(?:\.\d{1,2})?$/;
  const SIGNED_CURRENCY = /^-?\d{1,9}(?:\.\d{1,2})?$/;

  const isObject = value => value && typeof value === 'object' && !Array.isArray(value);
  const isAmount = value => Number.isSafeInteger(value) && value >= 0 && value <= MAX_CENTS;
  const isName = value => typeof value === 'string' && value.trim().length > 0 && value.length <= 40;
  const isNote = value => typeof value === 'string' && value.length <= 240;
  const unique = (rows, key) => new Set(rows.map(row => row[key])).size === rows.length;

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
    return {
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
      if (book.headerStatus !== undefined) {
        const status = book.headerStatus;
        if (!isObject(status) || !['custom', 'hidden', 'medal'].includes(status.mode)) return false;
        if (status.mode === 'custom' && (!STATUS_ICONS.includes(status.icon) || !isName(status.text) || status.text.length > 28)) return false;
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
      if (!Array.isArray(book.entries) || book.entries.length > 5000) return false;
      for (const entry of book.entries) {
        if (!isObject(entry) || !isAmount(entry.id) || !entry.id || !isAmount(entry.cents) || !entry.cents
            || !date(entry.date) || !isNote(entry.note) || !accountIds.has(entry.account)
            || (entry.auto !== undefined && !isAmount(entry.auto))) return false;
        const validType = BOOK_TYPES.includes(entry.type)
          ? categoryTypes.get(entry.category) === entry.type
          : entry.type === 'transfer' && accountIds.has(entry.to) && entry.to !== entry.account;
        if (!validType) return false;
        ids.push(entry.id);
      }

      if (!Array.isArray(book.groups) || book.groups.length > 100) return false;
      for (const group of book.groups) {
        if (!isObject(group) || !isAmount(group.id) || !isName(group.name) || !Array.isArray(group.members)
            || group.members.length < 2 || group.members.length > 30 || !unique(group.members, 'id')
            || !group.members.every(member => isObject(member) && isName(member.id) && isName(member.name))
            || new Set(group.members.map(member => member.name.trim().toLowerCase())).size !== group.members.length) return false;
        ids.push(group.id);
        const memberIds = new Set(group.members.map(member => member.id));

        if (!Array.isArray(group.bills) || group.bills.length > 500) return false;
        for (const bill of group.bills) {
          if (!isObject(bill) || !isAmount(bill.id) || !bill.id || !isName(bill.title) || !date(bill.date)
              || !isAmount(bill.total) || !bill.total || !SPLIT_MODES.includes(bill.mode)
              || !validAllocation(bill.payments, memberIds, bill.total, true)
              || !validAllocation(bill.splits, memberIds, bill.total) || !isObject(bill.inputs)
              || !Object.entries(bill.inputs).every(([id, value]) => memberIds.has(id) && typeof value === 'string' && value.length <= 20)) return false;
          ids.push(bill.id);
        }

        if (!Array.isArray(group.settled) || group.settled.length > 500) return false;
        for (const payment of group.settled) {
          if (!isObject(payment) || !isAmount(payment.id) || !payment.id || !memberIds.has(payment.from)
              || !memberIds.has(payment.to) || payment.from === payment.to
              || !isAmount(payment.cents) || !payment.cents || !date(payment.date)) return false;
          ids.push(payment.id);
        }
      }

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
    for (const payment of group.settled) {
      members.get(payment.from).balance += payment.cents;
      members.get(payment.to).balance -= payment.cents;
    }
    return rows;
  }

  function settlements(group) {
    const rows = balances(group);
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

  const rules = { empty, valid, money, split, balances, settlements, totals, date, STATUS_ICONS, PRESET_LIMIT };
  if (typeof module === 'object' && module.exports) module.exports = rules;
  else root.LedgerRules = rules;
})(globalThis);
