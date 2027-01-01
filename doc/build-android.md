# Building Bitcoin Core App for Android

This guide explains how to cross-compile and package `bitcoin-core-app` as an
`arm64-v8a` Android APK from Linux using Qt 6 and the Android NDK.

## Requirements

- Linux x86_64 host
- OpenJDK 17 (`openjdk-17-jdk`)
- CMake >= 3.22, Ninja, `pkg-config`, `make`, `python3` (with `venv`), `curl`,
  `unzip`, `tar`, `ccache` (optional)
- Android SDK (`platforms;android-35`, `build-tools;35.0.0`, `platform-tools`)
- Android NDK r28c (`28.2.13676358`, Clang 19.0.1 — Bitcoin Core requires
  Clang >= 19.0 for C++20 CTAD for alias templates)
- Qt 6.8.3 (both `linux_gcc_64` host tools and `android_arm64_v8a` target, with
  `qtshadertools`)
- Cross-compiled `aarch64-linux-android` (API 28) static libraries:
  - Boost headers (`multi_index`, `test`)
  - SQLite 3 (`libsqlite3.a`)
  - libqrencode (`libqrencode.a`)
  - libevent (`libevent_core.a`, `libevent_pthreads.a`, `libevent_extra.a`)

On Debian/Ubuntu:

```bash
sudo apt-get install -y \
  build-essential ccache cmake curl ninja-build openjdk-17-jdk \
  pkg-config python3 python3-venv unzip xz-utils
```

## 1. Set Up the Android Toolchain and Native Dependencies

Run the reproducible setup script to install the Android SDK, NDK r28c, Qt
6.8.3 (host + `android_arm64_v8a`), and cross-compiled static dependencies:

```bash
git submodule update --init --recursive
./scripts/setup-android-toolchain.sh /path/to/android-toolchain
```

If no path argument is supplied, the script installs into
`../.validation/gui-qml-android` relative to the repository root.

Then source the generated environment file:

```bash
source /path/to/android-toolchain/android-env.sh
```

## 2. Configure and Build the APK

Configure CMake using Qt 6's Android toolchain file. Passing
`-DCMAKE_BUILD_TYPE=Release` with `-DQT_ANDROID_DEPLOYMENT_TYPE=Debug` compiles
an optimized native binary (`libbitcoin-core-app_arm64-v8a.so`) while signing
the APK with Android's debug keystore so it can be installed directly via
`adb install`.

```bash
cmake -S . -B build-android-arm64 -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DQT_ANDROID_DEPLOYMENT_TYPE=Debug \
  -DCMAKE_TOOLCHAIN_FILE="${QT_ANDROID_PATH}/lib/cmake/Qt6/qt.toolchain.cmake" \
  -DQT_HOST_PATH="${QT_HOST_PATH}" \
  -DANDROID_SDK_ROOT="${ANDROID_SDK_ROOT}" \
  -DANDROID_NDK_ROOT="${ANDROID_NDK_ROOT}" \
  -DANDROID_ABI="${ANDROID_ABI}" \
  -DANDROID_PLATFORM="${ANDROID_PLATFORM}" \
  -DCMAKE_FIND_ROOT_PATH="${ANDROID_DEPS_PREFIX}" \
  -DCMAKE_PREFIX_PATH="${ANDROID_DEPS_PREFIX}"

cmake --build build-android-arm64 --target apk --parallel "$(nproc)"
```

On Android, `CMakeLists.txt` automatically defaults `BUILD_APP_TESTS`,
`ENABLE_IPC`, `ENABLE_EXTERNAL_SIGNER`, `WITH_ZMQ`, and `WITH_DBUS` to `OFF`,
enables `qml/androidnotifier.{h,cpp}`, and configures the `bitcoin-core-app`
target via `cmake/Android.cmake` (`minSdkVersion` 28, `targetSdkVersion` 35,
package `io.github.johnny9.bitcoincore`, app label `Bitcoin Core (johnny9)`).
The package ID can be overridden with `-DBITCOIN_ANDROID_PACKAGE_NAME=...`.
CI uploads the verified APK as the `gui-qml-android-arm64-v8a-debug` artifact
(`gui-qml-android-arm64-v8a-debug.apk`).

The generated APK is written to:

```text
build-android-arm64/android-build/build/outputs/apk/debug/android-build-debug.apk
```

For an unsigned release APK, omit `-DQT_ANDROID_DEPLOYMENT_TYPE=Debug` (or pass
`-DQT_ANDROID_DEPLOYMENT_TYPE=Release`). The output is then written to
`build-android-arm64/android-build/build/outputs/apk/release/android-build-release-unsigned.apk`.

## 3. Verify and Install

Inspect the APK metadata and bundled native library:

```bash
aapt2 dump badging build-android-arm64/android-build/build/outputs/apk/debug/android-build-debug.apk
unzip -l build-android-arm64/android-build/build/outputs/apk/debug/android-build-debug.apk | grep -E 'lib/|classes\.dex'
llvm-readelf -h build-android-arm64/lib/libbitcoin-core-app_arm64-v8a.so
```

Install onto a connected `arm64-v8a` device or emulator:

```bash
adb install -r build-android-arm64/android-build/build/outputs/apk/debug/android-build-debug.apk
```

## Android Packaging Details

- `android/AndroidManifest.xml`: declares `BitcoinQtActivity` (Qt 6
  `QtActivity`, `android:windowSoftInputMode="adjustResize"`,
  `android:exported="true"`), `BitcoinQtService` (`dataSync` foreground
  service, `android:exported="false"`), `android:allowBackup="false"`, and
  Android 13–15 permissions (`INTERNET`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`,
  `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`).
- `android/src/io/github/johnny9/bitcoincore/BitcoinQtActivity.java`: sets `HOME` to the
  app-private files directory (`getFilesDir()`), creates `.bitcoin`, requests
  `POST_NOTIFICATIONS` on Android 13+, and starts `BitcoinQtService`.
- `android/src/io/github/johnny9/bitcoincore/BitcoinQtService.java`: runs in the same
  process as `BitcoinQtActivity`, holds null-safe wake/Wi-Fi locks, manages the
  ongoing `dataSync` foreground notification, and receives live node status
  updates via JNI from `qml/androidnotifier.cpp`.

## Previewing Mobile UI on Desktop

To test the phone layout on a desktop build without an Android device, pass
`-mobile`:

```bash
./build/bin/bitcoin-core-app -mobile -regtest
```
