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

# "Habit Tracker" in the app menu: the same widget, opened in its own window (pin it to the taskbar like any app)
APPS="$HOME/.local/share/applications"
ICONS="$HOME/.local/share/icons/hicolor/scalable/apps"
mkdir -p "$APPS" "$ICONS"
cp plasmoid/icon.svg "$ICONS/habit-tracker.svg"
if command -v plasmawindowed >/dev/null 2>&1; then
  cat > "$APPS/habit-tracker.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Habit Tracker
GenericName=Habit tracker
Comment=Your habits as contribution grids: check in, see streaks
Exec=plasmawindowed dev.habittracker.widget
Icon=habit-tracker
Terminal=false
StartupNotify=true
Categories=Utility;Qt;KDE;
Keywords=habit;streak;tracker;goals;
DESKTOP
  update-desktop-database "$APPS" 2>/dev/null || true
  gtk-update-icon-cache -q "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
  command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
  echo "Added Habit Tracker to the app menu (opens the widget in its own window)"
else
  echo "plasmawindowed not found (it comes with plasma-workspace), so no app-menu entry was added"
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
