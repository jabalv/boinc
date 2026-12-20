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
    ./Configure ios64-xcrun no-shared no-tests --prefix="$PREFIX" --openssldir="$PREFIX/ssl" \
        -miphoneos-version-min="$MINVER"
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

cmake_ios() {
    cmake -S "$1" -B "$1/build" -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos \
        -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET="$MINVER" \
        -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF "${@:2}"
    cmake --build "$1/build" -j"$JOBS"
    cmake --install "$1/build"
}

fetch https://github.com/fmtlib/fmt/archive/refs/tags/12.2.1.tar.gz
cmake_ios "$WORK/fmt-12.2.1" -DFMT_TEST=OFF -DFMT_DOC=OFF

fetch https://libzip.org/download/libzip-1.11.4.tar.gz
cmake_ios "$WORK/libzip-1.11.4" -DBUILD_TOOLS=OFF -DBUILD_REGRESS=OFF -DBUILD_EXAMPLES=OFF \
    -DBUILD_DOC=OFF -DENABLE_BZIP2=OFF -DENABLE_LZMA=OFF -DENABLE_ZSTD=OFF \
    -DENABLE_OPENSSL=OFF -DENABLE_GNUTLS=OFF -DENABLE_MBEDTLS=OFF -DENABLE_COMMONCRYPTO=OFF

rm -rf "$WORK"
echo "dependencies installed to $PREFIX"
