# VeloGlance `v2.8.4`

专为 **Garmin Edge 全系列（540 / 840 / 1040 / 550 / 850 / 1050 / 1060）** 打造的高对比度 Connect IQ 全屏数据字段（Complex DataField）。围绕 **35 km/h 强光一瞥即读、纯白无卡片赛车斜体排印（7.5° Barlow Bold Italic）、4 档分辨率独立光学字库、自动公/英制单位与跨地区像素级一致** 设计，涵盖顶栏实时速度色带、三区 9 槽统一 22 项遥测指标池、课程速度副行、`1s / 3s / 10s / 30s` 巨幅功率主区、Zwift 6 区时间堆叠条、W′ 无氧余额、ClimbPro 坡度楔形、双模式波形分割线、心电 5 色心形、Z5 红区告警与气压海拔。

> A Garmin **Edge Series** (`Edge 540 / 840 / 1040 / 550 / 850 / 1050 / 1060`) Connect IQ Complex DataField featuring a deckless pure-white motorsport-italic design powered by 4 resolution-matched tiers of 10 zero-clip 7.5° Barlow Bold Italic BMFonts (including `0.80× FontWorkout`), unified 22-metric slots across 3 customizable zones (9 total slots), workout speed sub-row, automatic Metric/Statute unit adaptation (`km/h · km · m` & `mph · mi · ft`), slanted live-speed accent bar, Zwift-style 6-zone stacked power time bar, floating 36s HR sparkline / 44s Zwift power micro-bars, selectable `1s / 3s / 10s / 30s` power windows, exact 64-color MIP Day/Night palettes, and single-glance telemetry.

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
  - 左侧：`44 px` 赛车斜体 **Barlow Bold** 实时速度 + 叠排斜体 `km /h`（英制自动切 `mi /h`，分屏自动切 `mph`），正下方斜杠行 `LP / AVG`（单圈均速 / 全程均速，常规骑速保持 14 px 清晰字号，`≥ 100` 自动切整数防越界）；训练课程进行时支持切换为课程速度副行（`0.80× FontWorkout` 倒计时与三态功率目标提示）。
  - 右侧：无框自适应 **1 / 2 / 3 栏**右上区，全部槽位统一接入 **22 项遥测指标池**（1 栏采用 `UpperRightHeroRenderer` 最大字号大卡片与专属矢量仪表图元，2 栏放大双槽，3 栏紧凑三槽）；`W/kg` 与 `%FTP` 严格跟随主功率平滑窗口并同步功率区着色。
- **无卡片 68 px 巨幅功率主区 + 30s 滚动功率 + 纯 64 色 MIP 日/夜双盘**：
  - 全屏纯白无灰卡基底，顶沿集成 **Zwift 风格 6 功率区时间堆叠状态条**（`220 × 6 px`，按 1 Hz 整秒骑行时间比例实时堆叠，未骑区间不占位，已骑保底 `3 px`、`Z6+Z7` 合并于第 6 段；当前所在区间增高至 `10 px` 并保底 `12 px` 宽，白天以 `1 px` 黑外 + `1 px` 白内双框强调、夜间以 `1 px` 纯白框强调，Auto Pause 与 0W 滑行冻结且随 `vg_ckpt_v1` 持久化）。
  - **68 px 赛车斜体主功率 + 100% 自动跟随佳明原生 FTP 与自定义功率区**：`≥ 1000 W` 冲刺自动切副档字号并内置斜体悬伸防撞补偿；支持 `1s / 3s / 10s / 30s` 四档主功率平滑窗口；右侧同轴叠柱基线贴齐主功率底线，上方为专用 `barlow_zone` 斜体实心 `Z1–Z7` 徽章（夜间高亮度区间自动切黑字反差），下方紧贴斜体窗口单位（`3s W` / `30s W` 等）。**自动直读码表原生 FTP 与自定义骑行功率区**（在 Garmin Connect 自由修改每区瓦数/百分比，赛中显示与赛后 Garmin Connect 报告的“各功率区时间统计”100% 对齐；老固件或未配置自动回退 Coggan 7 区，设置页只读展示当前生效值，零重复配置）；白天与夜间全量色值严格落在 64 色 MIP 硬件网格 `{00, 55, AA, FF}`（白天：`Z1 0x555555` / `Z2 0x0055AA` / `Z3 0x00AA00` / `Z4 0xAA5500` / `Z5 0xFF5500` / `Z6 0xAA0000` / `Z7 0x5500AA`；告警胶囊 `0xFF0000`）。
  - **三区 9 槽统一 22 项指标池 + 微分 W′bal + 22 项机上/手机三语设置**：功率副行默认 `NP | LP | W'`，底栏默认 `距离 | 总爬升 | 当前海拔`，与右上区共用同一套 **22 项统一指标池**（`NP / AP / LP / 30s / MAX / W/kg / %FTP / W' / 左右平衡 / IF / EF / TSS / kcal / 距离 / 距离终点 / 坡度 / 总爬升 / 当前海拔 / 圈爬升 / VAM / 温度 + 风速 / 电变档位`）；内置标准微分 **W′bal 无氧余额模型**（`CP=0` 自动跟随佳明原生 FTP、`W'=20000 J`，余额 `≤20%` 触发 / `≥25%` 解除 **W4 鲜红胶囊告警**）；支持 **Connect IQ 手机端 + Edge 码表本机纯单层原生 `Menu2` 22 项顶层三语离线设置**（`eng / zhs / zht` 74 键 100% 对等，含常用指标分组勾选、动态槽位显隐与原地单向循环切换），并无损兼容旧版升级迁移。
- **双模式波形分割线（心率折线 / Zwift 功率微柱）+ 对称心电心率 `/` 踏频 + Z5 红区强告警**：
  - 功率区与生理区之间支持切换 **E3 36 秒心率折线** 或 **P2 44 秒 Zwift 风格彩色功率微柱状图**。
  - 心率与踏频同享 **`36 px` 赛车斜体 Barlow Bold**，中轴以 35 px 抗锯齿大斜杠 `/` 分界；左侧 5 色心形内嵌 **1 px 白色心电脉冲波形**（进入 Z5 红区自动切换鲜红反白胶囊告警）；右侧经典静态 1:30 牙盘曲柄。
- **底部 0–3 栏自定义总览（接入统一 22 项指标池）**：
  - 默认 `距离 | 总爬升 | 当前海拔`，与功率副行共用 `MetricSlot.drawPipedRow` 居中竖线行渲染与两级缩字防撞，自动跟随码表公/英制设置。
- **40 套 7.5° 斜体 BMFont（4 档 × 10 套）跨地区像素同构与断点持久化**：
  - 全屏全部遥测数字与标签由 4 档分辨率、每档 10 套预烘焙 **7.5° Barlow Bold Italic** 零裁切光学比例位图字库渲染（含 `0.80× FontWorkout`），国际版与国行 APAC Edge 540 100% 像素级一致；
  - 全部矢量多边形、趋势环缓（`ByteArray`）与共享 3 槽描述符池零分配复用，消除 1 Hz 重绘 GC 抖动；
  - NP 严格 1 Hz 整秒分桶、Auto Pause 冻结且在 `≤10 s` 时钟回扣期间仍实时更新主功率/区间；计圈均速采用同帧原子锚定、实时速度一致性过滤并随断点完整持久化历史；`W'` 支持暂停实时回血与跨重启离线回血（1–24 h 上限保护）；每 30 秒、计圈及应用退出（`onStop`）自动落盘紧凑数组断点 `vg_ckpt_v2`（设置菜单激活期间暂停写入以控制峰值内存）。

---

## v2.8.4 主要更新 / What's New in v2.8.4

- **三区 9 槽统一 22 项遥测指标池**：`MetricSlot.mc` 统一管理 ID、`METRIC_ORDER`、旧版升级映射、共享 3 槽零分配描述符、居中竖线行 `drawPipedRow` 与紧凑分屏格式化；右上区支持 1/2/3 栏自适应切换（1 栏由 `UpperRightHeroRenderer.mc` 渲染大字号卡片与专属矢量仪表图元），并合并移除原独立 `BottomBarRenderer.mc`。
- **纯单层原生 `Menu2` 22 项机上设置**：`SettingsMenu.mc` 重构为纯单层原生 `Menu2`（22 项顶层设置、常用指标分组勾选、动态槽位显隐与原地单向循环切换），三语资源（`eng / zhs / zht`）扩展至 **74 键 100% 对等**。
- **4 档新增 `FontWorkout` 字库**：4 档分辨率均新增 `barlow_wo`（`0.80×` 压缩斜体，共计 **40 套 BMFont**），保障课程速度副行完整保留倒计时与目标瓦数。
- **128 KB DataField 内存根治与永久门禁**：消除重复格式化分支与冗余常驻数组，趋势环缓改用 `ByteArray`，断点升级为紧凑数组 `vg_ckpt_v2`，设置页激活期间暂停 Checkpoint 写入，并新增 `MemoryBudgetTest.mc` 永久锁定主视图、满载设置菜单与存档载荷内存预算。

---

## 安装 / Installation

- **Garmin Connect IQ Store（推荐）**：通过 Garmin Connect IQ 手机 App 或 Edge 1050/1060 机载商店搜索 **VeloGlance** 直接安装，自动匹配对应 Edge 机型的专属分辨率构建包。
- 在码表骑行活动配置中新建 **1 栏全屏数据页**，选择 **Connect IQ → VeloGlance** 即可使用（亦自动适配多分屏紧凑布局）。

---

## 目录结构 / Repository Structure

```text
VeloGlance/
├── CLAUDE.md                        # GEB L1 仓库全景地图
├── .github/workflows/
│   └── static-checks.yml            # CI 静态、4 档资源与结构门禁流水线
└── connectiq/                       # Garmin Connect IQ Monkey C 工程 (v2.8.4)
    ├── manifest.xml                 # 7 款现代 Edge 目标设备，minApiLevel 4.2.0，eng/zhs/zht
    ├── monkey.jungle                # typecheck=3，按设备路由 4 档字库与 5 档图标，三语隔离
    ├── source/                      # 29 个 .mc 模块：视图、渲染层、MetricSlot、TelemetrySession、引擎与 VM 单测
    ├── resources/                   # 英文设置项（22 项/74 键）、35x35 图标与 Tier S (246x322) 10 套斜体 BMFont
    ├── resources-zhs/               # 简体中文设置项字符串覆盖层
    ├── resources-zht/               # 繁体中文设置项字符串覆盖层
    ├── resources-edge-m/            # Tier M (Edge 1040, 282x470) 10 套 BMFont 与 40x40 图标
    ├── resources-edge-l/            # Tier L (Edge 550/850, 420x600) 10 套 BMFont 与 56x56 图标
    ├── resources-edge-xl/           # Tier XL (Edge 1050/1060, 480x800) 10 套 BMFont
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
# 1. 运行零 SDK 静态检查（XML、三语 74 键 eng/zhs/zht、4 档 40 套 BMFont、5 档图标、4 档像素预算与 GEB 同构）
bash connectiq/scripts/verify.sh --static-only

# 2. 运行全量 7 机型门禁并导出 Connect IQ Store 商店包（connectiq/bin/VeloGlance-v2.8.4.iq）
SIGNING_KEY=/path/to/developer_key.der bash connectiq/scripts/verify.sh

# （可选）重新烘焙 4 档 7.5° 赛车斜体 Barlow Bold BMFont 与 4 档高清图标（macOS Swift）
swift connectiq/tools/gen_bmfonts.swift
```
