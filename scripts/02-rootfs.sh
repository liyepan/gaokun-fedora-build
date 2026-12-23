#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../build.env
. "$REPO_DIR/build.env"

DISTRO="${1:-}"
DESKTOP="${2:-}"

if [[ "$DISTRO" != "fedora" || ( "$DESKTOP" != "gnome" && "$DESKTOP" != "kde" && "$DESKTOP" != "minimal" ) ]]; then
  echo "Supported targets: fedora with gnome|kde|minimal (got: '$DISTRO' '$DESKTOP')." >&2
  exit 2
fi

if [[ "$EUID" -ne 0 ]]; then
  echo "Please run as root: sudo ./build.sh rootfs $DISTRO $DESKTOP" >&2
  exit 1
fi

if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "aarch64" ]]; then
  echo "Rootfs build requires an ARM64 Linux host (detected: $(uname -s)/$(uname -m))." >&2
  exit 1
fi

command -v sha256sum >/dev/null 2>&1 || { echo "Missing required tool: sha256sum" >&2; exit 1; }

if [[ -z "${CONTAINER_RUNTIME:-}" ]]; then
  if command -v docker >/dev/null 2>&1; then
    CONTAINER_RUNTIME="docker"
  elif command -v podman >/dev/null 2>&1; then
    CONTAINER_RUNTIME="podman"
  else
    echo "Fedora rootfs build requires docker or podman (set CONTAINER_RUNTIME to override)." >&2
    exit 1
  fi
else
  command -v "$CONTAINER_RUNTIME" >/dev/null 2>&1 || { echo "Missing container runtime: $CONTAINER_RUNTIME" >&2; exit 1; }
fi

UPDATE_KEY="$REPO_DIR/board/repo/gaokun3.asc"
printf '%s  %s\n' "$UPDATE_REPO_KEY_SHA256" "$UPDATE_KEY" | sha256sum -c -
PACKAGES=()
declare -A seen=()
if [[ "$DESKTOP" == "minimal" ]]; then
  PACKAGE_LISTS=("$REPO_DIR/packages/$DISTRO/minimal.txt")
else
  PACKAGE_LISTS=("$REPO_DIR/packages/$DISTRO/common.txt" "$REPO_DIR/packages/$DISTRO/$DESKTOP.txt")
fi
for list in "${PACKAGE_LISTS[@]}"; do
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -n "$line" ]] || continue
    [[ "$line" != -* && "$line" != *[[:space:]]* ]] || { echo "Invalid entry in $list: $line" >&2; exit 1; }
    if [[ -z "${seen[$line]:-}" ]]; then
      PACKAGES+=("$line")
      seen[$line]=1
    fi
  done < "$list"
done
[[ ${#PACKAGES[@]} -gt 0 ]]
echo "==> $DISTRO/$DESKTOP: ${PACKAGES[*]}"

WORKDIR="${WORKDIR:-$REPO_DIR/out}"
mkdir -p "$WORKDIR/cache" "$WORKDIR/rootfs"
WORKDIR="$(cd -- "$WORKDIR" && pwd)"

ROOTFS_DIR="$WORKDIR/rootfs/${DISTRO}-${DESKTOP}"

if [[ -d "$ROOTFS_DIR" ]] && grep -Fq " $ROOTFS_DIR" /proc/mounts; then
  echo "Refusing to wipe rootfs with active mounts: $ROOTFS_DIR" >&2
  exit 1
fi

rm -rf "$ROOTFS_DIR"
mkdir -p "$ROOTFS_DIR"

DNF_CACHE="$WORKDIR/cache/dnf-fedora-${FEDORA_VERSION}"
mkdir -p "$DNF_CACHE"
install -Dm0644 "$UPDATE_KEY" "$ROOTFS_DIR/etc/pki/rpm-gpg/RPM-GPG-KEY-gaokun3"
mkdir -p "$ROOTFS_DIR/etc/yum.repos.d"
cat > "$ROOTFS_DIR/etc/yum.repos.d/gaokun3.repo" <<EOF
[gaokun3]
name=Gaokun3
baseurl=$UPDATE_REPO_URL/rpm/
enabled=1
priority=5
skip_if_unavailable=False
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-gaokun3
EOF
echo "==> Installing Fedora ${FEDORA_VERSION} packages via $CONTAINER_RUNTIME ($FEDORA_CONTAINER, ${#PACKAGES[@]} entries)"
FEDORA_WEAK_DEPS=True
if [[ "$DESKTOP" == "minimal" ]]; then
  FEDORA_WEAK_DEPS=False
fi
"$CONTAINER_RUNTIME" run --rm --privileged -i \
  -v "$ROOTFS_DIR:/target" \
  -v "$DNF_CACHE:/dnf-cache" \
  -v "$ROOTFS_DIR/etc/yum.repos.d/gaokun3.repo:/etc/yum.repos.d/gaokun3.repo:ro" \
  -v "$UPDATE_KEY:/etc/pki/rpm-gpg/RPM-GPG-KEY-gaokun3:ro" \
  -e GAOKUN3_UKI_DEFER=1 \
  -e FEDORA_WEAK_DEPS="$FEDORA_WEAK_DEPS" \
  "$FEDORA_CONTAINER" \
  bash -euo pipefail -s -- "$FEDORA_VERSION" "${PACKAGES[@]}" <<'CONTAINER_EOF'
# Remove container-only language/doc limits before installing a full desktop rootfs.
rm -f /etc/rpm/macros.image-language-conf
dnf5 \
  --installroot=/target \
  --releasever="$1" \
  --use-host-config \
  --setopt=cachedir=/dnf-cache \
  --setopt=keepcache=True \
  --setopt=tsflags= \
  --setopt=group_package_types=mandatory \
  --setopt=install_weak_deps="${FEDORA_WEAK_DEPS}" \
  --exclude=kernel,kernel-core,kernel-modules,kernel-modules-core \
  -y install "${@:2}"
CONTAINER_EOF

rm -f "$ROOTFS_DIR/etc/resolv.conf"
if [[ -f "$ROOTFS_DIR/usr/lib/systemd/system/systemd-resolved.service" ]]; then
  ln -s ../run/systemd/resolve/stub-resolv.conf "$ROOTFS_DIR/etc/resolv.conf"
fi
echo "Rootfs build complete: $ROOTFS_DIR"
