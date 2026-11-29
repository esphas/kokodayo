# antigravity-proxy

给 Google Antigravity 单独注入代理环境变量的轻量无窗口启动器与快捷方式管理工具，原生适配 Scoop 生命周期。

## 背景

Antigravity 的登录和网络请求由 Go 编写的 `language_server.exe` 发出，**只读 `HTTPS_PROXY` / `HTTP_PROXY` 环境变量，不认 Windows 系统代理**。

本工具通过一个 ~7 KB 的原生无窗口启动器（`LaunchAntigravity.exe`），仅在启动 Antigravity 时从持久化配置注入代理环境变量，不污染系统环境变量；并提供统一 CLI 幂等接管和修复 Antigravity 升级后被重置的快捷方式。

## 安装（Scoop）

```powershell
scoop bucket add esphas https://github.com/esphas/scoop-esphas
scoop install esphas/antigravity-proxy
```

首次安装会自动初始化默认代理配置（`http://127.0.0.1:1080`）并接管现有的 Antigravity 快捷方式（若本机尚未安装 Antigravity，会友好跳过而不中断安装）。

## 常用命令

```powershell
# 查看安装路径、当前代理配置、Antigravity 版本及所有快捷方式状态
antigravity-proxy status

# Antigravity 升级后修复被重置的快捷方式（幂等，保留原有附加参数）
antigravity-proxy repair
antigravity-proxy repair --dry-run      # 仅预览不写入

# 查看 / 修改 / 重置代理地址（下次启动 Antigravity 即生效）
antigravity-proxy proxy
antigravity-proxy proxy set http://127.0.0.1:7890
antigravity-proxy proxy set http://127.0.0.1:7890 --no-proxy "localhost,127.0.0.1,::1"
antigravity-proxy proxy reset

# 用编辑器直接打开 data\proxy.ini
antigravity-proxy edit

# 查看或清空启动器日志
antigravity-proxy log
antigravity-proxy log --tail 50
antigravity-proxy log --clear

# 从终端直接经代理启动 Antigravity
antigravity-proxy launch
antigravity-proxy launch -- .

# 将快捷方式还原为直接指向 Antigravity.exe（保留原附加参数）
antigravity-proxy restore
```

Scoop 同时会在开始菜单创建 **Antigravity Proxy Repair** 快捷方式，Antigravity 升级后也可以直接双击修复。

## 目录与持久化设计

程序只读文件与用户持久化数据严格分离：

- **只读程序目录**（`<scoop>\apps\antigravity-proxy\current\`）：
  - `LaunchAntigravity.exe`：无窗口启动器（自动指向 Scoop 稳定的 `current` 路径，升级无感切换）
  - `antigravity-proxy.ps1` / `antigravity-proxy.cmd`：统一 CLI
  - `defaults\proxy.ini`：默认配置模板
  - `VERSION`：版本号
- **Scoop 持久化数据目录**（`<scoop>\persist\antigravity-proxy\data\`，通过目录联接挂载到 `current\data\`）：
  - `proxy.ini`：用户代理配置（`scoop update` 永不覆盖）
  - `state.json`：记录检测到的 `Antigravity.exe` 路径、版本与上次修复信息
  - `launcher.log` / `launcher.log.1`：自动轮转日志（超过 256 KB 轮转，总占用 ≤ 512 KB）
  - `backups\`：修改快捷方式前的 `.lnk` 备份（自动保留最近 20 份）

## 卸载行为

```powershell
scoop uninstall antigravity-proxy      # 自动还原快捷方式，保留 persist\data 配置
scoop uninstall -p antigravity-proxy   # 自动还原快捷方式并清除持久化数据
```

仅在真正卸载（`$cmd -eq 'uninstall'`）时触发 `restore`；`scoop update` 升级过程中不会还原快捷方式或覆盖配置。

## 排错

| 现象 | 原因 | 处理 |
|---|---|---|
| `dial tcp 8.x.x.x:443 ... connectex`（无 `proxyconnect`） | Antigravity 升级重置了快捷方式 | 运行 `antigravity-proxy repair`（或开始菜单 **Antigravity Proxy Repair**） |
| `proxyconnect tcp: dial tcp 127.0.0.1:1080 ... refused` | 代理端口未监听或端口不匹配 | 检查代理客户端，或用 `antigravity-proxy proxy set <url>` 修改端口 |
| 启动弹窗提示目标程序不存在 | Antigravity 被移动或重装 | 运行 `antigravity-proxy repair` 重新扫描定位 |

## 本地构建

本机有 Windows 自带的 .NET Framework 4.x 即可编译，无需 Visual Studio 或 .NET SDK：

```powershell
.\tools\antigravity-proxy\build.ps1 -Version "1.0.0-dev"
```

构建产物输出至仓库根目录下的 `dist\antigravity-proxy\`（已在 `.gitignore` 中忽略）。

## Scoop Manifest 参考（`esphas/scoop-esphas`）

```json
{
    "version": "1.0.0",
    "description": "Lightweight proxy launcher and shortcut manager for Google Antigravity",
    "homepage": "https://github.com/esphas/kokodayo/tree/main/tools/antigravity-proxy",
    "license": "MIT",
    "url": "https://github.com/esphas/kokodayo/releases/download/antigravity-proxy-v1.0.0/antigravity-proxy-1.0.0.zip",
    "hash": "<sha256-from-checksums.txt>",
    "bin": "antigravity-proxy.ps1",
    "shortcuts": [
        [
            "antigravity-proxy.cmd",
            "Antigravity Proxy Repair",
            "repair --pause"
        ]
    ],
    "persist": "data",
    "pre_install": [
        "if (!(Test-Path \"$persist_dir\\data\\proxy.ini\")) {",
        "    New-Item -ItemType Directory -Path \"$persist_dir\\data\" -Force | Out-Null",
        "    Copy-Item \"$dir\\defaults\\proxy.ini\" \"$persist_dir\\data\\proxy.ini\"",
        "}"
    ],
    "post_install": [
        "& \"$dir\\antigravity-proxy.ps1\" repair --quiet --allow-missing"
    ],
    "pre_uninstall": [
        "if ($cmd -eq 'uninstall') {",
        "    & \"$dir\\antigravity-proxy.ps1\" restore --quiet",
        "}"
    ],
    "notes": [
        "Run 'antigravity-proxy status' to inspect proxy config and shortcuts.",
        "Run 'antigravity-proxy proxy set http://127.0.0.1:7890' or 'antigravity-proxy edit' to change proxy.",
        "After Antigravity updates, run 'antigravity-proxy repair' (or click 'Antigravity Proxy Repair' in Start Menu)."
    ],
    "checkver": {
        "url": "https://github.com/esphas/kokodayo/releases?q=antigravity-proxy-v",
        "regex": "releases/tag/antigravity-proxy-v([\\d.]+)\""
    },
    "autoupdate": {
        "url": "https://github.com/esphas/kokodayo/releases/download/antigravity-proxy-v$version/antigravity-proxy-$version.zip",
        "hash": {
            "url": "$baseurl/checksums.txt"
        }
    }
}
```
