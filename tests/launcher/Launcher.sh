#!/bin/sh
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

# Tests a distribution of `protos-llvm`, as `make test-native-launcher` does:
#
#     sh tests/launcher/Launcher.sh distribution work protos
#
# `work` is a directory that it replaces. The launcher runs from a copy of the distribution,
# through a link, outside the sources, and finds only the tools that it needs. `protos` is only
# for the expected results.

set -eu

sources=$(pwd)
rm -rf "$2"
mkdir -p "$2/tools" "$2/temporary" "$2/some programs"
work=$(cd "$2" && pwd)
protos=$3

cp -R "$1" "$work/an installation"
ln -s "$work/an installation/bin/protos-llvm" "$work/protos-llvm"
for tool in as cc dirname grep ld llc mktemp opt readlink rm; do
	ln -s "$(command -v "$tool")" "$work/tools/$tool"
done
cp "$sources/examples/helloworld.protos" "$work/some programs"
cp "$sources/tests/launcher/Everything.protos" "$work/some programs/every thing ñ.protos"
cp -R "$sources/tests/launcher/parts" "$work/some programs"
cd "$work/some programs"

wrong() {
	echo "WRONG: $1" >&2
	exit 1
}

# Takes the place of the process that calls it.
launch() {
	exec env -i PATH="$work/tools" TMPDIR="$work/temporary" "$work/protos-llvm" "$@"
}

is_clean() {
	[ -z "$(ls -A "$work/temporary")" ] || wrong "$1 leaves temporary files"
}

# The program must do the same with both. The first argument is the name of the test.
same() {
	name=$1
	shift
	printf 'first ñ\n\nlast' > "$work/input"
	status=0
	"$protos" "$@" < "$work/input" > "$work/direct" 2> "$work/direct-error" || status=$?
	echo "status $status" >> "$work/direct"
	status=0
	(launch "$@") < "$work/input" > "$work/compiled" 2> "$work/compiled-error" || status=$?
	echo "status $status" >> "$work/compiled"
	cmp "$work/direct" "$work/compiled"
	cmp "$work/direct-error" "$work/compiled-error"
	is_clean "$name"
	echo "passed: $name"
}

# The launcher must end with this status and with a message that has this text, and print
# nothing else.
fails() {
	name=$1 expected=$2 text=$3
	shift 3
	status=0
	(launch "$@") < /dev/null > "$work/printed" 2> "$work/message" || status=$?
	[ "$status" -eq "$expected" ] || wrong "$name ends with $status"
	[ ! -s "$work/printed" ] || wrong "$name prints something"
	grep -qF -- "$text" "$work/message" || { cat "$work/message" >&2; wrong "$name has another message"; }
	is_clean "$name"
	echo "passed: $name"
}

same "Hello World" helloworld.protos
cp helloworld.protos module.protos
same "a file named module.protos" module.protos
same "a program with everything" "every thing ñ.protos" one "two  words" "" 'ñ €' '$HOME `id` "*' --help
cd "$work"
same "a program of another directory" "some programs/every thing ñ.protos"
same "an absolute path" "$work/some programs/helloworld.protos"
cd "$work/some programs"

env -i PATH="$work/tools" TMPDIR="$work/temporary" "$work/an installation/bin/protos" helloworld.protos > "$work/printed"
echo "Hello, World!" | cmp - "$work/printed"
is_clean "the command protos"
echo "passed: the command protos"

# The modules of the package in the current directory. `protos` also needs its lock.
mkdir -p "$work/a package/Args" "$work/a package/Main" "$work/a package/shapes/Square" "$work/a package/shapes/Shown" "$work/a package/Failing"
cp "$sources/tests/native/package/package.toml" "$sources/tests/native/package/protos.lock" "$work/a package"
cd "$work/a package"
# A module of a package does not receive `print`.
writer='writer: TextWriter(process.stdout(), process.stdoutEncoding())'
cat > Args/module.protos <<END
$writer
process.args().each((argument) => { writer.writeLine("[" + argument + "]").value() })
END
echo 'this.area: (side) => side * side' > shapes/Square/module.protos
# Only the entry receives `process`.
cat > shapes/Shown/module.protos <<END
$writer
writer.writeLine("shown").value()
END
cat > Main/module.protos <<END
$writer
Square: import("self:shapes/Square")
writer.writeLine(if(Square.area(3) == 9) { "nine" } else { "WRONG" }).value()
END
cat > Failing/module.protos <<END
$writer
writer.writeLine("before").value()
fail()
END

same "the arguments of a package" run Args one "two  words" "" -- 'ñ €' --help
same "a separator after the entry" run Args -- a b
same "an option after the entry" run Args --x
same "a nested module" run shapes/Shown
same "an import of self:" run Main

# The messages of an Error are not the same with both.
status=0
"$protos" run Failing < /dev/null > "$work/direct" 2> "$work/direct-error" || status=$?
echo "status $status" >> "$work/direct"
status=0
(launch run Failing) < /dev/null > "$work/compiled" 2> "$work/compiled-error" || status=$?
echo "status $status" >> "$work/compiled"
cmp "$work/direct" "$work/compiled"
grep -qF "Error: nothing handled an Error of the program" "$work/compiled-error" ||
	{ cat "$work/compiled-error" >&2; wrong "an Error of a package has another message"; }
is_clean "an Error of a package"
echo "passed: an Error of a package"

# A native library, with a space in its path, before and after `run`.
cc -shared -fPIC "$sources/tests/native/Foreign.c" -o "$work/some programs/a library.so"
library="first=$work/some programs/a library.so"
mkdir Foreign
cat > Foreign/module.protos <<END
$writer
FFI: import("std:ffi")
same: FFI.bind(import("ffi:first"), "same_i32", FFI.i32, [FFI.i32])
writer.writeLine(process.args()[0]).value()
writer.writeLine(if(same(-7) == -7) { "called" } else { "WRONG" }).value()
END
same "a library of an entry" --allow-library "$library" --allow-library other=libc.so.6 run Foreign one
same "a library after run" --allow-library other=libc.so.6 run --allow-library "$library" Foreign --allow-library
fails "a repeated library" 2 "alias may be given only once: first" --allow-library "$library" run --allow-library first=x Foreign

fails "run without an entry" 2 "usage: protos-llvm" run
fails "an option of run" 2 "unknown option: --help" run --help
fails "an empty name" 1 "invalid name: " run ""
fails "a name outside the package" 1 "invalid name: ../Args" run ../Args
fails "a name that ends with a slash" 1 "invalid name: Args/" run Args/
fails "a missing module" 1 "cannot read None/module.protos" run None
cd "$work/some programs"
fails "a directory without package.toml" 1 "there is no package.toml" run Args

cat > foreign.protos <<'END'
FFI: import("std:ffi")
same: FFI.bind(import("ffi:first"), "same_i32", FFI.i32, [FFI.i32])
print(same(-7))
process.args().each((argument) => print(argument))
END
same "a program with a library" --allow-library "$library" foreign.protos --allow-library x
same "a library that is not used" --allow-library '_a1=$HOME "`x' helloworld.protos
for text in "" value; do fails "no assignment" 2 "--allow-library requires alias=target" --allow-library $text; done
for text in =x 1a=x a-b=x "a b=x" ñ=x; do
	fails "the alias of $text" 2 "requires an alias matching [A-Za-z_][A-Za-z0-9_]{0,127}" --allow-library "$text" foreign.protos
done
fails "an empty target" 2 "requires a non-empty target" --allow-library a= foreign.protos
fails "a relative target" 2 "must be an exact load name or an absolute path" --allow-library a=./b.so foreign.protos
fails "libraries without a file" 2 "usage: protos-llvm" --allow-library a=b
fails "an option with its value" 2 "unknown option: --allow-library=a=b" --allow-library=a=b foreign.protos

fails "no arguments" 2 "usage: protos-llvm"
fails "an unknown option" 2 "unknown option: --restricted" --restricted helloworld.protos
fails "a missing source" 1 "cannot read none.protos" none.protos
fails "a directory" 1 "cannot read parts" parts
printf 'print("before")\nb: )\n' > syntax.protos
fails "a syntax error" 1 "Syntax error: syntax.protos:2:4: " syntax.protos
printf 'print("before")\nb: "a\n' > lexical.protos
fails "a lexical error" 1 "Syntax error: lexical.protos:2:" lexical.protos
printf 'print("before")\nimport("./syntax.protos")\n' > imports.protos
fails "a syntax error of an import" 1 "Syntax error: syntax.protos:2:4: " imports.protos
printf 'import("./none.protos")\n' > missing.protos
fails "a missing import" 1 "Error: there is no module ./none.protos" missing.protos
printf 'print("before")\n^ 1\n' > unsupported.protos
fails "something without support" 1 "is not supported yet" unsupported.protos
printf 'fail()\n' > error.protos
fails "an Error of the program" 1 "Error: nothing handled an Error of the program" error.protos

mv "$work/tools/llc" "$work/llc"
fails "a missing tool" 1 "cannot find llc" helloworld.protos
mv "$work/llc" "$work/tools/llc"
mv "$work/tools/cc" "$work/cc"
printf '#!/bin/sh\nexit 1\n' > "$work/tools/cc"
chmod +x "$work/tools/cc"
fails "a tool that fails" 1 "cannot build the executable of helloworld.protos" helloworld.protos
mv "$work/cc" "$work/tools/cc"
mv "$work/an installation/protos/lib" "$work/lib"
fails "an incomplete installation" 1 "protos/lib is missing" helloworld.protos
mv "$work/lib" "$work/an installation/protos/lib"

# Different programs with the same name, at once.
processes=
for number in 1 2 3 4; do
	mkdir "$number"
	echo "print($number)" > "$number/Program.protos"
	(launch "$number/Program.protos") > "$number/printed" &
	processes="$processes $!"
done
for process in $processes; do wait "$process" || wrong "one of several at once fails"; done
for number in 1 2 3 4; do echo "$number" | cmp - "$number/printed"; done
is_clean "several at once"
echo "passed: several at once"

# SIGTERM while it compiles, and while the program waits for its input.
mkfifo "$work/pipe"
printf 'process.stdout().write(Encoding.UTF8.encode("ready\\n")).value()\nprocess.stdin().read(1).value()\n' > waits.protos
for moment in compiling running; do
	: > "$work/printed"
	(launch waits.protos) < "$work/pipe" > "$work/printed" &
	process=$!
	exec 4> "$work/pipe"
	tries=0
	while [ "$tries" -lt 600 ]; do
		tries=$((tries + 1))
		if [ "$moment" = compiling ]; then
			[ -z "$(ls -A "$work/temporary")" ] || break
		else
			! grep -q ready "$work/printed" || break
		fi
		sleep 0.1
	done
	kill -TERM "$process"
	status=0
	wait "$process" || status=$?
	exec 4>&-
	[ "$status" -eq 143 ] || wrong "SIGTERM while $moment ends with $status"
	is_clean "SIGTERM while $moment"
	echo "passed: SIGTERM while $moment"
done
