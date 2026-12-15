module: source/
level: L2
parent: ../CLAUDE.md
members:
  VeloGlanceApp.mc: 应用入口，创建 VeloGlanceView，提供机上 Menu2 设置页，转发配置刷新并在 onStop 刷盘断点
  VeloGlanceView.mc: WatchUi.DataField 薄视图壳，面向 7 款现代 Edge 桥接骑行回调、TelemetrySession 与带级渲染
  SettingsMenu.mc: 码表本机三语 Menu2 设置界面，与手机端 settings.xml 保持 13 项 1:1 完全一致（标题、顺序与选项全同步）
  TelemetrySession.mc: 遥测领域唯一编排层，编排全量指标、4 档功率窗口、统一 11 项功率副行槽位、6 项底栏槽位、速度/坡度 4 模式、心率/功率波形切换、懒加载 ANT+ 左右平衡与气象缓存
  PowerEngine.mc: 功率引擎，计算 1s/3s/10s/30s 功率、常驻 3s 平滑流与 30s 滚动均值、1 Hz 整秒桶精确/取整 NP、佳明原生自定义 7 功率区迟滞（回退 Coggan 7 区）与 6 区时间累计
  WPrimeEngine.mc: 无氧储备引擎，运行微分 W'bal 消耗/恢复模型、暂停离线恢复与 W4 低储备迟滞
  PowerBalanceEngine.mc: 左右平衡引擎，运行双边 ANT+ 3 秒滑动平均、无效脚过滤与 3.5 秒停脚超时清理
  EnvironmentEngine.mc: 环境气象与派生指标辅助引擎，提供 60s 节流 Weather 缓存、相对风向角、蒲福风级/公英制风速、无风 0 级判定及 IF/TSS/电变纯函数计算
  TrendEngine.mc: 波形分割线数据缓冲引擎，维护 36s 1 Hz 心率趋势环缓与 44s 1 Hz 录制态 3s 功率微柱环缓（暂停冻结、0W 保留）
  LapEngine.mc: 单圈引擎，追踪圈时长/距离/爬升/均速与时间加权均功，首圈对齐原生指标
  GradeEngine.mc: 坡度与爬升率引擎，使用 25m 距离抽稀滑动窗口估算坡度、30s 滑动 VAM 爬升率并过滤低速与气压跳变
  LayoutMetrics.mc: 视觉令牌与调色板真源，定义 246x322 基准网格比例常数（含 10px 底部留白）、Day/Night 64 色 MIP 色盘（含电变与风向语义色）与对比度函数
  RenderMetrics.mc: 字体、公/英制（含温度 °C/°F、风速与 VAM）与 4 档响应式几何缓存层，加载 9 套斜体 BMFont，适配全系 7 款 Edge
  VectorIcons.mc: 无状态响应式矢量图元模块，按屏宽等比缩放绘制速度条、心形、曲柄、底栏 6 项图标、坡度楔、严格单调平滑递减电变档位图与无框实心飞镖风向箭头
  PowerDeckRenderer.mc: 无状态功率主区渲染模块，绘制 Zwift 6 区时间堆叠条、固定右锚点防抖主功率/Z 徽章与三槽统一 11 项副行
  SparklineRenderer.mc: 无状态波形分割线渲染模块，绘制 E3 36s 悬浮心率折线与 P2 Zwift 风格 44s 彩色功率微柱状图
  BottomBarRenderer.mc: 无状态底栏渲染模块，绘制左里程固定 + 中/右统一 6 项自定义遥测栏（总爬升/海拔/圈爬升/总下降/VAM/距离终点）
  TelemetryBands.mc: 无状态带级渲染模块，绘制顶栏、速度副行（LP/MAX）、坡度下方 4 模式（斜坡/严格平滑档位图+2-9/温度+风力等级/温度+风速）、心率踏频与分屏布局
  SpeedSanityTest.mc: 核心算法回归测试模块，包含 15 项引擎、佳明原生 FTP/自定义功率区、6 区时间累计、顶栏拆分、纯 64 色不变量与单位换算测试
  SessionSanityTest.mc: 会话与多机型回归测试模块，包含 20 项计圈防飙速、Zwift 堆叠条、E3 心率环缓、持久化容错、Edge 540 像素锚点与 4 档响应式布局测试
  PowerBalanceTest.mc: 多槽位、气象、波形缓冲与左右平衡回归测试模块，包含 7 项双边 3s 平衡、4 档主功率多工况压测、严格递减飞轮、蒲福风级/无风 0 级、P2 功率微柱缓冲与 13 项设置循环测试
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
