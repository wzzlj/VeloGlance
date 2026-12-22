module: source/
level: L2
parent: ../CLAUDE.md
members:
  VeloGlanceApp.mc: 应用入口，创建 VeloGlanceView，维护 settingsActive 生命周期，提供机上 Menu2 设置页并转发刷盘
  VeloGlanceView.mc: WatchUi.DataField 薄视图壳，面向 7 款现代 Edge 扁平分发骑行/课程回调、主速度/课程副行、灰竖线、右上 1/2/3 栏与共享竖线行
  SettingsMenu.mc: 码表本机三语纯单层原生 Menu2 设置页（22 项顶层含动态勾选数 ToggleMenuItem 筛选开关、(:extendedCode) 分页、增量槽位增删、表驱动标签、算术步进、onWrap 回绕与原地单向循环切换）
  MetricSlot.mc: 三区 9 槽统一 22 项遥测指标单一真源，管理 ID/METRIC_ORDER/迁移、共享 3 槽零分配描述符、居中竖线行 drawPipedRow 与紧凑分屏格式化
  TelemetrySession.mc: 遥测领域唯一编排层，编排全量指标、三区 9 槽、settingsActive 暂停门控、vg_ckpt_v2 紧凑数组断点与传感按槽裁剪
  WorkoutTracker.mc: 双轨课程状态机，提供 32 位零分配指纹、独立步倒计时、功率目标归一化与达标评估、1.5s 防重、2.5s 双向吸收与断点导入导出
  WorkoutRenderer.mc: 无状态课程速度副行渲染模块，启用 0.80x FontWorkout 保留 03:42 与 W 并硬锁速度右缘 speedSubMaxW
  PowerEngine.mc: 功率引擎，计算同源时间归一化 1s/3s/10s/30s 功率（含 getPower10s/getZoneBoundsWatts/getZoneForWatts）、精确/取整 NP、原始 1s 6 区时间累计与自定义分区摘要
  WPrimeEngine.mc: 无氧储备引擎，运行微分 W'bal 消耗/恢复模型、单帧暂停与回弹冲刺积分、容量比例迁移断点及 W4 低储备迟滞
  PowerBalanceEngine.mc: 左右平衡引擎，运行双边 ANT+ 3 秒滑动平均、无效脚过滤、同帧去重与 3.5 秒停脚超时清理
  EnvironmentEngine.mc: 环境气象与派生指标辅助引擎，提供 32 位回绕免疫 60s Weather 缓存（2h 时效保护）、相对风向角、公英制风速、静风判定及零分配电变/IF/TSS/体重/功体比/%FTP 纯函数
  TrendEngine.mc: 波形分割线数据缓冲引擎，维护 36s ByteArray 心率趋势与分区缓存（断连 >10s 过期）及 44s 录制态功率微柱/ByteArray 分区环缓
  LapEngine.mc: 单圈引擎，追踪圈时长/距离/爬升/均速（双边对称 GPS 过滤）与时间加权均功，含待计圈离线锚点保护与首圈原生对齐
  GradeEngine.mc: 坡度与爬升率引擎，使用 14 槽 25m 距离抽稀滑动窗口估算坡度、32 槽 30s 滑动 VAM 爬升率并过滤低速、气压跳变与 >5s 断连过期
  LayoutMetrics.mc: 视觉令牌与调色板真源，定义 246x322 基准网格比例常数（含 10px 底部留白）、Day/Night 64 色 MIP 色盘（含电变大小盘/交叉链与风向语义色）与对比度函数
  RenderMetrics.mc: 字体、15s 节流公/英制与 4 档响应式几何缓存层，加载 10 套斜体 BMFont（含 FontWorkout）并缓存动态速度右缘 speedRightX/speedSubMaxW 与 bGrade
  VectorIcons.mc: 无状态响应式矢量图元模块，按屏宽等比缩放绘制速度条、心形、曲柄、路线/爬坡图标、ClimbPro 坡度楔、飞镖风向箭头及 1 栏专属轻量化仪表图元（火焰/电池/天平/标尺/阶梯块/飞轮柱）
  PowerDeckRenderer.mc: 无状态功率主区渲染模块，扁平独立绘制 Zwift 6 区时间堆叠条与固定右锚点防抖主功率/Z 徽章
  SparklineRenderer.mc: 无状态波形分割线渲染模块，同色合并绘制 E3 36s 悬浮心率折线与 P2 Zwift 风格 44s 彩色功率微柱状图（断连留空隙）
  UpperRightHeroRenderer.mc: 无状态右上区 1 栏大卡片渲染模块，复用模块上下文绘制全部 22 项指标最大字号（fGrade 24px）与专属图形/排版表达
  UpperRightRenderer.mc: 无状态右上区几何真源与 2/3 栏渲染模块，绘制灰竖线、复用 MetricSlot 的 2 栏放大双槽与 3 栏紧凑三槽（无坡度图）
  TelemetryBands.mc: 无状态带级渲染模块，绘制顶栏、主速度与对齐 speedSubMaxW 的 LP/MAX 副行、心率踏频与高度自适应紧凑分屏布局
  SpeedSanityTest.mc: 核心算法回归测试模块，包含 16 项引擎、佳明原生 FTP/自定义功率区、6 区时间累计、顶栏拆分、旧版迁移与三语同步、纯 64 色不变量与单位换算测试
  RideRegressionTest.mc: 骑行时序、信号缺失与分区回归
  SessionSanityTest.mc: 会话与多机型回归测试模块，包含 19 项计圈防飙速、Zwift 堆叠条、E3 心率环缓、Garmin 闭区间心率、持久化容错、真实字高锚点与 4 档 ClimbPro/420x60 布局测试
  PowerBalanceTest.mc: 多槽位、气象、波形缓冲与终审回归测试模块，包含 16 项双边平衡、4 档主功率、0W 功率区冻结、待机 6 色条、v2.6.6 引擎/回绕/断点边界与 22 项设置验证测试
  WorkoutTest.mc: 课程自动计圈专项回归测试模块，覆盖双轨步进、ACROPOLIS-2892 末步兜底、跨源防重、双向吸收、断点感知与 LapEngine 伴生修复
  WkgTopTimeTest.mc: 功体比、%FTP、右上区与顶栏时间切换测试模块，覆盖体重清洗、功体比/%FTP、22 项统一配色/交叉链/按激活槽传感门控/几何不变量与顶栏双模式
  UnifiedSlotV283Test.mc: v2.8.3 统一槽位专项回归测试模块，覆盖 22 项统一顺序、v2→v3 无损迁移、隐藏保留原选值、3 栏几何、PowerEngine.getZoneForWatts 及纯单层菜单动态槽位显隐与原地循环
  MemoryBudgetTest.mc: 128 KB DataField 永久内存预算回归测试（断言主视图、满载 3/3/3 原生主 Menu2、常用筛选单层循环、ByteArray 趋势环缓与存档载荷，仅 (:test) 编译）
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
