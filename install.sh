#!/bin/bash
# Installs or updates Aureole, its tracker gnomon and the Omarchy bar icon.
#   curl -fsSL https://raw.githubusercontent.com/lkzwieder/aureole/main/install.sh | bash
set -euo pipefail

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
fail() { echo "aureole: $*" >&2; exit 1; }

# A function, so a download cut short runs nothing.
main() {
  local github=https://github.com/lkzwieder plugin=lkzwieder.aureole
  local packages=(git base-devel cmake qt6-base qt6-declarative qt6-svg)
  local app

  (( EUID != 0 )) || fail "run this as your user, not as root"
  command -v pacman >/dev/null || fail "this installer needs Omarchy or Arch Linux"

  if ! pacman -Q "${packages[@]}" &>/dev/null; then
    say "Installing build dependencies"
    sudo pacman -S --needed --noconfirm "${packages[@]}"
  fi

  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  for app in gnomon aureole; do
    say "Building $app"
    git clone --quiet --depth 1 "$github/$app.git" "$work/$app"
    "$work/$app/bin/build" >"$work/$app.log" 2>&1 || { tail -30 "$work/$app.log" >&2; fail "could not build $app"; }
    cmake --install "$work/$app/build" --prefix "$HOME/.local" >/dev/null
  done

  say "Starting the tracker"
  systemctl --user daemon-reload
  systemctl --user enable gnomon-tracker.service
  systemctl --user restart gnomon-tracker.service

  if command -v omarchy >/dev/null; then
    say "Adding the bar icon"
    if [[ -d $HOME/.config/omarchy/plugins/$plugin ]]; then
      omarchy plugin update "$plugin" --yes || echo "The bar icon was left as it is."
    else
      omarchy plugin add "$github/aureole.git" --enable --yes
    fi
  fi

  say "Done. Open Aureole from the launcher (Super + Space)."
  echo "Time per website is optional: ~/.local/bin/gnomon browser install"
}

main
