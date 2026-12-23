# AGENTS.md

## Scope and Principles

- Keep the repository simple, direct, and easy for humans to read and debug.
- Before adding scripts, services, hooks, dependencies or CI jobs, check that they address a demonstrated problem. Prefer the smallest maintainable change; defer speculative automation.
- Prefer distro packages, standard tools, and distro defaults over custom overrides.
- Do not introduce extra image-building frameworks (such as `mkosi`) or macOS workarounds.
- Do not create empty directories, unused abstractions, or speculative scaffolding for future distros/packaging formats.
- Never treat a successful build as proof that hardware works on device.

## Repository Layout

- `build.sh rootfs` and `build.sh image` are the only build stages. CI and local builds must use the same commands.
- Keep the Fedora container, partition sizes and signed source settings in build.env. Read shared kernel arguments and DTB paths only from the installed gaokun3-support package. Never add individual platform or userspace Release downloads here.
- Read only packages/fedora/common.txt followed by packages/fedora/gnome.txt. Group Gaokun3 packages under their own comment, separated by a blank line from distribution packages. Install the official Fedora Workstation environment with `@workstation-product-environment`. Put hardware dependencies in the gaokun3-userspace recipe in gaokun3/packages.
- Install through signed native repositories. Use DNF package and metadata checks. Exclude bootstrap keyrings from images.
- Defer UKI creation until the new ESP and target cmdline exist. Verify the actual installed kernel, runtime files, GDM, gnome-initial-setup, package inventory and UKI. Keep desktop and first-boot policy under board/.

## Coding Style

- Use `#!/usr/bin/env bash` with `set -euo pipefail`.
- Write shell scripts top-to-bottom. Avoid nested helper layers, implicit globals, and heavy abstractions; keep functions limited to cleanup traps when needed.
- Always quote variables and keep scripts clean under `shellcheck`.
- Never copy an entire Android vendor tree into Linux images; separate kernel firmware, sensor configs, and Android-only binaries explicitly.
- Image scripts must operate strictly on new image files and never modify host disks or EFI NVRAM.
- Do not preconfigure user passwords, passwordless `sudo`, display scaling, or input method overrides.

## Maintenance

- Use the packaged `gaokun3/linux` desktop-based kernel through its native packages; do not duplicate kernel source, patches, DTS, or defconfigs here.
- Keep the only image target at fedora and gnome. Keep workflows limited to input selection, standard tool setup, the local CLI, artifacts, and GitHub Release publishing. Do not hard-code previous CI runs or temporary validation fixtures.
- Keep `README.md` and `AGENTS.md` focused on current usage and rules; do not record changelogs, task history, or development logs in them.
- Keep English as the default and update Simplified Chinese counterparts together when changing documented behavior.
