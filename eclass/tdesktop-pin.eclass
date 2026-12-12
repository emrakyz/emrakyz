# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

case ${EAPI} in
	8) ;;
	*) die "${ECLASS}: EAPI ${EAPI:-0} not supported" ;;
esac

if [[ -z ${_TDESKTOP_PIN_ECLASS} ]]; then
_TDESKTOP_PIN_ECLASS=1

: "${TDESKTOP_REPO_URI:=https://github.com/telegramdesktop/tdesktop.git}"

: "${TDESKTOP_BRANCH:=dev}"

: "${TDESKTOP_RECIPE:=Telegram/build/docker/centos_env/Dockerfile}"

PROPERTIES+=" live"
BDEPEND="dev-vcs/git"

_tdesktop-pin_git() {
	git -C "${1}" -c advice.detachedHead=false "${@:2}"
}

tdesktop-pin_fetch_recipe() {
	debug-print-function ${FUNCNAME} "$@"

	[[ ${EVCS_OFFLINE} ]] && die "${ECLASS} does not keep anything to work offline with"

	local dest="${WORKDIR}/tdesktop"
	einfo "Fetching ${TDESKTOP_RECIPE} from ${TDESKTOP_REPO_URI} (${TDESKTOP_BRANCH})"
	git -c init.defaultBranch=master init -q "${dest}" || die
	_tdesktop-pin_git "${dest}" remote add origin "${TDESKTOP_REPO_URI}" || die
	_tdesktop-pin_git "${dest}" sparse-checkout set --no-cone \
		"/${TDESKTOP_RECIPE}" || die
	_tdesktop-pin_git "${dest}" fetch -q --depth=1 --filter=blob:none \
		origin "${TDESKTOP_BRANCH}" || die "fetching ${TDESKTOP_REPO_URI} failed"
	_tdesktop-pin_git "${dest}" checkout -q FETCH_HEAD || die
	[[ -s ${dest}/${TDESKTOP_RECIPE} ]] || die "${TDESKTOP_RECIPE} is missing"
}

tdesktop-pin_fetch() {
	debug-print-function ${FUNCNAME} "$@"

	[[ ${EVCS_OFFLINE} ]] && die "${ECLASS} does not keep anything to work offline with"

	local name=${1} dest=${2}
	local recipe=${3:-${WORKDIR}/tdesktop/${TDESKTOP_RECIPE}}
	[[ -f ${recipe} ]] || die "${recipe} not found"

	local pin
	read -r -a pin < <(awk -v name="${name}" '
		$1 == "git" && $2 == "init" { cur = ($3 == name) }
		!cur || $1 != "git" { next }
		$2 == "remote" && $3 == "add" { url = $5 }
		$2 == "sparse-checkout" && $3 == "set" {
			for (i = 4; i <= NF; i++) if ($i !~ /^-/) paths = paths " " $i
		}
		$2 == "fetch" { print url, $NF paths; exit }
	' "${recipe}")

	local url=${pin[0]} commit=${pin[1]} paths=( "${pin[@]:2}" )
	if [[ ${url} != https://* || ! ${commit} =~ ^[0-9a-f]{40}$ ]]; then
		eerror "No pinned commit found for '${name}' in ${TDESKTOP_RECIPE}."
		eerror "Telegram Desktop has changed how its dependencies are built,"
		eerror "${CATEGORY}/${PF} needs to be adapted."
		die "unable to find the pinned commit of ${name}"
	fi

	einfo "Fetching ${name}: ${url} @ ${commit}"
	git -c init.defaultBranch=master init -q "${dest}" || die
	_tdesktop-pin_git "${dest}" remote add origin "${url}" || die
	local filter=()
	if [[ ${#paths[@]} -gt 0 ]]; then
		_tdesktop-pin_git "${dest}" sparse-checkout set --cone "${paths[@]}" || die
		filter=( --filter=blob:none )
	fi
	_tdesktop-pin_git "${dest}" fetch -q --depth=1 "${filter[@]}" \
		origin "${commit}" || die "fetching ${name} failed"
	_tdesktop-pin_git "${dest}" checkout -q FETCH_HEAD || die
}

fi
