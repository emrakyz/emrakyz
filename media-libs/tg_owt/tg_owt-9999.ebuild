# Copyright 2020-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake flag-o-matic tdesktop-pin

DESCRIPTION="WebRTC build for Telegram"
HOMEPAGE="https://github.com/desktop-app/tg_owt"

S="${WORKDIR}/${PN}"

LICENSE="BSD"
SLOT="0/${PV}"
IUSE="screencast +X"

RDEPEND="
	>=dev-cpp/abseil-cpp-20260107:=
	>=dev-libs/openssl-3:=
	dev-libs/protobuf:=
	media-libs/dav1d:=
	media-libs/libjpeg-turbo:=
	>=media-libs/libvpx-1.10.0:=
	media-libs/openh264:=
	>=media-libs/opus-1.5
	media-video/ffmpeg:=
	screencast? (
		dev-libs/glib:2
		>=media-video/pipewire-1.0.7:=
	)
	X? (
		x11-libs/libX11
		x11-libs/libXcomposite
		x11-libs/libXdamage
		x11-libs/libXext
		x11-libs/libXfixes
		x11-libs/libXrender
		x11-libs/libXrandr
		x11-libs/libXtst
	)
"
DEPEND="${RDEPEND}
	screencast? (
		media-libs/libglvnd[X]
		media-libs/mesa
		x11-libs/libdrm
	)
"
BDEPEND="
	virtual/pkgconfig
	X? ( x11-base/xorg-proto )
"

src_unpack() {
	tdesktop-pin_fetch_recipe
	tdesktop-pin_fetch tg_owt "${S}"

	git -C "${S}" submodule update --init --depth=1 \
		src/third_party/libyuv \
		src/third_party/libsrtp \
		src/third_party/sframe/src || die "fetching the submodules failed"
}

src_prepare() {
	sed -e '/include(cmake\/libabsl.cmake)/d' -i CMakeLists.txt || die

	sed -e '/pkg_check_modules(SRTP /d' -i cmake/external.cmake || die

	sed -e 's/absl::c_fill(\(std::span(data_)\.subspan(old_size)\), 0);/std::ranges::fill(\1, 0);/' \
		-i src/modules/video_coding/codecs/vp9/vp9_frame_buffer_pool.cc || die

	sed -i '/if (BUILD_SHARED_LIBS)/{n;n;s/WARNING/DEBUG/}' CMakeLists.txt || die

	find src/third_party -name CMakeLists.txt -delete || die

	cmake_src_prepare
}

src_configure() {
	append-cppflags '-DNDEBUG'

	local mycmakeargs=(
		-DTG_OWT_USE_X11=$(usex X)
		-DTG_OWT_USE_PIPEWIRE=$(usex screencast)
	)
	cmake_src_configure
}
