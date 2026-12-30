---
name: fleet-port-allocation
description: Safely find and register a host port for a /github fleet project through PCC rather than selecting one manually.
---

# Fleet port allocation

Use when a `/github` fleet project needs a new host port.

Resolve the PCC project identity, call `find_free_port` with live verification, and present the suggested port. Never choose a port manually. Before writing, confirm the service name, host/container mapping, protocol, and project; call `allocate_port` in dry-run mode first unless the user already supplied an unambiguous allocation. Then update the project's `PORT_REGISTRY.md` and any compose configuration in scope.

Do not allocate a port merely to answer a question or as a side effect of planning.
