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
    # NOTE: the fedora `docker` pkg resolves to moby-engine and CONFLICTS with
    # podman-docker — skip it (builderv2 uses podman, not the docker daemon).
    dnf install -y acl $(grep -vE '^\s*#|^\s*$|^docker$' /home/user/qubes-builderv2/dependencies-fedora.txt) || true
    dnf install -y $(grep -vE '^\s*#|^\s*$' /home/user/qubes-builderv2/dependencies-fedora-qubes-executor.txt) || true
fi

echo "==> Persisting podman rootful-socket access for the unprivileged user"
# The Gentoo template build mounts /dev inside a PRIVILEGED container for the
# chroot, which ROOTLESS podman can't do — so builderv2 must talk to the ROOTFUL
# podman API socket. Two things block the unprivileged `user` after every AppVM
# reboot (root fs + /run reset), so persist both IN THE TEMPLATE:
#   1. /run/podman is 0700 root and the socket is root/root — grant `user` an ACL
#      to traverse the dir and rw the socket, re-applied on every socket (re)start.
#   2. builderv2's copy_in/out shell out to a bare `podman cp` that defaults to the
#      rootless store; point the CLI at the same rootful socket via CONTAINER_HOST.
systemctl enable podman.socket || true
mkdir -p /etc/systemd/system/podman.socket.d
cat > /etc/systemd/system/podman.socket.d/10-acl-user.conf <<'EOF'
[Socket]
ExecStartPost=-/usr/bin/setfacl -m u:user:x /run/podman
ExecStartPost=-/usr/bin/setfacl -m u:user:rw /run/podman/podman.sock
EOF
cat > /etc/profile.d/99-container-host.sh <<'EOF'
export CONTAINER_HOST="unix:///run/podman/podman.sock"
EOF
chmod 0644 /etc/profile.d/99-container-host.sh

echo "==> Setting SELinux to permissive (chroot overlay on the private volume"
echo "    otherwise trips 'cannot apply additional memory protection')"
sed -i 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config 2>/dev/null || true

echo "==> Builder prepared (dnf/pip/registry -> China mirrors, deps + podman socket + SELinux)."
