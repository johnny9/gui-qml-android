#!/usr/bin/env bash
# Copyright (c) 2026-present The Bitcoin Core developers
# Distributed under the MIT software license, see the accompanying
# file COPYING or https://opensource.org/license/mit/.
#
# Reproducible setup script for the Linux -> Android arm64-v8a toolchain and
# cross-compiled native static dependencies used by bitcoin-core-app.
#
# Usage:
#   ./scripts/setup-android-toolchain.sh [TOOLCHAIN_ROOT]
#
# Default TOOLCHAIN_ROOT:
#   ${ANDROID_TOOLCHAIN_ROOT:-<repo-parent>/.validation/gui-qml-android}
#
# After running, source `<TOOLCHAIN_ROOT>/android-env.sh` to export all paths.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEFAULT_ROOT="$(cd "${REPO_ROOT}/.." && pwd)/.validation/gui-qml-android"
TOOLCHAIN_ROOT="${1:-${ANDROID_TOOLCHAIN_ROOT:-${DEFAULT_ROOT}}}"

# Pinned component versions
CMDLINE_TOOLS_ARCHIVE="commandlinetools-linux-17093898_latest.zip"
CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/${CMDLINE_TOOLS_ARCHIVE}"
CMDLINE_TOOLS_SHA1="004febf4fc1c08a429c3a8bb9811ce5b48c69652"

ANDROID_API_LEVEL="${ANDROID_API_LEVEL:-28}"
ANDROID_COMPILE_SDK="35"
ANDROID_COMPAT_SDK="34"
ANDROID_BUILD_TOOLS_VERSION="35.0.0"
ANDROID_COMPAT_BUILD_TOOLS_VERSION="34.0.0"
# NDK r28c ships Clang 19, required by Bitcoin Core's C++20 CTAD for alias templates check.
ANDROID_NDK_VERSION="28.2.13676358"
ANDROID_ABI="arm64-v8a"
QT_ANDROID_ARCH="android_arm64_v8a"
ANDROID_STL="c++_shared"

QT_VERSION="6.8.3"
AQTINSTALL_VERSION="3.3.0"

BOOST_VERSION="1.92.0"
BOOST_ARCHIVE="boost-${BOOST_VERSION}-cmake.tar.gz"
BOOST_URL="https://github.com/boostorg/boost/releases/download/boost-${BOOST_VERSION}/${BOOST_ARCHIVE}"
BOOST_SHA256="f51707c27359a0df0cac1beada86de31bb5eed5e8285592dadec384df99c2984"

SQLITE_VERSION="3500400"
SQLITE_ARCHIVE="sqlite-autoconf-${SQLITE_VERSION}.tar.gz"
SQLITE_URL="https://sqlite.org/2025/${SQLITE_ARCHIVE}"
SQLITE_SHA256="a3db587a1b92ee5ddac2f66b3edb41b26f9c867275782d46c3a088977d6a5b18"

QRENCODE_VERSION="4.1.1"
QRENCODE_ARCHIVE="qrencode-${QRENCODE_VERSION}.tar.gz"
QRENCODE_URL="https://bitcoincore.org/depends-sources/${QRENCODE_ARCHIVE}"
QRENCODE_SHA256="da448ed4f52aba6bcb0cd48cac0dd51b8692bccc4cd127431402fca6f8171e8e"

LIBEVENT_VERSION="2.1.12-stable"
LIBEVENT_ARCHIVE="libevent-${LIBEVENT_VERSION}.tar.gz"
LIBEVENT_URL="https://github.com/libevent/libevent/releases/download/release-${LIBEVENT_VERSION}/${LIBEVENT_ARCHIVE}"
LIBEVENT_SHA256="92e6de1be9ec176428fd2367677e61ceffc2ee1cb119035037a27d346b0403bb"

JOBS="${JOBS:-$(nproc)}"

DL_DIR="${TOOLCHAIN_ROOT}/downloads"
SRC_DIR="${TOOLCHAIN_ROOT}/src"
BUILD_DEPS_DIR="${TOOLCHAIN_ROOT}/build-deps"
ANDROID_SDK_DIR="${TOOLCHAIN_ROOT}/android-sdk"
ANDROID_NDK_DIR="${ANDROID_SDK_DIR}/ndk/${ANDROID_NDK_VERSION}"
QT_INSTALL_DIR="${TOOLCHAIN_ROOT}/qt"
QT_HOST_DIR="${QT_INSTALL_DIR}/${QT_VERSION}/gcc_64"
QT_ANDROID_DIR="${QT_INSTALL_DIR}/${QT_VERSION}/${QT_ANDROID_ARCH}"
VENV_DIR="${TOOLCHAIN_ROOT}/venv"
DEPS_PREFIX="${TOOLCHAIN_ROOT}/deps-arm64"

log() {
  printf '\n==> %s\n' "$*"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "ERROR: required command '$1' not found in PATH" >&2
    exit 1
  }
}

download_verified_sha256() {
  local url="$1"
  local dest="$2"
  local expected="$3"
  if [ -f "${dest}" ]; then
    local actual
    actual="$(sha256sum "${dest}" | awk '{print $1}')"
    if [ "${actual}" = "${expected}" ]; then
      return 0
    fi
    rm -f "${dest}"
  fi
  curl -fL --retry 3 -o "${dest}" "${url}"
  echo "${expected}  ${dest}" | sha256sum -c -
}

download_verified_sha1() {
  local url="$1"
  local dest="$2"
  local expected="$3"
  if [ -f "${dest}" ]; then
    local actual
    actual="$(sha1sum "${dest}" | awk '{print $1}')"
    if [ "${actual}" = "${expected}" ]; then
      return 0
    fi
    rm -f "${dest}"
  fi
  curl -fL --retry 3 -o "${dest}" "${url}"
  echo "${expected}  ${dest}" | sha1sum -c -
}

for cmd in java javac cmake ninja python3 curl unzip tar make pkg-config sha256sum sha1sum; do
  require_cmd "${cmd}"
done

mkdir -p "${DL_DIR}" "${SRC_DIR}" "${BUILD_DEPS_DIR}" "${ANDROID_SDK_DIR}" "${QT_INSTALL_DIR}" "${DEPS_PREFIX}"

# 1. Android SDK command-line tools, platforms, build-tools, and NDK
log "Setting up Android SDK & NDK ${ANDROID_NDK_VERSION} in ${ANDROID_SDK_DIR}"
if [ ! -x "${ANDROID_SDK_DIR}/cmdline-tools/latest/bin/sdkmanager" ]; then
  download_verified_sha1 "${CMDLINE_TOOLS_URL}" "${DL_DIR}/${CMDLINE_TOOLS_ARCHIVE}" "${CMDLINE_TOOLS_SHA1}"
  rm -rf "${ANDROID_SDK_DIR}/cmdline-tools"
  mkdir -p "${ANDROID_SDK_DIR}/cmdline-tools"
  unzip -q "${DL_DIR}/${CMDLINE_TOOLS_ARCHIVE}" -d "${ANDROID_SDK_DIR}/cmdline-tools"
  mv "${ANDROID_SDK_DIR}/cmdline-tools/cmdline-tools" "${ANDROID_SDK_DIR}/cmdline-tools/latest"
fi

SDKMGR="${ANDROID_SDK_DIR}/cmdline-tools/latest/bin/sdkmanager"
set +o pipefail
yes | "${SDKMGR}" --sdk_root="${ANDROID_SDK_DIR}" --licenses >/dev/null || true
set -o pipefail

"${SDKMGR}" --sdk_root="${ANDROID_SDK_DIR}" --install \
  "platform-tools" \
  "platforms;android-${ANDROID_COMPILE_SDK}" \
  "platforms;android-${ANDROID_COMPAT_SDK}" \
  "build-tools;${ANDROID_BUILD_TOOLS_VERSION}" \
  "build-tools;${ANDROID_COMPAT_BUILD_TOOLS_VERSION}" \
  "ndk;${ANDROID_NDK_VERSION}"

# 2. Qt 6 (host desktop + Android arm64_v8a) via aqtinstall
log "Setting up Qt ${QT_VERSION} (linux_gcc_64 + ${QT_ANDROID_ARCH}) in ${QT_INSTALL_DIR}"
if [ ! -x "${VENV_DIR}/bin/aqt" ]; then
  python3 -m venv "${VENV_DIR}"
  "${VENV_DIR}/bin/pip" install --upgrade pip
  "${VENV_DIR}/bin/pip" install "aqtinstall==${AQTINSTALL_VERSION}"
fi

AQT="${VENV_DIR}/bin/aqt"
if [ ! -x "${QT_HOST_DIR}/bin/androiddeployqt" ]; then
  "${AQT}" install-qt linux desktop "${QT_VERSION}" linux_gcc_64 -O "${QT_INSTALL_DIR}" -m qtshadertools
fi
if [ ! -f "${QT_ANDROID_DIR}/lib/cmake/Qt6/qt.toolchain.cmake" ]; then
  "${AQT}" install-qt all_os android "${QT_VERSION}" "${QT_ANDROID_ARCH}" -O "${QT_INSTALL_DIR}" -m qtshadertools
fi

NDK_TOOLCHAIN_FILE="${ANDROID_NDK_DIR}/build/cmake/android.toolchain.cmake"
NDK_LLVM_BIN="${ANDROID_NDK_DIR}/toolchains/llvm/prebuilt/linux-x86_64/bin"

# 3. Cross-compiled static native dependencies for aarch64-linux-android (API 28)
DEPS_STAMP="${DEPS_PREFIX}/.ndk-version"
if [ -f "${DEPS_STAMP}" ] && [ "$(cat "${DEPS_STAMP}")" != "${ANDROID_NDK_VERSION}" ]; then
  log "NDK version changed; cleaning ${DEPS_PREFIX} for fresh cross-compile"
  rm -rf "${DEPS_PREFIX}"
  mkdir -p "${DEPS_PREFIX}"
fi

log "Installing Boost ${BOOST_VERSION} headers and CMake config"
if [ ! -f "${DEPS_PREFIX}/lib/cmake/Boost-${BOOST_VERSION}/BoostConfig.cmake" ]; then
  download_verified_sha256 "${BOOST_URL}" "${DL_DIR}/${BOOST_ARCHIVE}" "${BOOST_SHA256}"
  rm -rf "${SRC_DIR}/boost-${BOOST_VERSION}" "${BUILD_DEPS_DIR}/boost"
  tar -xzf "${DL_DIR}/${BOOST_ARCHIVE}" -C "${SRC_DIR}"
  cmake -S "${SRC_DIR}/boost-${BOOST_VERSION}" -B "${BUILD_DEPS_DIR}/boost" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="${NDK_TOOLCHAIN_FILE}" \
    -DANDROID_ABI="${ANDROID_ABI}" \
    -DANDROID_PLATFORM="android-${ANDROID_API_LEVEL}" \
    -DANDROID_STL="${ANDROID_STL}" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="${DEPS_PREFIX}" \
    -DBOOST_INCLUDE_LIBRARIES="multi_index;test" \
    -DBOOST_TEST_HEADERS_ONLY=ON \
    -DBOOST_ENABLE_MPI=OFF \
    -DBOOST_ENABLE_PYTHON=OFF \
    -DBOOST_INSTALL_LAYOUT=system \
    -DBUILD_TESTING=OFF \
    -DCMAKE_DISABLE_FIND_PACKAGE_ICU=ON
  cmake --build "${BUILD_DEPS_DIR}/boost" -j"${JOBS}"
  cmake --install "${BUILD_DEPS_DIR}/boost"
fi

log "Cross-compiling SQLite ${SQLITE_VERSION} static library"
if [ ! -f "${DEPS_PREFIX}/lib/libsqlite3.a" ]; then
  download_verified_sha256 "${SQLITE_URL}" "${DL_DIR}/${SQLITE_ARCHIVE}" "${SQLITE_SHA256}"
  rm -rf "${SRC_DIR}/sqlite-autoconf-${SQLITE_VERSION}" "${BUILD_DEPS_DIR}/sqlite"
  tar -xzf "${DL_DIR}/${SQLITE_ARCHIVE}" -C "${SRC_DIR}"
  mkdir -p "${BUILD_DEPS_DIR}/sqlite"
  (
    cd "${BUILD_DEPS_DIR}/sqlite"
    CC="${NDK_LLVM_BIN}/aarch64-linux-android${ANDROID_API_LEVEL}-clang" \
    AR="${NDK_LLVM_BIN}/llvm-ar" \
    RANLIB="${NDK_LLVM_BIN}/llvm-ranlib" \
    STRIP="${NDK_LLVM_BIN}/llvm-strip" \
    CC_FOR_BUILD="${CC_FOR_BUILD:-gcc}" \
    CFLAGS="-O2 -fPIC" \
    CPPFLAGS="-DSQLITE_DQS=0 -DSQLITE_DEFAULT_MEMSTATUS=0 -DSQLITE_OMIT_DEPRECATED -DSQLITE_OMIT_SHARED_CACHE -DSQLITE_OMIT_JSON -DSQLITE_LIKE_DOESNT_MATCH_BLOBS -DSQLITE_OMIT_DECLTYPE -DSQLITE_OMIT_PROGRESS_CALLBACK -DSQLITE_OMIT_AUTOINIT -DSQLITE_OMIT_LOAD_EXTENSION" \
    "${SRC_DIR}/sqlite-autoconf-${SQLITE_VERSION}/configure" \
      --host=aarch64-linux-android \
      --prefix="${DEPS_PREFIX}" \
      --disable-shared \
      --enable-static \
      --disable-readline \
      --disable-rtree \
      --disable-fts4 \
      --disable-fts5
    make -j"${JOBS}" libsqlite3.a
    make install-headers install-lib install-pc
  )
fi

log "Cross-compiling libqrencode ${QRENCODE_VERSION} static library"
if [ ! -f "${DEPS_PREFIX}/lib/libqrencode.a" ]; then
  download_verified_sha256 "${QRENCODE_URL}" "${DL_DIR}/${QRENCODE_ARCHIVE}" "${QRENCODE_SHA256}"
  rm -rf "${SRC_DIR}/qrencode-${QRENCODE_VERSION}" "${BUILD_DEPS_DIR}/qrencode"
  tar -xzf "${DL_DIR}/${QRENCODE_ARCHIVE}" -C "${SRC_DIR}"
  cmake -S "${SRC_DIR}/qrencode-${QRENCODE_VERSION}" -B "${BUILD_DEPS_DIR}/qrencode" -G Ninja \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_TOOLCHAIN_FILE="${NDK_TOOLCHAIN_FILE}" \
    -DANDROID_ABI="${ANDROID_ABI}" \
    -DANDROID_PLATFORM="android-${ANDROID_API_LEVEL}" \
    -DANDROID_STL="${ANDROID_STL}" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DBUILD_SHARED_LIBS=OFF \
    -DCMAKE_INSTALL_PREFIX="${DEPS_PREFIX}" \
    -DWITH_TOOLS=OFF \
    -DWITH_TESTS=OFF \
    -DGPROF=OFF \
    -DCOVERAGE=OFF \
    -DWITHOUT_PNG=ON \
    -DCMAKE_DISABLE_FIND_PACKAGE_PNG=ON \
    -DCMAKE_DISABLE_FIND_PACKAGE_Iconv=ON \
    -DCMAKE_C_FLAGS="-O2 -fPIC -Wno-int-conversion -Wno-implicit-function-declaration"
  cmake --build "${BUILD_DEPS_DIR}/qrencode" -j"${JOBS}"
  cmake --install "${BUILD_DEPS_DIR}/qrencode"
fi

log "Cross-compiling libevent ${LIBEVENT_VERSION} static libraries"
if [ ! -f "${DEPS_PREFIX}/lib/libevent_core.a" ] || [ ! -f "${DEPS_PREFIX}/lib/libevent_pthreads.a" ]; then
  download_verified_sha256 "${LIBEVENT_URL}" "${DL_DIR}/${LIBEVENT_ARCHIVE}" "${LIBEVENT_SHA256}"
  rm -rf "${SRC_DIR}/libevent-${LIBEVENT_VERSION}" "${BUILD_DEPS_DIR}/libevent"
  tar -xzf "${DL_DIR}/${LIBEVENT_ARCHIVE}" -C "${SRC_DIR}"
  cmake -S "${SRC_DIR}/libevent-${LIBEVENT_VERSION}" -B "${BUILD_DEPS_DIR}/libevent" -G Ninja \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_TOOLCHAIN_FILE="${NDK_TOOLCHAIN_FILE}" \
    -DANDROID_ABI="${ANDROID_ABI}" \
    -DANDROID_PLATFORM="android-${ANDROID_API_LEVEL}" \
    -DANDROID_STL="${ANDROID_STL}" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DCMAKE_INSTALL_PREFIX="${DEPS_PREFIX}" \
    -DCMAKE_HAVE_LIBC_PTHREAD=1 \
    -DEVENT__LIBRARY_TYPE=STATIC \
    -DEVENT__DISABLE_OPENSSL=ON \
    -DEVENT__DISABLE_BENCHMARK=ON \
    -DEVENT__DISABLE_TESTS=ON \
    -DEVENT__DISABLE_REGRESS=ON \
    -DEVENT__DISABLE_SAMPLES=ON \
    -DCMAKE_C_FLAGS="-O2 -fPIC"
  cmake --build "${BUILD_DEPS_DIR}/libevent" -j"${JOBS}"
  cmake --install "${BUILD_DEPS_DIR}/libevent"
fi

printf '%s\n' "${ANDROID_NDK_VERSION}" > "${DEPS_STAMP}"

# 4. Generate android-env.sh
log "Writing ${TOOLCHAIN_ROOT}/android-env.sh"
cat > "${TOOLCHAIN_ROOT}/android-env.sh" <<EOF
#!/usr/bin/env bash
# Source this file to configure the local Android arm64-v8a build environment:
#   source "${TOOLCHAIN_ROOT}/android-env.sh"

_ANDROID_ENV_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"

export ANDROID_TOOLCHAIN_ROOT="\${_ANDROID_ENV_DIR}"
export ANDROID_HOME="\${_ANDROID_ENV_DIR}/android-sdk"
export ANDROID_SDK_ROOT="\${ANDROID_HOME}"
export ANDROID_NDK_VERSION="${ANDROID_NDK_VERSION}"
export ANDROID_NDK_ROOT="\${ANDROID_HOME}/ndk/\${ANDROID_NDK_VERSION}"
export ANDROID_NDK_HOME="\${ANDROID_NDK_ROOT}"
export ANDROID_API_LEVEL="${ANDROID_API_LEVEL}"
export ANDROID_PLATFORM="android-\${ANDROID_API_LEVEL}"
export ANDROID_ABI="${ANDROID_ABI}"
export ANDROID_STL="${ANDROID_STL}"
export ANDROID_BUILD_TOOLS_VERSION="${ANDROID_BUILD_TOOLS_VERSION}"

export QT_VERSION="${QT_VERSION}"
export QT_ROOT="\${_ANDROID_ENV_DIR}/qt/\${QT_VERSION}"
export QT_HOST_PATH="\${QT_ROOT}/gcc_64"
export QT_ANDROID_PATH="\${QT_ROOT}/${QT_ANDROID_ARCH}"

export ANDROID_DEPS_PREFIX="\${_ANDROID_ENV_DIR}/deps-arm64"
export PKG_CONFIG_LIBDIR="\${ANDROID_DEPS_PREFIX}/lib/pkgconfig"
export PKG_CONFIG_PATH="\${PKG_CONFIG_LIBDIR}"

if [ -z "\${JAVA_HOME:-}" ]; then
  if [ -d "/usr/lib/jvm/java-17-openjdk-amd64" ]; then
    export JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
  elif command -v javac >/dev/null 2>&1; then
    export JAVA_HOME="\$(dirname "\$(dirname "\$(readlink -f "\$(command -v javac)")")")"
  fi
fi

export PATH="\${QT_HOST_PATH}/bin:\${ANDROID_HOME}/cmdline-tools/latest/bin:\${ANDROID_HOME}/platform-tools:\${ANDROID_HOME}/build-tools/\${ANDROID_BUILD_TOOLS_VERSION}:\${ANDROID_NDK_ROOT}/toolchains/llvm/prebuilt/linux-x86_64/bin:\${PATH}"

unset _ANDROID_ENV_DIR
EOF
chmod +x "${TOOLCHAIN_ROOT}/android-env.sh"

# 5. Clean up unpacked dependency build/source scratch directories
rm -rf "${BUILD_DEPS_DIR}" "${SRC_DIR}"

log "Android arm64-v8a toolchain setup complete"
printf 'Source environment with:\n  source %s/android-env.sh\n' "${TOOLCHAIN_ROOT}"
