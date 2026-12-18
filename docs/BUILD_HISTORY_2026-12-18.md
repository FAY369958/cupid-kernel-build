# 2026-12-18 构建过程记录与故障经验

> 本记录补充《BUILD_GUIDE_CN.md》，保留 2026-12-18 从云端构建流程修复到重新启动编译的关键经验。它是可复用的维护记录，不是某一次编译成功的保证。

## 1. 当天工作目标

在不依赖本地电脑持续编译、尽量使用公开仓库 GitHub Actions 免费云端 runner 的前提下，让 Xiaomi 12（cupid / SM8450）内核构建流程可重复、可审计，并把构建报告、配置快照、Image、模块和 DTB/DTBO 统一收集。

## 2. 当天遇到的问题与修复方向

### 2.1 构建脚本权限问题

- 现象：直接执行 `./build.sh cupid` 可能因文件没有 executable bit 报 `Permission denied`。
- 修复：使用 `bash ./build.sh cupid` 调用脚本，不依赖文件权限位。
- 经验：CI 中优先显式指定解释器，避免源码归档或权限位差异造成失败。

### 2.2 Clang 工具链缺失或路径不匹配

- 现象：构建入口找不到 clang。
- 修复方向：把对应版本的 Clang prebuilts 纳入固定 manifest，并在真正编译前检查固定路径的 clang 是否存在且可执行。
- 当前工作流检查路径：
  `kernel_platform/prebuilts-master/clang/host/linux-x86/clang-r416183b/bin/clang`
- 经验：工具链版本和路径应由 manifest 固定；不要悄悄回退到 runner 系统 clang。

### 2.3 产物验证目录判断错误

- 现象：内核编译可能已经完成，但验证步骤从错误目录查找 Image，导致后置验证失败。
- 修复方向：先列出真实输出树，再将验证路径指向实际 GKI dist 目录。
- 当前 Image 搜索目录：
  `out/msm-kernel-cupid/gki_kernel/dist`
- 当前产品输出目录：
  `out/target/product/cupid`
- 经验：区分“编译失败”和“编译成功但产物检查路径错误”。以日志和实际文件清单为准。

### 2.4 QCA6490 模块没有被正确打包

- 现象：QCA6490 模块位于隐藏的构建中间目录 `.qca6490`，普通文件扫描默认可能漏掉隐藏路径；同时显式复制与通用扫描可能产生重复文件。
- 修复方向：
  1. 使用明确的构建产物路径检查 QCA6490 模块确实存在；
  2. 通用模块扫描时 prune 隐藏中间目录；
  3. 单独复制 QCA6490 到 package 的固定位置；
  4. 检查包内同名模块数量必须为 1。
- 经验：隐藏构建目录不能依赖普通打包扫描；对特殊模块使用明确路径和独立断言。

### 2.5 QCA6490 模块文件体积异常巨大

- 现象：此前 artifact 中 QCA6490 模块约 757 MB，检查发现包含大量 DWARF 调试信息和 debug relocation section；这不应被直接理解为运行时 RAM 占用。
- 修复方向：只对 artifact 的发布副本执行固定工具链的 `llvm-strip --strip-debug`，不修改原始构建输出。
- 验证要求：
  - 剥离后文件仍存在且非空；
  - ELF 中保留 `.modinfo`；
  - ELF 中不再存在 `.debug_info`；
  - 剥离后的文件比剥离前小；
  - package 中 QCA6490 只有一份。
- 经验：不能为了减小体积而直接 strip 原始构建目录中的模块；只处理打包副本，并验证模块元数据仍在。

### 2.6 find 表达式、shell 转义与隐藏目录遍历

- 现象：修改 GitHub Actions YAML 中的 shell 命令时，find 的括号转义、变量引用和隐藏目录遍历容易出错；扫描隐藏构建目录还可能引起重复或无效遍历。
- 修复方向：
  - find 复合条件使用正确的转义括号，例如 `\\( ... \\)`；
  - 对 `.qca6490` 中间目录使用 `-prune`；
  - QCA 模块由专门逻辑处理；
  - 修改后必须在 Actions runner 上重新验证。
- 经验：YAML、shell、find 三层语法要分别检查，不能只凭网页编辑器里看起来正确就判断通过。

### 2.7 pipefail 引发的误报

- 现象：启用 `set -euo pipefail` 时，如果把可能提前退出的消费者（例如 grep/head）直接接在输出很长的命令后面，前一个程序可能收到 SIGPIPE，从而使整个管道被判失败。
- 修复方向：先把完整工具输出重定向到报告文件，再对报告文件执行 grep 等检查。
- 经验：保留严格错误检查，不要全局关闭 `pipefail`；调整有问题的管道结构。

## 3. 关键提交记录

以下提交按当天修复过程记录。最终以 GitHub commit 页面显示的内容为准。

| Commit | 目的 |
|---|---|
| `f655356f53af0f6011e18cd29f92f7079b34deac` | 上传 artifact 时包含隐藏文件，并增加 QCA 模块打包检查 |
| `5a8d7cc377b770f263b9901b647f2e8ca7e830e3` | 保存合并后的 .config 快照 |
| `b60981bc7b61c2a8b06280003e37a28685c8f314` | 修正 QCA6490 模块打包路径 |
| `0954cefd011051ea99b4d9d0917bbd36a3eab71d` | QCA6490 打包副本去重并剥离 debug 数据 |
| `00eac74a6e8e02997e514e8cebe968cc39b6d101` | 修正 artifact 打包步骤的 shell 转义 |
| `441ab84e439dd329db5b289d129b0b2d28a34715` | 修正 find 表达式转义 |
| `9ba27661fbf49a9d0cc10fe5964beab575024426` | 避免打包时遍历 QCA 中间符号链接/目录 |
| `ecda24151b0aa21d245eddb09f2bb163c58f6e70` | prune QCA 中间目录并验证模块文件 |
| `e2c71b19ed820b2751ec4f74a9061b230d408bb3` | DTB 扫描时排除 QCA 隐藏中间目录 |
| `576d7c8eb6f1aca8ff73971d883e050835a3db78` | 验证剥离后的 QCA ELF 元数据 |
| `e3defcc82a57e243339f3f1b20db351d03c93a81` | 避免 QCA ELF 检查中的 pipefail 误报 |

## 4. 构建记录与当前状态

### 历史成功记录

- Run #7：<https://github.com/FAY369958/cupid-kernel-build/actions/runs/50265551128>
- 结果：Actions 构建和 artifact 上传成功。
- 该次构建版本标识：`5.10.43-android12-9-g061410a787bb`。
- 该次产物审计发现 QCA6490 模块重复打包且包含大量调试数据，因此后续提交针对打包逻辑进行了修复。
- 注意：Run #7 使用的是较早提交，不能代表后续 QCA 去重和 strip 检查已经通过。

### 2026-12-18 后续验证

- Run #8：<https://github.com/FAY369958/cupid-kernel-build/actions/runs/50286611711>
- Commit：`e3defcc82a57e243339f3f1b20db351d03c93a81`
- 触发方式：workflow_dispatch。
- 在记录本文件时，runner 容量检查、Repo launcher 安装、manifest 初始化、逐项源码同步和构建入口预检均已成功；内核构建步骤仍在运行，Verify 和 Upload 尚未执行。
- 因此，Run #8 的最终构建、QCA strip/ELF 验证和 artifact 上传结果必须等该 run 完成后再记录，不能提前写成成功。

## 5. 以后每次怎么做

1. 打开 <https://github.com/FAY369958/cupid-kernel-build/actions/workflows/cupid-gki-build.yml>。
2. 选择 **Cupid GKI kernel build**。
3. 点击 **Run workflow**，Branch 选择 `main`。
4. 再点击 **Run workflow** 确认。普通 commit 不会自动触发本工作流。
5. 打开新 run，先看第一个失败步骤，不要只看页面顶部总状态。
6. 若源码同步失败，检查 manifest 和具体 project；若构建失败，检查 build 日志；若 Verify 失败，先看实际产物路径和报告；若 Upload 失败，检查 artifact 路径和隐藏文件设置。
7. 成功后从该 run 下载对应编号的 artifact，核对报告、配置、Image、模块和 DTB/DTBO。
8. 把本次 run URL、commit、内核 release、artifact 名称和新增故障经验补充到本文第 4 节或新的日期记录。

## 6. 不能省略的安全边界

- Actions 绿色不等于镜像已经适配手机启动链。
- QCA6490 模块成功编译不等于 monitor 模式已在手机上启用或稳定。
- Gunyah 配置存在不等于 DroidSpaces 真机运行通过。
- 外置 USB Wi-Fi 不是所有芯片通用，必须逐型号确认驱动、固件和用户空间支持。
- 省电、触控、多任务稳定性和应用启动速度必须在手机上做基线与 A/B 测试。
- 不要单独刷写 GKI Image；未经 boot/vendor_boot、DTB/DTBO、模块 ABI 和回滚方案审计，不得把 artifact 当作可刷包。
