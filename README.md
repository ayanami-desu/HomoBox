# HomoBox

一个为 macOS 26+ 打造的极简原生 Liquid Glass 菜单栏 [mihomo](https://github.com/MetaCubeX/mihomo) 客户端。

## 为什么做这个

mihomo 内核本身就能托管 Web 面板（`external-ui` / [zashboard](https://github.com/Zephyruso/zashboard)），把连接明细、规则命中与完整拓扑都已经做得很好了。可不少客户端还要自己再造一套重型面板，体积和复杂度也跟着上去了——内核：我自己有面板啊？

HomoBox 的想法很简单：**把日常高频操作收进原生液态玻璃菜单栏单页，完整连接与规则分析一键交给内核托管面板。**

- 管理内核进程、配置文件、订阅更新、覆写、TUN 授权、Provider 更新与实时日志等「客户端」职责，由 HomoBox 原生负责
- 菜单栏内以唯一透明液态玻璃单页呈现 4 个高频标签（**概览 / 策略组 / 配置 / 日志**）与二级前进/后退页面，跟随系统浅色与深色模式
- 查看完整连接明细与规则命中，一键打开内核托管的 zashboard 面板即可；另有独立的 `CoreLogView` 日志窗口与 `ProfileManagementView` 配置管理窗口

没有复杂主窗口，没有 Dock 图标，只有一个菜单栏图标。

## 功能

- **原生 Liquid Glass 单页菜单栏**：基于 macOS 26 原生 `.regular` Liquid Glass 与唯一无边框透明 `NSPanel`（`400 × 580pt`），支持单页前进/后退、`Esc` 逐级返回、点击外部收起与 `⌘Q` 退出
- **概览页**：一键切换代理方式（TUN 网卡代理 / 系统代理 / 关闭）与代理模式（规则 / 全局 / 直连），查看主/次出口与延迟色条、实时上下行流量速率与动态曲线、累计流量、运行时长及手动按需出口 IP 检测
- **策略组页**：主策略组全量展开与批量测速、分流策略组双列卡片网格，支持进入二级详情页搜索节点与单节点测速
- **配置页与独立管理窗口**：切换配置、开关订阅自动更新、从剪贴板/本地文件/订阅链接快速导入，支持 Proxy Providers 与 Rule Providers 单条或全量更新；独立配置管理窗口采用 macOS 26 原生 `NavigationSplitView` 边栏与单层内嵌卡编辑器
- **实时日志**：菜单栏内支持基于 WebSocket 的实时彩色分级日志流（`DEBUG / INFO / WARN / ERROR` 过滤、关键字搜索、清除与导出）；独立日志窗口持续 tail `Home/mihomo.log`（每次启动时清空）并支持关键字搜索过滤
- **内置内核**：内置最新 mihomo alpha 内核，可在菜单栏内核管理页检查更新与重启
- **内核托管面板**：一键打开 mihomo 托管的面板，自动带上地址和密钥，默认使用 zashboard（也可通过 `external-ui-url` 更换）
- **配置校验**：导入、编辑、更新配置以及保存配置覆写时，都会先用 `mihomo -t` 完整校验，配置有问题不会被应用；全局覆写保存时只校验 YAML 格式
- **覆写**：分为「配置覆写」（只对单个配置生效）和「全局覆写」（对所有配置生效），按深度合并规则合并
- **网卡代理（TUN）**：只需授权一次；开启时自动补全 fake-ip DNS（配置已显式指定其他 `enhanced-mode` 时除外）
- **按 Wi-Fi 切换**：为每个 Wi-Fi 网络（另有一组设置适用于所有其他网络）分别指定配置文件、TUN 模式和代理模式；定位服务权限（macOS 读取 Wi-Fi 名称所必需）只在该功能开启时请求
- **与面板同步**：在面板中修改模式、切换节点等操作会同步回菜单栏，下次重启内核仍然保留
- **开机自启**

## 系统要求

- macOS 26 或更高版本
- Apple 芯片（M 系列），不支持 Intel

## 安装

1. 在 [Releases](../../releases) 下载最新版本，将 HomoBox 拖入「应用程序」。每个版本只提供一个 DMG：

   | 文件 | 说明 |
   | --- | --- |
   | `HomoBox-x.y.z-arm64.dmg` | 内置 mihomo alpha 内核，适用于 Apple 芯片 |

2. 应用未经公证，首次打开前需要移除隔离属性：

   ```sh
   xattr -cr /Applications/HomoBox.app
   ```

   或者首次打开被拦截后，在「系统设置 → 隐私与安全性」中点击「仍要打开」。

### 内核

DMG 内置的 mihomo alpha 内核在首次启动时会被复制到内核目录，无需其他操作。内核目录中已有 `mihomo` 时不会覆盖，所以之后更新 HomoBox 不会替换你自己的内核；想换成新版附带的内核，删掉内核目录中的 `mihomo` 再重新打开 HomoBox 即可。

想自己选择内核版本时，按以下步骤放入：

1. 从 [mihomo Releases](https://github.com/MetaCubeX/mihomo/releases) 下载 `mihomo-darwin-arm64-*.gz` 并解压
2. 在菜单栏点击顶部内核状态头进入「内核管理」，选择「打开内核目录」，把解压出的可执行文件放进去并**命名为 `mihomo`**
3. 赋予执行权限并移除隔离属性：

   ```sh
   cd ~/Library/Application\ Support/com.ayanami.HomoBox/Core
   chmod +x mihomo
   xattr -d com.apple.quarantine mihomo
   ```

4. 添加配置后就会自动启动，菜单栏头部会显示当前内核版本

以后升级内核只需替换 `mihomo` 文件，然后点击「重启内核」。如果开启了网卡代理，替换后会重新请求一次授权。

## 使用说明

### 配置覆写

覆写内容为 YAML 映射，会按以下顺序合并到配置上：

```
配置文件 → 配置覆写 → 全局覆写 → HomoBox 的设置（模式、TUN、控制接口等）
```

合并规则：

- 映射逐键递归合并，其余值直接替换
- 列表用 `+key` 插入到原列表之前，用 `key+` 追加到原列表之后

例如让自定义规则优先于订阅中的规则：

```yaml
+rules:
  - DOMAIN-SUFFIX,example.com,DIRECT
```

### 网卡代理

创建虚拟网卡需要 root 权限。首次开启时，HomoBox 会弹出系统的管理员授权对话框，把当前内核文件设为 root 所有并加上 setuid 位，之后不再需要授权。替换内核文件后会再次请求授权。

### 文件位置

所有数据都在 `~/Library/Application Support/com.ayanami.HomoBox/` 中：

| 路径 | 说明 |
| --- | --- |
| `Core/mihomo` | 内核可执行文件 |
| `Home/` | 内核工作目录，存放 Geo 数据、规则集、缓存、面板等 |
| `Home/mihomo.log` | 内核日志，每次启动时清空 |
| `Profiles/` | 配置文件，文件名即配置名称 |
| `Overrides/` | 配置覆写 |
| `Override.yaml` | 全局覆写 |

### 安全性

- 控制接口只监听本机回环地址（`127.0.0.1:9097`），密钥在首次启动时随机生成
- 面板路径同样随机生成
- 最终配置通过环境变量（`CLASH_CONFIG_STRING`）交给内核，密钥和节点信息不会出现在进程参数中

## 从源码构建

需要 Xcode 27 或更高版本（macOS 26 SDK，工程格式 `objectVersion 110`，项目使用 Swift 6.2 和 Icon Composer 图标）。

```sh
git clone <仓库地址>
cd HomoBox
open HomoBox.xcodeproj
```

依赖（[Yams](https://github.com/jpsim/Yams)）通过 Swift Package Manager 自动拉取。

### 本地化

界面文本位于字符串目录 `HomoBox/Localizable.xcstrings` 与 `HomoBox/InfoPlist.xcstrings`，键名沿用英语，目前只提供简体中文翻译，应用固定使用简体中文界面。

### 发布

在 Actions 页面手动运行 Release 工作流，填写版本号（如 `1.0.0`，留空只做测试构建）。工作流只允许从 `main` 分支发布：先构建 arm64 DMG（ad-hoc 签名、不公证），成功后自动提交版本号、创建 `v*` tag，并把 `main` 与 tag 推回仓库、创建 Release。

构建时下载最新的 mihomo alpha 内核。中间产物作为 Artifact 保留 1 天，正式 DMG 由 Release 长期保存。

## 致谢

- [mihomo](https://github.com/MetaCubeX/mihomo)
- [zashboard](https://github.com/Zephyruso/zashboard)
- [Yams](https://github.com/jpsim/Yams)
- ClashBar、[clash-verge-rev](https://github.com/clash-verge-rev/clash-verge-rev)：参考了 TUN 授权与 DNS 处理的思路

## 许可证

[GPL-3.0](LICENSE)
