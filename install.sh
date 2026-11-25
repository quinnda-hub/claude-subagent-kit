#!/usr/bin/env bash
# Install or update the Claude Code subagent kit in a project.
#
#   install.sh [--force] [--dry-run] [--roles FILE] PROJECT_DIR
#
# Writes into PROJECT_DIR:
#   .claude/agents/<role>.md        rendered from agents/*.md with model/effort
#   .claude/delegation.md           standing delegation guidance
#   .claude/subagent-roles.conf     per-project model/effort (created once, never overwritten)
#   CLAUDE.md                       gets an `@.claude/delegation.md` import if missing
#   .claude/.subagent-kit.sha256    checksums of what the kit wrote (commit it too)
#
# Re-run after editing the project's subagent-roles.conf or updating the kit.
# A generated file that was edited by hand since the kit last wrote it
# is left alone and its diff shown, unless --force is given.
set -euo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
force=0 dry=0 roles_arg="" project=""

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force) force=1 ;;
    --dry-run) dry=1 ;;
    --roles) roles_arg="${2:?--roles needs a file}"; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "unknown option: $1" >&2; usage 1 ;;
    *) [[ -z "$project" ]] || { echo "only one PROJECT_DIR allowed" >&2; exit 1; }; project="$1" ;;
  esac
  shift
done
[[ -n "$project" ]] || usage 1
[[ -d "$project" ]] || { echo "not a directory: $project" >&2; exit 1; }
project="$(cd "$project" && pwd)"
[[ "$project" != "$kit" ]] || { echo "refusing to install into the kit itself" >&2; exit 1; }

claude_dir="$project/.claude"
project_roles="$claude_dir/subagent-roles.conf"
# Checksums of the files this script last wrote, so a later run can tell a
# file it generated (safe to regenerate) from one someone edited by hand.
manifest="$claude_dir/.subagent-kit.sha256"
skipped=0

say() { if (( dry )); then printf '[dry-run] '; fi; printf '%-10s %s\n' "$1" "$2"; }
sha() { sha256sum "$1" | cut -d' ' -f1; }
last_written() { [[ -f "$manifest" ]] && awk -v p="$1" '$2 == p { print $1 }' "$manifest"; }
record() {
  (( dry )) && return
  { [[ -f "$manifest" ]] && awk -v p="$2" '$2 != p' "$manifest"; echo "$(sha "$1") $2"; } > "$manifest.new"
  mv "$manifest.new" "$manifest"
}

# put_file SRC DEST: write SRC to DEST unless DEST has local edits.
put_file() {
  local src="$1" dest="$2" rel="${2#"$project"/}"
  if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then
    say unchanged "$rel"; record "$dest" "$rel"; return
  fi
  if [[ -f "$dest" ]] && [[ "$(sha "$dest")" != "$(last_written "$rel")" ]] && (( ! force )); then
    say SKIPPED "$rel (edited since the kit wrote it; re-run with --force to overwrite)"
    diff -u --label "$rel (current)" --label "$rel (kit)" "$dest" "$src" | sed 's/^/    /' || true
    skipped=$((skipped + 1)); return
  fi
  local verb="created"; [[ -f "$dest" ]] && verb="updated"
  say "$verb" "$rel"
  (( dry )) || { mkdir -p "$(dirname "$dest")"; cp "$src" "$dest"; record "$dest" "$rel"; }
}

# --- roles ------------------------------------------------------------------
if [[ -n "$roles_arg" ]]; then
  roles="$roles_arg"
elif [[ -f "$project_roles" ]]; then
  roles="$project_roles"
else
  roles="$kit/roles.conf"
  say created ".claude/subagent-roles.conf (from kit defaults)"
  (( dry )) || { mkdir -p "$claude_dir"; cp "$kit/roles.conf" "$project_roles"; }
fi
[[ -f "$roles" ]] || { echo "roles file not found: $roles" >&2; exit 1; }

declare -A model effort
while read -r role m e _; do
  [[ -z "${role:-}" || "$role" == \#* ]] && continue
  [[ -n "${m:-}" && -n "${e:-}" ]] || { echo "bad line in $roles for role '$role' (need: role model effort)" >&2; exit 1; }
  case "$m" in haiku|sonnet|opus|fable|inherit|claude-*) ;; *) echo "warning: unrecognized model '$m' for $role" >&2 ;; esac
  case "$e" in low|medium|high|xhigh|max|-) ;; *) echo "warning: unrecognized effort '$e' for $role" >&2 ;; esac
  model[$role]="$m"; effort[$role]="$e"
done < "$roles"

# A role added to the kit after the project's roles file was created: use the
# kit default, and append it to the project's own roles file so it can be tuned.
for tpl in "$kit"/agents/*.md; do
  role="$(basename "$tpl" .md)"
  [[ -n "${model[$role]:-}" ]] && continue
  line="$(awk -v r="$role" '$1 == r' "$kit/roles.conf")"
  [[ -n "$line" ]] || { echo "role '$role' missing from $roles and from the kit's roles.conf" >&2; exit 1; }
  read -r _ m e _ <<< "$line"
  model[$role]="$m"; effort[$role]="$e"
  if [[ "$roles" == "$project_roles" ]]; then
    say updated ".claude/subagent-roles.conf (added new role '$role' with kit default $m/$e)"
    (( dry )) || printf '%s\n' "$line" >> "$project_roles"
  else
    echo "note: role '$role' missing from $roles; using kit default $m/$e" >&2
  fi
done

# --- agents -----------------------------------------------------------------
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
for tpl in "$kit"/agents/*.md; do
  role="$(basename "$tpl" .md)"
  awk -v m="${model[$role]}" -v e="${effort[$role]}" '
    $0 == "model: {{model}}"   { if (m != "-") print "model: " m;  next }
    $0 == "effort: {{effort}}" { if (e != "-") print "effort: " e; next }
    { print }' "$tpl" > "$tmp/$role.md"
  put_file "$tmp/$role.md" "$claude_dir/agents/$role.md"
done
for role in "${!model[@]}"; do
  [[ -f "$kit/agents/$role.md" ]] || echo "warning: role '$role' in $roles has no kit template; ignored" >&2
done

# --- delegation guidance + CLAUDE.md import ---------------------------------
put_file "$kit/delegation.md" "$claude_dir/delegation.md"

claude_md="$project/CLAUDE.md"
import_line="@.claude/delegation.md"
if [[ -f "$claude_md" ]] && grep -qxF "$import_line" "$claude_md"; then
  say unchanged "CLAUDE.md (already imports delegation guidance)"
else
  block=$'\n'"$import_line"$'\n\n'"## Project delegation notes"$'\n\n'"- Keep in the lead (unresolved judgment specific to this project): TODO"$'\n'"- Independent review requirement: TODO (link the project rule, or delete this line)"$'\n'
  if [[ -f "$claude_md" ]]; then
    say updated "CLAUDE.md (appended delegation import and notes stub)"
    (( dry )) || printf '%s' "$block" >> "$claude_md"
  else
    say created CLAUDE.md
    if (( ! dry )); then
      if [[ -f "$project/AGENTS.md" ]]; then { echo "@AGENTS.md"; printf '%s' "$block"; }; else printf '%s' "${block#$'\n'}"; fi > "$claude_md"
    fi
  fi
fi

(( skipped == 0 )) || { echo; echo "$skipped file(s) skipped because they have local changes."; exit 2; }
