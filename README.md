# Protos in Protos

A compiler for [Protos](https://github.com/protoslang/protos) written in Protos,
with Protos as its backend.

The backend of `protos` is Truffle. The backend of `protos-in-protos` is Protos:
the compiler and the programs it compiles run on an existing Protos
implementation.

> **Status:** first steps. It runs small programs with integers, `+`, slots,
> objects, delegation and closures. To use Protos, go to
> [protoslang/protos](https://github.com/protoslang/protos).

## Design

```text
source -> std:source/parser -> canonicalize -> compile -> Protos closures
```

- [Canonicalizer](src/Canonicalizer.protos) simplifies the written tree.
- [Compiler](src/Compiler.protos) turns each node into a closure and runs it.
- [Objects](src/Objects.protos) implements the objects of the executed program.
- [Calls](src/Calls.protos) runs its closures.
- [Printer](src/Printer.protos) shows its values.
- [Standard](src/Standard.protos) gives it the standard behavior of the
  language.

[PLAT091](https://github.com/protoslang/protos/issues/1888) records why.
The idea comes from [INC005](https://github.com/protoslang/protos/issues/1031)
and [INC010](https://github.com/protoslang/protos/issues/1865).

The [Protos specification](https://github.com/protoslang/protos/tree/main/spec)
defines the language. This repository has no specification of its own.

## Use

    protos src/Main.protos program.protos

It runs programs without imports. Much of the language is still missing.

## Development

`make test` runs the tests. It needs `protos` on the PATH; use
`make test PROTOS=/path/to/protos` for another one.
`make examples` compares the output of some
[examples](https://github.com/protoslang/protos/tree/main/protos/examples) with
that of `protos`. It expects a checkout of `protoslang/protos` next to this one.

Issues are tracked in
[protoslang/protos](https://github.com/protoslang/protos/issues).

## License

[Adaptive Public License 1.0](LICENSE.TXT) (APL-1.0).
