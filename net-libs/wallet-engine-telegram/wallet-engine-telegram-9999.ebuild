# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.96.1"
inherit cargo edo flag-o-matic tdesktop-pin

DESCRIPTION="Cross-platform wallet engine for TON written in Rust (Telegram patchset)"
HOMEPAGE="https://github.com/i582/wallet-engine"

S="${WORKDIR}/wallet-engine"

SV="${PV}"

LICENSE="|| ( Apache-2.0 MIT )"
LICENSE+="
	Apache-2.0 BSD CC0-1.0 CDLA-Permissive-2.0 ISC MIT MPL-2.0
	Unicode-3.0
"
LICENSE+=" Apache-2.0 MIT MPL-2.0 Unicode-3.0"
SLOT="0/${SV}"
RESTRICT="test"

src_unpack() {
	tdesktop-pin_fetch_recipe
	tdesktop-pin_fetch patches "${WORKDIR}/patches"
	tdesktop-pin_fetch wallet-engine "${S}"

	git -C "${S}" apply "${WORKDIR}/patches/wallet-engine.patch" || die

	local distdir=${PORTAGE_ACTUAL_DISTDIR:-${DISTDIR}}
	: "${ECARGO_REGISTRY_DIR:=${distdir}/cargo-registry}"

	mkdir -p "${ECARGO_VENDOR}" "${ECARGO_HOME}" || die
	addwrite "${ECARGO_REGISTRY_DIR}"
	mkdir -p "${ECARGO_REGISTRY_DIR}" || die

	CARGO_HOME="${ECARGO_REGISTRY_DIR}" edo "${CARGO}" vendor \
		--manifest-path "${S}/Cargo.toml" \
		--sync "${S}/bindgen/cpp/bindgen/Cargo.toml" \
		"${ECARGO_VENDOR}" > /dev/null

	cargo_gen_config
}

src_compile() {
	RUSTFLAGS+=" -C strip=none"
	local -x LDFLAGS=${LDFLAGS}
	filter-ldflags -s -Wl,-s -Wl,--strip-all

	append-ldflags -Wl,-soname,libwallet_engine-telegram.so.${SV}
	cargo_src_compile

	mkdir -p bindings/cpp || die
	cargo_env edo "${CARGO}" run \
		--manifest-path bindgen/cpp/bindgen/Cargo.toml --locked -- \
		--library --out-dir bindings/cpp \
		"$(cargo_target_dir)/libwallet_engine.so"
	[[ -s bindings/cpp/wallet_engine.cpp ]] ||
		die "no C++ bindings were generated"
}

src_install() {
	einstalldocs
	newlib.so "$(cargo_target_dir)/libwallet_engine.so" libwallet_engine-telegram.so.${SV}
	dosym libwallet_engine-telegram.so.${SV} /usr/$(get_libdir)/libwallet_engine-telegram.so

	insinto /usr/include/wallet_engine-telegram
	doins bindings/cpp/*.hpp
	doins bindings/cpp/*.cpp
}
