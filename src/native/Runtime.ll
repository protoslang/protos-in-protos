; THE LICENSED WORK IS PROVIDED UNDER THE TERMS OF THE ADAPTIVE PUBLIC LICENSE
; ("LICENSE") AS FIRST COMPLETED BY: Guillermo Adrián Molina. ANY USE, PUBLIC
; DISPLAY, PUBLIC PERFORMANCE, REPRODUCTION OR DISTRIBUTION OF, OR PREPARATION
; OF DERIVATIVE WORKS BASED ON, THE LICENSED WORK CONSTITUTES RECIPIENT'S
; ACCEPTANCE OF THIS LICENSE AND ITS TERMS, WHETHER OR NOT SUCH RECIPIENT
; READS THE TERMS OF THE LICENSE. "LICENSED WORK" AND "RECIPIENT" ARE DEFINED
; IN THE LICENSE. A COPY OF THE LICENSE IS LOCATED IN THE TEXT FILE ENTITLED
; "LICENSE.TXT" ACCOMPANYING THE CONTENTS OF THIS FILE. IF A COPY OF THE
; LICENSE DOES NOT ACCOMPANY THIS FILE, A COPY OF THE LICENSE MAY ALSO BE
; OBTAINED AT THE FOLLOWING WEB SITE:
; https://github.com/protoslang/protos-in-protos
;
; Software distributed under the License is distributed on an "AS IS" basis,
; WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
; the specific language governing rights and limitations under the License.
; The LLVM IR that every native program has: its standard objects, the functions
; that work with the memory of objects, and its start. `Compiler.protos` generates the
; rest, and `Prelude.protos` has the methods of the standard objects.
;
; The first word of an object is its map, which objects with the same parent and
; slots share. A map has its last slot, and the map without it is `previous`. The maps
; with one more slot are a list: `extended` is the first one, and `sibling` the next.
; In the map of the children of an object, `sibling` is that of the Maps it constructs.
; The `kind` of a map is 1 in Closures, 2 in IdentityMaps, 4 in Maps of the program, 6 in
; Arrays, 8 in Bytes, 10 in modules, 14 in numbers, and 0 in the others, plus 16 when the
; object is frozen, so only that of Closures is odd. Freezing an object adds to its map a slot that has no place, so objects with
; the same slots still share the map.
;
; The octets of a String, in UTF-8, come after it. When it has as many octets as
; scalars, all are ASCII, and the position of a scalar is that of its octet. Every
; String has the map `@string_map`. The elements of an Array are in a block of memory. The
; octets of a Bytes are the first ones of a String that no program can reach, whose size is
; how many fit.
;
; An Integer that does not fit in a word is an `%Integer`, with a number of GMP inside. The
; two kinds of Integer never have the same number: `@integer_word` answers the word of each
; result. An Integer in a word has the map `@small_integer_map`, which is also that of the
; objects up to 64 bits. A function that needs a number from a word uses `@number_of`, which
; rejects the objects. A Float has its 64 bits, in a `%Float`. A Fraction and a Complex are a `%Pair`:
; the numerator and the denominator, two Integers without a common divisor, or the real and
; the imaginary part. The map of a number says its family. The numbers that the program writes
; and are objects are created at the start.
;
; `children` is the map of the objects without slots whose parent is the object, or
; null. When an object that has it gains a slot, `@epoch` changes, and the sites that
; remember where a slot is look for it again. The address of the message for a missing
; slot is also the name of the slot.
;
; A Map of the program is a `%Table`. Its entries are in the order in which they were
; added. The number of each one, from 1, is in `positions`, which has twice as many places
; as there are for entries, a power of two: in the place that its hash says, or in the next
; free one. A removed entry keeps its place, with the key 0, until there is no place left.
;
; A function receives `@width` arguments in registers. When a spread gives more, all of them
; are in `@given`, until another function is called.
;
; In a program with named arguments, the word before the code of each function is the distance
; from the code to its parameters, or 0 when it accepts no names. Each parameter has its name
; and what it receives when it is absent, which is 0 when its default has to run.
;
; The variables of a module are in the context of its Closures, and the slots of its object
; are the same memory. The code that uses `context` has its variables in an ordinary object
; instead, whose parent is `@execution_context`, and the context of its Closures has the word
; of that object in the cell `context`. `@module0` is the prelude, and `@module1` the program.
;
; Every object comes from `@allocate`, except Strings and `positions`. The memory of GMP comes
; from it too.
;
; What a Future, a Path, a File and the other objects of the system have inside is in a slot
; that no program can name, `@record_name`. Two Paths are equal when the Strings in their slot
; `@key_name` are. That of the prototype has `null`, so what delegates to it finds the slot,
; and only a Path has a String in its own one.
;
; Each Task runs in a `%Fiber`, which has its own stack. `@fibers` has all of them, so the
; collector reads the stacks of those that do not run now. The prelude chooses which one
; runs. The context of a function with a `^` in its Closures has, after the word of `^`,
; the Task that runs the function, because `^` cannot return to another one.
;
; A function that is left answers 0 or false, after storing in `@destination` who stops
; that, and in `@carried` what it receives: for `^`, the context of the function that
; returns and its value, and for an Error, its handler in `Prelude.protos`, or null, and
; the Error. The second word of that context is 0 when the function has ended.
;
; A `%Failure` has the prototype of the Error of a failure, and then its message. The
; prototype is 0 for what is missing in this compiler, which ends the program. The Error
; keeps the address of its failure in a slot that no program can name.

%Object = type { ptr, ptr, i64, ptr }
; map, slots, capacity, children
%Closure = type { %Object, ptr, ptr, i64, i64 }
; object, code, context, this, home
%Array = type { %Object, ptr, i64 }
; object, elements, size
%Table = type { %Object, ptr, i64, i64, i64, ptr }
; object, entries, how many are used, how many are not removed, capacity, positions
%Bytes = type { %Object, i64, i64 }
; object, String with place for the octets, size
%Entry = type { i64, i64, i64 }
; key, hash, value
%String = type { ptr, i64, i64 }
; map, octets, scalars
%Integer = type { ptr, i32, i32, ptr }
; map, and the number of GMP: how many digits fit, how many it has with its sign, digits
%Float = type { ptr, double }
; map, number
%Pair = type { ptr, i64, i64 }
; map, and the two parts of a Fraction or a Complex
%Literal = type { ptr, i32 }
; digits, radix (0 for a Float)
%Map = type { i64, i64, ptr, ptr, i64, ptr, ptr }
; parent, kind, previous, name, count, sibling, extended
%Site = type { ptr, i64, i64, i64 }
; map, epoch, owner (0 for the receiver), index
%Step = type { ptr, ptr }
; map, map with the new slot
%Failure = type { i64 }
; prototype
%Name = type { i64, ptr }
; String, address that is the name of the slot
%Module = type { ptr, i64, %Map }
; code, the object of the module or 0, map of the module without variables
%Parameter = type { i64, i64 }
; String with its name, what it receives when it is absent
%Fiber = type { ptr, ptr, ptr, ptr, ptr }
; map, the first word in use of its stack, the end of its stack, its registers, next fiber
%Registers = type { i64, ptr, ptr, i64, i64, [928 x i8] }
; flags, what runs after it, stack, flags of the stack, size of the stack, the others

@object_map = internal global %Map { i64 0, i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@value_map = internal constant %Map { i64 ptrtoint (ptr @object to i64), i64 16, ptr null, ptr null, i64 0, ptr null, ptr null }
@empty_map = internal global %Map { i64 ptrtoint (ptr @object to i64), i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@closure_map = internal global %Map { i64 ptrtoint (ptr @object to i64), i64 1, ptr null, ptr null, i64 0, ptr null, ptr null }
@array_map = internal global %Map { i64 ptrtoint (ptr @array to i64), i64 6, ptr null, ptr null, i64 0, ptr null, ptr null }
@frozen_array_map = internal constant %Map { i64 ptrtoint (ptr @array to i64), i64 22, ptr null, ptr null, i64 0, ptr null, ptr null }
@table_map = internal global %Map { i64 ptrtoint (ptr @table to i64), i64 4, ptr null, ptr null, i64 0, ptr null, ptr null }
@identity_table_map = internal global %Map { i64 ptrtoint (ptr @identity_table to i64), i64 2, ptr null, ptr null, i64 0, ptr null, ptr null }
@bytes_map = internal global %Map { i64 ptrtoint (ptr @bytes to i64), i64 8, ptr null, ptr null, i64 0, ptr null, ptr null }
@io_error_map = internal global %Map { i64 ptrtoint (ptr @io_error to i64), i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@error_map = internal global %Map { i64 ptrtoint (ptr @error to i64), i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@string_map = internal constant %Map { i64 ptrtoint (ptr @string to i64), i64 16, ptr null, ptr null, i64 0, ptr null, ptr null }
@number_map = internal global %Map { i64 ptrtoint (ptr @number to i64), i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@integer_map = internal global %Map { i64 ptrtoint (ptr @integer to i64), i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@small_integer_map = internal constant %Map { i64 ptrtoint (ptr @small_integer to i64), i64 30, ptr null, ptr null, i64 0, ptr null, ptr null }
@big_integer_map = internal constant %Map { i64 ptrtoint (ptr @big_integer to i64), i64 30, ptr null, ptr null, i64 0, ptr null, ptr null }
@float_map = internal constant %Map { i64 ptrtoint (ptr @float to i64), i64 30, ptr null, ptr null, i64 0, ptr null, ptr null }
@fraction_map = internal constant %Map { i64 ptrtoint (ptr @fraction to i64), i64 30, ptr null, ptr null, i64 0, ptr null, ptr null }
@complex_map = internal constant %Map { i64 ptrtoint (ptr @complex to i64), i64 30, ptr null, ptr null, i64 0, ptr null, ptr null }
@object = internal global %Object { ptr @object_map, ptr null, i64 0, ptr @empty_map }
@null = internal global %Object { ptr @value_map, ptr null, i64 0, ptr null }
@true = internal global %Object { ptr @value_map, ptr null, i64 0, ptr null }
@false = internal global %Object { ptr @value_map, ptr null, i64 0, ptr null }
@execution_context = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@array = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@table = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@identity_table = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@bytes = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@encoding = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@string = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@number = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr @number_map }
@integer = internal global %Object { ptr @number_map, ptr null, i64 0, ptr @integer_map }
@small_integer = internal global %Object { ptr @integer_map, ptr null, i64 0, ptr null }
@big_integer = internal global %Object { ptr @integer_map, ptr null, i64 0, ptr null }
@float = internal global %Object { ptr @number_map, ptr null, i64 0, ptr null }
@fraction = internal global %Object { ptr @number_map, ptr null, i64 0, ptr null }
@complex = internal global %Object { ptr @number_map, ptr null, i64 0, ptr null }
@range = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@inverted_range = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@error = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr @error_map }
@slot_not_found = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@invalid_return = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@invalid_super = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@invalid_predicate_result = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@invalid_comparator_result = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@invalid_comparator_order = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@io_error = internal global %Object { ptr @error_map, ptr null, i64 0, ptr @io_error_map }
@encoding_error = internal global %Object { ptr @io_error_map, ptr null, i64 0, ptr null }
@invalid_io_argument = internal global %Object { ptr @io_error_map, ptr null, i64 0, ptr null }
@io_lifecycle_error = internal global %Object { ptr @io_error_map, ptr null, i64 0, ptr null }
@cancelled = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@future_resolution_cycle = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@future = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@path = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@process = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@epoch = internal global i64 1
@destination = internal global i64 0
@carried = internal global i64 0
@given = internal global ptr null
@signaler = internal global i64 0
@failer = internal global i64 0
@worker = internal global i64 0
@finisher = internal global i64 0
@speller = internal global i64 0
@fibers = internal global ptr null
@active = internal global ptr null
@other_roots = internal global ptr null
@all_arguments = internal global i64 0
@argument_values = internal global ptr null
@exit_status = internal global i32 0
@record_name = internal constant i64 0
@key_name = internal constant i64 1
@closed_name = internal constant i64 2
@failure_step = internal global %Step zeroinitializer
@integer_format = private constant [5 x i8] c"%ld\0A\00"
@null_text = private constant [5 x i8] c"null\00"
@true_text = private constant [5 x i8] c"true\00"
@false_text = private constant [6 x i8] c"false\00"
@print_message = private constant { %Failure, [40 x i8] } { %Failure { i64 0 }, [40 x i8] c"print of an object is not supported yet\00" }
@fixed_message = private constant { %Failure, [33 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [33 x i8] c"this value cannot have new slots\00" }
@frozen_message = private constant { %Failure, [30 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [30 x i8] c"a frozen object cannot change\00" }
@array_message = private constant { %Failure, [22 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [22 x i8] c"an Array was expected\00" }
@table_message = private constant { %Failure, [19 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [19 x i8] c"a Map was expected\00" }
@key_message = private constant { %Failure, [29 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [29 x i8] c"the Map already has this key\00" }
@hash_message = private constant { %Failure, [45 x i8] } { %Failure { i64 0 }, [45 x i8] c"a key with its own hash is not supported yet\00" }
@number_message = private constant { %Failure, [22 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [22 x i8] c"a Number was expected\00" }
@string_message = private constant { %Failure, [22 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [22 x i8] c"a String was expected\00" }
@join_message = private constant { %Failure, [41 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [41 x i8] c"two Numbers or two Strings were expected\00" }
@exists_message = private constant { %Failure, [24 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [24 x i8] c"the slot already exists\00" }
@module_message = private constant { %Failure, [57 x i8] } { %Failure { i64 0 }, [57 x i8] c"new slots of a module from outside are not supported yet\00" }
@compose_message = private constant { %Failure, [42 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [42 x i8] c"only an object with slots can be composed\00" }
@memory_message = private constant { %Failure, [18 x i8] } { %Failure { i64 0 }, [18 x i8] c"no memory is left\00" }
@value_message = private constant { %Failure, [28 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [28 x i8] c"this value cannot be called\00" }
@method_message = private constant { %Failure, [48 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [48 x i8] c"only a slot with a Closure can answer a message\00" }
@large_message = private constant { %Failure, [41 x i8] } { %Failure { i64 0 }, [41 x i8] c"an Integer of up to 63 bits was expected\00" }
@return_message = private constant { %Failure, [46 x i8] } { %Failure { i64 ptrtoint (ptr @invalid_return to i64) }, [46 x i8] c"the function that this returns from has ended\00" }
@signal_message = private constant { %Failure, [40 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [40 x i8] c"nothing handled an Error of the program\00" }
@bytes_message = private constant { %Failure, [21 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [21 x i8] c"a Bytes was expected\00" }
@path_message = private constant { %Failure, [20 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [20 x i8] c"a Path was expected\00" }
@names_message = private constant { %Failure, [46 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [46 x i8] c"this function does not accept named arguments\00" }
@label_message = private constant { %Failure, [41 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [41 x i8] c"a named argument has no parameter for it\00" }
@forward_message = private constant { %Failure, [55 x i8] } { %Failure { i64 0 }, [55 x i8] c"constructing with named arguments is not supported yet\00" }
@forwarding = private constant i64 0
@failure_format = private constant [11 x i8] c"Error: %s\0A\00"
!0 = !{!"branch_weights", i32 100000, i32 1}

declare {i64, i1} @llvm.sadd.with.overflow.i64(i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64(i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64(i64, i64)
declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64(ptr, i8, i64, i1)
declare i32 @printf(ptr, ...)
declare i32 @puts(ptr)
declare i32 @putchar(i32)
declare i32 @memcmp(ptr, ptr, i64)
declare i32 @dprintf(i32, ptr, ...)
declare void @exit(i32)
declare void @GC_init()
declare void @GC_set_min_bytes_allocd(i64)
declare ptr @GC_malloc(i64)
declare ptr @GC_malloc_atomic(i64)
declare ptr @GC_realloc(ptr, i64)
declare void @GC_free(ptr)
declare i32 @GC_get_stack_base(ptr)
declare void @GC_set_stackbottom(ptr, ptr)
declare ptr @GC_get_push_other_roots()
declare void @GC_set_push_other_roots(ptr)
declare void @GC_push_all_eager(ptr, ptr)
declare ptr @llvm.stacksave.p0()
declare i32 @getcontext(ptr) returns_twice
declare void @makecontext(ptr, ptr, i32, ...)
declare i32 @swapcontext(ptr, ptr)
declare ptr @mmap(ptr, i64, i32, i32, i32, i64)
declare i32 @mprotect(ptr, i64, i32)
declare i64 @strlen(ptr)
declare void @free(ptr)
declare ptr @realpath(ptr, ptr)
declare i64 @readlink(ptr, ptr, i64)
declare i32 @open(ptr, i32, ...)
declare i32 @fstat(i32, ptr)
declare i64 @read(i32, ptr, i64)
declare i64 @write(i32, ptr, i64)
declare i32 @close(i32)
declare void @__gmp_set_memory_functions(ptr, ptr, ptr)
declare void @__gmpz_init(ptr)
declare void @__gmpz_init_set_si(ptr, i64)
declare i32 @__gmpz_set_str(ptr, ptr, i32)
declare ptr @__gmpz_get_str(ptr, i32, ptr)
declare i32 @__gmpz_fits_slong_p(ptr)
declare i64 @__gmpz_get_si(ptr)
declare i32 @__gmpz_cmp(ptr, ptr)
declare void @__gmpz_add(ptr, ptr, ptr)
declare void @__gmpz_sub(ptr, ptr, ptr)
declare void @__gmpz_mul(ptr, ptr, ptr)
declare void @__gmpz_tdiv_q(ptr, ptr, ptr)
declare void @__gmpz_tdiv_r(ptr, ptr, ptr)
declare void @__gmpz_and(ptr, ptr, ptr)
declare void @__gmpz_ior(ptr, ptr, ptr)
declare void @__gmpz_xor(ptr, ptr, ptr)
declare void @__gmpz_gcd(ptr, ptr, ptr)
declare void @__gmpz_set(ptr, ptr)
declare i64 @__gmpz_sizeinbase(ptr, i32)
declare void @__gmpq_init(ptr)
declare void @__gmpq_set_d(ptr, double)
declare double @strtod(ptr, ptr)
declare double @ldexp(double, i32)
declare double @llvm.fabs.f64(double)
declare void @__gmpz_mul_2exp(ptr, ptr, i64)
declare void @__gmpz_fdiv_q_2exp(ptr, ptr, i64)

; New memory, full of zeros.
define internal ptr @allocate(i64 %size) {
  %memory = call ptr @GC_malloc(i64 %size)
  %checked = call ptr @require_memory(ptr %memory)
  ret ptr %checked
}

define internal ptr @require_memory(ptr %memory) {
  %failed = icmp eq ptr %memory, null
  br i1 %failed, label %full, label %done
done:
  ret ptr %memory
full:
  call void @stop(ptr @memory_message)
  unreachable
}

; What GMP uses, besides `@allocate`, for the memory of its numbers.
define internal ptr @reallocate(ptr %memory, i64 %old, i64 %size) {
  %new = call ptr @GC_realloc(ptr %memory, i64 %size)
  %checked = call ptr @require_memory(ptr %new)
  ret ptr %checked
}

define internal void @release(ptr %memory, i64 %size) {
  call void @GC_free(ptr %memory)
  ret void
}

define internal void @show(ptr %failure) {
  %message = getelementptr %Failure, ptr %failure, i32 1
  call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @failure_format, ptr %message)
  ret void
}

; Ends the program, whatever handlers it has.
define internal void @stop(ptr %failure) cold noreturn {
  call void @show(ptr %failure)
  call void @exit(i32 1)
  unreachable
}

define internal void @fail(ptr %failure) cold {
  %prototype = load i64, ptr %failure
  call void @fail_as(ptr %failure, i64 %prototype)
  ret void
}

; Signals a new Error with this prototype. `@signal` is that of the prelude.
define internal void @fail_as(ptr %failure, i64 %prototype) cold {
  %category = load i64, ptr %failure
  %missing = icmp eq i64 %category, 0
  br i1 %missing, label %limit, label %error
limit:
  call void @stop(ptr %failure)
  unreachable
error:
  %new = call i64 @new_object(i64 %prototype, i64 1)
  %word = ptrtoint ptr %failure to i64
  call i1 @create(ptr @failure_step, i64 %new, ptr @failure_step, i64 %word)
  call i64 @signal(i64 %new)
  ret void
}

; Leaves the functions that are running, up to `destination`.
define internal i64 @leave(i64 %destination, i64 %value) {
  store i64 %destination, ptr @destination
  store i64 %value, ptr @carried
  ret i64 0
}

; Leaves them up to the one whose context is `home`, if it has not ended and `task` runs it.
define internal void @return_to(i64 %home, i64 %value, i64 %task) {
  %none = icmp eq i64 %home, 0
  br i1 %none, label %ended, label %context
context:
  %address = inttoptr i64 %home to ptr
  %place = getelementptr i64, ptr %address, i64 1
  %state = load i64, ptr %place
  %over = icmp eq i64 %state, 0
  %task_place = getelementptr i64, ptr %address, i64 2
  %owner = load i64, ptr %task_place
  %other = icmp ne i64 %owner, %task
  %unreachable = or i1 %over, %other
  br i1 %unreachable, label %ended, label %active
active:
  call i64 @leave(i64 %home, i64 %value)
  ret void
ended:
  call void @fail(ptr @return_message)
  ret void
}

; The map of any value.
define internal ptr @map_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %number, label %object
number:
  ret ptr @small_integer_map
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  ret ptr %map
}

; The number in the word of an Integer. The prelude checks what the functions receive, so
; another value is a defect here, and ends the program.
define internal i64 @number_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %answer, label %reject, !prof !0
answer:
  %number = ashr i64 %word, 1
  ret i64 %number
reject:
  call void @stop(ptr @large_message)
  unreachable
}

; The kind of a value, frozen or not.
define internal i64 @kind_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %integer, label %object
integer:
  ret i64 14
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  %place = getelementptr %Map, ptr %map, i32 0, i32 1
  %all = load i64, ptr %place
  %kind = and i64 %all, 15
  ret i64 %kind
}

define internal i1 @is_integer(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %integer, label %object
integer:
  ret i1 true
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  %small_map = icmp eq ptr %map, @small_integer_map
  %big_map = icmp eq ptr %map, @big_integer_map
  %answer = or i1 %small_map, %big_map
  ret i1 %answer
}

define internal i1 @is_number(i64 %word) {
  %kind = call i64 @kind_of(i64 %word)
  %answer = icmp eq i64 %kind, 14
  ret i1 %answer
}

; Whether a value has this map, which says the family of a number.
define internal i1 @has_map(i64 %word, ptr %wanted) {
  %map = call ptr @map_of(i64 %word)
  %answer = icmp eq ptr %map, %wanted
  ret i1 %answer
}

; Whether the slots, and the elements of an Array, cannot change.
define internal i1 @is_frozen(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %place
  %mark = and i64 %kind, 16
  %frozen = icmp ne i64 %mark, 0
  ret i1 %frozen
}

; Whether the object can gain and lose slots.
define internal i1 @is_open(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %place
  %marks = and i64 %kind, 48
  %open = icmp eq i64 %marks, 0
  ret i1 %open
}

; Whether a name in a map is not that of a slot of the program.
define internal i1 @is_hidden(ptr %name) {
  %frozen = icmp eq ptr %name, @frozen_message
  %closed = icmp eq ptr %name, @closed_name
  %record = icmp eq ptr %name, @record_name
  %key = icmp eq ptr %name, @key_name
  %state = or i1 %frozen, %closed
  %inside = or i1 %record, %key
  %hidden = or i1 %state, %inside
  ret i1 %hidden
}

; The position of a slot in the objects with this map, or -1.
define internal i64 @index_of(ptr %first, ptr %name) {
start:
  br label %loop
loop:
  %map = phi ptr [ %first, %start ], [ %previous, %compare ]
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %empty = icmp eq ptr %previous, null
  br i1 %empty, label %absent, label %compare
compare:
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %last = load ptr, ptr %name_place
  %same = icmp eq ptr %last, %name
  br i1 %same, label %found, label %loop
found:
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %index = sub i64 %count, 1
  ret i64 %index
absent:
  ret i64 -1
}

; The first object with the slot, from `start` through its parents, or 0, and the
; position of the slot.
define internal {i64, i64} @lookup(i64 %start, ptr %name) {
begin:
  br label %loop
loop:
  %word = phi i64 [ %start, %begin ], [ %parent, %next ]
  %none = icmp eq i64 %word, 0
  br i1 %none, label %absent, label %object
object:
  %map = call ptr @map_of(i64 %word)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %found = icmp sge i64 %index, 0
  br i1 %found, label %present, label %next
next:
  %parent = load i64, ptr %map
  br label %loop
present:
  %owner = insertvalue {i64, i64} zeroinitializer, i64 %word, 0
  %answer = insertvalue {i64, i64} %owner, i64 %index, 1
  ret {i64, i64} %answer
absent:
  ret {i64, i64} zeroinitializer
}

; Remembers in the site that objects with the map of `receiver` find the slot there.
define internal i1 @remember(ptr %site, i64 %receiver, i64 %owner, i64 %index) {
  %map = call ptr @map_of(i64 %receiver)
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %owner_place = getelementptr %Site, ptr %site, i32 0, i32 2
  %index_place = getelementptr %Site, ptr %site, i32 0, i32 3
  store ptr %map, ptr %site
  store i64 %epoch, ptr %epoch_place
  store i64 %owner, ptr %owner_place
  store i64 %index, ptr %index_place
  ret i1 true
}

; Finds the slot of `receiver`, or of its parents.
define internal i1 @find(ptr %site, i64 %receiver, ptr %name) {
  %place = call {i64, i64} @lookup(i64 %receiver, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %index = extractvalue {i64, i64} %place, 1
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail(ptr %name)
  ret i1 false
found:
  %own = icmp eq i64 %owner, %receiver
  %remembered = select i1 %own, i64 0, i64 %owner
  %done = call i1 @remember(ptr %site, i64 %receiver, i64 %remembered, i64 %index)
  ret i1 %done
}

; Finds the slot only in `receiver`, to change it.
define internal i1 @find_own(ptr %site, i64 %receiver, ptr %name) {
  %map = call ptr @map_of(i64 %receiver)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail_as(ptr %name, i64 ptrtoint (ptr @error to i64))
  ret i1 false
found:
  %frozen = call i1 @is_frozen(i64 %receiver)
  br i1 %frozen, label %reject, label %open
reject:
  call void @fail(ptr @frozen_message)
  ret i1 false
open:
  %done = call i1 @remember(ptr %site, i64 %receiver, i64 0, i64 %index)
  ret i1 %done
}

; Finds the slot only in the parents of `home`.
define internal i1 @find_super(ptr %site, i64 %home, ptr %name) {
  %map = call ptr @map_of(i64 %home)
  %parent = load i64, ptr %map
  %place = call {i64, i64} @lookup(i64 %parent, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %index = extractvalue {i64, i64} %place, 1
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail(ptr %name)
  ret i1 false
found:
  %done = call i1 @remember(ptr %site, i64 %home, i64 %owner, i64 %index)
  ret i1 %done
}

; The value of a slot of the object itself, or 0.
define internal i64 @own(i64 %word, ptr %name) {
  %map = call ptr @map_of(i64 %word)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %missing, label %found
missing:
  ret i64 0
found:
  %object = inttoptr i64 %word to ptr
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %index
  %value = load i64, ptr %place
  ret i64 %value
}

define internal ptr @new_map(i64 %parent, i64 %kind, ptr %previous, ptr %name, i64 %count, ptr %sibling) {
  %map = call ptr @allocate(i64 56)
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %sibling_place = getelementptr %Map, ptr %map, i32 0, i32 5
  store i64 %parent, ptr %map
  store i64 %kind, ptr %kind_place
  store ptr %previous, ptr %previous_place
  store ptr %name, ptr %name_place
  store i64 %count, ptr %count_place
  store ptr %sibling, ptr %sibling_place
  ret ptr %map
}

; The map with one more slot, and this kind and count.
define internal ptr @extended(ptr %map, ptr %name, i64 %kind, i64 %count) {
start:
  %extended_place = getelementptr %Map, ptr %map, i32 0, i32 6
  %first = load ptr, ptr %extended_place
  br label %loop
loop:
  %next = phi ptr [ %first, %start ], [ %sibling, %other ]
  %ended = icmp eq ptr %next, null
  br i1 %ended, label %create, label %compare
compare:
  %name_place = getelementptr %Map, ptr %next, i32 0, i32 3
  %last = load ptr, ptr %name_place
  %same = icmp eq ptr %last, %name
  br i1 %same, label %found, label %other
other:
  %sibling_place = getelementptr %Map, ptr %next, i32 0, i32 5
  %sibling = load ptr, ptr %sibling_place
  br label %loop
found:
  ret ptr %next
create:
  %parent = load i64, ptr %map
  %new = call ptr @new_map(i64 %parent, i64 %kind, ptr %map, ptr %name, i64 %count, ptr %first)
  store ptr %new, ptr %extended_place
  ret ptr %new
}

; The map of the objects without slots and with this parent. A number or a String
; does not remember it.
define internal ptr @child_map(i64 %parent) {
  %bit = and i64 %parent, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %value, label %classify
classify:
  %address = inttoptr i64 %parent to ptr
  %map = load ptr, ptr %address
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %marks = load i64, ptr %kind_place
  %kind = and i64 %marks, 15
  %number = icmp eq i64 %kind, 14
  %text = icmp eq ptr %map, @string_map
  %forgets = or i1 %number, %text
  br i1 %forgets, label %value, label %object
value:
  %other = call ptr @new_map(i64 %parent, i64 0, ptr null, ptr null, i64 0, ptr null)
  ret ptr %other
object:
  %pointer = inttoptr i64 %parent to ptr
  %place = getelementptr %Object, ptr %pointer, i32 0, i32 3
  %known = load ptr, ptr %place
  %unknown = icmp eq ptr %known, null
  br i1 %unknown, label %create, label %found
found:
  ret ptr %known
create:
  %new = call ptr @new_map(i64 %parent, i64 0, ptr null, ptr null, i64 0, ptr null)
  store ptr %new, ptr %place
  ret ptr %new
}

; An object with place for `capacity` slots after it.
define internal i64 @new_object(i64 %parent, i64 %capacity) {
  %map = call ptr @child_map(i64 %parent)
  %bytes = mul i64 %capacity, 8
  %size = add i64 %bytes, 32
  %object = call ptr @allocate(i64 %size)
  %slots = getelementptr %Object, ptr %object, i32 1
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %capacity_place = getelementptr %Object, ptr %object, i32 0, i32 2
  store ptr %map, ptr %object
  store ptr %slots, ptr %slots_place
  store i64 %capacity, ptr %capacity_place
  %word = ptrtoint ptr %object to i64
  ret i64 %word
}

define internal i64 @new_closure(ptr %code, ptr %context, i64 %this, i64 %home) {
  %closure = call ptr @allocate(i64 64)
  %code_place = getelementptr %Closure, ptr %closure, i32 0, i32 1
  %context_place = getelementptr %Closure, ptr %closure, i32 0, i32 2
  %this_place = getelementptr %Closure, ptr %closure, i32 0, i32 3
  %home_place = getelementptr %Closure, ptr %closure, i32 0, i32 4
  store ptr @closure_map, ptr %closure
  store ptr %code, ptr %code_place
  store ptr %context, ptr %context_place
  store i64 %this, ptr %this_place
  store i64 %home, ptr %home_place
  %word = ptrtoint ptr %closure to i64
  ret i64 %word
}

; Gives the object place for `capacity` slots.
define internal void @reserve(ptr %object, i64 %count, i64 %capacity) {
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %capacity_place = getelementptr %Object, ptr %object, i32 0, i32 2
  %old = load ptr, ptr %slots_place
  %size = mul i64 %capacity, 8
  %used = mul i64 %count, 8
  %new = call ptr @allocate(i64 %size)
  call void @llvm.memcpy.p0.p0.i64(ptr %new, ptr %old, i64 %used, i1 false)
  store ptr %new, ptr %slots_place
  store i64 %capacity, ptr %capacity_place
  ret void
}

; Adds a slot to an object. The step remembers the map of an object that could have it.
define internal i1 @create(ptr %step, i64 %word, ptr %name, i64 %value) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %reject, label %open
open:
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %known = load ptr, ptr %step
  %new_place = getelementptr %Step, ptr %step, i32 0, i32 1
  %same = icmp eq ptr %map, %known
  br i1 %same, label %add, label %search, !prof !0
search:
  %kind = call i64 @kind_of(i64 %word)
  %changes = call i1 @is_open(i64 %word)
  br i1 %changes, label %look, label %reject
reject:
  call void @fail(ptr @fixed_message)
  ret i1 false
look:
  %index = call i64 @index_of(ptr %map, ptr %name)
  %present = icmp sge i64 %index, 0
  br i1 %present, label %exists, label %absent
exists:
  call void @fail(ptr @exists_message)
  ret i1 false
absent:
  %is_module = icmp eq i64 %kind, 10
  br i1 %is_module, label %module, label %extend
module:
  call void @fail(ptr @module_message)
  ret i1 false
extend:
  %position = add i64 %count, 1
  %extended = call ptr @extended(ptr %map, ptr %name, i64 %kind, i64 %position)
  store ptr %map, ptr %step
  store ptr %extended, ptr %new_place
  br label %add
add:
  %new = load ptr, ptr %new_place
  %capacity_place = getelementptr %Object, ptr %object, i32 0, i32 2
  %capacity = load i64, ptr %capacity_place
  %fits = icmp slt i64 %count, %capacity
  br i1 %fits, label %store, label %grow, !prof !0
grow:
  %twice = mul i64 %count, 2
  %more = add i64 %twice, 2
  call void @reserve(ptr %object, i64 %count, i64 %more)
  br label %store
store:
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %count
  store i64 %value, ptr %place
  store ptr %new, ptr %object
  %children_place = getelementptr %Object, ptr %object, i32 0, i32 3
  %children = load ptr, ptr %children_place
  %alone = icmp eq ptr %children, null
  br i1 %alone, label %done, label %parent
parent:
  %epoch = load i64, ptr @epoch
  %next = add i64 %epoch, 1
  store i64 %next, ptr @epoch
  br label %done
done:
  ret i1 true
}

; A name as the Integer that the prelude has for it. The address of a String is the name of
; the slots that only a String names.
define internal i64 @name_number(i64 %word) {
  %number = or i64 %word, 1
  ret i64 %number
}

define internal ptr @name_of(i64 %number) {
  %half = call i64 @number_of(i64 %number)
  %word = shl i64 %half, 1
  %name = inttoptr i64 %word to ptr
  ret ptr %name
}

; An Array with each name that the code has, a String, and its number.
define internal i64 @known_names() {
start:
  %count = load i64, ptr @name_count
  %size = mul i64 %count, 2
  %array = call i64 @new_array(i64 %size)
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %add ]
  %ended = icmp eq i64 %index, %count
  br i1 %ended, label %done, label %add
add:
  %entry = getelementptr %Name, ptr @names, i64 %index
  %text = load i64, ptr %entry
  %name_place = getelementptr %Name, ptr %entry, i32 0, i32 1
  %name = load i64, ptr %name_place
  %number = call i64 @name_number(i64 %name)
  call void @append(i64 %array, i64 %text)
  call void @append(i64 %array, i64 %number)
  %next = add i64 %index, 1
  br label %loop
done:
  ret i64 %array
}

; An Array with the numbers of the names of the slots of an object, from the last one.
define internal i64 @slot_names(i64 %word) {
start:
  %first = call ptr @map_of(i64 %word)
  %count_place = getelementptr %Map, ptr %first, i32 0, i32 4
  %count = load i64, ptr %count_place
  %array = call i64 @new_array(i64 %count)
  br label %loop
loop:
  %map = phi ptr [ %first, %start ], [ %previous, %slot ], [ %previous, %add ]
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %ended = icmp eq ptr %previous, null
  br i1 %ended, label %done, label %slot
slot:
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %name = load ptr, ptr %name_place
  %hidden = call i1 @is_hidden(ptr %name)
  br i1 %hidden, label %loop, label %add
add:
  %address = ptrtoint ptr %name to i64
  %number = call i64 @name_number(i64 %address)
  call void @append(i64 %array, i64 %number)
  br label %loop
done:
  ret i64 %array
}

; The value of a slot of the object itself, or 0.
define internal i64 @stored(i64 %word, i64 %number) {
  %name = call ptr @name_of(i64 %number)
  %value = call i64 @own(i64 %word, ptr %name)
  ret i64 %value
}

; Adds a slot, and answers its value, or 0 when it fails.
define internal i64 @add_slot(i64 %word, i64 %number, i64 %value) {
  %step = alloca %Step
  store ptr null, ptr %step
  %name = call ptr @name_of(i64 %number)
  %created = call i1 @create(ptr %step, i64 %word, ptr %name, i64 %value)
  %answer = select i1 %created, i64 %value, i64 0
  ret i64 %answer
}

; Changes a slot that the object itself has.
define internal i64 @change_slot(i64 %word, i64 %number, i64 %value) {
  %name = call ptr @name_of(i64 %number)
  %map = call ptr @map_of(i64 %word)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %object = inttoptr i64 %word to ptr
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %index
  store i64 %value, ptr %place
  ret i64 %value
}

; The map of the objects with the slots of `map`, which has this one, except it.
define internal ptr @shortened(ptr %map, ptr %name) {
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %last = load ptr, ptr %name_place
  %same = icmp eq ptr %last, %name
  br i1 %same, label %found, label %other
found:
  ret ptr %previous
other:
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %kind_place
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %fewer = sub i64 %count, 1
  %start = call ptr @shortened(ptr %previous, ptr %name)
  %new = call ptr @extended(ptr %start, ptr %last, i64 %kind, i64 %fewer)
  ret ptr %new
}

; Removes a slot that the open object itself has, and answers its value. The next ones
; take its place. The sites that found it through a child look for it again.
define internal i64 @remove_slot(i64 %word, i64 %number) {
  %name = call ptr @name_of(i64 %number)
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %index = call i64 @index_of(ptr %map, ptr %name)
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %index
  %value = load i64, ptr %place
  %following = getelementptr i64, ptr %place, i64 1
  %fewer = sub i64 %count, 1
  %moved = sub i64 %fewer, %index
  %size = mul i64 %moved, 8
  call void @llvm.memmove.p0.p0.i64(ptr %place, ptr %following, i64 %size, i1 false)
  %last = getelementptr i64, ptr %slots, i64 %fewer
  store i64 0, ptr %last
  %new = call ptr @shortened(ptr %map, ptr %name)
  store ptr %new, ptr %object
  %epoch = load i64, ptr @epoch
  %next = add i64 %epoch, 1
  store i64 %next, ptr @epoch
  ret i64 %value
}

; Creates in `target` the slots of `source`, except those with the names in `reserved`.
define internal i1 @compose(i64 %target, i64 %source, ptr %reserved, i64 %count) {
start:
  %step = alloca %Step
  %accepted = call i1 @constructs(i64 %source)
  br i1 %accepted, label %object, label %reject
reject:
  call void @fail(ptr @compose_message)
  ret i1 false
object:
  %pointer = inttoptr i64 %source to ptr
  %first = load ptr, ptr %pointer
  %slots_place = getelementptr %Object, ptr %pointer, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  br label %loop
loop:
  %map = phi ptr [ %first, %object ], [ %previous, %next ]
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %ended = icmp eq ptr %previous, null
  br i1 %ended, label %done, label %slot
slot:
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %name = load ptr, ptr %name_place
  %hidden = call i1 @is_hidden(ptr %name)
  br i1 %hidden, label %next, label %search
search:
  %index = phi i64 [ 0, %slot ], [ %following, %other ]
  %free = icmp eq i64 %index, %count
  br i1 %free, label %copy, label %compare
compare:
  %entry = getelementptr ptr, ptr %reserved, i64 %index
  %taken = load ptr, ptr %entry
  %same = icmp eq ptr %taken, %name
  br i1 %same, label %next, label %other
other:
  %following = add i64 %index, 1
  br label %search
copy:
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %position = load i64, ptr %count_place
  %offset = sub i64 %position, 1
  %place = getelementptr i64, ptr %slots, i64 %offset
  %value = load i64, ptr %place
  store ptr null, ptr %step
  %created = call i1 @create(ptr %step, i64 %target, ptr %name, i64 %value)
  br i1 %created, label %next, label %left
next:
  br label %loop
done:
  ret i1 true
left:
  ret i1 false
}

; The object of a module with a private context starts to be that of the module.
define internal void @present(ptr %module, i64 %word) {
  %instance_place = getelementptr %Module, ptr %module, i32 0, i32 1
  store i64 %word, ptr %instance_place
  ret void
}

; The object of a module that starts, whose slots are the variables in `context`.
define internal i64 @new_module(ptr %module, ptr %context) {
  %object = call ptr @allocate(i64 32)
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %map = getelementptr %Module, ptr %module, i32 0, i32 2
  store ptr %map, ptr %object
  store ptr %context, ptr %slots_place
  %word = ptrtoint ptr %object to i64
  call void @present(ptr %module, i64 %word)
  ret i64 %word
}

; Makes a variable that a module has just created a slot of its object. `position` is
; that of the variable in the context. This happens once, so `@epoch` always changes.
define internal void @publish(i64 %word, ptr %name, i64 %position) {
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %count = add i64 %position, 1
  %new = call ptr @extended(ptr %map, ptr %name, i64 10, i64 %count)
  store ptr %new, ptr %object
  %epoch = load i64, ptr @epoch
  %next = add i64 %epoch, 1
  store i64 %next, ptr @epoch
  ret void
}

; The object of a module, which runs when it has none. The code stores the object
; before anything else, and a module that is left loses it.
define internal i64 @import(ptr %module) {
  %instance_place = getelementptr %Module, ptr %module, i32 0, i32 1
  %known = load i64, ptr %instance_place
  %absent = icmp eq i64 %known, 0
  br i1 %absent, label %start, label %done
start:
  %code = load ptr, ptr %module
  %answer = call i64 %code()
  %left = icmp eq i64 %answer, 0
  br i1 %left, label %forget, label %ready
forget:
  store i64 0, ptr %instance_place
  ret i64 0
ready:
  %instance = load i64, ptr %instance_place
  ret i64 %instance
done:
  ret i64 %known
}

; What reading a slot of `owner` with this value answers: a Closure becomes a new
; one for `receiver`, with the same slots.
define internal i64 @read_value(i64 %value, i64 %receiver, i64 %owner) {
  %kind = call i64 @kind_of(i64 %value)
  %is_closure = icmp eq i64 %kind, 1
  br i1 %is_closure, label %extract, label %done
extract:
  %stored = inttoptr i64 %value to ptr
  %code_place = getelementptr %Closure, ptr %stored, i32 0, i32 1
  %context_place = getelementptr %Closure, ptr %stored, i32 0, i32 2
  %code = load ptr, ptr %code_place
  %context = load ptr, ptr %context_place
  %new = call i64 @new_closure(ptr %code, ptr %context, i64 %receiver, i64 %owner)
  %map = load ptr, ptr %stored
  %plain = icmp eq ptr %map, @closure_map
  br i1 %plain, label %extracted, label %copy
copy:
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %object = inttoptr i64 %new to ptr
  %slots_place = getelementptr %Object, ptr %stored, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %new_slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  store ptr %slots, ptr %new_slots_place
  store ptr %map, ptr %object
  call void @reserve(ptr %object, i64 %count, i64 %count)
  br label %extracted
extracted:
  ret i64 %new
done:
  ret i64 %value
}

; The Closure that a call of `target` runs, or 0, and the object where it was found as a
; method, which is 0 when `target` runs itself. The names are those of the slots `call`
; and `construct`. The site remembers the slot for objects with the same map.
define internal {i64, i64} @callable(ptr %site, i64 %target, ptr %call, ptr %construct) {
  %map = call ptr @map_of(i64 %target)
  %known_map = load ptr, ptr %site
  %same_map = icmp eq ptr %map, %known_map
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %known_epoch = load i64, ptr %epoch_place
  %same_epoch = icmp eq i64 %epoch, %known_epoch
  %known = and i1 %same_map, %same_epoch
  br i1 %known, label %method, label %search
search:
  %place = call {i64, i64} @lookup(i64 %target, ptr %call)
  %caller = extractvalue {i64, i64} %place, 0
  %absent = icmp eq i64 %caller, 0
  br i1 %absent, label %standard, label %found
standard:
  %kind = call i64 @kind_of(i64 %target)
  %is_closure = icmp eq i64 %kind, 1
  br i1 %is_closure, label %itself, label %object
itself:
  %function = insertvalue {i64, i64} zeroinitializer, i64 %target, 0
  ret {i64, i64} %function
object:
  %maker_place = call {i64, i64} @lookup(i64 %target, ptr %construct)
  br label %found
found:
  %slot = phi {i64, i64} [ %place, %search ], [ %maker_place, %object ]
  %slot_owner = extractvalue {i64, i64} %slot, 0
  %slot_index = extractvalue {i64, i64} %slot, 1
  %own = icmp eq i64 %slot_owner, %target
  %remembered = select i1 %own, i64 0, i64 %slot_owner
  call i1 @remember(ptr %site, i64 %target, i64 %remembered, i64 %slot_index)
  br label %method
method:
  %answer = call {i64, i64} @remembered_method(ptr %site, i64 %target)
  ret {i64, i64} %answer
}

; The Closure in the slot that the site remembers for `receiver`, or 0 when it is another
; value, and the object that has the slot.
define internal {i64, i64} @remembered_method(ptr %site, i64 %receiver) {
  %owner_place = getelementptr %Site, ptr %site, i32 0, i32 2
  %index_place = getelementptr %Site, ptr %site, i32 0, i32 3
  %known_owner = load i64, ptr %owner_place
  %index = load i64, ptr %index_place
  %is_own = icmp eq i64 %known_owner, 0
  %owner = select i1 %is_own, i64 %receiver, i64 %known_owner
  %owner_object = inttoptr i64 %owner to ptr
  %slots_place = getelementptr %Object, ptr %owner_object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %value_place = getelementptr i64, ptr %slots, i64 %index
  %value = load i64, ptr %value_place
  %value_kind = call i64 @kind_of(i64 %value)
  %runs = icmp eq i64 %value_kind, 1
  br i1 %runs, label %answer, label %reject
answer:
  %first = insertvalue {i64, i64} zeroinitializer, i64 %value, 0
  %both = insertvalue {i64, i64} %first, i64 %owner, 1
  ret {i64, i64} %both
reject:
  call void @fail(ptr @method_message)
  ret {i64, i64} zeroinitializer
}

; The same for the message `name`, which the site can have remembered or not.
define internal {i64, i64} @method(ptr %site, i64 %receiver, ptr %name) {
  %map = call ptr @map_of(i64 %receiver)
  %known_map = load ptr, ptr %site
  %same_map = icmp eq ptr %map, %known_map
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %known_epoch = load i64, ptr %epoch_place
  %same_epoch = icmp eq i64 %epoch, %known_epoch
  %known = and i1 %same_map, %same_epoch
  br i1 %known, label %method, label %search
search:
  %found = call i1 @find(ptr %site, i64 %receiver, ptr %name)
  br i1 %found, label %method, label %absent
absent:
  ret {i64, i64} zeroinitializer
method:
  %answer = call {i64, i64} @remembered_method(ptr %site, i64 %receiver)
  ret {i64, i64} %answer
}

; Whether the standard `construct` can create an object with this parent.
define internal i1 @constructs(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %simple = icmp eq ptr %map, @value_map
  %text = icmp eq ptr %map, @string_map
  %number = call i1 @is_number(i64 %word)
  %no_slots = or i1 %simple, %text
  %fixed = or i1 %no_slots, %number
  %constructs = xor i1 %fixed, true
  ret i1 %constructs
}

; Changes the state of an object to that of `mark`. A map with `name` has it.
define internal void @restrict(i64 %word, ptr %name, i64 %mark) {
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %kind_place
  %new_kind = or i64 %kind, %mark
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %new = call ptr @extended(ptr %map, ptr %name, i64 %new_kind, i64 %count)
  store ptr %new, ptr %object
  ret void
}

; Makes the slots of the object the last ones, without changes.
define internal i64 @freeze(i64 %word) {
  %done = call i1 @is_frozen(i64 %word)
  br i1 %done, label %answer, label %change
change:
  call void @restrict(i64 %word, ptr @frozen_message, i64 16)
  br label %answer
answer:
  ret i64 %word
}

; Makes the slots of the object the last ones, which can change.
define internal i64 @close_slots(i64 %word) {
  %open = call i1 @is_open(i64 %word)
  br i1 %open, label %change, label %answer
change:
  call void @restrict(i64 %word, ptr @closed_name, i64 32)
  br label %answer
answer:
  ret i64 %word
}

; An Array without elements, with place for `capacity` of them after it.
define internal i64 @new_array(i64 %capacity) {
  %bytes = mul i64 %capacity, 8
  %size = add i64 %bytes, 48
  %array = call ptr @allocate(i64 %size)
  %elements = getelementptr %Array, ptr %array, i32 1
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  store ptr @array_map, ptr %array
  store ptr %elements, ptr %elements_place
  %word = ptrtoint ptr %array to i64
  ret i64 %word
}

; Adds an element to a new Array, which has place for it.
define internal void @append(i64 %word, i64 %value) {
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %place = getelementptr i64, ptr %elements, i64 %size
  store i64 %value, ptr %place
  %more = add i64 %size, 1
  store i64 %more, ptr %size_place
  ret void
}

; Adds the elements of `source` to a new Array, and leaves place for `rest` more.
define internal i1 @append_all(i64 %word, i64 %source, i64 %rest) {
  %length = call i64 @length(i64 %source)
  %failed = icmp eq i64 %length, 0
  br i1 %failed, label %reject, label %copy
reject:
  ret i1 false
copy:
  %count = ashr i64 %length, 1
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %total = add i64 %size, %count
  %capacity = add i64 %total, %rest
  %bytes = mul i64 %capacity, 8
  %new = call ptr @allocate(i64 %bytes)
  %old_bytes = mul i64 %size, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %new, ptr %elements, i64 %old_bytes, i1 false)
  %from = inttoptr i64 %source to ptr
  %from_place = getelementptr %Array, ptr %from, i32 0, i32 1
  %from_elements = load ptr, ptr %from_place
  %to = getelementptr i64, ptr %new, i64 %size
  %more_bytes = mul i64 %count, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %to, ptr %from_elements, i64 %more_bytes, i1 false)
  store ptr %new, ptr %elements_place
  store i64 %total, ptr %size_place
  ret i1 true
}

; An Array with the arguments of a function after the first `skipped`. `length` is the
; word with their number, and `registers` has those that are in registers.
define internal i64 @array_of(i64 %length, ptr %registers, i64 %skipped) {
  %all = lshr i64 %length, 1
  %width = load i64, ptr @width
  %fits = icmp ule i64 %all, %width
  %memory = load ptr, ptr @given
  %source = select i1 %fits, ptr %registers, ptr %memory
  %first = getelementptr i64, ptr %source, i64 %skipped
  %left = sub i64 %all, %skipped
  %some = icmp sgt i64 %left, 0
  %count = select i1 %some, i64 %left, i64 0
  %word = call i64 @new_array(i64 %count)
  %array = inttoptr i64 %word to ptr
  %elements = getelementptr %Array, ptr %array, i32 1
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %bytes = mul i64 %count, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %elements, ptr %first, i64 %bytes, i1 false)
  store i64 %count, ptr %size_place
  ret i64 %word
}

; The same, frozen.
define internal i64 @rest_of(i64 %length, ptr %registers, i64 %skipped) {
  %word = call i64 @array_of(i64 %length, ptr %registers, i64 %skipped)
  %array = inttoptr i64 %word to ptr
  store ptr @frozen_array_map, ptr %array
  ret i64 %word
}

; The elements of a new Array, with null after them up to the width.
define internal ptr @padded(i64 %word) {
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %width = load i64, ptr @width
  %enough = icmp uge i64 %size, %width
  br i1 %enough, label %done, label %copy
done:
  ret ptr %elements
copy:
  %bytes = mul i64 %width, 8
  %new = call ptr @allocate(i64 %bytes)
  %used = mul i64 %size, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %new, ptr %elements, i64 %used, i1 false)
  br label %loop
loop:
  %index = phi i64 [ %size, %copy ], [ %next, %loop ]
  %place = getelementptr i64, ptr %new, i64 %index
  store i64 ptrtoint (ptr @null to i64), ptr %place
  %next = add i64 %index, 1
  %ended = icmp eq i64 %next, %width
  br i1 %ended, label %padded, label %loop
padded:
  ret ptr %new
}

; An Array with the arguments of a call in the order of the parameters of `code`. The last
; ones of `given` have the names in `labels`. Names are the same String when they are equal.
define internal i64 @arrange(ptr %code, i64 %given, ptr %labels) {
  %before = getelementptr i64, ptr %code, i64 -1
  %distance = load i64, ptr %before
  %parameters = getelementptr i8, ptr %code, i64 %distance
  %nameless = icmp eq i64 %distance, 0
  br i1 %nameless, label %reject, label %known
reject:
  call void @fail(ptr @names_message)
  ret i64 0
known:
  %forwards = icmp eq ptr %parameters, @forwarding
  br i1 %forwards, label %limit, label %measure
limit:
  call void @stop(ptr @forward_message)
  unreachable
measure:
  %count = load i64, ptr %parameters
  %first = getelementptr i64, ptr %parameters, i64 1
  %named = load i64, ptr %labels
  %first_label = getelementptr i64, ptr %labels, i64 1
  %source = inttoptr i64 %given to ptr
  %size_place = getelementptr %Array, ptr %source, i32 0, i32 2
  %size = load i64, ptr %size_place
  %values_place = getelementptr %Array, ptr %source, i32 0, i32 1
  %values = load ptr, ptr %values_place
  %positional = sub i64 %size, %named
  %named_values = getelementptr i64, ptr %values, i64 %positional
  %fits = icmp ule i64 %positional, %count
  br i1 %fits, label %create, label %unknown
unknown:
  call void @fail(ptr @label_message)
  ret i64 0
create:
  %word = call i64 @new_array(i64 %count)
  %array = inttoptr i64 %word to ptr
  %elements = getelementptr %Array, ptr %array, i32 1
  %count_place = getelementptr %Array, ptr %array, i32 0, i32 2
  store i64 %count, ptr %count_place
  %bytes = mul i64 %positional, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %elements, ptr %values, i64 %bytes, i1 false)
  br label %fill
fill:
  %index = phi i64 [ %positional, %create ], [ %next, %absent ]
  %filled = icmp eq i64 %index, %count
  br i1 %filled, label %visit, label %absent
absent:
  %other_place = getelementptr %Parameter, ptr %first, i64 %index, i32 1
  %other = load i64, ptr %other_place
  %element_place = getelementptr i64, ptr %elements, i64 %index
  store i64 %other, ptr %element_place
  %next = add i64 %index, 1
  br label %fill
visit:
  %number = phi i64 [ 0, %fill ], [ %following, %found ]
  %ended = icmp eq i64 %number, %named
  br i1 %ended, label %done, label %label
label:
  %label_place = getelementptr i64, ptr %first_label, i64 %number
  %name = load i64, ptr %label_place
  br label %search
search:
  %position = phi i64 [ %positional, %label ], [ %after, %different ]
  %missing = icmp eq i64 %position, %count
  br i1 %missing, label %unknown, label %compare
compare:
  %parameter = getelementptr %Parameter, ptr %first, i64 %position
  %candidate = load i64, ptr %parameter
  %same = icmp eq i64 %candidate, %name
  br i1 %same, label %found, label %different
different:
  %after = add i64 %position, 1
  br label %search
found:
  %value_place = getelementptr i64, ptr %named_values, i64 %number
  %value = load i64, ptr %value_place
  %place = getelementptr i64, ptr %elements, i64 %position
  store i64 %value, ptr %place
  %following = add i64 %number, 1
  br label %visit
done:
  ret i64 %word
}

; Whether `each` accepts the value, which is null or 0. `name` is that of the slot `call`.
define internal i64 @accept(i64 %word, ptr %name) {
  %place = call {i64, i64} @lookup(i64 %word, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %accepted, label %check
check:
  %value = call i64 @own(i64 %owner, ptr %name)
  %kind = call i64 @kind_of(i64 %value)
  %is_closure = icmp eq i64 %kind, 1
  br i1 %is_closure, label %accepted, label %reject
accepted:
  ret i64 ptrtoint (ptr @null to i64)
reject:
  call void @fail(ptr @method_message)
  ret i64 0
}

; The parent of a value, or null for `Object`.
define internal i64 @parent(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %parent = load i64, ptr %map
  %root = icmp eq i64 %parent, 0
  %answer = select i1 %root, i64 ptrtoint (ptr @null to i64), i64 %parent
  ret i64 %answer
}

; What the hash of a value is made from becomes an Integer of the program, never 0.
define internal i64 @mix(i64 %bits) {
  %high = lshr i64 %bits, 32
  %folded = xor i64 %bits, %high
  %product = mul i64 %folded, -7046029254386353131
  %product_high = lshr i64 %product, 32
  %mixed = xor i64 %product, %product_high
  %twice = shl i64 %mixed, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
}

; The hash of some octets.
define internal i64 @hash_octets(ptr %first, i64 %octets) {
start:
  br label %loop
loop:
  %position = phi i64 [ 0, %start ], [ %next, %add ]
  %state = phi i64 [ -3750763034362895579, %start ], [ %new, %add ]
  %ended = icmp eq i64 %position, %octets
  br i1 %ended, label %end, label %add
add:
  %place = getelementptr i8, ptr %first, i64 %position
  %octet = load i8, ptr %place
  %wide = zext i8 %octet to i64
  %changed = xor i64 %state, %wide
  %new = mul i64 %changed, 1099511628211
  %next = add i64 %position, 1
  br label %loop
end:
  %hash = call i64 @mix(i64 %state)
  ret i64 %hash
}

; The hash of a key: of its octets in a String, of its number in a number, and of its word in
; any other value.
; `name` is that of the slot `hash`, which no key can have. Answers 0 when it fails.
define internal i64 @hash_of(i64 %word, ptr %name) {
  %bit = and i64 %word, 1
  %integer = icmp ne i64 %bit, 0
  br i1 %integer, label %identity, label %object
object:
  %is_text = call i1 @is_string(i64 %word)
  br i1 %is_text, label %text, label %not_text
not_text:
  %is_large = call i1 @is_integer(i64 %word)
  br i1 %is_large, label %number, label %not_integer
not_integer:
  %is_number = call i1 @is_number(i64 %word)
  br i1 %is_number, label %numeric, label %other
numeric:
  %of_numeric = call i64 @hash_of_number(i64 %word)
  ret i64 %of_numeric
other:
  %identical = icmp eq ptr %name, null
  br i1 %identical, label %identity, label %path
path:
  %key = call i64 @path_key(i64 %word)
  %failed = icmp eq i64 %key, 0
  br i1 %failed, label %left, label %ready
left:
  ret i64 0
ready:
  %keyless = icmp eq i64 %key, ptrtoint (ptr @null to i64)
  br i1 %keyless, label %find, label %keyed
keyed:
  %of_key = call i64 @hash_of(i64 %key, ptr null)
  ret i64 %of_key
find:
  %found = call {i64, i64} @lookup(i64 %word, ptr %name)
  %owner = extractvalue {i64, i64} %found, 0
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %identity, label %present
present:
  ; What delegates to `Number` without being a number has no hash.
  %numeric_owner = icmp eq i64 %owner, ptrtoint (ptr @number to i64)
  br i1 %numeric_owner, label %reject, label %limit
reject:
  call void @fail(ptr @number_message)
  ret i64 0
limit:
  call void @stop(ptr @hash_message)
  unreachable
identity:
  %of_word = call i64 @mix(i64 %word)
  ret i64 %of_word
text:
  %string = inttoptr i64 %word to ptr
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %octets = load i64, ptr %octets_place
  %first = getelementptr %String, ptr %string, i32 1
  %of_text = call i64 @hash_octets(ptr %first, i64 %octets)
  ret i64 %of_text
number:
  %large = inttoptr i64 %word to ptr
  %count_place = getelementptr %Integer, ptr %large, i32 0, i32 2
  %count = load i32, ptr %count_place
  %digits_place = getelementptr %Integer, ptr %large, i32 0, i32 3
  %digits = load ptr, ptr %digits_place
  %negated = sub i32 0, %count
  %negative = icmp slt i32 %count, 0
  %size = select i1 %negative, i32 %negated, i32 %count
  %wide_size = zext i32 %size to i64
  %digit_octets = shl i64 %wide_size, 3
  %of_number = call i64 @hash_octets(ptr %digits, i64 %digit_octets)
  ret i64 %of_number
}

; The hash of a number that is not an Integer. Equal numbers have the same one: a Float has
; that of its exact number, and a Complex without imaginary part, that of its real part.
define internal i64 @hash_of_number(i64 %word) {
  %is_float = call i1 @has_map(i64 %word, ptr @float_map)
  br i1 %is_float, label %float, label %pair
float:
  %exact = call i64 @exact(i64 %word)
  %special = icmp eq i64 %exact, 0
  br i1 %special, label %bits, label %finite
finite:
  %of_exact = call i64 @hash_of(i64 %exact, ptr null)
  ret i64 %of_exact
bits:
  ; Every NaN is the same number.
  %number = call double @float_in(i64 %word)
  %is_nan = fcmp uno double %number, %number
  %all = bitcast double %number to i64
  %chosen = select i1 %is_nan, i64 1, i64 %all
  %of_bits = call i64 @mix(i64 %chosen)
  ret i64 %of_bits
pair:
  %object = inttoptr i64 %word to ptr
  %first_place = getelementptr %Pair, ptr %object, i32 0, i32 1
  %second_place = getelementptr %Pair, ptr %object, i32 0, i32 2
  %first = load i64, ptr %first_place
  %second = load i64, ptr %second_place
  %of_first = call i64 @hash_of(i64 %first, ptr null)
  %is_real = call i1 @equal_numbers(i64 %second, i64 1)
  br i1 %is_real, label %real, label %both
real:
  ret i64 %of_first
both:
  %of_second = call i64 @hash_of(i64 %second, ptr null)
  %product = mul i64 %of_first, 31
  %joined = add i64 %product, %of_second
  %of_both = call i64 @mix(i64 %joined)
  ret i64 %of_both
}

; A Map or an IdentityMap, as `map` says.
define internal i64 @new_table(ptr %map) {
  %table = call ptr @allocate(i64 72)
  store ptr %map, ptr %table
  %word = ptrtoint ptr %table to i64
  ret i64 %word
}

; A Map or an IdentityMap whose parent is `factory`, which is the standard object that
; `standard` has as parent, or delegates to it.
define internal i64 @child_table(i64 %factory, ptr %standard) {
  %maker = load i64, ptr %standard
  %fixed = icmp eq i64 %factory, %maker
  br i1 %fixed, label %known, label %derived
known:
  %table = call i64 @new_table(ptr %standard)
  ret i64 %table
derived:
  %map = call ptr @table_map_of(i64 %factory, ptr %standard)
  %other = call i64 @new_table(ptr %map)
  ret i64 %other
}

; The map of the tables without slots and with this parent. It is the sibling of the map
; of its other children: no object delegates to both `Map` and `IdentityMap`, so there is
; only one.
define internal ptr @table_map_of(i64 %factory, ptr %standard) {
  %children = call ptr @child_map(i64 %factory)
  %place = getelementptr %Map, ptr %children, i32 0, i32 5
  %known = load ptr, ptr %place
  %unknown = icmp eq ptr %known, null
  br i1 %unknown, label %create, label %found
found:
  ret ptr %known
create:
  %kind_place = getelementptr %Map, ptr %standard, i32 0, i32 1
  %kind = load i64, ptr %kind_place
  %new = call ptr @new_map(i64 %factory, i64 %kind, ptr null, ptr null, i64 0, ptr null)
  store ptr %new, ptr %place
  ret ptr %new
}

; Whether the value is a Map of this kind. Fails when it is not.
define internal i1 @require_table(i64 %word, i64 %wanted) {
  %kind = call i64 @kind_of(i64 %word)
  %is_table = icmp eq i64 %kind, %wanted
  br i1 %is_table, label %done, label %reject
done:
  ret i1 true
reject:
  call void @fail(ptr @table_message)
  ret i1 false
}

; Whether `key` is the one of an entry, which is 0 when the entry was removed. An IdentityMap
; compares them as `===`, and a Map as `==`, as the map of the table says. Only NaN, and a
; Complex that has it, are not equal to themselves.
define internal i1 @same_key(i64 %key, i64 %stored, ptr %table_map) {
  %same = icmp eq i64 %key, %stored
  br i1 %same, label %itself, label %other
itself:
  %map = call ptr @map_of(i64 %key)
  %is_float = icmp eq ptr %map, @float_map
  %is_complex = icmp eq ptr %map, @complex_map
  %can_differ = or i1 %is_float, %is_complex
  br i1 %can_differ, label %compare, label %equal
other:
  %removed = icmp eq i64 %stored, 0
  br i1 %removed, label %different, label %present
present:
  %text = call i1 @is_string(i64 %key)
  br i1 %text, label %texts, label %compare
texts:
  %same_text = call i1 @same_string(i64 %key, i64 %stored)
  ret i1 %same_text
compare:
  %kind_place = getelementptr %Map, ptr %table_map, i32 0, i32 1
  %all = load i64, ptr %kind_place
  %kind = and i64 %all, 15
  %by_identity = icmp eq i64 %kind, 2
  br i1 %by_identity, label %identity, label %value
identity:
  %identical = call i1 @identical(i64 %key, i64 %stored)
  ret i1 %identical
value:
  %answer = call i1 @same_value(i64 %key, i64 %stored)
  ret i1 %answer
equal:
  ret i1 true
different:
  ret i1 false
}

; The number of the entry with the key, or -1.
define internal i64 @find_entry(ptr %table, i64 %key, i64 %hash) {
start:
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %empty = icmp eq i64 %capacity, 0
  br i1 %empty, label %absent, label %search
search:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %positions = load ptr, ptr %positions_place
  %count = shl i64 %capacity, 1
  %mask = sub i64 %count, 1
  %first = lshr i64 %hash, 1
  %table_map = load ptr, ptr %table
  br label %loop
loop:
  %attempt = phi i64 [ %first, %search ], [ %next, %other ]
  %position = and i64 %attempt, %mask
  %place = getelementptr i64, ptr %positions, i64 %position
  %known = load i64, ptr %place
  %free = icmp eq i64 %known, 0
  br i1 %free, label %absent, label %compare
compare:
  %index = sub i64 %known, 1
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %stored_hash = load i64, ptr %hash_place
  %same_hash = icmp eq i64 %stored_hash, %hash
  br i1 %same_hash, label %candidate, label %other
candidate:
  %stored = load i64, ptr %entry
  %same = call i1 @same_key(i64 %key, i64 %stored, ptr %table_map)
  br i1 %same, label %found, label %other
other:
  %next = add i64 %attempt, 1
  br label %loop
found:
  ret i64 %index
absent:
  ret i64 -1
}

; Writes an entry after the used ones, which has place, and its number in the first free
; position for its hash.
define internal void @write_entry(ptr %table, i64 %key, i64 %hash, i64 %value) {
start:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %entry = getelementptr %Entry, ptr %entries, i64 %used
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  store i64 %key, ptr %entry
  store i64 %hash, ptr %hash_place
  store i64 %value, ptr %value_place
  %number = add i64 %used, 1
  store i64 %number, ptr %used_place
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %positions = load ptr, ptr %positions_place
  %count = shl i64 %capacity, 1
  %mask = sub i64 %count, 1
  %first = lshr i64 %hash, 1
  br label %loop
loop:
  %attempt = phi i64 [ %first, %start ], [ %next, %taken ]
  %position = and i64 %attempt, %mask
  %place = getelementptr i64, ptr %positions, i64 %position
  %known = load i64, ptr %place
  %free = icmp eq i64 %known, 0
  br i1 %free, label %done, label %taken
taken:
  %next = add i64 %attempt, 1
  br label %loop
done:
  store i64 %number, ptr %place
  ret void
}

; Gives the Map new entries, without the removed ones. There is place for twice as many
; when at least half of them remain.
define internal void @rebuild(ptr %table) {
start:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %twice_size = shl i64 %size, 1
  %grows = icmp sge i64 %twice_size, %capacity
  %twice = shl i64 %capacity, 1
  %wanted = select i1 %grows, i64 %twice, i64 %capacity
  %small = icmp slt i64 %wanted, 8
  %new_capacity = select i1 %small, i64 8, i64 %wanted
  %bytes = mul i64 %new_capacity, 24
  %new_entries = call ptr @allocate(i64 %bytes)
  ; The collector does not read the positions, and they do not come with zeros.
  %position_bytes = mul i64 %new_capacity, 16
  %memory = call ptr @GC_malloc_atomic(i64 %position_bytes)
  %positions = call ptr @require_memory(ptr %memory)
  call void @llvm.memset.p0.i64(ptr %positions, i8 0, i64 %position_bytes, i1 false)
  store ptr %new_entries, ptr %entries_place
  store i64 0, ptr %used_place
  store i64 %new_capacity, ptr %capacity_place
  store ptr %positions, ptr %positions_place
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %continue ]
  %ended = icmp eq i64 %index, %used
  br i1 %ended, label %done, label %visit
visit:
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %key = load i64, ptr %entry
  %removed = icmp eq i64 %key, 0
  br i1 %removed, label %continue, label %copy
copy:
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %hash = load i64, ptr %hash_place
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  %value = load i64, ptr %value_place
  call void @write_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  br label %continue
continue:
  %next = add i64 %index, 1
  br label %loop
done:
  ret void
}

; Adds an entry with a key that the Map does not have.
define internal void @add_entry(ptr %table, i64 %key, i64 %hash, i64 %value) {
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %full = icmp eq i64 %used, %capacity
  br i1 %full, label %grow, label %add
grow:
  call void @rebuild(ptr %table)
  br label %add
add:
  call void @write_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %more = add i64 %size, 1
  store i64 %more, ptr %size_place
  ret void
}

; Adds an entry of `%{...}`, whose keys must be different. `name` is that of the slot `hash`.
define internal i1 @define(i64 %word, i64 %key, i64 %value, ptr %name) {
  %table = inttoptr i64 %word to ptr
  %hash = call i64 @hash_of(i64 %key, ptr %name)
  %failed = icmp eq i64 %hash, 0
  br i1 %failed, label %left, label %find
left:
  ret i1 false
find:
  %index = call i64 @find_entry(ptr %table, i64 %key, i64 %hash)
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %add, label %reject
add:
  call void @add_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  ret i1 true
reject:
  call void @fail(ptr @key_message)
  ret i1 false
}

; The functions from here to `@concat` are for the prelude. The Integers that they
; receive and answer are those of the program. Only the ones that answer the size of an
; Array, a String or a Bytes, and those that receive the kind of a Map, check the value, and only the prelude checks the positions.

; The size of an Array.
define internal i64 @length(i64 %word) {
  %kind = call i64 @kind_of(i64 %word)
  %is_array = icmp eq i64 %kind, 6
  br i1 %is_array, label %answer, label %reject
answer:
  %array = inttoptr i64 %word to ptr
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %twice = shl i64 %size, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
reject:
  call void @fail(ptr @array_message)
  ret i64 0
}

define internal ptr @element_place(i64 %word, i64 %index) {
  %bit = and i64 %index, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %find, label %reject, !prof !0
find:
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %position = ashr i64 %index, 1
  %place = getelementptr i64, ptr %elements, i64 %position
  ret ptr %place
reject:
  call void @stop(ptr @large_message)
  unreachable
}

define internal i64 @element(i64 %word, i64 %index) {
  %place = call ptr @element_place(i64 %word, i64 %index)
  %value = load i64, ptr %place
  ret i64 %value
}

define internal i64 @replace(i64 %word, i64 %index, i64 %value) {
  %place = call ptr @element_place(i64 %word, i64 %index)
  store i64 %value, ptr %place
  ret i64 %value
}

; The position of the key of an entry among the words of the entries of a Map, or -1. Its
; hash and its value are the next ones, and `@element` reads them. `name` is that of the
; slot `hash`, which an IdentityMap does not look for: no slot has the name null.
define internal i64 @search(i64 %word, i64 %key, i64 %integer_kind, ptr %name) {
  %wanted = call i64 @number_of(i64 %integer_kind)
  %valid = call i1 @require_table(i64 %word, i64 %wanted)
  br i1 %valid, label %find, label %left
left:
  ret i64 0
find:
  %table = inttoptr i64 %word to ptr
  %identity = icmp eq i64 %wanted, 2
  %used_name = select i1 %identity, ptr null, ptr %name
  %hash = call i64 @hash_of(i64 %key, ptr %used_name)
  %failed = icmp eq i64 %hash, 0
  br i1 %failed, label %left, label %hashed
hashed:
  %index = call i64 @find_entry(ptr %table, i64 %key, i64 %hash)
  %absent = icmp slt i64 %index, 0
  %words = mul i64 %index, 6
  %position = add i64 %words, 1
  %answer = select i1 %absent, i64 -1, i64 %position
  ret i64 %answer
}

; Replaces the value of a key of a Map, or adds it.
define internal i64 @put(i64 %word, i64 %key, i64 %value, i64 %integer_kind, ptr %name) {
  %wanted = call i64 @number_of(i64 %integer_kind)
  %valid = call i1 @require_table(i64 %word, i64 %wanted)
  br i1 %valid, label %find, label %left
left:
  ret i64 0
find:
  %table = inttoptr i64 %word to ptr
  %identity = icmp eq i64 %wanted, 2
  %used_name = select i1 %identity, ptr null, ptr %name
  %hash = call i64 @hash_of(i64 %key, ptr %used_name)
  %failed = icmp eq i64 %hash, 0
  br i1 %failed, label %left, label %hashed
hashed:
  %index = call i64 @find_entry(ptr %table, i64 %key, i64 %hash)
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %add, label %replace
add:
  call void @add_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  ret i64 %value
replace:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %place = getelementptr %Entry, ptr %entries, i64 %index, i32 2
  store i64 %value, ptr %place
  ret i64 %value
}

; Removes the entry at a position that `@search` answered.
define internal i64 @erase(i64 %word, i64 %position) {
  %entry = call ptr @element_place(i64 %word, i64 %position)
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  store i64 0, ptr %entry
  store i64 0, ptr %value_place
  %table = inttoptr i64 %word to ptr
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %less = sub i64 %size, 1
  store i64 %less, ptr %size_place
  ret i64 ptrtoint (ptr @null to i64)
}

; How many entries a Map has.
define internal i64 @associations(i64 %word, i64 %integer_kind) {
  %wanted = call i64 @number_of(i64 %integer_kind)
  %valid = call i1 @require_table(i64 %word, i64 %wanted)
  br i1 %valid, label %answer, label %left
left:
  ret i64 0
answer:
  %table = inttoptr i64 %word to ptr
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %twice = shl i64 %size, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
}

; An Array with each key of a Map and, after it, its value.
define internal i64 @pairs(i64 %word) {
start:
  %table = inttoptr i64 %word to ptr
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %count = shl i64 %size, 1
  %array = call i64 @new_array(i64 %count)
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %continue ]
  %ended = icmp eq i64 %index, %used
  br i1 %ended, label %done, label %visit
visit:
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %key = load i64, ptr %entry
  %removed = icmp eq i64 %key, 0
  br i1 %removed, label %continue, label %add
add:
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  %value = load i64, ptr %value_place
  call void @append(i64 %array, i64 %key)
  call void @append(i64 %array, i64 %value)
  br label %continue
continue:
  %next = add i64 %index, 1
  br label %loop
done:
  ret i64 %array
}

define internal i1 @is_string(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %number, label %object
number:
  ret i1 false
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  %same = icmp eq ptr %map, @string_map
  ret i1 %same
}

; A field of a String that has a size.
define internal i64 @string_size(i64 %word, i32 %field) {
  %is_text = call i1 @is_string(i64 %word)
  br i1 %is_text, label %answer, label %reject
answer:
  %string = inttoptr i64 %word to ptr
  %place = getelementptr i64, ptr %string, i32 %field
  %size = load i64, ptr %place
  %twice = shl i64 %size, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
reject:
  call void @fail(ptr @string_message)
  ret i64 0
}

; How many octets a String has.
define internal i64 @octets(i64 %word) {
  %size = call i64 @string_size(i64 %word, i32 1)
  ret i64 %size
}

; How many scalars a String has.
define internal i64 @scalars(i64 %word) {
  %size = call i64 @string_size(i64 %word, i32 2)
  ret i64 %size
}

; How many octets the scalar at the octet `position` has. The first one says it.
define internal i64 @span(i64 %word, i64 %position) {
  %string = inttoptr i64 %word to ptr
  %text = getelementptr %String, ptr %string, i32 1
  %offset = call i64 @number_of(i64 %position)
  %place = getelementptr i8, ptr %text, i64 %offset
  %octet = load i8, ptr %place
  %more_than_one = icmp uge i8 %octet, 192
  %more_than_two = icmp uge i8 %octet, 224
  %more_than_three = icmp uge i8 %octet, 240
  %two = select i1 %more_than_one, i64 5, i64 3
  %three = select i1 %more_than_two, i64 7, i64 %two
  %four = select i1 %more_than_three, i64 9, i64 %three
  ret i64 %four
}

; A String with the scalar at the octet `position`.
define internal i64 @scalar(i64 %word, i64 %position) {
  %span = call i64 @span(i64 %word, i64 %position)
  %count = call i64 @number_of(i64 %span)
  %new = call ptr @new_string(i64 %count, i64 1)
  %new_text = getelementptr %String, ptr %new, i32 1
  %string = inttoptr i64 %word to ptr
  %text = getelementptr %String, ptr %string, i32 1
  %offset = call i64 @number_of(i64 %position)
  %place = getelementptr i8, ptr %text, i64 %offset
  call void @llvm.memcpy.p0.p0.i64(ptr %new_text, ptr %place, i64 %count, i1 false)
  %answer = ptrtoint ptr %new to i64
  ret i64 %answer
}

; A String with the octets from `first` to `last`, which have `scalars` scalars.
define internal i64 @part(i64 %word, i64 %first, i64 %last, i64 %scalars) {
  %from = call i64 @number_of(i64 %first)
  %to = call i64 @number_of(i64 %last)
  %number = call i64 @number_of(i64 %scalars)
  %count = sub i64 %to, %from
  %new = call ptr @new_string(i64 %count, i64 %number)
  %new_text = getelementptr %String, ptr %new, i32 1
  %string = inttoptr i64 %word to ptr
  %text = getelementptr %String, ptr %string, i32 1
  %place = getelementptr i8, ptr %text, i64 %from
  call void @llvm.memcpy.p0.p0.i64(ptr %new_text, ptr %place, i64 %count, i1 false)
  %answer = ptrtoint ptr %new to i64
  ret i64 %answer
}

; The size of a Bytes.
define internal i64 @extent(i64 %word) {
  %kind = call i64 @kind_of(i64 %word)
  %is_bytes = icmp eq i64 %kind, 8
  br i1 %is_bytes, label %answer, label %reject
answer:
  %bytes = inttoptr i64 %word to ptr
  %size_place = getelementptr %Bytes, ptr %bytes, i32 0, i32 2
  %size = load i64, ptr %size_place
  ret i64 %size
reject:
  call void @fail(ptr @bytes_message)
  ret i64 0
}

; The String with the octets of a Bytes.
define internal i64 @buffer(i64 %word) {
  %bytes = inttoptr i64 %word to ptr
  %place = getelementptr %Bytes, ptr %bytes, i32 0, i32 1
  %buffer = load i64, ptr %place
  ret i64 %buffer
}

; Gives a Bytes a buffer and a size.
define internal i64 @resize(i64 %word, i64 %buffer, i64 %size) {
  call i64 @number_of(i64 %size)
  %bytes = inttoptr i64 %word to ptr
  %place = getelementptr %Bytes, ptr %bytes, i32 0, i32 1
  %size_place = getelementptr %Bytes, ptr %bytes, i32 0, i32 2
  store i64 %buffer, ptr %place
  store i64 %size, ptr %size_place
  ret i64 %word
}

; A Bytes with this buffer and size.
define internal i64 @wrap(i64 %buffer, i64 %size) {
  %bytes = call ptr @allocate(i64 48)
  store ptr @bytes_map, ptr %bytes
  %word = ptrtoint ptr %bytes to i64
  call i64 @resize(i64 %word, i64 %buffer, i64 %size)
  ret i64 %word
}

; A buffer with place for some octets.
define internal i64 @blank(i64 %capacity) {
  %count = call i64 @number_of(i64 %capacity)
  %new = call ptr @new_string(i64 %count, i64 0)
  %word = ptrtoint ptr %new to i64
  ret i64 %word
}

; Copies the octets of `source` from `first` to `last` to the octet `position` of a buffer.
define internal i64 @copy(i64 %buffer, i64 %position, i64 %source, i64 %first, i64 %last) {
  %target = inttoptr i64 %buffer to ptr
  %target_text = getelementptr %String, ptr %target, i32 1
  %offset = call i64 @number_of(i64 %position)
  %to = getelementptr i8, ptr %target_text, i64 %offset
  %string = inttoptr i64 %source to ptr
  %text = getelementptr %String, ptr %string, i32 1
  %start = call i64 @number_of(i64 %first)
  %end = call i64 @number_of(i64 %last)
  %from = getelementptr i8, ptr %text, i64 %start
  %count = sub i64 %end, %start
  call void @llvm.memcpy.p0.p0.i64(ptr %to, ptr %from, i64 %count, i1 false)
  ret i64 %buffer
}

; A String with those of an Array, one after another. The size is known before copying.
define internal i64 @concat(i64 %word) {
start:
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  br label %measure
measure:
  %index = phi i64 [ 0, %start ], [ %next, %string ]
  %octets = phi i64 [ 0, %start ], [ %more_octets, %string ]
  %scalars = phi i64 [ 0, %start ], [ %more_scalars, %string ]
  %measured = icmp eq i64 %index, %size
  br i1 %measured, label %create, label %check
check:
  %place = getelementptr i64, ptr %elements, i64 %index
  %part = load i64, ptr %place
  %is_text = call i1 @is_string(i64 %part)
  br i1 %is_text, label %string, label %reject
reject:
  call void @fail(ptr @string_message)
  ret i64 0
string:
  %object = inttoptr i64 %part to ptr
  %octets_place = getelementptr %String, ptr %object, i32 0, i32 1
  %part_octets = load i64, ptr %octets_place
  %scalars_place = getelementptr %String, ptr %object, i32 0, i32 2
  %part_scalars = load i64, ptr %scalars_place
  %more_octets = add i64 %octets, %part_octets
  %more_scalars = add i64 %scalars, %part_scalars
  %next = add i64 %index, 1
  br label %measure
create:
  %new = call ptr @new_string(i64 %octets, i64 %scalars)
  %text = getelementptr %String, ptr %new, i32 1
  br label %loop
loop:
  %copied = phi i64 [ 0, %create ], [ %following, %copy ]
  %target = phi ptr [ %text, %create ], [ %end, %copy ]
  %ended = icmp eq i64 %copied, %size
  br i1 %ended, label %done, label %copy
copy:
  %source_place = getelementptr i64, ptr %elements, i64 %copied
  %source = load ptr, ptr %source_place
  %source_octets_place = getelementptr %String, ptr %source, i32 0, i32 1
  %count = load i64, ptr %source_octets_place
  %source_text = getelementptr %String, ptr %source, i32 1
  call void @llvm.memcpy.p0.p0.i64(ptr %target, ptr %source_text, i64 %count, i1 false)
  %end = getelementptr i8, ptr %target, i64 %count
  %following = add i64 %copied, 1
  br label %loop
done:
  %answer = ptrtoint ptr %new to i64
  ret i64 %answer
}

; A String with place for its octets, which the collector does not read.
define internal ptr @new_string(i64 %octets, i64 %scalars) {
  %size = add i64 %octets, 24
  %memory = call ptr @GC_malloc_atomic(i64 %size)
  %string = call ptr @require_memory(ptr %memory)
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %scalars_place = getelementptr %String, ptr %string, i32 0, i32 2
  store ptr @string_map, ptr %string
  store i64 %octets, ptr %octets_place
  store i64 %scalars, ptr %scalars_place
  ret ptr %string
}

; What `+` answers when its operands are not two Integers in words. It receives the same as
; `@operate`. The optimizer inlines it in the functions that join Strings, which is frequent,
; although the path that sends the ordinary message makes it bigger than its threshold.
define internal i64 @join(ptr %site, i64 %left, i64 %right, ptr %name, i64 %count) alwaysinline {
  %left_is_text = call i1 @is_string(i64 %left)
  %right_is_text = call i1 @is_string(i64 %right)
  %both = and i1 %left_is_text, %right_is_text
  br i1 %both, label %strings, label %other
other:
  br i1 %left_is_text, label %reject, label %send
reject:
  call void @fail(ptr @join_message)
  ret i64 0
send:
  %answer = call coldcc i64 @operate(ptr %site, i64 %left, i64 %right, ptr %name, i64 %count)
  ret i64 %answer
strings:
  %first = inttoptr i64 %left to ptr
  %second = inttoptr i64 %right to ptr
  %first_octets_place = getelementptr %String, ptr %first, i32 0, i32 1
  %second_octets_place = getelementptr %String, ptr %second, i32 0, i32 1
  %first_octets = load i64, ptr %first_octets_place
  %second_octets = load i64, ptr %second_octets_place
  %octets = add i64 %first_octets, %second_octets
  %first_scalars_place = getelementptr %String, ptr %first, i32 0, i32 2
  %second_scalars_place = getelementptr %String, ptr %second, i32 0, i32 2
  %first_scalars = load i64, ptr %first_scalars_place
  %second_scalars = load i64, ptr %second_scalars_place
  %scalars = add i64 %first_scalars, %second_scalars
  %new = call ptr @new_string(i64 %octets, i64 %scalars)
  %text = getelementptr %String, ptr %new, i32 1
  %first_text = getelementptr %String, ptr %first, i32 1
  %second_text = getelementptr %String, ptr %second, i32 1
  call void @llvm.memcpy.p0.p0.i64(ptr %text, ptr %first_text, i64 %first_octets, i1 false)
  %end = getelementptr i8, ptr %text, i64 %first_octets
  call void @llvm.memcpy.p0.p0.i64(ptr %end, ptr %second_text, i64 %second_octets, i1 false)
  %word = ptrtoint ptr %new to i64
  ret i64 %word
}

; Whether two objects are Strings with the same scalars.
define internal i1 @same_string(i64 %left, i64 %right) {
  %left_is_text = call i1 @is_string(i64 %left)
  %right_is_text = call i1 @is_string(i64 %right)
  %both = and i1 %left_is_text, %right_is_text
  br i1 %both, label %strings, label %different
strings:
  %first = inttoptr i64 %left to ptr
  %second = inttoptr i64 %right to ptr
  %first_octets_place = getelementptr %String, ptr %first, i32 0, i32 1
  %second_octets_place = getelementptr %String, ptr %second, i32 0, i32 1
  %first_octets = load i64, ptr %first_octets_place
  %second_octets = load i64, ptr %second_octets_place
  %same_size = icmp eq i64 %first_octets, %second_octets
  br i1 %same_size, label %compare, label %different
compare:
  %first_text = getelementptr %String, ptr %first, i32 1
  %second_text = getelementptr %String, ptr %second, i32 1
  %order = call i32 @memcmp(ptr %first_text, ptr %second_text, i64 %first_octets)
  %same = icmp eq i32 %order, 0
  ret i1 %same
different:
  ret i1 false
}

; Whether two objects are Integers with the same number.
define internal i1 @same_integer(i64 %left, i64 %right) {
  %left_bit = and i64 %left, 1
  %right_bit = and i64 %right, 1
  %bits = or i64 %left_bit, %right_bit
  %objects = icmp eq i64 %bits, 0
  %left_is_integer = call i1 @is_integer(i64 %left)
  %right_is_integer = call i1 @is_integer(i64 %right)
  %both = and i1 %left_is_integer, %right_is_integer
  %large = and i1 %objects, %both
  br i1 %large, label %compare, label %different
compare:
  %first = call ptr @large_of(i64 %left)
  %second = call ptr @large_of(i64 %right)
  %order = call i32 @__gmpz_cmp(ptr %first, ptr %second)
  %same = icmp eq i32 %order, 0
  ret i1 %same
different:
  ret i1 false
}

; Whether `===` is true for two values: the same one, equal Strings, or numbers of the same
; family with the same parts. A Float is identical to one with its bits, and NaN to NaN.
define internal i1 @identical(i64 %left, i64 %right) {
  %same = icmp eq i64 %left, %right
  br i1 %same, label %yes, label %distinct
distinct:
  %text = call i1 @is_string(i64 %left)
  br i1 %text, label %texts, label %not_text
texts:
  %same_text = call i1 @same_string(i64 %left, i64 %right)
  ret i1 %same_text
not_text:
  %number = call i1 @is_number(i64 %left)
  br i1 %number, label %numbers, label %no
numbers:
  %left_map = call ptr @map_of(i64 %left)
  %right_map = call ptr @map_of(i64 %right)
  %same_map = icmp eq ptr %left_map, %right_map
  br i1 %same_map, label %family, label %no
family:
  %is_float = icmp eq ptr %left_map, @float_map
  br i1 %is_float, label %floats, label %not_float
floats:
  %left_float = call double @float_in(i64 %left)
  %right_float = call double @float_in(i64 %right)
  %left_bits = bitcast double %left_float to i64
  %right_bits = bitcast double %right_float to i64
  %same_bits = icmp eq i64 %left_bits, %right_bits
  %left_is_nan = fcmp uno double %left_float, %left_float
  %right_is_nan = fcmp uno double %right_float, %right_float
  %both_nan = and i1 %left_is_nan, %right_is_nan
  %same_float = or i1 %same_bits, %both_nan
  ret i1 %same_float
not_float:
  %is_fraction = icmp eq ptr %left_map, @fraction_map
  %is_complex = icmp eq ptr %left_map, @complex_map
  %is_pair = or i1 %is_fraction, %is_complex
  br i1 %is_pair, label %pairs, label %other
pairs:
  %left_first = call i64 @first_part(i64 %left)
  %right_first = call i64 @first_part(i64 %right)
  %same_first = call i1 @identical(i64 %left_first, i64 %right_first)
  br i1 %same_first, label %seconds, label %no
seconds:
  %left_second = call i64 @second_part(i64 %left)
  %right_second = call i64 @second_part(i64 %right)
  %same_second = call i1 @identical(i64 %left_second, i64 %right_second)
  ret i1 %same_second
other:
  %same_number = call i1 @same_integer(i64 %left, i64 %right)
  ret i1 %same_number
yes:
  ret i1 true
no:
  ret i1 false
}

; Whether a number is equal to another value: their exact numbers are the same, whatever
; their families are.
define internal i1 @equal_numbers(i64 %left, i64 %right) {
  %numeric = call i1 @is_number(i64 %right)
  br i1 %numeric, label %numbers, label %different
numbers:
  %left_is_complex = call i1 @has_map(i64 %left, ptr @complex_map)
  %right_is_complex = call i1 @has_map(i64 %right, ptr @complex_map)
  %some_complex = or i1 %left_is_complex, %right_is_complex
  br i1 %some_complex, label %complex, label %real
complex:
  %left_real = call i64 @real_part(i64 %left)
  %right_real = call i64 @real_part(i64 %right)
  %same_real = call i1 @equal_numbers(i64 %left_real, i64 %right_real)
  br i1 %same_real, label %imaginary, label %different
imaginary:
  %left_imaginary = call i64 @imaginary_part(i64 %left)
  %right_imaginary = call i64 @imaginary_part(i64 %right)
  %same_imaginary = call i1 @equal_numbers(i64 %left_imaginary, i64 %right_imaginary)
  ret i1 %same_imaginary
real:
  %left_is_float = call i1 @has_map(i64 %left, ptr @float_map)
  %right_is_float = call i1 @has_map(i64 %right, ptr @float_map)
  %floats = and i1 %left_is_float, %right_is_float
  br i1 %floats, label %float, label %mixed
float:
  %left_float = call double @float_in(i64 %left)
  %right_float = call double @float_in(i64 %right)
  %same_float = fcmp oeq double %left_float, %right_float
  ret i1 %same_float
mixed:
  %left_exact = call i64 @exact(i64 %left)
  %right_exact = call i64 @exact(i64 %right)
  %left_special = icmp eq i64 %left_exact, 0
  %right_special = icmp eq i64 %right_exact, 0
  %special = or i1 %left_special, %right_special
  br i1 %special, label %different, label %compare
compare:
  %same = call i1 @identical(i64 %left_exact, i64 %right_exact)
  ret i1 %same
different:
  ret i1 false
}

; The String that says which Paths are equal to an object, or `null` when it does not
; delegate to `Path`. Fails, and answers 0, when it does without being one.
define internal i64 @path_key(i64 %word) {
  %place = call {i64, i64} @lookup(i64 %word, ptr @key_name)
  %owner = extractvalue {i64, i64} %place, 0
  %other = icmp eq i64 %owner, 0
  br i1 %other, label %none, label %found
none:
  ret i64 ptrtoint (ptr @null to i64)
found:
  %key = call i64 @own(i64 %word, ptr @key_name)
  %inherited = icmp eq i64 %key, 0
  %prototype = icmp eq i64 %key, ptrtoint (ptr @null to i64)
  %wrong = or i1 %inherited, %prototype
  br i1 %wrong, label %reject, label %path
path:
  ret i64 %key
reject:
  call void @fail(ptr @path_message)
  ret i64 0
}

; The answer of `==`, or 0 when it fails.
define internal i64 @equal(i64 %left, i64 %right) {
  %text = call i1 @is_string(i64 %left)
  br i1 %text, label %compare, label %other
other:
  %number = call i1 @is_number(i64 %left)
  br i1 %number, label %compare, label %chain
chain:
  ; What delegates to `Number` without being a number has no `==`.
  %word = phi i64 [ %left, %other ], [ %parent, %up ]
  %numeric = icmp eq i64 %word, ptrtoint (ptr @number to i64)
  br i1 %numeric, label %reject, label %up
reject:
  call void @fail(ptr @number_message)
  ret i64 0
up:
  %map = call ptr @map_of(i64 %word)
  %parent = load i64, ptr %map
  %root = icmp eq i64 %parent, 0
  br i1 %root, label %path, label %chain
path:
  %key = call i64 @path_key(i64 %left)
  %failed = icmp eq i64 %key, 0
  br i1 %failed, label %leave, label %compare
leave:
  ret i64 0
compare:
  %same = call i1 @same_key(i64 %left, i64 %right, ptr @table_map)
  %answer = select i1 %same, i64 ptrtoint (ptr @true to i64), i64 ptrtoint (ptr @false to i64)
  ret i64 %answer
}

; Whether two Strings, numbers or different Paths are equal. Any other values are different.
define internal i1 @same_value(i64 %left, i64 %right) {
  %text = call i1 @is_string(i64 %left)
  br i1 %text, label %texts, label %other
texts:
  %same_text = call i1 @same_string(i64 %left, i64 %right)
  ret i1 %same_text
other:
  %number = call i1 @is_number(i64 %left)
  br i1 %number, label %numbers, label %objects
numbers:
  %same_number = call i1 @equal_numbers(i64 %left, i64 %right)
  ret i1 %same_number
objects:
  %left_key = call i64 @own(i64 %left, ptr @key_name)
  %keyless = icmp eq i64 %left_key, 0
  br i1 %keyless, label %different, label %path
path:
  %right_key = call i64 @own(i64 %right, ptr @key_name)
  %none = icmp eq i64 %right_key, 0
  br i1 %none, label %different, label %compare
compare:
  %same = call i1 @same_string(i64 %left_key, i64 %right_key)
  ret i1 %same
different:
  ret i1 false
}

; The number of an Integer that is an object, for GMP.
define internal ptr @large_of(i64 %word) {
  %integer = inttoptr i64 %word to ptr
  %number = getelementptr %Integer, ptr %integer, i32 0, i32 1
  ret ptr %number
}

; The number of any Integer, for GMP. That of a word is created in `place`.
define internal ptr @operand(i64 %word, ptr %place) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %create, label %object
create:
  %value = ashr i64 %word, 1
  call void @__gmpz_init_set_si(ptr %place, i64 %value)
  ret ptr %place
object:
  %number = call ptr @large_of(i64 %word)
  ret ptr %number
}

; An Integer without number yet. `@integer_word` completes it.
define internal i64 @new_integer() {
  %integer = call ptr @allocate(i64 24)
  %word = ptrtoint ptr %integer to i64
  %number = call ptr @large_of(i64 %word)
  call void @__gmpz_init(ptr %number)
  ret i64 %word
}

; The only word of a new Integer: its number, or its object when it does not fit.
define internal i64 @integer_word(i64 %new) {
  %integer = inttoptr i64 %new to ptr
  %number = call ptr @large_of(i64 %new)
  %fits = call i32 @__gmpz_fits_slong_p(ptr %number)
  %is_big = icmp eq i32 %fits, 0
  br i1 %is_big, label %big, label %small
big:
  store ptr @big_integer_map, ptr %integer
  ret i64 %new
small:
  %value = call i64 @__gmpz_get_si(ptr %number)
  %pair = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %value, i64 %value)
  %twice = extractvalue {i64, i1} %pair, 0
  %overflow = extractvalue {i64, i1} %pair, 1
  br i1 %overflow, label %object, label %word
object:
  store ptr @small_integer_map, ptr %integer
  ret i64 %new
word:
  %answer = or i64 %twice, 1
  ret i64 %answer
}

; The result of a function of GMP with two Integers.
define internal i64 @calculate(ptr %function, i64 %left, i64 %right) {
  %left_place = alloca %Integer
  %right_place = alloca %Integer
  %first = call ptr @operand(i64 %left, ptr %left_place)
  %second = call ptr @operand(i64 %right, ptr %right_place)
  %new = call i64 @new_integer()
  %number = call ptr @large_of(i64 %new)
  call void %function(ptr %number, ptr %first, ptr %second)
  %answer = call i64 @integer_word(i64 %new)
  ret i64 %answer
}

; The same for a shift, whose count is in a word and is not negative.
define internal i64 @shift(ptr %function, i64 %word, i64 %count) {
  %place = alloca %Integer
  %bits = call i64 @number_of(i64 %count)
  %operand = call ptr @operand(i64 %word, ptr %place)
  %new = call i64 @new_integer()
  %number = call ptr @large_of(i64 %new)
  call void %function(ptr %number, ptr %operand, i64 %bits)
  %answer = call i64 @integer_word(i64 %new)
  ret i64 %answer
}

; An Integer that is less than 0, 0 or greater than 0, as the first one is to the second.
define internal i64 @compare(i64 %left, i64 %right) {
  %left_place = alloca %Integer
  %right_place = alloca %Integer
  %first = call ptr @operand(i64 %left, ptr %left_place)
  %second = call ptr @operand(i64 %right, ptr %right_place)
  %order = call i32 @__gmpz_cmp(ptr %first, ptr %second)
  %wide = sext i32 %order to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; How many bits an Integer that is not 0 has, without its sign.
define internal i64 @bit_count(i64 %word) {
  %place = alloca %Integer
  %number = call ptr @operand(i64 %word, ptr %place)
  %count = call i64 @__gmpz_sizeinbase(ptr %number, i32 2)
  %integer = call i64 @integer_of(i64 %count)
  ret i64 %integer
}

; A String with the decimal digits of an Integer.
define internal i64 @integer_text(i64 %word) {
  %place = alloca %Integer
  %number = call ptr @operand(i64 %word, ptr %place)
  %digits = call ptr @__gmpz_get_str(ptr null, i32 10, ptr %number)
  %size = call i64 @strlen(ptr %digits)
  %new = call ptr @new_string(i64 %size, i64 %size)
  %text = getelementptr %String, ptr %new, i32 1
  call void @llvm.memcpy.p0.p0.i64(ptr %text, ptr %digits, i64 %size, i1 false)
  %answer = ptrtoint ptr %new to i64
  ret i64 %answer
}

; The collector does not read a Float, because its map is a global.
define internal i64 @new_float(double %number) {
  %memory = call ptr @GC_malloc_atomic(i64 16)
  %float = call ptr @require_memory(ptr %memory)
  %place = getelementptr %Float, ptr %float, i32 0, i32 1
  store ptr @float_map, ptr %float
  store double %number, ptr %place
  %word = ptrtoint ptr %float to i64
  ret i64 %word
}

define internal double @float_in(i64 %word) {
  %float = inttoptr i64 %word to ptr
  %place = getelementptr %Float, ptr %float, i32 0, i32 1
  %number = load double, ptr %place
  ret double %number
}

; Whether a Float is neither an infinity nor NaN.
define internal i1 @is_finite(i64 %word) {
  %number = call double @float_in(i64 %word)
  %magnitude = call double @llvm.fabs.f64(double %number)
  %answer = fcmp olt double %magnitude, 0x7FF0000000000000
  ret i1 %answer
}

; The Float of an Integer in a word, rounded, by a power of 2.
define internal i64 @scale(i64 %word, i64 %exponent) {
  %integer = call i64 @number_of(i64 %word)
  %power = call i64 @number_of(i64 %exponent)
  %count = trunc i64 %power to i32
  %number = sitofp i64 %integer to double
  %scaled = call double @ldexp(double %number, i32 %count)
  %float = call i64 @new_float(double %scaled)
  ret i64 %float
}

; A Fraction or a Complex, as `map` says. Its parts are in the only form that they can have.
define internal i64 @new_pair(ptr %map, i64 %first, i64 %second) {
  %pair = call ptr @allocate(i64 24)
  %first_place = getelementptr %Pair, ptr %pair, i32 0, i32 1
  %second_place = getelementptr %Pair, ptr %pair, i32 0, i32 2
  store ptr %map, ptr %pair
  store i64 %first, ptr %first_place
  store i64 %second, ptr %second_place
  %word = ptrtoint ptr %pair to i64
  ret i64 %word
}

define internal i64 @first_part(i64 %word) {
  %pair = inttoptr i64 %word to ptr
  %place = getelementptr %Pair, ptr %pair, i32 0, i32 1
  %part = load i64, ptr %place
  ret i64 %part
}

define internal i64 @second_part(i64 %word) {
  %pair = inttoptr i64 %word to ptr
  %place = getelementptr %Pair, ptr %pair, i32 0, i32 2
  %part = load i64, ptr %place
  ret i64 %part
}

; The parts of any number. The imaginary one of a real number is the Integer 0.
define internal i64 @real_part(i64 %word) {
  %is_complex = call i1 @has_map(i64 %word, ptr @complex_map)
  br i1 %is_complex, label %complex, label %real
complex:
  %part = call i64 @first_part(i64 %word)
  ret i64 %part
real:
  ret i64 %word
}

define internal i64 @imaginary_part(i64 %word) {
  %is_complex = call i1 @has_map(i64 %word, ptr @complex_map)
  br i1 %is_complex, label %complex, label %real
complex:
  %part = call i64 @second_part(i64 %word)
  ret i64 %part
real:
  ret i64 1
}

; The Integer with a number of GMP.
define internal i64 @integer_from(ptr %source) {
  %new = call i64 @new_integer()
  %number = call ptr @large_of(i64 %new)
  call void @__gmpz_set(ptr %number, ptr %source)
  %word = call i64 @integer_word(i64 %new)
  ret i64 %word
}

; The Integer or the Fraction with the number of a Float, or 0 for an infinity and NaN. Any
; other real number is the answer itself.
define internal i64 @exact(i64 %word) {
  ; Two numbers of GMP: the numerator and the denominator.
  %rational = alloca [4 x i64]
  %is_float = call i1 @has_map(i64 %word, ptr @float_map)
  br i1 %is_float, label %float, label %itself
itself:
  ret i64 %word
float:
  %finite = call i1 @is_finite(i64 %word)
  br i1 %finite, label %convert, label %none
none:
  ret i64 0
convert:
  %number = call double @float_in(i64 %word)
  call void @__gmpq_init(ptr %rational)
  call void @__gmpq_set_d(ptr %rational, double %number)
  %numerator = call i64 @integer_from(ptr %rational)
  %place = getelementptr i64, ptr %rational, i64 2
  %denominator = call i64 @integer_from(ptr %place)
  ; The word of 1.
  %whole = icmp eq i64 %denominator, 3
  br i1 %whole, label %integer, label %fraction
integer:
  ret i64 %numerator
fraction:
  %answer = call i64 @new_pair(ptr @fraction_map, i64 %numerator, i64 %denominator)
  ret i64 %answer
}

; Creates the numbers that the program writes and need an object.
define internal void @create_numbers() {
start:
  %count = load i64, ptr @literal_count
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %store ]
  %ended = icmp eq i64 %index, %count
  br i1 %ended, label %done, label %create
create:
  %literal = getelementptr %Literal, ptr @literals, i64 %index
  %digits = load ptr, ptr %literal
  %radix_place = getelementptr %Literal, ptr %literal, i32 0, i32 1
  %radix = load i32, ptr %radix_place
  %is_float = icmp eq i32 %radix, 0
  br i1 %is_float, label %float, label %integer
float:
  %decimal = call double @strtod(ptr %digits, ptr null)
  %float_word = call i64 @new_float(double %decimal)
  br label %store
integer:
  %new = call i64 @new_integer()
  %number = call ptr @large_of(i64 %new)
  call i32 @__gmpz_set_str(ptr %number, ptr %digits, i32 %radix)
  %integer_word = call i64 @integer_word(i64 %new)
  br label %store
store:
  %word = phi i64 [ %float_word, %float ], [ %integer_word, %integer ]
  %place = getelementptr i64, ptr @numbers, i64 %index
  store i64 %word, ptr %place
  %next = add i64 %index, 1
  br label %loop
done:
  ret void
}

; Prints a String, which can have the scalar 0, and the end of the line.
define internal void @print_string(i64 %word) {
start:
  %string = inttoptr i64 %word to ptr
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %octets = load i64, ptr %octets_place
  %text = getelementptr %String, ptr %string, i32 1
  br label %loop
loop:
  %position = phi i64 [ 0, %start ], [ %next, %write ]
  %ended = icmp eq i64 %position, %octets
  br i1 %ended, label %end, label %write
write:
  %place = getelementptr i8, ptr %text, i64 %position
  %octet = load i8, ptr %place
  %character = zext i8 %octet to i32
  call i32 @putchar(i32 %character)
  %next = add i64 %position, 1
  br label %loop
end:
  call i32 @putchar(i32 10)
  ret void
}

; Gives a new object of the prelude a slot that no program can name.
define internal i64 @attach(i64 %word, i64 %value, ptr %name) {
  %step = alloca %Step
  store ptr null, ptr %step
  call i1 @create(ptr %step, i64 %word, ptr %name, i64 %value)
  ret i64 %word
}

; What `@attach` gave to the value itself, or null.
define internal i64 @attached(i64 %word) {
  %record = call i64 @own(i64 %word, ptr @record_name)
  %absent = icmp eq i64 %record, 0
  %answer = select i1 %absent, i64 ptrtoint (ptr @null to i64), i64 %record
  ret i64 %answer
}

; A fiber whose stack ends at `end`.
define internal ptr @add_fiber(ptr %end) {
  %fiber = call ptr @allocate(i64 40)
  %registers = call ptr @allocate(i64 968)
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %next = load ptr, ptr @fibers
  %top_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 1
  store ptr @value_map, ptr %fiber
  store ptr %end, ptr %top_place
  store ptr %end, ptr %end_place
  store ptr %registers, ptr %registers_place
  store ptr %next, ptr %next_place
  store ptr %fiber, ptr @fibers
  ret ptr %fiber
}

; The fiber that runs since the start of the program.
define internal i64 @main_fiber() {
  %base = alloca ptr
  call i32 @GC_get_stack_base(ptr %base)
  %end = load ptr, ptr %base
  %fiber = call ptr @add_fiber(ptr %end)
  store ptr %fiber, ptr @active
  %roots = call ptr @GC_get_push_other_roots()
  store ptr %roots, ptr @other_roots
  call void @GC_set_push_other_roots(ptr @push_stacks)
  %word = ptrtoint ptr %fiber to i64
  ret i64 %word
}

; Shows the collector the stacks of the fibers that do not run now. Their registers are in
; the memory that it reads.
define internal void @push_stacks() {
start:
  %first = load ptr, ptr @fibers
  %active = load ptr, ptr @active
  br label %loop
loop:
  %fiber = phi ptr [ %first, %start ], [ %next, %continue ]
  %ended = icmp eq ptr %fiber, null
  br i1 %ended, label %others, label %visit
visit:
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %next = load ptr, ptr %next_place
  %running = icmp eq ptr %fiber, %active
  br i1 %running, label %continue, label %push
push:
  %top_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 1
  %top = load ptr, ptr %top_place
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %end = load ptr, ptr %end_place
  call void @GC_push_all_eager(ptr %top, ptr %end)
  br label %continue
continue:
  br label %loop
others:
  %roots = load ptr, ptr @other_roots
  %none = icmp eq ptr %roots, null
  br i1 %none, label %done, label %call
call:
  call void %roots()
  br label %done
done:
  ret void
}

; A fiber with a stack of 8 MB, which runs `@work` of the prelude when it is switched to.
; Using more ends the process, because the first page cannot be used.
define internal i64 @new_fiber() {
  %stack = call ptr @mmap(ptr null, i64 8388608, i32 3, i32 34, i32 -1, i64 0)
  %failed = icmp eq ptr %stack, inttoptr (i64 -1 to ptr)
  br i1 %failed, label %full, label %create
full:
  call void @stop(ptr @memory_message)
  unreachable
create:
  call i32 @mprotect(ptr %stack, i64 4096, i32 0)
  %end = getelementptr i8, ptr %stack, i64 8388608
  %fiber = call ptr @add_fiber(ptr %end)
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  %registers = load ptr, ptr %registers_place
  call i32 @getcontext(ptr %registers) returns_twice
  %following_place = getelementptr %Registers, ptr %registers, i32 0, i32 1
  %stack_place = getelementptr %Registers, ptr %registers, i32 0, i32 2
  %size_place = getelementptr %Registers, ptr %registers, i32 0, i32 4
  store ptr null, ptr %following_place
  store ptr %stack, ptr %stack_place
  store i64 8388608, ptr %size_place
  call void (ptr, ptr, i32, ...) @makecontext(ptr %registers, ptr @work, i32 0)
  %word = ptrtoint ptr %fiber to i64
  ret i64 %word
}

; Continues the fiber `to`, and returns when something switches to `from` again.
define internal i64 @switch(i64 %from, i64 %to) noinline {
  %base = alloca ptr
  %old = inttoptr i64 %from to ptr
  %new = inttoptr i64 %to to ptr
  %top = call ptr @llvm.stacksave.p0()
  %top_place = getelementptr %Fiber, ptr %old, i32 0, i32 1
  store ptr %top, ptr %top_place
  store ptr %new, ptr @active
  %end_place = getelementptr %Fiber, ptr %new, i32 0, i32 2
  %end = load ptr, ptr %end_place
  store ptr %end, ptr %base
  call void @GC_set_stackbottom(ptr null, ptr %base)
  %old_place = getelementptr %Fiber, ptr %old, i32 0, i32 3
  %new_place = getelementptr %Fiber, ptr %new, i32 0, i32 3
  %old_registers = load ptr, ptr %old_place
  %new_registers = load ptr, ptr %new_place
  call i32 @swapcontext(ptr %old_registers, ptr %new_registers)
  ret i64 ptrtoint (ptr @null to i64)
}

; The functions from here to `@close_file` are the operations of the system. A text for them
; ends with the octet 0, and a failure answers -1.

define internal ptr @text_of(i64 %word) {
  %string = inttoptr i64 %word to ptr
  %text = getelementptr %String, ptr %string, i32 1
  ret ptr %text
}

define internal i64 @integer_of(i64 %number) {
  %twice = shl i64 %number, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
}

; A buffer with the octets of a text of the system.
define internal i64 @buffer_of(ptr %text) {
  %size = call i64 @strlen(ptr %text)
  %new = call ptr @new_string(i64 %size, i64 0)
  %new_text = getelementptr %String, ptr %new, i32 1
  call void @llvm.memcpy.p0.p0.i64(ptr %new_text, ptr %text, i64 %size, i1 false)
  %word = ptrtoint ptr %new to i64
  ret i64 %word
}

; How many arguments the process received, without the name of the program.
define internal i64 @argument_count() {
  %count = load i64, ptr @all_arguments
  %own = sub i64 %count, 1
  %some = icmp sgt i64 %own, 0
  %answer = select i1 %some, i64 %own, i64 0
  %integer = call i64 @integer_of(i64 %answer)
  ret i64 %integer
}

; A buffer with an argument of the process.
define internal i64 @argument(i64 %index) {
  %number = call i64 @number_of(i64 %index)
  %position = add i64 %number, 1
  %values = load ptr, ptr @argument_values
  %place = getelementptr ptr, ptr %values, i64 %position
  %text = load ptr, ptr %place
  %buffer = call i64 @buffer_of(ptr %text)
  ret i64 %buffer
}

; Chooses the status of the process when the program ends well.
define internal i64 @end_with(i64 %code) {
  %number = call i64 @number_of(i64 %code)
  %status = trunc i64 %number to i32
  store i32 %status, ptr @exit_status
  ret i64 ptrtoint (ptr @null to i64)
}

; A buffer with the path of an entry that exists, without links, or null.
define internal i64 @real_path(i64 %path) {
  %text = call ptr @text_of(i64 %path)
  %found = call ptr @realpath(ptr %text, ptr null)
  %absent = icmp eq ptr %found, null
  br i1 %absent, label %none, label %copy
copy:
  %buffer = call i64 @buffer_of(ptr %found)
  call void @free(ptr %found)
  ret i64 %buffer
none:
  ret i64 ptrtoint (ptr @null to i64)
}

; The size of what a link says, up to 1, or a failure for anything else.
define internal i64 @link_size(i64 %path) {
  %octet = alloca i8
  %text = call ptr @text_of(i64 %path)
  %size = call i64 @readlink(ptr %text, ptr %octet, i64 1)
  %integer = call i64 @integer_of(i64 %size)
  ret i64 %integer
}

; The number of a new open file. A new one gets the permissions that the process allows.
define internal i64 @open_file(i64 %path, i64 %options) {
  %text = call ptr @text_of(i64 %path)
  %number = call i64 @number_of(i64 %options)
  %flags = trunc i64 %number to i32
  %file = call i32 (ptr, i32, ...) @open(ptr %text, i32 %flags, i32 438)
  %wide = sext i32 %file to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; The kind of an open file, with its permissions.
define internal i64 @file_mode(i64 %file) {
  %state = alloca [144 x i8]
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %failed = call i32 @fstat(i32 %descriptor, ptr %state)
  %known = icmp eq i32 %failed, 0
  br i1 %known, label %answer, label %reject
answer:
  %place = getelementptr i8, ptr %state, i64 24
  %mode = load i32, ptr %place
  %wide = zext i32 %mode to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
reject:
  ret i64 -1
}

; Reads up to `size` octets into a buffer, and answers how many. There are none at the end.
define internal i64 @read_file(i64 %file, i64 %buffer, i64 %size) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %text = call ptr @text_of(i64 %buffer)
  %limit = call i64 @number_of(i64 %size)
  %count = call i64 @read(i32 %descriptor, ptr %text, i64 %limit)
  %integer = call i64 @integer_of(i64 %count)
  ret i64 %integer
}

; Writes the octets of a buffer from `first` to `last`, and answers how many it could.
define internal i64 @write_file(i64 %file, i64 %buffer, i64 %first, i64 %last) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %text = call ptr @text_of(i64 %buffer)
  %start = call i64 @number_of(i64 %first)
  %end = call i64 @number_of(i64 %last)
  %place = getelementptr i8, ptr %text, i64 %start
  %size = sub i64 %end, %start
  %count = call i64 @write(i32 %descriptor, ptr %place, i64 %size)
  %integer = call i64 @integer_of(i64 %count)
  ret i64 %integer
}

define internal i64 @close_file(i64 %file) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %failed = call i32 @close(i32 %descriptor)
  %wide = sext i32 %failed to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

define internal i64 @print(i64 %value) {
  %bit = and i64 %value, 1
  %integer = icmp ne i64 %bit, 0
  br i1 %integer, label %number, label %object
number:
  %n = call i64 @number_of(i64 %value)
  call i32 (ptr, ...) @printf(ptr @integer_format, i64 %n)
  br label %done
object:
  %is_text = call i1 @is_string(i64 %value)
  br i1 %is_text, label %text, label %not_text
text:
  call void @print_string(i64 %value)
  br label %done
not_text:
  %is_large = call i1 @is_integer(i64 %value)
  br i1 %is_large, label %large, label %not_large
large:
  %large_number = call ptr @large_of(i64 %value)
  %digits = call ptr @__gmpz_get_str(ptr null, i32 10, ptr %large_number)
  call i32 @puts(ptr %digits)
  br label %done
not_large:
  %is_number = call i1 @is_number(i64 %value)
  br i1 %is_number, label %other_number, label %not_number
other_number:
  %number_text = call i64 @spell(i64 %value)
  call void @print_string(i64 %number_text)
  br label %done
not_number:
  %is_null = icmp eq i64 %value, ptrtoint (ptr @null to i64)
  br i1 %is_null, label %null, label %not_null
not_null:
  %is_true = icmp eq i64 %value, ptrtoint (ptr @true to i64)
  br i1 %is_true, label %true, label %not_true
not_true:
  %is_false = icmp eq i64 %value, ptrtoint (ptr @false to i64)
  br i1 %is_false, label %false, label %other
null:
  call i32 @puts(ptr @null_text)
  br label %done
true:
  call i32 @puts(ptr @true_text)
  br label %done
false:
  call i32 @puts(ptr @false_text)
  br label %done
other:
  call void @fail(ptr @print_message)
  ret i64 0
done:
  ret i64 ptrtoint (ptr @null to i64)
}

; `@finish` of the prelude waits for the Tasks of the program. It receives its Error, or null.
define i32 @main(i32 %count, ptr %values) {
  %arguments = zext i32 %count to i64
  store i64 %arguments, ptr @all_arguments
  store ptr %values, ptr @argument_values
  call void @GC_init()
  ; Without a minimum, a program with few objects would collect after a few KB.
  call void @GC_set_min_bytes_allocd(i64 1048576)
  call void @__gmp_set_memory_functions(ptr @allocate, ptr @reallocate, ptr @release)
  call void @create_numbers()
  %ready = call i64 @import(ptr @module0)
  %answer = call i64 @import(ptr @module1)
  %finished = icmp ne i64 %answer, 0
  br i1 %finished, label %success, label %error
success:
  call i64 @finish(i64 ptrtoint (ptr @null to i64))
  %status = load i32, ptr @exit_status
  ret i32 %status
error:
  %carried = load i64, ptr @carried
  call i64 @finish(i64 %carried)
  %known = call i64 @own(i64 %carried, ptr @failure_step)
  %unknown = icmp eq i64 %known, 0
  %found = inttoptr i64 %known to ptr
  %failure = select i1 %unknown, ptr @signal_message, ptr %found
  call void @show(ptr %failure)
  ret i32 1
}
