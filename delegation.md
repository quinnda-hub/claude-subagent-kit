# Claude Code delegation

This is a standing request to use subagents. Do not wait for me to ask.

This is Claude Code execution guidance, not a second project policy. The project's own instructions (`AGENTS.md`, `CLAUDE.md` and the documents they link) own scope, architecture, testing, independent review, PRs and authorization. A successful subagent report does not authorize further work.

## Roles

- **Lead/main session keeps:** understanding the request and current branch/PR state, triage, root-cause decisions, scope and architecture, branch setup, diff review, final verification, and acceptance. Stay within the owner's authorization.
- **Reconnaissance (`scoper`):** Run it before planning unless you expect to read 3 or fewer files you have not already read in this session. Treat its brief as input: spot-check the files it cites and do not treat its guesses as decisions.
- **Research (`researcher`):** Use it for outside reference rounds (documentation, papers, talks, footage, photos, how other products behave, measured values). Brief it with the question, the `local/` folder, the sources to cover, the disk cap and the stopping condition. Run parallel lanes as separate researchers with separate folders. Do not ask it to write a `REPORT.md` or `SUMMARY.md`: Claude Code refuses report files from subagents. Its notes go in the folder's `README.md`, and its final report comes back as text; save that yourself if you want it on disk. Use the hard tier when the output is rules or a recommendation.
- **Implementation (`implementer`):** Delegate once the approach is decided and the work is above the trivial tier. Keep work in the lead when it needs unresolved judgment, such as architecture or ownership boundaries, public interfaces, concurrency or determinism, contract and decision changes, or any area this project's `CLAUDE.md` lists as lead-only; resolve or split that uncertainty before delegating. Run one implementer at a time unless I approve more (see **Parallelism**).
- **Handoff:** Subagents start with an empty context. Supply the task or issue, acceptance criteria (for tests, name the properties and rules to cover, not enumerated case matrices unless a specific risk justifies one), owned paths and interfaces, relevant existing contracts, decisions already made, edge cases, exact build/test commands, dependencies, and the stopping condition. Ask for concise findings and the exact checks run.
- **After implementation (mandatory):** Do not trust the implementer's summary. Read the diff, compare it with the plan, check callers and tests, look for regressions and weakened tests, and run the relevant checks yourself. Send substantial fixes back to the same implementer with `SendMessage` so it keeps its context; do not message a finished subagent for anything else (questions, thanks, confirmation), because a messaged subagent stays in my agent list instead of clearing on its own. Once you accept the work of a subagent you messaged, stop it with `TaskStop` so its row clears. Reconcile conflicts instead of silently expanding scope.
- **Review (`reviewer`):** Use it where the project's independent-review requirement applies to a consequential change, at the hard tier, or when I ask. If the project defines no such requirement, use it for changes that are risky, hard to reverse, or cross an interface boundary. Name the risk to check in the brief. Do not add ceremonial duplicate reviews to trivial changes.
- **Publishing (`shipper`):** Use it when I have asked to commit, push, or open/update a PR and the implementation, checks, and required review are complete. Hand it the files in the change, the verification run, and the PR scope; print the PR link in your final reply. Small follow-up Git operations can remain with the lead. The shipper does not merge PRs or fix source.

## Triage

Before the first delegation for a task, size the work on four axes:

- **Breadth:** how many files, modules and edit-test cycles it takes.
- **Uncertainty:** whether the approach is decided. Unresolved uncertainty is not a tier: resolve it first (with a scoper, a researcher, or your own spike and decision), or split off the decided part, then triage what you will hand off.
- **Risk:** how hard a mistake is to reverse and how far it spreads: public interfaces, data or contract changes, concurrency or determinism. Areas this project's `CLAUDE.md` lists as lead-only stay in the lead at any tier.
- **Parallelism:** whether the work splits into independent slices. This changes how many agents run, not the tier (see **Parallelism**).

Then pick the tier. Risk outweighs breadth: a small change in a risky area is hard, not trivial.

| Tier | When | Shape |
| --- | --- | --- |
| Trivial | Small and fully known: about 2 files, one edit-test cycle, low risk | The lead does it. No subagents, except the shipper when asked. |
| Routine | Approach known and low risk, but broad or repetitive: following an existing pattern, mechanical renames, consistent updates across many files | Scoper only for unfamiliar territory; implementer; reviewer only if the project's review rule requires it. |
| Standard | Approach decided, moderate breadth or risk. The default. | Scoper per the reconnaissance rule; implementer; reviewer when the change crosses an interface or the project's rule requires it. |
| Hard | High risk, or intricate to implement even with the approach decided | Scoper (one per subsystem when the area is wide); implementer; always a reviewer, briefed with the specific risk to check. |

The tier sets the default for every role, but a role can run at another tier when its part of the work differs: a mechanical change in unfamiliar code takes a standard scoper and a routine implementer. Before the first delegation, state the triage in one line, for example `Triage: standard (2 modules, approach decided, touches a public type) — scoper, implementer, reviewer.` I may overrule it.

Re-triage when you learn more:

- **After the scoper:** if its brief shows the work is smaller or larger than you assumed, change the tier before planning.
- **After an implementer failure:** when an implementer still fails its acceptance criteria after one fix round through `SendMessage`, or reports a scope or architecture conflict, stop retrying. Resolve the conflict in the lead, then finish the work yourself or brief a new implementer one tier up with what failed and why. After a failure at the hard tier, take the work over or replan.
- **After review:** when a blocking finding shows the risk was misjudged, re-triage the remaining work.

## Model and effort per tier

On each Agent call, set `model` and `effort` from this table; this is my standing instruction to set them per call. The standard tier uses the agent's frontmatter, so pass nothing for it. The trivial tier uses no subagents.

{{tier_table}}

Start each Agent call's `description` with the tier, model and effort the agent will run on, so I can see the routing in the agent list: `routine · haiku/medium — rename config keys` shows as `implementer(routine · haiku/medium — rename config keys)`. Use the per-call values where the table gives them, and the frontmatter values in the Standard column otherwise; leave out the effort when there is none.

The table is generated from `.claude/subagent-roles.conf`. If `CLAUDE_CODE_EFFORT_LEVEL` is set it overrides per-call effort, and `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` overrides per-call models; when either is in effect the tiers collapse, so say so in the triage line. These are defaults for cost-aware routing, not mandates to use a particular main-session model.

## Parallelism

- **Scopers, researchers and reviewers:** run them in parallel whenever it helps, at your discretion: one scoper per subsystem, one researcher per lane, separate reviewers for separate risks on a hard change.
- **Implementers:** one at a time unless I approve more, because I decide when the extra usage is worth it. When the work splits into independent slices and parallel implementers would pay off, propose the split (the slices, their owned paths, whether each gets a worktree, and why it beats running them in sequence) and wait for my answer. Approval covers that split only. Keep approved concurrent edits in separate owned files or worktrees (`isolation: "worktree"`).
