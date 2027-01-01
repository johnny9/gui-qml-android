# Copyright (c) 2026-present The Bitcoin Core developers
# Distributed under the MIT software license, see the accompanying
# file COPYING or http://www.opensource.org/licenses/mit-license.php.

function(bitcoin_qml_configure_android_target target)
  if(COMMAND qt_policy)
    qt_policy(SET QTP0002 NEW)
  endif()

  foreach(var CLIENT_VERSION_MAJOR CLIENT_VERSION_MINOR CLIENT_VERSION_BUILD)
    get_directory_property(${var} DIRECTORY "${PROJECT_SOURCE_DIR}/bitcoin" DEFINITION ${var})
  endforeach()

  set(BITCOIN_ANDROID_RELEASE_NUMBER "6" CACHE STRING "Android fork release sequence number")
  set(android_version_name "${CLIENT_VERSION_MAJOR}.${CLIENT_VERSION_MINOR}.${CLIENT_VERSION_BUILD}-android.${BITCOIN_ANDROID_RELEASE_NUMBER}")
  math(EXPR default_android_version_code
    "${CLIENT_VERSION_MAJOR} * 10000 + ${CLIENT_VERSION_MINOR} * 100 + ${CLIENT_VERSION_BUILD} + ${BITCOIN_ANDROID_RELEASE_NUMBER} - 1"
  )
  set(BITCOIN_ANDROID_PACKAGE_NAME "io.github.johnny9.bitcoincore" CACHE STRING "Android applicationId / package name")
  set(BITCOIN_ANDROID_VERSION_CODE "${default_android_version_code}" CACHE STRING "Android android:versionCode")
  set(BITCOIN_ANDROID_MIN_SDK_VERSION "28" CACHE STRING "Android minSdkVersion")
  set(BITCOIN_ANDROID_TARGET_SDK_VERSION "35" CACHE STRING "Android targetSdkVersion")

  set_target_properties(${target} PROPERTIES
    QT_ANDROID_PACKAGE_SOURCE_DIR "${PROJECT_SOURCE_DIR}/android"
    QT_ANDROID_PACKAGE_NAME "${BITCOIN_ANDROID_PACKAGE_NAME}"
    QT_ANDROID_MIN_SDK_VERSION "${BITCOIN_ANDROID_MIN_SDK_VERSION}"
    QT_ANDROID_TARGET_SDK_VERSION "${BITCOIN_ANDROID_TARGET_SDK_VERSION}"
    QT_ANDROID_VERSION_NAME "${android_version_name}"
    QT_ANDROID_VERSION_CODE "${BITCOIN_ANDROID_VERSION_CODE}"
    QT_QML_ROOT_PATH "${PROJECT_SOURCE_DIR}/qml"
  )

  if(DEFINED QT_ANDROID_EXTRA_LIBS AND NOT QT_ANDROID_EXTRA_LIBS STREQUAL "")
    set_property(TARGET ${target} APPEND PROPERTY
      QT_ANDROID_EXTRA_LIBS ${QT_ANDROID_EXTRA_LIBS}
    )
  endif()
endfunction()
