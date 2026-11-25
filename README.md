# Claude Code subagent kit

Project-agnostic subagent roles and standing delegation guidance for Claude Code, extracted from the fps-videogame setup.

| Role | Purpose | Default model / effort |
| --- | --- | --- |
| `scoper` | Read-only reconnaissance before planning; returns a cited brief | haiku / medium |
| `researcher` | Outside-reference rounds (docs, papers, talks, footage, measured values) saved as private study material under `local/` | opus / medium |
| `implementer` | Multi-file or multi-cycle changes once the approach is decided | sonnet / medium |
| `reviewer` | Independent review of consequential changes | opus / medium |
| `shipper` | Commit / push / PR, only when asked; never merges | haiku / low |

## Install into a project

From inside the project, no clone needed:

```bash
curl -fsSL https://raw.githubusercontent.com/quinnda-hub/claude-subagent-kit/main/install.sh | bash
```

It installs into the Git repository you are in (or the current directory outside one), and asks on the terminal:

- whether to continue,
- whether to keep the default model and effort for each role, or set them one by one,
- what goes in `CLAUDE.md`'s project delegation notes (see below),
- whether to add `/local/` to `.gitignore` for the researcher's study material,
- what to do with any generated file you have edited by hand: keep yours, take the kit's, or see the diff.

Pass options after `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/quinnda-hub/claude-subagent-kit/main/install.sh | bash -s -- --dry-run   # preview
curl -fsSL https://raw.githubusercontent.com/quinnda-hub/claude-subagent-kit/main/install.sh | bash -s -- --yes       # no questions, all defaults
```

`--ref TAG` installs a particular branch, tag or commit of the kit instead of `main`. `--help` lists every option. To read the script before running it, download it with `curl -fsSLO …/install.sh` and run `bash install.sh`; it then fetches the rest of the kit the same way. From a clone of this repository, `path/to/claude-subagent-kit/install.sh [PROJECT_DIR]` uses the clone's files instead of downloading.

Without a terminal (CI, or `--yes`), every question takes its default, and hand-edited files are skipped with their diff printed and exit status 2.

The install writes `.claude/agents/`, `.claude/delegation.md`, `.claude/subagent-roles.conf` and `.claude/.subagent-kit.sha256`. It also adds `@.claude/delegation.md` to the project's `CLAUDE.md`, creating `CLAUDE.md` (with `@AGENTS.md`, when that file exists) if there isn't one. Commit all of them so teammates and cloud sessions get the same setup.

The project delegation notes in `CLAUDE.md` (answer the questions, or fill in the `TODO`s later):

- **Keep in the lead:** this project's judgment-heavy areas, which `delegation.md` refers to. For fps-videogame these are "the Haskell/native ownership boundary or FFI, simulation determinism, networking state machines".
- **Independent review requirement:** link the project's rule if it has one. Otherwise the generic fallback in `delegation.md` applies.

## Files in this kit

- `agents/*.md`: agent definitions, with `{{model}}` and `{{effort}}` placeholders in the frontmatter.
- `roles.conf`: the default model and effort for each role.
- `delegation.md`: when the lead session delegates, what goes in a handoff, and how it checks the work that comes back.
- `install.sh`: renders all of the above into a project.

## Change models or effort for a project

Edit `<project>/.claude/subagent-roles.conf` and re-run the install. Use `-` as the effort to leave the field out. The install never overwrites an existing roles file. To use a different roles file for one run, pass `--roles FILE`.

## Update a project after changing the kit

Re-run the install command. The script keeps checksums of what it last wrote. Files that still match are regenerated. For a file that was edited by hand, it asks whether to keep your version or take the kit's; without a terminal it skips the file, prints the diff and exits with status 2. `--force` takes the kit's version without asking. When the kit gains a role, you are asked for its model and effort (the kit default without a terminal), and the line is appended to the project's roles file. To keep the local edits, move them into the kit or into `CLAUDE.md`.

## Project-specific behavior

Put rules that apply to one project in that project's `CLAUDE.md` or `AGENTS.md`, not in the agent files. The agents already defer to "the project's instructions" and "the project's testing guidance". If a project really needs a different agent, edit its copy and leave it unmanaged; the script will skip it each time.

## Research material

The `researcher` writes only under `local/` (default `local/<topic>-reference/<lane>/`) and treats it as private study material. The install offers to add `/local/` to `.gitignore`. If you decline and `local/` is not otherwise ignored, the researcher adds `/local/` to `.git/info/exclude` on its first run, which covers only that clone.

## Migrating fps-videogame

Its agents differ from the kit only in the wording that referred to that project (gates, the testing strategy's "Practical property workflow"), so `install.sh` will skip them. You can either:

1. Leave the agents as they are, or
2. Move the fps-specific lines (proportionality rule, gates) into its `CLAUDE.md` or `AGENTS.md`, run with `--force`, and replace the delegation section of its `CLAUDE.md` with the import plus its project notes.
