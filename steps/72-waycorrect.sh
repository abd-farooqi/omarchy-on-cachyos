# desc: Set up waycorrect automatic Wayland autocorrect daemon and dictionaries

[[ ${WAYCORRECT:-y} == y ]] || { info "Waycorrect disabled in answers; skipping."; return 0; }

wsrc="$REPO_DIR/optional/waycorrect"
data_dir="$HOME/.local/share/waycorrect"
venv_dir="$data_dir/venv"
venv_py="$venv_dir/bin/python"
bin_dst="$HOME/.local/bin/waycorrect"
service_dst="$HOME/.config/systemd/user/waycorrect.service"

# 1. Lightweight isolated Python venv (evdev + symspellpy).
if [[ ! -x $venv_py ]] || ! "$venv_py" -c 'import evdev, symspellpy' >/dev/null 2>&1; then
  run mkdir -p "$data_dir"
  if have uv; then
    run uv venv "$venv_dir"
    retry 3 run uv pip install --python "$venv_py" evdev symspellpy
  else
    have python3 || die "python3 is missing (needed for waycorrect)"
    run python3 -m venv "$venv_dir"
    retry 3 run "$venv_py" -m pip install --quiet --upgrade evdev symspellpy
  fi
fi

# 2. Build curated SCOWL + cspell-dicts validation and misspelling dictionaries.
#    Non-fatal if offline: waycorrect still runs using SymSpell's bundled 82k list.
if [[ ! -s $data_dir/valid_words.txt || ! -s $data_dir/misspellings.tsv ]]; then
  if have unmunch; then
    info "Building curated SCOWL + cspell-dicts dictionaries for waycorrect…"
    retry 3 run "$venv_py" "$wsrc/build-waycorrect-dicts.py" ||
      warn "Could not download waycorrect dictionaries (offline?); retry later with: $venv_py $wsrc/build-waycorrect-dicts.py"
  else
    warn "unmunch (hunspell) not installed; skipping SCOWL dictionary expansion for waycorrect."
  fi
fi

# 3. Install waycorrect executable with portable shebang pointing to this user's venv.
tmp_bin=$(mktemp)
{
  printf '#!%s\n' "$venv_py"
  tail -n +2 "$wsrc/waycorrect"
} >"$tmp_bin"
chmod +x "$tmp_bin"
install_file "$tmp_bin" "$bin_dst"
rm -f "$tmp_bin"

# 4. Install systemd user service (enabled in steps/80-system.sh, started here if in session).
install_file "$wsrc/waycorrect.service" "$service_dst"

if ! (( DRY_RUN )) && systemctl --user daemon-reload 2>/dev/null; then
  run systemctl --user enable waycorrect.service || warn "Could not enable waycorrect.service"
  if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && -n ${WAYLAND_DISPLAY:-} ]]; then
    run systemctl --user restart waycorrect.service || warn "Could not start waycorrect.service"
  fi
fi

ok "Waycorrect installed"
