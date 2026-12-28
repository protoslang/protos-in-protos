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

# A checkout of the examples of protoslang/protos.
EXAMPLES ?= ../protos/protos/examples
PROGRAMS = \
	hello-world \
	basics/rosetta-hello-world-text \
	basics/slots \
	closures/basic \
	closures/captured-state \
	closures/higher-order \
	closures/named-arguments \
	closures/non-local-return \
	closures/rest-arguments \
	closures/shared-captured-state \
	control-flow/conditional \
	control-flow/custom-case-selection \
	control-flow/status-dispatch \
	control-flow/structural-dispatch \
	algorithms/binary-search \
	algorithms/bubble-sort \
	algorithms/factorial-recursive \
	algorithms/fibonacci-recursive \
	algorithms/fizzbuzz \
	algorithms/stride-sampling-summary \
	collections/identity-map \
	collections/maps \
	numbers/bit-flags-and-masks \
	objects/delegation \
	objects/inherited-callability \
	objects/object-literal \
	objects/overriding \
	objects/rosetta-delegates \
	objects/this

.PHONY: test examples

test:
	$(PROTOS) test --project .

# Compares the output of each program with that of `protos`.
examples:
	@status=0; for name in $(PROGRAMS); do \
		file=$(EXAMPLES)/$$name.protos; \
		expected=$$($(PROTOS) $$file) && \
		actual=$$($(PROTOS) src/Main.protos $$file) && \
		[ "$$expected" = "$$actual" ] && echo "same $$name" || \
		{ echo "DIFFERENT $$name"; status=1; }; \
	done; exit $$status
