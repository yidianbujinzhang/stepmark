# 步迹 StepMark

打卡锻炼 iPhone App（SwiftUI，iOS 16+）。每日步数进度、实时步幅 / 步频 / 配速、锻炼计划与本地提醒；**达到目标自动打卡，达标后继续练拿加练奖励**。

> 本仓库产物为**未签名 `.ipa`**，由 GitHub Actions 在 macOS runner 上真实编译；你自己用证书 / Apple ID 签名安装。

## 目录结构

```
StepMark/
├── project.yml                     # XcodeGen 工程描述（Bundle ID 在这里改）
├── VERSION                         # 版本号唯一来源（MAJOR.MINOR.PATCH）
├── scripts/bump_version.py         # 版本号工具（major / minor / patch / auto）
├── .github/workflows/build-ipa.yml # push 即编译未签名 ipa，产物在 Actions artifacts
├── StepMark/
│   ├── StepMarkApp.swift           # 入口
│   ├── Version.swift               # 从 Bundle 实时读取版本号
│   ├── SigningClock.swift          # 7 天签名倒计时 + 到期前 1 天提醒 + 我的页卡片
│   ├── TrackMapView.swift          # 跑步地图（起点/终点/轨迹线）+ 轨迹缩略图
│   ├── ShareCard.swift             # 分享卡片（地图快照 + ImageRenderer 导出 PNG）
│   ├── RelaxLibrary.swift          # 放松拉伸课程与步骤
│   ├── RelaxViews.swift            # 放松拉伸列表 + 跟练播放器（AVPlayer）
│   ├── Resources/relax_*.mp4       # 内置跟练视频（Mixkit Free License）
│   ├── Models.swift                # 数据模型 + RewardRules / BadgeID
│   ├── Theme.swift                 # 配色、格式化
│   ├── Components.swift            # 卡片、进度环、Sparkline 等组件
│   ├── AppStore.swift              # 本地 JSON 存储、打卡 / 能量 / 徽章 / 统计
│   ├── NotificationScheduler.swift # 本地通知（每日 + 每周计划）
│   ├── LiveSessionEngine.swift     # CMPedometer 实时引擎：步幅 / 步频 / 配速 / 达标 / 加练
│   ├── RootTabView.swift           # 4 个 Tab
│   ├── TodayView.swift             # 今日
│   ├── LiveView.swift              # 运动中 + 达标自动打卡态 + 结算流程容器
│   ├── SummaryView.swift           # 结算（奖励明细 / 对比 / 分享）
│   ├── PlanView.swift              # 计划（周日历条 + 计划项 + 完成率）
│   ├── PlanEditorView.swift        # 新建 / 编辑计划 sheet
│   ├── HistoryView.swift           # 记录（月历热图 + 列表 + 详情）
│   ├── SettingsView.swift          # 我的（目标 / 提醒 / 徽章墙 / 导出）
│   ├── Sheets.swift                # 快速打卡、提醒快捷设置
│   └── Assets.xcassets             # AppIcon + AccentColor
└── docs/                           # UI 设计稿（HTML 预览、截图、说明）
```

## 在 GitHub 上编译 ipa

1. 在 GitHub 新建一个空仓库（公开 / 私有均可），例如 `[GITHUB_REPO]`。
2. 把本目录（`StepMark/` 里的全部文件）推到仓库默认分支 `[BRANCH]`（一般为 `main`）：

```powershell
cd 步迹-StepMark
git init
git add .
git commit -m "feat: StepMark 1.0.0"
git branch -M main
git remote add origin https://github.com/<你的账号>/<你的仓库>.git
git push -u origin main
```

也可以直接在 GitHub 网页 End of upload files（保留 `.github/workflows/build-ipa.yml` 的目录结构）。

3. 打开仓库 **Actions → Build unsigned IPA**，等 `build` 任务变绿（约 3–5 分钟）。
4. 在该次运行页面底部 **Artifacts** 下载 `StepMark-unsigned-ipa`，解压得到 `StepMark-unsigned.ipa`。
5. 手动触发或再次推送都会重新编译；编译失败时会额外上传 `build-log` 工件。

## 签名安装

- 推荐工具：**Sideloadly**、**AltStore**、爱思助手，或你自己的分发证书工具。
- Bundle ID 默认 `com.example.stepmark`，你签名时改成自己的唯一 ID，或直接修改 `project.yml` 里的 `PRODUCT_BUNDLE_IDENTIFIER` 后提交重新编译。
- 免费 Apple ID 签名的 App 通常 7 天需重签；付费开发者证书不受此限。
- 首次启动需要允许 **运动与健身**（计步）和 **通知**（提醒）；被拒后可在「我的 → 通知权限 / 运动中提示条」跳到系统设置。

## 本地编译（可选，需要 macOS）

```bash
brew install xcodegen
cd 步迹-StepMark
xcodegen generate
open StepMark.xcodeproj      # 选自己的 Team，真机运行
```

命令行未签名构建：

```bash
xcodegen generate
xcodebuild -project StepMark.xcodeproj -scheme StepMark -configuration Release \
  -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/StepMark.app Payload/
zip -qry StepMark-unsigned.ipa Payload
```

## 功能与规则（已实现口径）

### 实时数据（CMPedometer）
- 步数 / 距离：`CMPedometer.startUpdates(from:)` 累计值；无 distance 时按 `身高 × 类型系数` 估算步幅换算距离
- 实时步幅：最近 5 秒 Δ距离 / Δ步数（cm），EMA 平滑 α = 0.3；平均步幅 = 总距离 / 总步数
- 实时步频：最近 5 秒 Δ步数 / Δ时间 × 60；无窗口数据时用全程均值兜底
- 配速：最近窗口 Δ距离 / Δ时间；无法计算显示 `—`
- 消耗：`MET(类型) × 体重 × 小时`（步行 3.5 / 快走 4.3 / 慢跑 7.0 / 骑行 6.8）
- 暂停期间冻结计时与数据；长按结束 0.8s 防误触；前台保持常亮（可关）

### 达标自动打卡
| 场景 | 目标 | 判定 |
| --- | --- | --- |
| 今日有开启的计划 | 该计划项目标（时长 / 步数 / 距离） | 本次运动实时累计 ≥ 目标 |
| 今日无计划 | 每日步数目标（默认 8,000） | 当日累计步数（含日常步行）≥ 目标 |

- 达标瞬间：不弹全屏、不打断运动，显示横幅 + success 触觉
- 每天只打一次卡；`自动打卡 +10 能量`（首次自动打卡解锁「首战告捷」）
- 同日多个计划各自独立记录完成态；任一达标即今日打卡
- 手动「快速打卡」有效并计入连续天数，但**不发能量、不计加练、不触发首战告捷**
- 未达标结束仍保存记录；< 30 秒不保存

### 加练奖励（达标后继续练）
| 目标类型 | 每多满 | 每档 | 单日上限 |
| --- | --- | --- | --- |
| 时长 | 5 分钟 | +5 能量 | 3 档（+15） |
| 步数 | 1,000 步 | +5 能量 | 3 档（+15） |
| 距离 | 0.5 km | +5 能量 | 3 档（+15） |

- 每满一档立即入账并弹「加练奖励 +5 能量」气泡
- 拿满 3 档提示「注意拉伸休息」，继续练仍记录数据但不再加能量
- 单日运动 ≥ 120 分钟提示补水拉伸（仅提示）

### 连续打卡 / 徽章 / 等级
- 连续里程碑：3 / 7 / 14 / 30 天 → +5 / +10 / +20 / +50 能量（徽章只发一次）
- 徽章：首战告捷、三日成习、七日不辍、半月坚持、月度王者、一小时俱乐部（≥60 分钟）、万五（单日 ≥15,000 步）、十公里（单次 ≥10 km）
- 每 100 能量升 1 级，Lv 显示在「我的」

### 提醒
- 每日固定提醒 + 每个计划项按「每周几 + 时间」重复本地通知（单次计划只排一次，过期自动跳过）
- 最多 60 条待定请求（iOS 上限 64 留余量）
- 全部本地：无账号、无网络、无 HealthKit；数据存 `Application Support/StepMark/store.json`

### 版本号（按改动大小自动变）

三段式 `MAJOR.MINOR.PATCH`：**大更改第一位，中更改第二位，小更改第三位**。

| 级别 | 规则 | 例子 |
| --- | --- | --- |
| 大改 major | 第一位 +1，后两位归零 | 1.2.3 → 2.0.0 |
| 中改 minor | 第二位 +1，第三位归零 | 1.2.3 → 1.3.0 |
| 小改 patch | 第三位 +1 | 1.2.3 → 1.2.4 |

- 版本唯一来源是根目录 `VERSION`，`project.yml` 的 `MARKETING_VERSION` 由脚本同步
- 手动：`python scripts/bump_version.py major|minor|patch`（同步 `VERSION`、`project.yml`，并把构建号 +1）
- App 不再写死版本号：`AppVersion` 从 Bundle 读 `CFBundleShortVersionString` / `CFBundleVersion`，
  「我的 → 关于步迹」实时显示 `v当前版本`
- GitHub Actions 每次构建自动按提交信息判定级别并注入版本：
  - 提交信息含 `[major]` 或 `BREAKING CHANGE` → major
  - 含 `[minor]`、`[中改]` 或以 `feat:` 开头 → minor
  - 其他 → patch；含 `[skip version]` → 保持不变（首次 1.0.0 即用此标记）
  - 递增后的 `VERSION` / `project.yml` 由 Actions 自动提交回仓库（`[skip ci]`，不会再触发构建）
  - 手动触发时可在 `bump` 下拉框选 `auto / none / patch / minor / major`
- 构建号 `CFBundleVersion` 用 GitHub run number，每次构建实时变化

### 7 天签名倒计时

- 「我的」页新增 **签名有效期** 卡：剩余 `X 天 Y 小时`（每 30 秒刷新）、已用周期进度条、
  到期时间、三档状态（正常 / 该重签了 ≤2 天 / 快过期 ≤24 小时 / 已过期）
- 起点优先取 App 安装目录的创建时间（Sideloadly / AltStore 覆盖重签会重建 bundle，自动重新计时），
  读不到时用本地 `UserDefaults` 记录兜底
- 「已重新签名」按钮：手动把倒计时重置为 7 天；「怎么续签？」给出重签步骤说明
- **到期前 1 天自动提醒**：本地通知「步迹签名明天到期」（`stepmark.sign.expiry`），
  只在已授权通知时挂，不主动弹权限框；可在卡片里开关「到期前 1 天提醒我」
- 通知与每日/计划提醒用不同标识，重建提醒时不会互相清掉

### 跑步地图、轨迹与分享成图

- **运动中地图**：CoreLocation 实时记录轨迹（精度 ≤ 50m、移动 ≥ 3m 才采一点），
  运动中页用 MKMapView 显示轨迹线 + 「起 / 终」标记，自动缩放到完整轨迹范围
- **记录地图**：记录列表每行带 Canvas 绘制的轨迹缩略图；记录详情页显示完整地图（起点 / 终点 / 轨迹线）
- **分享成图**：结算页「分享」和记录详情「生成分享图」打开分享界面，用 ImageRenderer 导出
  390×560 @3x（1170×1680）PNG 卡片：日期、运动类型、距离、地图快照（起点/终点标记）、配速/步数/步幅/步频/消耗/加练奖励
- 地图快照用 MKMapSnapshotter 生成；没有轨迹（老记录 / 未授权定位）时卡片用占位图，不影响分享
- 需要系统定位权限：`NSLocationWhenInUseUsageDescription`（首次开始运动时申请）；
  未授权时计时/计步照常，只是没有轨迹和地图，运动中提示条可跳系统设置
- 轨迹存进 `WorkoutSession.track`（`TrackPoint { t, lat, lon }`），旧记录没有该字段也能正常解码

### 放松拉伸跟练视频

- 入口：今日页底部「放松拉伸」卡片；结算页「跟练放松视频」卡片
- 4 段内置视频（离线，打包在 ipa 内）：颈肩放松 / 全身拉伸 / 跑后放松 / 呼吸收尾
- 每段 3 个动作步骤：视频静音循环播放，自动倒计时切换当前动作，显示动作要点、总进度、
  步骤列表（可点击跳转）、暂停 / 上一个 / 下一个；跟练时保持屏幕常亮
- 完成后显示「放松完成」遮罩，可再来一遍
- 素材来源：Mixkit Free License（视频 5065 / 553 / 5064 / 4943），已内置，无需联网
- 仅供放松引导，不构成医疗建议；出现疼痛请立即停止

## 可调参数

- 奖励数值：`StepMark/Models.swift` → `enum RewardRules`
- 默认目标 / 身高体重 / 提醒文案：`StepMark/Models.swift` → `UserPrefs`
- Bundle ID / 显示名 / 版本号：`project.yml`
- 版本号：根目录 `VERSION` 或 `python scripts/bump_version.py ...`

## 已知边界

- 模拟器与无计步协处理器的设备没有步数：App 退化为仅计时并提示；请用真机测试计步与达标
- iOS 不允许 App 在后台持续读取 CMPedometer 实时更新：App 被系统挂起时不会实时弹达标提示，回到前台后补判（用最新累计值）
- 当天已完成打卡后，已排好的重复提醒不会单独删掉当天那一条（下个提醒日照常）
- 连续里程碑能量按徽章只发一次（断签后重新达成不重复发）
- 计步 / 距离以 CMPedometer 为准，不同设备精度略有差异

## 说明

- 本机（Windows）没有 Xcode / Swift 工具链，代码未经本地编译；首次 Actions 构建若报错，把 `build-log` 工件里的错误发我，我按报错修正。
- iOS 工程由 XcodeGen 生成（`.xcodeproj` 不入库）。
