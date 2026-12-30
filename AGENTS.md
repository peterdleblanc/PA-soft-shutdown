# PA-soft-shutdown

Claude and Codex share the project records in the local `/github` development fleet.

## Start every session

1. Read `HANDOFF.md`, then inspect Git status and the recent log.
2. Use `toolset-mcp.resolve_project` with `/github/PA-soft-shutdown`.
3. Read open PCC tasks and existing decisions before proposing new work.
4. Treat PCC as authoritative for live tasks, decisions, and ports.

If toolset-mcp is unavailable, continue from repository documents and clearly
say that live fleet state could not be checked.

## Working rules

- Change `CLAUDE.md`, `.mcp.json` or `.claude/` only on explicit user request.
- Keep Codex configuration in this repository. Do not modify `~/.claude`,
  sibling `.mcp.json` files, or fleet startup unless explicitly asked.
- Never select a port manually. Call `find_free_port`, then `allocate_port`.
- Use `dry_run` for MCP writes when available and the result is not obvious.
- Obtain explicit user approval before assessments or prompt routing; they consume quota.
- Preserve unrelated work and make minimal, verifiable changes.
- Run `sh scripts/test.sh` before handing off implementation work.

## Documentation

- `HANDOFF.md` records current state and immediate next work.
- Append completed sessions to `HANDOFF_HISTORY.md`.
- Record explicitly requested delegated work in `AGENT_RUNS.md`.
- `ROADMAP.md` is the phased plan and PCC checkbox source.
- `DECISIONS.md` records durable architectural decisions.

Do not create parallel status, plan, or session-note files.

## Reusable workflows

Use the repository-local `.agents/skills/` procedures when their names match
the requested work: fleet session start or handoff, task completion, decision
recording, port allocation, or documentation health. They define the fleet
workflow without changing the project's product requirements.
