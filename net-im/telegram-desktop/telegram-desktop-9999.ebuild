# Copyright 2020-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

RUST_MIN_VER="1.96.1"

inherit cargo edo xdg cmake python-any-r1 optfeature flag-o-matic git-r3
inherit tdesktop-pin

DESCRIPTION="Official desktop client for Telegram"
HOMEPAGE="https://desktop.telegram.org https://github.com/telegramdesktop/tdesktop"

EGIT_REPO_URI="https://github.com/telegramdesktop/tdesktop.git"
EGIT_BRANCH="dev"
EGIT_SUBMODULES=(
	'*'
	'-Telegram/ThirdParty/GSL'
	'-Telegram/ThirdParty/QR'
	'-Telegram/ThirdParty/TooManyCooks'
	'-Telegram/ThirdParty/cld3'
	'-Telegram/ThirdParty/expected'
	'-Telegram/ThirdParty/fcitx5-qt'
	'-Telegram/ThirdParty/hime'
	'-Telegram/ThirdParty/hunspell'
	'-Telegram/ThirdParty/kcoreaddons'
	'-Telegram/ThirdParty/kimageformats'
	'-Telegram/ThirdParty/libcbor'
	'-Telegram/ThirdParty/libfido2'
	'-Telegram/ThirdParty/lz4'
	'-Telegram/ThirdParty/nimf'
	'-Telegram/ThirdParty/range-v3'
	'-Telegram/ThirdParty/xxHash'
	'-Telegram/ThirdParty/patches'
	'-Telegram/ThirdParty/nova-safe/tests/test262'
	'-Telegram/ThirdParty/widget-sandbox/packages/ios/*'
	'-cmake/external/glib/cppgir/expected-lite'
)

RUST_S="${WORKDIR}/rust"
RUST_OUT="${RUST_S}/out"

LICENSE="BSD GPL-3-with-openssl-exception LGPL-2+"
LICENSE+="
	Apache-2.0 BSD CC0-1.0 CDLA-Permissive-2.0 GPL-3+ ISC MIT MPL-2.0
	Unicode-3.0
"
SLOT="0"
IUSE="dbus enchant +fonts screencast wayland webkit +X"

CDEPEND="
	!net-im/telegram-desktop-bin
	app-arch/lz4:=
	dev-cpp/abseil-cpp:=
	dev-cpp/ada:=
	dev-cpp/cld3:=
	dev-cpp/toomanycooks
	dev-libs/glib:2
	dev-libs/libfido2:=
	dev-libs/openssl:=
	dev-libs/qr-code-generator:=
	dev-libs/xxhash
	>=dev-qt/qtbase-6.11:6=[dbus?,gui,network,opengl,ssl,wayland?,widgets]
	>=dev-qt/qtimageformats-6.11:6
	>=dev-qt/qtsvg-6.11:6
	kde-frameworks/kcoreaddons:6
	media-libs/libjpeg-turbo:=
	media-libs/openal
	media-libs/opus
	media-libs/rnnoise:=
	>=media-libs/tg_owt-0_pre20261209:=[screencast=,X=]
	>=media-video/ffmpeg-6:=[opus,vpx,x264]
	net-libs/tdlib:=[tde2e]
	sys-apps/hwloc:=
	virtual/minizip:=
	x11-libs/pango
	>=app-text/hunspell-1.7:=
	enchant? ( app-text/enchant:= )
	webkit? ( wayland? (
		>=dev-qt/qtdeclarative-6.11:6
		>=dev-qt/qtwayland-6.11:6[compositor(+),qml]
	) )
"
RDEPEND="${CDEPEND}
	webkit? ( || ( net-libs/webkit-gtk:4.1 net-libs/webkit-gtk:6 ) )
"
DEPEND="${CDEPEND}
	>=dev-cpp/cppgir-2.0_p20240315
	dev-cpp/expected
	dev-cpp/expected-lite
	>=dev-cpp/ms-gsl-4.1.0
	dev-cpp/range-v3
	>=dev-libs/protobuf-21.12
"
BDEPEND="
	${PYTHON_DEPS}
	>=dev-build/cmake-3.16
	>=dev-cpp/cppgir-2.0_p20260226
	dev-qt/qtshadertools
	>=dev-util/gdbus-codegen-2.80.5-r1
	virtual/pkgconfig
	webkit? ( wayland? ( dev-util/wayland-scanner ) )
"
# NOTE: dev-cpp/expected-lite used indirectly by a dev-cpp/cppgir header file
# NOTE: sys-apps/hwloc is depended upon by dev-cpp/toomanycooks, but needs to
#       cause SLOT rebuilds here, as dev-cpp/toomanycooks is header-only
# NOTE: gui-libs/tlottie and net-libs/wallet-engine-telegram are not used
#       here, they are part of the Rust archive mentioned above
# NOTE: tgcalls follows the development of media-libs/tg_owt closely, the
#       live ebuild of it builds the commit that this package is pinned to

PATCHES=(
	"${FILESDIR}"/tdesktop-5.7.2-cstring.patch
	"${FILESDIR}"/tdesktop-5.8.3-cstdint.patch
	"${FILESDIR}"/tdesktop-5.14.3-system-cppgir.patch
)

pkg_pretend() {
	if [[ ${MERGE_TYPE} != binary ]]; then
		if has ccache ${FEATURES}; then
			ewarn "ccache does not work with ${PN} out of the box"
			ewarn "due to usage of precompiled headers"
			ewarn "check bug https://bugs.gentoo.org/715114 for more info"
			ewarn
		fi
	fi
}

pkg_setup() {
	python-any-r1_pkg_setup
	rust_pkg_setup
}

tdesktop_cargo_vendor() {
	local distdir=${PORTAGE_ACTUAL_DISTDIR:-${DISTDIR}}
	: "${ECARGO_REGISTRY_DIR:=${distdir}/cargo-registry}"
	local offline=${ECARGO_OFFLINE:-${EVCS_OFFLINE}}

	mkdir -p "${ECARGO_VENDOR}" "${ECARGO_HOME}" || die
	addwrite "${ECARGO_REGISTRY_DIR}"
	mkdir -p "${ECARGO_REGISTRY_DIR}" || die

	local manifest sync=()
	for manifest in "${@:2}"; do
		sync+=( --sync "${manifest}" )
	done

	CARGO_HOME="${ECARGO_REGISTRY_DIR}" edo "${CARGO}" vendor --locked \
		${offline:+--offline} --manifest-path "${1}" "${sync[@]}" \
		"${ECARGO_VENDOR}" > /dev/null

	cargo_gen_config
}

src_unpack() {
	git-r3_src_unpack

	local recipe="${S}/${TDESKTOP_RECIPE}"
	mkdir -p "${RUST_S}" || die
	tdesktop-pin_fetch patches "${RUST_S}/patches" "${recipe}"

	local crate_s="${RUST_S}/tdesktop_rust"
	mkdir -p "${crate_s}/src" || die
	cp "${RUST_S}"/patches/tdesktop_rust/Cargo.{toml,lock} "${crate_s}/" || die

	# Its dependencies are found through paths, e.g. "../tmath/ffi"
	local name
	for name in $(sed -n 's:.*path *= *"\.\./\([^/"]\+\).*:\1:p' \
		"${crate_s}/Cargo.toml" | sort -u)
	do
		tdesktop-pin_fetch "${name}" "${RUST_S}/${name}" "${recipe}"
	done
	[[ -d ${RUST_S}/wallet-engine ]] || die "wallet-engine is not a dependency?"

	# Needs to be done here, the patch adds the C++ binding generator
	git -C "${RUST_S}/wallet-engine" apply \
		"${RUST_S}/patches/wallet-engine.patch" || die

	# A crate that does nothing but re-export its dependencies
	for name in $(sed -n '/^\[dependencies\]/,/^\[/s/^\([[:alnum:]_-]\+\) *=.*/\1/p' \
		"${crate_s}/Cargo.toml")
	do
		echo "pub use ::${name//-/_};"
	done > "${crate_s}/src/lib.rs" || die
	[[ -s ${crate_s}/src/lib.rs ]] || die "no dependencies found in Cargo.toml"

	tdesktop_cargo_vendor \
		"${crate_s}/Cargo.toml" \
		"${RUST_S}/wallet-engine/bindgen/cpp/bindgen/Cargo.toml" \
		"${S}/Telegram/ThirdParty/twidget/rust/Cargo.toml"
}

src_prepare() {
	find -type f \( -name 'CMakeLists.txt' -o -name '*.cmake' \) \
		\! -path './cmake/external/qt/package.cmake' \
		-print0 | xargs -0 sed -i \
		-e '/pkg_check_modules(/s/[^ ]*)/REQUIRED &/' \
		-e '/find_package(/s/)/ REQUIRED)/' \
		-e '/find_library(/s/)/ REQUIRED)/' \
		-e '/find_path(/s/)/ REQUIRED)/' || die
	sed -e '/find_package(lz4 /d' -i cmake/external/lz4/CMakeLists.txt || die
	sed -e '/find_package(xxHash /d' -i cmake/external/xxhash/CMakeLists.txt || die
	sed -e '/find_package(minizip /d' -i cmake/external/minizip/CMakeLists.txt || die
	sed -e '/find_package(Opus /d' -i cmake/external/opus/CMakeLists.txt || die

	find Telegram/ThirdParty -mindepth 1 -maxdepth 1 -type d -empty -delete || die

	: > cmake/external/openh264/CMakeLists.txt || die
	: > cmake/external/vpx/CMakeLists.txt || die

	: > cmake/external/dispatch/CMakeLists.txt || die

	if ! use dbus; then
		sed -e '/find_package(Qt[^ ]* OPTIONAL_COMPONENTS/s/DBus *//' \
			-i cmake/external/qt/package.cmake || die
	fi

	if ! use webkit || ! use wayland; then
		sed -e 's/QT_CONFIG(wayland_compositor_quick)/0/' \
			-i Telegram/lib_webview/webview/platform/linux/webview_linux_compositor.h || die
	fi

	if true; then
		sed -e '/find_package(KF${QT_VERSION_MAJOR}WindowSystem /d' \
			-i Telegram/lib_base/CMakeLists.txt || die
	fi

	cmake_src_prepare
}

tdesktop_rust_build() {
	local -x CARGO_TARGET_DIR="${RUST_S}/target"

	local rustflags=${RUSTFLAGS}
	RUSTFLAGS+=" -C strip=none"
	local -x LDFLAGS=${LDFLAGS}
	filter-ldflags -s -Wl,-s -Wl,--strip-all

	local lib="$(cargo_target_dir)/libtdesktop_rust"
	mkdir -p "${RUST_OUT}"/lib \
		"${RUST_OUT}"/include/{tlottie,wallet_engine,tinyasr,tinylid,tmath,tmarkdown} || die

	pushd "${RUST_S}/tdesktop_rust" > /dev/null || die
	cargo_env edo "${CARGO}" rustc --locked --lib $(usex debug "" --release) \
		--crate-type staticlib --crate-type cdylib
	cargo_env edo "${CARGO}" run --locked \
		--manifest-path "${RUST_S}/wallet-engine/bindgen/cpp/bindgen/Cargo.toml" -- \
		--library --out-dir "${RUST_OUT}/include/wallet_engine" "${lib}.so"
	popd > /dev/null || die
	RUSTFLAGS=${rustflags}

	[[ -s ${RUST_OUT}/include/wallet_engine/wallet_engine.cpp ]] ||
		die "no C++ bindings were generated for wallet-engine"
	cp "${lib}.a" "${RUST_OUT}/lib/" || die

	cp "${RUST_S}"/tlottie/include/tlottie.h "${RUST_OUT}"/include/tlottie/ || die
	cp "${RUST_S}"/tinyasr/include/tinyasr.h "${RUST_OUT}"/include/tinyasr/ || die
	cp "${RUST_S}"/tinylid/include/tinylid.h "${RUST_OUT}"/include/tinylid/ || die
	cp "${RUST_S}"/tmarkdown/include/tmarkdown.h "${RUST_OUT}"/include/tmarkdown/ || die
	cp "${RUST_S}"/tmath/include/tmath.h "${RUST_OUT}"/include/tmath/ || die
	cp -R "${RUST_S}"/tmath/replay/. "${RUST_OUT}"/include/tmath/ || die
}

src_configure() {
	tdesktop_rust_build

	export XDG_DATA_DIRS="${ESYSROOT}/usr/share"

	filter-flags -fno-delete-null-pointer-checks

	append-cppflags -DNDEBUG

	local no_webkit_wayland=$(use webkit && use wayland && echo no || echo yes)
	local use_webkit_wayland=$(use webkit && use wayland && echo yes || echo no)
	local mycmakeargs=(
		-DQT_VERSION_MAJOR=6
		-DDESKTOP_APP_DISABLE_QT_PLUGINS=ON

		-DDESKTOP_APP_USE_PACKAGED_FONTS=$(usex !fonts)

		-DCMAKE_DISABLE_PRECOMPILE_HEADERS=OFF

		-DCMAKE_DISABLE_FIND_PACKAGE_Qt6Quick=${no_webkit_wayland}
		-DCMAKE_DISABLE_FIND_PACKAGE_Qt6QuickWidgets=${no_webkit_wayland}
		-DCMAKE_DISABLE_FIND_PACKAGE_Qt6WaylandCompositor=${no_webkit_wayland}

		-DCMAKE_REQUIRE_FIND_PACKAGE_Qt6DBus=$(usex dbus)
		-DCMAKE_REQUIRE_FIND_PACKAGE_Qt6Quick=${use_webkit_wayland}
		-DCMAKE_REQUIRE_FIND_PACKAGE_Qt6QuickWidgets=${use_webkit_wayland}
		-DCMAKE_REQUIRE_FIND_PACKAGE_Qt6WaylandCompositor=${use_webkit_wayland}

		-DDESKTOP_APP_TDESKTOP_RUST_LIBRARY="${RUST_OUT}/lib/libtdesktop_rust.a"
		-DDESKTOP_APP_TLOTTIE_INCLUDE_DIR="${RUST_OUT}/include/tlottie"
		-DDESKTOP_APP_WALLET_ENGINE_INCLUDE_DIR="${RUST_OUT}/include/wallet_engine"
		-DDESKTOP_APP_TINYASR_INCLUDE_DIR="${RUST_OUT}/include/tinyasr"
		-DDESKTOP_APP_TINYLID_INCLUDE_DIR="${RUST_OUT}/include/tinylid"
		-DDESKTOP_APP_TMATH_INCLUDE_DIR="${RUST_OUT}/include/tmath"
		-DDESKTOP_APP_TMARKDOWN_INCLUDE_DIR="${RUST_OUT}/include/tmarkdown"
	)

	if [[ -n ${MY_TDESKTOP_API_ID} && -n ${MY_TDESKTOP_API_HASH} ]]; then
		einfo "Found custom API credentials"
		mycmakeargs+=(
			-DTDESKTOP_API_ID="${MY_TDESKTOP_API_ID}"
			-DTDESKTOP_API_HASH="${MY_TDESKTOP_API_HASH}"
		)
	else
		mycmakeargs+=(
			-DTDESKTOP_API_ID="611335"
			-DTDESKTOP_API_HASH="d524b414d21f4d37f08684c1df41ac9c"
		)
	fi

	cmake_src_configure
}

src_compile() {
	cmake_build $("${CMAKE_BINARY}" --build "${BUILD_DIR}" -t help | sed -n '/^[^/]*_cppgir:/s/:.*//p')
	cmake_build
	cmake_build
}

pkg_postinst() {
	xdg_pkg_postinst
	if ! use X && ! use screencast; then
		ewarn "both the 'X' and 'screencast' USE flags are disabled, screen sharing won't work!"
		ewarn
	fi
	optfeature_header
	optfeature "AVIF, HEIF and JpegXL image support" kde-frameworks/kimageformats:6[avif,heif,jpegxl]
}
