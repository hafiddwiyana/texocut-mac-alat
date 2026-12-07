#!/bin/bash
# Rakit ffmpeg + ffprobe Windows 64-bit (cross-compile dari Ubuntu dengan mingw-w64).
# Hanya library yang dipakai Texocut Pro; versi (commit) sama dengan build BtbN yang dipakai sebelumnya (bahan.txt).
# Hasil: $W/hasil (ffmpeg.exe, ffprobe.exe, DLL ffmpeg, LICENSE.txt, daftar-library.txt) + $W/sumber-ffmpeg-win.tar.gz.
set -euo pipefail
cd "$(dirname "$0")"
HERE="$PWD"; W="${1:-$HOME/rakit}"; P="$W/pasang"; S="$W/sumber"
T=x86_64-w64-mingw32
mkdir -p "$P/lib/pkgconfig" "$S"
export PKG_CONFIG_LIBDIR="$P/lib/pkgconfig"   # hanya library rakitan sendiri yang terlihat
unset PKG_CONFIG_PATH CPATH LIBRARY_PATH || true
J=$(nproc)

# --- toolchain: meson cross file + cmake toolchain ---
cat > "$W/cross.meson" <<EOF
[binaries]
c = '$T-gcc'
cpp = '$T-g++'
ar = '$T-ar'
strip = '$T-strip'
windres = '$T-windres'
nm = '$T-nm'
dlltool = '$T-dlltool'
pkg-config = 'pkg-config'
[host_machine]
system = 'windows'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'
[properties]
needs_exe_wrapper = true
EOF
cat > "$W/toolchain.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR x86_64)
set(CMAKE_C_COMPILER $T-gcc)
set(CMAKE_CXX_COMPILER $T-g++)
set(CMAKE_RC_COMPILER $T-windres)
set(CMAKE_FIND_ROOT_PATH $P /usr/$T)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF

ambil() { # nama [jalur sparse] -> $S/nama, persis di commit/tag bahan.txt
  local url ref; read -r _ url ref < <(grep "^$1 " "$HERE/bahan.txt")
  mkdir -p "$S/$1"; cd "$S/$1"; git init -q
  if [ -n "${2:-}" ]; then git sparse-checkout init --no-cone -q 2>/dev/null || git config core.sparseCheckout true; echo "$2" > .git/info/sparse-checkout; fi
  local r="$ref"; [[ "$ref" =~ ^[0-9a-f]{40}$ ]] || r="refs/tags/$ref"
  for i in 1 2 3; do git fetch -q --depth 1 ${2:+--filter=blob:none} "$url" "$r" && break; echo "ulang ambil $1"; sleep 10; done
  git checkout -q FETCH_HEAD
  if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then [ "$(git rev-parse HEAD)" = "$ref" ] || { echo "commit $1 tidak cocok"; exit 1; }; fi
  echo "== $1 $ref ($(git rev-parse HEAD))"
  simpan "$1"
}
simpan() { # salinan bersih kode sumber (sebelum dirakit, tanpa .git) -> $W/sumber-bersih/nama
  rm -rf "$W/sumber-bersih/$1"; mkdir -p "$W/sumber-bersih/$1"
  tar -C "$S/$1" --exclude=.git -cf - . | tar -C "$W/sumber-bersih/$1" -xf -
}
M() { meson setup b --cross-file="$W/cross.meson" --prefix="$P" -Dlibdir=lib --buildtype=release --default-library=static --wrap-mode=nofallback "$@"; ninja -C b -j"$J"; ninja -C b install; }
C() { cmake -G Ninja -B b -DCMAKE_TOOLCHAIN_FILE="$W/toolchain.cmake" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_INSTALL_LIBDIR=lib "$@"; ninja -C b -j"$J"; ninja -C b install; }

ambil zlib; CC=$T-gcc AR=$T-ar RANLIB=$T-ranlib ./configure --prefix="$P" --static; make -j"$J" libz.a; make install
ambil fribidi; M -Dbin=false -Ddocs=false -Dtests=false
ambil libunibreak; bash ./bootstrap; ./configure --host=$T --prefix="$P" --disable-shared --enable-static --with-pic; make -j"$J"; make install
ambil freetype; M -Dbrotli=disabled -Dbzip2=disabled -Dharfbuzz=disabled -Dpng=disabled -Dtests=disabled -Dzlib=none
ambil harfbuzz; M -Dfreetype=enabled -Dglib=disabled -Dgobject=disabled -Dcairo=disabled -Dchafa=disabled -Dpng=disabled -Dzlib=disabled -Dicu=disabled \
  -Draster=disabled -Dvector=disabled -Dgpu=disabled -Dgpu_demo=disabled -Dsubset=disabled -Dtests=disabled -Dintrospection=disabled -Ddocs=disabled -Dutilities=disabled
ambil libass; M -Dc_args=-Dread_file=libass_internal_read_file-Dtest=disabled -Dcompare=disabled -Dprofile=disabled -Dfuzz=disabled -Dcheckasm=disabled \
  -Dfontconfig=disabled -Ddirectwrite=enabled -Dcoretext=disabled -Dasm=enabled -Dlibunibreak=enabled
ambil x264; ./configure --host=$T --cross-prefix=$T- --prefix="$P" --disable-cli --enable-static --enable-pic --disable-lavf --disable-swscale; make -j"$J"; make install
ambil vidstab; C -DBUILD_SHARED_LIBS=OFF -DUSE_OMP=ON
ambil dav1d; M -Denable_tools=false -Denable_tests=false
ambil ffnvcodec; make PREFIX="$P" install
ambil amf amf/public/include/; mkdir -p "$P/include/AMF"; cp -r amf/public/include/. "$P/include/AMF/"
ambil libvpl; sed -i 's/^#if _MSC_VER < 1400$/#if defined(_MSC_VER) \&\& _MSC_VER < 1400/' libvpl/src/windows/mfx_dispatcher_defs.h
C -DCMAKE_INSTALL_BINDIR="$P/bin" -DBUILD_DISPATCHER=ON -DBUILD_DEV=ON -DBUILD_PREVIEW=OFF -DBUILD_TOOLS=OFF -DBUILD_TOOLS_ONEVPL_EXPERIMENTAL=OFF \
  -DINSTALL_EXAMPLE_CODE=OFF -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTS=OFF
echo "Libs.private: -lstdc++" >> "$P/lib/pkgconfig/vpl.pc"
ambil vulkan-headers; C -DVULKAN_HEADERS_ENABLE_MODULE=NO -DVULKAN_HEADERS_ENABLE_TESTS=NO -DVULKAN_HEADERS_ENABLE_INSTALL=YES
ambil vulkan-shim; rm -rf Vulkan-Headers; cp -r "$S/vulkan-headers" Vulkan-Headers; rm -rf Vulkan-Headers/.git Vulkan-Headers/b; C -DVULKAN_SHIM_IMPERSONATE=ON
ambil shaderc; python3 ./utils/git-sync-deps; simpan shaderc
C -DSHADERC_SKIP_TESTS=ON -DSHADERC_SKIP_EXAMPLES=ON -DSHADERC_SKIP_COPYRIGHT_CHECK=ON -DENABLE_EXCEPTIONS=ON -DENABLE_GLSLANG_BINARIES=OFF \
  -DSPIRV_SKIP_EXECUTABLES=ON -DSPIRV_TOOLS_BUILD_STATIC=ON -DBUILD_SHARED_LIBS=OFF
rm -rf "$P/bin"/*.exe "$P/bin"/*.dll "$P/lib"/*.dll.a
cp b/libshaderc_util/libshaderc_util.a "$P/lib/"
echo "Libs: -lstdc++" >> "$P/lib/pkgconfig/shaderc_combined.pc"
cp "$P/lib/pkgconfig/shaderc_combined.pc" "$P/lib/pkgconfig/shaderc.pc"
ambil libplacebo; git submodule update -q --init --recursive --depth=1 --filter=blob:none; simpan libplacebo
M -Dvulkan=enabled -Dvk-proc-addr=enabled -Dvulkan-registry="$P/share/vulkan/registry/vk.xml" -Dshaderc=enabled -Dglslang=disabled \
  -Dlcms=disabled -Dxxhash=disabled -Dd3d11=disabled -Dopengl=disabled -Ddemos=false -Dtests=false -Dbench=false -Dfuzz=false
echo "Libs.private: -lstdc++" >> "$P/lib/pkgconfig/libplacebo.pc"
ls "$P/lib" "$P/lib/pkgconfig"

ambil ffmpeg; mkdir -p "$W/ffb"; cd "$W/ffb"
"$S/ffmpeg/configure" --prefix="$W/ffmpeg" --target-os=mingw32 --arch=x86_64 --cross-prefix=$T- --pkg-config=pkg-config --pkg-config-flags=--static \
  --extra-cflags="-I$P/include" --extra-ldflags="-L$P/lib -static-libgcc -static-libstdc++" --extra-libs="-lgomp" \
  --extra-version=texocut-win --enable-gpl --enable-version3 --enable-shared --disable-static --disable-autodetect \
  --disable-debug --disable-doc --disable-ffplay --disable-network \
  --enable-w32threads --enable-zlib --enable-mediafoundation --enable-d3d11va --enable-dxva2 \
  --enable-ffnvcodec --enable-cuda --enable-nvdec --enable-nvenc --enable-amf --enable-libvpl --enable-vulkan --enable-libplacebo \
  --enable-libx264 --enable-libass --enable-libfreetype --enable-libfribidi --enable-libharfbuzz --enable-libvidstab --enable-libdav1d \
  || { tail -80 ffbuild/config.log; exit 1; }
make -j"$J"; make install
mkdir -p "$W/hasil"; cp "$W/ffmpeg/bin/"*.exe "$W/ffmpeg/bin/"*.dll "$W/hasil/"
$T-strip "$W/hasil/"*.exe "$W/hasil/"*.dll
cp "$S/ffmpeg/COPYING.GPLv3" "$W/hasil/LICENSE.txt"; cp "$HERE/bahan.txt" "$W/hasil/daftar-library.txt"

# Kode sumber lengkap (kewajiban GPL v3): salinan bersih tiap repo (dibuat oleh simpan, termasuk submodule libplacebo
# dan dependensi shaderc) + resep ini.
mkdir -p "$W/sumber-bersih/ffmpeg-win-resep"; cp "$HERE"/* "$W/sumber-bersih/ffmpeg-win-resep/"
tar -czf "$W/sumber-ffmpeg-win.tar.gz" -C "$W" sumber-bersih
ls -la "$W/hasil"; du -sh "$W/sumber-ffmpeg-win.tar.gz"
