module: source/
level: L2
parent: ../CLAUDE.md
members:
  VeloGlanceApp.mc: 应用入口，创建 VeloGlanceView，提供机上 Menu2 设置页，转发配置刷新并在 onStop 刷盘断点
  VeloGlanceView.mc: WatchUi.DataField 薄视图壳，面向 7 款现代 Edge 扁平分发骑行/课程回调、主速度/课程副行、右上区无框双槽 8 模式、视口重算与带级渲染
  SettingsMenu.mc: 码表本机三语 Menu2 设置界面，与手机端 settings.xml 保持 16 项 1:1 完全一致（含速度副行 3 档与右上区双槽 8 项）
  TelemetrySession.mc: 遥测领域唯一编排层，编排全量指标、课程自动计圈/待机预览、功体比、%FTP、右上区双槽 8 模式、顶栏时间切换、4 档功率窗口、12 项功率副行与 6 项底栏槽位
  WorkoutTracker.mc: 双轨课程状态机，提供 32 位零分配指纹、独立步倒计时、功率目标归一化与达标评估、1.5s 防重、2.5s 双向吸收与断点导入导出
  WorkoutRenderer.mc: 无状态课程速度副行渲染模块，绘制待机 --:-- / --、倒计时/功率带三态着色与末 10s > 下步预告
  PowerEngine.mc: 功率引擎，计算同源时间归一化 1s/3s/10s/30s 功率（含 getPower10s/getZoneBoundsWatts）、精确/取整 NP、原始 1s 6 区时间累计与自定义分区摘要
  WPrimeEngine.mc: 无氧储备引擎，运行微分 W'bal 消耗/恢复模型、单帧暂停与回弹冲刺积分、容量比例迁移断点及 W4 低储备迟滞
  PowerBalanceEngine.mc: 左右平衡引擎，运行双边 ANT+ 3 秒滑动平均、无效脚过滤、同帧去重与 3.5 秒停脚超时清理
  EnvironmentEngine.mc: 环境气象与派生指标辅助引擎，提供 32 位回绕免疫 60s Weather 缓存（2h 时效保护）、相对风向角、蒲福风级/公英制风速、无风 0 级判定及零分配电变/IF/TSS/体重/功体比/%FTP 纯函数
  TrendEngine.mc: 波形分割线数据缓冲引擎，维护 36s 心率趋势与分区缓存（断连 >10s 过期）及 44s 录制态 3s 功率微柱环缓（暂停冻结、0W 留点、断连留空）
  LapEngine.mc: 单圈引擎，追踪圈时长/距离/爬升/均速（双边对称 GPS 过滤）与时间加权均功，含待计圈离线锚点保护与首圈原生对齐
  GradeEngine.mc: 坡度与爬升率引擎，使用 25m 距离抽稀滑动窗口估算坡度、精准 30s 滑动 VAM 爬升率并过滤低速、气压跳变与 >5s 断连过期
  LayoutMetrics.mc: 视觉令牌与调色板真源，定义 246x322 基准网格比例常数（含 10px 底部留白）、Day/Night 64 色 MIP 色盘（含电变大小盘/交叉链与风向语义色）与对比度函数
  RenderMetrics.mc: 字体、15s 节流公/英制（含温度 °C/°F、风速与 VAM）与 4 档响应式几何缓存层，加载 9 套斜体 BMFont，防 ClimbPro 缩高碰撞并适配全系 7 款 Edge
  VectorIcons.mc: 无状态响应式矢量图元模块，按屏宽等比缩放绘制速度条、心形、曲柄、底栏 6 项图标、坡度楔与无框实心飞镖风向箭头
  PowerDeckRenderer.mc: 无状态功率主区渲染模块，扁平独立绘制 Zwift 6 区时间堆叠条（含待机 6 色均分预览）、固定右锚点防抖主功率/Z 徽章与三槽统一 12 项副行（含 W/kg 与 IF/TSS 过期灰显）
  SparklineRenderer.mc: 无状态波形分割线渲染模块，同色合并绘制 E3 36s 悬浮心率折线与 P2 Zwift 风格 44s 彩色功率微柱状图（断连留空隙）
  BottomBarRenderer.mc: 无状态底栏渲染模块，绘制左里程固定 + 中/右统一 6 项自定义遥测栏（总爬升/海拔/圈爬升/总下降/VAM/距离终点）
  UpperRightRenderer.mc: 无状态右上区双槽渲染模块，绘制无框等高居中双槽 8 模式（ClimbPro 多色坡度数字/坡度图形/G1 撞色档位/W/kg/%FTP/风级/风速/空白关闭）
  TelemetryBands.mc: 无状态带级渲染模块，绘制顶栏（字宽缓存、圈时/骑行 ↔ 骑行/总时切换）、主速度与 LP/MAX 副行、心率踏频与高度自适应紧凑分屏布局
  SpeedSanityTest.mc: 核心算法回归测试模块，包含 16 项引擎、佳明原生 FTP/自定义功率区、6 区时间累计、顶栏拆分、v2.5.1 迁移与三语同步、纯 64 色不变量与单位换算测试
  SessionSanityTest.mc: 会话与多机型回归测试模块，包含 19 项计圈防飙速、Zwift 堆叠条、E3 心率环缓、Garmin 闭区间心率、持久化容错、真实字高锚点与 4 档 ClimbPro/420x60 布局测试
  PowerBalanceTest.mc: 多槽位、气象、波形缓冲与终审回归测试模块，包含 16 项双边平衡、4 档主功率、0W 功率区冻结、待机 6 色条、v2.6.6 引擎/回绕/断点边界与 16 项设置循环测试
  WorkoutTest.mc: 课程自动计圈专项回归测试模块，覆盖双轨步进、ACROPOLIS-2892 末步兜底、跨源防重、双向吸收、断点感知与 LapEngine 伴生修复
  WkgTopTimeTest.mc: 功体比、%FTP、右上区双槽与顶栏时间切换测试模块，覆盖体重清洗、功体比/%FTP 与窗口同步、G1/坡度/功率区配色、交叉链矩阵、4 档无框等高双槽几何不变量、双槽空白/重复与顶栏双模式
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
