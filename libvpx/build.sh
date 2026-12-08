#!/usr/bin/env bash
# Builds libvpx with SIMD for linux x86_64, to replace conda-forge's, which has none. Runs inside
# the manylinux_2_28 image (see .github/workflows/libvpx.yml). Usage: libvpx/build.sh OUTDIR
set -euo pipefail

version=1.17.0 # must match the libvpx that conda/conda.lock.json pins
revision=1     # bump to publish the same version again
sha256=1020f184046187baa2985dbde38e0691f49c44088bca7a1842b0236c6081dc0a
soname=libvpx.so.12.1.0

name="libvpx-$version-$revision-linux-x86_64"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
work="$(mktemp -d)"
cd "$work"

dnf install -y -q --enablerepo=powertools yasm >/dev/null
curl -sSfLo source.tar.gz "https://github.com/webmproject/libvpx/archive/refs/tags/v$version.tar.gz"
echo "$sha256  source.tar.gz" | sha256sum -c -
tar -xzf source.tar.gz
mkdir build
cd build
# conda-forge's configure flags plus the target it leaves libvpx to guess, and its hardening: this
# library parses untrusted media.
LDFLAGS="-Wl,-z,relro,-z,now,--as-needed" "../libvpx-$version/configure" --target=x86_64-linux-gcc --as=yasm --enable-shared --disable-static \
  --disable-examples --disable-tools --disable-docs --disable-unit-tests --enable-vp8 --enable-postproc \
  --enable-vp9 --enable-vp9-highbitdepth --enable-pic --enable-runtime-cpu-detect --enable-experimental \
  --extra-cflags="-fstack-protector-strong -D_FORTIFY_SOURCE=2"
make -j"$(nproc)" >make.log || { tail -40 make.log; exit 1; }

ymm="$(objdump -d --no-show-raw-insn "$soname" | grep -c %ymm || true)"
[[ "$ymm" -gt 1000 ]] || { echo "no AVX code in $soname ($ymm uses of %ymm)"; exit 1; }
glibc="$(objdump -T "$soname" | grep -o 'GLIBC_[0-9.]*' | sort -uV | tail -1)"
[[ "$(printf '%s\nGLIBC_2.28\n' "$glibc" | sort -V | tail -1)" == GLIBC_2.28 ]] ||
  { echo "$soname needs $glibc"; exit 1; }

[[ "$(objdump -T "$soname" | grep -c __stack_chk_fail)" -gt 0 ]] || { echo "$soname has no stack protector"; exit 1; }
[[ "$(readelf -d "$soname" | grep -cE 'BIND_NOW|FLAGS_1.*NOW')" -gt 0 ]] || { echo "$soname is not full RELRO"; exit 1; }

mkdir -p "root/lib" "root/licenses/libvpx"
install -m 755 "$soname" root/lib/
strip --strip-unneeded "root/lib/$soname"
cp "../libvpx-$version/LICENSE" "../libvpx-$version/PATENTS" root/licenses/libvpx/
# The assembly includes x86inc, which has its own notice.
cp "../libvpx-$version/third_party/x86inc/LICENSE" root/licenses/libvpx/LICENSE.x86inc
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C root -cf - lib licenses | gzip -9n >"$out/$name.tar.gz"
echo "$name" >"$out/name"
cd "$out"
sha256sum "$name.tar.gz"
