#!/bin/bash
set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
USAGE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/usage"
mkdir -p "$USAGE_DIR"

flags=()
only=()
forward_except=()
declare -A excluded

while (( $# > 0 )); do
  case "$1" in
  --force | --limits-only) flags+=("$1") ;;
  --except)
    excluded[$2]=1
    forward_except+=(--except "$2")
    shift
    ;;
  *) only+=("$1") ;;
  esac
  shift
done

want_agy=0
if [[ -z ${excluded[agy]:-} ]]; then
  if (( ${#only[@]} == 0 )); then
    want_agy=1
  else
    for candidate in "${only[@]}"; do
      if [[ $candidate == "agy" ]]; then
        want_agy=1
        break
      fi
    done
  fi
fi

other_only=()
for candidate in "${only[@]}"; do
  [[ $candidate == "agy" ]] || other_only+=("$candidate")
done

run_agy() {
  local record tmp
  if ! record=$("$SCRIPT_DIR/omarchy-agent-usage-agy" "${flags[@]}") || [[ -z $record ]] || ! jq -e . >/dev/null 2>&1 <<<"$record"; then
    echo "usage-update.sh: agy collector failed" >&2
    return 1
  fi
  tmp=$(mktemp "$USAGE_DIR/.agy.XXXXXX")
  printf '%s\n' "$record" >"$tmp"
  mv "$tmp" "$USAGE_DIR/agy.json"
}

pids=()
if (( want_agy == 1 )); then
  run_agy &
  pids+=($!)
fi

if (( ${#only[@]} == 0 )); then
  omarchy-agent-usage-update "${flags[@]}" "${forward_except[@]}" --except agy &
  pids+=($!)
elif (( ${#other_only[@]} > 0 )); then
  omarchy-agent-usage-update "${flags[@]}" "${forward_except[@]}" "${other_only[@]}" &
  pids+=($!)
fi

status=0
for pid in "${pids[@]}"; do
  wait "$pid" || status=1
done

exit $status
