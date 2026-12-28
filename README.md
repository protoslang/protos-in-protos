# Protos in Protos

A compiler for [Protos](https://github.com/protoslang/protos) written in Protos,
with Protos as its backend.

The backend of `protos` is Truffle. The backend of `protos-in-protos` is Protos:
the compiler and the programs it compiles run on an existing Protos
implementation.

> **Status:** it runs real programs that need no imports. Fractions, floats,
> Futures, Actors and input and output other than `print` are missing. To use
> Protos, go to [protoslang/protos](https://github.com/protoslang/protos).

## Design

```text
source -> std:source/parser -> canonicalize -> compile -> Protos closures
```

- [Canonicalizer](src/Canonicalizer.protos) simplifies the written tree.
- [Compiler](src/Compiler.protos) turns each node into a closure and runs it.
- [Objects](src/Objects.protos) implements the objects of the executed program.
- [Calls](src/Calls.protos) runs its closures.
- [Inline](src/Inline.protos) runs the standard messages without sending them,
  unless they are overridden.
- [Maps](src/Maps.protos), [Matching](src/Matching.protos) and
  [Errors](src/Errors.protos) implement what their names say.
- [Standard](src/Standard.protos) defines the standard behavior that needs the
  host. [Prelude](src/Prelude.protos) has the rest, as a program that the
  compiler itself compiles.
- [Printer](src/Printer.protos) shows values.

[PLAT091](https://github.com/protoslang/protos/issues/1888) records why.
The idea comes from [INC005](https://github.com/protoslang/protos/issues/1031)
and [INC010](https://github.com/protoslang/protos/issues/1865).

The [Protos specification](https://github.com/protoslang/protos/tree/main/spec)
defines the language. This repository has no specification of its own.

## Use

    protos src/Main.protos program.protos

## Development

`make test` runs the tests. It needs `protos` on the PATH; use
`make test PROTOS=/path/to/protos` for another one.
`make benchmark` measures the programs of
[src/benchmarks](src/benchmarks) directly in Protos and with this compiler.

Issues are tracked in
[protoslang/protos](https://github.com/protoslang/protos/issues).

## License

[Adaptive Public License 1.0](LICENSE.TXT) (APL-1.0).
