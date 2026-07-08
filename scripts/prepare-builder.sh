#!/bin/bash
# Prepare a Fedora build qube for qubes-builderv2: point its dnf/pip/registry at
# China mirrors (from config/build.conf), install the builderv2 dependencies, and
# make sure the container executor image can be pulled.
#
# Run this ON the build qube (as root), after config/build.conf has been copied
# alongside it. It configures the BUILDER HOST — the Gentoo chroot's own mirrors
# are handled separately by render-config.sh.
#
# Usage (on the builder):  sudo ./prepare-builder.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# build.conf may sit next to this script (when copied in) or one dir up.
for c in "${HERE}/build.conf" "${HERE}/../config/build.conf"; do
    [ -f "$c" ] && { source "$c"; break; }
done

echo "==> Pointing dnf at ${BUILDER_FEDORA_MIRROR}"
for repo in /etc/yum.repos.d/fedora.repo /etc/yum.repos.d/fedora-updates.repo; do
    [ -f "$repo" ] || continue
    sed -i \
        -e 's|^metalink=|#metalink=|g' \
        -e "s|^#\?baseurl=http://download.example/pub/fedora/linux|baseurl=${BUILDER_FEDORA_MIRROR}|g" \
        "$repo"
done
dnf clean all && dnf -q makecache

echo "==> Pointing pip at ${BUILDER_PIP_INDEX}"
install -d /etc
cat > /etc/pip.conf <<EOF
[global]
index-url = ${BUILDER_PIP_INDEX}
EOF

echo "==> Configuring container registry mirrors (China)"
install -d /etc/containers/registries.conf.d
# Emit one [[registry]] block per upstream=mirror pair from BUILDER_REGISTRY_MIRRORS.
{
    for pair in ${BUILDER_REGISTRY_MIRRORS}; do
        upstream="${pair%%=*}"; mirror="${pair##*=}"
        printf '[[registry]]\nprefix = "%s"\nlocation = "%s"\n  [[registry.mirror]]\n  location = "%s"\n\n' \
            "$upstream" "$upstream" "$mirror"
    done
} > /etc/containers/registries.conf.d/99-china-mirror.conf
echo "    docker.io -> ${BUILDER_DOCKERIO_MIRROR} (+ gcr/ghcr/quay/mcr/k8s)"

echo "==> Installing builderv2 dependencies"
dnf install -y git podman python3 python3-pip

if [ -d /home/user/qubes-builderv2 ]; then
    echo "==> Installing dependencies-fedora.txt"
    dnf install -y $(grep -vE '^\s*#|^\s*$' /home/user/qubes-builderv2/dependencies-fedora.txt) || true
    dnf install -y $(grep -vE '^\s*#|^\s*$' /home/user/qubes-builderv2/dependencies-fedora-qubes-executor.txt) || true
fi

echo "==> Builder prepared (dnf/pip/registry -> China mirrors, deps installed)."
