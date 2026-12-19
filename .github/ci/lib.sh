# shellcheck shell=bash
# Shared helpers for the package scripts. Source, don't run.

# pkg_version <pkgdir>  -> full Debian version from debian/changelog
pkg_version() { (cd "$1" && dpkg-parsechangelog -SVersion); }
pkg_source()  { (cd "$1" && dpkg-parsechangelog -SSource); }
# upstream part: strip epoch and Debian revision
upstream_of() { local v=${1#*:}; echo "${v%-*}"; }

# fetch_tarballs <pkgdir> <destdir> [version]
# Downloads (and repacks/renames as debian/watch says) the upstream tarball
# plus its components. Without a version: the newest one upstream.
fetch_tarballs() {
	local pkgdir=$1 dest=$2 ver=${3:-} i
	mkdir -p "$dest"
	for i in 1 2 3; do
		if [ -n "$ver" ]; then
			(cd "$pkgdir" && uscan --destdir "$dest" --download-version "$ver" --rename) && return 0
		else
			(cd "$pkgdir" && uscan --destdir "$dest" --download --rename) && return 0
		fi
		echo "uscan failed (attempt $i), retrying" >&2; sleep 15
	done
	return 1
}

# prepare_source <pkgdir> <tarballdir> <outdir>  -> prints the unpacked tree
# Unpacks the orig tarball and its components (orig-<comp>) for the version
# in the changelog and copies debian/ into it. Patches are NOT applied.
prepare_source() {
	local pkgdir=$1 tardir out src name up c comp
	tardir=$(realpath "$2"); out=$(realpath -m "$3")
	name=$(pkg_source "$pkgdir"); up=$(upstream_of "$(pkg_version "$pkgdir")")
	src="$out/$name-$up"
	rm -rf "$src"; mkdir -p "$src"
	tar -xf "$(ls "$tardir/${name}_$up".orig.tar.*)" -C "$src" --strip-components=1
	for c in "$tardir/${name}_$up".orig-*.tar.*; do
		[ -e "$c" ] || continue
		comp=${c##*.orig-}; comp=${comp%%.tar.*}
		mkdir -p "$src/$comp"
		tar -xf "$c" -C "$src/$comp" --strip-components=1
	done
	cp -a "$pkgdir/debian" "$src/"
	for c in "$tardir/${name}_$up".orig*.tar.*; do ln -sf "$c" "$out/"; done
	echo "$src"
}
