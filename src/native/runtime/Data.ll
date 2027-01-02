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
; rest, and the prelude has the methods of the standard objects. This file has the types, the
; standard objects and the functions of the system. The compiler joins it with the others.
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
; are in the `given` of the fiber, until another function is called.
;
; In a program with named arguments, the word before the code of each function is the distance
; from the code to its parameters, or 0 when it accepts no names. Each parameter has its name
; and what it receives when it is absent, which is 0 when its default has to run. In a program
; that can send `parallel`, there are two words more before that one: the distance to its module,
; and that to the context of the copies of its Closures in other domains, where no variable
; exists, or 0 in the prelude.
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
; that no program can name, `@record_name`.
;
; A `%Domain` has what changes while the code runs, so two domains can run the same code
; without seeing each other: its epoch, and for each module its object and the places where
; its code remembers slots, which exist since the module starts there or a Closure of the module
; is copied to there. The code, the
; Strings, the numbers, and the objects of the prelude, which are frozen, are the same ones in
; every domain. Their maps cannot remember the maps that a domain makes from them: an odd
; `children` or `extended`, 2i+1, says that each domain has its own in the position i of its
; `maps`. `@domain` is that of the code that runs, and `@epoch` its epoch, which is in the domain
; only while another one runs.
;
; Each Task runs in a `%Fiber`, which has its own stack, and what belongs to the Task while it
; runs. `@active` is the one that runs. Each thread that runs Tasks has a `%Carrier`, with all
; its fibers that have a Task, so the collector reads the stacks of those that do not run now. A
; fiber never continues in another thread. The prelude chooses which one
; runs, and which stacks are used again. The context of a function with a `^` in its Closures
; has, after the word of `^`, the Task that runs the function, because `^` cannot return to another one.
;
; A function that is left answers 0 or false, after storing in the `destination` of the fiber
; who stops that, and in `carried` what it receives: for `^`, the context of the function that
; returns and its value, and for an Error, its handler in the prelude, or null, and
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
%Table = type { %Object, ptr, i64, i64, i64, ptr, i64 }
; object, entries, how many are used, how many are not removed, capacity, positions, how many
; comparisons of its keys run now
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
%Module = type { ptr, i64, i64 }
; code, position in the modules of a domain, size of its state there. The state has the object
; of the module, or 0, and then the places of its code. `Compiler.protos` defines `%Domain`:
; map, epoch, sites of `hash` and `==` of the keys, maps, states of the modules
%Parameter = type { i64, i64 }
; String with its name, what it receives when it is absent
%Fiber = type { ptr, ptr, ptr, ptr, ptr, ptr, ptr, i64, i64, i64, i64, ptr, ptr }
; map, the first word in use of its stack, the end of its stack, its registers, next fiber,
; previous fiber, domain, Task, nearest handler, destination, carried, given, labels
%Carrier = type { ptr, ptr, ptr, ptr, i64 }
; next carrier, its thread for the collector, the fiber that runs, its fibers, its record in the
; prelude
%Registers = type { i64, ptr, ptr, i64, i64, [928 x i8] }
; flags, what runs after it, stack, flags of the stack, size of the stack, and the others, which
; start with the 23 general ones

@object_map = internal global %Map { i64 0, i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@value_map = internal constant %Map { i64 ptrtoint (ptr @object to i64), i64 16, ptr null, ptr null, i64 0, ptr null, ptr null }
@empty_map = internal global %Map { i64 ptrtoint (ptr @object to i64), i64 0, ptr null, ptr null, i64 0, ptr null, ptr null }
@closure_map = internal global %Map { i64 ptrtoint (ptr @object to i64), i64 1, ptr null, ptr null, i64 0, ptr null, ptr inttoptr (i64 1 to ptr) }
@array_map = internal global %Map { i64 ptrtoint (ptr @array to i64), i64 6, ptr null, ptr null, i64 0, ptr null, ptr inttoptr (i64 3 to ptr) }
@frozen_array_map = internal constant %Map { i64 ptrtoint (ptr @array to i64), i64 22, ptr null, ptr null, i64 0, ptr null, ptr null }
@table_map = internal global %Map { i64 ptrtoint (ptr @table to i64), i64 4, ptr null, ptr null, i64 0, ptr null, ptr inttoptr (i64 5 to ptr) }
@identity_table_map = internal global %Map { i64 ptrtoint (ptr @identity_table to i64), i64 2, ptr null, ptr null, i64 0, ptr null, ptr inttoptr (i64 7 to ptr) }
@bytes_map = internal global %Map { i64 ptrtoint (ptr @bytes to i64), i64 8, ptr null, ptr null, i64 0, ptr null, ptr inttoptr (i64 9 to ptr) }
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
@line_too_long = internal global %Object { ptr @io_error_map, ptr null, i64 0, ptr null }
@cancelled = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@future_resolution_cycle = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@non_parallel_value = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@non_transferable_value = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@request_outcome_uncertain = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@deadline_exceeded = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@foreign_error = internal global %Object { ptr @error_map, ptr null, i64 0, ptr null }
@io_capacity_exhausted = internal global %Object { ptr @io_error_map, ptr null, i64 0, ptr null }
@future = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@actor = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@path = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@process = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@text_reader = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@text_writer = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@network = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@importer = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@any = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@capture = internal global %Object { ptr @empty_map, ptr null, i64 0, ptr null }
@signaler = internal global i64 0
@failer = internal global i64 0
@worker = internal global i64 0
@finisher = internal global i64 0
@speller = internal global i64 0
@seeker = internal global i64 0
@carrying = internal global i64 0
; All of them, the last one first. `@carrier` is that of this thread.
@carriers = internal global ptr null
@carrier = internal thread_local(localexec) global ptr null
; What the prelude locks to use what several threads change.
@mutex = internal global { [4 x i32], i32, [5 x i32] } { [4 x i32] zeroinitializer, i32 3, [5 x i32] zeroinitializer }, align 8
; How many threads are changing their fibers now, and whether the collector waits for them.
@changing = internal global i32 0
@collecting = internal global i32 0
@active = internal thread_local(localexec) global ptr null
@domain = internal thread_local(localexec) global ptr null
@epoch = internal thread_local(localexec) global i64 0
@other_roots = internal global ptr null
@all_arguments = internal global i64 0
@argument_values = internal global ptr null
@environ = external global ptr
@exit_status = internal global i32 0
@record_name = internal constant i64 0
@closed_name = internal constant i64 2
@failure_name = internal constant i64 4
@integer_format = private constant [5 x i8] c"%ld\0A\00"
@null_text = private constant [5 x i8] c"null\00"
@true_text = private constant [5 x i8] c"true\00"
@false_text = private constant [6 x i8] c"false\00"
@fixed_message = private constant { %Failure, [33 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [33 x i8] c"this value cannot have new slots\00" }
@frozen_message = private constant { %Failure, [30 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [30 x i8] c"a frozen object cannot change\00" }
@array_message = private constant { %Failure, [22 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [22 x i8] c"an Array was expected\00" }
@table_message = private constant { %Failure, [19 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [19 x i8] c"a Map was expected\00" }
@key_message = private constant { %Failure, [29 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [29 x i8] c"the Map already has this key\00" }
@comparing_message = private constant { %Failure, [44 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [44 x i8] c"a Map cannot change while it compares a key\00" }
@full_message = private constant { %Failure, [34 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [34 x i8] c"a closed Map cannot have new keys\00" }
@string_message = private constant { %Failure, [22 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [22 x i8] c"a String was expected\00" }
@join_message = private constant { %Failure, [41 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [41 x i8] c"two Numbers or two Strings were expected\00" }
@exists_message = private constant { %Failure, [24 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [24 x i8] c"the slot already exists\00" }
@module_message = private constant { %Failure, [57 x i8] } { %Failure { i64 0 }, [57 x i8] c"new slots of a module from outside are not supported yet\00" }
@compose_message = private constant { %Failure, [42 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [42 x i8] c"only an object with slots can be composed\00" }
@memory_message = private constant { %Failure, [18 x i8] } { %Failure { i64 0 }, [18 x i8] c"no memory is left\00" }
@stack_message = private constant { %Failure, [27 x i8] } { %Failure { i64 0 }, [27 x i8] c"the stack of a Task failed\00" }
@signal_file_message = private constant { %Failure, [33 x i8] } { %Failure { i64 0 }, [33 x i8] c"no file is left to wake a thread\00" }
@value_message = private constant { %Failure, [28 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [28 x i8] c"this value cannot be called\00" }
@method_message = private constant { %Failure, [48 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [48 x i8] c"only a slot with a Closure can answer a message\00" }
@large_message = private constant { %Failure, [41 x i8] } { %Failure { i64 0 }, [41 x i8] c"an Integer of up to 63 bits was expected\00" }
@return_message = private constant { %Failure, [46 x i8] } { %Failure { i64 ptrtoint (ptr @invalid_return to i64) }, [46 x i8] c"the function that this returns from has ended\00" }
@signal_message = private constant { %Failure, [40 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [40 x i8] c"nothing handled an Error of the program\00" }
@bytes_message = private constant { %Failure, [21 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [21 x i8] c"a Bytes was expected\00" }
@names_message = private constant { %Failure, [46 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [46 x i8] c"this function does not accept named arguments\00" }
@label_message = private constant { %Failure, [41 x i8] } { %Failure { i64 ptrtoint (ptr @error to i64) }, [41 x i8] c"a named argument has no parameter for it\00" }
@forwarding = private constant i64 0
; What `sigaction` receives to ignore a signal.
@ignored = private constant { i64, [144 x i8] } { i64 1, [144 x i8] zeroinitializer }
@failure_format =private constant [11 x i8] c"Error: %s\0A\00"
!0 = !{!"branch_weights", i32 100000, i32 1}

declare {i64, i1} @llvm.sadd.with.overflow.i64(i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64(i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64(i64, i64)
declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64(ptr, i8, i64, i1)
declare i32 @printf(ptr, ...)
declare i32 @puts(ptr)
declare i32 @putchar_unlocked(i32)
@stdout = external global ptr
declare void @flockfile(ptr)
declare void @funlockfile(ptr)
declare i32 @memcmp(ptr, ptr, i64)
declare i32 @dprintf(i32, ptr, ...)
declare void @exit(i32)
declare void @GC_init()
declare void @GC_set_min_bytes_allocd(i64)
declare void @GC_set_free_space_divisor(i64)
declare ptr @GC_malloc(i64)
declare ptr @GC_malloc_atomic(i64)
declare ptr @GC_realloc(ptr, i64)
declare void @GC_free(ptr)
declare ptr @GC_get_my_stackbottom(ptr)
declare void @GC_set_start_callback(ptr)
declare i32 @GC_pthread_create(ptr, ptr, ptr, ptr)
declare i32 @GC_pthread_detach(i64)
declare void @GC_set_stackbottom(ptr, ptr)
declare ptr @GC_get_push_other_roots()
declare void @GC_set_push_other_roots(ptr)
declare void @GC_push_all_eager(ptr, ptr)
declare void @llvm.x86.sse2.pause()
declare i32 @pthread_mutex_lock(ptr)
declare i32 @pthread_mutex_unlock(ptr)
declare i32 @sched_yield()
declare i32 @sched_getaffinity(i32, i64, ptr)
declare i32 @__sched_cpucount(i64, ptr)
declare i32 @eventfd(i32, i32)
; What only the derivations of passwords use, and the function of libargon2.
declare ptr @malloc(i64)
declare i32 @pthread_create(ptr, ptr, ptr, ptr)
declare i32 @pthread_detach(i64)
declare i32 @argon2id_hash_raw(i32, i32, i32, ptr, i64, ptr, i64, ptr, i64)
declare ptr @llvm.stacksave.p0()
declare i32 @getcontext(ptr) returns_twice
declare void @makecontext(ptr, ptr, i32, ...)
declare i32 @swapcontext(ptr, ptr)
declare ptr @mmap(ptr, i64, i32, i32, i32, i64)
declare i32 @mprotect(ptr, i64, i32)
declare i32 @munmap(ptr, i64)
declare i64 @strlen(ptr)
declare void @free(ptr)
declare ptr @realpath(ptr, ptr)
declare i64 @readlink(ptr, ptr, i64)
declare i32 @open(ptr, i32, ...)
declare ptr @__errno_location()
declare i32 @fstatat(i32, ptr, ptr, i32)
declare i64 @getdents64(i32, ptr, i64)
declare i32 @mkdir(ptr, i32)
declare i32 @remove(ptr)
declare i32 @rename(ptr, ptr)
declare i32 @fchmod(i32, i32)
declare i64 @lseek(i32, i64, i32)
declare i32 @ftruncate(i32, i64)
declare i64 @read(i32, ptr, i64)
declare i64 @write(i32, ptr, i64)
declare i32 @close(i32)
declare i32 @poll(ptr, i64, i32)
declare i32 @clock_gettime(i32, ptr)
declare i64 @getrandom(ptr, i64, i32)
declare i32 @fflush(ptr)
declare i32 @sigaction(i32, ptr, ptr)
declare i32 @pipe2(ptr, i32)
declare i32 @fcntl(i32, i32, ...)
declare i32 @posix_spawn(ptr, ptr, ptr, ptr, ptr, ptr)
declare i32 @posix_spawn_file_actions_init(ptr)
declare i32 @posix_spawn_file_actions_adddup2(ptr, i32, i32)
declare i32 @posix_spawn_file_actions_addclosefrom_np(ptr, i32)
declare i32 @posix_spawn_file_actions_addchdir_np(ptr, ptr)
declare i32 @posix_spawn_file_actions_destroy(ptr)
declare i32 @posix_spawnattr_init(ptr)
declare i32 @posix_spawnattr_setsigdefault(ptr, ptr)
declare i32 @posix_spawnattr_setsigmask(ptr, ptr)
declare i32 @posix_spawnattr_setflags(ptr, i16 signext)
declare i32 @posix_spawnattr_destroy(ptr)
declare i32 @sigemptyset(ptr)
declare i32 @sigaddset(ptr, i32)
declare i64 @syscall(i64, ...)
declare i32 @waitid(i32, i32, ptr, i32)
declare i32 @kill(i32, i32)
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
