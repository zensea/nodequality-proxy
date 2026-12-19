# NodeQuality 代理启动脚本

`NodeQuality-proxy.sh` 为 NodeQuality 的下载和报告上传提供定向加速，还可以为临时测试环境 BenchOs 更换 APT 源。

**ghproxy 镜像与指定代理（proxy）互斥。** 启动器默认自动选择 ghproxy 镜像，也可用 `-g` 指定节点。使用 `-x` 或 `--proxy-file` 指定 HTTP 或 SOCKS 代理时，不能同时使用 `-g`。

启动器只修改本次运行的临时脚本，不替换宿主机的 `curl`、`wget`，也不改宿主机的 APT 源。

## 🚀 快速开始

**实际测试需要 Linux、root 权限以及挂载和 chroot 能力。** 请确保系统有 `curl`、`awk`、`sed`、`grep`、`head`、`sha256sum`、`install`、`mktemp`，并能用 `tar -xzf` 解压。启用换源还需要 `cmp`。

测试会执行第三方代码、消耗网络流量并上传报告。请使用可信的镜像或代理。仅需验证配置时，保留 `--dry-run`。

### 一键下载并运行（GitHub）

以 root 身份在空目录中任选一条命令执行。启动器会保存为 `NodeQuality-proxy.sh`。

**自动选择 ghproxy 镜像**

```bash
curl -fsSL https://raw.githubusercontent.com/zensea/nodequality-proxy/main/nodequality-proxy.sh -o NodeQuality-proxy.sh && bash NodeQuality-proxy.sh -g auto
```

**使用本机 HTTP 代理**

将两处代理地址替换为实际地址。前一个 `-x` 用于下载启动器，后一个 `-x` 指定启动器使用的代理。此模式不使用 ghproxy。

```bash
curl -fsSL -x http://127.0.0.1:7890 https://raw.githubusercontent.com/zensea/nodequality-proxy/main/nodequality-proxy.sh -o NodeQuality-proxy.sh && bash NodeQuality-proxy.sh -x http://127.0.0.1:7890
```

### 国内备用（GitLab）

无法访问 GitHub 时，可以从 GitLab 下载并运行启动器。后续下载仍由启动器自动选择 ghproxy 镜像。

```bash
curl -fsSL https://gitlab.com/dabao/nodequality-proxy/-/raw/main/nodequality-proxy.sh -o NodeQuality-proxy.sh && bash NodeQuality-proxy.sh -g auto
```

### 本地运行

在存放 `NodeQuality-proxy.sh` 的目录中使用 Bash 运行。普通用户可以先检查配置。

```bash
# 查看可用镜像和 APT 源，不联网
bash NodeQuality-proxy.sh --list

# 联网探测镜像、校验入口并生成临时脚本，不执行测试
bash NodeQuality-proxy.sh --dry-run
```

以 root 身份运行以下任一命令。

```bash
# 自动选择 ghproxy，保留 BenchOs 原有 APT 源
bash NodeQuality-proxy.sh

# 按名称选择内置 ghproxy 节点（任选其一）
bash NodeQuality-proxy.sh -g ghproxy.net
bash NodeQuality-proxy.sh -g gh-proxy.com

# 也可按编号指定节点，-g 2 等同于 -g gh-proxy.com
bash NodeQuality-proxy.sh -g 2

# 使用自定义 ghproxy 镜像，请将示例地址替换为实际的镜像前缀
bash NodeQuality-proxy.sh -g https://mirror.example.com/

# 将 BenchOs 的 APT 源切换到阿里云，ghproxy 节点仍由启动器自动选择
bash NodeQuality-proxy.sh -m aliyun

# 通过本机 SOCKS5 代理下载，由代理解析域名
bash NodeQuality-proxy.sh -x socks5h://127.0.0.1:1080
```

**如需向原始脚本 `NodeQuality.sh` 传递参数，请用 `--` 分隔。** 启动器只解析 `--` 之前的选项，之后的参数会原样传给 `NodeQuality.sh`。

```bash
# 启动器用 -x 指定 HTTP 代理，用 -m 切换到清华 APT 源
# NodeQuality.sh 接收 -E 和 -4，以英文运行 IPv4 测试
bash NodeQuality-proxy.sh -x http://127.0.0.1:7890 -m -- -E -4
```

## 📋 参数速查

```text
bash NodeQuality-proxy.sh [启动器选项] [-- 原始脚本参数]
```

| 短参数 | 长参数 | 作用 |
|---|---|---|
| `-g` | `--ghproxy [节点或URL]` | 指定 GitHub 镜像。省略值或填写 `auto` 时自动选择 |
| `-x` | `--proxy <URL>` | 使用指定的 HTTP、HTTPS 或 SOCKS 代理 |
| | `--proxy-file <文件>` | 从私有文件读取一行代理 URL，适合需要认证的代理 |
| `-m` | `--apt-mirror [源或主机]` | 更换 BenchOs 的 APT 源。只写 `-m` 时使用 `tuna` |
| `-l` | `--list` | 输出内置镜像和 APT 源后退出 |
| | `--dry-run` | 只准备入口脚本并打印配置，不下载 BenchOs、不挂载、不上传 |
| | `--keep-temp` | 仅与 `--dry-run` 一起使用，保留临时目录供检查 |
| `-h` | `--help` | 显示帮助后退出 |

带值的长参数也支持等号写法，例如 `--ghproxy=2` 或 `--apt-mirror=aliyun`。**`-g`、`-x`、`--proxy-file` 互斥**。`-m` 可以单独使用，也可以与其中任一选项组合。

### 向 NodeQuality.sh 传递参数

即使使用启动器的默认配置，传递原生参数时也要保留 `--`。下面的命令自动选择 ghproxy 镜像，以英文运行 IPv6 测试，并在 `/var/tmp` 下创建测试目录。

```bash
bash NodeQuality-proxy.sh -- -E -6 -D /var/tmp
```

| `--` 后的参数 | 作用 |
|---|---|
| `-E`、`-e` | 使用英文测试界面和报告。启动器自身仍显示中文 |
| `-4`、`-6` | 为 IP、网络和回程测试选择 IPv4 或 IPv6，不限制启动器的下载连接 |
| `-D <目录>`、`-d <目录>` | 指定已存在且可读写的测试父目录，默认使用当前目录 |

## 🧭 如何选择加速方式

### ghproxy 镜像

| 编号 | 节点名称 |
|---|---|
| `1` | `ghproxy.net` |
| `2` | `gh-proxy.com` |

无参数、只传 `-m` 或使用 `-g auto` 时，启动器依次下载并校验各镜像的入口脚本，选择通过校验且耗时最短的节点。入口文件较小，探测结果不能代表 BenchOs 的下载速度。

指定编号、名称或自定义前缀时只使用该节点。自定义镜像须支持在前缀后直接拼接完整 GitHub URL。例如 `bash NodeQuality-proxy.sh -g https://mirror.example.com/`，使用时替换为自己的镜像地址。

### HTTP 和 SOCKS 代理

支持 `http://`、`https://`、`socks4://`、`socks4a://`、`socks5://` 和 `socks5h://`。使用 `-x` 或 `--proxy-file` 时跳过 ghproxy 探测，通过指定代理获取固定版本。

带认证信息的 URL 建议保存到仅当前用户可读写的文件，避免将密码写入命令历史或进程参数。文件只写一行，例如 `socks5h://user:password@127.0.0.1:1080`，不要添加变量名或引号。用户名、密码中的特殊字符应进行 URL 百分号编码。

```bash
# 假设已将代理 URL 写入该文件
chmod 600 /root/nqp-proxy.conf
bash NodeQuality-proxy.sh --proxy-file /root/nqp-proxy.conf
```

### 实际生效范围

| 请求 | ghproxy 模式 | 指定代理模式 |
|---|---|---|
| 入口脚本、BenchOs、NextTrace 和初始测试脚本 | 使用镜像 | 使用代理 |
| HardwareQuality、IPQuality、NetQuality 的 `main/ref/` 资源 | 使用镜像 | 使用代理 |
| Geekbench 安装包、发往 `api.nodequality.com` 和 `upload.check.place` 的报告 | 沿用原请求 | 使用代理 |
| IP 查询、流媒体解锁、STUN 探测及实际测速 | 沿用原请求 | 沿用原请求 |

启动器会清除本次运行及其子进程中的常用代理环境变量。系统路由、VPN 和透明代理仍可能影响测试结果。**入口或初始资源下载失败时，启动器不会改用官方入口或自动切换为直连。**

## 📦 BenchOs 换源

不传 `-m` 时保留原配置。只传 `-m` 时，下载仍使用自动选择的 ghproxy。换源只替换匹配的 Debian、Ubuntu 源主机，保留原有协议、仓库路径和发行版。

| 参数 | 镜像主机 |
|---|---|
| `-m`、`-m tuna` | `mirrors.tuna.tsinghua.edu.cn` |
| `-m aliyun` | `mirrors.aliyun.com` |
| `-m ustc` | `mirrors.ustc.edu.cn` |
| `-m tencent` | `mirrors.cloud.tencent.com` |

自定义源可填写带点的域名、IPv4 地址或 `localhost`，可附加端口，例如 `-m mirror.example.com:8080`。镜像需提供与原配置相同的仓库路径。

## 🔧 离线检查与故障排查

已有可信的本地入口脚本时，可用以下命令离线检查补丁。将路径替换为实际文件位置。

```bash
NQP_LOCAL_SCRIPT=./NodeQuality.sh bash NodeQuality-proxy.sh --dry-run
```

`NQP_LOCAL_SCRIPT` 会跳过入口下载和远程入口摘要校验。自动模式下直接选用第一个预设，不探测节点。去掉 `--dry-run` 后仍需联网下载测试资源。

| 现象 | 处理方式 |
|---|---|
| 没有节点通过入口校验 | 用 `-l` 查看预设，指定可信镜像或改用 `-x` 后重试 |
| SHA-256 不匹配 | 停止使用该下载结果，检查镜像是否返回错误页、缓存旧文件或修改了内容 |
| 提示补丁未匹配 | 检查本地入口是否与固定版本一致。`--dry-run` 只验证入口，第三方补丁在实际下载后校验 |
| 工作目录已存在 | 启动器按秒创建 `.nodequalityYYYY_MM_DD_HH_MM_SS`，不会复用同名目录。稍后重试或用 `-- -D` 指定其他父目录 |
| 挂载清理失败 | 启动器会保留测试目录。确认挂载已解除后再清理，避免递归删除仍挂载的目录 |

正常退出时，启动器会清理临时文件，并在卸载前尝试删除 BenchOs 内的代理配置。若出现删除失败告警，请检查告警中的路径。`--dry-run --keep-temp` 保留的目录可能包含明文代理凭据，检查后请及时删除。

## 🏷️ 版本标识

本说明对应以下固定版本。可在脚本所在目录执行 `sha256sum NodeQuality-proxy.sh` 核对文件。

| 项目 | 标识 |
|---|---|
| `NodeQuality-proxy.sh` 的 SHA-256 | `41e650cbd504906617dc327dfb5de8a404680670d52836b64cdbef4fec2ee6b5` |
| 固定的 NodeQuality 提交 | `50c219cfdae5cd757555ddc4b4bc115cbed18534` |
| BenchOs | `v0.0.2` |
| NextTrace | `v1.3.7` |

启动器校验远程入口、BenchOs、初始脚本及 NextTrace 的 SHA-256。每次实际测试都会提前下载 NextTrace。第三方测试脚本运行后自行下载的其他依赖不在这组校验范围内。


## 📝 脚本源码

查看完整源码: [nodequality-proxy.sh](nodequality-proxy.sh)

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

## 📄 许可证

MIT License

## 🔗 相关链接

- [本项目 GitHub 仓库](https://github.com/zensea/nodequality-proxy) ⭐
- [本项目 GitLab 镜像](https://gitlab.com/dabao/nodequality-proxy)
- [NodeQuality 官方仓库](https://github.com/LloydAsp/NodeQuality)

---

**⭐ 如果这个脚本对你有帮助，请给个 Star！**