# Xiaomi 12 (cupid) kernel cloud-build workspace

This private repository stores the pinned source manifest and GitHub Actions
configuration for preparing a cloud build of the Xiaomi 12 (cupid) kernel.

## Current status

- Device target: Xiaomi 12 / Qualcomm Snapdragon 8 Gen 1 / `cupid`
- Kernel source line: Android 12 / Linux 5.10
- Source manifest: [`manifest/pinned-default.xml`](manifest/pinned-default.xml)
- Manifest contains 31 pinned projects and 28 linkfiles.
- The initial workflow is a **manual preflight only**. It validates the manifest
  and reports runner resources. It does not sync source trees, compile, or
  produce flashable images.

## Run the preflight

1. Open the repository's **Actions** tab.
2. Select **Cupid kernel build preflight**.
3. Select **Run workflow** on the `main` branch.

The workflow is configured with `workflow_dispatch` only, so ordinary commits
do not start a job.

## Important build limitation

The previous local source workspace occupied roughly 59 GB. A standard hosted
runner may not have enough free disk space for a complete source checkout,
toolchains, and build outputs. The preflight reports available resources but
does not attempt a full sync or build.

A successful kernel compilation would not by itself prove that a generated
`boot.img` or `vendor_boot.img` is suitable for flashing. Device-specific
ramdisk, boot image layout, module compatibility, and recovery/rollback
procedures must be verified separately before any image is considered
flash-ready.

## Safety

No workflow in this repository automatically flashes a device or modifies
another repository.
