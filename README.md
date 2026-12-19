# asterisk-debian

Asterisk **22 LTS** packaged for Debian **trixie**, from the
[asterisk.org releases](https://downloads.asterisk.org/pub/telephony/asterisk/releases/)
(`debian/watch` is limited to `22.x`, no release candidates).

The packaging is Debian's ([salsa pkg-voip-team/asterisk](https://salsa.debian.org/pkg-voip-team/asterisk)),
taken at `1:22.11.0-rc2+dfsg+~cs6.17.60671434-2~2.gbp09f9ef` — the last
Debian upload of the 22 branch; Debian itself has moved on to 24. Debian's
patches (pjproject CVE fixes, AMR, MP3, Opus, …) are kept as they are.
The components `Xamr`, `Xmp3`, `Xopus` and `Xpjproject` are separate orig
tarballs, as in Debian.

Changes against Debian:

- `debian/watch` in format 4, 22.x only
- Maintainer / Vcs point here; `debian/gbp.conf` removed (no gbp branches here)
- `debian/watch`: the pjproject line names `.tar.gz` explicitly
- `debhelper-compat (= 14)` comes from trixie-backports in the build image

## Our patches

| Patch | What | Origin |
|---|---|---|
| `9991-Add-alaw16-pass-through.patch` | G.711 A-law at 16 kHz (`alaw16`) as a format | [traud/asterisk-alaw16](https://github.com/traud/asterisk-alaw16) (public domain) |
| `9992-Add-alaw16-transcoding.patch` | transcoding for `alaw16` in `codec_alaw` | same |
| `9994-Add-gsm-efr-…` | GSM-EFR pass-through and transcoding (`codec_gsm_efr`, via libopencore-amrnb) | [traud/asterisk-gsm-efr](https://github.com/traud/asterisk-gsm-efr) (public domain) |
| `9995-Add-evs-…` | 3GPP EVS format and SDP handling (`res_format_attr_evs`) | [traud/asterisk-evs](https://github.com/traud/asterisk-evs) (public domain) |
| `9996-apps-app_dial-add-sub_caller-hook.patch` | `Dial` option `V(context[^arg…])`: Gosub on the **calling** channel before the bridge, the counterpart to `U()`; `GOSUB_RESULT` as with `U()` | own |
| `9997-pjsip-set-default-tcp-timeout-higher.patch` | pjproject `PJSIP_TLS_KEEP_ALIVE_INTERVAL` 90 → 1800 s (adds a patch to `third-party/pjproject/patches/`) | own |

There is no `9993`; the numbering has a gap since the original series.

### EVS: pass-through only — keep it that way

`codec_evs` is only built when the 3GPP EVS reference library is present. The
build image does **not** have it, so the packages contain only
`res_format_attr_evs.so`: Asterisk negotiates EVS and passes it between two
EVS endpoints, but cannot transcode it. Do not add the library to this
public build: its code (ETSI/3GPP, partly "ITU-T General Public License") is
not GPL-compatible, so a `codec_evs.so` linked against it must not be
distributed with GPL Asterisk, and EVS is patent-encumbered. For VoLTE
interworking AMR-WB is mandatory anyway (3GPP TS 26.114) and is in the
packages.

### Port to 22 (2026-12)

- `9996`: Asterisk 21 removed Macro, so two hunks were rebuilt by hand.
  `OPT_CALLER_GOSUB` was `1 << 46` — the same bit as `OPT_TOPOLOGY_PRESERVE`
  (option `i`), so `V()` also switched topology preservation on and the other
  way round. It is `1 << 47` now.
- `9991`: refreshed (applied with fuzz 1 before).

Tested: build in `debian:trixie`, install, start; `core show codecs` lists
`evs`, `alaw16`, `amr`, `amrwb`, `gsm-efr`; `core show application Dial`
shows `V()`.

## Install

The packages are published in the signed APT repository
[ddimension.github.io/debian_repository](https://ddimension.github.io/debian_repository/)
(set-up instructions there), not here.

## CI

| Workflow | When | Does |
|---|---|---|
| [`build.yml`](.github/workflows/build.yml) | push to `main`, pull request, by hand | builds in `debian:trixie`; on `main` a version without a release becomes release `debian/<version>` (DEP-14 tag) with one asset `asterisk__trixie.tar` (everything the build produced, in a directory of that name) |
| [`check-upstream.yml`](.github/workflows/check-upstream.yml) | daily 04:23 UTC, by hand | newer 22.x upstream? rebase the patches (fuzz 0, refresh where needed) and open a PR `update/<version>`; a patch that does not apply → draft PR `patch-conflict` with the rejects |

[ddimension/debian_repository](https://github.com/ddimension/debian_repository)
picks new releases up (every 30 minutes, or at once when the secret
`DEBIAN_REPOSITORY_TOKEN` — a fine-grained token with *Contents: write* on
debian_repository — is set here) and publishes them.

So the life of a version: upstream release → PR → merge → build + release →
APT repository. A packaging change: bump `-0~avN` with `dch`, push.

### Build locally, as CI does

```sh
docker build -f .github/ci/Dockerfile --build-arg DIST=trixie -t build:trixie .
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/repo" -w /repo \
    build:trixie .github/ci/build-package.sh . out/asterisk__trixie
```

### Port a patch by hand

```sh
. .github/ci/lib.sh
fetch_tarballs . /tmp/tb "$(upstream_of "$(pkg_version .)" | sed 's/+.*//')"
src=$(prepare_source . /tmp/tb /tmp/src) && cd "$src"
export QUILT_PATCHES=debian/patches QUILT_PATCH_OPTS=--fuzz=0 \
       QUILT_REFRESH_ARGS="-p ab --no-timestamps --no-index"
quilt push -a        # stops at the broken patch
quilt push -f        # apply with rejects, fix the *.rej by hand
quilt refresh && quilt push -a
cp debian/patches/<patch> <this repo>/debian/patches/
```
