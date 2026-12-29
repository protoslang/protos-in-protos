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
	numeric-equality/ object/ object-structural/ reflection/ $(REGRESSIONS) string/ surface-sugar/ \
	library/collections/array-parallel-

# Without `deep-recursive-closure-call-stack-capacity`, which overflows the stack of
# the host and ends the whole run.
REGRESSIONS := $(addprefix regression/,closure- inline- nonlocal- parallel- receiver- super-)

.PHONY: test test-library test-parser test-conformance benchmark benchmark-parser benchmark-self

test:
	$(PROTOS) test --project .

# The same program must finish directly in Protos and with this compiler.
test-library:
	$(PROTOS) tests/Library.protos
	$(PROTOS) src/Main.protos tests/Library.protos "$(LIBRARY)"

test-conformance:
	$(PROTOS) run tests/conformance "$(LIBRARY)" "$(CONFORMANCE)" $(AREAS)

benchmark:
	$(PROTOS) run benchmarks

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
