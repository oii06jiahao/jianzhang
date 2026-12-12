import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'ledger_icons.dart';
import 'page_ui.dart';

const _socialIcons = [
  (
    'X（Twitter）',
    Glyph([
      GlyphPath(
        'M4 4h4l12 16h-4L4 4zM20 4l-6.6 7.6M4 20l6.4-7.4',
        role: GlyphRole.line,
      ),
    ]),
    '短帖',
    Glyph([
      GlyphPath(
        'M6 5h12a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-7l-5 3v-3a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2ZM8 9h8m-8 4h5',
      ),
    ]),
    '本想发一条动态，余额先把我限流了。',
  ),
  (
    'YouTube',
    Glyph([
      GlyphBox(2.5, 6, 21.5, 18, 3, role: GlyphRole.line),
      GlyphPath('M10 9l5 3-5 3z', solid: true),
    ]),
    '视频播放 · 0:00',
    LedgerIcons.play,
    '今日更新《我的预算是怎样花光的》。',
  ),
  (
    'Instagram',
    Glyph([
      GlyphBox(3.5, 3.5, 20.5, 20.5, 5, role: GlyphRole.line),
      GlyphCircle(12, 12, 3.8, role: GlyphRole.line),
      GlyphCircle(17.2, 6.8, 1, solid: true),
    ]),
    '照片滤镜',
    Glyph([
      GlyphBox(4, 4, 20, 20, 3, role: GlyphRole.line),
      GlyphCircle(9, 9, 1.5, role: GlyphRole.line),
      GlyphPath('m4 17 5-5 4 4 3-3 4 4'),
    ]),
    '给余额套了滤镜，看起来还是没钱。',
  ),
  (
    'Facebook',
    Glyph([
      GlyphPath(
        'M14 22v-9h3l.5-3H14V8c0-1 .3-1.6 1.7-1.6H18V3.7c-.7-.1-1.8-.2-3-.2-3 0-5 1.8-5 5.1V10H7v3h3v9z',
        solid: true,
      ),
    ]),
    '点赞',
    Glyph([
      GlyphBox(3.5, 10, 8, 20, 1.3, role: GlyphRole.line),
      GlyphPath(
        'M8 19h9a2 2 0 0 0 2-1.6l1.2-5.2A2 2 0 0 0 18.3 10H15V6a2 2 0 0 0-2-2l-5 7',
      ),
    ]),
    '朋友给这份预算点了赞，余额没有跟上。',
  ),
  (
    'TikTok',
    Glyph([
      GlyphPath(
        'M13 3h3c.2 2.7 1.8 4.1 4.2 4.5V11a8 8 0 0 1-4.2-1.4V16a5 5 0 1 1-5-5v3a2 2 0 1 0 2 2V3z',
        solid: true,
      ),
    ]),
    '原声 · 循环播放',
    Glyph([GlyphPath('M4 10v4m4-7v10m4-13v16m4-13v10m4-7v4')]),
    '短视频还在循环，金币已经下班。',
  ),
];

const _guide = [
  (
    '记账与查找',
    [
      '点账本上的「＋」，输入金额。按需选择收支类型、分类和账户，再保存。长按悬浮球可以拖动。',
      '点账目即可编辑。用月份、收支筛选或搜索查找记录。左滑露出删除按钮，误删后可点提示撤销。',
      '转账需要两个不同的账户。只有一个账户时，可从录入页添加转入账户，再返回继续。',
      '在「设置 → 习惯预设」保存常用条目，录入时点备注框旁的图标套用。要设定每次打开的初始选项，进入「录入默认值」。',
    ],
  ),
  (
    'AA 分账',
    [
      '在 AA 账单打开「成员管理」，添加常用成员，并选定本人。之前有未入账的本人垫付时，可核对每笔金额并选择实际付款账户，确认后会补记到原付款日期。',
      '记支出时点「AA 分摊」，或从 AA 页点「添加 AA 账目」。先进入「参与成员」选人并确认，再选择付款人和分摊方式。本人垫付时，选定实际付款账户后会记为支出。自己的身份在成员管理设置。',
      '实际收到或付出款项后，右滑那笔 AA 账目。两人账目可直接结清，三人及以上先显示结清进度。也可以从成员管理进入「待结清款项」，点对应的收付款。',
      '还没标记本人时，结清可以点「去设定」，也可以仅记录这笔 AA 的结清。点开成员可查看待收、待付金额及已结清资金流向。',
    ],
  ),
  (
    '预算与定期收支',
    [
      '在「设置 → 预算」配置总月预算或分类预算，到「统计」查看使用进度。将预算金额设为 0 可以关闭该预算。',
      '在「设置 → 定期收支」添加方案，每月日期可设为 1 至 28 日。启用后，应用会在账本加载时补记到期账目。',
    ],
  ),
  (
    '导入账目',
    [
      '在微信支付或支付宝导出个人对账账单，到「设置 → 导入账目」选择 CSV、XLSX 或 ZIP 文件。加密 ZIP 使用平台提供的解压密码。',
      '选择「识别账单截图」可在设备上识别图片。确认金额、日期、收支和实际付款账户，再勾选入账。误导入时可点击提示撤销整批。',
    ],
  ),
  (
    '备份与换机',
    [
      '在「设置 → 备份」导出账本，并把 JSON 文件保存到换机后仍能访问的位置。',
      '在新设备打开同一页面并选择备份文件。若设备已有账本，先导出当前备份，再确认导入以替换现有账本。',
    ],
  ),
];

const _questions = [
  (
    '账单导入为什么跳过部分流水？',
    ['已导入的流水、未完成的交易和不计收支的项目会跳过。截图和手动账目有相同金额、日期和备注时，应用会标记疑似重复，由你决定是否导入。'],
  ),
  (
    '怎么调整 AA 在账本中的显示？',
    [
      '在「设置 → 关联账本」选择归档分组、账目名称、日期说明和来源文字，预览会即时更新。AA 收支可以按入账日期、原账日期或同一张 AA 账单归档。统计按实际入账日期计算。',
    ],
  ),
  (
    '本人垫付后，账本金额怎么算？',
    [
      '账本按真实收付款记账。例如你先垫付 ¥120，之后收回 ¥80，账本显示 ¥120 支出和 ¥80 收入，合计净支出 ¥40。AA 页单独显示你应承担的份额和待收、待付金额。',
    ],
  ),
  (
    '旧 AA 费用为什么显示待补记？',
    [
      '在「AA 账单 → 成员管理」选择本人，或重新点选当前本人，可查看待补记的垫付款。核对金额及对应账户后确认入账。',
      '如果已经手动记过同一笔支出，先返回核对账本。补记金额是本人实际垫付的部分。',
    ],
  ),
  (
    '旧账单组迁移到哪里了？',
    ['原来的费用已逐笔迁移到 AA 账目列表。原组的统一结清或抵扣结余会保留为「原组结清」，账本里的收支和账户余额保持原样。'],
  ),
  (
    '怎么修改或撤销 AA 入账？',
    [
      '打开对应 AA 账目编辑。已有结清记录时，先撤销相关结清，再修改金额、分摊或删除这笔 AA。账本里的关联条目可调整账户、分类和备注。',
      '在「结清记录」里左滑并点「删除」可撤销。关联账目会同步移除，款项会重新计入待结清。',
    ],
  ),
  ('为什么滑动后操作没有展开？', ['可左右滑的成员行和费用行，两边都需要拖过同样的距离。松手后，点露出的操作按钮。短滑会让条目回到原位。']),
  (
    '为什么 AA 已结清，账本没有收支？',
    ['只有结清时已经设为本人，且本人是付款方或收款方，才会生成关联账目。之后设置本人，需要手动处理先前的结清账目。'],
  ),
  ('成员改名或移除后，旧账目会变吗？', ['常用成员名单用于之后的录入。已保存的 AA 账目会保留原来的成员姓名、分摊及付款记录。']),
  (
    '换手机后看不到原账本怎么办？',
    ['简账把数据保存在设备本机。用旧设备导出的 JSON 文件，从「设置 → 备份」预览并导入；重复导入同一份备份会被拦截。'],
  ),
  ('液态玻璃卡顿时怎么调整？', ['在「设置 → 液态玻璃」切换到「标准」或「无」。配色可以在「外观模式」选择跟随系统、浅色或深色。']),
];

class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.version});

  final String version;

  @override
  Widget build(BuildContext context) => DetailPage(
    title: '关于简账',
    children: [
      roundedGroup(context, [
        rowAction(
          title: '操作教程',
          leading: const GlyphIcon(LedgerIcons.book),
          onTap: () => _openHelp(context, '操作教程', _guide, ordered: true),
        ),
        rowAction(
          title: '常见问题',
          leading: const GlyphIcon(LedgerIcons.info),
          onTap: () => _openHelp(context, '常见问题', _questions),
        ),
      ]),
      const SizedBox(height: 16),
      roundedGroup(context, [
        rowAction(title: '版本', trailing: Text(version)),
        rowAction(title: '账本', subtitle: '数据保存在本机，可导出备份。'),
        rowAction(title: '开源许可', trailing: const Text('GPL-3.0')),
        rowAction(title: '组件与素材来源', onTap: () => _openCredits(context)),
      ]),
      const SizedBox(height: 24),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (name, icon, feature, motif, joke) in _socialIcons)
            prism.IconButton(
              tooltip: name,
              style: const prism.ButtonStyle(fixedSize: Size.square(44)),
              icon: GlyphIcon(icon, size: 21, fill: 0),
              onPressed: () => _openSocial(context, name, feature, motif, joke),
            ),
        ],
      ),
    ],
  );
}

void _openCredits(BuildContext context) {
  Navigator.of(context).push(
    editorRoute<void>(
      context,
      (page) => DetailPage(
        title: '组件与素材来源',
        children: [
          roundedGroup(page, [
            rowAction(title: '界面组件', subtitle: 'Prism UI · FlClash'),
            rowAction(
              title: '批量导入',
              subtitle: 'File Picker · csv · excel · Zip4j',
            ),
            rowAction(
              title: '截图识别',
              subtitle: 'Google ML Kit 中文模型 · Flutter ML Kit 插件',
            ),
            rowAction(title: '记账音效', subtitle: '简账原创合成 · Android SoundPool'),
          ]),
        ],
      ),
    ),
  );
}

void _openSocial(
  BuildContext context,
  String name,
  String feature,
  Glyph motif,
  String joke,
) {
  prism.showFloatingDialog<void>(
    context: context,
    child: Builder(
      builder: (dialog) => prism.AlertDialog(
        title: '404 not fund',
        centerTitle: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 80,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cardFill(dialog),
                borderRadius: BorderRadius.circular(14),
              ),
              child: GlyphIcon(
                motif,
                size: 28,
                color: prism.Theme.of(dialog).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text('$name · $feature', textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(joke, textAlign: TextAlign.center),
          ],
        ),
        actions: [
          prism.TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('记下了'),
          ),
        ],
      ),
    ),
  );
}

void _openHelp(
  BuildContext context,
  String title,
  List<(String, List<String>)> topics, {
  bool ordered = false,
}) {
  Navigator.of(context).push(
    editorRoute<void>(
      context,
      (page) => DetailPage(
        title: title,
        children: [
          roundedGroup(page, [
            for (final (topic, paragraphs) in topics)
              rowAction(
                title: topic,
                onTap: () => Navigator.of(page).push(
                  editorRoute<void>(
                    page,
                    (article) => DetailPage(
                      title: topic,
                      children: [
                        roundedGroup(article, [
                          for (final (index, paragraph) in paragraphs.indexed)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                ordered
                                    ? '${index + 1}. $paragraph'
                                    : paragraph,
                                style: const TextStyle(height: 1.55),
                              ),
                            ),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
          ]),
        ],
      ),
    ),
  );
}
