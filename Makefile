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

# Without `deep-recursive-closure-call-stack-capacity`, which overflows the stack of
# the host and ends the whole run.
REGRESSIONS := $(addprefix regression/,closure- inline- nonlocal- parallel- receiver- super-)

.PHONY: native test test-native test-library test-files test-parser test-conformance benchmark benchmark-native benchmark-parser benchmark-self

# Compiles PROGRAM, a Protos file, to the executable of the same name in `target`.
PROGRAM ?= benchmarks/native/Fibonacci.protos
EXECUTABLE = target/native/$(basename $(notdir $(PROGRAM)))

native:
	mkdir -p target/native
	$(PROTOS) src/NativeMain.protos $(PROGRAM) $(EXECUTABLE).ll
	llc -O2 -relocation-model=pic -filetype=obj $(EXECUTABLE).ll -o $(EXECUTABLE).o
	cc $(EXECUTABLE).o -o $(EXECUTABLE)

test:
	$(PROTOS) test --project .

# The same program must print the same directly in Protos and compiled to an executable.
# An Integer that does not fit must end the other one with an Error.
test-native:
	$(MAKE) native PROGRAM=tests/Native.protos
	$(MAKE) native PROGRAM=tests/NativeOverflow.protos
	$(PROTOS) tests/Native.protos > target/native/direct
	target/native/Native > target/native/compiled
	cmp target/native/direct target/native/compiled
	! target/native/NativeOverflow > target/native/overflow
	echo 4611686018427387902 | cmp - target/native/overflow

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

benchmark:
	$(PROTOS) run benchmarks

# The time of 20,000 times `fib(18)`, without Protos.
benchmark-native: native
	bash -c 'time $(EXECUTABLE)'

# Parses with `std:source/parser`, directly in Protos and with this compiler, and
# compares the trees. The test does it with every source of the compiler, and the
# benchmark several times with one.
test-parser:
	$(PROTOS) run benchmarks/parser "$(LIBRARY)"

benchmark-parser:
	$(PROTOS) run benchmarks/parser "$(LIBRARY)" src/Maps.protos

# Runs a program directly in Protos, with this compiler, and with this compiler
# run by itself, and compares the results.
benchmark-self:
	$(PROTOS) run benchmarks/self "$(LIBRARY)"
