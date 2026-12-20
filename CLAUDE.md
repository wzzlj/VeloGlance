project: VeloGlance - Garmin Edge 全系列（540/840/1040/550/850/1050/1060）Connect IQ 全屏骑行数据字段 (v2.8.0)
stack: Garmin Connect IQ SDK 9.3.1+ (minApiLevel 4.2.0) + Monkey C (typecheck=3) + OpenJDK 21 + Swift CoreText 4-Tier BMFont + Bash/Python 3.12 CI
directory:
  connectiq/: Monkey C 工程、三语与 4 档分辨率资源、BMFont 工具与质量门禁（11 个子目录：source/、resources/、resources-zhs/、resources-zht/、resources-edge-m/、resources-edge-l/、resources-edge-xl/、resources-icon-62/、resources-icon-68/、tools/、scripts/）
  .github/workflows/: GitHub Actions 静态质量门禁流水线
config:
  connectiq/manifest.xml: 应用元数据、7 款现代 Edge 设备目标（540/840/1040/550/850/1050/1060）、v2.8.0 版本、UserProfile 与 Ant 权限、eng/zhs/zht 语言声明
  connectiq/monkey.jungle: 启用 typecheck=3 严格类型检查，按设备路由 4 档字库与 5 档启动图标并隔离 eng/zhs/zht 字符串
  .gitignore: 排除签名私钥、侧载 .prg、编译中间产物与版本化 .iq 商店包
  .github/workflows/static-checks.yml: 在 push 与 PR 时运行 connectiq/scripts/verify.sh --static-only
