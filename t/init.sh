# shellcheck shell=bash

# resolved at top level: inside a zsh function $0 is the function name
P6_CC_T_SCRIPT="$0"

main() {

	local root dfz common
	root=$(cd "$(dirname "$P6_CC_T_SCRIPT")/.." && pwd)
	dfz="${P6_DFZ_SRC_P6M7G8_DOTFILES_DIR:-$root/..}"
	common="$dfz/p6common"
	[ -d "$common/lib" ] || common="$root/p6common"
	. "$common/lib/_bootstrap.sh"
	p6_bootstrap "$common"

	# p6df-core is not there in GitHub's build: use stand-ins
	if [ -r "$dfz/p6df-core/lib/homebrew.zsh" ]; then
		. "$dfz/p6df-core/lib/homebrew.zsh"
	else
		p6df::core::homebrew::cli::brew::install() { brew install "$@"; }
		p6df::core::path::if() { :; }
	fi
	. "$root/init.zsh"

	# stubs on PATH that only record their arguments
	local tmp
	tmp=$(mktemp -d "${TMPDIR:-/tmp}/p6df-claudecode.XXXXXX")
	if [ -z "$tmp" ] || [ ! -d "$tmp" ]; then
		echo "Bail out! no temp dir"
		return 1
	fi
	mkdir "$tmp/bin"
	printf '%s\n' '#!/bin/sh' 'printf "brew %s\n" "$*" >>"$STUB_LOG"' 'exit 0' >"$tmp/bin/brew"
	printf '%s\n' '#!/bin/sh' 'printf "claude %s\n" "$*" >>"$STUB_LOG"' \
		'if [ ! -t 0 ]; then' \
		'  while IFS= read -r line; do printf "stdin: %s\n" "$line" >>"$STUB_LOG"; done' \
		'fi' 'exit 0' >"$tmp/bin/claude"
	chmod +x "$tmp/bin/brew" "$tmp/bin/claude"
	PATH="$tmp/bin:$PATH"
	STUB_LOG="$tmp/log"
	export STUB_LOG

	p6_test_setup "7"

	p6_test_start "init.zsh has valid zsh syntax"
	(
		p6_test_run "zsh -n $root/init.zsh"
		p6_test_assert_run_rc "syntax valid" 0
	)
	p6_test_finish

	p6_test_start "external::brews installs once, with no extra install word"
	(
		: >"$STUB_LOG"
		p6df::modules::claudecode::external::brews >/dev/null 2>&1
		p6_test_assert_eq "$(sed -n 1p "$STUB_LOG")" "brew install claude-cmd" "first formula"
		p6_test_assert_eq "$(tail -n 1 "$STUB_LOG")" "brew install --cask claude-code" "last cask"
		p6_test_assert_eq "$(grep -c 'install install' "$STUB_LOG")" "0" "no doubled install"
	)
	p6_test_finish

	p6_test_start "clcat feeds the file to claude --print on stdin"
	(
		: >"$STUB_LOG"
		printf 'hello\n' >"$tmp/prompt.txt"
		p6df::modules::claudecode::cat "$tmp/prompt.txt"
		p6_test_assert_eq "$(cat "$STUB_LOG")" "claude --print
stdin: hello" "claude args and stdin"
	)
	p6_test_finish

	p6_test_start "clcat without a readable file fails"
	(
		p6_test_run "p6df::modules::claudecode::cat $tmp/missing.txt"
		p6_test_assert_run_rc "missing file" 1
	)
	p6_test_finish

	p6_test_start "clx runs claude --print once per input line"
	(
		: >"$STUB_LOG"
		printf 'one "q" two\nthree\n' | p6df::modules::claudecode::xargs
		p6_test_assert_eq "$(cat "$STUB_LOG")" 'claude --print one "q" two
claude --print three' "one call per line"
	)
	p6_test_finish

	rm -rf "$tmp"
	p6_test_teardown
}

main "$@"
