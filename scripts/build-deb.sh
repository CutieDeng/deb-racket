#!/usr/bin/env bash
set -euo pipefail

# GENERATED DEB PACKAGING METADATA - DO NOT EDIT IN deb-racket.
# Generated entrypoint: build-deb.sh

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
source "$SCRIPT_DIR/deb-common.sh"

usage() {
  cat <<'USAGE'
Usage: scripts/build-deb.sh --artifact-dir PATH --work-dir PATH --deb-system SYSTEM --deb-release RELEASE --deb-arch ARCH [options]

Build a binary .deb from a stable source archive. All mutable paths are named.

Options:
  --source-archive PATH  Local source archive to copy into the build work dir.
  --source-url URL       Source archive URL. Defaults to the generated release URL.
  --artifact-dir PATH    Directory that receives the final .deb.
  --work-dir PATH        Build work directory.
  --deb-system SYSTEM    debian12, ubuntu2204, or ubuntu2404.
  --deb-release RELEASE  Package revision base, for example 1. The system suffix is appended separately.
  --cache-mode MODE      postinstall or cached. Defaults to cached.
  --prefix PATH          Install prefix inside the package. Defaults to generated /usr.
  --deb-arch ARCH        amd64, x86_64, x64, arm64, or aarch64.
  --jobs N               Parallel jobs passed to make.
  --reuse-build          Package from the source tree an earlier run left in
                         the same --work-dir: keeps the compiled tree, so
                         configure and make find their outputs; only the
                         install root is rebuilt.
  --dry-run              Print checks and commands without writing outputs.
USAGE
}

DRY_RUN=0
REUSE_BUILD=0
SOURCE_ARCHIVE=
SOURCE_URL="$DEFAULT_SOURCE_URL"
SOURCE_URL_EXPLICIT=0
ARTIFACT_DIR=
WORK_DIR=
DEB_SYSTEM=
DEB_RELEASE=
DEB_ARCH=
JOBS=1
PREFIX="$DEFAULT_PREFIX"
CACHE_MODE="$DEFAULT_CACHE_MODE"

while [ $# -gt 0 ]; do
  case "$1" in
    --source-archive) [ $# -ge 2 ] || usage_error "missing value for --source-archive"; SOURCE_ARCHIVE="$2"; shift 2 ;;
    --source-url) [ $# -ge 2 ] || usage_error "missing value for --source-url"; SOURCE_URL="$2"; SOURCE_URL_EXPLICIT=1; shift 2 ;;
    --artifact-dir) [ $# -ge 2 ] || usage_error "missing value for --artifact-dir"; ARTIFACT_DIR="$2"; shift 2 ;;
    --work-dir) [ $# -ge 2 ] || usage_error "missing value for --work-dir"; WORK_DIR="$2"; shift 2 ;;
    --deb-system) [ $# -ge 2 ] || usage_error "missing value for --deb-system"; DEB_SYSTEM="$2"; shift 2 ;;
    --deb-release) [ $# -ge 2 ] || usage_error "missing value for --deb-release"; DEB_RELEASE="$2"; shift 2 ;;
    --cache-mode) [ $# -ge 2 ] || usage_error "missing value for --cache-mode"; CACHE_MODE="$2"; shift 2 ;;
    --prefix) [ $# -ge 2 ] || usage_error "missing value for --prefix"; PREFIX="$2"; shift 2 ;;
    --deb-arch) [ $# -ge 2 ] || usage_error "missing value for --deb-arch"; DEB_ARCH="$2"; shift 2 ;;
    --jobs) [ $# -ge 2 ] || usage_error "missing value for --jobs"; JOBS="$2"; shift 2 ;;
    --reuse-build) REUSE_BUILD=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --help) usage; exit 0 ;;
    *) usage_error "unknown option: $1" ;;
  esac
done

REPO_ROOT=$(repo_root_from_script)
require_repo_root "$REPO_ROOT"
[ -n "$ARTIFACT_DIR" ] || usage_error "--artifact-dir is required"
[ -n "$WORK_DIR" ] || usage_error "--work-dir is required"
[ -n "$DEB_SYSTEM" ] || usage_error "--deb-system is required"
[ -n "$DEB_RELEASE" ] || usage_error "--deb-release is required"
[ -n "$DEB_ARCH" ] || usage_error "--deb-arch is required"
validate_deb_system "$DEB_SYSTEM"
validate_deb_release "$DEB_RELEASE"
validate_cache_mode "$CACHE_MODE"
NORMALIZED_ARCH=$(normalize_arch "$DEB_ARCH")
PACKAGE_NAME=$(package_name_for_cache_mode "$CACHE_MODE")
if [ -n "$SOURCE_ARCHIVE" ] && [ "$SOURCE_URL_EXPLICIT" = 1 ]; then
  usage_error "use either --source-archive or --source-url, not both"
fi

maybe_require_exe "$DRY_RUN" tar
maybe_require_exe "$DRY_RUN" make
maybe_require_exe "$DRY_RUN" dpkg-deb

SOURCE_WORK="$WORK_DIR/source"
SOURCE_PATH="$SOURCE_WORK/$SOURCE_ARCHIVE_NAME"
EXTRACT_ROOT="$WORK_DIR/source-tree"
STAGE_ROOT="$WORK_DIR/deb-root"
DEBIAN_DIR="$STAGE_ROOT/DEBIAN"
DEB_NAME=$(deb_name_for_arch "$NORMALIZED_ARCH" "$DEB_RELEASE" "$DEB_SYSTEM" "$CACHE_MODE")
DEB_VERSION=$(deb_package_version "$DEB_RELEASE" "$DEB_SYSTEM" "$CACHE_MODE")

printf 'Repository root: %s\n' "$REPO_ROOT"
printf 'DEB system: %s\n' "$DEB_SYSTEM"
printf 'DEB release: %s\n' "$DEB_RELEASE"
printf 'DEB version: %s\n' "$DEB_VERSION"
printf 'DEB cache mode: %s\n' "$CACHE_MODE"
printf 'DEB package name: %s\n' "$PACKAGE_NAME"
printf 'Source archive: %s\n' "${SOURCE_ARCHIVE:-$SOURCE_URL}"
printf 'DEB output: %s\n' "$ARTIFACT_DIR/$DEB_NAME"

# --reuse-build: the earlier build records its settings here and a reuse
# must match them, so a tree built for another prefix, system, arch or
# source is never packaged
REUSE_STAMP="$WORK_DIR/reuse-build.settings"
REUSE_SETTINGS="system=$DEB_SYSTEM release=$DEB_RELEASE arch=$NORMALIZED_ARCH prefix=$PREFIX source=$(basename "$SOURCE_PATH")"
if [ "$DRY_RUN" = 0 ]; then
  if [ "$REUSE_BUILD" = 1 ]; then
    [ -f "$REUSE_STAMP" ] || usage_error "--reuse-build needs an earlier successful build in $WORK_DIR"
    [ "$(cat "$REUSE_STAMP")" = "$REUSE_SETTINGS" ] || usage_error "--reuse-build settings differ from the earlier build: $(cat "$REUSE_STAMP") vs $REUSE_SETTINGS"
    [ -d "$EXTRACT_ROOT" ] || usage_error "--reuse-build needs the source tree of an earlier build in $WORK_DIR"
  else
    rm -f "$REUSE_STAMP"
    reset_output_dir 0 "$SOURCE_WORK"
    reset_output_dir 0 "$EXTRACT_ROOT"
  fi
  reset_output_dir 0 "$STAGE_ROOT"
fi
if [ "$REUSE_BUILD" = 0 ]; then
  prepare_source_archive "$DRY_RUN" "$SOURCE_ARCHIVE" "$SOURCE_URL" "$SOURCE_PATH"
fi

if [ "$DRY_RUN" = 1 ]; then
  printf 'Would extract source archive into: %s\n' "$EXTRACT_ROOT"
  printf 'Would build install root: %s\n' "$STAGE_ROOT"
  printf 'Would write Debian control metadata: %s\n' "$DEBIAN_DIR/control"
  printf 'Would configure cache mode: %s\n' "$CACHE_MODE"
  printf 'Would build DEB artifact: %s\n' "$ARTIFACT_DIR/$DEB_NAME"
  exit 0
fi

if [ "$REUSE_BUILD" = 0 ]; then
  tar -xzf "$SOURCE_PATH" -C "$EXTRACT_ROOT"
fi
mapfile -t source_dirs < <(find "$EXTRACT_ROOT" -mindepth 1 -maxdepth 1 -type d | sort)
if [ "${#source_dirs[@]}" -ne 1 ]; then
  printf 'Expected exactly one extracted source directory, got %s\n' "${#source_dirs[@]}" >&2
  printf '  %s\n' "${source_dirs[@]}" >&2
  exit 1
fi
SOURCE_DIR="${source_dirs[0]}"

# a second build on the same tree (--reuse-build) must not append the keys again
grep -q compiled-file-system-cache-root "$SOURCE_DIR/etc/config.rktd" || sed -i 's|))$|) (default-scope . "installation") (compiled-file-cache-roots . (user system)) (compiled-file-system-cache-root . "/var/cache/racket/compiled"))|' "$SOURCE_DIR/etc/config.rktd"
# /etc/racket is not under the install prefix, so the bundled self catalog
# needs an absolute path here (the source tree ships a brew-layout relative one)
sed -i 's|"../../share/racket/self-catalog"|"'"$PREFIX"'/share/racket/self-catalog"|' "$SOURCE_DIR/etc/config.rktd"
grep -F '/share/racket/self-catalog' "$SOURCE_DIR/etc/config.rktd" >/dev/null || die "config lost the self catalog entry"
cd "$SOURCE_DIR/src"
./configure \
  --disable-debug \
  --disable-dependency-tracking \
  --enable-origtree=no \
  --enable-sharezo \
  --prefix="$PREFIX" \
  --sysconfdir=/etc \
  --enable-useprefix
make -j"$JOBS"
make install DESTDIR="$STAGE_ROOT"
cd "$REPO_ROOT"
find "$STAGE_ROOT" -type d -name compiled ! -path '*/info-domain/compiled' -prune -exec rm -rf {} +
if [ "$CACHE_MODE" = cached ]; then
  build_staged_system_cache "$STAGE_ROOT" "$PREFIX"
fi

if ! find "$STAGE_ROOT" -mindepth 1 -maxdepth 1 -print -quit | grep -q .; then
  die "staged package root is empty: $STAGE_ROOT"
fi
mkdir -p "$DEBIAN_DIR"
# Bounded migration from the previously published split-name cached package:
# both cache modes now build $BASE_PACKAGE_NAME and take over the legacy name.
cat > "$DEBIAN_DIR/control" <<CONTROL
Package: $PACKAGE_NAME
Version: $DEB_VERSION
Section: devel
Priority: optional
Architecture: $NORMALIZED_ARCH
Maintainer: $PACKAGE_MAINTAINER
Homepage: $PACKAGE_HOMEPAGE
Conflicts: $LEGACY_CACHED_PACKAGE_NAME, racket, racket-common
Replaces: $LEGACY_CACHED_PACKAGE_NAME
Provides: $LEGACY_CACHED_PACKAGE_NAME (= $DEB_VERSION)
CONTROL
# arm64 Racket runs crypto+TLS on the in-tree rktcrypto engine and never
# loads OpenSSL, so the package declares no libssl dependency there.
RUNTIME_DEPENDS="libc6, libedit2, libffi8, libssl3, libsqlite3-0, zlib1g"
if [ "$NORMALIZED_ARCH" = arm64 ]; then
  RUNTIME_DEPENDS="libc6, libedit2, libffi8, libsqlite3-0, zlib1g"
fi
cat >> "$DEBIAN_DIR/control" <<CONTROL
Depends: $RUNTIME_DEPENDS
Description: $PACKAGE_SUMMARY
 Racket packaged from a stable source release archive.
CONTROL
if [ "$CACHE_MODE" = postinstall ]; then
cat > "$DEBIAN_DIR/postinst" <<'POSTINST'
#!/bin/sh
set -e
if [ "$1" = "configure" ]; then
  raco setup --system --no-user --reset-cache -D --no-pkg-deps --no-launcher
  compiled_cache_root="/var/cache/racket/compiled"
  mkdir -p "$compiled_cache_root"
fi
exit 0
POSTINST
else
cat > "$DEBIAN_DIR/postinst" <<'POSTINST'
#!/bin/sh
set -e
exit 0
POSTINST
fi
chmod 755 "$DEBIAN_DIR/postinst"

if [ "$CACHE_MODE" = postinstall ]; then
cat > "$DEBIAN_DIR/prerm" <<'PRERM'
#!/bin/sh
set -e
if [ "$1" = "remove" ] || [ "$1" = "deconfigure" ]; then
  if command -v raco >/dev/null 2>&1; then
    raco setup --system --delete-cache || true
  fi
fi
exit 0
PRERM
else
cat > "$DEBIAN_DIR/prerm" <<'PRERM'
#!/bin/sh
set -e
exit 0
PRERM
fi
chmod 755 "$DEBIAN_DIR/prerm"
cat > "$DEBIAN_DIR/postrm" <<'POSTRM'
#!/bin/sh
set -e
if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
  rm -rf /var/cache/racket/compiled
fi
exit 0
POSTRM
chmod 755 "$DEBIAN_DIR/postrm"

(cd "$STAGE_ROOT" && find . -type f ! -path './DEBIAN/*' -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums)
require_nonempty_file "$DEBIAN_DIR/control"
require_nonempty_file "$DEBIAN_DIR/postinst"
require_nonempty_file "$DEBIAN_DIR/prerm"
require_nonempty_file "$DEBIAN_DIR/postrm"
require_nonempty_file "$DEBIAN_DIR/md5sums"
mkdir -p "$ARTIFACT_DIR"
dpkg-deb --root-owner-group --build "$STAGE_ROOT" "$ARTIFACT_DIR/$DEB_NAME"
if [ "$REUSE_BUILD" = 0 ]; then
  printf '%s\n' "$REUSE_SETTINGS" > "$REUSE_STAMP"
fi
"$REPO_ROOT/scripts/verify-deb.sh" --deb "$ARTIFACT_DIR/$DEB_NAME" --deb-system "$DEB_SYSTEM" --deb-release "$DEB_RELEASE" --deb-arch "$NORMALIZED_ARCH" --cache-mode "$CACHE_MODE"
printf 'DEB package: %s\n' "$ARTIFACT_DIR/$DEB_NAME"
