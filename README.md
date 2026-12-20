# VeloGlance `v2.8.1`

专为 **Garmin Edge 全系列（540 / 840 / 1040 / 550 / 850 / 1050 / 1060）** 打造的高对比度 Connect IQ 全屏数据字段（Complex DataField）。围绕 **35 km/h 强光一瞥即读、纯白无卡片赛车斜体排印（7.5° Barlow Bold Italic）、4 档分辨率独立光学字库、自动公/英制单位与跨地区像素级一致** 设计，涵盖顶栏实时速度色带、`1s / 3s / 10s / 30s` 巨幅功率主区、Zwift 6 区时间堆叠条、W′ 无氧余额、ClimbPro 坡度楔形、悬浮 36 秒心率折线、心电 5 色心形、Z5 红区告警与气压海拔。

> A Garmin **Edge Series** (`Edge 540 / 840 / 1040 / 550 / 850 / 1050 / 1060`) Connect IQ Complex DataField featuring a deckless pure-white motorsport-italic design powered by 4 resolution-matched tiers of 9 zero-clip 7.5° Barlow Bold Italic BMFonts, automatic Metric/Statute unit adaptation (`km/h · km · m` & `mph · mi · ft`), slanted live-speed accent bar, Zwift-style 6-zone stacked power time bar, floating 36s HR trend sparkline, selectable `1s / 3s / 10s / 30s` power windows, exact 64-color MIP Day/Night palettes, and single-glance telemetry.

---

## 支持机型矩阵 / Supported Garmin Edge Models

| 档位 / Tier | 机型 / Models | 屏幕分辨率 / Resolution | 字库倍率 / Font Tier | 启动图标 / Launcher Icon |
| :--- | :--- | :--- | :--- | :--- |
| **Tier S** | Edge 540 / 540 Solar, Edge 840 / 840 Solar | `246 × 322` (64-color MIP) | `1.00×` (`resources/fonts`) | `35 × 35` |
| **Tier M** | Edge 1040 / 1040 Solar | `282 × 470` (64-color MIP) | `1.14×` (`resources-edge-m`) | `40 × 40` |
| **Tier L** | Edge 550, Edge 850 | `420 × 600` (16-bit LCD) | `1.69×` (`resources-edge-l`) | `56 × 56` |
| **Tier XL** | Edge 1050, Edge 1060 | `480 × 800` (16-bit LCD) | `1.93×` (`resources-edge-xl`) | `68 × 68` (1050) / `62 × 62` (1060) |

---

## 核心特性 / Features

- **纯黑精简顶栏 + 2 px 斜切实时速度条**：
  - 白天 `#000000` 纯黑顶栏（`23 px`）无缝融入 Edge 540 物理黑色玻璃边框，左侧 18 px 粗斜体全尺寸当前时间（自动同步系统 12/24 小时制，15 秒节流轮询；12 小时制贴底附 8 px 小字 `AM`/`PM` 且主时钟永不缩字），右侧 `圈时间 / 骑行时间`（圈时间 `≥ 1h` 采用佳明原生左上角 8 px 上标小时 `¹04:12` 与右侧 `H:MM:SS` 一眼区分）。
  - 顶栏正下方紧贴 **2 px 右端斜切实时速度条**（`0–50 km/h` 动态比例推进），采用纯 64 色高可见亮绿（白天 `0x00FF00` / 夜间 `0x55FF55`）。
- **纯白无卡片速左坡右双区（公/英制自适应）**：
  - 左侧：`44 px` 赛车斜体 **Barlow Bold** 实时速度 + 叠排斜体 `km /h`（英制自动切 `mi /h`，分屏自动切 `mph`），正下方斜杠行 `LP / AVG`（单圈均速 / 全程均速，常规骑速保持 14 px 清晰字号，`≥ 100` 自动切整数防越界）。
  - 右侧：无框等高居中双槽（`右上区·上` 默认 **ClimbPro 多色坡度数字**，`右上区·下` 默认 **坡度图形**），两槽之间纯留白且均支持 **8 项自由互换**（坡度数字 / 坡度图形 / G1 撞色电变档位 / 功体比 `W/kg` / 功率百分比 `%FTP` / 温度+风级 / 温度+风速 / 空白关闭）；`W/kg` 与 `%FTP` 严格跟随主功率 `1s/3s/10s/30s` 平滑窗口并同步功率区着色。
- **无卡片 68 px 巨幅功率主区 + 30s 滚动功率 + 纯 64 色 MIP 日/夜双盘**：
  - 全屏纯白无灰卡基底，顶沿集成 **Zwift 风格 6 功率区时间堆叠状态条**（`220 × 6 px`，按 1 Hz 整秒骑行时间比例实时堆叠，未骑区间不占位，已骑保底 `3 px`、`Z6+Z7` 合并于第 6 段；当前所在区间增高至 `10 px` 并保底 `12 px` 宽，白天以 `1 px` 黑外 + `1 px` 白内双框强调、夜间以 `1 px` 纯白框强调，Auto Pause 与 0W 滑行冻结且随 `vg_ckpt_v1` 持久化）。
  - **68 px 赛车斜体主功率 + 100% 自动跟随佳明原生 FTP 与自定义功率区**：`≥ 1000 W` 冲刺自动切副档字号并内置斜体悬伸防撞补偿；支持 `1s / 3s / 10s / 30s` 四档主功率平滑窗口；右侧同轴叠柱基线贴齐主功率底线，上方为专用 `barlow_zone` 斜体实心 `Z1–Z7` 徽章（夜间高亮度区间自动切黑字反差），下方紧贴斜体窗口单位（`3s W` / `30s W` 等）。**自动直读码表原生 FTP 与自定义骑行功率区**（在 Garmin Connect 自由修改每区瓦数/百分比，赛中显示与赛后 Garmin Connect 报告的“各功率区时间统计”100% 对齐；老固件或未配置自动回退 Coggan 7 区，设置页只读展示当前生效值，零重复配置）；白天与夜间全量色值严格落在 64 色 MIP 硬件网格 `{00, 55, AA, FF}`（白天：`Z1 0x555555` / `Z2 0x0055AA` / `Z3 0x00AA00` / `Z4 0xAA5500` / `Z5 0xFF5500` / `Z6 0xAA0000` / `Z7 0x5500AA`；告警胶囊 `0xFF0000`）。
  - **全自定义三槽功率副行 + 微分 W′bal + 1:1 机上/手机三语设置**：下方居中三槽默认 `NP | LP | W'`，每槽均可独立从 **11 项统一指标池**自由切换（`NP / AP / LP / W' / 30s / MAX / 左右平衡 / 电变档位 / IF / TSS / kcal`）；内置标准微分 **W′bal 无氧余额模型**（`CP=0` 自动跟随佳明原生 FTP、`W'=20000 J`，余额 `≤20%` 触发 / `≥25%` 解除 **W4 鲜红胶囊告警**）；支持 **Connect IQ 手机端 + Edge 码表本机 `Menu2` 13 项 1:1 三语离线设置**（`eng / zhs / zht`），并无损兼容 `v2.5.1` 升级迁移。
- **双模式波形分割线（心率折线 / Zwift 功率微柱）+ 对称心电心率 `/` 踏频 + Z5 红区强告警**：
  - 功率区与生理区之间支持切换 **E3 36 秒心率折线** 或 **P2 44 秒 Zwift 风格彩色功率微柱状图**。
  - 心率与踏频同享 **`36 px` 赛车斜体 Barlow Bold**，中轴以 35 px 抗锯齿大斜杠 `/` 分界；左侧 5 色心形内嵌 **1 px 白色心电脉冲波形**（进入 Z5 红区自动切换鲜红反白胶囊告警）；右侧经典静态 1:30 牙盘曲柄。
- **底部三图标自定义总览（距离固定 `|` 中槽 6 项 `|` 右槽 6 项）**：
  - 左侧固定里程，中/右槽默认 `总爬升 | 当前海拔`，均可统一切换 **总爬升 / 当前海拔 / 圈爬升 / 总下降 / VAM 爬升率 / 距离终点**（自动跟随码表公/英制设置），三级防撞收紧保证极端读数零粘连。
- **9 套 7.5° 斜体 BMFont 跨地区像素同构与断点持久化**：
  - 全屏全部遥测数字与标签由 9 套预烘焙 **7.5° Barlow Bold Italic** 零裁切光学比例位图字库渲染，国际版与国行 APAC Edge 540 100% 像素级一致；
  - 全部矢量多边形与时钟/时长文本复用预分配缓存，消除 1 Hz 重绘 GC 抖动；
  - NP 严格 1 Hz 整秒分桶、Auto Pause 冻结且在 `≤10 s` 时钟回扣期间仍实时更新主功率/区间；计圈均速采用同帧原子锚定、实时速度一致性过滤并随断点完整持久化历史；`W'` 支持暂停实时回血与跨重启离线回血（1–24 h 上限保护）；每 30 秒、计圈及应用退出（`onStop`）自动落盘类型校验与跨活动隔离的 `vg_ckpt_v1` `Application.Storage` 断点。

---

## v2.5 主要更新 / What's New in v2.5

- **Garmin Edge 全系列原生适配（540 / 840 / 1040 / 550 / 850 / 1050 / 1060）**：剔除旧款 30 系列，聚焦 `minApiLevel="4.2.0"` 现代 Edge 全系；通过 `monkey.jungle` 按机型路由 **4 档分辨率独立字库**（共 36 套零裁切 7.5° Barlow Bold Italic BMFont）与 **5 档精确尺寸启动图标**（`35 / 40 / 56 / 62 / 68 px`），`.iq` 商店包内每款机型仅打包自有字库，零体积浪费。
- **响应式几何引擎 + Edge 540 逐像素恒等**：`RenderMetrics` 在 `onLayout` 一次缓存全部横纵锚点、呼吸间距、矢量图元倍率与自适应分屏阈值——在 `246 × 322`（540/840）上与 `v2.4.0` 保持 **0 像素偏差**（由 VM 单元测试锁死），在 `1040 / 550 / 850 / 1050 / 1060` 高分修长屏上纵向五段均匀呼吸、矢量图标与 E3 心率折线等比锐利放大。
- **自动直读佳明原生 FTP 与自定义功率区（100% 赛中/赛后对齐）**：通过 `UserProfile.getFunctionalThresholdPower` 与 `UserProfile.getPowerZones` 自动同步用户在 Garmin Connect 配置的 FTP 与自定义功率分区（支持极化训练拉宽 Z2 或教练定制分区，并与码表原生页及赛后 Garmin Connect 功率区时间报告 100% 对齐；设置页只读展示实时生效值，不再需要手动重复输入 FTP）；同步修复 Edge 骑行心率区 `minZ1 == 0` 的读取兼容。
- **码表本机离线设置页 + 英/简/繁三语支持**：新增 `SettingsMenu.mc`（`AppBase.getSettingsView()` + 原生 `WatchUi.Menu2`），与手机端 13 项设置 1:1 同步；支持 `eng / zhs / zht` 48 键 100% 对等。
- **Connect IQ Store 纯商城发布门禁**：移除仓库中的侧载 `.prg` 产物；`verify.sh` 覆盖三语/只读与数值边界、16 项设置 1:1 同构、4 档字库像素预算与栈帧静态校验、全部 7 款机型 `-l 3 -w` 零警告编译、单包 `VeloGlance-v2.8.1.iq` 完整性核验、4 档分辨率各 **65/65 VM 单元测试 PASS** 与实时模拟器冒烟。

---

## 安装 / Installation

- **Garmin Connect IQ Store（推荐）**：通过 Garmin Connect IQ 手机 App 或 Edge 1050/1060 机载商店搜索 **VeloGlance** 直接安装，自动匹配对应 Edge 机型的专属分辨率构建包。
- 在码表骑行活动配置中新建 **1 栏全屏数据页**，选择 **Connect IQ → VeloGlance** 即可使用（亦自动适配多分屏紧凑布局）。

---

## 目录结构 / Repository Structure

```text
veloglance-540/
├── CLAUDE.md                        # GEB L1 仓库全景地图
├── .github/workflows/
│   └── static-checks.yml            # CI 静态、4 档资源与结构门禁流水线
└── connectiq/                       # Garmin Connect IQ Monkey C 工程 (v2.8.1)
    ├── manifest.xml                 # 7 款现代 Edge 目标设备，minApiLevel 4.2.0，eng/zhs/zht
    ├── monkey.jungle                # typecheck=3，按设备路由 4 档字库与 5 档图标，三语隔离
    ├── source/                      # 模块化视图、响应式渲染层、TelemetrySession、七大引擎与 51 项 VM 单测
    ├── resources/                   # 英文设置项、35x35 图标与 Tier S (246x322) 9 套斜体 BMFont
    ├── resources-zhs/               # 简体中文设置项字符串覆盖层
    ├── resources-zht/               # 繁体中文设置项字符串覆盖层
    ├── resources-edge-m/            # Tier M (Edge 1040, 282x470) 9 套 BMFont 与 40x40 图标
    ├── resources-edge-l/            # Tier L (Edge 550/850, 420x600) 9 套 BMFont 与 56x56 图标
    ├── resources-edge-xl/           # Tier XL (Edge 1050/1060, 480x800) 9 套 BMFont
    ├── resources-icon-62/           # Edge 1060 专用 62x62 启动图标
    ├── resources-icon-68/           # Edge 1050 专用 68x68 启动图标
    ├── tools/                       # Swift CoreText 4 档斜体 BMFont 与高清图标烘焙脚本
    └── scripts/
        └── verify.sh                # 4 档静态检查、7 机型零警告编译、.iq 商店包导出与 4 档 VM 单测门禁
```

---

## 本地验证、构建商店包与测试 / Verify, Export Store `.iq` & Test

环境要求：**Connect IQ SDK 9.3.1+**（含 `edge540 / 840 / 1040 / 550 / 850 / 1050 / 1060` 设备包）、**OpenJDK 21**、**Python 3**、Garmin 开发者签名私钥（`.der`）。

```bash
# 1. 运行零 SDK 静态检查（XML、三语键 eng/zhs/zht、4 档 36 套 BMFont、5 档图标、4 档像素预算与 GEB 同构）
bash connectiq/scripts/verify.sh --static-only

# 2. 运行全量 7 机型门禁并导出 Connect IQ Store 商店包（connectiq/bin/VeloGlance-v2.8.1.iq）
SIGNING_KEY=/path/to/developer_key.der bash connectiq/scripts/verify.sh

# （可选）重新烘焙 4 档 7.5° 赛车斜体 Barlow Bold BMFont 与 4 档高清图标（macOS Swift）
swift connectiq/tools/gen_bmfonts.swift
```
