# Protos in Protos

An exploration of a [Protos](https://github.com/protoslang/protos)
implementation written progressively in Protos itself, with GraalVM/Truffle as
the initial execution backend.

> **Status:** exploratory. This repository contains no implementation yet. To
> use Protos, go to [protoslang/protos](https://github.com/protoslang/protos).

## Where things stand

The work starts from
[INC005](https://github.com/protoslang/protos/issues/1031), which records the
idea, its history and its open questions.

| Part of the language implementation | Written in | Where |
| --- | --- | --- |
| Lexer and parser | Protos | [`protoslang/protos`](https://github.com/protoslang/protos/tree/main/protos/lib/source) |
| Canonicalization and semantic analysis | Java | `protoslang/protos` |
| Lowering to Truffle bytecode | Java | `protoslang/protos` |
| Execution | Java, on GraalVM/Truffle | `protoslang/protos` |

The lexer and parser written in Protos have been the only ones in Protos since
[I190](https://github.com/protoslang/protos/issues/1249).

## Open questions

These are not decided:

- Which component comes next.
- How this repository uses the existing lexer and parser.
- Where the boundary lies between code written in Protos and Truffle.
- How the implementation builds itself, and how its stages are compared.

## Scope

- The [Protos specification](https://github.com/protoslang/protos/tree/main/spec)
  defines the language. This repository does not define a variant of it.
- `protoslang/protos` remains the reference implementation.
- Keeping GraalVM/Truffle is compatible with the goal. Removing all Java is
  not a requirement.
- A new virtual machine written in Protos is a separate idea,
  [INC010](https://github.com/protoslang/protos/issues/1865).

Issues are tracked in
[protoslang/protos](https://github.com/protoslang/protos/issues).

## License

[Adaptive Public License 1.0](LICENSE.TXT) (APL-1.0).
