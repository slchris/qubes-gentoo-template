#!/bin/bash
# Package the overlay + rendered portage config on the dev box and copy them into
# the build qube — the build machine can't reach GitHub, so nothing is git-cloned
# there. Mirrors the qubes-salt-config deploy flow.
#
# Steps:
#   1. verify the overlay's HEAD commit GPG signature (trust established HERE, on
#      the machine that has the signing key — the chroot just unpacks the result)
#   2. tar the overlay
#   3. render portage-config templates with build.conf values
#   4. hand both to the build qube (scp over the remote-debug tunnel, or a path
#      you pass), where distribution.sh's OVERLAY_SOURCE=local picks them up
#
# Usage:
#   ./scripts/deploy-to-builder.sh <overlay-git-dir> [ssh-target]
#   e.g. ./scripts/deploy-to-builder.sh ~/git/slchris/qubes-gentoo user@10.42.0.1:2333
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../config/build.conf
source "${ROOT}/config/build.conf"

OVERLAY_DIR="${1:?usage: deploy-to-builder.sh <overlay-git-dir> [ssh-target]}"
SSH_TARGET="${2:-}"

OUT="${ROOT}/build-artifacts"
mkdir -p "${OUT}"
TARBALL="${OUT}/qubes-gentoo-overlay.tar.gz"

# 1) Verify the overlay commit signature (unless disabled).
if [ "${VERIFY_OVERLAY_SIG}" = "1" ]; then
    echo "==> Verifying overlay HEAD commit signature (${OVERLAY_SIGNING_FPR})"
    sig_status="$(git -C "${OVERLAY_DIR}" log -1 --format='%G? %GK' 2>/dev/null || echo '?')"
    good="${sig_status%% *}"
    keyid="${sig_status##* }"
    if [ "${good}" != "G" ] && [ "${good}" != "U" ]; then
        echo "ERROR: overlay HEAD is not GPG-signed by a trusted key (status=${good})."
        echo "       Sign your overlay commits: git -C ${OVERLAY_DIR} commit -S ..."
        echo "       Or set VERIFY_OVERLAY_SIG=0 to skip (not recommended)."
        exit 1
    fi
    echo "    OK — signed (status=${good}, key=${keyid})"
else
    echo "==> Skipping overlay signature verification (VERIFY_OVERLAY_SIG=0)"
fi

# 2) Package the overlay (exclude .git — the chroot doesn't need history).
echo "==> Packaging overlay -> ${TARBALL}"
tar -czf "${TARBALL}" -C "$(dirname "${OVERLAY_DIR}")" \
    --exclude='.git' "$(basename "${OVERLAY_DIR}")"
echo "    $(wc -c < "${TARBALL}") bytes"

# 3) Render portage config.
echo "==> Rendering portage config"
"${ROOT}/scripts/render-config.sh" "${OUT}/portage-config" >/dev/null
echo "    ${OUT}/portage-config/{make.conf,repos.conf,binrepos.conf}"

# 4) Hand off.
if [ -n "${SSH_TARGET}" ]; then
    # SSH_TARGET may be user@host:port (remote-debug tunnel). Split the port.
    host="${SSH_TARGET%:*}"; port="${SSH_TARGET##*:}"
    [ "${port}" = "${SSH_TARGET}" ] && port=22
    echo "==> Copying to ${host} (port ${port}) : ${OVERLAY_TARBALL}"
    scp -P "${port}" "${TARBALL}" "${host}:${OVERLAY_TARBALL}"
    scp -P "${port}" -r "${OUT}/portage-config" "${host}:/tmp/qubes-gentoo-portage-config"
    echo "==> Done. On the builder, run the build with OVERLAY_SOURCE=local."
else
    echo "==> No ssh-target given; artifacts left in ${OUT}/"
    echo "    Copy ${TARBALL} to the builder as ${OVERLAY_TARBALL}"
    echo "    and ${OUT}/portage-config/ into the chroot's /etc/portage/."
fi
