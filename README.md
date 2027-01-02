# Protos in Protos

A compiler for [Protos](https://github.com/protoslang/protos) written in Protos,
with Protos as its backend.

The backend of `protos` is Truffle. The backend of `protos-in-protos` is Protos:
the compiler and the programs it compiles run on an existing Protos
implementation.

> **Status:** it runs real programs, with imports of their own files and of some
> modules of the Standard Library, with Actors, and with files and standard streams.
> Only native code has the network, clocks, entropy and external processes. TLS is missing. The
> experimental command
> [`protos-llvm`](#the-protos-llvm-command) runs a program as native code. To use Protos, go to
> [protoslang/protos](https://github.com/protoslang/protos).

## Design

```text
source -> std:source/parser -> canonicalize -> compile -> Protos closures
```

[frontend](src/frontend) prepares the tree for both backends:

- [Canonicalizer](src/frontend/Canonicalizer.protos) simplifies the written tree.
- [Variables](src/frontend/Variables.protos) finds the variables of each function, to give
  them fixed positions.

Both backends use [Specifiers](src/native/prelude/Specifiers.protos), which finds the file that an `import`
names.

[closures](src/closures) is the backend that turns the tree into closures of Protos:

- [Compiler](src/closures/Compiler.protos) turns each node into a closure and runs it.
- [Numbers](src/closures/Numbers.protos) converts the text of large Integers and decimals.
- [Objects](src/closures/Objects.protos) implements the objects of the executed program.
- [Calls](src/closures/Calls.protos) runs its closures.
- [Inline](src/closures/Inline.protos) runs the standard messages without sending them,
  unless they are overridden.
- [Maps](src/closures/Maps.protos), [Matching](src/closures/Matching.protos) and
  [Errors](src/closures/Errors.protos) implement what their names say.
- [Standard](src/closures/Standard.protos) defines the standard behavior and the prelude.
- [Modules](src/closures/Modules.protos) finds and loads what a program imports.
- [Printer](src/closures/Printer.protos) shows values.
- [Resources](src/closures/Resources.protos) has `process`, files, streams and `Path`. Each one
  has one of the host, which keeps its permissions, state and life cycle. A program
  receives only what `Compiler.run` is given. The functions of `std:io/files` that need
  what Protos gives only to that module are those of the host.

[concurrency](src/closures/concurrency) is its part with Futures, `parallel` and Actors:

- [Futures](src/closures/concurrency/Futures.protos) gives each Future of the program one of the host.
- [Parallel](src/closures/concurrency/Parallel.protos) runs `parallel` in another domain of the host.
- [Actors](src/closures/concurrency/Actors.protos) gives each Actor of the program one of the host. It
  receives the texts of the files that its module imports with a literal, so it cannot
  import another one, unless the program had read it.
- [Graphs](src/closures/concurrency/Graphs.protos) copies the values that cross to them, and
  [Remotes](src/closures/concurrency/Remotes.protos) has the references to Actors and Groups.

[native](src/native) is another backend, which has just started. Its
[Compiler](src/native/Compiler.protos) turns the same canonical tree into LLVM IR, for
programs that run without Protos.
[runtime](src/native/runtime) is the IR that every program has: its objects
and its memory. [prelude](src/native/prelude) has the methods of Arrays,
Maps, Strings and ranges, `signal`, `handle` and `ensure`, and Futures, `parallel`, Paths and files,
written in Protos and compiled with the program. The compiler reads the files of both each time it
runs, so its executable needs them too. Two files there are not in every program:
[Modules](src/native/prelude/Modules.protos) and Specifiers find the modules by the names that a
program computes, and only those programs have them.

What a program changes while it runs belongs to a domain: its modules, the maps of its objects
and the places where its code remembers slots. The code, its constants and the frozen objects
of the prelude are the same in every domain. The handlers, and what an Error or a `^` carries,
belong to the Task that runs. `parallel` runs a Closure in a new domain, with copies of what
crosses. The same compiled code runs there, but with an empty context, so nothing that the
Closure captured exists.

The domains run in several threads, which [Carriers](src/native/prelude/Carriers.protos) calls
carriers. A program starts with one, and others start when there is work for them, up to one for
each processor that the process can use. A Task runs until it waits, and never changes its thread,
so the code of a domain never runs in two threads at once and needs no locks. `parallel` makes a
program faster when each computation takes longer than the copy of what crosses: a very small one
takes about 10 microseconds. What fills the memory with new objects gains less than what only
computes, because all the threads have the same memory, with one collector that stops them all. Only
the first thread uses the standard streams, and starts children and uses their pipes.

Each Actor has a domain too. It has a Task, with its stack, only while it starts or answers a
message, and it can continue in another thread after that. But its domain has its own places where
the code of the prelude remembers slots, so an Actor that does nothing uses about 93 KB. It
accepts 256 messages before it begins them. The others wait in order, each one in its operation or its request, and nothing limits how many a
program can leave waiting. Only the programs that name `Actor` have the code of Actors.

```text
source -> std:source/parser -> canonicalize -> LLVM IR -> opt -> llc -> cc -> executable
```

The compiler compiles itself. The executable that results runs without Protos and gives
the same LLVM IR as the compiler on Protos, also for its own sources.

[PLAT091](https://github.com/protoslang/protos/issues/1888) records why, and
[PLAT093](https://github.com/protoslang/protos/issues/1967) the native backend.
The idea comes from [INC005](https://github.com/protoslang/protos/issues/1031)
and [INC010](https://github.com/protoslang/protos/issues/1865).

The [Protos specification](https://github.com/protoslang/protos/tree/main/spec)
defines the language. This repository has no specification of its own.

## Use

    protos src/Main.protos program.protos [library [argument...]]

`library` is the directory of the Standard Library, for programs that import it.
A distribution of Protos has it in `protos/lib`. A program that receives arguments
needs it.

### The `protos-llvm` command

`protos-llvm` compiles a program to native code and runs it. It is experimental, and needs neither
Protos nor Java:

    protos-llvm examples/helloworld.protos

`protos-llvm run Entry [argument...]` does the same with the module `Entry` of the package in the
current directory, as `protos run Entry` does. That directory must have a `package.toml`, which
is not read or validated, and no directory above it is searched. Its modules are imported with
`self:`; `dep:` is not supported.

Before the file, and before or after `run`, each `--allow-library alias=target` lets the program load
a [native library](#native-libraries), as the same option of `protos` does:

    protos-llvm --allow-library ncursesw=libncursesw.so.6 --allow-library libc=libc.so.6 editor.protos

It has no other forms or options, so a file with the name `run` has to be written as `./run`. All
that comes after the file or the entry is for the program, which has the permissions of any
executable: no option limits them. It runs in the directory of the caller, with its standard streams, and its exit status is that of the
program. When the program cannot be compiled, nothing of it runs, the reason is in the standard error
and the status is 1. A wrong use of the command gives 2.

It needs Linux on x86-64 with `/proc`, and on the PATH `opt` and `llc`, of LLVM, and `cc`. It also
needs `libgc` and `libgmp`, with their development files, as [below](#native-code), where the part
of Protos that works is too, `libargon2` only for programs that use `std:crypto/password`, and `libffi` only for those that
can load a native library.
Some systems have the tools of LLVM in a directory such as `/usr/lib/llvm-20/bin`, which has to be on
the PATH. Every run compiles the program again, in a new
directory of `TMPDIR`, or of `/tmp`, where executables have to be allowed. It is removed before the
program starts.

To build it, Protos is necessary once. `LIBRARY` is the directory `protos/lib` of its distribution:

    make distribution LIBRARY=/path/to/protos/lib

After that, `bin/protos-llvm` of this repository works, and so does `bin/protos`, a link to it.
The directory `target/protos-llvm` that results is complete and can be moved. To install it for
one user, when `~/.local/bin` is on the PATH:

    mkdir -p ~/.local/lib ~/.local/bin
    cp -R target/protos-llvm ~/.local/lib/protos-llvm
    ln -s ~/.local/lib/protos-llvm/bin/protos-llvm ~/.local/bin/protos-llvm

Its `bin` has the same link. With that directory first on the PATH, `protos
file.protos` runs native code. It hides the `protos` of another distribution, which has more
options and is the one that `make` needs here.

To install another version, remove `~/.local/lib/protos-llvm` first.

### Native code

    make native PROGRAM=program.protos [LIBRARY=/path/to/protos/lib] [LIBRARIES="--allow-library name=file"]
    target/native/program [argument...]

`LIBRARY` is only for programs that import the Standard Library. Without it, those imports signal
an Error when they run. `LIBRARIES` has the [native libraries](#native-libraries) that the program
can load.

It needs `opt` and `llc`, of LLVM, `cc`, the Boehm collector, `libgc`, which manages the
memory of the program, and GMP, `libgmp`, for its large Integers and its Fractions, both with their development
files. A program that imports `std:crypto/password` also needs `libargon2`, and one that can load a native library needs `libffi`, with their
development files. The programs are for Linux on x86-64. The build keeps the original `.ll` for
self-compilation comparisons and writes the optimized IR to `.opt.ll` with LLVM's
`default<O2>` pipeline before generating the object file. Only a part of Protos works:

- Integers of any size, with `+`, `-`, `*`, `div`, `mod`, `%`, `negated`, comparisons, `bitAnd`,
  `bitOr`, `bitXor`, `bitNot`, `shiftLeft` and `shiftRight`, Booleans and `null`. Those of up to
  63 bits need no memory. Objects can have slots with the names of these messages, also of the
  comparisons, whose answer has to be a Boolean.
- Floats, Fractions and Complex numbers, with their literals, `+`, `-`, `*`, `/` and `negated`
  between numbers of any family, comparisons, `==` and `===`, `Integer(...)`, `Float(...)` and
  `Complex(...)`, `real`, `imaginary` and `hash`. They are objects, so they are slower than
  Integers of up to 63 bits. `print` writes them as `numberText` of `std:text` does.
- `Number`, `Integer`, `SmallInteger`, `BigInteger`, `Fraction`, `Float` and `Complex`, and the
  messages of objects that a number answers, such as `parent`.
- Strings, with `+`, `==`, `size`, `at`, `each` and `concat`.
- Arrays, with `[...]` and `Array(...)`, `size`, `at`, `atPut` and
  `each`, and also `a[i]` and `a[i] = value`. An object that delegates to `Array`, or to the
  prototype of Bytes, constructs with its own parent.
- Maps, with `%{...}` and `Map()`, `size`, `at`, `atPut`, `containsKey`, `atIfAbsent`,
  `remove` and `each`, and also `m[k]` and `m[k] = value`. `IdentityMap()` has the same ones.
  The factory of `%{...}` is the one that the name `Map` finds when the program runs, also one
  hidden by a variable, a slot or a context, as long as its `call` and `construct` keep the
  standard behavior; `Map()` and a factory derived from `Map` construct with their own parent.
  The keys of a Map can have their own `hash` or `==`.
- `Encoding.UTF8`, `Encoding.UTF16LE`, `Encoding.UTF16BE` and `Encoding.Latin1`, with `encode`
  and `decode`, and Bytes, with `size`, `at`, `atPut`, `add`, `addRange`, `removeAt` and `each`.
- `match(value) { ... }`, `caseOf`, and `match` of any value, with `Any`, `Capture`, and Arrays
  and Maps as matchers.
- `freeze` of any object except a module.
- `Range` and `InvertedRange`, with `each` and `eachStep`.
- `not`, `ifTrue`, `ifFalse`, `ifTrueIfFalse`, `and`, `or`, `whileTrue`, `whileFalse`, `untilTrue` and
  `untilFalse`. An object can define its own methods with these names, also by a computed
  name. The compiler can run written blocks in place for canonical Booleans and fresh
  predicate Closures; other receivers use ordinary dispatch when the selector can change.
- `ifNull` and `ifNotNull` of any value.
- `if`, `while`, `for`, `&&` and `||`.
- `toString` and `print` of any value, also of the objects that replace `toString`. The text is that
  of `std:text/internal/value_text`, so without the Standard Library only the values with their own
  `toString` have it, and `print` also writes Strings, numbers, Booleans and `null`. Only a program that
  names `toString`, or prints something that is not written there, has that module. The entry program receives `print` as an ordinary local Closure,
  which can be passed, captured, shadowed and reassigned.
- Objects with any parent, and the creation, reading and assignment of their slots.
- `==` and `hash` of any value. An object can have its own `==`, whose answer has to be a
  Boolean, and its own `hash`.
- Composition of objects, with `{ ...other }`, and `parent`, `hasSlot`, `slotValue`,
  `slotNames`, `createSlot`, `updateSlot`, `removeSlot`, `alias`, `without` and `close`. The
  name of a slot can be computed.
- The context of a function, of a block or of a module, with `context`: a value that can be
  stored, returned, passed and compared, and the messages of objects work on it. Its variables
  are its slots, also those that the program creates, changes and removes while it runs, with
  any name, before and after a Closure captured it, and `close` and `freeze` limit it. A block
  that uses `context` runs in an activation of its own, and the variables of a module are also
  the slots of its context. A function or a module that does not use `context` keeps its
  variables at fixed positions.
- `(a, b): source`, which creates several variables from the first elements of an Array.
- `recognizes` of `Array`, `String`, `Integer`, `SmallInteger`, `BigInteger`, `Fraction`, `Float`
  and `Complex`.
- Messages, `this`, `super`, and methods read as values.
- `Point(1, 2)`, which creates an object with `init`, and `construct`, which can change that.
- Default values, rest parameters, and spread in any call.
- Named arguments, also to construct an object: the standard `call` and `construct` give them
  to `init`, and keep doing it when they are copied to another object.
- Closures anywhere, with the variables that they capture and slots of their own.
- `^` and `return` in any function, also from the Closures inside it.
- `import("./file.protos")` of the program's own files, also with cycles. All of them are in
  the executable, and each one runs in its first `import`. The name can be computed while the
  program runs, also for `import.resolve` and `Actor.spawn`, as [below](#computed-names). A module is an object: its variables
  can be read, called, assigned and inherited, and `this` is the module.
- `import("self:Name")` of the modules of a package, in the compiler, which is given the directory
  of the package; [`protos-llvm run`](#the-protos-llvm-command) gives it the current one.
- `import` of the modules of the Standard Library, which are the files of the distribution. What
  they need of the system that is not in this list is missing. `std:regex/regex` supports
  Unicode 17 simple case-insensitive matching with the flag `i`; the scripts of Unicode are
  missing. A Pattern or a Match cannot go to another domain.
- `std:logging`, including frozen log events, nested field snapshots, optional supplied
  timestamps, formatters and caller-supplied sinks. Recognition reads stored state without
  invoking behavior of the candidate. The event facility stays private to its module.
- `std:crypto/hmac_sha256`, whose HMAC is written in Protos over `std:crypto/sha256`, and so
  `std:auth/jwt`.
- `std:crypto/password`, with Argon2id of the C library libargon2, which the machine that builds and
  the one that runs a program that imports the module need. Other programs do not. Each derivation
  runs in its own thread, at most 2 at once and 16 more wait; another one fails with the kind
  `capacity`. The program ends when its Tasks do, also the one that waits for a derivation.
- `future` of a Closure, and Futures, with `value`, `then`, `cancel` and `Future.all`. One Task
  of a domain runs at a time, until it waits, and the program ends when its Tasks do.
- `parallel` of a Closure, with any arguments. Arrays, Maps, Bytes, Paths, Errors, Closures and other
  objects cross as copies of one graph, with its cycles, prototypes and frozen objects. A Future,
  a context, a module, a file, a stream or something else of the system signals `NonParallelValue`.
  The `^` of a copied Closure that is not called as a method ends the whole computation.
- `Actor.spawn`, `Actor.current` and `Actor.group`, with `send`, `request`, `stop` and `termination`,
  and `cancel` and `retry` of what `send` answers. `import.resolve` and `import.isReference`, and
  `import` and `Actor.spawn` of a resolved reference. A String for `spawn` needs the name `Actor`
  before it: `A: Actor; A.spawn("./file.protos", "name")` ends the program with a message. An Actor cannot run the file of the program, nor can the Actor of the program stop.
- `clock.epochNanoseconds()`, and `timing`, with `monotonicNanoseconds`, `atNanoseconds` and
  `observeUntil`. The thread of a Task that waits for a deadline runs other Tasks, or sleeps until the
  nearest deadline. Each thread can have 65536 waits at once, and another one gives
  `IOCapacityExhausted`. `timing` can be given to an Actor when it is created.
- `entropy`, with `bytes` and `close`. The system gives the octets before the Future is answered.
  Only the file of the program has the names `clock`, `timing`, `entropy`, `execution`,
  `filesystem`, `hostPaths`, `network` and `resolver`, and only the programs
  that use them, or `context` there, have their code.
- `execution`, with `start` and `startGroup`, and their children, with `stdin`, `stdout`, `stderr`,
  `wait`, `terminate` and `endGroup`, so `std:io/commands` works. A name without `/` is searched in
  the directories of the `PATH` of the program, which is read once, and a directory of a child has
  to be absolute. The grant has up to 16 children at once, each one until it has ended and its
  three ends are closed, and another one gives `IOCapacityExhausted`. The thread waits until the
  program of a new child has started. When the program ends, it asks the children that still run
  to end, forces the end of their groups, and does not wait for them. The grant can be given to an
  Actor, but not a child nor its ends.
- `network`, with `listenTcp` and `connectTcp`, over IPv4 and IPv6, listeners, with `accept`,
  `acceptCapability`, `localPort` and `close`, and connections, with `read`, `write`, `shutdownRead`,
  `shutdownWrite`, `localEndpoint`, `remoteEndpoint`, `close` and `abort`. While one of them waits, other Tasks run.
  The thread of the program does all the operations, also those of other Actors. An IPv6 listener
  takes only IPv6 connections. The writes of a connection that have not ended can have 1 MiB, and
  another one gives `IOCapacityExhausted`. What `acceptCapability` answers can be given to an Actor when it is
  created. The program does not wait, when it ends, for what its connections still have to send.
- `resolver`, with `lookupAddresses` and `close`, which asks the C library, and so the files and
  servers that the machine uses. Each lookup runs in its own thread, at most 4 at once and 64 more
  wait; another one fails with the kind `limit`. A name that does not exist gives `noAddress`, and a
  server that does not answer `unavailable`.
- `std:http/server`, `std:http/client`, `std:http/router` and `std:http/host`, whose Workers are
  Actors. A handler module of the host is one of those that are [written in the program](#computed-names).
  `std:http/url_client` needs TLS, which is missing, also for the URLs that do not use it.
- `process.args()`, `process.environment()` and `process.setExitCode(status)`.
- `hostPaths`, with `locate` and `resolve`, and Paths, with `Path.relative()`, `child`, `==` and `hash`, also as keys
  of Maps.
- `filesystem`, which is the directory where the program starts, and the Filesystems of `hostPaths`, with
  `open`, `entries`, `remove` and `replace`. A File has `close`, `position`, `seek`, `seekBy`,
  `seekToEnd` and `size`, and `read`, `write` and `truncate` as it was opened. No File has `sync`. So
  `std:io/files`, `std:io/host_files` and `std:io/paths` work, but `setTimes` and `publishBytes` always
  give an `IOError`, as they do in Protos with its ordinary `filesystem`. Each operation ends before its
  Future is answered, so other Tasks of its thread do not run during it. Only the programs that can have
  a Filesystem have this code.
- `TextReader`, with `readText`, `readLine` and its limit, and `TextWriter`, with `writeText`,
  `writeLine` and `flush`, over any object with `read` or `write`, in the four encodings, and
  `BufferedReader` and `BufferedWriter` of `std:io/buffered_reader` and `std:io/buffered_writer`.
  All of them have `close`, and `owning`, which also closes what they use.
- `process.stdin()`, `process.stdout()` and `process.stderr()`, whose encodings are always UTF-8.
  While one of them has to wait, other Tasks run. A pipe that nothing reads gives an `IOError`.
- `Error`, `SlotNotFound`, `IOError`, `EncodingError`, `InvalidIOArgument`, `IOLifecycleError`,
  `LineTooLong`, `Cancelled`, `FutureResolutionCycle`, `NonParallelValue`, `NonTransferableValue`, `RequestOutcomeUncertain`, `InvalidReturn`, `InvalidSuper`, `InvalidPredicateResult`,
  `InvalidComparatorResult`, `InvalidComparatorOrder` and the prototypes that the
  program makes from them, with `signal` and `handle`, `fail`, and `ensure`.

The compiler rejects any other program. In a file of the Standard Library, a function with
something without support ends the program with a message when it runs, so another module of
the library works only as far as its functions do. `^` in the file of
the program outside a function is missing. A standalone program file can also be named
`module.protos`. Reading, assigning or sending an unknown member fails with `SlotNotFound`
when that code runs. A variable that nothing creates fails with `SlotNotFound` when
it is read or assigned, unless it is a standard name without support, which the compiler rejects. In a function or a module that uses `context`, a name that the program
can create in a context while it runs is also found.

The program can handle the failures of the language, such as a slot that does not exist.
An Error that nothing handles ends the program with a message, after its cleanups.

What is missing also ends the program with a message when it runs, but no handler
receives it and no cleanup runs: `shiftLeft` by more than 2147483647 bits, the text of
an object without the Standard Library, a new
slot of a module created from outside or, inside a block or a function, with
`this.name: value`, `parent` of a module, and `close` and the messages that change its slots,
and a call of `import` read as a value. So does a wait
for a Task that can never end, and a factory
derived from `TextReader` or the other readers and writers. The writes of files and
standard streams that wait have no limit, so they never give `IOCapacityExhausted`. A recursion
that is too deep ends the process without an Error. The stack of each Task has 8 MB
of addresses, and uses memory only as it grows. It exists since the Task starts to run, and up to
16 stacks of Tasks that ended are kept in each thread for others.

#### Computed names

    names: ["./shapes/Circle.protos", "./shapes/Square.protos"]
    shapes: () => [import("./shapes/Circle.protos"), import("./shapes/Square.protos")]
    shape: import(names[0])

An executable has the modules whose names are written in the program, or in what it imports, in an
`import`, `import.resolve` or `Actor.spawn`, even where that code never runs, as `shapes` here. A computed
name finds any of them, from the directory of the file that uses it. For any other file, also one that
exists when the program runs, there is an Error that the program can handle. A written name whose
file cannot be read does the same when it runs, and does not stop the compilation. But the compiler
still rejects a program that uses a slot of that module when nothing else creates one with its name.

As in Protos, `import.resolve` of the path of a file does not look for the file: `import` of that
reference fails, and an Actor of it ends when it starts. The executable of a program with computed
names contains the paths of its modules, relative to the program.

#### Native libraries

A program calls functions of C libraries with `std:ffi` and `import("ffi:name")`, so
`std:terminal/screen`, `std:clipboard`, `std:sqlite` and `std:llvm` work. The program can load only
the libraries that were given when it was compiled, each one with its name there and its file, which
is a path or a name that the system finds:

    make native PROGRAM=notes.protos LIBRARY=... LIBRARIES="--allow-library sqlite3=libsqlite3.so.0"

Any other name signals `unauthorized-library`. The library is opened in the first `import` of it, and
one that is not there signals `library-unavailable` then. Only the Actor of the program can use
libraries. A call stops its thread until it returns. The Actors of other threads continue, and after
the first library is loaded the thread of the program takes no new Actors, so they also continue with
one processor. What the program did not release is released when it ends, the last one first, also
after an Error. A library can do all that the process can, and an error in it can end the program.

There are some differences with Protos. Without any library, `import("ffi:name")` signals
`unauthorized-library`, where Protos signals an ordinary Error, and `FFI.allocate` works. Protos only
calls the signatures that its executable was built with, and here any signature that `std:ffi`
accepts works. A function read from a library is a Closure: it has the same messages, but
each read answers another object. While a `Screen` is open, Ctrl+C ends the
program with the status 1 and the terminal restored, which ncurses does, where Protos ends with 130.

## Development

`make test` runs the tests. It needs `protos` on the PATH; use
`make test PROTOS=/path/to/protos` for another one.
`make test-library LIBRARY=/path/to/protos/lib` runs
[a program](tests/Library.protos) that imports the Standard Library.
`make test-files LIBRARY=...` runs [another one](tests/Files.protos) that uses files,
streams and Actors, also with the compiler run by itself.
`make -j4 test-native LIBRARY=...` runs programs directly in Protos and as native code, and others that
must end with an Error, use little memory, also with Tasks that wait, use the standard
streams, run in two domains of the same process, or run in several threads, also with only one
processor. `make test-native-package`, which it includes, does the same as the first with a
[package](tests/native/package). When all pass, its last line is
`ALL NATIVE TESTS PASSED`. What the compiler rejects is in `make test`, or alone in
`make test-native-rejected`. `make test-native-library LIBRARY=...` does the same with the
Standard Library, and with programs that use files and the network of the machine itself, and
`make test-native-foreign`, which it includes, with a [C library](tests/native/Foreign.c). `make test-native-self LIBRARY=...` compiles
the compiler on Protos and again with the executable that results, compares the LLVM IR of both,
and does the same with a small program. `make test-native-launcher LIBRARY=...` builds the
distribution of `protos-llvm` and [tests it](tests/launcher/Launcher.sh) without Protos on the PATH.
`make -j8 unicode UNICODE=directory` writes the tables of
[`std:regex/regex`](src/native/prelude/UnicodeTables.protos) and of the
[names of `resolver`](src/native/prelude/LabelTables.protos) again. The directory must contain these files of
Unicode 17.0.0, which are in `https://www.unicode.org/Public/17.0.0/ucd` and in its directory `extracted`:
`DerivedGeneralCategory.txt`, `DerivedCoreProperties.txt`, `PropList.txt`, `CaseFolding.txt`,
`DerivedNormalizationProps.txt`, `DerivedBidiClass.txt`, `DerivedJoiningType.txt`,
`HangulSyllableType.txt` and `Scripts.txt`.
`CASE_FOLDING=/path/to/CaseFolding.txt` supplies `CaseFolding.txt` separately.
`make benchmark-native` measures `fib` as
native code, and `PROGRAM=benchmarks/native/Sends.protos` chooses sends. `Objects.protos`,
`Strings.protos`, `Arrays.protos`, `Maps.protos`, `Matching.protos`, `Ranges.protos`, `Returns.protos`,
`Errors.protos`, `Cleanups.protos`, `Construction.protos`, `Arguments.protos`, `Modules.protos`, `Futures.protos` and `Parallel.protos` measure what
their names say, and so do `Library.protos`, `Parser.protos`, `Files.protos` and `Filesystems.protos`, which need `LIBRARY`.
`Carriers.protos` gives work to all the processors.
`WindowResize.protos` resizes a modern `std:ui` editor window 200 times, drawing each
frame at 200 x 50 through a minimal checksum screen, without a terminal or FFI. It needs
`LIBRARY` and prints the checksum for comparison with a direct Protos run.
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

`make -j8 test-conformance-native`, with the same `LIBRARY`, `CONFORMANCE` and `AREAS`, runs
them as native code, each one in its own process. It shows the tests with a result that is
not the expected one, and counts apart those that end because something has no support.
Without `AREAS`, it runs the whole suite: the 7854 tests of its 434 files pass.
`AREAS="string/concat"` runs one file again.

Issues are tracked in
[protoslang/protos](https://github.com/protoslang/protos/issues).

## License

[Adaptive Public License 1.0](LICENSE.TXT) (APL-1.0).
