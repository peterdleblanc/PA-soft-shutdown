#!/usr/bin/env python3
"""Codex lifecycle hooks backed only by durable repository state."""
from __future__ import annotations
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]

def read_input() -> dict[str, Any]:
    try:
        return json.load(sys.stdin)
    except (json.JSONDecodeError, OSError):
        return {}

def run_git(*args: str) -> str:
    result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, check=False)
    return result.stdout.strip()

def lines(path: Path) -> list[str]:
    try:
        return [line.strip() for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]
    except OSError:
        return []

def handoff_next(items: list[str]) -> list[str]:
    start = next((i + 1 for i, item in enumerate(items) if item.startswith("## Next Session")), None)
    if start is None:
        return []
    found: list[str] = []
    for item in items[start:]:
        if item.startswith("## "):
            break
        if re.match(r"(?:[-*]|\d+\.)\s+", item):
            found.append(re.sub(r"^(?:[-*]|\d+\.)\s+", "", item))
        if len(found) == 3:
            break
    return found

def roadmap_tasks(items: list[str]) -> list[str]:
    return [match.group(1) for item in items if (match := re.match(r"\s*[-*]\s+\[ \]\s+(.+)", item))][:5]

def session_start(data: dict[str, Any]) -> None:
    next_work, tasks = handoff_next(lines(ROOT / "HANDOFF.md")), roadmap_tasks(lines(ROOT / "ROADMAP.md"))
    brief = [f"Session brief for {ROOT.name} (source: {data.get('source', 'unknown')}).", "Read AGENTS.md and HANDOFF.md before proposing implementation work."]
    if next_work:
        brief.append("Handoff next work: " + "; ".join(next_work))
    if tasks:
        brief.append("Open roadmap tasks: " + "; ".join(tasks))
    if not next_work and not tasks:
        brief.append("No next-work or unchecked roadmap entries were found; inspect the project documents.")
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "\n".join(brief)}}))

def subagent_stop(data: dict[str, Any]) -> None:
    message = " ".join(str(data.get("last_assistant_message") or "").split())
    agent_type, agent_id = str(data.get("agent_type") or "subagent"), str(data.get("agent_id") or "unknown")
    summary = f"{agent_type} ({agent_id}) completed: {message[:900]}" if message else f"{agent_type} ({agent_id}) stopped without a final message. Inspect its transcript if follow-up is needed."
    print(json.dumps({"systemMessage": summary, "continue": True}))

def session_end(data: dict[str, Any]) -> None:
    output_dir = Path(os.environ.get("CODEX_SESSION_SUMMARY_DIR", ROOT / ".codex/session-summaries"))
    output_dir.mkdir(parents=True, exist_ok=True)
    session_id = re.sub(r"[^A-Za-z0-9._-]", "_", str(data.get("session_id") or "unknown"))
    report = ["# Codex Session Summary", "", f"- Ended (UTC): {datetime.now(timezone.utc).isoformat(timespec='seconds')}", f"- Session: `{session_id}`", f"- Reason: {data.get('reason', 'other')}", f"- Branch: `{run_git('branch', '--show-current') or 'detached-or-unavailable'}`", "", "## Working tree", "```text", run_git("status", "--short") or "clean", "```", "", "## Recent commits", "```text", run_git("log", "--oneline", "-5") or "unavailable", "```"]
    if data.get("transcript_path"):
        report.extend(["", f"Transcript supplied by Codex: `{data['transcript_path']}`"])
    destination = output_dir / f"{session_id}.md"
    temporary = destination.with_suffix(".tmp")
    temporary.write_text("\n".join(report) + "\n", encoding="utf-8")
    temporary.replace(destination)

def main() -> int:
    action, data = (sys.argv[1] if len(sys.argv) > 1 else ""), read_input()
    if action == "session-start": session_start(data)
    elif action == "subagent-stop": subagent_stop(data)
    elif action == "session-end": session_end(data)
    else:
        print(f"unknown lifecycle action: {action}", file=sys.stderr)
        return 2
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
