#!/usr/bin/env bash
# 兼容直接使用 `sh ag-update.sh` 运行（Ubuntu 默认 sh 为 dash，自动切到 bash）
if [ -z "${BASH_VERSION:-}" ]; then
    exec bash "$0" "$@"
fi

set -euo pipefail
shopt -s nullglob

# ================= 全局变量区 =================
REAL_SCRIPT="$(readlink -f "$0")"
REPO_DIR="$(dirname "$REAL_SCRIPT")"

OPT_BASE="/opt"
LOCAL_BIN="$HOME/.local/bin"
LOCAL_APPS="$HOME/.local/share/applications"
CMD_NAME="ag-update"
SYMLINK_PATH="$LOCAL_BIN/$CMD_NAME"
# ==============================================

usage() {
    cat <<EOF
用法:
  $CMD_NAME <app|ide> <tar.gz文件路径>   安装或更新 Antigravity
  $CMD_NAME --self-update               从 GitHub 拉取最新脚本
EOF
}

# 1. 自动检测并执行首次自安装
ensure_installed() {
    local need_install=false

    if [[ ! -x "$REAL_SCRIPT" ]]; then
        need_install=true
    elif [[ ! -L "$SYMLINK_PATH" ]] || [[ "$(readlink -f "$SYMLINK_PATH" || true)" != "$REAL_SCRIPT" ]]; then
        need_install=true
    fi

    if [[ "$need_install" == true ]]; then
        echo ">>> 检测到首次运行或脚本路径变更，正在配置环境..."
        chmod +x "$REAL_SCRIPT"
        mkdir -p "$LOCAL_BIN"
        ln -sf "$REAL_SCRIPT" "$SYMLINK_PATH"
        echo ">>> 已完成自安装: $SYMLINK_PATH -> $REAL_SCRIPT"

        local in_path=false
        local path_entry
        local -a path_entries=()
        IFS=':' read -ra path_entries <<< "${PATH:-}"
        for path_entry in "${path_entries[@]}"; do
            if [[ "${path_entry%/}" == "${LOCAL_BIN%/}" ]]; then
                in_path=true
                break
            fi
        done
        if [[ "$in_path" == false ]]; then
            echo ">>> 提示: $LOCAL_BIN 当前不在 PATH 中，请重新打开终端或执行 'source ~/.profile'"
        fi

        if [[ $# -eq 0 ]]; then
            echo ""
            usage
            exit 0
        fi
    fi
}

ensure_installed "$@"

# 2. 无参数时打印帮助
if [[ $# -eq 0 ]]; then
    usage
    exit 1
fi

# 3. 自我更新
if [[ "${1:-}" == "--self-update" ]]; then
    if [[ ! -d "$REPO_DIR/.git" ]]; then
        echo "错误: $REPO_DIR 不是一个有效的 Git 仓库，无法自动更新。"
        exit 1
    fi
    echo ">>> 正在更新脚本仓库: $REPO_DIR"
    git -C "$REPO_DIR" pull --ff-only
    chmod +x "$REAL_SCRIPT"
    echo ">>> 脚本已更新至最新版本！"
    exit 0
fi

# 4. 显式参数校验
TYPE="${1:-}"
TAR_FILE="${2:-}"

if [[ "$TYPE" == "ide" ]]; then
    APP_NAME="Antigravity IDE"
    DIR_NAME="antigravity-ide"
    WM_CLASS="Antigravity IDE"
elif [[ "$TYPE" == "app" ]]; then
    APP_NAME="Antigravity"
    DIR_NAME="antigravity-app"
    WM_CLASS="Antigravity"
else
    echo "错误: 第一个参数必须是 'app' 或 'ide'"
    usage
    exit 1
fi

if [[ -z "$TAR_FILE" || ! -f "$TAR_FILE" ]]; then
    echo "错误: 找不到压缩包文件 '$TAR_FILE'"
    usage
    exit 1
fi

TARGET_DIR="$OPT_BASE/$DIR_NAME"
TMP_DIR="$(mktemp -d "/tmp/${DIR_NAME}.XXXXXX")"
BACKUP_DIR=""
INSTALL_COMMITTED=false

cleanup() {
    local exit_code=$?
    if [[ "$INSTALL_COMMITTED" == false && -n "$BACKUP_DIR" && ( -e "$BACKUP_DIR" || -L "$BACKUP_DIR" ) ]]; then
        echo ">>> 检测到更新未完成，正在回滚旧版本..."
        sudo rm -rf "$TARGET_DIR" || true
        sudo mv "$BACKUP_DIR" "$TARGET_DIR" || true
    fi
    rm -rf "$TMP_DIR"
    exit "$exit_code"
}
trap cleanup EXIT

# 5. 解压到临时目录
echo ">>> 正在解压 $TAR_FILE ..."
tar -xzf "$TAR_FILE" -C "$TMP_DIR"

shopt -s dotglob
TOP_ITEMS=("$TMP_DIR"/*)
shopt -u dotglob
if [[ ${#TOP_ITEMS[@]} -eq 0 ]]; then
    echo "错误: 压缩包内容为空！"
    exit 1
fi

EXTRACT_ROOT="$TMP_DIR"
if [[ ${#TOP_ITEMS[@]} -eq 1 && -d "${TOP_ITEMS[0]}" ]]; then
    EXTRACT_ROOT="${TOP_ITEMS[0]}"
else
    # mktemp -d 默认权限为 0700，无顶层目录时调整为常规目录权限
    chmod 755 "$EXTRACT_ROOT"
fi

# 6. 预检：在替换旧版之前，先在临时目录中确认主程序与图标是否存在
EXEC_REL=""
for candidate in "$DIR_NAME" "antigravity"; do
    if [[ -x "$EXTRACT_ROOT/$candidate" && ! -d "$EXTRACT_ROOT/$candidate" ]]; then
        EXEC_REL="$candidate"
        break
    fi
done

if [[ -z "$EXEC_REL" ]]; then
    echo "错误: 未能在新压缩包中找到主程序（$DIR_NAME 或 antigravity），已中止更新，旧版本未受影响。"
    exit 1
fi

# 大小写不敏感匹配图标，并按文件大小降序优先选择高分辨率图标
ICON_FOUND="$(find "$EXTRACT_ROOT" -maxdepth 4 -type f \( -iname "*antigravity*.png" -o -iname "*antigravity*.svg" -o -iname "code.png" -o -iname "icon.png" \) -printf '%s\t%p\n' 2>/dev/null | sort -t $'\t' -k1,1nr -k2,2 | head -n 1 | cut -f2- || true)"
ICON_REL="${ICON_FOUND#"$EXTRACT_ROOT"/}"

# 7. 预检通过，先备份旧目录再移入新目录（任一步骤失败将由 cleanup 自动回滚）
echo ">>> 预检通过，正在备份旧版本并部署到 $TARGET_DIR ..."
if [[ -e "$TARGET_DIR" || -L "$TARGET_DIR" ]]; then
    candidate_backup="${TARGET_DIR}.bak.$$"
    if [[ -e "$candidate_backup" || -L "$candidate_backup" ]]; then
        sudo rm -rf "$candidate_backup"
    fi
    sudo mv "$TARGET_DIR" "$candidate_backup"
    BACKUP_DIR="$candidate_backup"
fi
sudo mv "$EXTRACT_ROOT" "$TARGET_DIR"

# 8. 修复目录所有者（设为当前用户及主组）与 chrome-sandbox 权限
OWNER_USER="$(id -un)"
OWNER_GROUP="$(id -gn)"
echo ">>> 正在配置目录所有者 ($OWNER_USER:$OWNER_GROUP) 与沙箱权限 ..."
sudo chown -R "$OWNER_USER:$OWNER_GROUP" "$TARGET_DIR"

SANDBOX_BIN="$(find "$TARGET_DIR" -maxdepth 3 -name "chrome-sandbox" -type f | head -n 1 || true)"
if [[ -n "$SANDBOX_BIN" ]]; then
    sudo chown root:root "$SANDBOX_BIN"
    sudo chmod 4755 "$SANDBOX_BIN"
fi

INSTALL_COMMITTED=true
if [[ -n "$BACKUP_DIR" && ( -e "$BACKUP_DIR" || -L "$BACKUP_DIR" ) ]]; then
    sudo rm -rf "$BACKUP_DIR"
fi

# 9. 生成/覆写命令行软链接与桌面启动项
EXEC_BIN="$TARGET_DIR/$EXEC_REL"
ICON_FILE=""
if [[ -n "$ICON_FOUND" ]]; then
    ICON_FILE="$TARGET_DIR/$ICON_REL"
fi

mkdir -p "$LOCAL_BIN" "$LOCAL_APPS"
ln -sf "$EXEC_BIN" "$LOCAL_BIN/$DIR_NAME"

DESKTOP_FILE="$LOCAL_APPS/${DIR_NAME}.desktop"
cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=$APP_NAME
Comment=Google $APP_NAME
Exec=$EXEC_BIN %U
Icon=${ICON_FILE:-utilities-terminal}
Terminal=false
Type=Application
Categories=Development;IDE;
StartupNotify=true
StartupWMClass=$WM_CLASS
EOF

chmod +x "$DESKTOP_FILE"
update-desktop-database "$LOCAL_APPS" 2>/dev/null || true

echo ">>> $APP_NAME 更新完成！"
echo "    程序路径: $EXEC_BIN"
echo "    图标路径: ${ICON_FILE:-未找到（使用默认图标）}"
echo "    终端命令: $DIR_NAME"
