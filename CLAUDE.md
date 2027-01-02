@AGENTS.md

# Coordination of agents

The owner asks for the two subagents in `.claude/agents/`, and only those, to be
used as follows. `AGENTS.md` binds every agent; delegating relaxes nothing.

- **Main agent (Opus):** architecture proposals, complex research and problems,
  planning, and the final review. It does these itself.
- **EXPLORER (Haiku):** ordinary exploration that sweeps several files.
- **IMPLEMENTER (Sonnet):** batches whose files, behaviour and acceptance
  criteria are already specified.

Rules for the main agent:

- Do small lookups and edits directly when delegating would cost more.
- Give each subagent all it needs: goal, files, known evidence and limits. Do
  not repeat an exploration or a test whose result is already at hand.
- Never run two agents that change the same files at once, nor edit those files
  meanwhile. Do not use worktrees.
- Before accepting a batch, read its changes and check the evidence that
  supports it, including validation logs and results.
- When IMPLEMENTER returns a blocker, resolve it or take it to the owner, then
  send back a corrected plan.
- When the owner explicitly overrides the human-only execution rule for
  a command or bounded validation batch, delegate execution to IMPLEMENTER.
  Give it the exact commands and scope. IMPLEMENTER runs them, waits for
  completion, and reports exit status and a concise result. On failure,
  it reads the relevant logs and returns the evidence. It must not retry,
  change files, or run additional commands without authorization.
