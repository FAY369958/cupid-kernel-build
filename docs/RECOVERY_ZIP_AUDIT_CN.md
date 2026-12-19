# Xiaomi 12（cupid）Recovery ZIP 审计与修复记录

## 当前处理状态

- 本次修复分支：`fix/recovery-zip-no-autobuild`
- 基线提交：`4f6b650953997a9b273eefa36b637402d9c46b17`
- 首次 workflow 修复提交：`a941015f40886b89e4c4841598ed959241554773`
- 安装包静态检查加固提交：`da39ea6f63879dbae86f63f5e28abd07c6d79089`
- **没有启动构建；此分支的提交不会匹配仅限 main 的 push 触发规则。**
- workflow 已改为仅允许 `workflow_dispatch` 手动启动。必须得到用户明确确认后才能手动构建。

## Run #19 原始产物

- Run：`50451537122`
- Artifact：`cupid-gki-build-19`
- Artifact ID：`17295249226`
- Artifact SHA256：`a10400764561b04a3e26e9139890e4eb7fc81b4370782ffd64537050b5dcfdfd`
- Recovery ZIP：`cupid-kernel-5.10.43-REC.zip`
- Recovery ZIP 大小：18,823,630 bytes
- Recovery ZIP SHA256：`237d27d0c9b52d003ec95afc31197bccb97a0c5abfa3592d491259d338dbd9cc`

原始 Artifact 和内层 Recovery ZIP 均通过 ZIP CRC 完整性检查，内层包含 Image、AnyKernel3 核心、magiskboot、update-binary 和 LICENSE，关键可执行文件权限也保留正确。

## 已确认的原始安装失败原因

Run #19 内层 ZIP 的 `anykernel.sh` 实际内容使用了小写变量：

```sh
block=/dev/block/by-name/boot;
is_slot_device=1;
ramdisk_compression=auto;
patch_vbmeta_flag=0;
```

固定版本 AnyKernel3（`41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`）的 `tools/ak3-core.sh` 读取的是大写变量 `BLOCK`、`IS_SLOT_DEVICE`、`RAMDISK_COMPRESSION`、`PATCH_VBMETA_FLAG`。小写变量不会配置 AnyKernel3 的目标分区，最终触发分区识别失败。

## 基于 Run #19 现有内核的本地修正版

在不编译内核、不运行 GitHub Actions 的前提下，已从 Run #19 Artifact 中取出原 Recovery ZIP，只修正 `anykernel.sh` 的 AnyKernel3 配置并重新打包：

- 文件：`cupid-kernel-5.10.43-REC-FIXED-SLOTGUARD.zip`
- SHA256：`afb045e6fc52431d503d3b39d264519e13468607940a7f3f0d387063037e210e`
- ZIP CRC、脚本语法、必需文件、可执行权限、Image 字节一致性检查均通过。
- 内核 Image 与 Run #19 原包完全一致，没有重新编译或修改。
- 该修正版只解决安装脚本的分区识别配置，不代表真机 ABI 和启动兼容性已验证。


本地修正版另加入 fail-closed 检查：AnyKernel3 完成槽位和分区解析后，必须确认 `SLOT` 是 `_a` 或 `_b`，且解析出的目标路径以 `/boot_a` 或 `/boot_b` 结尾；否则在写入前中止。该保护已加入构建脚本模板。

## 本次修复设计

新安装脚本采用：

```sh
BLOCK=boot;
IS_SLOT_DEVICE=1;
SLOT_SELECT=active;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=0;
```

选择 `BLOCK=boot` 而不是硬编码某一个 by-name 目录，让 AnyKernel3 按自身实现依次查找设备实际存在的 by-name 路径；再根据 Recovery 当前读取到的活动槽位追加 `_a` 或 `_b`。找不到活动槽位时 AnyKernel3 应中止，而不是猜测目标。

脚本只调用：

```sh
split_boot;
flash_boot;
```

不调用 `flash_generic` 或 `write_boot`，也不包含独立的 vendor_boot、dtbo、vbmeta 或模块写入步骤。其设计目标是保留手机当前 boot 中的 ramdisk、头部信息及其他原有组件，只替换内核 payload，并只写当前活动 boot 槽位。

## 新增自动检查

构建阶段（尚未执行）会检查：

1. AnyKernel3 的固定 commit 与必要文件存在；
2. update-binary、ak3-core.sh、magiskboot、busybox 等文件具有可执行权限；
3. `anykernel.sh` 语法可解析，配置变量大小写和活动槽位策略准确；
4. 安装脚本没有误调用其他分区写入方法；
5. ZIP 解压后必需文件齐全，实际 ZIP 内的可执行权限仍然存在；
6. 解压后的 Image 与待打包 Image 完全一致；
7. ZIP CRC 检查通过；
8. 内层 ZIP 仅包含内核 payload，不含可被脚本安装的模块文件。

## 仍未完成的真机兼容性验证

Run #19 的报告记录：

- Kernel release：`5.10.43-android12-9-g061410a787bb`
- 本次构建 QCA6490 模块 vermagic：`5.10.43-gki-g21035f5aafbb`
- 原报告因此标记 `ABI_IDENTIFIER_RESULT=REVIEW_REQUIRED`。

Recovery ZIP 不包含这个新编译的 qca6490.ko，也不会替换手机上的 vendor 模块。但这不等于已经证明新内核与手机现有 vendor 模块完全兼容。必须把手机当前正在使用的原版 QCA6490 模块（以及必要的模块版本/CRC 信息）与新内核的 Module.symvers 做比对，完成 ABI 审核后，才能进一步评估真机刷写风险。

因此，**ZIP 结构修复通过不等于真机启动已验证，更不能保证绝对不会出错**。在 ABI 审核和回滚准备完成前，不要把 Run #19 原 ZIP 或尚未构建的新 ZIP 当作已验证可刷包。

补充的离线 ABI 检查：从 Run #19 Artifact 提取的 QCA6490 模块包含 507 条 `__versions` 符号版本记录；逐条与该构建的 `msm-kernel-cupid/dist/Module.symvers` 比对，507 条均找到且 CRC 一致。这证明该次构建生成的 QCA 模块与该构建的符号表一致，但**不能替代与手机当前 vendor 分区原版 qca6490.ko 的比较**。同时，Artifact 报告中的 QCA 模块 vermagic 与内核 Image release 字符串仍不同，因此仍保留 REVIEW_REQUIRED，不得据此宣称手机现有模块可直接加载。


## Run #20

- Run ID：`50456834258`
- 触发方式：`push`
- 对应提交：`4f6b650953997a9b273eefa36b637402d9c46b17`
- 最终状态：`cancelled`

此事件暴露出旧 workflow 的 push 自动触发设置。修复分支已移除 push 触发，只保留手动触发；后续任何构建必须先取得用户明确确认。
