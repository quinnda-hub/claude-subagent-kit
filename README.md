# Claude Code subagent kit

Project-agnostic subagent roles and standing delegation guidance for Claude Code, extracted from the fps-videogame setup.

| Role | Purpose | Default model / effort |
| --- | --- | --- |
| `scoper` | Read-only reconnaissance before planning; returns a cited brief | haiku / medium |
| `researcher` | Outside-reference rounds (docs, papers, talks, footage, measured values) saved as private study material under `local/` | opus / medium |
| `implementer` | Multi-file or multi-cycle changes once the approach is decided | sonnet / medium |
| `reviewer` | Independent review of consequential changes | opus / medium |
| `shipper` | Commit / push / PR, only when asked; never merges | haiku / low |

## Files

- `agents/*.md`: agent definitions, with `{{model}}` and `{{effort}}` placeholders in the frontmatter.
- `roles.conf`: the default model and effort for each role.
- `delegation.md`: when the lead session delegates, what goes in a handoff, and how it checks the work that comes back.
- `install.sh`: renders all of the above into a project.

## Install into a project

```bash
~/Programming/claude-subagent-kit/install.sh --dry-run path/to/project   # preview
~/Programming/claude-subagent-kit/install.sh path/to/project
```

This writes `.claude/agents/`, `.claude/delegation.md`, `.claude/subagent-roles.conf` and `.claude/.subagent-kit.sha256`. It also adds `@.claude/delegation.md` to the project's `CLAUDE.md`, creating `CLAUDE.md` (with `@AGENTS.md`, when that file exists) if there isn't one. Commit all of them so teammates and cloud sessions get the same setup.

Then fill in the `## Project delegation notes` stub in `CLAUDE.md`:

- **Keep in the lead:** this project's judgment-heavy areas, which `delegation.md` refers to. For fps-videogame these are "the Haskell/native ownership boundary or FFI, simulation determinism, networking state machines".
- **Independent review requirement:** link the project's rule if it has one. Otherwise the generic fallback in `delegation.md` applies.

## Change models or effort for a project

Edit `<project>/.claude/subagent-roles.conf` and re-run `install.sh`. Use `-` as the effort to leave the field out. The install never overwrites an existing roles file; when the kit gains a role, its default line is appended to the project's file. To use a different roles file for one run, pass `--roles FILE`.

## Update a project after changing the kit

Re-run `install.sh`. The script keeps checksums of what it last wrote. Files that still match are regenerated. A file that was edited by hand is skipped, its diff is printed, and the script exits with status 2. To take the kit's version anyway, add `--force`. To keep the local edits, move them into the kit or into `CLAUDE.md`.

## Project-specific behavior

Put rules that apply to one project in that project's `CLAUDE.md` or `AGENTS.md`, not in the agent files. The agents already defer to "the project's instructions" and "the project's testing guidance". If a project really needs a different agent, edit its copy and leave it unmanaged; the script will skip it each time.

## Research material

The `researcher` writes only under `local/` (default `local/<topic>-reference/<lane>/`) and treats it as private study material. If `local/` is not already ignored by Git, it adds `/local/` to `.git/info/exclude`, which is per-clone; add `/local/` to the project's `.gitignore` if every clone should ignore it.

## Migrating fps-videogame

Its agents differ from the kit only in the wording that referred to that project (gates, the testing strategy's "Practical property workflow"), so `install.sh` will skip them. You can either:

1. Leave the agents as they are, or
2. Move the fps-specific lines (proportionality rule, gates) into its `CLAUDE.md` or `AGENTS.md`, run with `--force`, and replace the delegation section of its `CLAUDE.md` with the import plus its project notes.
