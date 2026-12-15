module: source/
level: L2
parent: ../CLAUDE.md
members:
  VeloGlanceApp.mc: 应用入口，创建 VeloGlanceView，提供机上 Menu2 设置页，转发配置刷新并在 onStop 刷盘断点
  VeloGlanceView.mc: WatchUi.DataField 薄视图壳，面向 7 款现代 Edge 桥接骑行回调、TelemetrySession 与带级渲染
  SettingsMenu.mc: 码表本机三语 Menu2 设置界面，只读展示佳明原生 FTP 与自定义功率区，支持离线调节坡度下方栏位、功率窗口、副槽、7 项右槽与 W' 参数
  TelemetrySession.mc: 遥测领域唯一编排层，自动读取佳明原生 FTP/功率区/心率区/电变/最大功率/卡路里，计算 IF/TSS，按需懒加载 ANT+ 左右平衡并持有五大引擎
  PowerEngine.mc: 功率引擎，计算 1s/3s/10s/30s 功率、30s 滚动均值、1 Hz 整秒桶精确/取整 NP、佳明原生自定义 7 功率区迟滞（回退 Coggan 7 区）与 6 区时间累计
  WPrimeEngine.mc: 无氧储备引擎，运行微分 W'bal 消耗/恢复模型、暂停离线恢复与 W4 低储备迟滞
  PowerBalanceEngine.mc: 左右平衡引擎，运行双边 ANT+ 3 秒滑动平均、无效脚过滤与 3.5 秒停脚超时清理
  LapEngine.mc: 单圈引擎，追踪圈时长/距离/爬升/均速与时间加权均功，首圈对齐原生指标
  GradeEngine.mc: 坡度引擎，使用 25m 距离抽稀滑动窗口估算坡度并过滤低速与气压跳变
  LayoutMetrics.mc: 视觉令牌与调色板真源，定义 246x322 基准网格比例常数、Day/Night 64 色 MIP 色盘（含电变档位强调色）与对比度函数
  RenderMetrics.mc: 字体、公/英制单位与 4 档响应式几何缓存层，加载 9 套斜体 BMFont，保证 246x322 逐像素恒等并适配 1040/550/850/1050/1060
  VectorIcons.mc: 无状态响应式矢量图元模块，按屏宽等比缩放绘制斜切速度条、心电心形、曲柄、底栏图标、坡度楔与电子变速牙盘/飞轮图形
  PowerDeckRenderer.mc: 无状态功率主区渲染模块，绘制自适应 Zwift 6 区时间堆叠条、固定右锚点防抖主功率/Z 徽章与 7 项可扩展右槽副行（W'/50%-50%/G 2-9/IF/TSS/MAX/kcal）
  TelemetryBands.mc: 无状态带级渲染模块，绘制顶栏、坡度下方 3 模式（斜坡/档位图/档位数字）、E3 心率折线、公/英制五段带与自适应分屏布局
  SpeedSanityTest.mc: 核心算法回归测试模块，包含 15 项引擎、佳明原生 FTP/自定义功率区、6 区时间累计、顶栏拆分、纯 64 色不变量与单位换算测试
  SessionSanityTest.mc: 会话与多机型回归测试模块，包含 20 项计圈防飙速、Zwift 堆叠条、E3 心率环缓、持久化容错、Edge 540 像素恒等与 4 档响应式布局测试
  PowerBalanceTest.mc: 右槽、电变与左右平衡回归测试模块，包含 3 项双边 3 秒滑动平均、IF/TSS/电变清洗、7 项右槽与 3 项坡度下方栏位循环测试
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
