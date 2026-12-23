# gaokun-fedora-build

**English** · [简体中文](README.zh-CN.md)

ARM64 Fedora 45 Workstation (GNOME) image builder for Huawei MateBook E Go (Gaokun3 / SC8280XP). Kernel, firmware, board support, sensors and other patched userspace are supplied by [gaokun3/packages](https://github.com/gaokun3/packages); [gaokun3/linux](https://github.com/gaokun3/linux) maintains the kernel source. [gaokun3/firmware](https://github.com/gaokun3/firmware) maintains firmware snapshots. Published manifests retain their original source commits. Images use GPT, systemd-boot, UKI and dracut.

The root filesystem is installed with DNF5 from Fedora’s official `@workstation-product-environment`, plus the Gaokun3 kernel and boot packages required on this device. That keeps the desktop aligned with stock Fedora Workstation and avoids extracting the official Btrfs/GRUB disk image.

## Requirements

Use an ARM64 Linux host or VM. Install the normal host tools:

```bash
sudo apt-get update
sudo apt-get install -y curl git rsync parted dosfstools e2fsprogs zstd python3
```

Fedora rootfs also needs Docker or Podman.

## Build

```bash
sudo ./build.sh rootfs fedora gnome
sudo ./build.sh image fedora gnome
```

`WORKDIR` defaults to `./out`. `CONTAINER_RUNTIME` selects Docker or Podman.

1. `rootfs` checks the public key hash, configures the [signed repository](https://github.com/gaokun3/repo#readme) and installs the Workstation environment through DNF5. It defers UKI creation.
2. `image` copies the root filesystem into a new disk image, configures first boot and the target ESP, sets the device kernel arguments and calls the installed UKI hook. It checks the kernel, sensor data, GDM, gnome-initial-setup, package inventory and UKI. Host disks and EFI NVRAM stay untouched.

The root partition is 16 GiB. A stock Fedora 45 Workstation install is about 6 GiB, which leaves room for later `dnf system-upgrade` downloads.

## Choosing packages

The builder merges the following files in order and keeps the first occurrence of each name. Use one native package or comps name per line. Blank lines and `#` comments are allowed.

| File | What belongs here |
| --- | --- |
| `packages/fedora/common.txt` | Gaokun3 packages and Fedora boot or hardware essentials such as `fprintd`, `dracut` and `systemd-boot-unsigned`. Group the kernel tracking package and `gaokun3-userspace` under `# Gaokun3 packages`. |
| `packages/fedora/gnome.txt` | The official Fedora Workstation environment, `@workstation-product-environment`. |

Package lists live under [packages/fedora](packages/fedora). The kernel tracking package `kernel-gaokun3` pulls in the runtime, firmware and board support. Headers are optional. Fedora also requests `pd-mapper` explicitly so the desktop includes the service. The [userspace metapackage](https://github.com/gaokun3/packages/blob/main/userspace.json) pulls in the matching drivers, libraries and `gaokun3-sensors-config`. Change hardware dependencies there. Regular package updates require only a signed repository update. Rebuild from `rootfs` to include them in a new image.

For new images, `image` reads the DTB path and board arguments from `/usr/share/gaokun3/boot.env`, provided by `gaokun3-support` since 1.0.0-4. If an older build directory lacks this file, rerun `sudo ./build.sh rootfs fedora gnome` before `image`. The builder adds the root UUID, `rw` and Fedora’s `lsm=` argument. On an installed system, edit `/etc/kernel/cmdline` to customize boot arguments. Installing the optional `gaokun3-el2` package adds a side-by-side `[EL2/KVM]` UKI that strips only `arm64.nopauth` for hardware PAC while keeping the default EL1 entry verbatim. Installing the optional `gaokun3-visor` package switches `\EFI\BOOT\BOOTAA64.EFI` to the touch-enabled Visor graphical boot manager while preserving `systemd-boot` for clean restoration on removal.

[build.env](build.env) contains the Fedora container, partition sizes, repository URL, fingerprint and key hash. `board/` holds image-specific policy. Fedora verifies metadata and packages. Generic Fedora `kernel` packages stay excluded so later `dnf` upgrades keep using `kernel-gaokun3`. No network upgrade runs at first boot. Create the user account on the device with GNOME Initial Setup. Images contain no preset password or SSH host keys.

## GitHub Actions and verification

[Build Gaokun3 Image](https://github.com/liyepan/gaokun-fedora-build/actions/workflows/build-image.yml) builds the Fedora 45 GNOME image. Matching input changes on main build the image and publish it to a GitHub Release tagged `vYYYY.MM.DD-<shortsha>`. Pull requests build the same image without publishing. `workflow_dispatch` defaults `publish_release` to true and accepts an optional `release_tag`. Documentation alone does not trigger builds.

Each job verifies SHA256 and tests the compressed stream. Each Actions artifact includes `*.img.zst`, `*.sha256`, `*.manifest.txt` and `*.packages.txt`. A published release splits the compressed image into 1 GiB `*.img.zst.part*` files so every asset stays under GitHub’s 2 GiB limit, and also includes `*.sha256`, `*.manifest.txt` and `*.packages.txt`. The release checksum file keeps the original compressed and raw image hashes and adds a hash for each part. After downloading a release, verify the parts with `sha256sum --ignore-missing -c *.sha256`, reassemble with `cat *.img.zst.part* > <image>.img.zst`, then decompress with `zstd -dk` while retaining the compressed image and run `sha256sum -c *.sha256`. `sha256sum -c` fails when a listed file is missing, so keep `--ignore-missing` until both the compressed and raw images are present. Local outputs are in `out/artifacts/`.

For updates on an existing system, follow the [repository guide](https://github.com/gaokun3/repo#readme). Mount `/boot/efi` and keep a working kernel, modules and UKI. Use `dnf system-upgrade` for later Fedora releases. Before releasing, test boot, fallback, suspend, networking, audio, USB-C, cameras, touch, pen, fingerprint, sensors and VA-API on hardware.
