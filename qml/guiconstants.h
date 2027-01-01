// Copyright (c) 2011-2024 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_GUICONSTANTS_H
#define BITCOIN_QML_GUICONSTANTS_H

#include <cstdint>

#define QAPP_ORG_NAME "johnny9"
#define QAPP_ORG_DOMAIN "johnny9.github.io"
#define QAPP_APP_NAME_DEFAULT "gui-qml-android"
#define QAPP_APP_NAME_TESTNET "gui-qml-android-testnet"
#define QAPP_APP_NAME_TESTNET4 "gui-qml-android-testnet4"
#define QAPP_APP_NAME_SIGNET "gui-qml-android-signet"
#define QAPP_APP_NAME_REGTEST "gui-qml-android-regtest"

// One gigabyte (GB) in bytes.
inline constexpr uint64_t GB_BYTES{1000000000};

// Default prune target displayed in QML settings (GB).
inline constexpr int DEFAULT_PRUNE_TARGET_GB{2};

// Approximate mainnet basic compact block filter index size (GB).
inline constexpr int ASSUMED_BLOCK_FILTER_INDEX_SIZE_GB{13};

#endif // BITCOIN_QML_GUICONSTANTS_H
