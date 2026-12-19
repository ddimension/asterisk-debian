#!/bin/bash
# Build one package: fetch the upstream tarballs debian/watch names for the
# version in debian/changelog, unpack, check that every patch applies without
# fuzz, build source + binary packages, run lintian (informational).
# Runs inside the image from .github/ci/Dockerfile.
#
#   build-package.sh <pkgdir> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); . "$HERE/lib.sh"
PKG=$(realpath "$1"); OUT=$(realpath -m "$2")
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
VER=$(pkg_version "$PKG"); UP=$(upstream_of "$VER")
# the version uscan knows: without repack suffix and components (+dfsg, +~cs)
UPSTREAM=${UP%%+*}

echo "::group::fetch $UPSTREAM (package $VER)"
fetch_tarballs "$PKG" "$WORK/tarballs" "$UPSTREAM"
echo "::endgroup::"

SRC=$(prepare_source "$PKG" "$WORK/tarballs" "$WORK/src")

echo "::group::patches (fuzz 0)"
(cd "$SRC" && export QUILT_PATCHES=debian/patches QUILT_PATCH_OPTS="--fuzz=0" &&
	quilt push -a -q && quilt pop -a -q)
echo "::endgroup::"

echo "::group::dpkg-buildpackage"
(cd "$SRC" && dpkg-buildpackage -us -uc -sa -j"$(nproc)")
echo "::endgroup::"

mkdir -p "$OUT"
find "$WORK/src" -maxdepth 1 \( -name '*.deb' -o -name '*.ddeb' -o -name '*.dsc' -o -name '*.tar.*' \
	-o -name '*.changes' -o -name '*.buildinfo' \) -exec cp -L {} "$OUT/" \;

echo "::group::lintian (informational)"
lintian --no-tag-display-limit "$OUT"/*.changes || true
echo "::endgroup::"
ls -la "$OUT"
