# ==============================================================================
# env-setup：首启环境自检（按发行版家族更新镜像源 + 补装必备二进制）
# 设计要点：
#   - 仅首次（stamp 缺失且发现缺件）触发交互安装，用户手动输 sudo 密码
#   - 交互提示必须发生在 p10k instant prompt 之前（.zshrc 顶部调用本文件）
#   - 非 TTY（IDE 集成终端/脚本）只打印 notice，绝不阻塞
#   - 镜像源只认运营级：TUNA / USTC / Aliyun / SJTU；备份后再改系统文件
# 手动重跑：clw/env-setup（无视 stamp）
# ==============================================================================

typeset -g CLW_ENV_STAMP="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-env-setup.done"

# 必备清单（缺失即装）
typeset -ga CLW_ENV_REQUIRED=(fzf eza zoxide fd git curl rg btop bat)
# Rust 增强件：Arch 走 pacman 一并装；Debian/Ubuntu 仓库没有 → cargo best-effort
typeset -ga CLW_ENV_RUST_EXTRA=(procs dust bottom)
# cargo 兜底安装的 crate 名（与二进制名一致；zoxide 仅 Debian 仓库没有，统一由检测决定）

#--- 内部：缺失检测 ---------------------------------------------------------
# 返回缺失的二进制名列表（用 $reply 传递）
clw/env-missing() {
  emulate -LR zsh
  local -a miss
  local bin
  for bin in $CLW_ENV_REQUIRED; do
    (( $+commands[$bin] )) || miss+=($bin)
  done
  reply=($miss)
}

#--- 内部：家族判定 ----------------------------------------------------------
# reply=(family) family ∈ arch debian other
clw/env-family() {
  emulate -LR zsh
  if (( $+commands[pacman] )); then
    reply=(arch)
  elif (( $+commands[apt-get] )); then
    reply=(debian)
  else
    reply=(other)
  fi
}

#--- 内部：cargo 镜像配置（用户级，幂等） -------------------------------------
clw/env-cargo-mirror() {
  emulate -LR zsh
  (( $+commands[cargo] )) || return 0
  local cfg="${CARGO_HOME:-$HOME/.cargo}/config.toml"
  mkdir -p "${cfg:h}"
  if [[ -f $cfg ]] && grep -q "rsproxy" "$cfg" 2>/dev/null; then
    return 0
  fi
  cat > "$cfg" <<'EOF'
# 国内镜像（字节 rsproxy，运营级）：crates.io 全部走 rsproxy-sparse
[source.crates-io]
replace-with = 'rsproxy-sparse'
[source.rsproxy-sparse]
registry = "sparse+https://rsproxy.cn/index/"
[registries.rsproxy]
index = "sparse+https://rsproxy.cn/crates.io-index"
[net]
git-fetch-with-cli = true
EOF
  print -P "%F{33}[env]%f cargo 镜像已写入 $cfg (rsproxy.cn)"
}

#--- 内部：Go 镜像配置（用户级，幂等） ---------------------------------------
clw/env-go-mirror() {
  emulate -LR zsh
  (( $+commands[go] )) || return 0
  local cur="$(go env GOPROXY 2>/dev/null)"
  if [[ $cur == *goproxy.cn* ]]; then
    return 0
  fi
  go env -w GOPROXY="https://goproxy.cn,direct" && \
    print -P "%F{33}[env]%f GOPROXY 已设置 (goproxy.cn)"
}

#--- 内部：用户级收尾（无 sudo） ---------------------------------------------
clw/env-post-install() {
  emulate -LR zsh
  clw/env-cargo-mirror
  clw/env-go-mirror
  # Debian/Ubuntu：cargo 兜底安装仓库没有的 Rust 工具
  if (( $+commands[apt-get] )) && (( $+commands[cargo] )); then
    local crate
    for crate in $CLW_ENV_RUST_EXTRA; do
      (( $+commands[$crate] )) && continue
      print -P "%F{33}[env]%f cargo 安装 $crate（源码编译，需几分钟）..."
      if ! cargo install --locked "$crate"; then
        print -P "%F{160}[env]%f $crate 安装失败（rustc 版本可能过旧，可改用 rustup + rsproxy）"
      fi
    done
  fi
  # Debian/Ubuntu：fd-find 的二进制叫 fdfind，软链成 fd（无 sudo）
  if (( $+commands[apt-get] )) && ! (( $+commands[fd] )) && (( $+commands[fdfind] )); then
    mkdir -p "$HOME/.local/bin" && ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
    print -P "%F{33}[env]%f fdfind → ~/.local/bin/fd 软链完成"
  fi
}

#--- 内部：Arch 分支 ----------------------------------------------------------
clw/env-setup-arch() {
  emulate -LR zsh
  local -a miss=("$@")
  print -P "%F{33}[env]%f Arch 系：通过 pacman 安装缺失包 %F{220}${(j: :)miss}%f"
  # 二进制名 → 包名映射（rg 的 pacman 包是 ripgrep，其余同名）
  local -A pkgmap=(rg ripgrep)
  local -a pkgs
  local bin
  for bin in $miss; do
    pkgs+=(${pkgmap[$bin]:-$bin})
  done
  local mirror_cmd=""
  if ! grep -qE "tuna|ustc|aliyun|sjtu" /etc/pacman.d/mirrorlist 2>/dev/null; then
    mirror_cmd="cp /etc/pacman.d/mirrorlist /etc/pacman.d/mirrorlist.bak && sed -i '1i Server = https://mirrors.tuna.tsinghua.edu.cn/archlinux/\$repo/os/\$arch' /etc/pacman.d/mirrorlist && "
    print -P "%F{33}[env]%f mirrorlist 未配置国内源，将前插 TUNA"
  fi
  # rust/go 工具链缺失时一并装（pacman 仓库自带）；Rust 增强件（procs/dust/bottom）
  # Arch 仓库全有，跟随 --needed 一并装上（Debian/Ubuntu 无包走 cargo 兜底）
  (( $+commands[cargo] )) || pkgs+=(rust)
  (( $+commands[go] ))    || pkgs+=(go)
  local extra
  for extra in $CLW_ENV_RUST_EXTRA; do
    (( $+commands[$extra] )) || pkgs+=($extra)
  done
  # 必须用 -Syu（完整升级与新包同一事务）：-Sy + 只装新包会造成部分升级，
  # 仓库里新 openssl 等库与已装系统包 ABI 不一致时 pacman 会拒绝事务
  # （报 "installing openssl breaks dependency libcrypto.so=3-64"）
  sudo sh -c "${mirror_cmd}pacman -Syu --needed ${(j: :)pkgs}"
}

#--- 内部：Debian/Ubuntu 分支 -------------------------------------------------
clw/env-setup-debian() {
  emulate -LR zsh
  local -a miss=("$@")
  print -P "%F{33}[env]%f Debian/Ubuntu 系：apt 安装缺失包 %F{220}${(j: :)miss}%f"
  # 二进制名 → 包名映射（fd→fd-find、rg→ripgrep；Ubuntu/Debian 无 eza 单独 cargo 处理）
  local -A pkgmap=(fzf fzf eza "" zoxide zoxide fd fd-find git git curl curl rg ripgrep btop btop bat bat)
  local -a pkgs
  local bin
  for bin in $miss; do
    [[ -n ${pkgmap[$bin]} ]] && pkgs+=(${pkgmap[$bin]})
  done
  local mirror_cmd=""
  if [[ -f /etc/apt/sources.list.d/ubuntu.sources ]]; then
    if ! grep -qE "tuna|ustc|aliyun|sjtu" /etc/apt/sources.list.d/ubuntu.sources 2>/dev/null; then
      mirror_cmd="cp /etc/apt/sources.list.d/ubuntu.sources /etc/apt/sources.list.d/ubuntu.sources.bak && sed -i 's|http://archive.ubuntu.com|https://mirrors.tuna.tsinghua.edu.cn|g; s|http://security.ubuntu.com|https://mirrors.tuna.tsinghua.edu.cn|g' /etc/apt/sources.list.d/ubuntu.sources && "
      print -P "%F{33}[env]%f ubuntu.sources 未配置国内源，将替换为 TUNA"
    fi
  elif ! grep -qE "tuna|ustc|aliyun|sjtu" /etc/apt/sources.list 2>/dev/null; then
    mirror_cmd="cp /etc/apt/sources.list /etc/apt/sources.list.bak && sed -i 's|http://deb.debian.org|https://mirrors.tuna.tsinghua.edu.cn|g; s|http://archive.ubuntu.com|https://mirrors.tuna.tsinghua.edu.cn|g; s|http://security.ubuntu.com|https://mirrors.tuna.tsinghua.edu.cn|g' /etc/apt/sources.list && "
    print -P "%F{33}[env]%f sources.list 未配置国内源，将替换为 TUNA"
  fi
  # rust/go 工具链缺失时一并装
  (( $+commands[cargo] )) || pkgs+=(cargo rustc)
  (( $+commands[go] ))    || pkgs+=(golang-go)
  # 逐包容错：某个包不在当前发行版仓库（如 Debian 无 zoxide）不应阻断其余安装
  sudo sh -c "${mirror_cmd}apt update; for p in ${(j: :)pkgs}; do apt install -y \$p || echo \"[env] 跳过不可用包: \$p\"; done"
  # eza：Ubuntu/Debian 仓库没有，cargo 兜底（进入用户级阶段处理）
  if [[ -n ${miss[(r)eza]} ]] && (( $+commands[cargo] )); then
    print -P "%F{33}[env]%f eza 不在 apt 仓库，改用 cargo 安装（rsproxy 镜像）..."
    cargo install --locked eza
  fi
}

#--- 内部：其他家族 -----------------------------------------------------------
clw/env-setup-other() {
  emulate -LR zsh
  print -P "%F{160}[env]%f 未识别的包管理器，请手动安装以下程序："
  print -P "  %F{220}${(j: :)@}%f"
  print -P "%F{33}[env]%f Rust 工具链: https://rsproxy.cn（export RUSTUP_DIST_SERVER=https://rsproxy.cn RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup 后执行 rustup 安装脚本）"
  print -P "%F{33}[env]%f Go 工具链: https://mirrors.tuna.tsinghua.edu.cn/golang/ 下载 tarball"
}

#--- 主流程：检测 + 交互安装 --------------------------------------------------
clw/env-setup() {
  emulate -LR zsh
  clw/env-family
  local family=$reply[1]
  clw/env-missing
  local -a miss=($reply)
  if (( ${#miss} == 0 )); then
    print -P "%F{34}[env]%f 必备程序齐全"
    [[ -f $CLW_ENV_STAMP ]] || touch "$CLW_ENV_STAMP"
    return 0
  fi
  print -P "%F{220}[env]%f 检测到缺失程序：%F{160}${(j: :)miss}%f"
  if [[ $family == other ]]; then
    clw/env-setup-other $miss
    touch "$CLW_ENV_STAMP"   # 只提示一次，不再反复 nag
    return 1
  fi
  [[ -t 0 ]] || { print -P "%F{160}[env]%f 非 TTY 环境，跳过交互安装（请打开终端执行 clw/env-setup）"; return 1 }
  if ! read -q "?[env] 现在安装吗？[y/N] "; then
    print "" ; print -P "%F{33}[env]%f 已跳过，下次启动会再次询问（或手动 M-运行 clw/env-setup）"
    return 1
  fi
  print ""
  if [[ $family == arch ]]; then
    clw/env-setup-arch $miss
  else
    clw/env-setup-debian $miss
  fi
  local rc=$?
  clw/env-post-install
  clw/env-missing
  if (( ${#reply} == 0 )); then
    touch "$CLW_ENV_STAMP"
    print -P "%F{34}[env]%f 环境就绪"
  else
    print -P "%F{160}[env]%f 仍有缺失：${(j: :)reply}（下次启动重试，或 clw/env-setup 手动补装）"
  fi
  return $rc
}

#--- guard：每次启动的零开销入口 ----------------------------------------------
clw/env-check-guard() {
  emulate -LR zsh
  [[ -f $CLW_ENV_STAMP ]] && return 0
  clw/env-family
  if [[ $reply[1] == other ]]; then
    return 0    # 其他家族不 nag，由 stamp 策略处理
  fi
  clw/env-missing
  if (( ${#reply} == 0 )); then
    touch "$CLW_ENV_STAMP"
    return 0
  fi
  clw/env-setup
}
