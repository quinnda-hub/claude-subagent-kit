# Claude Code subagent kit

Project-agnostic subagent roles and standing delegation guidance for Claude Code. The main session (the lead) plans, decides and verifies; the subagents scout the repository, research outside material, implement decided changes, review, and publish.

| Role | Purpose | Routine | Standard (default) | Hard |
| --- | --- | --- | --- | --- |
| `scoper` | Read-only reconnaissance before planning; returns a cited brief | haiku / low | haiku / medium | sonnet / medium |
| `researcher` | Outside-reference rounds (docs, papers, talks, footage, measured values) saved as private study material under `local/` | sonnet / medium | opus / medium | opus / high |
| `implementer` | Multi-file or multi-cycle changes once the approach is decided | haiku / medium | sonnet / medium | sonnet / high |
| `reviewer` | Independent review of consequential changes | sonnet / medium | opus / medium | opus / high |
| `shipper` | Commit / push / PR, only when asked; never merges | haiku / low | haiku / low | haiku / low |

## Adaptive delegation

Before delegating, the lead triages the task on breadth, uncertainty, risk and parallelism, and states the result in one line (`Triage: standard (2 modules, approach decided, touches a public type) — scoper, implementer, reviewer.`). The tier decides both the shape of the work and the model and effort for each call:

- **Trivial:** the lead does it; no subagents.
- **Routine:** broad but mechanical; cheaper models, review only if the project requires it.
- **Standard:** the default; agents run on their frontmatter settings.
- **Hard:** high risk or intricate; stronger models, and always a reviewer briefed on the specific risk.

Unresolved uncertainty is not a tier: the lead resolves it before handing work off. Risk outweighs breadth, a role can run at a different tier from the rest of the task, and the lead re-triages after the scoper's brief, after an implementer fails twice, or when review shows the risk was misjudged. The routine and hard settings are passed as per-call `model` and `effort` on the Agent tool, so `CLAUDE_CODE_EFFORT_LEVEL` or `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` in the environment flatten the tiers.

Each subagent's description starts with its tier, model and effort, so the CLI shows, for example, `implementer(routine · haiku/medium — rename config keys)`.

Scopers, researchers and reviewers run in parallel at the lead's discretion. Implementers run one at a time: the lead proposes a parallel split (slices, owned paths, worktrees, why it pays off) and waits for your approval, so you decide when the extra usage is worth it.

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

- **Keep in the lead:** this project's judgment-heavy areas, which `delegation.md` refers to: the parts where a wrong call is costly and the right one depends on context a subagent won't have. For example: "the public API, database migrations, the payment flow", or "the concurrency model, the plugin interface, anything touching billing".
- **Independent review requirement:** link the project's rule if it has one. Otherwise the generic fallback in `delegation.md` applies.

## Files in this kit

- `agents/*.md`: agent definitions, with `{{model}}` and `{{effort}}` placeholders in the frontmatter.
- `roles.conf`: the default model and effort for each role, plus its routine and hard tier overrides.
- `delegation.md`: when the lead session delegates, how it triages, what goes in a handoff, and how it checks the work that comes back. Its `{{tier_table}}` line is rendered from the roles file.
- `install.sh`: renders all of the above into a project.

## Change models or effort for a project

Edit `<project>/.claude/subagent-roles.conf` and re-run the install. Each line is `role model effort routine hard`:

- `model` and `effort` go into the agent's frontmatter and are what the standard tier uses. Use `-` as the effort to leave the field out.
- `routine` and `hard` are what the lead passes on the Agent call at those tiers: `MODEL/EFFORT`, `MODEL` alone, `=/EFFORT`, or `=` for no override. Per-call models must be aliases (`haiku`, `sonnet`, `opus`, `fable`).

The install regenerates the agents and the tier table in `.claude/delegation.md`. It never overwrites an existing roles file, but it does add the kit's tier columns to lines written before the kit had them, keeping everything else on the line. To use a different roles file for one run, pass `--roles FILE`.

## Update a project after changing the kit

Re-run the install command. The script keeps checksums of what it last wrote. Files that still match are regenerated. For a file that was edited by hand, it asks whether to keep your version or take the kit's; without a terminal it skips the file, prints the diff and exits with status 2. `--force` takes the kit's version without asking. When the kit gains a role, you are asked for its model and effort (the kit default without a terminal), and the line is appended to the project's roles file. To keep the local edits, move them into the kit or into `CLAUDE.md`.

## Project-specific behavior

Put rules that apply to one project in that project's `CLAUDE.md` or `AGENTS.md`, not in the agent files. The agents already defer to "the project's instructions" and "the project's testing guidance". If a project really needs a different agent, edit its copy and leave it unmanaged; the script will skip it each time.

## Research material

The `researcher` writes only under `local/` (default `local/<topic>-reference/<lane>/`) and treats it as private study material. The install offers to add `/local/` to `.gitignore`. If you decline and `local/` is not otherwise ignored, the researcher adds `/local/` to `.git/info/exclude` on its first run, which covers only that clone.

## Adopting the kit where agents already exist

If the project already has `.claude/agents/` files with the same names as the kit's roles (`scoper.md`, `implementer.md` and so on), the install treats them as hand-edited: it asks whether to keep each one or take the kit's version (and, without a terminal, skips them and exits with status 2). To move such a project onto the kit:

1. Move anything project-specific in those agents (the project's testing rules, release or milestone process, terminology) into the project's `CLAUDE.md` or `AGENTS.md`, where every agent reads it.
2. Re-run the install and take the kit's version of each agent, or pass `--force`.
3. If `CLAUDE.md` already has its own delegation section, replace it with the `@.claude/delegation.md` import and the project delegation notes.

To keep a custom agent instead, keep your version when asked; the install leaves it alone on every run.
