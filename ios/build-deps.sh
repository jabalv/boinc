#!/bin/bash
# Cross-compile BOINC's C dependencies (OpenSSL, c-ares, curl) for iphoneos arm64.
# Static libraries only, installed into PREFIX. Fork-only experiment.
set -euo pipefail

PREFIX="$(mkdir -p "${1:?usage: build-deps.sh PREFIX}" && cd "$1" && pwd)"
WORK="$(mktemp -d)"
JOBS="$(sysctl -n hw.ncpu)"
HOST=aarch64-apple-darwin
MINVER=15.0
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CC_IOS="xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=$MINVER"
IOS_CFLAGS="-arch arm64 -isysroot $SDK -miphoneos-version-min=$MINVER -O2 -I$PREFIX/include"
IOS_LDFLAGS="-arch arm64 -isysroot $SDK -miphoneos-version-min=$MINVER -L$PREFIX/lib"

fetch() {
    curl -fsSL "$1" | tar -xz -C "$WORK"
}

fetch https://github.com/openssl/openssl/releases/download/openssl-4.0.2/openssl-4.0.2.tar.gz
(
    cd "$WORK/openssl-4.0.2"
    ./Configure ios64-xcrun no-shared no-tests --prefix="$PREFIX" --openssldir="$PREFIX/ssl"
    make -j"$JOBS" build_libs
    make install_dev
)

fetch https://github.com/c-ares/c-ares/releases/download/v1.34.8/c-ares-1.34.8.tar.gz
(
    cd "$WORK/c-ares-1.34.8"
    CC="$CC_IOS" CFLAGS="$IOS_CFLAGS" LDFLAGS="$IOS_LDFLAGS" \
        ./configure --host="$HOST" --prefix="$PREFIX" --disable-shared --enable-static
    make -j"$JOBS"
    make install
)

fetch https://curl.se/download/curl-8.21.0.tar.gz
(
    cd "$WORK/curl-8.21.0"
    CC="$CC_IOS" CFLAGS="$IOS_CFLAGS" LDFLAGS="$IOS_LDFLAGS" \
        ./configure --host="$HOST" --prefix="$PREFIX" --disable-shared --enable-static \
        --with-openssl="$PREFIX" --enable-ares="$PREFIX" \
        --without-libpsl --without-libidn2 --without-nghttp2 --without-brotli \
        --without-zstd --without-ngtcp2 --without-nghttp3 --without-quiche \
        --disable-ldap --disable-ldaps --disable-manual
    make -j"$JOBS" || { grep -n -B3 -A10 -E "prototyped|socket" config.log | tail -150; exit 1; }
    make install
)

rm -rf "$WORK"
echo "dependencies installed to $PREFIX"
