# THE LICENSED WORK IS PROVIDED UNDER THE TERMS OF THE ADAPTIVE PUBLIC LICENSE
# ("LICENSE") AS FIRST COMPLETED BY: Guillermo Adrián Molina. ANY USE, PUBLIC
# DISPLAY, PUBLIC PERFORMANCE, REPRODUCTION OR DISTRIBUTION OF, OR PREPARATION
# OF DERIVATIVE WORKS BASED ON, THE LICENSED WORK CONSTITUTES RECIPIENT'S
# ACCEPTANCE OF THIS LICENSE AND ITS TERMS, WHETHER OR NOT SUCH RECIPIENT
# READS THE TERMS OF THE LICENSE. "LICENSED WORK" AND "RECIPIENT" ARE DEFINED
# IN THE LICENSE. A COPY OF THE LICENSE IS LOCATED IN THE TEXT FILE ENTITLED
# "LICENSE.TXT" ACCOMPANYING THE CONTENTS OF THIS FILE. IF A COPY OF THE
# LICENSE DOES NOT ACCOMPANY THIS FILE, A COPY OF THE LICENSE MAY ALSO BE
# OBTAINED AT THE FOLLOWING WEB SITE:
# https://github.com/protoslang/protos-in-protos
#
# Software distributed under the License is distributed on an "AS IS" basis,
# WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
# the specific language governing rights and limitations under the License.

PROTOS ?= protos

# The Standard Library of a distribution, its directory `protos/lib`.
LIBRARY ?=

# The conformance tests of a copy of protoslang/protos, its directory
# `protos/tests/conformance`, and the areas to run.
CONFORMANCE ?=
AREAS ?= actor/ boolean/ bytes/ call/ collections/ control/ core-surface/ encoding/ equality/ error/ \
	execution-context/ float/ future/ group/ integer/ matching/ modules/ number/ numeric-conversion/ \
	numeric-equality/ object/ object-structural/ path/ reflection/ $(REGRESSIONS) string/ surface-sugar/ \
	text-reader/ text-writer/ library/collections/array-parallel- library/io/files/ library/io/paths/

# Native code runs all of them.
test-conformance-native: AREAS = $(shell cd "$(CONFORMANCE)" && ls -d */)

# Without `deep-recursive-closure-call-stack-capacity`, which overflows the stack of
# the host and ends the whole run.
REGRESSIONS := $(addprefix regression/,closure- inline- nonlocal- parallel- receiver- super-)

# The IR of a file, with the version of LLVM, which the programs that import `std:runtime` read.
versioned = { cat $(1); opt --version | awk '/LLVM version/ { \
	printf "@llvm_version = internal constant [%d x i8] c\"%s\\00\"\n", length($$3) + 1, $$3 }'; }

# Links the object `$(1).o` to the executable $(1). Only a program that uses passwords, whose
# optimized IR `$(1).opt.ll` calls Argon2id, needs libargon2. Only one that can load a library needs
# libffi, and libm, so that the library can find its functions in it.
define link
cc $(1).o -lgc -lgmp $$(grep -q '@argon2id_hash_raw(' $(1).opt.ll && echo -largon2) \
	$$(grep -q '@ffi_call(' $(1).opt.ll && echo -lffi -Wl,--no-as-needed -lm) -o $(1)
endef

# Writes the data of the prelude that comes from the directory UNICODE, with files of its database.
unicode:
	$(PROTOS) tools/UnicodeTables.protos "$(UNICODE)" src/native/prelude $(if $(CASE_FOLDING),"$(CASE_FOLDING)")

.PHONY: unicode native distribution test-native-foreign test-native-network test-native-password-tasks test test-native-launcher test-native test-native-rejected test-native-same test-native-private-names test-native-errors test-native-limits test-native-streams test-native-children test-native-domains test-native-one-processor test-native-package test-native-parts test-native-library test-native-library-parts test-native-self test-library test-files test-parser test-conformance test-conformance-native test-conformance-native-groups benchmark benchmark-native benchmark-parser benchmark-self

# Compiles PROGRAM, a Protos file, to the executable of the same name in `target`. LIBRARIES has
# the native libraries that it can load, each one as `--allow-library name=file`.
LIBRARIES ?=
PROGRAM ?= benchmarks/native/Fibonacci.protos
EXECUTABLE = target/native/$(basename $(notdir $(PROGRAM)))

# The compiler to native code, on Protos. The tests use its executable, which is much faster.
NATIVE_COMPILER ?= $(PROTOS) src/NativeMain.protos
COMPILED_COMPILER = target/native/NativeMain

$(COMPILED_COMPILER): $(shell find src $(LIBRARY) -type f)
	@test -d "$(LIBRARY)/source/parser" || { echo "LIBRARY has to be the directory protos/lib of a distribution of Protos"; exit 1; }
	@$(MAKE) -s native PROGRAM=src/NativeMain.protos NATIVE_COMPILER="$(PROTOS) src/NativeMain.protos"

native:
	mkdir -p target/native
	$(NATIVE_COMPILER) $(LIBRARIES) src/native $(PROGRAM) $(EXECUTABLE).ll $(LIBRARY)
	$(call versioned,$(EXECUTABLE).ll) | opt -S -passes='default<O2>' - -o $(EXECUTABLE).opt.ll
	llc -O2 -relocation-model=pic -filetype=obj $(EXECUTABLE).opt.ll -o $(EXECUTABLE).o
	$(call link,$(EXECUTABLE))

# A directory with the command `protos-llvm` and all its files, which can be moved. The license
# of the Standard Library is that of the distribution, or of the sources, that has LIBRARY.
DISTRIBUTION = target/protos-llvm

distribution:
	@test -d "$(LIBRARY)/source/parser" || { echo "LIBRARY has to be the directory protos/lib of a distribution of Protos"; exit 1; }
	$(MAKE) native PROGRAM=src/NativeMain.protos
	rm -rf $(DISTRIBUTION)
	mkdir -p $(DISTRIBUTION)/bin $(DISTRIBUTION)/libexec $(DISTRIBUTION)/native $(DISTRIBUTION)/protos
	install -m 755 bin/protos-llvm $(DISTRIBUTION)/bin/protos-llvm
	ln -s protos-llvm $(DISTRIBUTION)/bin/protos
	install -m 755 target/native/NativeMain $(DISTRIBUTION)/libexec/protos-llvm
	cp -R src/native/runtime src/native/prelude $(DISTRIBUTION)/native
	cp LICENSE.TXT README.md $(DISTRIBUTION)
	cp -R "$(LIBRARY)" $(DISTRIBUTION)/protos/lib
	cp "$(LIBRARY)/../../LICENSE.TXT" $(DISTRIBUTION)/protos
	echo "source_revision=$$(git describe --always --dirty --abbrev=40 --exclude '*')" > $(DISTRIBUTION)/SOURCE.txt

test:
	$(PROTOS) test --project . --fixtures src/native

# The parts do not depend on each other, so `make -j4 test-native` runs them at once.
# Each test prints a line when it passes, and the last line says that all of them did.
test-native: $(COMPILED_COMPILER)
	@$(MAKE) -s test-native-parts NATIVE_COMPILER=$(COMPILED_COMPILER)

test-native-parts: test-native-same test-native-private-names test-native-errors test-native-limits test-native-streams test-native-children test-native-domains test-native-one-processor test-native-package
	@echo "ALL NATIVE TESTS PASSED"

# What the compiler rejects, which `make test` runs too, so `make test-native` does not.
test-native-rejected:
	@$(PROTOS) test --project . --fixtures src/native --file tests/native/Rejected.protos

# The same programs must print the same directly in Protos and compiled to an executable.
test-native-same: $(addprefix test-native-same-,Basics Objects Collections Shadowing Control Selectors Names Missing Print PrintContext Maps Matching Equality Keys Construction Forwarding Factories Encodings Modules ModuleNames Reflection Structure Values Integers Floats Fractions Complexes Futures Isolation Actors Carriers Clocks Entropy Contexts Streams Indexing Executions ManyFiles)

test-native-same-%:
	@$(MAKE) -s native PROGRAM=tests/native/$*.protos
	@$(PROTOS) tests/native/$*.protos > target/native/$*.direct
	@target/native/$* > target/native/$*.compiled
	@cmp target/native/$*.direct target/native/$*.compiled
	@echo "passed: tests/native/$*.protos"

# The programs that run in several threads must print the same when there is only one processor.
test-native-one-processor: $(addprefix test-native-one-processor-,Futures Isolation Actors Carriers Clocks Executions)

test-native-one-processor-%: test-native-same-%
	@taskset -c $$(taskset -cp $$$$ | sed 's/.*: //; s/[-,].*//') target/native/$* > target/native/$*.single
	@cmp target/native/$*.direct target/native/$*.single
	@echo "passed: tests/native/$*.protos with one processor"

# The same private module runs in the reference interpreter and as native code.
test-native-private-names: $(addprefix test-native-private-name-,Literal Computed Reassigned Default Escaped Context)

test-native-private-name-%:
	@mkdir -p target/native
	@$(NATIVE_COMPILER) src/native tests/native/PrivateNames.protos target/native/private-$*.ll tests/native/names/$*
	@$(call versioned,target/native/private-$*.ll) | opt -S -passes='default<O2>' - -o target/native/private-$*.opt.ll
	@llc -O2 -relocation-model=pic -filetype=obj target/native/private-$*.opt.ll -o target/native/private-$*.o
	@cc target/native/private-$*.o -lgc -lgmp -o target/native/private-$*
	@$(PROTOS) src/Main.protos tests/native/PrivateNames.protos tests/native/names/$* > target/native/private-$*.direct
	@target/native/private-$* > target/native/private-$*.compiled
	@cmp target/native/private-$*.direct target/native/private-$*.compiled
	@echo "passed: private names $*"

# Each line of the file has the message of an Error and the program that it must end. Compiling
# takes almost all the time, so they are modules of one program, which only loads the one with
# the number that it receives. Those that use a name that only the program has are in it, and
# those that start by declaring one of these names again need their own program.
ERRORS = tests/native/Errors.txt
ERROR_FILES = target/native/errors
PROGRAM_NAMES = process|print|hostPaths|filesystem|clock|entropy|timing|execution|network|resolver
DECLARES_NAME = ^[(]?($(PROGRAM_NAMES))[:,]
ALONE_ERRORS = $(shell cut -d '|' -f 2- $(ERRORS) | grep -nE '$(DECLARES_NAME)' | cut -d : -f 1)
GROUPED_ERRORS = $(filter-out $(ALONE_ERRORS),$(shell seq $$(wc -l < $(ERRORS))))

test-native-errors: $(addprefix test-native-error-,$(ALONE_ERRORS))
	@mkdir -p $(ERROR_FILES)
	@awk -v files=$(ERROR_FILES) '{ bar = index($$0, "|"); program = substr($$0, bar + 1); \
		name = files "/" NR; print "Error: " substr($$0, 1, bar - 1) > (name ".expected"); close(name ".expected"); \
		print program > (name ".protos"); close(name ".protos"); \
		print "if(process.args()[0] == \"" NR "\") {"; \
		print (program ~ /$(PROGRAM_NAMES)/ ? program : "import(\"./" NR ".protos\")"); print "}" }' \
		$(ERRORS) > $(ERROR_FILES)/Errors.protos
	@$(MAKE) -s native PROGRAM=$(ERROR_FILES)/Errors.protos LIBRARY=
	@failed=0; for number in $(GROUPED_ERRORS); do \
		if ! target/native/Errors $$number 2> $(ERROR_FILES)/$$number.message && \
			cmp $(ERROR_FILES)/$$number.expected $(ERROR_FILES)/$$number.message; \
		then echo "passed: line $$number of $(ERRORS)"; \
		else echo "FAILED: line $$number of $(ERRORS)"; failed=1; fi; \
	done; exit $$failed

test-native-error-%:
	@mkdir -p target/native
	@sed -n '$*p' $(ERRORS) | cut -d '|' -f 2- > target/native/Error$*.protos
	@$(MAKE) -s native PROGRAM=target/native/Error$*.protos LIBRARY=
	@! target/native/Error$* 2> target/native/Error$*.message
	@echo "Error: $$(sed -n '$*p' $(ERRORS) | cut -d '|' -f 1)" | cmp - target/native/Error$*.message
	@echo "passed: line $* of $(ERRORS)"

# A nonzero Integer with too many bits must end the program with a message, and programs that
# create many objects, Strings and Arrays must finish with 16 MB for them. Every function
# takes as many arguments as the longest call, so the prelude must not have one with three.
test-native-limits:
	@$(MAKE) -s native PROGRAM=tests/native/Overflow.protos LIBRARY=
	@grep -q '^@width = internal constant i64 2$$' target/native/Overflow.ll
	@! target/native/Overflow > target/native/Overflow.printed 2> target/native/Overflow.message
	@echo 4611686018427387904 | cmp - target/native/Overflow.printed
	@echo "Error: an Integer of more than 2147483647 bits is not supported yet" | cmp - target/native/Overflow.message
	@echo "passed: tests/native/Overflow.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Memory.protos
	@GC_MAXIMUM_HEAP_SIZE=16777216 target/native/Memory > target/native/Memory.printed
	@printf '1000\n999\n1000000\n' | cmp - target/native/Memory.printed
	@echo "passed: tests/native/Memory.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Texts.protos
	@GC_MAXIMUM_HEAP_SIZE=16777216 target/native/Texts > target/native/Texts.printed
	@printf '1000\n999\nétext\n' | cmp - target/native/Texts.printed
	@echo "passed: tests/native/Texts.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Tasks.protos
	@GC_MAXIMUM_HEAP_SIZE=16777216 target/native/Tasks > target/native/Tasks.printed
	@printf '500\n100000\n' | cmp - target/native/Tasks.printed
	@echo "passed: tests/native/Tasks.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Collected.protos
	@ulimit -v 409600 && target/native/Collected > target/native/Collected.printed
	@printf '599994\n' | cmp - target/native/Collected.printed
	@echo "passed: tests/native/Collected.protos"
	@$(MAKE) -s native PROGRAM=tests/native/IdleActors.protos
	@ulimit -v 4194304 && GC_MAXIMUM_HEAP_SIZE=268435456 target/native/IdleActors > target/native/IdleActors.printed
	@printf '499500\n100999\n' | cmp - target/native/IdleActors.printed
	@echo "passed: tests/native/IdleActors.protos"

# The same program runs in two domains of one process, one after the other, and each time it
# must print what it prints directly in Protos. At the end, few of its stacks can be left.
test-native-domains:
	@mkdir -p target/native
	@$(NATIVE_COMPILER) src/native tests/native/Domains.protos target/native/DomainsOnce.ll
	@sed 's/^define i32 @main(/define internal i32 @first(/' target/native/DomainsOnce.ll | \
		cat - tests/native/Domains.ll > target/native/Domains.ll
	@$(call versioned,target/native/Domains.ll) | opt -S -passes='default<O2>' - -o target/native/Domains.opt.ll
	@llc -O2 -relocation-model=pic -filetype=obj target/native/Domains.opt.ll -o target/native/Domains.o
	@cc target/native/Domains.o -lgc -lgmp -o target/native/Domains
	@$(PROTOS) tests/native/Domains.protos > target/native/Domains.direct
	@target/native/Domains > target/native/Domains.compiled 2> target/native/Domains.size
	@cat target/native/Domains.direct target/native/Domains.direct | cmp - target/native/Domains.compiled
	@echo "passed: tests/native/Domains.protos"

# The program of a package, compiled with its directory, must print what `protos run` prints
# there.
test-native-package:
	@mkdir -p target/native
	@$(NATIVE_COMPILER) src/native tests/native/package/self:Main target/native/Package.ll
	@$(call versioned,target/native/Package.ll) | opt -S -passes='default<O2>' - -o target/native/Package.opt.ll
	@llc -O2 -relocation-model=pic -filetype=obj target/native/Package.opt.ll -o target/native/Package.o
	@cc target/native/Package.o -lgc -lgmp -o target/native/Package
	@cd tests/native/package && $(PROTOS) run Main > $(CURDIR)/target/native/Package.direct
	@target/native/Package > target/native/Package.compiled
	@cmp target/native/Package.direct target/native/Package.compiled
	@! grep WRONG target/native/Package.compiled
	@echo "passed: tests/native/package"

# Programs that use the standard streams: a copy of the input, an input that comes late, and an
# output that nothing reads, without an input.
LATE_INPUT = { sleep 1; printf a; sleep 1; printf b; sleep 1; }

test-native-streams:
	@$(MAKE) -s native PROGRAM=tests/native/Echo.protos
	@{ cat README.md; printf 'ñ €\r\n\n%070000d\nend' 0; } > target/native/Echo.input
	@$(PROTOS) tests/native/Echo.protos < target/native/Echo.input > target/native/Echo.direct
	@target/native/Echo < target/native/Echo.input > target/native/Echo.compiled
	@cmp target/native/Echo.direct target/native/Echo.compiled
	@cat target/native/Echo.input | target/native/Echo | cmp target/native/Echo.direct -
	@echo "passed: tests/native/Echo.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Waiting.protos
	@$(LATE_INPUT) | $(PROTOS) tests/native/Waiting.protos 2> target/native/Waiting.direct-error | cat > target/native/Waiting.direct
	@$(LATE_INPUT) | target/native/Waiting 2> target/native/Waiting.compiled-error | { sleep 5; cat; } > target/native/Waiting.compiled
	@cmp target/native/Waiting.direct target/native/Waiting.compiled
	@cmp target/native/Waiting.direct-error target/native/Waiting.compiled-error
	@! grep WRONG target/native/Waiting.compiled
	@echo "passed: tests/native/Waiting.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Broken.protos
	@timeout 10 target/native/Broken 2> target/native/Broken.message <&- | head -n 1 > target/native/Broken.printed
	@echo text | cmp - target/native/Broken.printed
	@printf 'no input\nbroken\n' | cmp - target/native/Broken.message
	@echo "passed: tests/native/Broken.protos"

# A program that ends asks its children to end, and forces the end of its groups.
test-native-children:
	@$(MAKE) -s native PROGRAM=tests/native/ChildEnd.protos
	@rm -f target/native/ChildEnd.stopped target/native/ChildEnd.alive
	@timeout 10 target/native/ChildEnd > target/native/ChildEnd.printed
	@printf 'ready\nready\n' | cmp - target/native/ChildEnd.printed
	@sleep 2
	@echo stopped | cmp - target/native/ChildEnd.stopped
	@test ! -e target/native/ChildEnd.alive
	@echo "passed: tests/native/ChildEnd.protos"

# The same for programs that import the Standard Library, and what it has without support
# must end the program with a message, only when it runs.
test-native-library: $(COMPILED_COMPILER)
	@$(MAKE) -s test-native-library-parts NATIVE_COMPILER=$(COMPILED_COMPILER)

test-native-library-parts: $(addprefix test-native-same-,Library Parser Buffers Roots Vectors Regexes Logging Hmac Passwords Filesystems Commands ValueTexts Parallel Sockets Resolvers Exchanges)
	@$(MAKE) -s test-native-password-tasks
	@$(MAKE) -s test-native-foreign
	@$(MAKE) -s test-native-network
	@mkdir -p target/native/literals
	@cp tests/native/Literals.protos src/frontend/Canonicalizer.protos target/native/literals
	@$(MAKE) -s native PROGRAM=target/native/literals/Literals.protos
	@$(PROTOS) target/native/literals/Literals.protos > target/native/Literals.direct
	@target/native/Literals > target/native/Literals.compiled
	@cmp target/native/Literals.direct target/native/Literals.compiled
	@echo "passed: tests/native/Literals.protos"
	@$(MAKE) -s native PROGRAM=tests/native/Files.protos
	@$(MAKE) -s test-native-files-direct RUN_NATIVE_FILES="$(PROTOS) tests/native/Files.protos"
	@$(MAKE) -s test-native-files-compiled RUN_NATIVE_FILES=target/native/Files
	@diff -r --no-dereference target/native/files-direct target/native/files-compiled
	@cmp target/native/files-direct.output target/native/files-compiled.output
	@echo "passed: tests/native/Files.protos"

# A C library compiled for the tests, and another one that does not exist.
FOREIGN = $(CURDIR)/target/native/libForeign.so
FOREIGN_LIBRARIES = --allow-library first=$(FOREIGN) --allow-library missing=libnope.so.9

# Programs that call the library, also while Actors work, with what they release when they end,
# and one without libraries, which does not need libffi.
test-native-foreign:
	@mkdir -p target/native
	@cc -O1 -shared -fPIC tests/native/Foreign.c -o $(FOREIGN)
	@$(MAKE) -s native PROGRAM=tests/native/Foreign.protos LIBRARIES="$(FOREIGN_LIBRARIES)"
	@target/native/Foreign > target/native/Foreign.printed
	@tail -n 1 target/native/Foreign.printed | grep -qx libraries && ! grep WRONG target/native/Foreign.printed
	@echo "passed: tests/native/Foreign.protos"
	@$(MAKE) -s native PROGRAM=tests/native/ForeignEnd.protos LIBRARIES="$(FOREIGN_LIBRARIES)"
	@target/native/ForeignEnd > target/native/ForeignEnd.printed
	@printf 'closed 2\nreleased 2\nthe end\nclosed 5\nclosed 4\nclosed 3\nclosed 1\n' | cmp - target/native/ForeignEnd.printed
	@! target/native/ForeignEnd fails > target/native/ForeignEnd.printed 2>&1
	@printf 'closed 2\nreleased 2\nclosed 5\nclosed 4\nclosed 3\nclosed 1\nError: nothing handled an Error of the program\n' | \
		cmp - target/native/ForeignEnd.printed
	@echo "passed: tests/native/ForeignEnd.protos"
	@$(MAKE) -s native PROGRAM=tests/native/ForeignActors.protos LIBRARIES="$(FOREIGN_LIBRARIES)"
	@target/native/ForeignActors > target/native/ForeignActors.printed
	@printf '800010\nthey worked meanwhile\ntrue\n' | cmp - target/native/ForeignActors.printed
	@taskset -c $$(taskset -cp $$$$ | sed 's/.*: //; s/[-,].*//') target/native/ForeignActors > target/native/ForeignActors.single
	@cmp target/native/ForeignActors.printed target/native/ForeignActors.single
	@echo "passed: tests/native/ForeignActors.protos"
	@$(MAKE) -s native PROGRAM=tests/native/ForeignMemory.protos LIBRARIES=
	@target/native/ForeignMemory > target/native/ForeignMemory.printed
	@printf 'unauthorized-library\n42\nreleased\n' | cmp - target/native/ForeignMemory.printed
	@! grep -q '@ffi_call(\|@GC_dlopen(' target/native/ForeignMemory.ll
	@echo "passed: tests/native/ForeignMemory.protos"

# Derivations run in their own threads, so this only runs as native code, also with one processor.
PASSWORD_TASKS = true\n18\ncapacity\ncancelled\ncapacity\n18\ncancelled\n3\ntrue\n

test-native-password-tasks:
	@$(MAKE) -s native PROGRAM=tests/native/PasswordTasks.protos
	@target/native/PasswordTasks > target/native/PasswordTasks.printed
	@printf '$(PASSWORD_TASKS)' | cmp - target/native/PasswordTasks.printed
	@taskset -c $$(taskset -cp $$$$ | sed 's/.*: //; s/[-,].*//') target/native/PasswordTasks > target/native/PasswordTasks.single
	@printf '$(PASSWORD_TASKS)' | cmp - target/native/PasswordTasks.single
	@echo "passed: tests/native/PasswordTasks.protos"

# The network of the machine itself with one processor, lookups, which run in their own threads, and an
# HTTP host, whose Workers import a module that Protos cannot find without a special library.
RESOLVER_TASKS = 68\n2\ncancelled\nlimit\nright\n67\ntrue\ntrue\ntrue\ntrue\ntrue\ntrue\ntrue\ntrue\n10\n
HOSTING = true\nHello, /world\n40\ntrue\ntrue\ntrue\n
HOSTING_LIBRARY = target/native/hosting

test-native-network:
	@$(MAKE) -s test-native-one-processor-Sockets test-native-one-processor-Exchanges
	@$(MAKE) -s native PROGRAM=tests/native/ResolverTasks.protos
	@target/native/ResolverTasks > target/native/ResolverTasks.printed
	@printf '$(RESOLVER_TASKS)' | cmp - target/native/ResolverTasks.printed
	@taskset -c $$(taskset -cp $$$$ | sed 's/.*: //; s/[-,].*//') target/native/ResolverTasks > target/native/ResolverTasks.single
	@printf '$(RESOLVER_TASKS)' | cmp - target/native/ResolverTasks.single
	@echo "passed: tests/native/ResolverTasks.protos"
	@mkdir -p $(HOSTING_LIBRARY)/greeter
	@ln -sfn "$(abspath $(LIBRARY))"/* $(HOSTING_LIBRARY)
	@cp tests/native/modules/Greeter.protos $(HOSTING_LIBRARY)/greeter/module.protos
	@$(MAKE) -s native PROGRAM=tests/native/Hosting.protos LIBRARY=$(HOSTING_LIBRARY)
	@target/native/Hosting > target/native/Hosting.printed
	@printf '$(HOSTING)' | cmp - target/native/Hosting.printed
	@taskset -c $$(taskset -cp $$$$ | sed 's/.*: //; s/[-,].*//') target/native/Hosting > target/native/Hosting.single
	@printf '$(HOSTING)' | cmp - target/native/Hosting.single
	@echo "passed: tests/native/Hosting.protos"

# The executable of the compiler must give the same LLVM IR as the compiler on Protos, for
# the compiler itself and for a program that does not import the Standard Library.
test-native-self:
	@$(MAKE) -s native PROGRAM=src/NativeMain.protos
	@target/native/NativeMain src/native src/NativeMain.protos target/native/NativeMain.self.ll $(LIBRARY)
	@cmp target/native/NativeMain.ll target/native/NativeMain.self.ll
	@echo "passed: src/NativeMain.protos"
	@$(MAKE) -s native PROGRAM=benchmarks/native/Fibonacci.protos LIBRARY=
	@target/native/NativeMain src/native benchmarks/native/Fibonacci.protos target/native/Fibonacci.self.ll
	@cmp target/native/Fibonacci.ll target/native/Fibonacci.self.ll
	@echo "passed: benchmarks/native/Fibonacci.protos"

# The command of a distribution, without Protos on the PATH, must do what Protos does.
test-native-launcher: distribution
	@sh tests/launcher/Launcher.sh $(DISTRIBUTION) target/native/launcher "$(PROTOS)"

# Runs a program in a new directory with some files, and keeps what it prints and its status.
# The pipe must not stop who reads it.
test-native-files-%:
	@rm -rf target/native/files-$*
	@mkdir -p target/native/files-$*/inner
	@cd target/native/files-$* && printf 'first ñ\n' > first.txt && printf '\377\376' > wrong && \
		printf 'content' > emptied && printf 'content' > changed && ln -s first.txt link && \
		ln -s none broken && mkfifo pipe
	@$(RUN_NATIVE_FILES) target/native/files-$* one 'ñ €' > target/native/files-$*.output; \
		echo "status $$?" >> target/native/files-$*.output
	@rm target/native/files-$*/pipe
	@grep -q '^status 7$$' target/native/files-$*.output && ! grep WRONG target/native/files-$*.output

# The same program must finish directly in Protos and with this compiler.
test-library:
	$(PROTOS) tests/Library.protos
	$(PROTOS) src/Main.protos tests/Library.protos "$(LIBRARY)"

# The same program directly in Protos, with this compiler, and with this compiler run by
# itself. Each one writes in a new temporary directory, and all must print the same.
RUN_FILES = printf 'first\nsecond\n' | VALUE=here $(PROTOS)

test-files:
	work=$$(mktemp -d) && mkdir $$work/1 $$work/2 $$work/3 && \
	$(RUN_FILES) tests/Files.protos $$work/1 last > $$work/direct && \
	$(RUN_FILES) src/Main.protos tests/Files.protos "$(LIBRARY)" $$work/2 last > $$work/compiled && \
	$(RUN_FILES) src/Main.protos src/Main.protos "$(LIBRARY)" tests/Files.protos "$(LIBRARY)" \
		$$work/3 last > $$work/self && \
	cat $$work/direct && cmp $$work/direct $$work/compiled && cmp $$work/direct $$work/self

test-conformance:
	$(PROTOS) run tests/conformance "$(LIBRARY)" "$(CONFORMANCE)" $(AREAS)

# The same tests as native code, with the executable of the compiler. The compiler rejects a
# program with something without support, but in the Standard Library that only ends the test
# that runs it. So the tests are inside a library made of links, where each file has a module
# that gives its tests. Almost all the time goes to compiling, so a program has up to GROUP_SIZE
# files of an area, but each test runs in its own process, which only loads the file of the test.
# `make -j8` makes several programs at once.
SUITES = target/native/conformance
GROUP_SIZE = 12
SUITE_FILES = $(shell cd "$(CONFORMANCE)" && { cut -f 1 manifest.tsv; \
	cut -f 1 actor/manifest.tsv | sed 's|^|actor/|'; cut -f 1 group/manifest.tsv | sed 's|^|group/|'; \
	cut -f 1 process/manifest.tsv | sed 's|^|process/|'; } | \
	grep '\.protos$$' | awk -v areas="$(AREAS)" '{ count = split(areas, starts, " "); \
	for(i = 1; i <= count; i++) if(index($$0, starts[i]) == 1) { print; next } }')

test-conformance-native: $(COMPILED_COMPILER)
	@mkdir -p $(SUITES)/library/suites
	@ln -sfn "$(abspath $(LIBRARY))"/* $(SUITES)/library
	@ln -sfn "$(abspath $(CONFORMANCE))" $(SUITES)/library/conformance
	@printf '%s\n' $(subst /,+,$(basename $(SUITE_FILES))) | awk -F + '{ \
		print ($$1 == "process" ? $$0 : $$1 "+" int(count[$$1]++ / $(GROUP_SIZE))) "\t" $$0 }' > $(SUITES)/groups.tsv
	@$(MAKE) -s test-conformance-native-groups SUITE_GROUPS="$$(cut -f 1 $(SUITES)/groups.tsv | sort -u | tr '\n' ' ')"

test-conformance-native-groups: $(addprefix test-conformance-native-group-,$(SUITE_GROUPS))
	@awk -F '\t' '{ count[$$1]++ } $$1 == "different" || $$1 == "not loaded" { print $$1 ": " $$2 ": " $$3 } \
		END { printf "passed %d, without support %d, different %d, files that do not load %d\n", \
		count["passed"], count["unsupported"], count["different"], count["not loaded"] }' \
		$(patsubst %,$(SUITES)/%/results,$(SUITE_GROUPS))

# The program of a group, which has the line of `Native.protos` with `SUITE` once for each file.
# The tests of `process` run in an Actor, inside a function that gives them their Processes.
define conformance_program
	@while IFS= read -r suite; do mkdir -p $(SUITES)/library/suites/$$suite && \
		echo "this.tests: import(\"../../conformance/$$(echo $$suite | tr + /).protos\").tests" \
			> $(SUITES)/library/suites/$$suite/module.protos; done < $(SUITES)/$(1)/suites
	@awk 'NR == FNR { suites[++count] = $$0; next } \
		/suites\/SUITE/ { for(i = 1; i <= count; i++) { line = $$0; sub(/SUITE/, suites[i], line); \
			print line (i < count ? "," : "") } next } { print }' \
		$(SUITES)/$(1)/suites tests/conformance/Native.protos > $(SUITES)/$(1)/Main.protos
endef

define process_program
	@cp tests/conformance/Process.protos $(SUITES)/$(1)/Main.protos
	@cp tests/conformance/ProcessRunner.protos $(SUITES)/$(1)/Runner.protos
	@{ echo 'testsOf: (process, otherProcess, emptyProcess) => {'; 		cat "$(CONFORMANCE)/$(subst +,/,$(1)).protos"; printf 'tests\n}\n'; } > $(SUITES)/$(1)/Cases.protos
endef

# A group of files, with `+` in place of `/` in their names. Each line of `results` has what
# happened, the test, and the last line that it printed. The program receives the number of the
# file, except that of `process`, which has only one, and the number of the test.
test-conformance-native-group-%:
	@mkdir -p $(SUITES)/$*
	@awk -F '\t' '$$1 == "$*" { print $$2 }' $(SUITES)/groups.tsv > $(SUITES)/$*/suites
	$(if $(filter process+%,$*),$(call process_program,$*),$(call conformance_program,$*))
	@cd $(SUITES)/$* && if { ../../NativeMain "$(abspath src/native)" Main.protos Main.ll ../library \
		../library/conformance/$(firstword $(subst +, ,$*))/modules && \
		$(call versioned,Main.ll) | opt -S -passes='default<O2>' - -o Main.opt.ll && \
		llc -O2 -relocation-model=pic -filetype=obj Main.opt.ll -o Main.o && $(call link,Main) && \
		rm Main.ll Main.opt.ll Main.o && \
		$(if $(filter process+%,$*),mv Main Process && cp $(abspath tests/conformance/Process.sh) Main,true); } > log 2>&1; then \
		file=0; while IFS= read -r suite; do \
			selected=$(if $(filter process+%,$*),,$$file); file=$$((file + 1)); \
			if ! timeout 10 ./Main $$selected > names 2> log < /dev/null; then \
				printf 'not loaded\t%s\t%s\n' "$$suite" "$$(tail -n 1 log)"; continue; fi; \
			number=0; while IFS= read -r name; do \
				printed=$$(timeout 10 ./Main $$selected $$number 2>&1 < /dev/null | tail -n 1); \
				case "$$printed" in \
					passed) result=passed ;; \
					*"not supported yet") result=unsupported ;; \
					*) result=different ;; \
				esac; \
				printf '%s\t%s\t%s\n' "$$result" "$$suite: $$name" "$$printed"; number=$$((number + 1)); \
			done < names; \
		done < suites > results; \
	else while IFS= read -r suite; do printf 'not loaded\t%s\t%s\n' "$$suite" "$$(tail -n 1 log)"; \
		done < suites > results; fi

benchmark:
	$(PROTOS) run benchmarks

# The time of PROGRAM without Protos: 20,000 times `fib(18)`, if it is not given.
benchmark-native: native
	bash -c 'time $(EXECUTABLE)'

# Parses with `std:source/parser`, directly in Protos and with this compiler, and
# compares the trees. The test does it with every source of the compiler, and the
# benchmark several times with one.
test-parser:
	$(PROTOS) run benchmarks/parser "$(LIBRARY)"

benchmark-parser:
	$(PROTOS) run benchmarks/parser "$(LIBRARY)" src/closures/Maps.protos

# Runs a program directly in Protos, with this compiler, and with this compiler
# run by itself, and compares the results.
benchmark-self:
	$(PROTOS) run benchmarks/self "$(LIBRARY)"
