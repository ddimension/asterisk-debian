# asterisk-debian — guide for Claude

Debian packaging of Asterisk 22 LTS for trixie (github.com/ddimension/asterisk-debian).
`debian/` at the top, CI in `.github/`. Builds become GitHub releases, which
ddimension/debian_repository publishes in its APT repository. Background and
procedures: `README.md`. Everything is English. Commit/push only when asked.

## Rules

- **Versions:** `1:<upstream>+dfsg+~cs<checksum>-0~avN`. A new upstream starts
  at `-0~av1`, a packaging-only change bumps `N` (`dch -v`). Distribution
  `trixie`. A new version on main = a new release = published.
- **Patches** in `debian/patches/` with DEP-3 headers; ours are `99xx`. All
  must apply with **fuzz 0** (CI refuses otherwise). Refresh with
  `QUILT_REFRESH_ARGS="-p ab --no-timestamps --no-index" quilt refresh`.
- **`debian/watch` stays format 4** (trixie's uscan cannot read 5).
- **Upstream updates** arrive as PRs `update/<version>` from check-upstream;
  port broken patches on that branch. Merging is the user's call.
- **Never build `codec_evs`** or add the 3GPP EVS reference library: not
  GPL-compatible, patented, and this repository and its packages are public.
  EVS is pass-through only (`res_format_attr_evs`). See README.
- Packages from here run in production. Keep `Dial` option `V()` (patch
  9996) working; note that Asterisk 22 aborts the start when `pbx_lua` fails
  to load (e.g. a missing Lua module such as `lua-socket`).
- Before pushing CI changes: actionlint and shellcheck (see README).
