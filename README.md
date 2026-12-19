# Xiaomi 12 (cupid) kernel cloud-build workspace

本仓库用于 Xiaomi 12（`cupid` / SM8450）内核源码固定、GitHub Actions 云端构建和产物审计。

## 快速开始

1. 打开 [GitHub Actions](https://github.com/FAY369958/cupid-kernel-build/actions/workflows/cupid-gki-build.yml)。
2. 选择 **Cupid GKI kernel build**。
3. 点击 **Run workflow**，Branch 选择 `main`。
4. 等待 Build、Verify、Upload 三个关键步骤完成。
5. 从本次 run 页面下载对应 artifact，先审计报告和配置，再考虑后续测试。

本 workflow 由 `workflow_dispatch` 手动触发；普通提交不会自动开始编译。

## 文档

- [中文完整操作手册：从源码同步到编译、报错排查和产物审计](docs/BUILD_GUIDE_CN.md)
- [2026-12-18 构建过程、故障修复记录与复用步骤](docs/BUILD_HISTORY_2026-12-18.md)
- [固定版本 Repo manifest](manifest/pinned-default.xml)
- [GitHub Actions 构建流程](.github/workflows/cupid-gki-build.yml)
- [Recovery ZIP 审计与修复记录](docs/RECOVERY_ZIP_AUDIT_CN.md)

## 当前状态与重要限制

- 2026-12-19：工作流已加入 Recovery 可刷 ZIP 生成步骤，使用 AnyKernel3 在刷入时读取设备当前 boot 镜像，只替换 kernel payload。
- ZIP 仅写入当前活动槽的 `boot` 分区；保留设备现有 boot ramdisk/header，不写入 `vendor_boot`、`dtbo`、`vbmeta` 或 vendor 模块分区。
- ZIP 构建会检查 Image.lz4 解压结果、Image 大小、AnyKernel3 安装器文件及 ZIP 完整性。Actions 生成 ZIP 不等于真机启动已验证；首次刷入前仍须保留原厂 boot 回滚方案。
- 工作流不再强行把 `BOOT_IMAGE_HEADER_VERSION` 从 3 改成 4，也不再凭 magic/header/分区大小伪造 boot/vendor_boot。

- 目标：Xiaomi 12 / Qualcomm Snapdragon 8 Gen 1 / `cupid`。
- 当前源码路线：Android 12 / Linux 5.10。
- 历史成功构建的版本标识为 `5.10.43-android12-9-g061410a787bb`；尚不能宣称已升级到 5.10.226。
- 历史构建配置中存在 Gunyah 相关配置项，但这不等于 DroidSpaces 已经通过真机运行验证。
- QCA6490 模块成功编译不等于 monitor 功能已在手机上启用或稳定运行。
- 外置 USB Wi-Fi 支持取决于具体芯片、驱动、固件和 Android 用户空间环境。
- 功耗、触控、多任务稳定性和应用启动速度都需要真机测试对比。
- Actions 绿色只代表工作流中的构建和检查通过，不自动证明镜像可刷写。

**不要单独刷写 GKI Image。** 在确认 boot/vendor_boot 布局、DTB/DTBO、模块 ABI、签名策略和恢复回滚方案前，不要把构建产物当成可刷包。
