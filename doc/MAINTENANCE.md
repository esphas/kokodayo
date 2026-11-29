# Maintenance & Release Guide

本文档记录 `esphas/kokodayo` Monorepo 的目录规范、工具开发约定、GitHub Actions 构建发布流程，以及面向个人 Scoop Bucket（[`esphas/scoop-esphas`](https://github.com/esphas/scoop-esphas)，已启用 Excavator）的分发约定。

## 仓库结构

```text
kokodayo/
├── .github/workflows/
│   ├── ci.yml               # PR / push main：PowerShell 语法与编码校验 + 全量工具试构建
│   └── release.yml          # Tag 触发：按工具独立编译、打包 zip、生成 checksums.txt 并发布 Release
├── doc/
│   └── MAINTENANCE.md       # 本文档
├── tools/
│   └── <tool>/              # 每个工具独立目录（小写字母、数字、短横线）
│       ├── src/             # 源码（可选，视工具复杂度组织）
│       ├── defaults/        # 只读默认配置模板（如需 Scoop persist 持久化配置）
│       ├── build.ps1        # 统一构建契约（必需）
│       └── README.md        # 工具使用说明、排错与对应 Scoop manifest 蓝图
├── AGENTS.md                # AI 协作入口（指向本文档）
├── LICENSE                  # MIT
└── Readme.md                # 极简门面
```

### 当前工具列表

| 工具 | 路径 | 说明 |
|---|---|---|
| `antigravity-proxy` | [`tools/antigravity-proxy`](../tools/antigravity-proxy/README.md) | 为 Google Antigravity 单独注入代理环境变量的轻量无窗口启动器与快捷方式管理工具 |

## 工具开发与构建契约

### 1. 统一 `build.ps1` 接口

每个位于 `tools/<tool>/` 的工具必须提供 `build.ps1`，支持 `-Version` 与 `-OutDir` 参数：

```powershell
.\tools\<tool>\build.ps1 -Version "1.0.0" -OutDir ".\dist\<tool>"
```

- **不提交编译产物**：`.exe`、`.zip`、`dist/`、`release/`、`tools/*/data/` 均由 `.gitignore` 忽略，二进制由 GitHub Actions 在发版时统一编译。
- **平铺输出**：`build.ps1` 应将待打包的全部**只读运行文件**直接输出到 `-OutDir` 根目录（不要再套一层 `<tool>-<version>/` 子目录），这样 Scoop 无需配置 `extract_dir`。
- **只读与持久化分离**：若工具有用户配置或运行时数据（日志、状态、备份等），应统一放在独立子目录（如 `data/`），且发行包中**不直接包含** `data/` 下的用户文件，而是通过 `defaults/` 模板配合 Scoop `persist` + `pre_install` 初始化。

### 2. Windows 编码与兼容性约定

- 暴露给 Scoop `bin` 的 `.ps1` 脚本须同时兼容 **Windows PowerShell 5.1** 与 **PowerShell 7+**。
- 含中文等非 ASCII 字符的 `.ps1` 文件必须保存为 **UTF-8 with BOM**（防止 Windows PowerShell 5.1 按 GBK/CP936 乱码）；[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) 会自动校验。
- 运行时读写的用户配置文件（`.ini` / `.json` 等）与 `checksums.txt` 统一使用 **UTF-8 without BOM**，解析配置时同时防御性剥离可能由外部编辑器引入的 BOM。

## 版本号、Tag 与自动发布

### Tag 与 Release 规范

- **Tag 格式**：`<tool>-v<semver>`（例如 `antigravity-proxy-v1.0.0`，预发布如 `antigravity-proxy-v1.0.0-rc.1`）。
  - 不使用 `/`（避免 Release 下载 URL 中被转义为 `%2F`）。
- **Release 资产**（由 [`.github/workflows/release.yml`](../.github/workflows/release.yml) 自动生成）：
  - `<tool>-<version>.zip`
  - `checksums.txt`（标准 GNU `sha256sum` 格式：`<lowercase-sha256>  <tool>-<version>.zip`，UTF-8 无 BOM，LF 换行）

### 发版命令

```powershell
git tag <tool>-v<version>
git push origin <tool>-v<version>
```

也可在 GitHub Actions 页面手动触发 `Release Tool`（`workflow_dispatch`）执行不发版的打包试跑并下载构建产物检查。

## Scoop Bucket 集成规范（`esphas/scoop-esphas`）

```powershell
scoop bucket add esphas https://github.com/esphas/scoop-esphas
scoop install esphas/<tool>
```

编写新工具的 Scoop manifest 时遵循以下要点：

1. **`checkver`（免 API 限流且抗分页）**：
   ```json
   "checkver": {
       "url": "https://github.com/esphas/kokodayo/releases?q=<tool>",
       "regex": "releases/tag/<tool>-v([\\d.]+)\""
   }
   ```
   - 走网页检索端点无需 GitHub API Token，且服务端按 `<tool>` 过滤（注意不带 `-v`，因 GitHub 检索按词匹配 Release 标题 `<tool> v<version>`），避免多工具发版后 `/tags` 第一页（仅 10 条）分页漏检。
   - 末尾锚定双引号 `"`，不会误抓带 `-rc.1` 等后缀的预发布版本。
2. **`autoupdate`**：
   ```json
   "autoupdate": {
       "url": "https://github.com/esphas/kokodayo/releases/download/<tool>-v$version/<tool>-$version.zip",
       "hash": {
           "url": "$baseurl/checksums.txt"
       }
   }
   ```
3. **`persist` 仅持久化目录**：始终持久化目录（如 `"persist": "data"`，Scoop 创建 NTFS 目录联接），不要持久化单个文件（硬链接易被编辑器原子保存破坏）。
4. **区分升级与真卸载**：涉及外部系统副作用（如接管快捷方式）的工具，在 `pre_uninstall` 中必须通过 `if ($cmd -eq 'uninstall') { ... }` 避免 `scoop update` 误触发清理/还原。
5. **稳定路径引用**：任何写入外部快捷方式或注册表的路径必须指向 Scoop 稳定的 `current` 目录，而非带版本号的目录。

## 接入新工具清单

1. 在 `tools/<new-tool>/` 创建源码、文档与遵循 `-Version` / `-OutDir` 契约的 `build.ps1`。
2. 本地试跑 `.\tools\<new-tool>\build.ps1 -Version "0.1.0"` 验证产出。
3. 在本文档工具列表登记新工具。
4. 推送 `main` 并打 `<new-tool>-v0.1.0` Tag，无需修改任何 GitHub Actions workflow。
5. 将首版 manifest 提交到 `esphas/scoop-esphas` 的 `bucket/<new-tool>.json`，后续由 Excavator 自动跟进。
