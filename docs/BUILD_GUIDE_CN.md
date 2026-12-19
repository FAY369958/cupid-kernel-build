# 小米 12（cupid）内核云端构建操作手册

> 本文记录本仓库从源码固定、云端同步、编译、失败排查到产物审计的可重复流程。适用于本仓库当前的 Xiaomi 12（cupid / SM8450）Android 12、Linux 5.10 构建配置。
>
> **重要：** 本文是构建操作手册，不代表所有目标功能已经实现或通过真机验证。每次构建都必须以对应 GitHub Actions run 的实际日志和产物报告为准。

## 1. 项目目标与边界

- 设备目标：Xiaomi 12，设备代号 `cupid`，Qualcomm Snapdragon 8 Gen 1（SM8450）。
- 当前源码路线：小米/高通相关 Android 12、Linux 5.10 内核源码。
- 当前构建入口：仓库根目录的 `build.sh cupid`，由 GitHub Actions 调用。
- 当前构建方式：GitHub Actions 免费托管 runner；公开仓库可使用公共仓库额度，但额度、并发和运行时长受 GitHub 当前政策约束。
- 目标方向：官方 MIUI/HyperOS 兼容性研究、DroidSpaces/Gunyah 相关配置、QCA6490 内置 Wi-Fi 驱动构建、外置 USB Wi-Fi 驱动可扩展性、功耗和交互流畅度优化。
- 无线功能开发以驱动编译、设备兼容性和**被动监听/诊断**为安全边界；不能把“驱动编译成功”误认为任意无线功能已可用。
- 本工作流只构建和打包，不会自动刷写手机，也不会自动修改手机分区。

## 2. 仓库结构

```text
.
├── .github/workflows/cupid-gki-build.yml  # 手动触发的云端构建流程
├── manifest/pinned-default.xml            # 固定版本的 Repo manifest
├── docs/BUILD_GUIDE_CN.md                 # 本操作手册
└── README.md
```

关键设计：
1. 使用 manifest 固定各源码仓库 revision，避免上游变化导致同一命令得到不同源码。
2. GitHub Actions 中逐个同步 manifest project，降低并发下载造成的磁盘峰值。
3. 构建使用 `MAKEFLAGS=-j4`，优先控制 runner 资源使用。
4. 编译后检查 Image、模块、DTB/DTBO 和配置文件，再打包为 Actions artifact。
5. QCA6490 的隐藏中间产物单独处理，避免重复打包；发布副本去除 DWARF 调试数据，原始构建输出不修改。

## 3. 第一次使用：启动一次构建

手机浏览器或 GitHub App 均可操作：

1. 打开仓库：<https://github.com/FAY369958/cupid-kernel-build>
2. 进入 **Actions**。
3. 选择 **Cupid GKI kernel build**。
4. 点击 **Run workflow**。
5. Branch 选择 `main`。
6. 再点击 **Run workflow** 确认。
7. 打开新出现的运行记录，查看各步骤状态和日志。

本 workflow 使用 `workflow_dispatch`，所以**普通提交代码不会自动开始编译**。每次需要编译时都要手动执行上述操作。

直接入口：<https://github.com/FAY369958/cupid-kernel-build/actions/workflows/cupid-gki-build.yml>

## 4. 云端工作流按顺序做什么

工作流文件：`.github/workflows/cupid-gki-build.yml`

| 阶段 | 工作内容 | 成功标志 |
|---|---|---|
| 1 | Checkout 仓库中的 manifest 和脚本 | Checkout 步骤成功 |
| 2 | 检查 runner CPU、内存、磁盘空间 | 剩余空间不少于 20 GiB |
| 3 | 安装 Google Repo launcher | `repo version` 正常输出 |
| 4 | 用 `manifest/pinned-default.xml` 初始化源码工作区 | Repo init 成功 |
| 5 | 按 manifest project 逐个执行 `repo sync -j1` | 日志显示全部 pinned projects synced |
| 6 | 检查 Cupid build entrypoint、配置、QCA6490 路径和 Clang | 输出 `PASS: Cupid build script...` |
| 7 | 执行内核构建 | `bash ./build.sh cupid` 返回 0 |
| 8 | 查找 Image、配置文件、模块和 DTB/DTBO | 输出验证通过，文件清单生成 |
| 9 | 打包 QCA6490 与其他内核模块 | 模块存在、只出现一份、debug 数据已剥离且保留模块元数据 |
| 10 | 使用 AnyKernel3 生成 kernel-only Recovery ZIP | `Build Recovery flashable AnyKernel3 ZIP` 成功且 ZIP 自检通过 |
| 11 | 上传内核、Recovery ZIP 与审计产物 | `Upload Cupid GKI build artifacts` 成功 |

## 5. 看到失败时，按这个顺序排查

不要只看 Actions 页面顶部的红色叉号。先进入失败的 job，再展开**第一个失败的 step**；后续步骤可能只是因为前一步失败而被跳过。

### A. runner 磁盘空间不足

典型表现：容量检查或同步中止，提示 free disk 低于 20 GiB。

处理：
1. 不要盲目增加同步并发；并发通常会提高瞬时磁盘占用。
2. 检查 manifest 是否引入不需要的大型 project。
3. 检查是否有重复 checkout、重复产物拷贝或未清理的中间目录。
4. 保留逐 project 同步和磁盘阈值保护；不要为了让任务“继续跑”而移除安全检查。

### B. Repo init / repo sync 失败

检查：
- manifest XML 是否有效；
- project 的 remote、path、revision 是否存在；
- 是否有重复 path；
- linkfile 的源文件是否来自正确 project；
- 是否是上游网络临时错误或 GitHub runner 网络限制。

处理原则：优先修复 manifest 中具体 project/revision 或网络重试策略；不要随意把固定 SHA 改成浮动分支，否则会失去可复现性。

### C. build.sh 权限或入口问题

若日志显示 `Permission denied`，使用：
```bash
bash ./build.sh cupid
```
不要依赖脚本文件本身的 executable bit。

### D. Clang 找不到

工作流会验证固定工具链路径：
```text
kernel_platform/prebuilts-master/clang/host/linux-x86/clang-r416183b/bin/clang
```
若检查失败，先确认 manifest 是否包含对应 clang project，以及同步后的实际路径和 revision；不要直接换成系统自带 clang。

### E. 编译成功，但产物验证失败

编译返回成功不代表预期文件一定在指定位置。当前工作流重点检查：
- GKI Image 输出目录：`out/msm-kernel-cupid/gki_kernel/dist`
- 产品输出目录：`out/target/product/cupid`
- QCA6490 构建中间产物：`out/target/product/cupid/obj/DLKM_OBJ/vendor/qcom/opensource/wlan/qcacld-3.0/.qca6490/qca6490.ko`

应根据实际 `find` 清单修正路径，不要把“某个目录不存在”直接当作内核编译失败。

### F. QCA6490 模块重复或体积异常

之前审计发现 QCA6490 的隐藏构建中间目录包含巨大 DWARF 调试数据，并且通用模块扫描和显式复制可能把同一模块打包两次。

当前流程采取：
1. 通用扫描时 prune `.qca6490` 隐藏中间目录；
2. DTB/DTBO 扫描同样跳过该目录；
3. 从确定的构建路径显式复制一份 `qca6490.ko`；
4. 只对打包副本执行 `llvm-strip --strip-debug`；
5. 检查 `.modinfo` 存在、`.debug_info` 不存在、文件大小确实下降、包内只有一份 QCA6490 模块。

**不要对原始构建目录里的模块执行 strip。** 当前验证仍需以新一轮 Actions 的实际结果为准。

### G. Shell / find / pipefail 导致误报

当前脚本使用 `set -euo pipefail`。这能及时发现错误，但某些管道中前一个程序因后续程序提前退出而收到 SIGPIPE，也可能导致步骤失败。

处理：
- 对需要完整输出的工具，先写入报告文件，再单独 grep；
- find 的复合表达式要正确转义括号，例如 `\\( ... \\)`；
- shell 中的引号、变量展开和 process substitution 修改后，必须重新跑 Actions 验证。

不要为了消除红叉而关闭全局错误检查。

## 6. 如何查看编译结果和下载产物

1. 打开对应 Actions run。
2. 确认 **Build Cupid GKI kernel and external modules** 成功。
3. 确认 **Verify generated kernel outputs** 成功。
4. 确认 **Upload Cupid GKI build artifacts** 成功。
5. 在该 run 页面底部的 **Artifacts** 区域下载 `cupid-gki-build-运行编号`。
6. 解压后先看构建报告、配置文件和文件清单，再判断产物是否完整。

重点文件：
- `build-report.txt`：实际输出路径、内核版本和配置文件发现情况。
- `cupid-kernel-5.10.43-REC.zip`：Recovery 可刷 ZIP。安装时由 AnyKernel3 读取手机当前 boot，仅替换 kernel payload，写入当前活动槽 boot；不改 vendor_boot、dtbo、vbmeta 和 vendor 模块。
- `package-files.txt`：打包文件列表和字节数。
- `configs/`：本次构建使用的 .config 快照。
- `kernel-package/`：Image、模块和 DTB/DTBO。
- `qca6490-sections.txt`：打包版 QCA6490 ELF section 检查结果。

Artifact 当前保留 7 天，重要结果应及时下载并另外保存。重新运行会产生新的 artifact，不要把旧 artifact 当成最新结果。

## 7. 目前已验证与尚未验证的事项

### 已有实际构建记录

- 曾有一次完整 Actions 构建和 artifact 上传成功（历史 run #7）。
- 历史产物中的内核版本标识为 `5.10.43-android12-9-g061410a787bb`，工具链为 Clang 12.0.5。
- 历史构建配置中可见 `CONFIG_GUNYAH_DRIVERS=y` 和 `CONFIG_VIRTIO_FS=y`。
- 历史 artifact 审计发现 QCA6490 模块带有大量调试信息，因此后续加入了仅对打包副本剥离 debug 数据的步骤。

### 必须继续验证

- 最新 QCA6490 去重、strip、ELF 检查步骤是否能在新 run 全部通过。
- QCA6490 模块能否在目标手机当前 vendor/kernel 环境正常加载并稳定运行。
- 内置 Wi-Fi 的 monitor 能力是否实际启用并可稳定工作；仅有驱动或配置项不等于功能通过。
- 外置 USB Wi-Fi 取决于具体芯片、驱动、固件、USB 供电和 Android 用户空间支持，不能承诺“所有网卡通用”。
- Gunyah 配置项存在不等于 DroidSpaces 已在手机上完整运行；还需要设备端组件、设备树、启动链和运行时测试。
- 触控功耗、待机功耗、多任务稳定性、QQ/微信启动速度需要真机基线测试和 A/B 对比。
- 当前构建产物不能仅凭 Actions 绿色就视为可刷机镜像。

## 8. 当前内核版本的重要提醒

本仓库历史构建输出是 Android 12 / Linux 5.10.43 系列。用户曾提出 5.10.226 目标，但**目前没有证据证明本仓库已经构建出 5.10.226**。要升级内核版本，必须先确认目标分支、Android ABI、vendor module ABI、设备树和启动链兼容性，不能只改版本字符串。

## 9. 真机刷写前的安全检查

在以下条件全部完成前，不要刷写：
- 确认 Image、DTB/DTBO、模块和配置与目标固件匹配；
- 确认 boot/vendor_boot/vendor_dlkm 等分区布局和 ramdisk 组成；
- 确认模块 vermagic、符号依赖、签名/加载策略及模块安装位置；
- 准备原厂 boot、vendor_boot 和完整恢复方式；
- 确保有可用 recovery/fastboot 回滚路径；
- 先做静态审计，再制定与当前 ROM 完全匹配的测试方案。

不要只把 GKI Image 单独写入手机。不要把历史 artifact 或尚未验证的新 artifact 直接当作可刷包。

## 10. 每次构建的记录模板

建议每次成功或失败都补充一条记录：

```text
日期：
Actions run URL：
Run number：
Commit SHA：
Manifest SHA / revision：
结果：成功 / 失败
第一个失败步骤：
内核 release：
Clang 版本：
Image 文件名和大小：
QCA6490 模块大小（strip 前/后）：
Artifact 名称：
已验证内容：
未验证内容：
下一步：
```

## 11. 一句话快速操作

以后要重新编译：打开仓库 Actions → 选择 **Cupid GKI kernel build** → Run workflow → 选择 main → Run workflow → 等待结束 → 先检查第一个失败步骤或三个关键成功步骤（Build、Verify、Upload）→ 下载对应 run 的 artifact → 审计报告后再决定下一步。

---


## 12. 2026-12-19 构建流程调整

当前暂停 Monitor raw-TX/注入补丁，构建固定源码里的内核和原始 QCA6490 驱动。已移除未经启动链验证的 Recovery ZIP 生成和 boot/vendor_boot 写入脚本；不再强行修改 boot header version，也不把生成的 boot/vendor_boot 仅凭头部/大小检查作为可刷镜像。当前工作流会生成 kernel-only Recovery ZIP，但尚未完成真机启动验证。ZIP 保留设备当前 boot ramdisk/header，并且只写当前活动槽 boot；不能据此承诺百分之百开机。首次刷入前必须备份原厂 boot，并确保有可用 Recovery/fastboot 回滚路径。
