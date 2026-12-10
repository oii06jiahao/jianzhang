# 液态玻璃强度设计修改方案

面向「简账」1.18 的材质与动效规格。对照对象：FlClash（prism_ui，本机 APK 反编译所得参数）与 iOS 26 Liquid Glass（Apple HIG + WWDC25 会话 219 / 201）。

---

## 一、结论先行

1. **克制不是审美选择，是参数错位。** `glass.js` 里主材质 `regular` 的 `refraction: 2, bevel: 12`，而同一张表里 `thin` 才是 `refraction: 44`。也就是说导航栏、面板这些最该"像玻璃"的地方，弯折几乎为零，观感全靠 blur + 白色 tint 撑着——这就是"比 FlClash 克制"的根因。FlClash 的对应值是 `refraction 60dp / bevel 20dp`。
2. **默认档位整体上抬**，并把档位从三档扩到四档：淡 / 标准 / 浓 / 物理。标准档直接对齐 FlClash `regular` 的物理量。
3. **用材要守纪律**：Liquid Glass 只上导航层（底栏、顶栏、FAB、下拉面板、popover、toast、水珠），内容层的列表行、卡片、输入框一律退到标准材质（`surface` + hairline），且玻璃上不再叠玻璃。
4. **控件不再投影**。Apple 的分离感来自"材质自身发光 + 明度差 + 极细描边"，不是 `box-shadow`。
5. **动效统一到一套弹簧**（frequency 20 / damping .9），并且所有面板都要有"从触发控件长出来"的 origin，禁止凭空弹出。

---

## 二、现状诊断

| 维度 | 简账现状 | FlClash（prism_ui） | iOS 26 | 判定 |
|---|---|---|---|---|
| 折射位移 | `regular` 2px / `thin` 44px | 60dp，bevel 带 20dp | SDF + Snell 折射，边缘最强 | **严重不足** |
| 模糊 | blur 10px | blur 2.5dp（很小），靠 tint 与折射 | 模糊 + 调亮度，scroll edge 加强 | 过度依赖模糊 |
| 饱和度 | saturate 2.0 | saturate 2.08 | — | 基本对齐 |
| 填充 | 白 `#FDFDFD` α .66–.985 | `#8AFDFDFD`（≈54% 白） | 随背景明暗自适应 | 面板过实、导航偏虚 |
| 边缘光 | SVG rim，α .28 × 1.2px | rim .28@1.2dp，rimAdded .38，rimTail .17 | 光源驱动的高光，随几何与运动变化 | 数值已对，缺动态 |
| 描边 | 1px 白 α .66 | hairline .25dp（侧边 .75） | 极细亮线 | 偏粗 |
| 投影 | 多层 `box-shadow`（10/26、18/44、28/68…） | 无 | 阴影透明度动态增减，仅作轻量区隔 | **应删** |
| 用材范围 | 卡片、行、输入框也在用 `.glass` | 仅导航层 | 明确禁止内容层 | **越界** |
| 弹出动效 | 下拉已有四段水珠链路；popup 有 origin；page 无 origin | 菜单从按钮弹开 | 按钮 pop open，与选项有直接关系 | page 缺 |

一句话：**模糊过量、折射缺位、投影越权、用材越界。**

---

## 三、强度模型：四个档位

保留设置页的档位选择，改为四档，默认 `标准`。所有数值都以 CSS 变量 + JS 材质表双写（CSS 管 fallback 与 tint，JS 管 shader uniform）。

| 档位 | key | refraction | bevel | blur | saturate | tint α | rim | rimWidth | 观感 |
|---|---|---|---|---|---|---|---|---|---|
| 淡 | `light` | 8 | 12 | 6px | 1.5 | .84 | .20 | 1.0 | 磨砂纸，几乎不弯折，弱光环境省电 |
| 标准 | `standard` | 26 | 18 | 10px | 2.08 | .66 | .28 | 1.2 | **对齐 FlClash regular**，边缘能看见背景被折进来 |
| 浓 | `bold` | 44 | 22 | 16px | 2.4 | .48 | .40 | 1.4 | 厚玻璃，底栏能读出行在下面滑动 |
| 物理 | `lens` | 60 | 24 | 20px | 2.6 | .34 | .52 | 1.6 | 满折射 + rim 色散 + 动态高光，最接近 iOS 26 |

约束与保护：

- shader 会按 pane 尺寸收缩 `bevel/refraction`（现有逻辑保留），所以小控件（开关胶囊、圆按钮）不会糊成一团。
- `refraction > 短边 × 1/3` 时反向钳制，避免"内容被撕开"。
- 面板（dialog）依旧锁 `--glass-tint-alpha: .985`：表单必须读得清，档位只改它的边缘与投影（投影本轮删除后只改边缘）。
- 移动端 GPU 预算：同屏带位移的玻璃元素 ≤ 4，超出的降级为 `blur + rim`。

---

## 四、用材纪律

| 层 | 元素 | 材质 |
|---|---|---|
| 导航层 | 底部 tabbar、顶栏、FAB、下拉面板 `#entry-picker`、popover 菜单、toast、水珠 | Liquid Glass `regular` |
| 内容层 | 列表行、统计卡片、输入框、开关底槽、日历格 | 标准材质：`--surface` + hairline + 无投影 |
| 例外 | 滑块/开关按下瞬间、picker 内的选中胶囊 | 允许短暂"浮起成玻璃"，松手回落 |

- **禁止玻璃叠玻璃**：picker 面板内部已经是玻璃，里面的选项只能用 fill / 透明度 / vibrancy，不再挂 `.glass`。
- **不使用 `clear` 变体**：简账背景是浅色纯色，不满足"富媒体背景 + 调暗层不伤内容 + 其上内容明亮"三条件，硬上会掉可读性。

---

## 五、光学细节规格

1. **边缘弯折**：圆角矩形 SDF → 法线 → Snell 定律 → 位移量写入 RG 通道 → shader 采样"背后内容的副本"。bezel 带内位移最大，向内衰减到 0。
2. **边缘光**：rim 落在 bezel 外沿 1–2px，`rimAdded` 控制"加光"与"滤光"的比例（.38 为 FlClash 值）。浓/物理档加 1px 的内发光尾迹（`rimTail`）。
3. **动态高光**：`--glass-highlight` 跟随指针位置与滚动速度，顶部 1px 高光 + 边缘 2px 弧光，静止 800ms 后回落到基础值。
4. **色散（仅物理档）**：**不做三通道 pass**（Chrome 合成器 5 个元素就会冻结）。做法是把 rim 拆成 R/B 两条 ±0.7px 偏移的细弧，视觉上等效 2px 彩边，成本只有两个 gradient。
5. **tint**：白光固定 `#FDFDFD`，靠 α 控制厚薄；正文对比度目标 ≥ 4.5:1，用 tint α 与 `--ink` 保证，不靠 `contrast()`（WebView 里 `contrast()` 不作用于 alpha，这是上一轮踩过的坑）。
6. **无投影**：删除所有 cast shadow（导航、面板、FAB、toast、输入框、按钮）。层级只靠三样东西：rim 亮线、hairline（.25dp，侧边 .75）、`::backdrop` 4–6% 暗化。

---

## 六、动效规格

统一弹簧：`frequency 20 / damping .9`（≈ 收敛 420ms，一次 5% 过冲）。关闭动画时长 ×0.8。

| 动作 | 时间线 | 形变 | 备注 |
|---|---|---|---|
| 按下 | 0–120ms | `scale .96`，`--glass-lift` 0→1（内部发光），rim 变亮 | 松手回弹走 `--spring-snap` |
| 下拉菜单弹出 | 已有四段 | ①按钮鼓起包（0–.42）②中段拉细成颈（.42–.52）③颈断，水珠飞出（.52–.78）④水珠长大摊平、圆角收到 28、内容 86% 后从 blur(8) 浮出（.78–1） | 本轮补：摊开末段 rim 从 0 长到 1，`::backdrop` blur 随 `--pour` 同步 |
| 下拉菜单关闭 | 反向 | 面板先收成水珠，再飞回按钮并融合 | 末段按钮做 4% 鼓包再回落 |
| popover / 确认弹窗 | 260ms | origin 在触发控件；`scale .94→1`、blur 12→0、rim 生长 | 现有 origin 逻辑保留，补 rim 与 blur |
| 二级页面推入 | 300ms | 右移 32px + 透明度，顶栏标题跟随 12px 延迟 | 目前是纯淡入，需补位移 |
| 档位切换 | 即时 | 重新挂材质（`repaint()`），不重开页面 | prefs 已改走 Java 桥 |

---

## 七、无障碍与降级

- `prefers-reduced-transparency: reduce` → 玻璃退成不透明 `--surface`，保留 rim。
- `prefers-contrast: more` → hairline 提到 .5、tint α +.1、文字用 `--ink`。
- `prefers-reduced-motion: reduce` → 只做 120ms 淡入，取消水珠链路与位移。
- 无 `backdrop-filter` 的 WebView → 纯 tint 兜底（现有 `@supports` 分支保留）。
- 首次进入 GPU 弱的设备：`refraction` 自动降到 12，档位选择仍可手动覆盖。

---

## 八、落地清单（文件级）

| 文件 | 改动 |
|---|---|
| `app/assets/glass.js` | `MATERIALS.regular.refraction 2 → 26`、`bevel 12 → 18`；`STRENGTHS` 扩四档（含 `lens`）；`tune()` 支持 `dispersion / highlight`；`strength()` 兜底改 `standard` |
| `app/assets/style.css` | 四档变量块重写；删除全部 cast shadow；`--glass-dispersion` 两条弧；picker rim 生长关键帧；页面推入关键帧 |
| `app/assets/entry-picker.js` | 摊开末段接 rim 生长；关闭反向时序 |
| `app/assets/ui.js` | popup 补 blur→0；page 补位移 |
| `app/assets/settings.js` | 档位选项改四档，附一句强度说明 |
| `app/assets/vendor/prism-ui-web/` | 若 shader 不支持 `dispersion`，在 rim 段加一个 uniform，缺省 0 |
| 版本 | `versionCode 22` / `versionName 1.18.0` |

---

## 九、验收（可截图判定）

1. 设置页切四档，导航栏的"背景穿透度"肉眼可分四级，且重启后保持。
2. 底栏压在列表上时，能看出背景被弯折（不是纯模糊）。
3. 全应用搜索 `box-shadow`：仅剩白内高光与状态环，无一处投影。
4. 任何面板弹出都有 origin，没有从屏幕中心凭空出现。
5. 下拉菜单仍走鼓包→断颈→飞珠→摊开，关闭反向。
6. 记一笔顶栏与设置二级页逐像素对齐（标题 18px、返回键同 inset、同高 72）。
7. 物理档下 rim 有 1px 暖冷边，不糊。
8. `prefers-reduced-motion` 下无位移，仅淡入。
9. 连续开关 20 次面板，无掉帧、无残留 DOM。
10. 单页玻璃元素 ≤ 4 且带位移的 ≤ 2。

---

## 十、风险

- **性能**：折射是逐像素 shader，四档里只有 `lens` 有实质风险；已用"元素数配额 + 自动降级"兜住。
- **可读性**：tint 变薄后正文对比度下降，面板已锁 .985，导航层文字用 `--ink` 加深补偿。
- **一致性**：FlClash 的 dp 与 CSS px 在 2.75x DPR 上并不等价，表中数值按 CSS px 折算，实际观感以截图对照为准。
