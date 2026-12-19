#!/bin/bash
# Look for a newer upstream release of one package (debian/watch) and, if
# there is one, move the package onto it in the working tree:
#   - new debian/changelog entry  <epoch>:<upstream>-0~av1
#   - every patch is pushed with fuzz 0; a patch that only applies with
#     offset/fuzz is refreshed in place ("rebased")
#   - a patch that does not apply at all stops it: result "conflict", the
#     changelog entry stays, the rejects go into the report
# Runs inside the image from .github/ci/Dockerfile.
#
#   check-upstream.sh <pkgdir> <dist> <resultdir>
# Writes <resultdir>/result.env (STATUS=current|updated|conflict, VERSION,
# UPSTREAM, PATCH) and <resultdir>/report.md.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); . "$HERE/lib.sh"
PKG=$(realpath "$1"); DIST=$2; RES=$(realpath -m "$3")
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
mkdir -p "$RES" "$WORK/dehs"
NAME=$(pkg_source "$PKG"); OLD=$(pkg_version "$PKG")

# uscan clones the git components even to only compare versions: retry on
# network errors, give up (failing the job) when it never answers
for i in 1 2 3; do
	dehs=$(cd "$PKG" && uscan --dehs --report-status --destdir "$WORK/dehs" 2>"$WORK/uscan.log" || true)
	status=$(sed -n 's:.*<status>\(.*\)</status>.*:\1:p' <<<"$dehs")
	[ -n "$status" ] && break
	echo "uscan gave no answer (attempt $i):" >&2; grep -E 'error|warn' "$WORK/uscan.log" >&2 || true
	[ $i = 3 ] && exit 1
	sleep 15
done
newup=$(sed -n 's:.*<upstream-version>\(.*\)</upstream-version>.*:\1:p' <<<"$dehs" | head -1)
if [ "$status" != "newer package available" ]; then
	printf 'STATUS=current\nVERSION=%s\n' "$OLD" > "$RES/result.env"
	echo "$NAME: up to date ($OLD, upstream ${newup:-?}: ${status:-no answer})"
	exit 0
fi

# download the newest, uscan names the result <name>_<up>.orig.tar.*
fetch_tarballs "$PKG" "$WORK/tarballs"
orig=$(cd "$WORK/tarballs" && ls "${NAME}"_*.orig.tar.* | sort -V | tail -1)
UP=${orig#"${NAME}_"}; UP=${UP%.orig.tar.*}
case $OLD in *:*) EPOCH=${OLD%%:*}: ;; *) EPOCH= ;; esac
NEW="${EPOCH}${UP}-0~av1"
echo "$NAME: $OLD -> $NEW"

(cd "$PKG" && DEBFULLNAME="${DEBFULLNAME:-ddimension CI}" \
	DEBEMAIL="${DEBEMAIL:-41898282+github-actions[bot]@users.noreply.github.com}" \
	dch -v "$NEW" -D "$DIST" --force-distribution "New upstream release ${UP%%+*}.")

SRC=$(prepare_source "$PKG" "$WORK/tarballs" "$WORK/src")
export QUILT_PATCHES=debian/patches QUILT_REFRESH_ARGS="-p ab --no-timestamps --no-index"
refreshed=() failed=
cd "$SRC"
while [ -n "$(QUILT_PATCHES=debian/patches quilt next 2>/dev/null)" ]; do
	p=$(basename "$(quilt next)")
	if QUILT_PATCH_OPTS="--fuzz=0" quilt push -q >"$WORK/push.log" 2>&1; then
		# offsets are harmless but get refreshed too, so the next rebase starts clean
		if grep -q 'offset' "$WORK/push.log"; then quilt refresh -q; refreshed+=("$p"); fi
		continue
	fi
	if QUILT_PATCH_OPTS="--fuzz=2" quilt push -q >"$WORK/push.log" 2>&1; then
		quilt refresh -q; refreshed+=("$p (fuzz)"); continue
	fi
	failed=$p
	quilt push -f -q >"$WORK/push.log" 2>&1 || true
	break
done

for p in "${refreshed[@]%% (fuzz)}"; do cp "debian/patches/$p" "$PKG/debian/patches/$p"; done

{
	echo "## $NAME $OLD → $NEW"
	echo
	echo "Upstream: \`${UP%%+*}\` (debian/watch), target: \`$DIST\`."
	echo
	if [ ${#refreshed[@]} -gt 0 ]; then
		echo "Refreshed patches (applied with offset/fuzz, now rebased):"
		printf -- '- `%s`\n' "${refreshed[@]}"; echo
	fi
	if [ -n "$failed" ]; then
		echo "### ❌ \`$failed\` does not apply"
		echo
		echo "The changelog entry is in this branch, the patch has to be ported by hand:"
		echo
		echo '```'
		echo "cd <unpacked source> && QUILT_PATCHES=debian/patches quilt push -a   # stops at $failed"
		echo '```'
		echo
		echo '<details><summary>quilt output and rejects</summary>'
		echo; echo '```diff'
		cat "$WORK/push.log"
		find . -name '*.rej' -exec sh -c 'echo "--- $1"; cat "$1"' _ {} \;
		echo '```'; echo '</details>'
	else
		echo "✅ All patches apply without fuzz."
	fi
} > "$RES/report.md"

if [ -n "$failed" ]; then
	printf 'STATUS=conflict\nVERSION=%s\nUPSTREAM=%s\nPATCH=%s\n' "$NEW" "${UP%%+*}" "$failed" > "$RES/result.env"
else
	printf 'STATUS=updated\nVERSION=%s\nUPSTREAM=%s\n' "$NEW" "${UP%%+*}" > "$RES/result.env"
fi
cat "$RES/result.env"
