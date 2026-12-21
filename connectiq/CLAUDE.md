module: connectiq/
level: L2
parent: ../CLAUDE.md
members:
  manifest.xml: 应用清单，声明 v2.8.4、7 款现代 Edge 设备（540/840/1040/550/850/1050/1060）、minApiLevel 4.2.0、UserProfile 与 Ant 权限、eng/zhs/zht
  monkey.jungle: 构建配置，启用 typecheck=3，按设备路由 4 档字库与 5 档图标并隔离 resources-zhs 与 resources-zht
  source/: Monkey C 源码、机上纯单层原生 Menu2 设置页（动态槽位显隐 + 原地循环切换）及 4 档分辨率 VM 单元测试，共 29 个 .mc 文件
  resources/: 默认英文配置项（22 项顶层设置、22 项常用指标分组勾选与只读原生 FTP/功率区/体重）、Tier S（246x322）35x35 启动图标与 10 套 7.5° 赛车斜体 Barlow Bold BMFont 字库（含 0.80x FontWorkout）
  resources-zhs/: 简体中文设置项字符串覆盖层，键集合与英文资源一致
  resources-zht/: 繁体中文设置项字符串覆盖层，键集合与英文资源一致
  resources-edge-m/: Tier M（Edge 1040，282x470）9 套 1.14x 斜体 BMFont 与 40x40 启动图标
  resources-edge-l/: Tier L（Edge 550/850，420x600）9 套 1.69x 斜体 BMFont 与 56x56 启动图标
  resources-edge-xl/: Tier XL（Edge 1050/1060，480x800）9 套 1.93x 斜体 BMFont 字库
  resources-icon-62/: Edge 1060 专用 62x62 启动图标覆盖层
  resources-icon-68/: Edge 1050 专用 68x68 启动图标覆盖层
  tools/: macOS CoreText 4 档光学字距 BMFont 与高清图标烘焙脚本及 Barlow-Bold.ttf
  scripts/: 统一本地与 CI 质量门禁及 7 机型 Connect IQ Store .iq 发布验证脚本
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
