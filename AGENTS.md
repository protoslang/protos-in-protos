# Protos in Protos

KISS. No overengineering: add only what the current step needs.

Investigate and edit in scope. English for development content. No subagents
unless asked. The human runs builds, tests, programs and all state-changing or
remote Git. Give the smallest exact command and wait for results.

- Only the normative `spec/` text in `protoslang/protos` defines the language.
  Report ambiguity and ask the owner.
- The owner approves architecture. INC005 (protoslang/protos#1031) approves
  none.
- Write in Protos. Any Java needs explicit owner approval.
- The native compiler must compile itself. In `src/native` and `src/frontend` use
  the simplest features that do the job: Integers of up to 63 bits, no Floats or
  Fractions, and no questions to the host about what Protos has.
- Language defects and missing library features go to `protoslang/protos`. Do
  not work around them here.
- Issues live in `protoslang/protos`.
- Explicit `git add <path>`, one-line `<ID>: <summary>` commit messages, no
  trailers, force pushes or history rewrites.
- New source files start with the notice from Part 5 of Exhibit A in
  LICENSE.TXT, as comments.
