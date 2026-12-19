#!/usr/bin/env bash
# Installs the `habit` command to ~/.local/bin, plus the KDE Plasma widget if Plasma is present.
set -e
cd "$(dirname "$0")"
mkdir -p "$HOME/.local/bin"
install -m 755 habit.py "$HOME/.local/bin/habit"
echo "Installed command: $HOME/.local/bin/habit"

if command -v kpackagetool6 >/dev/null 2>&1; then
  if kpackagetool6 -t Plasma/Applet -u plasmoid >/dev/null 2>&1; then
    echo "Updated Plasma widget (restart Plasma to see changes: systemctl --user restart plasma-plasmashell)"
  else
    kpackagetool6 -t Plasma/Applet -i plasmoid >/dev/null
    echo "Installed Plasma widget: right-click desktop > Add Widgets > search 'Habit Tracker'"
  fi
fi

# Make sure the shell can find the commands in ~/.local/bin (zsh, bash and fish), once
add_to_path() {
  local line='export PATH="$HOME/.local/bin:$PATH"' added=""
  for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
    if [ -f "$rc" ] && ! grep -qs '.local/bin' "$rc"; then
      printf '\n# added by the Jarvis / habit tracker installer\n%s\n' "$line" >> "$rc"; added=1
    fi
  done
  if command -v fish >/dev/null 2>&1; then
    mkdir -p "$HOME/.config/fish/conf.d"
    [ -f "$HOME/.config/fish/conf.d/local-bin.fish" ] || { echo 'fish_add_path -g $HOME/.local/bin' > "$HOME/.config/fish/conf.d/local-bin.fish"; added=1; }
  fi
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) echo; echo "Open a new terminal (or run: source ~/.zshrc) so the new commands are found." ;;
  esac
}
add_to_path
