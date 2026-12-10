# 简账：试点版接手综述与十项改动方案（决策版）

> **实施状态（2026-12-09 晚）**：10 项均已落地；旧 WebView 已物理删除，共享规则/存储迁到 `shared/`；`build-pilot-apk.ps1` 改用 `sign-apk.ps1` 签名；菜单入口改为「关于简账」。本文件以下章节保留为决策与实现依据，若与当前源码冲突，以源码与 `README.md` 为准。
>
> **验证**：`flutter analyze` 无问题；`flutter test` 2 项通过；`node --test tests/book.test.cjs tests/pilot-rules.test.cjs tests/ledger-rules.test.mjs` 13 项通过；`build/Jianzhang-pilot.apk` 17,999,416 字节，v2/v3 签名校验通过，包内包含 `assets/ledger-rules.js`、`assets/book.js`、`assets/pilot-rules.*`。

> 2026-12-09 范围决策：
>
> 1. **旧版账本退场**：删除“旧版账本”入口、`openLegacy` 桥接与相关状态；“旧版账本”菜单替换为“关于简账”（版本 + 开源许可）。
> 2. 第 1 项：**底部导航栏右侧的独立 tool**（不是顶栏按钮）。
> 3. 第 7 项横排的是**分类 chips**（餐饮/交通/购物…），不是“支出/收入”类型。
> 4. 第 8 项**只改试点**。
> 5. 第 6 项**只改新账本**，不迁移旧账本。
> 6. 第 10 项试点保持**两档**（标准/高质量）。
>
> 结论先行：**Flutter 试点（1.22.0+26）是唯一产品 UI；WebView 旧版已删除。**

---

## 1. 现状

### 1.1 试点是唯一产品 UI

| 层 | 位置 | 状态 |
|---|---|---|
| Flutter 试点 | `pilot/` | 主线，1.22.0+26 |
| 共享规则 | `shared/ledger/ledger-rules.js`、`shared/ledger/book.js` | 仍在使用，Gradle 作为额外 assets 源 |
| 共享存储 | `shared/java/com/jianzhang/ledger/LedgerFiles.java`、`BackupFiles.java` | 仍在使用，原子写 `jianzhang-v1.json` |
| WebView 旧版 | 原 `app/`、`MainActivity.java`、`build-apk.ps1` | **已物理删除**，完整源码在 `.backup/pre-webview-retire-20261209.tar.gz` |

`pilot/android/app/build.gradle.kts` 的 `sourceSets` 现在指向 `shared/java` 与 `shared/ledger`；修改共享规则后直接重新构建试点即可。

### 1.2 试点的关键对象

```
main.dart                 JianzhangApp / LedgerPage：四 Tab 壳、顶栏、导航栏、账本列表
ledger.dart               Record/Ledger/LedgerSession/LedgerStorage（MethodChannel 桥）
page_ui.dart              EditorPage、DetailPage、roundedGroup、choice、swipeRemove
entry_editor.dart         记一笔/编辑账目表单
shared_page.dart          AA 账单组、组详情、添加/编辑费用
settings_page.dart        设置首页与设置二级页
statistics.dart           统计内容
ledger_icons.dart         24 单位网格的线性图标（Dart）
account_icons.dart        现金/微信/支付宝品牌图标
vendor/prism_ui/          vendored Prism UI（GPL，FlClash 0.9.3 派生）
lib/upstream/             上游 Scaffold/SearchBar 等壳组件
```

- `LedgerSession extends ValueNotifier<Ledger?>`：账本内存态 + `busy` + `mutate`。
- `Ledger`：对 `book` 的只读包装，提供 `rows`、`search`、账户余额、统计。
- `LedgerStorage`：`MethodChannel('jianzhang/ledger')`，方法含 `load/save/remove/undo/setting/preset/readBackup/writeBackup`；退场后不再有 `openLegacy`。
- `PilotActivity`：启动隐藏 WebView 加载 `pilot-rules.html`，把 `LedgerRules`/`Book` 作为 JS 运行时；Flutter 侧的账本操作都转成 JS 调用。玻璃强度走 `SharedPreferences("flutter-ui")` 的 `glass` 键，默认 `ultra`。

### 1.3 数据流

```
Flutter UI
  → LedgerSession.mutate
    → LedgerStorage (MethodChannel)
      → PilotActivity.pilotLedger(...)
        → WebView 中的 Book / LedgerRules
          → PilotNative.read()/write()
            → LedgerFiles 原子写 jianzhang-v1.json
```

共享规则是唯一事实来源：分类种子、校验、金额/分摊/结算、撤销、备份格式都在 `ledger-rules.js` + `book.js`。UI 层只做展示和交互，不复制业务规则。

### 1.4 页面编排

```
账本（tab 0）
  ├─ 顶栏：账本名 / 状态行 / 搜索 / 菜单（备份与恢复）
  ├─ 期间：月份下拉 + 全部/支出/收入 分段
  └─ 按日分组的账目卡片
       ├─ 点击行 → 编辑账目（独立页）
       └─ 左滑 → 露出删除区（不直接删除）
统计（tab 1）
AA 账单（tab 2）
  ├─ 账单组列表
  └─ 组详情 → 费用列表 → 添加/编辑费用（独立页）
设置（tab 3）
  ├─ 记账：预算、账户、分类
  ├─ 效率：习惯预设、定期收支
  ├─ 外观：液态玻璃、顶栏状态
  └─ 数据：备份
```

### 1.5 设计原则

1. **账本按日成卡**：同一天的明细、分隔线、左滑删除共用一个 22 圆角容器。
2. **表单独立成页**：记一笔、费用编辑、设置表单、备份确认都用 `EditorPage`/独立页，不退回底部 sheet；小选择器才用弹层。
3. **玻璃只上导航层**：内容卡片用标准表面，不在玻璃上再叠玻璃；菜单从触发控件 origin 展开；统一弹簧 `frequency 20 / damping .9`。
4. **共享规则不复制**：分类、校验、金额/分摊逻辑只在 `shared/ledger` 维护，试点通过隐藏 WebView 执行。

### 1.6 测试与构建

- `tests/ledger-rules.test.mjs`：规则、金额、分摊、结算、撤销。
- `tests/pilot-rules.test.cjs`：共享存储、校验、撤销。
- `pilot/test/ledger_flow_test.dart`：入口、左滑、导航玻璃、AA/设置流程。
- 发布构建：`build-pilot-apk.ps1` 调 `flutter build apk`，再由 `sign-apk.ps1` 做 zipalign + apksigner；`build-apk.ps1` 已删除。
- Node 规则测试没有断言默认分类数量/名称，分类种子变更需补新账本断言与旧账本“原样保留”断言。

---

## 2. 旧版账本退场

### 2.1 产品入口

旧版入口已移除。`pilot/lib/main.dart` 顶栏菜单现在是：

```dart
menuItems: [
  prism.PopupMenuItem(
    label: '关于简账',
    glyph: LedgerIcons.info,
    onPressed: _openAbout,
  ),
],
```

`_openAbout` 打开一个独立 `DetailPage`，显示：

- 版本 `1.22.0` 与运行形态（Flutter 试点）；
- 账本存储位置（本机 JSON，与旧版共用 `jianzhang-v1.json`）；
- 界面组件 `prism_ui` 及其 GPL-3.0 许可说明。

选择“关于简账”的理由：项目 vendored 了 GPL 的 `prism_ui`，许可证信息应有可访问入口；它不占用 tab，也不会引入空帮助页。旧版“备份与恢复”入口仍可从设置页进入，未丢失。

### 2.2 代码清理清单

已执行（产品入口与桥接）：

| 文件 | 处理 |
|---|---|
| `pilot/lib/main.dart` | 删除 `_openingLegacy`、生命周期重置、`_openLegacy`；菜单改为“关于简账” |
| `pilot/lib/ledger.dart` | 删除 `openLegacy(String tab)` |
| `pilot/android/.../PilotActivity.java` | 删除 `legacy` 分支与 `MainActivity` 启动 Intent |
| `pilot/lib/ledger_icons.dart` | 新增 `info` glyph |

已执行的物理退场：

- 备份：`.backup/pre-webview-retire-20261209.tar.gz`（含删除前的 `app/`、`pilot/`、`tests/`、`docs/`、`README.md`、旧构建脚本）。
- 共享规则迁到 `shared/ledger/ledger-rules.js`、`shared/ledger/book.js`；Gradle `assets.srcDir("../../../shared/ledger")`。
- `LedgerFiles.java` 迁到 `shared/java/com/jianzhang/ledger/`；`MainActivity.readBackup` 抽出为 `BackupFiles.read`。
- `app/res/drawable/launcher.xml` 复制到 `pilot/android/app/src/main/res/drawable/`。
- `pilot/android/app/build.gradle.kts` 只引用 `shared/java`、`shared/ledger`，不再引用 `app/`。
- `AndroidManifest.xml` 删除 `.MainActivity`，只留 `.PilotActivity`。
- 测试改读 `shared/ledger`；`pilot/test/ledger_flow_test.dart` 已去掉旧版/`Dismissible` 断言。
- 物理删除 `app/` 与 `build-apk.ps1`。
- 签名拆到 `sign-apk.ps1`；`build-pilot-apk.ps1` 调用它。

模板/资源仍保留在 `pilot/android/app/src/main/res/`，不再从旧版目录引入。

### 2.3 共享规则保留

旧版 UI 退场不等于规则退场。`shared/ledger/ledger-rules.js` 和 `shared/ledger/book.js` 仍是：

- 新账本分类种子的唯一定义；
- 旧账本读取/校验的唯一定义；
- 备份导入导出的唯一定义；
- 试点隐藏 WebView 的运行时。

所以第 6 项改分类只改这里；不要因为“删旧版”而把规则复制进 Dart。

### 2.4 退场验收

- 已删除 `openLegacy`、`_openingLegacy`、`fromPilot`、`initialTab`、`legacy` 分支；`app/`、`MainActivity.java`、`build-apk.ps1` 已物理删除。
- 覆盖安装后仍读同一份 `jianzhang-v1.json`；账目/账户/预算/分组/备份字段不变。
- APK 只声明 `com.jianzhang.ledger.PilotActivity`；`assets/ledger-rules.js`、`assets/book.js`、`assets/pilot-rules.*` 均在包内。
- 发布脚本只产出 `build/Jianzhang-pilot.apk`，并做 v2/v3 签名校验。
- 如需回滚，解压 `.backup/pre-webview-retire-20261209.tar.gz`；项目不是 git 仓库，删除不可逆。

---

## 3. 十项修改方案

### 3.1 第 1 项：记一笔入口改为导航栏右侧 tool

**现状**

- `pilot/lib/main.dart:395-461` 把 `+` 放在 `upstream.Scaffold.primaryAction`，只在 tab 0 出现。
- `NavigationDock` 构造函数（`navigation_dock.dart:311-323`）只有 `destinations/selectedIndex/onSelected/lensShadow`，没有 trailing。
- Web 旧版曾有 58px 右侧 FAB，但已退场，不作为实现依赖。

**方案**

1. 扩展 `NavigationDock`：
   ```dart
   const NavigationDock({
     required this.destinations,
     required this.selectedIndex,
     required this.onSelected,
     this.lensShadow = true,
     this.trailing,
     this.trailingGap = 8,
   });
   ```
2. 布局从“单个 Flexible”改为：
   ```dart
   Row(
     mainAxisAlignment: MainAxisAlignment.center,
     crossAxisAlignment: CrossAxisAlignment.stretch,
     children: [
       Flexible(child: _HitSlop(child: ConstrainedBox(... FloatingNavigationBar))),
       if (trailing != null) ...[
         SizedBox(width: trailingGap),
         SizedBox(width: 58, child: Center(child: trailing)),
       ],
     ],
   )
   ```
   `heightOf` 仍为 62，58 的 tool 能放进同一基线；`insetOf` 不变。
3. 新建 `EntryTool`（`pilot/lib/entry_tool.dart`）：
   - 58×58 圆形，accent 前景；
   - `ElasticPress` 缩放反馈；
   - `Semantics(button: true, label: '记一笔')` + `Tooltip`；
   - `onPressed` 在 `session.value == null || fault || busy` 时为 null。
4. `main.dart`：
   ```dart
   foot: NavigationDock(
     ...,
     trailing: EntryTool(onPressed: _canEdit ? () => _edit(null) : null),
   )
   ```
   删除 tab 0 的 `primaryAction` 加号；tab 2 的“新建账单组”从顶栏 `+` 移到组列表的空态/列表头按钮，避免两个 `+` 语义冲突。
5. 小屏：320 dp 时 tool 缩到 52、gap 6、dock 外边距 16；导航项仍保证 48 触控。360/412 走默认。

**验收**

- 320/360/412 宽，4 个 tab + tool 不溢出、不重叠；
- tool 与胶囊底边、圆角、阴影同一基线；
- 键盘弹出时 dock 和 tool 一起隐藏；
- TalkBack 读出“记一笔”，禁用态可感知；
- 任意 tab 都能一键进记一笔。

---

### 3.2 第 2 项：长按导航栏，胶囊下透视错误

**现状**

- `navigation_dock.dart:254-286` 的 `_DockSurface` 已经把整条 dock 包在一层 `LiquidGlass(style: LiquidGlassStyle.pill)` 里。
- 长按/拖动抬起时（`_lifted`），`navigation_dock.dart:1502-1533` 又叠了一个 `_GlassLens`：独立的 `LiquidGlass(style: LiquidGlassStyle.lens)`。
- `navigation_dock.dart:1551-1606` 的 `_LensContent` 在 `ClipPath` 里再叠第二个 `LiquidGlass(style: LiquidGlassStyle.lensContent)`，只把目标文字/图标裁出来。
- `LiquidGlassHost` 每帧只抓一次**页面背景**，所有 pane 共用这张 backdrop；嵌套 pane 读不到外层 dock 已经合成的玻璃表面。抬起胶囊里出现的是“页面内容”，而不是“导航栏的玻璃”。
- 静止态的 `_Lens` 只是 tint，所以问题只在长按/拖动抬起时明显。
- 设计文档 `docs/liquid-glass-plan.md` 已写“玻璃上不再叠玻璃”，这里是实现违背规范。

**判断**

这是渲染层级错误：把胶囊当成了第二块独立玻璃。正确模型是“同一块玻璃上鼓起一个包”，胶囊应继承 dock 材质。

**方案（推荐 A）**

A. **同材质高光**

1. 删除 `_GlassLens`，以及 `_LensContent` 里的第二个 `LiquidGlass`。
2. 抬起胶囊改为：
   - 填充：`style.tint` 提高 alpha（如 `.85 → .92`），或叠一层 tint `DecoratedBox`；
   - 边缘：1.3px rim，颜色取 `style.rim`；
   - 内侧：顶部高光 + 底部 `endShade`，用 `BoxDecoration(gradient: LinearGradient(...))`；
   - 内容：保留 `ClipPath` + `saveLayer` + 放大/视差（`_LensContent` 的 warp），因为“内容被放大”是透镜感的主要来源，和背景采样是两件事。
3. 调 `_Lens` 的 platter 透明度和 `lift` 曲线：抬起时不要淡到 0，保留底色，避免“突然透明露出页面”。
4. 代码里 dock 内只剩一层 `LiquidGlass`。

B. **可选增强**：如果坚持胶囊里要看到被折射的导航栏图标，在 `ClipPath` 内放 `BackdropFilter(filter: ImageFilter.matrix(...))`，采样同一 layer 下方的导航栏内容，再叠 tint/rim。代价是缩放中心要手算、低端机有合成开销，且只能放大/模糊，做不了位移折射。建议先 A，视觉验收后再决定。

不推荐：dock 先 `toImage` 再给胶囊当 backdrop（每帧异步、拖动糊/抖）；扩展 `LiquidGlassHost` 做嵌套捕获（改动渲染器最大，收益不如 A）。

**验收**

- 长按/拖动时，胶囊里不再出现页面文字/图片，只出现 dock 的 tint、rim 和目标图标放大；
- 抬起/落下无闪烁、无“透明洞”；
- 60fps（profile）拖动不新增 jank；
- 代码里 dock 内只有一层 `LiquidGlass`。

---

### 3.3 第 3 项：账目高度与容器分界线区域不一致

**现状**

- `pilot/vendor/prism_ui/lib/divider.dart:5-23`：`Divider` 默认 `height: 16`，build 是 `SizedBox(height: 16)`，中间画 1px 线。
- `pilot/lib/main.dart:505-571`：每行 `ClipRSuperellipse → Column[ if index>0 Padding(horizontal 14, Divider()), _row ]`。
- `_row` 的 `prism.ListRow` 默认 `minHeight = 56`（`list_row.dart:26`、`metrics.dart:21`）。
- 两行实际占 **56 + 16 = 72**；分界线画在 16px 带中间，上下各约 7.5px。行高 56 与视觉区域 72 不一致；点击/选中 wash 只覆盖 56，视觉带却是 72。
- `page_ui.dart:46-65` 的 `roundedGroup` 也用同样的 `Padding + Divider`，设置/AA 卡片同样中招。

**判断**

分隔线被当成了布局子项，而不是行的装饰。修复目标不是“把 Divider 调成 1px”，而是**让分隔线不占布局高度**。

**方案**

1. 不要新增“零高度 Divider”组件——`CustomPaint` 的 size 为 0 时画不出线。正确做法是**包住整行，用 foregroundPainter 在行底画线**：
   ```dart
   class RowLine extends StatelessWidget {
     const RowLine({required this.show, required this.child, this.inset = 14});
     @override
     Widget build(BuildContext context) {
       return CustomPaint(
         foregroundPainter: show ? _InsetLinePainter(inset: inset) : null,
         child: child,
       );
     }
   }

   class _InsetLinePainter extends CustomPainter {
     @override
     void paint(Canvas canvas, Size size) {
       final y = size.height - 0.5;
       canvas.drawLine(Offset(inset, y), Offset(size.width - inset, y), paint);
     }
   }
   ```
   `CustomPaint` 的尺寸由 child 决定，painter 不参与布局，所以行高仍是 56；线画在行内底部，不额外占 1px。若不需要 14px 内缩，也可以直接用 `DecoratedBox(position: DecorationPosition.foreground, decoration: BoxDecoration(border: Border(bottom: ...)))`。
2. 行结构改为：
   ```dart
   ClipRSuperellipse(
     key: ValueKey(id),
     child: RowLine(
       show: index > 0,
       child: _row(...),
     ),
   )
   ```
   `ListRow` 显式 `minHeight: 56`，不要额外 `padding.vertical`。`roundedGroup` 的每一行也同样用 `RowLine` 包住；不要在每个 row 前插 `Padding + Divider`。
3. 只保留外层 `DecoratedSliver` 的 22 圆角背景；逐行 `ClipRSuperellipse` 只用于首/末行裁角，或整组一次裁剪，避免 1px 接缝。
4. 选中/按压背景铺满 56 整行；分隔线画在行最底部，和下一行共享边界。
5. `roundedGroup` 同步替换，设置/AA 卡片行高统一 56。

**验收**

- 任意两行之间：视觉行高 = 点击热区 = 选中 wash 高度 = 56；
- 分界线上下没有多余 7.5px 空白；
- 首/末行圆角与容器 22 圆角贴合，无 1px 接缝；
- 1.0/1.3/2.0 字体缩放下行高不跳变；
- 设置、AA 卡片同步生效。

---

### 3.4 第 4 项：左滑设阈值、不能直接删除

**现状**

`pilot/lib/page_ui.dart:88-116`：

```dart
Dismissible(
  key: key,
  direction: remove == null ? DismissDirection.none : DismissDirection.endToStart,
  background: ColoredBox(errorContainer, child: Align(trash)),
  confirmDismiss: (_) async {
    await remove?.call();
    return false; // 行被移除后返回 false
  },
  child: ColoredBox(cardFill, child),
)
```

问题：

- 越过 `Dismissible` 默认阈值（约 40%）就立即执行删除；
- 没有“露出删除键”的中间态；
- 误触即删；
- `confirmDismiss` 返回 false 只是回弹，数据已经删了。

**方案**

1. 新建 `SwipeAction`（`pilot/lib/swipe_action.dart`）：
   - 状态：`closed → dragging → revealed`；
   - 只允许 `dx < 0`；
   - `offset = clamp(dx, -actionWidth * 1.12, 0)`，超过 `actionWidth` 加阻尼；
   - 释放判定：`offset < -actionWidth * 0.5` 或 `velocity < -500` 才 `revealed`，否则回 `closed`；
   - **任何滑动都不调用 remove**。
2. 视觉：
   - 行内容 `Transform.translate(offset)`；
   - 右侧 `actionWidth = 88` 删除区，`errorContainer` 底 + `trash` + “删除”；
   - `closed` 时 `IgnorePointer`/`ExcludeSemantics`；
   - 只裁外层圆角。
3. 删除：只有点击删除区才 `remove()`；保留 `removeWithUndo` 的“已删除 · 点击撤销”。
4. 多行协同：`SwipeGroup`（`InheritedNotifier<ValueNotifier<Key?>>`）记录当前打开行；打开新行自动关闭旧行；滚动/页面 push 时关闭全部。
5. 手势：`GestureDetector` 只接水平拖拽，垂直滚动交给 `CustomScrollView`；`revealed` 时点行先关闭，不进编辑；删除区用 `Material`/`InkWell` 点击。
6. 常量：
   ```dart
   const swipeActionWidth = 88.0;
   const swipeOpenFraction = 0.5;
   const swipeOpenVelocity = 500.0;
   ```
7. 纯函数 `SwipeDecision.resolve(offset, velocity)` 做单元测试。

**验收**

- 任意速度、任意距离左滑，都不会直接删除；
- 松手后回弹或稳定露出 88px 删除区；
- 点删除才删，删后 banner 可撤销；
- 同时只打开一行；滚动/返回/进入编辑自动关闭；
- 320 dp 与 2.0 字体下删除区不挤压标题。

---

### 3.5 第 5 项：重绘图标

**现状**

- `pilot/lib/ledger_icons.dart` 用 `Glyph`/`GlyphPath`/`GlyphCircle` 在 24 网格上手绘；`account_icons.dart` 用 Simple Icons 品牌路径。
- Web 旧版有 30 个线性图标，但已退场，不再同步。
- 隐喻问题：收支用 `in/out` 斜箭头；分类用 `archive`；备份用 `receipt`；液态玻璃用 `drop`；顶栏状态用 `spark`；AA 是抽象人形。

**方案**

1. 规范（写进 `docs/icon-spec.md`）：
   - 24×24 网格，1.8px 描边（15px 显示仍清晰），round cap/join；
   - 2px 圆角、45° 斜线、水平/垂直主线；避免 1px 细线和小于 2px 的间隙；
   - 选中态用颜色/填充，不改变轮廓；
   - 所有图标必须有文字标签。
2. 核心语义：

| 概念 | 旧 | 新 | 理由 |
|---|---|---|---|
| 账本 | book | 带书签的账本/书页 | 保留“书”，加书签增强识别 |
| 统计 | stats | 柱状图 + 趋势线 | 一眼统计 |
| AA | aa | 两个人 + 中间分割线/箭头 | 表达“两人分摊” |
| 设置 | settings | 齿轮 | 通用认知 |
| 记一笔 | plus | 圆环 + 加号 | 与 FAB 形态一致 |
| 支出 | out 斜箭头 | 钱包 + 向外箭头 | 钱包是“钱”，箭头表方向 |
| 收入 | in 斜箭头 | 钱包 + 向内箭头 | 与支出一对 |
| 转账 | transfer | 两张卡 + 双向箭头 | 账户间转移 |
| 分类 | archive | 标签 | 标签即分类 |
| 备份 | receipt | 云/保险箱 | 备份是“存起来” |
| 液态玻璃 | drop | 水滴 + 棱镜高光 | 既是液体也是光学 |
| 顶栏状态 | spark | 顶栏/眼睛 | 表达“显示/隐藏” |
| 预算 | stats | 靶心/仪表 | 预算=目标 |
| 定期收支 | clock | 日历 + 循环箭头 | 周期性 |
| 习惯预设 | bolt | 书签 + 闪电 | 收藏+快捷 |
| 删除 | trash | 垃圾桶 | 保留 |

3. 分类图标（与第 6 项一起做）：
   - 餐饮碗筷、交通公交、居住房子、日用篮子、购物袋子、通讯手机、医疗十字、教育学士帽、娱乐手柄/票、旅行飞机、人情礼物、育儿婴儿车、宠物爪印、数码笔记本、金融银行柱/百分号、其他省略号圆。
4. 实现：
   - Dart：继续用 `GlyphPath` 手写，每个图标一个 `static const`，不要运行时拼 path；
   - 账户品牌图标保留；
   - 新增 debug `IconGalleryPage`，同屏 15/21/28 三档验收，不做正式入口。
5. 不需要动 Web 的 `icons` 表；旧版 UI 已退场。

**验收**

- 15px 下列表 leading 不糊、不缺口；
- 收支、转账三态可区分，且不依赖颜色；
- tab、设置、分类三处同名图标一致；
- 深色/浅色、wash 背景对比度足够；
- 所有图标有文字标签。

---

### 3.6 第 6 项：支出类型重新分类（只改新账本）

**现状**

`app/assets/ledger-rules.js:32-49` 的 `empty()`：

```
支出：餐饮、交通、购物、居住、娱乐、健康、其他支出（e0..e6）
收入：工资、奖金、其他收入（i0..i2）
```

问题：颗粒度不均（购物吞掉服饰/日用/数码）；缺通讯、教育、人情、育儿、宠物、旅行、金融；7 个分类就出现“其他支出”。

**决策**

**只改新账本**。旧账本原样保留，不迁移、不重命名、不追加；`book.js` 不加迁移逻辑，也不引入 `categoriesRev`。旧账本继续显示旧的 7+3 分类，账目/预算/自定义分类完全不动。

**方案**

1. 新默认分类（16 支出 + 6 收入，仍在 `≤80` 限制内）：

| id | 名称 | 覆盖 |
|---|---|---|
| e0 | 餐饮 | 三餐、外卖、咖啡、聚餐 |
| e1 | 交通 | 公交、地铁、打车、油费、停车 |
| e2 | 购物 | 服饰、鞋包、美妆 |
| e3 | 居住 | 房租、物业、水电燃气、维修 |
| e4 | 娱乐 | 电影、游戏、演出、订阅 |
| e5 | 医疗 | 挂号、药品、体检 |
| e6 | 其他支出 | 兜底 |
| e7 | 日用 | 超市、清洁、纸品、厨具 |
| e8 | 通讯 | 话费、宽带 |
| e9 | 教育 | 课程、书籍、考试 |
| e10 | 旅行 | 机票、酒店、门票 |
| e11 | 人情 | 红包、礼物、请客 |
| e12 | 育儿 | 奶粉、尿布、托育 |
| e13 | 宠物 | 粮、医、用品 |
| e14 | 数码 | 设备、配件、软件 |
| e15 | 金融 | 手续费、利息、保险、税费 |

| id | 名称 |
|---|---|
| i0 | 工资 |
| i1 | 奖金 |
| i2 | 其他收入 |
| i3 | 兼职 |
| i4 | 投资 |
| i5 | 红包 |

说明：

- 保留 e0–e6 / i0–i2 的 id 和顺序，只追加 e7–e15、i3–i5；旧账本、旧预算、旧图标映射不受影响。
- “健康”不再作为新支出分类，医疗归 e5；保险归 e15（金融），避免“健康”既像医疗又像保险。
- “其他支出”保持 e6，UI 下拉里可以排到最后显示（按分组排序，不改 id）。
- 收入补“兼职/投资/红包”，比只有“工资/奖金/其他”更贴近实际。

2. 下拉分组（UI 层，不动数据）：
   - 日常：餐饮、交通、日用、购物；
   - 生活：居住、通讯、医疗、教育、娱乐、旅行；
   - 家庭：育儿、宠物、人情；
   - 财务：数码、金融；
   - 其他：其他支出；自定义分类放“自定义”。
   这样 16 项不会一次性糊在用户脸上，也不需要给数据加 `group` 字段。

3. 旧账本处理：
   - `empty()` 只影响“新建账本/首次安装”；
   - 旧账本的 `categories` 数组原样读取；旧 id e0–e6/i0–i2 仍在新 `empty()` 中，图标/预算/统计都能渲染；
   - 旧账本没有 e7–e15/i3–i5，不显示这些新分类，这是预期行为；
   - 不写迁移、不写 `categoriesRev`、不改 `v`、不改备份格式。

4. 两端映射：
   - `pilot/lib/ledger_icons.dart` 的 `category(id, type)` 增加 e7–e15 分支；
   - 设置页“分类”列表、统计按分类聚合、预算列表自动读新数组；确认没有写死 `e0..e6` 的地方；
   - Web 旧版 UI 已退场，不再同步 `categoryGlyph`；共享规则仍被试点使用。

5. 测试：
   - 新账本 `empty()` 的分类数量/名称/顺序；
   - 旧账本 fixture 加载后 categories 与原始完全一致（不迁移）；
   - 旧账本预算键仍有效；
   - 新账本 e7–e15/i3–i5 可以记账并统计；
   - 备份导出/导入 round-trip；
   - 两端规则测试都跑。

**风险**

- 新老账本分类集合不同，统计/预算页可能出现“分类数量不一致”的观感；这是“只改新账本”的预期，不要偷偷迁移。
- 用户若在旧账本里手动添加同名新分类，允许，id 由现有逻辑生成；不要按名称去重。
- 旧客户端（如果还存在）打开新账本时看不到新分类，但数据仍在；`valid` 允许未知字段/额外分类，不会报错。

---

### 3.7 第 7 项：记一笔与添加费用的布局重构

**已确认**

横排的是**分类 chips**（餐饮/交通/购物…），不是“支出/收入”类型。类型保留弹层选择，但为金额后缀让位，改成金额上方的整行入口；分类 chips 改成下拉。

**现状（`entry_editor.dart:288-397`）**

```
[金额输入框 48px, 24px 字]  [类型图标按钮]
                         [习惯预设 文字按钮]
[分类横排 chips, 52px]
[账户]
[日期]
[备注]
[保存]
```

问题：

- 金额框只有 48px，24px 字在中文键盘/大字号下局促；
- “习惯预设”是独立文字按钮，和金额没有关系；
- 分类横排 chips，分类一多就要横滑；
- 账户/日期没有分组；
- 编辑态和新建态布局差异不明显；
- 添加费用（`shared_page.dart:261-399`）金额、名称、日期、付款方式、付款人、分摊方式、成员勾选、每人金额全部平铺，缺少层级。

**方案**

1. 金额区：
   - 高度 72（`InputDecoration.constraints: BoxConstraints(minHeight: 72)`），字号 34–36，`¥` 前缀 20；
   - `autofocus` 仅新建；`TextInputAction.next`；
   - 右侧 `suffixIcon` 放“习惯预设”图标（`bookmark`/`bolt`），`suffixIconConstraints: BoxConstraints(minWidth: 44, minHeight: 44)`；
   - 图标用 `PopupAnchor` 打开预设菜单：
     - 已有预设：名称 + 金额/分类摘要；
     - 分隔线；
     - `+ 存为习惯预设`（加号图标 + accent 色），和普通预设明显区分；
   - 预设保存范围：金额、类型、分类、账户、备注；不含日期。保存时用当前 draft，不要求先保存账目。
2. 类型：
   - 保留弹层选择（三行：支出/收入/转账，图标 + 名称 + check），但移到金额上方，做成整行入口：`[类型图标] 支出  ⌄`；不再占金额右侧。
   - 转账时图标用双向箭头。
3. 分类：
   - 改为 `choice('分类', ...)` 下拉行，当前行显示分类图标 + 名称 + 箭头；
   - 菜单按第 6 项分组排序，带 check；自定义分类放“自定义”；
   - 类型切换时，如果当前分类不属于新类型，清空并提示“请选择分类”；转账隐藏分类。
4. 布局（记一笔）：
   ```
   ┌ 类型：支出 ▾ ─────────────────────┐
   │ ¥ 0.00                        ⚡  │  72px
   ├ 分类：餐饮 ▾                       │
   │ 账户：现金 ▾                       │
   │ 日期：2026-12-09 ▾                 │
   ├ 备注                               │
   └────────────────────────────────────┘
   [            保存            ]
   ```
   - 不把每个字段都包成独立卡片；用 `section` + `roundedGroup` 两组：金额/分类一组，账户/日期/备注一组；
   - 保存按钮固定在底部 SafeArea，列表可滚动，键盘弹出时按钮不被遮；
   - 编辑态顶部“编辑账目”，删除入口放页面底部次级位置。
5. 布局（添加费用）：
   ```
   金额（hero 72）
   名称
   日期
   付款方式 ▾
   付款人 ▾ / 各成员垫付金额
   分摊方式 ▾
   参与人（checkbox 列表）
   按人金额（仅 exact/shares/percent 显示）
   小计 / 人均（只读汇总）
   [ 保存 ]
   ```
   - `section` 分组：金额与名称、付款、分摊、汇总；
   - 条件字段 `AnimatedSize`/`AnimatedSwitcher` 180ms；
   - 多人垫付时，每人一行“姓名 + 金额”，只显示已勾选成员；
   - 分摊方式切换保留已填值，保存前校验合计。
6. 校验：
   - 金额 > 0；支出/收入必须有分类；账户必填；转账转出≠转入；
   - AA：付款人必选；分摊合计=总额；份额/比例不能全 0；
   - 错误显示在对应字段下方；保存按钮不禁用，点击后聚焦第一个错误。

**验收**

- 单手可完成“金额 → 分类 → 保存”三步；
- 金额框在 1.0/2.0 字体下不截断，光标/后缀图标不重叠；
- 16 项分类下拉可滚动，无横向滑动；
- 预设菜单“存为”有加号且视觉区分；
- AA 条件字段切换不跳动、不丢已填值；
- 键盘弹出时保存按钮可见或可滚动到；
- 编辑态与新建态字段顺序一致。

---

### 3.8 第 8 项：下拉动效只作用于选项（仅试点）

**现状**

- `page_ui.dart` 的 `choice()` 用 `PopupAnchor` 包住整行 `rowAction(title: 设置项名称, trailing: 值)`。
- `popup.dart:1392+` 的 `PopupAnchor` 打开时 `_captureSource`（1473-1486）把整个 target 截成 `ui.Image`，然后 `_sourceHidden = true` 隐藏原 target；`PopupMenu` 把快照画进从 anchor 长出的 platter，`_unfold` 驱动 `_items`（1938）。
- 结果：设置项名称被一起截进弹层，随 platter 位移/缩放/形变；用户看到“名称也在动”。

**方案**

1. 给 `PopupAnchor` 增加 `bool morphSource = true`：
   - `false` 时跳过 `_captureSource`，不设置 `_sourceHidden`，`AnchoredPopupRoute.sourceImage` 传 `null`；
   - `PopupMenu` 没有 sourceImage 时画纯色/玻璃 platter，仍从 anchor rect 展开；
   - 原 row 保持可见，名称不动。
2. `choice()` 用 `PopupAnchor(morphSource: false, ...)`；目标仍是整行，点击整行打开。
3. 小控件（类型图标、预设图标）保留 `morphSource: true`，让图标形变进 platter，这是合理的“从控件长出菜单”。
4. `PopupMenu` 的选项动画不变：`_items = _unfold.drive(_Span(0.05, 0.4))`，每行错开上升/淡入；只是不再带名称快照。
5. 如果希望菜单从行尾的值旁边展开，而不是整行中心，可把 anchor rect 收窄到 trailing 值区域；点击热区仍用整行 `onTap: open`。

**验收**

- 打开分类/账户/日期/设置项下拉时，名称/当前值保持原位，不位移、不缩放、不模糊；
- 选项行仍有错落入场；
- 关闭时名称不闪回、不重复；
- 所有 `choice()` 调用点一致。

---

### 3.9 第 9 项：保存按钮液态形变

**现状**

- `pilot/lib/page_ui.dart:237-246`：`prism.FilledButton(onPressed: saving ? null : submit, child: Text(saving ? '保存中' : label))`，保存成功后 `_EditorState.submit` 立即 `pop`。
- `settings_page.dart:421-437` 的 `_StatusForm` 也是裸 `FilledButton`，只弹 banner。

**方案**

1. 新建 `SaveMorphButton`（`pilot/lib/save_button.dart`）：
   - 状态：`idle → saving → success → idle`；
   - 尺寸：宽 100%、高 52；成功时宽收缩到 52 的圆，再在左侧鼓出小水珠，形成“液态”轮廓；
   - 形变：`AnimationController` 420ms；`CustomPainter` 画圆角矩形 + 圆 + 二次贝塞尔颈部；`Path` 随 `t` 变化；
   - 内容：label `Opacity/Scale` 淡出；check `Path` 用 `strokeDashOffset` 画入；成功色 accent；
   - 触觉：`HapticFeedback.lightImpact()`；
   - 语义：`Semantics(liveRegion: true, label: '已保存')`；
   - 减少动态：`MediaQuery.disableAnimations` 时只淡入勾，120ms。
2. 接入 `EditorPage`：
   - `EditorPage` 持有 `GlobalKey<SaveMorphButtonState>`，传给按钮；
   - `_EditorState.submit` 成功后：
     ```dart
     await _saveKey.currentState?.celebrate();
     if (mounted) Navigator.of(context).pop(result);
     ```
   - 失败：`reset()` + 原有错误文本；不 pop；
   - 保存中禁用返回（已有 `PopScope(!saving)`）。
3. 覆盖：
   - `EditorPage`：记一笔、编辑账目、添加/编辑费用、预算/账户/分类/预设/定期等设置表单；
   - `_StatusForm` 改用 `SaveMorphButton`；
   - 备份确认按钮如果语义是“开始备份”，不需要成功形变；保存类才用。
4. 时序：
   - 保存请求快：`saving` 至少 120ms，避免闪；
   - 成功形变 420ms，勾画完再等 80ms 后 pop；
   - 保存慢：保持 `saving`，不提前 success。
5. 测试：
   - widget test 用 fake async：成功后 pop 发生在 `celebrate` 之后；
   - 失败不 pop、按钮恢复；
   - `disableAnimations` 下不卡顿；
   - 连续点击不会触发两次保存。

**验收**

- 保存成功后按钮在 420ms 内完成“胶囊 → 圆 + 勾”的液态形变，然后返回；
- 失败时恢复原状并显示错误，不 pop；
- 所有保存按钮一致；
- 低端机 60fps，无过度 `saveLayer`；
- 减少动态下只淡入。

---

### 3.10 第 10 项：玻璃强度改为内联下拉（试点两档）

**现状**

- `settings_page.dart:146-170` 的 `'glass'` 分支是二级 `_SettingsDetail`，两行“标准/高质量”，点击写 `setGlass` 并更新 `glassQuality`。
- `glassQuality` 是 `ValueNotifier<LiquidGlassQuality>`，`PrismApp` 监听它，切换后即时重绘。
- 试点只有 `standard/ultra` 两档；本次保持两档。

**方案**

1. `SettingsContent` 的“外观”组里，“液态玻璃”行改成 `PopupAnchor`：
   - 行标题“液态玻璃”，trailing 显示当前档位名 + 下箭头；
   - `morphSource: false`（第 8 项），名称不动；
   - 菜单两项“标准/高质量”，带 check。
2. 点击后：
   ```dart
   final ok = await session.storage.request('setGlass', key);
   if (!ok) { banner('设置失败'); return; }
   glassQuality.value = key == 'standard'
       ? prism.LiquidGlassQuality.standard
       : prism.LiquidGlassQuality.ultra;
   ```
   乐观更新可选：先改 notifier，失败回滚。
3. 删除 `_SettingsDetail` 里的 `'glass'` 分支；`openSettings` 不再接受 glass；`_labels` 保留图标映射。
4. `SettingsContent` 用 `ValueListenableBuilder(glassQuality)` 包住这一行，trailing 立即变。
5. 持久化不变：`PilotActivity` 的 `readGlass/writeGlass` 使用 `SharedPreferences("flutter-ui")` 的 `glass` 键，默认 `ultra`。
6. 不做四档：`LiquidGlassQuality` 只有两值，硬映射四档会是假档位；若以后要对齐旧版四档，需给 `prism_ui` 增加强度主题，单独立项。

**验收**

- 设置首页点击“液态玻璃”直接出菜单，不 push 新页；
- 选择后立即生效（dock 玻璃变化），返回/重进设置仍保持；
- 菜单名称不随动画移动（第 8 项）；
- 写入失败有提示，不静默。

---

## 4. 实施顺序

1. **旧版退场**：删入口/桥接，换“备份与恢复”；跑通旧账本加载。
2. **共享层**：第 6 项新分类种子 + 第 5 项图标（表单/列表/统计都依赖）。
3. **壳层**：第 1、2、3、4 项（导航栏、玻璃、行高、左滑）。
4. **表单**：第 7、8、9 项（记一笔/AA、弹层、保存）。
5. **设置**：第 10 项。
6. **清理与发布**：更新 README、停用旧构建、跑测试、真机矩阵。

---

## 5. 测试矩阵

| 维度 | 取值 |
|---|---|
| 宽度 | 320 / 360 / 412 dp |
| 字体 | 1.0 / 1.3 / 2.0 |
| 主题 | 浅色 / 深色 |
| 玻璃 | standard / ultra |
| 动效 | 正常 / 减少动态 |
| 数据 | 新账本 / 旧账本 / 自定义分类 / 有预算 / 有备份 |

自动化：

```powershell
node --test tests/ledger-rules.test.mjs tests/pilot-rules.test.cjs
cd pilot; flutter test
```

构建：

```powershell
.\build-pilot-apk.ps1 -Flutter <flutter>
```

专项：

- 旧账本 fixture：加载前后 categories 完全一致；
- 新账本：16+6 分类、e7–e15/i3–i5 可记账；
- 左滑：纯函数边界速度、任意距离不删除；
- 保存：成功后才 pop，失败不 pop；
- 下拉：名称 bounding box 不动；
- 导航栏：320dp 4 tab + tool 不溢出；
- 玻璃：dock 内只有一层 `LiquidGlass`。

---

## 6. 风险

- **旧版兼容性**：旧版 APK 仍可能安装在用户机上；试点读同一份 JSON，数据不丢，但旧版功能已不再更新。
- **物理删除不可逆**：项目不是 git 仓库，唯一回滚点是 `.backup/pre-webview-retire-20261209.tar.gz`。
- **分类只改新账本**：新老账本分类集合不同，统计/预算页会出现差异；这是明确决策，不要后续偷偷迁移。
- **vendored prism_ui**：第 1、2、8、9 项都要改 vendor；尽量把改动集中在 `navigation_dock.dart`/`popup.dart`，业务组件放 `pilot/lib/`，方便上游同步。
- **保存形变时序**：`pop` 延后会影响返回手势/测试；用 `mounted` 守卫，失败路径必须恢复。
- **行高全局改动**：`roundedGroup` 被设置/AA 共用，改分隔线要全量回归。
- **图标重绘**：`ledger_icons.dart` 是手写路径，15px 可辨性必须肉眼验收；不要只靠 golden。

---

## 7. 已确认决策

1. 旧版账本相关内容删除，菜单替换为“关于简账”（版本 + 开源许可）。
2. 第 1 项 tool 放在底部导航右侧，不是顶栏。
3. 第 7 项横排的是分类 chips（餐饮/交通/购物等），改为下拉；收支类型仍是金额右侧的图标弹层。
4. 第 8 项只改试点：`PopupAnchor.morphSource = false`，动效只作用选项，不再带动设置项名称。
5. 第 6 项只改新账本种子，不迁移旧账本。
6. 第 10 项保持试点两档 `standard/ultra`，设置首页内联下拉。
7. 旧版代码物理删除：`app/`、`MainActivity.java`、`build-apk.ps1`；共享规则/备份读取迁到 `shared/`。