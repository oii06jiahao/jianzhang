# 简账

简账是离线 Android 记账应用，使用人民币，支持个人账本、月预算、定期收支和 AA 账单。账本保存在本机，不联网；通过「设置 → 备份」导入轻趣完整备份或简账备份。

在「设置 → 导入账目」可追加微信支付、支付宝导出的个人对账账单，支持 CSV、XLSX 和加密 ZIP。也可选择账单截图，在本机识别后核对入账。平台交易会按流水去重，退款相关流水需单独勾选。

## 技术栈

界面使用 Flutter 3.47.6，导航、转场、下拉菜单和液态玻璃来自 vendored 的 [prism_ui](https://github.com/chen08209/prism_ui)（GPL-3.0，FlClash 0.9.3 的发布配置）。账本规则仍用 JavaScript 保存，由原生侧的隐藏 WebView 执行，Flutter 通过 `MethodChannel` 调用。旧 WebView 界面已退场，仓库只保留这一套产品 UI。

导入使用 [File Picker](https://pub.dev/packages/file_picker)、[csv](https://pub.dev/packages/csv)、[excel](https://pub.dev/packages/excel) 和 [Zip4j](https://github.com/srikanth-lingala/zip4j)。截图识别使用 [ML Kit Flutter 插件](https://pub.dev/packages/google_mlkit_text_recognition)和随 APK 安装的[中文模型](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)。

记账反馈音由简账原创合成，通过 [Android SoundPool](https://developer.android.com/reference/android/media/SoundPool) 播放。运行 `node tools/generate-entry-sound.mjs` 可重新生成音效素材。

## 构建与测试

准备 JDK 17、Android SDK 36、Build Tools 36.0.0、NDK r28c 和 Flutter 3.47.6。仅在本机开发和测试时，可以用 Flutter 的调试签名构建。

```powershell
Set-Location pilot
flutter pub get
flutter build apk --debug
```

维护者的发布脚本使用 `.signing/local.p12` 中的签名密钥。脚本会提示输入密钥库密码，也支持 `JIANZHANG_KEYSTORE_PASSWORD` 环境变量。密钥条目使用不同密码时，另外设置 `JIANZHANG_KEY_PASSWORD`。覆盖安装需要前后一致的签名密钥。

```powershell
.\build-pilot-apk.ps1 -Flutter 'C:\path\to\flutter\bin\flutter.bat'
```

脚本先在 `pilot/` 里执行 `flutter build apk --release --target-platform android-arm64`，再由 `sign-apk.ps1` 做 zipalign、apksigner 和 verify，输出 `build/Jianzhang-pilot.apk`。

```powershell
node --test tests/*.test.*
Set-Location pilot
flutter test --enable-impeller
```

## 目录

```
pilot/                       Flutter 应用
  lib/                       页面、账本模型与桥接
  vendor/prism_ui/           导航、液态玻璃、弹层等组件
  android/.../PilotActivity.java   MethodChannel 与规则 WebView
shared/
  ledger/ledger-rules.js     轻趣 v1 校验、金额、分摊规则
  ledger/book.js             迁移、提交、备份格式
  java/.../LedgerFiles.java  原子读写 jianzhang-v1.json
  java/.../BackupFiles.java  64 MB 上限的备份读取
tests/                       Node 单元测试
docs/                        历史设计记录
sign-apk.ps1                 对齐、签名、校验
build-pilot-apk.ps1          Flutter 构建入口
build/                       构建输出
.backup/                     改造前的源码归档
.signing/                    本地签名密钥
```

## 数据

- `jianzhang-v1.json`：账本、分类、账户、预算、AA 账单组、定期收支和习惯预设。
- 液态玻璃档位、外观模式和悬浮球位置保存在 Android 的 `flutter-ui` 设备偏好中。外观默认跟随系统，也可固定为浅色或深色。
- 写入使用 `AtomicFile`；导入备份前要求先导出一份当前账本。
- 新账本预置 16 个支出分类和 6 个收入分类；旧账本保留原有分类，不做迁移。

## 界面约定

- 底部导航包括账本、统计、AA 账单和设置。账本上的「记一笔」是可长按拖动的液态玻璃悬浮球。
- 账本按日分组，一天的明细共用一个 22 dp 圆角容器。行高由 `ListRow` 的 56 dp 决定，分隔线用不占布局高度的前景绘制，避免行高与分界区域不一致。
- 左滑只露出 88 dp 的删除区，必须再点一次才删除；不支持一滑到底直接删。
- 记一笔和编辑账目的首行并排显示备注、金额，习惯预设与收支类型放在各自输入框的右侧。添加费用的首行为名称和金额。下拉菜单沿用 prism_ui 的连续展开和液态回吸，设置项从行尾选项展开。
- 「习惯预设 → 录入默认值」设定新账目初次打开时的类型、账户和分类。综合预设在录入时手动应用。
- AA 账单组的成员行左滑露出删除按钮，右滑可设为本人，主题色圆点标记本人。已参与费用或结清的成员保留。保存本人支付的费用或确认本人结清时，按实际付款和结清金额及选定账户同步生成账目。删除单笔费用或结清同步撤回对应账目，删除账单组会保留已发生的账目并解除关联。
- 保存按钮在成功后收成圆形并弹出勾，再返回上一页。
- 「液态玻璃」在设置首页从当前值下拉，切换「无 / 标准 / 极致」。顶栏状态页可选「预算勋章」，按本月已过天数、总预算和实际支出计算等级。等级随账目变化并按月重算。
- 顶栏菜单的「关于简账」包含离线操作教程和常见问题。

## 许可

简账以 [GPL-3.0](LICENSE) 发布。第三方代码保留各自的许可证和署名。Prism UI 和 FlClash 来源、版本及本地改动见 [Prism UI 来源](pilot/vendor/prism_ui/SOURCE.md) 和 [FlClash 来源](pilot/lib/upstream/NOTICE.md)。微信、支付宝单色图标来自 [Simple Icons](https://github.com/simple-icons/simple-icons)。
