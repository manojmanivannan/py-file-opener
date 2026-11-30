#!/usr/bin/env bash
set -euo pipefail

# Installer for py-file-opener.
# Installs into an isolated virtual environment under $PREFIX/share/py-file-opener/venv
# and symlinks the CLI binary into $PREFIX/bin/py-file-opener.

APP_NAME="py-file-opener"
DEFAULT_REPO="manojmanivannan/py-file-opener"
MIN_PYTHON="3.9.2"
RC_START="# >>> py-file-opener >>>"
RC_END="# <<< py-file-opener <<<"

PREFIX="${PREFIX:-$HOME/.local}"
INSTALL_DIR="${INSTALL_DIR:-}"
REPO="${PY_FILE_OPENER_REPO:-$DEFAULT_REPO}"
REF="${PY_FILE_OPENER_REF:-main}"
REF_EXPLICIT="${PY_FILE_OPENER_REF+x}"
SOURCE="${PY_FILE_OPENER_SOURCE:-}"
INSTALLER="${PY_FILE_OPENER_INSTALLER:-auto}"
NO_SHELL_RC="${PY_FILE_OPENER_NO_SHELL_RC:-0}"
SHELL_RC="${PY_FILE_OPENER_SHELL_RC:-}"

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
Install $APP_NAME into an isolated Python virtual environment and add the
\`fo\` helper function to ~/.zshrc or ~/.bashrc.

Usage:
  curl -fsSL https://raw.githubusercontent.com/$DEFAULT_REPO/main/install.sh | bash
  curl -fsSL https://raw.githubusercontent.com/$DEFAULT_REPO/main/install.sh | bash -s -- --no-shell-rc
  ./install.sh [--no-shell-rc]

Options:
  --no-shell-rc  Skip adding the fo() function to ~/.bashrc or ~/.zshrc
  -h, --help     Show this help message

Environment variables:
  PREFIX                      Installation prefix (default: \$HOME/.local)
  INSTALL_DIR                 Virtualenv parent dir (default: \$PREFIX/share/$APP_NAME)
  PY_FILE_OPENER_REF          Git branch, tag, or commit to install (default: main)
  PY_FILE_OPENER_REPO         GitHub repository (default: $DEFAULT_REPO)
  PY_FILE_OPENER_SOURCE       Local source directory or archive path (skips download)
  PY_FILE_OPENER_INSTALLER    Backend to use: auto, uv, or pip (default: auto)
  PY_FILE_OPENER_NO_SHELL_RC  Set to 1 to skip editing shell rc files
  PY_FILE_OPENER_SHELL_RC     Override target shell rc file path
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-shell-rc)
      NO_SHELL_RC=1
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

abs_dir() {
  mkdir -p "$1"
  (cd "$1" && pwd)
}

abs_path() {
  local target="$1"
  if [[ -d "$target" ]]; then
    (cd "$target" && pwd)
  elif [[ -e "$target" ]]; then
    local dir base
    dir="$(cd "$(dirname "$target")" && pwd)"
    base="$(basename "$target")"
    printf '%s/%s\n' "$dir" "$base"
  else
    die "Source path not found: $target"
  fi
}

check_python3() {
  if ! command -v python3 >/dev/null 2>&1; then
    die "python3 is required (Python >= $MIN_PYTHON).
Install Python 3 first, e.g.:
  macOS:         brew install python
  Debian/Ubuntu: sudo apt install python3 python3-venv
  Fedora:        sudo dnf install python3"
  fi

  if ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9, 2) else 1)'; then
    local found_ver
    found_ver="$(python3 -c 'import sys; print(".".join(map(str, sys.version_info[:3])))')"
    die "Python >= $MIN_PYTHON is required (found $found_ver)."
  fi
}

BACKEND=""
PKG_SOURCE=""

resolve_installer() {
  case "$INSTALLER" in
    auto)
      if command -v uv >/dev/null 2>&1; then
        BACKEND="uv"
      else
        check_python3
        BACKEND="pip"
      fi
      ;;
    uv)
      if ! command -v uv >/dev/null 2>&1; then
        die "PY_FILE_OPENER_INSTALLER=uv was requested, but 'uv' is not on PATH."
      fi
      BACKEND="uv"
      ;;
    pip)
      check_python3
      BACKEND="pip"
      ;;
    *)
      die "Invalid PY_FILE_OPENER_INSTALLER: '$INSTALLER' (expected: auto, uv, or pip)"
      ;;
  esac
}

resolve_source() {
  if [[ -n "$SOURCE" ]]; then
    PKG_SOURCE="$(abs_path "$SOURCE")"
    return
  fi

  # If running from a local git checkout and no explicit remote ref was requested,
  # install from the local repository directory.
  if [[ -z "$REF_EXPLICIT" ]]; then
    local script_path="${BASH_SOURCE[0]:-}"
    if [[ -n "$script_path" && -f "$script_path" ]]; then
      local script_dir
      script_dir="$(cd "$(dirname "$script_path")" && pwd)"
      if [[ -f "$script_dir/pyproject.toml" ]] && grep -q 'name = "py-file-opener"' "$script_dir/pyproject.toml"; then
        PKG_SOURCE="$script_dir"
        return
      fi
    fi
  fi

  if ! command -v curl >/dev/null 2>&1; then
    die "'curl' is required to download $APP_NAME."
  fi

  TMP_DIR="$(mktemp -d)"
  local archive="$TMP_DIR/$APP_NAME.tar.gz"
  local url="https://github.com/$REPO/archive/$REF.tar.gz"

  printf 'Downloading %s (%s)...\n' "$APP_NAME" "$REF"
  if ! curl -fsSL "$url" -o "$archive"; then
    die "Failed to download $url"
  fi
  PKG_SOURCE="$archive"
}

print_path_hint() {
  local bin_dir="$1"
  local display_dir="$bin_dir"
  if [[ "$bin_dir" == "$HOME/"* ]]; then
    display_dir="\$HOME/${bin_dir#"$HOME/"}"
  fi

  local shell_name
  shell_name="$(basename "${SHELL:-}")"

  printf '\nWarning: %s is not in your PATH.\n' "$bin_dir"
  case "$shell_name" in
    zsh)
      printf 'Add it to ~/.zshrc:\n'
      printf '  echo '\''export PATH="%s:$PATH"'\'' >> ~/.zshrc && source ~/.zshrc\n' "$display_dir"
      ;;
    bash)
      printf 'Add it to ~/.bashrc:\n'
      printf '  echo '\''export PATH="%s:$PATH"'\'' >> ~/.bashrc && source ~/.bashrc\n' "$display_dir"
      ;;
    fish)
      printf 'Add it to your fish PATH:\n'
      printf '  fish_add_path "%s"\n' "$display_dir"
      ;;
    *)
      printf 'Add the following line to your shell configuration:\n'
      printf '  export PATH="%s:$PATH"\n' "$display_dir"
      ;;
  esac
}

check_optional_tools() {
  local missing=""
  command -v fzf >/dev/null 2>&1 || missing="${missing:+$missing }fzf"
  command -v bat >/dev/null 2>&1 || missing="${missing:+$missing }bat"

  if [[ -n "$missing" ]]; then
    printf '\nOptional companions not found on PATH: %s\n' "$missing"
    printf '  %s works without them, but fzf (fuzzy filtering) and bat (previews) improve the experience.\n' "$APP_NAME"
  fi
}

write_shell_fn_block() {
  cat <<'EOF'
# >>> py-file-opener >>>
fo() {
  local pattern="${1:?Usage: fo <pattern> [directory]}"
  local location="${2:-.}"
  if [[ ! -d "$location" ]]; then
    printf 'fo: directory not found: %s\n' "$location" >&2
    return 1
  fi
  location="$(cd "$location" && pwd)"

  local files=()
  local file
  while IFS= read -r -d '' file; do
    files+=("$file")
  done < <(
    find "$location" -mindepth 1 \
      \( -type d \( -name .git -o -name .hg -o -name .svn -o -name .bzr -o -name CVS -o -name .idea -o -name .tox -o -name .venv -o -name venv \) \) -prune \
      -o -type f -iname "*$pattern*" -print0
  )

  if [[ ${#files[@]} -eq 0 ]]; then
    printf 'No files found matching: "%s"\n' "$pattern" >&2
    return 1
  fi

  py-file-opener "${files[@]}"
}
# <<< py-file-opener <<<
EOF
}

detect_shell_rc() {
  if [[ -n "$SHELL_RC" ]]; then
    printf '%s\n' "$SHELL_RC"
    return
  fi

  local shell_name
  shell_name="$(basename "${SHELL:-}")"
  case "$shell_name" in
    zsh)
      printf '%s/.zshrc\n' "${ZDOTDIR:-$HOME}"
      ;;
    bash)
      printf '%s/.bashrc\n' "$HOME"
      ;;
    *)
      printf '\n'
      ;;
  esac
}

install_shell_fn() {
  if [[ "$NO_SHELL_RC" == "1" ]]; then
    return
  fi

  local rc_file
  rc_file="$(detect_shell_rc)"
  if [[ -z "$rc_file" ]]; then
    printf '\nNote: skipped adding fo() helper (automatic shell setup supports bash and zsh).\n'
    return
  fi

  if [[ -z "$TMP_DIR" ]]; then
    TMP_DIR="$(mktemp -d)"
  fi
  local block_tmp="$TMP_DIR/fo.block"
  local out_tmp="$TMP_DIR/rc.out"
  write_shell_fn_block > "$block_tmp"

  if [[ -f "$rc_file" ]] && grep -qxF "$RC_START" "$rc_file" && grep -qxF "$RC_END" "$rc_file"; then
    awk -v start="$RC_START" -v end="$RC_END" -v block_file="$block_tmp" '
      $0 == start {
        while ((getline line < block_file) > 0) print line
        close(block_file)
        skip = 1
        next
      }
      skip && $0 == end {
        skip = 0
        next
      }
      !skip { print }
    ' "$rc_file" > "$out_tmp"
    cat "$out_tmp" > "$rc_file"
    printf 'Updated fo() shell function in %s\n' "$rc_file"
  else
    mkdir -p "$(dirname "$rc_file")"
    if [[ -s "$rc_file" ]]; then
      if [[ -n "$(tail -c 1 "$rc_file" | tr -d '\n')" ]]; then
        printf '\n' >> "$rc_file"
      fi
      printf '\n' >> "$rc_file"
    fi
    cat "$block_tmp" >> "$rc_file"
    printf 'Added fo() shell function to %s (run '\''source %s'\'' or open a new shell to use it)\n' "$rc_file" "$rc_file"
  fi
}

main() {
  resolve_installer

  # Resolve and download package source before touching any existing install.
  resolve_source

  PREFIX="$(abs_dir "$PREFIX")"
  local bin_dir="${PREFIX%/}/bin"
  if [[ -z "$INSTALL_DIR" ]]; then
    INSTALL_DIR="${PREFIX%/}/share/$APP_NAME"
  fi
  INSTALL_DIR="$(abs_dir "$INSTALL_DIR")"
  local venv_dir="$INSTALL_DIR/venv"

  printf 'Installing %s into %s (using %s)...\n' "$APP_NAME" "$venv_dir" "$BACKEND"

  if [[ "$BACKEND" == "uv" ]]; then
    UV_NO_PROJECT=1 uv venv --clear --python ">=$MIN_PYTHON" --quiet "$venv_dir"
    UV_NO_PROJECT=1 uv pip install --python "$venv_dir/bin/python" --quiet "$PKG_SOURCE"
  else
    if ! python3 -m venv --clear "$venv_dir"; then
      die "Failed to create virtual environment at $venv_dir.
On Debian/Ubuntu, install python3-venv (e.g. 'sudo apt install python3-venv') or install uv."
    fi
    "$venv_dir/bin/python" -m pip install --quiet "$PKG_SOURCE"
  fi

  mkdir -p "$bin_dir"
  ln -sf "$venv_dir/bin/$APP_NAME" "$bin_dir/$APP_NAME"

  local installed_version
  installed_version="$("$bin_dir/$APP_NAME" --version)"
  printf 'Installed %s -> %s/%s\n' "$installed_version" "$bin_dir" "$APP_NAME"

  install_shell_fn

  if [[ ":$PATH:" != *":$bin_dir:"* ]]; then
    print_path_hint "$bin_dir"
  fi

  check_optional_tools
}

main
