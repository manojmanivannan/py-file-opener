#!/usr/bin/env bash
set -euo pipefail

# Uninstaller for py-file-opener.

APP_NAME="py-file-opener"
DEFAULT_REPO="manojmanivannan/py-file-opener"
RC_START="# >>> py-file-opener >>>"
RC_END="# <<< py-file-opener <<<"

PREFIX="${PREFIX:-$HOME/.local}"
INSTALL_DIR="${INSTALL_DIR:-}"
SHELL_RC="${PY_FILE_OPENER_SHELL_RC:-}"
PURGE=0
TMP_DIR=""

cleanup() {
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<EOF
Uninstall $APP_NAME and remove the managed \`fo\` shell function block.

Usage:
  curl -fsSL https://raw.githubusercontent.com/$DEFAULT_REPO/main/uninstall.sh | bash
  curl -fsSL https://raw.githubusercontent.com/$DEFAULT_REPO/main/uninstall.sh | bash -s -- --purge
  ./uninstall.sh [--purge]

Options:
  --purge     Also remove frecency history cache (\${XDG_CACHE_HOME:-\$HOME/.cache}/$APP_NAME)
  -h, --help  Show this help message

Environment variables:
  PREFIX                   Installation prefix (default: \$HOME/.local)
  INSTALL_DIR              Virtualenv parent dir (default: \$PREFIX/share/$APP_NAME)
  PY_FILE_OPENER_SHELL_RC  Override shell rc file to clean (default: ~/.zshrc and ~/.bashrc)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --purge)
      PURGE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1 (run with --help for usage)"
      ;;
  esac
done

strip_shell_fn() {
  local rc_file="$1"
  if [[ ! -f "$rc_file" ]]; then
    return 1
  fi
  if ! grep -qxF "$RC_START" "$rc_file" || ! grep -qxF "$RC_END" "$rc_file"; then
    return 1
  fi

  if [[ -z "$TMP_DIR" ]]; then
    TMP_DIR="$(mktemp -d)"
  fi
  local out_tmp="$TMP_DIR/rc.out"

  awk -v start="$RC_START" -v end="$RC_END" '
    $0 == start {
      if (has_prev && prev != "") print prev
      has_prev = 0
      skip = 1
      next
    }
    skip && $0 == end {
      skip = 0
      next
    }
    !skip {
      if (has_prev) print prev
      prev = $0
      has_prev = 1
    }
    END {
      if (has_prev) print prev
    }
  ' "$rc_file" > "$out_tmp"

  cat "$out_tmp" > "$rc_file"
  printf 'Removed fo() shell function from %s\n' "$rc_file"
  return 0
}

main() {
  local prefix="${PREFIX%/}"
  local bin_link="$prefix/bin/$APP_NAME"
  local install_dir="${INSTALL_DIR:-$prefix/share/$APP_NAME}"
  install_dir="${install_dir%/}"
  local venv_dir="$install_dir/venv"
  local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/$APP_NAME"

  local removed=0

  if [[ -e "$bin_link" || -L "$bin_link" ]]; then
    rm -f "$bin_link"
    printf 'Removed %s\n' "$bin_link"
    removed=1
  fi

  if [[ -d "$venv_dir" ]]; then
    rm -rf "$venv_dir"
    rmdir "$install_dir" 2>/dev/null || true
    printf 'Removed %s\n' "$venv_dir"
    removed=1
  fi

  if [[ -n "$SHELL_RC" ]]; then
    if strip_shell_fn "$SHELL_RC"; then
      removed=1
    fi
  else
    local rc_candidate
    for rc_candidate in "${ZDOTDIR:-$HOME}/.zshrc" "$HOME/.bashrc"; do
      if strip_shell_fn "$rc_candidate"; then
        removed=1
      fi
    done
  fi

  if [[ "$PURGE" -eq 1 && -d "$cache_dir" ]]; then
    rm -rf "$cache_dir"
    printf 'Removed cache %s\n' "$cache_dir"
    removed=1
  elif [[ -d "$cache_dir" ]]; then
    printf 'History cache left intact at %s (re-run with --purge to remove it).\n' "$cache_dir"
  fi

  if [[ "$removed" -eq 0 ]]; then
    printf '%s was not found under %s.\n' "$APP_NAME" "$prefix"
  else
    printf 'Uninstalled %s.\n' "$APP_NAME"
  fi
}

main
