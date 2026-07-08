#!/bin/bash
# Render portage-config/*.in templates into final config files, substituting the
# @VAR@ placeholders with values from config/build.conf (env overrides win).
#
# Usage:
#   ./scripts/render-config.sh [OUTPUT_DIR]
# Default OUTPUT_DIR is ./portage-config/rendered/ ; point it at a chroot's
# /etc/portage during a build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../config/build.conf
source "${ROOT}/config/build.conf"

OUT="${1:-${ROOT}/portage-config/rendered}"
IN="${ROOT}/portage-config"

# Every placeholder we substitute. Add here if build.conf grows.
render() {
    sed \
        -e "s|@GENTOO_MIRROR@|${GENTOO_MIRROR}|g" \
        -e "s|@PORTAGE_RSYNC_URI@|${PORTAGE_RSYNC_URI}|g" \
        -e "s|@BINHOST_URI@|${BINHOST_URI}|g" \
        -e "s|@STAGE3_MIRROR@|${STAGE3_MIRROR}|g" \
        -e "s|@GENTOO_PROFILE@|${GENTOO_PROFILE}|g" \
        "$1"
}

echo "==> Rendering portage config into ${OUT}"
mkdir -p "${OUT}/repos.conf" "${OUT}/binrepos.conf"

render "${IN}/make.conf.in"                          > "${OUT}/make.conf"
render "${IN}/repos.conf/gentoo.conf.in"             > "${OUT}/repos.conf/gentoo.conf"
render "${IN}/binrepos.conf/gentoobinhost.conf.in"   > "${OUT}/binrepos.conf/gentoobinhost.conf"

echo "    make.conf         GENTOO_MIRRORS=${GENTOO_MIRROR}"
echo "    repos.conf        sync-uri=${PORTAGE_RSYNC_URI}"
echo "    binrepos.conf     sync-uri=${BINHOST_URI}"
echo "==> Done. Copy ${OUT}/* into the chroot's /etc/portage/ during the build."
