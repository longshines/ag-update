# Antigravity Linux 一键更新工具 (`ag-update`)

专为 Linux（Ubuntu 24.04）设计的轻量级本地管理脚本，用于解决 Google Antigravity App 与 Antigravity IDE 官方仅提供 `tar.gz` 压缩包带来的手动覆盖繁琐、缺少启动台图标、沙箱权限报错等问题。

## 核心特性

* **零残留安全替换**：先在临时目录解压并预检主程序；替换时先将旧版本备份至同级临时目录，待新版本移入且权限配置完成后再删除备份，任何步骤失败都会自动回滚旧版本，不遗留历史垃圾文件。
* **完整保留软链接**：全程使用 `tar` 解压与 `mv` 移动，不破坏压缩包内部的软链接结构。
* **Ubuntu 24.04 沙箱适配**：自动将 `/opt` 下的应用目录所有者设为当前用户及其主组，并单独为 `chrome-sandbox` 配置 `root:root` 与 `4755` 权限。
* **桌面与终端无缝集成**：自动在 `~/.local/bin/` 创建命令行启动软链接，并在 `~/.local/share/applications/` 生成/覆写 `.desktop` 启动项与图标配置（优先选取高分辨率图标）。
* **开箱即用与自我更新**：首次运行或脚本路径变更时自动完成赋权与软链接修复，支持通过 Git 一键拉取最新脚本。

---

## 快速开始

### 1. 首次安装

将仓库克隆到本地任意目录（例如 `~/workspace/`），然后使用 `sh` 运行一次脚本即可完成自安装（自动赋予可执行权限并在 `~/.local/bin/` 下创建 `ag-update` 软链接）：

```bash
git clone https://github.com/longshines/ag-update.git ~/workspace/ag-update
cd ~/workspace/ag-update
sh ag-update.sh
```

> **提示**：如果系统提示 `~/.local/bin` 不在 `$PATH` 中，重新打开一个终端或执行 `source ~/.profile` 即可生效。

---

### 2. 安装或更新软件

从[官网](https://antigravity.google/download)下载最新的 `.tar.gz` 压缩包后，在任意目录下执行：

```bash
# 更新 Antigravity App
ag-update app ~/Downloads/antigravity-app-xxx.tar.gz

# 更新 Antigravity IDE
ag-update ide ~/Downloads/antigravity-ide-xxx.tar.gz
```

* 更新过程中涉及 `/opt` 目录操作，会提示输入一次 `sudo` 密码。
* 更新完成后，可以直接在系统启动台（应用菜单）中搜索打开，或在终端直接输入 `antigravity-app` / `antigravity-ide` 启动。

---

### 3. 更新脚本自身

当本仓库有新提交时，在任意终端执行以下命令即可自动同步：

```bash
ag-update --self-update
```

---

## 部署路径与数据安全说明

本脚本仅管理程序本体与启动项，**绝对不会触碰你的任何个人配置与项目数据**：

| 类别 | 路径 | 说明 |
| :--- | :--- | :--- |
| **程序本体** | `/opt/antigravity-app`<br>`/opt/antigravity-ide` | 每次更新先备份旧版再替换（失败自动回滚，成功后清理备份），所有者为当前用户及其主组 |
| **命令行快捷方式** | `~/.local/bin/antigravity-app`<br>`~/.local/bin/antigravity-ide` | 指向 `/opt` 下的主程序 |
| **启动台配置** | `~/.local/share/applications/antigravity-*.desktop` | 每次更新自动覆写，包含图标与窗口匹配 |
| **个人数据（不受影响）** | `~/.config/Antigravity/`<br>`~/.config/Antigravity IDE/`<br>`~/.gemini/` | 对话历史、编辑器设置、MCP 与 Hooks 配置 |
