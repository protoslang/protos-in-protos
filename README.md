# Protos in Protos

A compiler for [Protos](https://github.com/protoslang/protos) written in Protos,
with Protos as its backend.

The backend of `protos` is Truffle. The backend of `protos-in-protos` is Protos:
the compiler and the programs it compiles run on an existing Protos
implementation.

> **Status:** design. This repository contains no implementation yet. To use
> Protos, go to [protoslang/protos](https://github.com/protoslang/protos).

## Design

[PLAT091](https://github.com/protoslang/protos/issues/1888) will choose what the
compiler produces and how it represents the objects of the programs it runs.
Nothing is approved yet.

The idea comes from [INC005](https://github.com/protoslang/protos/issues/1031)
and [INC010](https://github.com/protoslang/protos/issues/1865).

The [Protos specification](https://github.com/protoslang/protos/tree/main/spec)
defines the language. This repository has no specification of its own.

Issues are tracked in
[protoslang/protos](https://github.com/protoslang/protos/issues).

## License

[Adaptive Public License 1.0](LICENSE.TXT) (APL-1.0).
