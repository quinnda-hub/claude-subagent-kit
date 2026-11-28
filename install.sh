#!/usr/bin/env bash
# Install or update the Claude Code subagent kit in a project.
#
# Run it from the project, without cloning the kit:
#   curl -fsSL https://raw.githubusercontent.com/quinnda-hub/claude-subagent-kit/main/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- --dry-run      # pass options after `-s --`
# or from a clone of the kit:
#   path/to/claude-subagent-kit/install.sh [OPTIONS] [PROJECT_DIR]
#
# The whole script is wrapped in main() so bash has read all of it before
# anything runs; a command that reads stdin cannot swallow the rest of a
# piped script.
set -euo pipefail

main() {
  local repo="${SUBAGENT_KIT_REPO:-quinnda-hub/claude-subagent-kit}"
  local ref="${SUBAGENT_KIT_REF:-main}" ref_given=0
  local force=0 dry=0 yes=0 roles_arg="" project=""

  usage() {
    cat <<'EOF'
Install or update the Claude Code subagent kit in a project.

Usage: install.sh [OPTIONS] [PROJECT_DIR]
       curl -fsSL https://raw.githubusercontent.com/quinnda-hub/claude-subagent-kit/main/install.sh | bash -s -- [OPTIONS]

PROJECT_DIR defaults to the Git repository you are in (or the current
directory outside one).

Options:
  -y, --yes      ask nothing; accept every default
  --dry-run      show what would change, write nothing
  --force        overwrite generated files that were edited by hand
  --roles FILE   read models and effort from FILE for this run
  --ref REF      kit branch, tag or commit to download (default: main)
  -h, --help     show this help

Writes into the project:
  .claude/agents/<role>.md        rendered from the kit's agents/*.md
  .claude/delegation.md           standing delegation guidance
  .claude/subagent-roles.conf     per-project model/effort (created once)
  .claude/.subagent-kit.sha256    checksums of what the kit wrote
  CLAUDE.md                       gets an `@.claude/delegation.md` import
  .gitignore                      optionally gets /local/ (researcher notes)

Re-run to update after the kit changes or after editing subagent-roles.conf.
Files edited by hand since the kit wrote them are never overwritten silently:
you are asked, or, without a terminal, they are skipped (exit status 2).
EOF
  }

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --force) force=1 ;;
      --dry-run) dry=1 ;;
      -y|--yes) yes=1 ;;
      --roles) roles_arg="${2:?--roles needs a file}"; shift ;;
      --ref) ref="${2:?--ref needs a branch, tag or commit}"; ref_given=1; shift ;;
      -h|--help) usage; return 0 ;;
      -*) echo "unknown option: $1" >&2; usage >&2; return 1 ;;
      *) [[ -z "$project" ]] || { echo "only one PROJECT_DIR allowed" >&2; return 1; }; project="$1" ;;
    esac
    shift
  done
  [[ -z "$roles_arg" ]] || roles_arg="$(cd "$(dirname "$roles_arg")" && pwd)/$(basename "$roles_arg")"

  # --- questions ------------------------------------------------------------
  # Questions go to the terminal, not stdin, which is the script itself when
  # piped from curl. Without a terminal (CI, --yes) every default is taken.
  local interactive=0
  if (( ! yes )) && { : < /dev/tty; } 2>/dev/null; then interactive=1; fi
  ask() {  # ask PROMPT DEFAULT -> prints the answer
    local reply=""
    if (( interactive )); then read -r -p "$1" reply < /dev/tty || reply=""; fi
    printf '%s' "${reply:-$2}"
  }
  confirm() {  # confirm PROMPT y|n
    local hint="[y/N]"; [[ "$2" == y ]] && hint="[Y/n]"
    [[ "$(ask "$1 $hint " "$2")" =~ ^[Yy] ]]
  }

  # --- project --------------------------------------------------------------
  if [[ -z "$project" ]]; then
    project="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
  fi
  [[ -d "$project" ]] || { echo "not a directory: $project" >&2; return 1; }
  project="$(cd "$project" && pwd)"

  local tmp; tmp="$(mktemp -d)"
  trap "rm -rf '$tmp'" EXIT

  # --- kit source -----------------------------------------------------------
  # A clone of the kit uses its own files; a piped script, or --ref, downloads
  # the kit's tarball from GitHub.
  local kit="" self="${BASH_SOURCE[0]:-}"
  if (( ! ref_given )) && [[ -n "$self" && -f "$self" && -d "$(dirname "$self")/agents" ]]; then
    kit="$(cd "$(dirname "$self")" && pwd)"
    [[ "$project" != "$kit" ]] || { echo "refusing to install into the kit itself" >&2; return 1; }
  else
    command -v curl >/dev/null && command -v tar >/dev/null || { echo "curl and tar are needed to download the kit" >&2; return 1; }
    kit="$tmp/kit"; mkdir -p "$kit"
    echo "Downloading the kit ($repo@$ref)..."
    curl -fsSL "https://codeload.github.com/$repo/tar.gz/$ref" | tar -xz -C "$kit" --strip-components=1 \
      || { echo "could not download $repo@$ref" >&2; return 1; }
  fi
  [[ -f "$kit/roles.conf" && -f "$kit/delegation.md" ]] && compgen -G "$kit/agents/*.md" >/dev/null \
    || { echo "kit at $kit is incomplete (need agents/*.md, roles.conf, delegation.md)" >&2; return 1; }

  echo "Installing the Claude Code subagent kit into $project"
  if (( interactive )) && ! confirm "Continue?" y; then echo "Nothing changed."; return 0; fi
  (( ! dry )) || echo "(dry run: nothing will be written)"
  echo

  local claude_dir="$project/.claude"
  local project_roles="$claude_dir/subagent-roles.conf"
  # Checksums of the files this script last wrote, so a later run can tell a
  # file it generated (safe to regenerate) from one someone edited by hand.
  local manifest="$claude_dir/.subagent-kit.sha256"
  local skipped=0

  say() { if (( dry )); then printf '[dry-run] '; fi; printf '%-10s %s\n' "$1" "$2"; }
  sha() { sha256sum "$1" | cut -d' ' -f1; }
  last_written() { [[ -f "$manifest" ]] && awk -v p="$1" '$2 == p { print $1 }' "$manifest"; }
  record() {
    (( dry )) && return
    { [[ -f "$manifest" ]] && awk -v p="$2" '$2 != p' "$manifest"; echo "$(sha "$1") $2"; } > "$manifest.new"
    mv "$manifest.new" "$manifest"
  }
  show_diff() { diff -u --label "$2 (yours)" --label "$2 (kit)" "$1" "$3" | sed 's/^/    /' || true; }

  # put_file SRC DEST: write SRC to DEST unless DEST has local edits.
  put_file() {
    local src="$1" dest="$2" rel="${2#"$project"/}" a
    if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then
      say unchanged "$rel"; record "$dest" "$rel"; return
    fi
    if [[ -f "$dest" ]] && [[ "$(sha "$dest")" != "$(last_written "$rel")" ]] && (( ! force )); then
      if (( interactive && ! dry )); then
        while :; do
          a="$(ask "$rel was edited since the kit wrote it. [k]eep yours, [o]verwrite with the kit's, show [d]iff? [k] " k)"
          case "$a" in
            [Oo]*) break ;;
            [Dd]*) show_diff "$dest" "$rel" "$src" ;;
            *) say kept "$rel (your edits)"; return ;;
          esac
        done
      else
        say SKIPPED "$rel (edited since the kit wrote it; re-run with --force to overwrite)"
        show_diff "$dest" "$rel" "$src"
        skipped=$((skipped + 1)); return
      fi
    fi
    local verb="created"; [[ -f "$dest" ]] && verb="updated"
    say "$verb" "$rel"
    (( dry )) || { mkdir -p "$(dirname "$dest")"; cp "$src" "$dest"; record "$dest" "$rel"; }
  }

  check_role() {  # check_role ROLE MODEL EFFORT: warn on unknown values
    case "$2" in haiku|sonnet|opus|fable|inherit|claude-*) ;; *) echo "warning: unrecognized model '$2' for $1" >&2 ;; esac
    case "$3" in low|medium|high|xhigh|max|-) ;; *) echo "warning: unrecognized effort '$3' for $1" >&2 ;; esac
  }
  # A tier cell is MODEL/EFFORT, MODEL alone, =/EFFORT, or = (no override).
  # Per-call models take aliases only, so full IDs and inherit are rejected.
  tier_model() { printf '%s' "${1%%/*}"; }
  tier_effort() { if [[ "$1" == */* ]]; then printf '%s' "${1#*/}"; else printf '='; fi; }
  check_tier() {  # check_tier ROLE TIER CELL: warn on unknown values
    case "$(tier_model "$3")" in haiku|sonnet|opus|fable|=) ;;
      *) echo "warning: $2 model for $1 must be haiku, sonnet, opus, fable or =, got '$(tier_model "$3")'" >&2 ;; esac
    case "$(tier_effort "$3")" in low|medium|high|xhigh|max|=) ;;
      *) echo "warning: $2 effort for $1 must be low, medium, high, xhigh, max or =, got '$(tier_effort "$3")'" >&2 ;; esac
  }
  role_line() { printf '%-14s %-8s %-8s %-14s %s\n' "$1" "$2" "$3" "$4" "$5"; }
  kit_tiers() {  # kit_tiers ROLE -> "ROUTINE HARD" from the kit's roles.conf
    awk -v r="$1" '$1 == r { print ($4 == "" || $4 ~ /^#/ ? "=" : $4), ($5 == "" || $5 ~ /^#/ ? "=" : $5); f = 1 }
                   END { if (!f) print "= =" }' "$kit/roles.conf"
  }

  # --- roles ----------------------------------------------------------------
  local roles role m e r h line raw
  if [[ -n "$roles_arg" ]]; then
    roles="$roles_arg"
  elif [[ -f "$project_roles" ]]; then
    roles="$project_roles"
  else
    roles="$tmp/roles.conf"
    cp "$kit/roles.conf" "$roles"
    if (( interactive )); then
      echo "Default model and effort for each role (standard tier), with the routine and hard tier overrides:"
      awk '!/^#/ && NF { printf "  %-14s %-8s %-8s %-14s %s\n", $1, $2, $3, $4, $5 }' "$kit/roles.conf"
      if ! confirm "Use these defaults?" y; then
        echo "Models: haiku, sonnet, opus, fable, inherit or a full model ID. Effort: low, medium, high, xhigh, max, or - to leave it out."
        echo "(Tier overrides keep the kit's values; edit .claude/subagent-roles.conf and re-run to change them.)"
        { grep '^#' "$kit/roles.conf"
          while read -r role m e r h _; do
            [[ -z "${role:-}" || "$role" == \#* ]] && continue
            m="$(ask "  $role model [$m]: " "$m")"
            e="$(ask "  $role effort [$e]: " "$e")"
            check_role "$role" "$m" "$e"
            role_line "$role" "$m" "$e" "$r" "$h"
          done < "$kit/roles.conf"
        } > "$roles.new"
        mv "$roles.new" "$roles"
      fi
    fi
    say created ".claude/subagent-roles.conf"
    (( dry )) || { mkdir -p "$claude_dir"; cp "$roles" "$project_roles"; }
  fi
  [[ -f "$roles" ]] || { echo "roles file not found: $roles" >&2; return 1; }

  local -A model effort routine hard
  local -a order=() untiered=()
  while read -r role m e r h _; do
    [[ -z "${role:-}" || "$role" == \#* ]] && continue
    [[ -n "${m:-}" && -n "${e:-}" ]] || { echo "bad line in $roles for role '$role' (need: role model effort [routine hard])" >&2; return 1; }
    [[ "${r:-}" != \#* ]] || r=""
    [[ -n "${r:-}" && "${h:-}" != \#* ]] || h=""
    if [[ -z "${h:-}" ]]; then  # written before the kit had tier columns
      local kr kh; read -r kr kh <<< "$(kit_tiers "$role")"
      r="${r:-$kr}"; h="$kh"; untiered+=("$role")
    fi
    check_role "$role" "$m" "$e"; check_tier "$role" routine "$r"; check_tier "$role" hard "$h"
    model[$role]="$m"; effort[$role]="$e"; routine[$role]="$r"; hard[$role]="$h"; order+=("$role")
  done < "$roles"

  # Give lines without tier columns the kit's, keeping everything else.
  if (( ${#untiered[@]} )); then
    if [[ "$roles" == "$project_roles" ]]; then
      say updated ".claude/subagent-roles.conf (added the kit's routine/hard tiers for: ${untiered[*]})"
      if (( ! dry )); then
        while IFS= read -r raw || [[ -n "$raw" ]]; do
          read -r role m e r h _ <<< "$raw"
          if [[ -n "${role:-}" && "$role" != \#* && -n "${routine[$role]:-}" ]] && [[ -z "${h:-}" || "$h" == \#* || "${r:-}" == \#* ]]; then
            line="$(role_line "$role" "$m" "$e" "${routine[$role]}" "${hard[$role]}")"
            [[ "$raw" != *"#"* ]] || line+="  #${raw#*#}"
            printf '%s\n' "$line"
          else
            printf '%s\n' "$raw"
          fi
        done < "$project_roles" > "$project_roles.new"
        mv "$project_roles.new" "$project_roles"
      fi
    else
      echo "note: no tier columns in $roles for: ${untiered[*]}; using the kit's" >&2
    fi
  fi

  # A role added to the kit after the project's roles file was created: use
  # the kit default (or ask), and append it to the project's own roles file.
  local tpl
  for tpl in "$kit"/agents/*.md; do
    role="$(basename "$tpl" .md)"
    [[ -n "${model[$role]:-}" ]] && continue
    line="$(awk -v r="$role" '$1 == r' "$kit/roles.conf")"
    [[ -n "$line" ]] || { echo "role '$role' missing from $roles and from the kit's roles.conf" >&2; return 1; }
    read -r _ m e _ <<< "$line"
    read -r r h <<< "$(kit_tiers "$role")"
    if [[ "$roles" == "$project_roles" ]]; then
      if (( interactive )); then
        echo "The kit has a new role, '$role'."
        m="$(ask "  $role model [$m]: " "$m")"
        e="$(ask "  $role effort [$e]: " "$e")"
        check_role "$role" "$m" "$e"
      fi
      say updated ".claude/subagent-roles.conf (added role '$role': $m/$e, routine $r, hard $h)"
      (( dry )) || role_line "$role" "$m" "$e" "$r" "$h" >> "$project_roles"
    else
      echo "note: role '$role' missing from $roles; using kit default $m/$e, routine $r, hard $h" >&2
    fi
    model[$role]="$m"; effort[$role]="$e"; routine[$role]="$r"; hard[$role]="$h"; order+=("$role")
  done

  # --- agents ---------------------------------------------------------------
  mkdir -p "$tmp/out"
  for tpl in "$kit"/agents/*.md; do
    role="$(basename "$tpl" .md)"
    awk -v m="${model[$role]}" -v e="${effort[$role]}" '
      $0 == "model: {{model}}"   { if (m != "-") print "model: " m;  next }
      $0 == "effort: {{effort}}" { if (e != "-") print "effort: " e; next }
      { print }' "$tpl" > "$tmp/out/$role.md"
    put_file "$tmp/out/$role.md" "$claude_dir/agents/$role.md"
  done
  for role in "${!model[@]}"; do
    [[ -f "$kit/agents/$role.md" ]] || echo "warning: role '$role' in $roles has no kit template; ignored" >&2
  done

  # --- delegation guidance + CLAUDE.md import -------------------------------
  # The {{tier_table}} line becomes the per-call model/effort for each role.
  tier_cell() {  # tier_cell CELL -> what the lead passes on the Agent call
    local tm te out=""
    tm="$(tier_model "$1")"; te="$(tier_effort "$1")"
    [[ "$tm" == "=" ]] || out="model \`$tm\`"
    [[ "$te" == "=" ]] || out+="${out:+, }effort \`$te\`"
    printf '%s' "${out:-no override}"
  }
  {
    echo "| Role | Routine | Standard (frontmatter) | Hard |"
    echo "| --- | --- | --- | --- |"
    for role in "${order[@]}"; do
      [[ -f "$kit/agents/$role.md" ]] || continue
      line="\`${model[$role]}\`"; [[ "${effort[$role]}" == "-" ]] || line+=", \`${effort[$role]}\`"
      printf '| `%s` | %s | no override (%s) | %s |\n' "$role" "$(tier_cell "${routine[$role]}")" "$line" "$(tier_cell "${hard[$role]}")"
    done
  } > "$tmp/tiers.md"
  awk -v f="$tmp/tiers.md" '$0 == "{{tier_table}}" { while ((getline l < f) > 0) print l; next } { print }' \
    "$kit/delegation.md" > "$tmp/out/delegation.md"
  put_file "$tmp/out/delegation.md" "$claude_dir/delegation.md"

  local claude_md="$project/CLAUDE.md" import_line="@.claude/delegation.md"
  if [[ -f "$claude_md" ]] && grep -qxF "$import_line" "$claude_md"; then
    say unchanged "CLAUDE.md (already imports delegation guidance)"
  else
    local lead="TODO" review="TODO (link the project rule, or delete this line)"
    if (( interactive )); then
      echo
      echo "CLAUDE.md gets a short 'Project delegation notes' section. Leave an answer blank to fill it in later."
      lead="$(ask "  Areas the main session keeps rather than delegating (e.g. public API, database migrations): " "TODO")"
      review="$(ask "  Independent review requirement (a rule or link; blank uses delegation.md's default): " "")"
    fi
    local block=$'\n'"$import_line"$'\n\n'"## Project delegation notes"$'\n\n'"- Keep in the lead (unresolved judgment specific to this project): $lead"$'\n'
    [[ -z "$review" ]] || block+="- Independent review requirement: $review"$'\n'
    if [[ -f "$claude_md" ]]; then
      say updated "CLAUDE.md (appended delegation import and notes)"
      (( dry )) || printf '%s' "$block" >> "$claude_md"
    else
      say created CLAUDE.md
      if (( ! dry )); then
        if [[ -f "$project/AGENTS.md" ]]; then { echo "@AGENTS.md"; printf '%s' "$block"; }; else printf '%s' "${block#$'\n'}"; fi > "$claude_md"
      fi
    fi
  fi

  # --- researcher's local/ folder -------------------------------------------
  if [[ -n "${model[researcher]:-}" ]] && git -C "$project" rev-parse --git-dir >/dev/null 2>&1 \
     && ! git -C "$project" check-ignore -q local/ 2>/dev/null; then
    echo
    if confirm "The researcher keeps private study material in local/. Add /local/ to .gitignore?" y; then
      say updated ".gitignore (added /local/)"
      if (( ! dry )); then
        local gi="$project/.gitignore"
        [[ ! -s "$gi" || -z "$(tail -c1 "$gi")" ]] || echo >> "$gi"
        echo "/local/" >> "$gi"
      fi
    else
      say skipped ".gitignore (the researcher will add /local/ to .git/info/exclude when it first runs)"
    fi
  fi

  echo
  if (( skipped )); then
    echo "$skipped file(s) skipped because they have local changes."
    return 2
  fi
  (( dry )) || echo "Done. Commit .claude/, CLAUDE.md and .gitignore so teammates and cloud sessions get the same setup."
}

main "$@"
