---
name: fleet-task-complete
description: Complete a verified PCC-backed task in a /github fleet project, including documentation reconciliation and safe task closure.
---

# Fleet task completion

Use when the user asks to complete or close a task that belongs to a `/github` fleet project.

Resolve the project and identify the exact PCC task before changing anything. Verify the implementation with the repository gate, then update the relevant project documentation. For a roadmap checkbox, synchronize tickets only for the resolved project; run the write operation in dry-run mode first when the outcome is not obvious. Complete only the confirmed task, never a similarly named task.

Do not commit or push unless separately authorized. Report the ticket key, verification evidence, and remaining work.
