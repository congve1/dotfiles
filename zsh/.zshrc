# ==============================================================================
# 首启环境自检：按发行版家族更新镜像源 + 补装必备二进制（fzf/eza/zoxide/rg/btop/bat
# /fd/git/curl + procs/dust/bottom，Rust/Go 工具链缺失时自动装，cargo/go 走国内镜像）。
# 必须置于 p10k instant prompt 之前——交互输入（sudo 密码）约束。
# 全齐后仅一次 stamp 检查，零输出零开销；手动重跑：clw/env-setup
# ==============================================================================
if [[ -f ${HOME}/.zsh_funcs/env-setup.zsh ]]; then
  source ${HOME}/.zsh_funcs/env-setup.zsh
  clw/env-check-guard
fi

# ==============================================================================
# Powerlevel10k 即时提示符（必须放在文件最顶部，加速终端启动）
# 所有需要交互式输入(密码/y/n确认)的代码务必写在本段上方
# ==============================================================================
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# ==============================================================================
# Zinit 插件管理器（vendor 进配置仓库，零网络依赖）
# 仓库本体不再 clone GitHub：zshrc 改为直接 source ~/.zsh_vendor/zinit/zinit.zsh。
# 更新方式：偶尔手动刷新 dotfiles/zsh/.zsh_vendor/zinit/（zinit 已进入稳定维护期）。
# ==============================================================================
ZINIT_HOME="$HOME/.zsh_vendor/zinit"
if [[ ! -r "$ZINIT_HOME/zinit.zsh" ]]; then
    print -P "%F{160}缺少 $ZINIT_HOME/zinit.zsh —— 请在 dotfiles 目录执行 stow（.zsh_vendor 未链接）%f%b"
fi
source "$ZINIT_HOME/zinit.zsh" 2>/dev/null
autoload -Uz _zinit
(( ${+_comps} )) && _comps[zinit]=_zinit

# zsh-completions 补全集已 vendor 进 ~/.zsh_vendor/zsh-completions（目录形式无法
# 走 snippet），加入 fpath 供下方唯一的 compinit 扫描（须在 compinit 之前）
fpath=("$HOME/.zsh_vendor/zsh-completions" $fpath)

# ==============================================================================
# ZSH 原生基础环境配置
# ==============================================================================
# PATH 是 path 数组的联动变量：加 -U 让两者自动去重，
# 避免重复 source ~/.zshrc 时同一目录被反复追加
typeset -U path PATH
setopt extendedglob nomatch notify
unsetopt beep
# 关闭流控（C-s/C-q 不再冻结终端）。用 zsh 原生选项代替 `stty -ixon`：
# stty 作用于 stdin，非终端场景（管道、部分 IDE/集成终端拉起 zsh）会报
# "Inappropriate ioctl for device"，这条 stderr 会触发 p10k instant prompt
# 的启动警告；zsh 选项在无终端时静默跳过。
setopt no_flow_control

# ==============================================================================
# 片段与插件：全部走 jsDelivr CDN（运营级，国内直连稳定，不再依赖 GitHub）
# snippet 由 zinit 缓存到本地；zinit update 时重新从 jsDelivr 拉取。
# ==============================================================================
# OMZ 公共库（去掉 completion.zsh —— compinit 统一由下方 zsh-syntax-highlighting 入口执行）
zinit lucid for \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/lib/key-bindings.zsh
# 注意：不要加载 theme-and-appearance.zsh —— 它会在延迟加载时把 ls 别名改回
# `ls --color=tty`（覆盖下面的 eza）；其 prompt_subst 由 p10k 设置，
# LS_COLORS 已由本文件下方的 dircolors 块生成。
zinit wait lucid for \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/lib/git.zsh \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/lib/clipboard.zsh \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/lib/correction.zsh \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/plugins/git/git.plugin.zsh \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/plugins/git-extras/git-extras.plugin.zsh

# history 库会 setopt share_history（跨会话共享历史），与本文件显式配置的
# INC_APPEND_HISTORY 语义冲突；加载后立即关掉，保留 omz_history 命令
zinit wait lucid atload'unsetopt share_history' for \
    https://cdn.jsdelivr.net/gh/ohmyzsh/ohmyzsh@master/lib/history.zsh

# zsh-syntax-highlighting（唯一 compinit 入口；轻量版，WSL 下每键开销小）
# 需要整个目录（highlighters/ 子目录），snippet 单文件拉不动 → vendor 本地加载
zinit wait"0" lucid pick"zsh-syntax-highlighting.zsh" for \
    atinit"ZINIT[COMPINIT_OPTS]=-C; zicompinit; zicdreplay" \
    $HOME/.zsh_vendor/zsh-syntax-highlighting

# zsh-autosuggestions 幽灵提示已停用（用 fzf Ctrl+R 搜历史替代）。
# 想恢复时取消下面三行注释即可（atload 必须紧贴插件上一行）：
# zinit wait"0" lucid for \
#     atload"bindkey '^J' autosuggest-accept" \
#     https://cdn.jsdelivr.net/gh/zsh-users/zsh-autosuggestions@master/zsh-autosuggestions.zsh
# 只想调淡灰字而不关插件的话，改用：
# ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=244'

# forgit git交互式工具 + 自动配对
zinit wait"1" lucid for \
    atinit"forgit_ignore='fgi'" \
    https://cdn.jsdelivr.net/gh/wfxr/forgit@master/forgit.plugin.zsh \
    https://cdn.jsdelivr.net/gh/hlissner/zsh-autopair@master/autopair.zsh

# ==============================================================================
# fzf：pacman 安装（extra 仓库，清华镜像），不再走 zinit gh-r 下载二进制
# ==============================================================================
zinit ice lucid wait"1" as"completion"
zinit snippet https://cdn.jsdelivr.net/gh/junegunn/fzf@master/shell/completion.zsh

zinit ice lucid wait"1"
zinit snippet https://cdn.jsdelivr.net/gh/junegunn/fzf@master/shell/key-bindings.zsh

# fzf-tab 放在 compinit 之后（wait"2"）；需要 lib/ 子目录 → vendor 本地加载
zinit ice lucid wait"2" pick"fzf-tab.plugin.zsh"
zinit light $HOME/.zsh_vendor/fzf-tab

# fzf 全局外观：高度/反序/边框
export FZF_DEFAULT_OPTS='--height=40% --layout=reverse --border'
# ctrl+t 搜文件，右侧用 eza 预览（没装 fd 时自动兜底用 find）
export FZF_CTRL_T_COMMAND='fd --type f --hidden --exclude .git 2>/dev/null || find . -type f -not -path "*/.git/*"'
export FZF_CTRL_T_OPTS="--preview 'bat --style=plain --color=always {} 2>/dev/null || eza -1 --color=always {} 2>/dev/null || cat {}'"
# alt+c 搜目录并 cd
export FZF_ALT_C_OPTS="--preview 'eza -1 --color=always {}/'"

# fzf-tab 配置
# disable sort when completing `git checkout`
zstyle ':completion:*:git-checkout:*' sort false
# set descriptions format to enable group support
zstyle ':completion:*:descriptions' format '[%d]'
# 补全列表配色依赖 LS_COLORS。干净环境下（直接登录 zsh，未继承父 shell 的
# LS_COLORS）变量为空，zstyle 会注册成空值导致列表无色；用 dircolors 按默认
# 数据库生成一份（已有时不覆盖；系统无 dircolors 时跳过）。
if [[ -z $LS_COLORS ]] && (( $+commands[dircolors] )); then
  eval "$(dircolors -b)"
fi
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
# force zsh not to show completion menu, which allows fzf-tab to capture the unambiguous prefix
zstyle ':completion:*' menu no
# 大小写智能匹配：输小写能匹配大写文件名
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
# 补全结果分组显示（文件/目录/命令分开）
zstyle ':completion:*' group-name ''
# preview directory's content with eza when completing cd
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always $realpath'
# custom fzf flags
# NOTE: fzf-tab does not follow FZF_DEFAULT_OPTS by default
zstyle ':fzf-tab:*' fzf-flags --color=fg:1,fg+:2 --bind=tab:accept
# To make fzf-tab follow FZF_DEFAULT_OPTS.
# NOTE: This may lead to unexpected behavior since some flags break this plugin. See Aloxaf/fzf-tab#455.
zstyle ':fzf-tab:*' use-fzf-default-opts yes
# switch group using `<` and `>`
zstyle ':fzf-tab:*' switch-group '<' '>'

# ==============================================================================
# eza：pacman 安装（extra 仓库，清华镜像），不再走 zinit gh-r 下载二进制
# ==============================================================================
# eza 未装好时保留系统 ls，避免 alias 指向不存在的命令
if command -v eza >/dev/null 2>&1; then
  alias ls='eza'
  alias ll='eza -l --git'
  alias lt='eza -T'
fi
alias win_ssh='/mnt/c/Windows/System32/OpenSSH/ssh.exe'
alias win_scp='/mnt/c/Windows/System32/OpenSSH/scp.exe'

# ==============================================================================
# 现代工具交互式替换（由 env-setup 补装；alias 只影响交互，脚本不受影响）
# 注意：find 不替换为 fd（语义不同）；grep 不替换为 rg（脚本兼容），均独立使用
# ==============================================================================
# bat：cat → bat（Ubuntu/Debian 里二进制叫 batcat；--paging=never 避免管道分页）
local _bat_bin
if (( $+commands[bat] )); then
  _bat_bin="bat"
elif (( $+commands[batcat] )); then
  _bat_bin="batcat"
fi
[[ -n $_bat_bin ]] && alias cat="$_bat_bin --paging=never"
(( $+commands[btop] ))  && alias top='btop'
(( $+commands[procs] )) && alias ps='procs'
(( $+commands[dust] ))  && alias du='dust'
unset _bat_bin

# ==============================================================================
# zoxide：pacman 安装（extra 仓库），加载后立刻 init（自带 z 跳转 / zi 交互式跳转）
# ==============================================================================
if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh)"
fi

# alacritty 补全
zinit ice lucid wait"1" as"completion"
zinit snippet https://cdn.jsdelivr.net/gh/alacritty/alacritty@master/extra/completions/_alacritty

# 可能是最好的主题提示，在zsh下有极高的性能
# romkatv 官方维护 Gitee 镜像；from ice 的值会直接作为 clone 主机名拼接
zinit ice depth=1 from="gitee.com"
zinit light romkatv/powerlevel10k

# ==============================================================================
# 历史记录（HISTFILE 必须显式设置，否则 zsh 不保存历史）
# ==============================================================================
HISTFILE="$HOME/.zsh_history"
HISTSIZE=1000000
SAVEHIST=500000
setopt INC_APPEND_HISTORY
setopt HIST_IGNORE_DUPS
setopt EXTENDED_HISTORY
setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS      # 去掉多余空格再入库，历史更干净
setopt HIST_VERIFY             # 按 !!/!$ 展开后先显示再执行，防手滑
setopt HIST_FIND_NO_DUPS       # ctrl+r 搜索时跳过重复项

export EDITOR="emacs -Q -nw -l ${HOME}/.emacs.d/init-mini.el"
export COLORTERM=truecolor
# 用函数而非别名：别名在定义时就会展开 $EDITOR，之后改 EDITOR 不会跟随
emacs-cli() { ${=EDITOR} "$@"; }

# 加载p10k自定义配置
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# ==============================================================================
# 系统PATH与第三方工具初始化
# ==============================================================================

export PATH="$HOME/.local/bin:$PATH"
[[ -d "$HOME/.bun/bin" ]] && export PATH="$HOME/.bun/bin:$PATH"
[[ -d "$HOME/.cargo/bin" ]] && export PATH="$HOME/.cargo/bin:$PATH"
# 判断 go 是否存在，并把 GOBIN 幂等地加进 PATH（go env 结果缓存，避免每次启动拉起 Go 工具链）
if command -v go >/dev/null 2>&1; then
  gobin_cache="$HOME/.cache/go-bin-path"
  if [[ ! -f $gobin_cache ]]; then
    mkdir -p "$HOME/.cache"
    { gobin="$(go env GOBIN)"
      [ -n "$gobin" ] || gobin="$(go env GOPATH | cut -d: -f1)/bin"
      print -r -- "$gobin"; } > "$gobin_cache"
  fi
  gobin="$(<$gobin_cache)"
  case ":$PATH:" in
    *":$gobin:"*) ;;                    # 已在 PATH 中，什么都不做
    *) export PATH="$gobin:$PATH" ;;    # 加入 PATH（放前面优先）
  esac
  unset gobin gobin_cache
fi

# usm（usmsso）：目录存在才加进 PATH，且避免重复追加；放 PATH 末尾防遮蔽系统命令
usm_bin="$HOME/.ssh/usm"
if [[ -d $usm_bin ]]; then
  case ":$PATH:" in
    *":$usm_bin:"*) ;;                 # 已存在，跳过
    *) export PATH="$PATH:$usm_bin" ;; # 追加到末尾
  esac
fi
unset usm_bin

# ==============================================================================
# 常用别名与函数
# ==============================================================================
# 目录快捷跳转补位（zoxide 已提供 z / zi）
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
# 建目录并进入
mkcd() { mkdir -p "$1" && cd "$1"; }
# 上一条命令忘加 sudo 时补执行
redo-sudo() { eval "sudo $(fc -ln -1)"; }

# 带颜色的 less / man
export LESS='--use-color -R'
export LESSHISTFILE=-               # 不留 less 查看历史
export MANPAGER="less --use-color -R"

# 系统/端口速查
alias df='df -h'
alias ports='ss -tulnp'
# 本地快速起一个文件服务器
alias serve='python3 -m http.server 8000'

# ---------- WSL 专属（自动检测，Windows/真机里不生效） ----------
# 用 zsh 内建读文件匹配，避免每次启动 fork 一个 grep
if [[ -r /proc/version && $(</proc/version) == *[Mm]icrosoft* ]]; then
    alias expl='/mnt/c/Windows/explorer.exe .'
    alias clip='/mnt/c/Windows/System32/clip.exe'
    alias open='/mnt/c/Windows/explorer.exe'
fi

# ==============================================================================
# 外部函数库
# ==============================================================================
[[ -f ${HOME}/.zsh_funcs/compile_emacs.zsh ]] && source ${HOME}/.zsh_funcs/compile_emacs.zsh
[[ -f ${HOME}/.zsh_funcs/p.zsh ]] && source ${HOME}/.zsh_funcs/p.zsh

export NVM_DIR="$HOME/.nvm"
# node 二进制下载走 npmmirror（国内运营级镜像），nvm 装/切版本不再依赖 nodejs.org
export NVM_NODEJS_ORG_MIRROR="https://npmmirror.com/mirrors/node"
# 懒加载 nvm：首次调用 nvm/node/npm/npx 时才真正 source nvm.sh（省 300~800ms 启动）
_lazy_nvm() {
  local cmd=$1
  shift
  unfunction _lazy_nvm nvm node npm npx
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
  "$cmd" "$@"    # nvm 为 nvm.sh 定义的函数，node/npm/npx 为 PATH 中二进制
}
nvm()  { _lazy_nvm nvm "$@"; }
node() { _lazy_nvm node "$@"; }
npm()  { _lazy_nvm npm "$@"; }
npx()  { _lazy_nvm npx "$@"; }
