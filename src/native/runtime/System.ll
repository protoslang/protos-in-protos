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
; `print`, Tasks, files, and the start of the program.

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

; A domain where nothing has run. The code of the prelude can run in every one.
define internal ptr @new_domain() {
  %end = getelementptr %Domain, ptr null, i32 1
  %size = ptrtoint ptr %end to i64
  %domain = call ptr @allocate(i64 %size)
  store ptr @value_map, ptr %domain
  call ptr @state_of(ptr %domain, ptr @module0)
  ret ptr %domain
}

; Changes the domain of the code that runs.
define internal void @enter(ptr %domain) {
  %old = load ptr, ptr @domain
  %same = icmp eq ptr %old, %domain
  br i1 %same, label %done, label %change
change:
  %epoch = load i64, ptr @epoch
  %old_place = getelementptr %Domain, ptr %old, i32 0, i32 1
  %new_place = getelementptr %Domain, ptr %domain, i32 0, i32 1
  %next = load i64, ptr %new_place
  store i64 %epoch, ptr %old_place
  store i64 %next, ptr @epoch
  store ptr %domain, ptr @domain
  br label %done
done:
  ret void
}

; A fiber whose stack ends at `end`.
define internal ptr @add_fiber(ptr %end) {
  %fiber = call ptr @allocate(i64 104)
  %registers = call ptr @allocate(i64 968)
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  store ptr @value_map, ptr %fiber
  store ptr %end, ptr %end_place
  store ptr %registers, ptr %registers_place
  ret ptr %fiber
}

; Gives a fiber a Task, and its stack to the collector.
define internal void @register(ptr %fiber, ptr %domain, i64 %task) {
  %top_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 1
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %domain_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 6
  %task_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 7
  %handler_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 8
  %end = load ptr, ptr %end_place
  %next = load ptr, ptr @fibers
  store ptr %end, ptr %top_place
  store ptr %next, ptr %next_place
  store ptr %domain, ptr %domain_place
  store i64 %task, ptr %task_place
  store i64 ptrtoint (ptr @null to i64), ptr %handler_place
  store ptr %fiber, ptr @fibers
  %alone = icmp eq ptr %next, null
  br i1 %alone, label %done, label %join
join:
  %previous_place = getelementptr %Fiber, ptr %next, i32 0, i32 5
  store ptr %fiber, ptr %previous_place
  br label %done
done:
  ret void
}

; Takes the stack of a fiber that does not run, and whose Task ended, from the collector.
; Nothing that the Task used stays reachable from the fiber.
define internal i64 @retire_fiber(i64 %word) {
  %fiber = inttoptr i64 %word to ptr
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %previous_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 5
  %registers = load ptr, ptr %registers_place
  %next = load ptr, ptr %next_place
  %previous = load ptr, ptr %previous_place
  %is_first = icmp eq ptr %previous, null
  %following_place = getelementptr %Fiber, ptr %previous, i32 0, i32 4
  %place = select i1 %is_first, ptr @fibers, ptr %following_place
  store ptr %next, ptr %place
  %is_last = icmp eq ptr %next, null
  br i1 %is_last, label %clear, label %join
join:
  %back_place = getelementptr %Fiber, ptr %next, i32 0, i32 5
  store ptr %previous, ptr %back_place
  br label %clear
clear:
  ; From its next fiber to the end.
  call void @llvm.memset.p0.i64(ptr %next_place, i8 0, i64 72, i1 false)
  ; The general registers, the only ones that can have an object. The others are kept for the
  ; next Task of the fiber.
  %general = getelementptr %Registers, ptr %registers, i32 0, i32 5
  call void @llvm.memset.p0.i64(ptr %general, i8 0, i64 184, i1 false)
  ret i64 ptrtoint (ptr @null to i64)
}

; The fiber that runs since the start of the program.
define internal void @start_main_fiber() {
  %base = alloca ptr
  call i32 @GC_get_stack_base(ptr %base)
  %end = load ptr, ptr %base
  %domain = call ptr @new_domain()
  %fiber = call ptr @add_fiber(ptr %end)
  call void @register(ptr %fiber, ptr %domain, i64 ptrtoint (ptr @null to i64))
  store ptr %fiber, ptr @active
  store ptr %domain, ptr @domain
  %roots = call ptr @GC_get_push_other_roots()
  store ptr %roots, ptr @other_roots
  call void @GC_set_push_other_roots(ptr @push_stacks)
  ret void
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

; A fiber with a stack of 8 MB. Using more ends the process, because the first page cannot be
; used.
define internal i64 @new_fiber() {
  %stack = call ptr @mmap(ptr null, i64 8388608, i32 3, i32 34, i32 -1, i64 0)
  %failed = icmp eq ptr %stack, inttoptr (i64 -1 to ptr)
  br i1 %failed, label %full, label %protect
protect:
  %refused = call i32 @mprotect(ptr %stack, i64 4096, i32 0)
  %protected = icmp eq i32 %refused, 0
  br i1 %protected, label %create, label %full
full:
  call void @stop(ptr @memory_message)
  unreachable
create:
  %end = getelementptr i8, ptr %stack, i64 8388608
  %fiber = call ptr @add_fiber(ptr %end)
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  %registers = load ptr, ptr %registers_place
  %rejected = call i32 @getcontext(ptr %registers) returns_twice
  %known = icmp eq i32 %rejected, 0
  br i1 %known, label %answer, label %failure
answer:
  %word = ptrtoint ptr %fiber to i64
  ret i64 %word
failure:
  call void @stop(ptr @stack_message)
  unreachable
}

; Returns the stack of a retired fiber to the system.
define internal i64 @free_stack(i64 %word) {
  %fiber = inttoptr i64 %word to ptr
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %end = load ptr, ptr %end_place
  %stack = getelementptr i8, ptr %end, i64 -8388608
  %refused = call i32 @munmap(ptr %stack, i64 8388608)
  %freed = icmp eq i32 %refused, 0
  br i1 %freed, label %done, label %failed
done:
  ret i64 ptrtoint (ptr @null to i64)
failed:
  call void @stop(ptr @stack_message)
  unreachable
}

; Prepares a fiber without a Task to run this one, with `@work` of the prelude, when it is
; switched to.
define internal i64 @start_fiber(i64 %word, i64 %domain_word, i64 %task) {
  %fiber = inttoptr i64 %word to ptr
  %domain = inttoptr i64 %domain_word to ptr
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  %end = load ptr, ptr %end_place
  %registers = load ptr, ptr %registers_place
  %stack = getelementptr i8, ptr %end, i64 -8388608
  %following_place = getelementptr %Registers, ptr %registers, i32 0, i32 1
  %stack_place = getelementptr %Registers, ptr %registers, i32 0, i32 2
  %size_place = getelementptr %Registers, ptr %registers, i32 0, i32 4
  store ptr null, ptr %following_place
  store ptr %stack, ptr %stack_place
  store i64 8388608, ptr %size_place
  call void (ptr, ptr, i32, ...) @makecontext(ptr %registers, ptr @work, i32 0)
  call void @register(ptr %fiber, ptr %domain, i64 %task)
  ret i64 ptrtoint (ptr @null to i64)
}

; Continues the fiber `to`, and returns when something switches to this one again.
define internal i64 @switch(i64 %to) noinline {
  %base = alloca ptr
  %old = load ptr, ptr @active
  %new = inttoptr i64 %to to ptr
  %top = call ptr @llvm.stacksave.p0()
  %top_place = getelementptr %Fiber, ptr %old, i32 0, i32 1
  store ptr %top, ptr %top_place
  %domain_place = getelementptr %Fiber, ptr %new, i32 0, i32 6
  %domain = load ptr, ptr %domain_place
  store ptr %new, ptr @active
  call void @enter(ptr %domain)
  %end_place = getelementptr %Fiber, ptr %new, i32 0, i32 2
  %end = load ptr, ptr %end_place
  store ptr %end, ptr %base
  call void @GC_set_stackbottom(ptr null, ptr %base)
  %old_place = getelementptr %Fiber, ptr %old, i32 0, i32 3
  %new_place = getelementptr %Fiber, ptr %new, i32 0, i32 3
  %old_registers = load ptr, ptr %old_place
  %new_registers = load ptr, ptr %new_place
  %refused = call i32 @swapcontext(ptr %old_registers, ptr %new_registers)
  %switched = icmp eq i32 %refused, 0
  br i1 %switched, label %done, label %failed
done:
  ret i64 ptrtoint (ptr @null to i64)
failed:
  call void @stop(ptr @stack_message)
  unreachable
}

; The functions from here to `@flush_printed` are the operations of the system. A text for them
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

; Waits up to `time` milliseconds, or without a limit when it is negative, until one of the
; open files in a buffer is ready. Each one has 8 octets there, as `poll` describes.
define internal i64 @poll_files(i64 %buffer, i64 %time) {
  %text = call ptr @text_of(i64 %buffer)
  %octets = call i64 @octets(i64 %buffer)
  %size = call i64 @number_of(i64 %octets)
  %count = udiv i64 %size, 8
  %number = call i64 @number_of(i64 %time)
  %limit = trunc i64 %number to i32
  %ready = call i32 @poll(ptr %text, i64 %count, i32 %limit)
  %wide = sext i32 %ready to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; Writes what `print` has kept, so that what is written directly comes after it.
define internal i64 @flush_printed() {
  call i32 @fflush(ptr null)
  ret i64 ptrtoint (ptr @null to i64)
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
  ; Writing to a pipe that nothing reads fails, instead of ending the process with SIGPIPE.
  call i32 @sigaction(i32 13, ptr @ignored, ptr null)
  call void @start_main_fiber()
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
  %fiber = load ptr, ptr @active
  %carried_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 10
  %carried = load i64, ptr %carried_place
  call i64 @finish(i64 %carried)
  %known = call i64 @own(i64 %carried, ptr @failure_name)
  %unknown = icmp eq i64 %known, 0
  %found = inttoptr i64 %known to ptr
  %failure = select i1 %unknown, ptr @signal_message, ptr %found
  call void @show(ptr %failure)
  ret i32 1
}
