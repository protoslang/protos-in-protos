# Protos in Protos

A compiler for [Protos](https://github.com/protoslang/protos) written in Protos,
with Protos as its backend.

The backend of `protos` is Truffle. The backend of `protos-in-protos` is Protos:
the compiler and the programs it compiles run on an existing Protos
implementation.

> **Status:** it runs real programs, with imports of their own files and of some
> modules of the Standard Library, with Actors, and with files and standard streams.
> Network, external processes, clocks and entropy are missing. To use Protos, go to
> [protoslang/protos](https://github.com/protoslang/protos).

## Design

```text
source -> std:source/parser -> canonicalize -> compile -> Protos closures
```

- [Canonicalizer](src/Canonicalizer.protos) simplifies the written tree.
- [Variables](src/Variables.protos) finds the variables of each function, to give
  them fixed positions.
- [Compiler](src/Compiler.protos) turns each node into a closure and runs it.
- [Objects](src/Objects.protos) implements the objects of the executed program.
- [Calls](src/Calls.protos) runs its closures.
- [Inline](src/Inline.protos) runs the standard messages without sending them,
  unless they are overridden.
- [Maps](src/Maps.protos), [Matching](src/Matching.protos) and
  [Errors](src/Errors.protos) implement what their names say.
- [Futures](src/Futures.protos) gives each Future of the program one of the host.
- [Parallel](src/Parallel.protos) runs `parallel` in another domain of the host.
- [Actors](src/Actors.protos) gives each Actor of the program one of the host. It
  receives the texts of the files that its module imports with a literal, so it cannot
  import another one, unless the program had read it.
- [Graphs](src/Graphs.protos) copies the values that cross to them, and
  [Remotes](src/Remotes.protos) has the references to Actors and Groups.
- [Resources](src/Resources.protos) has `process`, files, streams and `Path`. Each one
  has one of the host, which keeps its permissions, state and life cycle. A program
  receives only what `Compiler.run` is given. The functions of `std:io/files` that need
  what Protos gives only to that module are those of the host.
- [Standard](src/Standard.protos) defines the standard behavior and the prelude.
- [Modules](src/Modules.protos) finds and loads what a program imports.
- [Printer](src/Printer.protos) shows values.

[PLAT091](https://github.com/protoslang/protos/issues/1888) records why.
The idea comes from [INC005](https://github.com/protoslang/protos/issues/1031)
and [INC010](https://github.com/protoslang/protos/issues/1865).

The [Protos specification](https://github.com/protoslang/protos/tree/main/spec)
defines the language. This repository has no specification of its own.

## Use

    protos src/Main.protos program.protos [library [argument...]]

`library` is the directory of the Standard Library, for programs that import it.
A distribution of Protos has it in `protos/lib`. A program that receives arguments
needs it.

## Development

`make test` runs the tests. It needs `protos` on the PATH; use
`make test PROTOS=/path/to/protos` for another one.
`make test-library LIBRARY=/path/to/protos/lib` runs
[a program](tests/Library.protos) that imports the Standard Library.
`make test-files LIBRARY=...` runs [another one](tests/Files.protos) that uses files,
streams and Actors, also with the compiler run by itself.
`make benchmark` measures the programs of
[benchmarks](benchmarks) directly in Protos and with this compiler.
`make benchmark-parser LIBRARY=...` does it with the parser of the Standard
Library and one file. `make test-parser LIBRARY=...` compares the trees of all the
sources, and takes longer. `make benchmark-self LIBRARY=...` runs the compiler
with itself.

`make test-conformance LIBRARY=... CONFORMANCE=/path/to/protos/tests/conformance`
runs the tests of the language in a copy of
[protoslang/protos](https://github.com/protoslang/protos) with this compiler, and
shows those that fail. `AREAS="library/json/ string/"` chooses others. The
failures need what is missing: network, or `Vector`, `Matrix` and the
properties of Unicode for regular expressions, which Protos itself provides to its
Standard Library.

Issues are tracked in
[protoslang/protos](https://github.com/protoslang/protos/issues).

## License

[Adaptive Public License 1.0](LICENSE.TXT) (APL-1.0).
