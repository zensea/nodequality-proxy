#!/bin/bash
# NodeQuality-proxy.sh
# NodeQuality 下载加速与 BenchOs 环境配置
#   1. 默认使用 ghproxy 镜像加速，支持自动探测与自定义前缀
#   2. HTTP / HTTPS / SOCKS4 / SOCKS5 代理（与 ghproxy 二选一，仅作用于下载/控制域名）
#   3. BenchOs 沙箱内 Debian / Ubuntu APT 国内源替换
#   4. 校验固定版本的入口、BenchOs 和初始测试程序

set -uo pipefail

NQP_REV=50c219cfdae5cd757555ddc4b4bc115cbed18534
NQP_RAW="https://raw.githubusercontent.com/LloydAsp/NodeQuality/$NQP_REV"
NQP_ENTRY_SHA=a339a6cf3c927a55b7248a82b2eeb32832ea3597470646b990471bbd2e9ba20d

# 内置公开 ghproxy 预设（编号顺序）
GHPROXY_PRESETS=(ghproxy.net gh-proxy.com)

# 内置 APT 国内源预设
APT_MIRROR_TUNA="mirrors.tuna.tsinghua.edu.cn"
APT_MIRROR_ALIYUN="mirrors.aliyun.com"
APT_MIRROR_USTC="mirrors.ustc.edu.cn"
APT_MIRROR_TENCENT="mirrors.cloud.tencent.com"

# 运行状态变量
NQP_GHPROXY=auto          # auto、选定的镜像前缀，或使用 -x 时为空
NQP_PROXY=""
export -n NQP_PROXY
NQP_APT_MIRROR=""
NQP_DRY_RUN=0
NQP_KEEP_TMP=0
NQP_TMP_DIR=""
NQ_ARGS=()

_nqp_info() {
    printf '\033[0;36m[NodeQuality-proxy]\033[0m %s\n' "$*"
}

_nqp_warn() {
    printf '\033[0;33m[NodeQuality-proxy][警告]\033[0m %s\n' "$*" >&2
}

_nqp_err() {
    printf '\033[0;31m[NodeQuality-proxy][错误]\033[0m %s\n' "$*" >&2
}

_nqp_cleanup() {
    if [[ "$NQP_TMP_DIR" == /tmp/nq-proxy.?????? && -d "$NQP_TMP_DIR" ]]; then
        rm -rf -- "$NQP_TMP_DIR"
    fi
}

_nqp_ensure_tmpdir() {
    NQP_TMP_DIR="$(mktemp -d /tmp/nq-proxy.XXXXXX)" || {
        _nqp_err "无法创建临时目录"
        return 1
    }
    chmod 700 "$NQP_TMP_DIR"
}

_nqp_clear_proxy_env() {
    unset http_proxy https_proxy all_proxy no_proxy ftp_proxy \
          HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY FTP_PROXY
}

_nqp_proxy_label() {
    local authority="${1#*://}"
    if [[ "$authority" == *@* ]]; then
        authority="***@${authority##*@}"
    fi
    printf '%s://%s' "${1%%:*}" "$authority"
}

_nqp_list_presets() {
    local i host
    echo "内置 ghproxy 加速节点（编号 / 名称 / 前缀）："
    for i in "${!GHPROXY_PRESETS[@]}"; do
        host="${GHPROXY_PRESETS[i]}"
        printf '  %d  %-16s -> https://%s/\n' "$((i+1))" "$host" "$host"
    done
    cat <<EOF

内置 APT 国内镜像源（名称 / 主机）：
  tuna    （默认） -> ${APT_MIRROR_TUNA}
  aliyun           -> ${APT_MIRROR_ALIYUN}
  ustc             -> ${APT_MIRROR_USTC}
  tencent          -> ${APT_MIRROR_TENCENT}
EOF
}

_nqp_usage() {
    cat <<EOF
用法: bash NodeQuality-proxy.sh [本脚本选项] [-- <NodeQuality 原生参数>]

说明:
  默认自动选择 ghproxy 镜像，下载失败时不回退直连。
  代理仅用于指定的资源下载和报告上传。
  IP 查询、流媒体解锁及网络测速沿用原有连接方式。

选项:
  -g, --ghproxy [节点|URL]     启用 GitHub 代理加速（与 -x/--proxy 二选一）
                               不带值或设为 auto 时自动探测内置节点；
                               支持编号、名称或自定义 http(s):// 前缀，详见 -l
  -x, --proxy <PROXY_URL>      启用 HTTP/HTTPS/SOCKS4/SOCKS5 代理（与 -g 二选一）
                               代理初始下载、xykt 资源、Geekbench 安装包及报告上传。
                               建议使用 socks5h:// 由代理解析域名
      --proxy-file <文件>      从私有文件读取一行代理 URL，避免凭据出现在启动命令中
  -m, --apt-mirror [源|域名]   替换 BenchOs 沙箱内的 Debian/Ubuntu APT 源
                               默认 tuna；支持 tuna/aliyun/ustc/tencent、带点的域名或 localhost
  -l, --list                   列出内置 ghproxy 节点与 APT 镜像源
      --dry-run                仅下载/补丁并打印配置摘要，不实际执行 NodeQuality.sh
      --keep-temp              仅配合 --dry-run 保留私有临时目录，可能含代理凭据
  -h, --help                   显示此帮助信息
  --                           其后所有参数原样透传给 NodeQuality.sh

示例:
  # 无参数：自动选择 ghproxy 并核验固定版本
  bash NodeQuality-proxy.sh

  # 自动探测 ghproxy 节点并替换为清华 APT 源
  bash NodeQuality-proxy.sh -m

  # 指定内置节点 + 阿里云 APT 源，并透传 -E 英文参数
  bash NodeQuality-proxy.sh -g 1 -m aliyun -- -E

  # 使用自定义 ghproxy 前缀
  bash NodeQuality-proxy.sh -g https://your-ghproxy.example.com/

  # 使用本地 SOCKS5H 代理
  bash NodeQuality-proxy.sh -x socks5h://127.0.0.1:1080 -m tuna

安全提示:
  实际测试需要 root 权限，执行第三方代码并上传结果。后续动态下载未全部固定，
  请使用可信代理。NQP_LOCAL_SCRIPT 可指定自己信任的本地入口，跳过远程入口校验。
EOF
}

_nqp_normalize_ghproxy() {
    local input="$1" i
    for i in "${!GHPROXY_PRESETS[@]}"; do
        if [[ "$input" == "$((i+1))" || "${input,,}" == "${GHPROXY_PRESETS[i]}" ]]; then
            printf 'https://%s/\n' "${GHPROXY_PRESETS[i]}"
            return 0
        fi
    done
    case "${input,,}" in
        ""|auto) echo auto ;;
        http://*|https://*)
            local scheme="${input%%:*}"
            local url="${scheme,,}:${input#*:}"
            while [[ "$url" == */ ]]; do
                url="${url%/}"
            done
            if [[ ! "$url" =~ ^https?://[a-zA-Z0-9.:-]+(/[a-zA-Z0-9._~/-]*)?$ ]]; then
                _nqp_err "无效的 ghproxy URL，请使用不含凭据及查询参数的 http(s) 前缀"
                return 1
            fi
            if [[ "${url,,}" =~ ^https?://([a-z0-9-]+\.)*wget\.la\.?(:|/|$) ]]; then
                _nqp_err "不支持该 ghproxy 节点，请使用 -l 查看内置节点"
                return 1
            fi
            echo "${url}/"
            ;;
        *)
            _nqp_err "未知的 ghproxy 预设或无效 URL（使用 -l 查看内置选项）"
            return 1
            ;;
    esac
}

_nqp_normalize_apt_mirror() {
    local input="$1"
    case "${input,,}" in
        ""|tuna|tsinghua) echo "$APT_MIRROR_TUNA" ;;
        aliyun|ali)       echo "$APT_MIRROR_ALIYUN" ;;
        ustc)             echo "$APT_MIRROR_USTC" ;;
        tencent|qcloud)   echo "$APT_MIRROR_TENCENT" ;;
        *)
            local m="$input"
            m="${m#https://}"
            m="${m#http://}"
            while [[ "$m" == */ ]]; do
                m="${m%/}"
            done
            m="${m%/debian}"
            while [[ "$m" == */ ]]; do
                m="${m%/}"
            done
            local host="${m%%:*}"
            if [[ ! "$m" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?(:[0-9]{1,5})?$ ||
                  ( "$host" != *.* && "${host,,}" != localhost ) ]]; then
                _nqp_err "请检查 APT 预设名称，或输入带点的域名、IPv4 地址或 localhost（可带端口）"
                return 1
            fi
            printf '%s\n' "$m"
            ;;
    esac
}

_nqp_validate_proxy() {
    # curl 配置中的引号、反斜线和 URL 中的特殊字符应使用百分号编码。
    local re='^(http|https|socks4|socks4a|socks5|socks5h)://([^/@[:space:]"\\]+@)?(\[[0-9A-Fa-f:]+\]|[a-zA-Z0-9._-]+)(:[0-9]{1,5})?/?$'
    if [[ ! "$1" =~ $re ]]; then
        _nqp_err "无效的代理地址（支持 http/https/socks4/socks4a/socks5/socks5h）"
        return 1
    fi
}

_nqp_parse_args() {
    local opt value gh="" proxy_file=""
    while (( $# )); do
        opt="$1"
        shift
        case "$opt" in
            -h|--help) _nqp_usage; exit 0 ;;
            -l|--list) _nqp_list_presets; exit 0 ;;
            --dry-run) NQP_DRY_RUN=1; continue ;;
            --keep-temp) NQP_KEEP_TMP=1; continue ;;
            --) NQ_ARGS=("$@"); break ;;
            --ghproxy=*|--apt-mirror=*|--proxy=*|--proxy-file=*)
                value="${opt#*=}"
                opt="${opt%%=*}"
                ;;
            -g|--ghproxy|-m|--apt-mirror|-x|--proxy|--proxy-file)
                value=""
                if [[ $# -gt 0 && "$1" != -* ]]; then
                    value="$1"
                    shift
                fi
                ;;
            *) _nqp_err "未知选项，请用 -h 查看帮助；原生参数请放在 -- 之后"; return 1 ;;
        esac
        case "$opt" in
            -g|--ghproxy) gh="${value:-auto}" ;;
            -m|--apt-mirror) NQP_APT_MIRROR="$(_nqp_normalize_apt_mirror "$value")" || return 1 ;;
            -x|--proxy|--proxy-file)
                [[ -n "$value" ]] || { _nqp_err "$opt 需要非空参数"; return 1; }
                if [[ "$opt" == --proxy-file ]]; then
                    proxy_file="$value"
                else
                    NQP_PROXY="$value"
                fi
                ;;
        esac
    done

    if (( NQP_KEEP_TMP && ! NQP_DRY_RUN )); then
        _nqp_err "--keep-temp 仅适用于 --dry-run"
        return 1
    fi
    if [[ -n "$proxy_file" ]]; then
        [[ -z "$NQP_PROXY" ]] || { _nqp_err "--proxy-file 与 -x 只能二选一"; return 1; }
        [[ -f "$proxy_file" && -r "$proxy_file" ]] || { _nqp_err "代理配置文件不可读"; return 1; }
        NQP_PROXY="$(cat -- "$proxy_file")" || return 1
        NQP_PROXY="${NQP_PROXY%$'\r'}"
        [[ -n "$NQP_PROXY" ]] || { _nqp_err "代理配置文件为空"; return 1; }
    fi
    if [[ -n "$NQP_PROXY" ]]; then
        [[ -z "$gh" ]] || { _nqp_err "-g/--ghproxy 与指定代理只能二选一"; return 1; }
        _nqp_validate_proxy "$NQP_PROXY" || return 1
        NQP_GHPROXY=""
    else
        NQP_GHPROXY="$(_nqp_normalize_ghproxy "$gh")" || return 1
    fi
}

# -q 必须放在首位，防止默认 .curlrc 为直连请求指定代理。
_nqp_curl() {
    if [[ "$NQP_PROXY" == *@* ]]; then
        # 使用独立文件描述符，保留 stdin 给 --data-binary @-。
        curl -q -K <(printf 'proxy = "%s"\n' "$NQP_PROXY") "$@"
    elif [[ -n "$NQP_PROXY" ]]; then
        curl -q -x "$NQP_PROXY" "$@"
    else
        curl -q "$@"
    fi
}

_nqp_check_sha() {
    local actual
    actual="$(sha256sum < "$1")" || return 1
    if [[ "${actual%% *}" != "$2" ]]; then
        _nqp_err "${1##*/} 的 SHA-256 与固定版本不符，拒绝使用"
        return 1
    fi
}

_nqp_validate_local_entry() {
    [[ -s "$1" ]] && grep -q '^#!/bin/bash' "$1" &&
        grep -q 'load_bench_os' "$1" && bash -n "$1"
}

_nqp_get_entry() {
    local url="$1" out="$2" timeout="$3"
    _nqp_curl -fsSL --connect-timeout 5 --max-time "$timeout" \
        --proto-redir '=https' --max-filesize 1048576 -w '%{time_total}' -o "$out" "$url" &&
        _nqp_check_sha "$out" "$NQP_ENTRY_SHA"
}

_nqp_fetch_entry() {
    local out="$1" raw="$NQP_RAW/NodeQuality.sh"
    if [[ -n "${NQP_LOCAL_SCRIPT:-}" ]]; then
        [[ -f "$NQP_LOCAL_SCRIPT" ]] || { _nqp_err "本地入口文件不存在"; return 1; }
        # 将本地脚本的 CRLF 换行符转换为 LF。
        sed 's/\r$//' "$NQP_LOCAL_SCRIPT" > "$out" || return 1
        _nqp_validate_local_entry "$out" || { _nqp_err "本地脚本校验失败"; return 1; }
        _nqp_warn "使用指定的本地入口，未验证远程入口摘要"
        if [[ "$NQP_GHPROXY" == auto ]]; then
            NQP_GHPROXY="https://${GHPROXY_PRESETS[0]}/"
            _nqp_info "本地入口跳过探测，选用 $NQP_GHPROXY"
        fi
        return 0
    fi

    # 使用指定镜像或代理下载固定版本。
    if [[ "$NQP_GHPROXY" != auto ]]; then
        _nqp_get_entry "$NQP_GHPROXY$raw" "$out" 30 >/dev/null
        return $?
    fi

    local host url elapsed best="" candidate="$NQP_TMP_DIR/candidate.sh"
    for host in "${GHPROXY_PRESETS[@]}"; do
        url="https://$host/"
        _nqp_info "探测 $host ..."
        if elapsed="$(_nqp_get_entry "$url$raw" "$candidate" 10)"; then
            [[ "$elapsed" =~ ^[0-9]+([.][0-9]+)?$ ]] || elapsed=10
            _nqp_info "入口校验通过，耗时 ${elapsed}s"
            if [[ -z "$best" ]] || LC_ALL=C awk -v a="$elapsed" -v b="$best" 'BEGIN {exit !(a+0 < b+0)}'; then
                mv -f -- "$candidate" "$out" || return 1
                NQP_GHPROXY="$url"
                best="$elapsed"
            fi
        fi
    done
    [[ -n "$best" ]] || { _nqp_err "没有节点通过入口校验"; return 1; }
    _nqp_info "根据入口下载耗时选用 $NQP_GHPROXY（不代表大文件带宽）"
}

# 下载文件并验证 SHA-256。
_nqp_download() {
    local url="$1" dest="$2" sha="$3" limit=120
    local opts=(-fsSL)
    if [[ "$dest" == BenchOs.tar.gz ]]; then
        limit=1800
        opts=(-fL --progress-bar)
    fi
    _nqp_curl "${opts[@]}" --connect-timeout 10 --max-time "$limit" \
        --proto-redir '=https' -o "$dest" "$NQP_GHPROXY$url" || return 1
    _nqp_check_sha "$dest" "$sha"
}

_nqp_download_xykt() {
    local repo="$1" revision="$2" filename="$3" sha="$4"
    local dest="$NQP_TMP_DIR/$filename"
    _nqp_download "https://raw.githubusercontent.com/xykt/$repo/$revision/$filename" "$dest" "$sha" || return 1
    _nqp_patch_xykt "$dest" "$repo"
}

_nqp_stage_payloads() {
    local sha arch trace_sha
    # https://github.com/LloydAsp/NodeQuality/releases/expanded_assets/v0.0.2
    case "$bench_os_url" in
        https://github.com/LloydAsp/NodeQuality/releases/download/v0.0.2/BenchOs.tar.gz)
            sha=5f844e73941c3623175c5cdc16b01db34c155d0d1bd9b0cf71f3d72e8b1148e1
            arch=amd64
            trace_sha=cffdcbbb4ed328b9a4e238dde9cb68d4263b3a5769f340d8a55a98fa8e99294c ;;
        https://github.com/LloydAsp/NodeQuality/releases/download/v0.0.2/BenchOs-arm.tar.gz)
            sha=a4dd4e55b129157a02dab437b78e41b5797a7a79a0f0b7febdecab8eb2a312c7
            arch=arm64
            trace_sha=644d4994b2e949a8adc5b8a4bf9bcb77b1367d3b995d3a6370b671f0ed57fcf0 ;;
        *) _nqp_err "未识别的 BenchOs 版本，无法校验"; return 1 ;;
    esac
    _nqp_download "$bench_os_url" BenchOs.tar.gz "$sha" || return 1
    _nqp_download "$NQP_RAW/part/header.sh" "$NQP_TMP_DIR/header.sh" \
        d6b1990f815bcdb42ac978941b9edf841556c4861e453c23e9bef41b66e4d03f || return 1
    _nqp_download "https://github.com/nxtrace/NTrace-core/releases/download/v1.3.7/nexttrace_linux_$arch" \
        "$NQP_TMP_DIR/nexttrace" "$trace_sha" || return 1
    if [[ "$run_hardware_quality_test" =~ ^[YyFfVv]$ ]]; then
        _nqp_download_xykt HardwareQuality 55af322f1f2c0b4f2aac15b7c473748f4a036d80 hardware.sh \
            97ce4b010c2e9789d1b42734aaf46907678d2d703f0e1d1a61afbb3c931ec132 || return 1
    fi
    if [[ "$run_ip_quality_test" =~ ^[Yy]$ ]]; then
        _nqp_download_xykt IPQuality a859d1aceac4142ddea5fa0b65574bc17af4c732 ip.sh \
            f8d938b0ac346312a302962dcea88ce346b99cb14a89aa2d9f686936793f9a52 || return 1
    fi
    if [[ "$run_net_quality_test" =~ ^[YyLl]$ || "$run_net_trace_test" =~ ^[Yy]$ ]]; then
        _nqp_download_xykt NetQuality 1bcf87dbc8aeb62889d288a950d275eb2a8433b3 net.sh \
            a08180c1b9bceb85e871ae52931d8562ae57f4b97948ab453ede1237d6226dfc || return 1
    fi
}

# 只修改已校验的 xykt 临时副本。保留 rawgithub 的选择逻辑，NetQuality 还据此选择 STUN 服务器。
_nqp_patch_xykt() {
    local file="$1" repo="$2"
    awk -v mirror="$NQP_GHPROXY" -v repo="$repo" '
        BEGIN { proxy_curl="curl -q -K /run/nodequality-proxy.conf " }
        /^[[:space:]]*#/ { print; next }
        {
            if (mirror != "") {
                resources += gsub(/\$\{rawgithub\}main\/ref\//, mirror "https://raw.githubusercontent.com/xykt/" repo "/main/ref/")
            } else if (index($0, "${rawgithub}main/ref/")) {
                resources += sub(/curl /, proxy_curl)
            } else if (/https?:\/\/upload\.check\.place /) {
                uploads += sub(/curl /, proxy_curl)
            } else if (repo == "HardwareQuality" && index($0, "curl -L --fail -o \"$tmpdir/$pkg\" \"$url\"")) {
                geekbench += sub(/curl /, proxy_curl)
            }
            print
        }
        END {
            if (!resources) missing = missing " 资源下载"
            if (mirror == "" && !uploads) missing = missing " 报告上传"
            if (mirror == "" && repo == "HardwareQuality" && !geekbench) missing = missing " Geekbench"
            if (missing != "") {
                print "[NodeQuality-proxy][错误] " repo " 补丁未匹配：" missing > "/dev/stderr"
                exit 1
            }
        }
    ' "$file" > "$file.tmp" && bash -n "$file.tmp" && mv -f -- "$file.tmp" "$file" || {
        rm -f -- "$file.tmp"
        return 1
    }
}

_nqp_replace_apt_mirrors() {
    local root="$1" mirror="$NQP_APT_MIRROR" file tmp count=0 total=0
    # hosts 内不使用捕获组，第三组始终是主机名后的分隔符。
    local hosts='deb\.debian\.org|ftp\.debian\.org|ftp\.[a-z]{2}\.debian\.org|cdn-fastly\.deb\.debian\.org'
    hosts+='|security\.debian\.org|security-cdn\.debian\.org|archive\.ubuntu\.com'
    hosts+='|[a-z]{2}\.archive\.ubuntu\.com|security\.ubuntu\.com|ports\.ubuntu\.com'
    # mirror 已限制为域名和可选端口。保留原 URI 协议、仓库路径及发行版。
    local expr="/^[[:space:]]*(deb(-src)?[[:space:]]|URIs:|https?:)/s#(https?://)($hosts)(/|[[:space:]]|$)#\\1${mirror}\\3#g"
    tmp="$NQP_TMP_DIR/apt.out"
    for file in "$root/etc/apt/sources.list" "$root/etc/apt/sources.list.d/"*.{list,sources}; do
        [[ -f "$file" && ! -L "$file" ]] || continue
        total=$((total+1))
        sed -E "$expr" "$file" > "$tmp" || return 1
        if cmp -s "$file" "$tmp"; then
            continue
        elif [[ $? -ne 1 ]]; then
            return 1
        fi
        cat "$tmp" > "$file" || return 1
        count=$((count+1))
    done
    if (( count == 0 )); then
        _nqp_warn "未修改 APT 源（检查 $total 个文件，未匹配或已是目标源）"
    else
        _nqp_info "BenchOs APT 换源 $mirror，实际修改 $count / $total 个文件"
    fi
}

_nqp_setup_bench_os() {
    local root="$1"
    [[ -d "$root" ]] || { _nqp_err "未找到 BenchOs 目录"; return 1; }
    if [[ -n "$NQP_APT_MIRROR" ]]; then
        _nqp_replace_apt_mirrors "$root" || return 1
    fi
    if [[ -n "$NQP_PROXY" ]]; then
        # 只有临时脚本中指定 -K 的请求读取这份配置。
        mkdir -p "$root/run" || return 1
        (umask 077; printf 'proxy = "%s"\n' "$NQP_PROXY" > "$root/run/nodequality-proxy.conf") || return 1
    fi
}

_nqp_patch_script() (
    umask 077
    local raw="$1" patched="$2" key
    # 生成包含启动器函数的临时脚本。
    {
        head -n 1 "$raw" || return 1
        for key in NQP_GHPROXY NQP_PROXY NQP_APT_MIRROR NQP_RAW NQP_TMP_DIR; do
            printf '%s=%q\n' "$key" "${!key}" || return 1
        done
        declare -f _nqp_err _nqp_warn _nqp_curl _nqp_check_sha _nqp_download _nqp_download_xykt \
            _nqp_stage_payloads _nqp_patch_xykt _nqp_setup_bench_os || return 1
        if [[ -n "$NQP_APT_MIRROR" ]]; then
            declare -f _nqp_info _nqp_replace_apt_mirrors || return 1
        fi
    } > "$patched" || return 1

    # 注入下载、安装及工作目录初始化逻辑。
    awk '
        NR == 1 || /^raw_file_prefix=/ { next }
        /^function (pre_cleanup|load_part|load_3rd_program)\(\)/ { omit=1 }
        omit { if (/^}/) omit=0; next }

        /^function [[:alnum:]_]+\(\)/ { fn=$2; sub(/\(.*/, "", fn) }
        /^}/ { fn="" }
        fn=="pre_init" && /^    mkdir -p "\$work_dir"$/ {
            print "    (umask 077; mkdir -- \"$work_dir\") || exit 1"
            init++
            next
        }
        fn=="pre_init" && /^    cd \$work_dir$/ {
            print "    CDPATH= cd -- \"$work_dir\" || exit 1"
            next
        }
        fn=="clear_mount" && /^    swapoff / { next }
        fn=="load_bench_os" && /^    (cd \$work_dir|rm -rf BenchOs)$/ { next }
        fn=="clear_mount" || fn=="chroot_run" || fn=="upload_result" || fn=="post_check_mount" {
            sub(/\$work_dir\//, "\"$work_dir\"/")
        }
        fn=="load_bench_os" && /^    curl "-L#o" BenchOs\.tar\.gz \$bench_os_url$/ {
            print "    _nqp_stage_payloads || exit 1"
            stage++; stage_line=NR
            next
        }
        fn=="load_bench_os" && /^    tar -xzf BenchOs\.tar\.gz[[:space:]]*$/ {
            print "    tar -xzf BenchOs.tar.gz || exit 1"
            unpack++; unpack_line=NR
            next
        }
        fn=="load_bench_os" && /^    cd \$work_dir\/BenchOs$/ {
            print "    cd -- \"$work_dir/BenchOs\" || exit 1"
            next
        }
        fn=="load_bench_os" && /^    mount / { print $0 " || exit 1"; next }
        fn=="load_bench_os" && /^    cp \/etc\/resolv\.conf etc\/resolv\.conf$/ {
            print $0 " || exit 1"
            print "    _nqp_setup_bench_os \"$work_dir/BenchOs\" || exit 1"
            setup++; setup_line=NR
            next
        }
        fn=="main" && /^    (_green_bold "\$\(L cleanup_before\)"|pre_cleanup|load_part)$/ { next }
        fn=="main" && /^    load_3rd_program$/ {
            print "    install -m 755 \"$NQP_TMP_DIR/nexttrace\" \"$work_dir/BenchOs/usr/local/bin/nexttrace\" || exit 1"
            trace++; next
        }
        fn=="run_header" && sub(/curl -Ls "\$raw_file_prefix\/part\/header\.sh"/, "cat \"$NQP_TMP_DIR/header.sh\"") { header++ }
        fn=="run_HardwareQuality" && /^    curl / && sub(/curl -Ls https:\/\/Hardware\.Check\.Place/, "cat \"$NQP_TMP_DIR/hardware.sh\"") { hardware++ }
        fn=="run_ip_quality" && sub(/curl -Ls https:\/\/IP\.Check\.Place/, "cat \"$NQP_TMP_DIR/ip.sh\"") { ip++ }
        fn=="run_net_quality" && sub(/curl -Ls https:\/\/Net\.Check\.Place/, "cat \"$NQP_TMP_DIR/net.sh\"") { net++ }
        fn=="run_net_trace" && sub(/curl -Ls https:\/\/Net\.Check\.Place/, "cat \"$NQP_TMP_DIR/net.sh\"") { route++ }

        # 工作目录创建成功后注册退出清理，避免误删已有目录。
        fn=="main" && /^    trap .*sig_cleanup/ { trap_line=$0; next }
        fn=="main" && /^    pre_init$/ {
            print
            print "    trap \047sig_cleanup \"$?\"\047 EXIT"
            print "    trap \047exit 130\047 INT; trap \047exit 143\047 TERM; trap \047exit 129\047 HUP"
            registered++; next
        }
        fn=="post_cleanup" && /^function / {
            print
            print "    trap - EXIT; trap \"\" INT TERM HUP"
            print "    if [[ -n \"$NQP_PROXY\" ]] && ! rm -f -- \"$work_dir/BenchOs/run/nodequality-proxy.conf\"; then"
            print "        _nqp_warn \"代理配置文件删除失败，请检查 $work_dir/BenchOs/run/nodequality-proxy.conf\""
            print "    fi"
            next
        }
        fn=="sig_cleanup" && /^    post_cleanup$/ { print "    post_cleanup \"$1\""; signal++; next }
        fn=="post_cleanup" && /^    exit 1$/ { print "    exit \"${1:-0}\""; status++; next }
        fn=="post_check_mount" && /^    if mount \| grep / {
            print "    local mounts"
            print "    if ! mounts=$(mount) || [[ \"$mounts\" == *\"${work_dir##*/}\"* ]]; then"
            guard++; next
        }
        fn=="post_check_mount" && /^        exit$/ { print "        exit 1"; next }
        fn=="post_cleanup" && /^    rm -rf \$work_dir\/BenchOs$/ { next }
        fn=="post_cleanup" && /^        rm -rf / { print $0 " || exit 1"; next }
        fn=="upload_result" && /^    chroot_run zip / { print $0 " || return 1"; next }
        fn=="upload_result" && sub(/\| curl -X POST/, "| _nqp_curl -f -X POST") { print $0 " || return 1"; upload++; next }
        fn=="main" { sub(/\$result_directory/, "\"$result_directory\"") }
        fn=="main" && /^    (run_header |upload_result$|    run_[^ ]+ \| tee )/ { print $0 " || err_code=1"; next }
        fn=="main" && /^    post_cleanup$/ { print "    post_cleanup \"$err_code\""; done++; next }
        { print }
        END {
            if (stage!=1 || unpack!=1 || setup!=1 || !(stage_line < unpack_line && unpack_line < setup_line) ||
                trace!=1 || header!=1 || hardware!=1 || ip!=1 || net!=1 || route!=1 ||
                !trap_line || init!=1 || registered!=1 || signal!=1 || guard!=1 || status!=1 || upload!=1 || done!=1) exit 1
        }
    ' "$raw" >> "$patched" || {
        _nqp_err "上游脚本结构不匹配，无法安全注入下载校验、BenchOs 或清理钩子"
        return 1
    }
    bash -n "$patched"
)

_nqp_print_summary() {
    if [[ -n "$NQP_PROXY" ]]; then
        echo "代理地址        : $(_nqp_proxy_label "$NQP_PROXY")"
    else
        echo "ghproxy 前缀    : $NQP_GHPROXY"
    fi
    echo "APT 镜像源      : ${NQP_APT_MIRROR:-（未启用替换）}"
    echo "执行脚本        : $1"
    if (( ${#NQ_ARGS[@]} )); then
        printf '透传参数        :'
        printf ' %q' "${NQ_ARGS[@]}"
        printf '\n'
    fi
}

main() {
    trap _nqp_cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    _nqp_parse_args "$@" || return 1
    _nqp_clear_proxy_env
    if (( !NQP_DRY_RUN && EUID != 0 )); then
        _nqp_err "实际测试需要 root 权限；如需离线检查请使用 --dry-run"
        return 1
    fi
    local cmd
    local commands=(awk sed grep head sha256sum install mktemp)
    if [[ -z "${NQP_LOCAL_SCRIPT:-}" || "$NQP_DRY_RUN" != 1 ]]; then commands+=(curl); fi
    if [[ -n "$NQP_APT_MIRROR" ]]; then commands+=(cmp); fi
    for cmd in "${commands[@]}"; do
        command -v "$cmd" >/dev/null || { _nqp_err "缺少必要命令 $cmd"; return 1; }
    done
    _nqp_ensure_tmpdir || return 1
    local raw="$NQP_TMP_DIR/NodeQuality.raw.sh" patched="$NQP_TMP_DIR/NodeQuality.patched.sh"
    _nqp_fetch_entry "$raw" || { _nqp_err "无法获取可信入口脚本"; return 1; }
    _nqp_patch_script "$raw" "$patched" || return 1
    _nqp_print_summary "$patched"
    if (( NQP_DRY_RUN )); then
        _nqp_info "dry-run 完成，未运行测试、下载 BenchOs 或上传结果"
        if (( NQP_KEEP_TMP )); then
            trap - EXIT
            _nqp_warn "已保留 $NQP_TMP_DIR，可能包含代理凭据，请在检查后删除"
        fi
        return 0
    fi
    bash -o pipefail "$patched" "${NQ_ARGS[@]}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
