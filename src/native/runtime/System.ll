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

; Prints a String, which can have the scalar 0, and the end of the line. No other thread prints
; inside the line.
define internal void @print_string(i64 %word) {
start:
  %string = inttoptr i64 %word to ptr
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %octets = load i64, ptr %octets_place
  %text = getelementptr %String, ptr %string, i32 1
  %output = load ptr, ptr @stdout
  call void @flockfile(ptr %output)
  br label %loop
loop:
  %position = phi i64 [ 0, %start ], [ %next, %write ]
  %ended = icmp eq i64 %position, %octets
  br i1 %ended, label %end, label %write
write:
  %place = getelementptr i8, ptr %text, i64 %position
  %octet = load i8, ptr %place
  %character = zext i8 %octet to i32
  call i32 @putchar_unlocked(i32 %character)
  %next = add i64 %position, 1
  br label %loop
end:
  call i32 @putchar_unlocked(i32 10)
  call void @funlockfile(ptr %output)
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

; The collector cannot start between these two, because the stacks of this thread change.
define internal void @begin_change() {
start:
  br label %wait
wait:
  %collecting = load atomic i32, ptr @collecting monotonic, align 4
  %free = icmp eq i32 %collecting, 0
  br i1 %free, label %enter, label %pause
pause:
  call void @llvm.x86.sse2.pause()
  br label %wait
enter:
  call i32 @add_changing(i32 1)
  %late = load atomic i32, ptr @collecting seq_cst, align 4
  %entered = icmp eq i32 %late, 0
  br i1 %entered, label %done, label %return
return:
  call i32 @add_changing(i32 -1)
  br label %wait
done:
  ret void
}

define internal i32 @add_changing(i32 %difference) alwaysinline {
  %old = atomicrmw add ptr @changing, i32 %difference seq_cst
  ret i32 %old
}

define internal void @end_change() {
  call i32 @add_changing(i32 -1)
  ret void
}

; The collector calls this before it stops the other threads.
define internal void @begin_collection() {
start:
  store atomic i32 1, ptr @collecting seq_cst, align 4
  br label %wait
wait:
  %changing = load atomic i32, ptr @changing seq_cst, align 4
  %free = icmp eq i32 %changing, 0
  br i1 %free, label %done, label %pause
pause:
  call void @llvm.x86.sse2.pause()
  br label %wait
done:
  ret void
}

; Gives a fiber a Task, and its stack to the collector.
define internal void @register(ptr %fiber, ptr %domain, i64 %task) {
  %carrier = load ptr, ptr @carrier
  %fibers = getelementptr %Carrier, ptr %carrier, i32 0, i32 3
  %top_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 1
  %end_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 2
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %domain_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 6
  %task_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 7
  %handler_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 8
  %end = load ptr, ptr %end_place
  %next = load ptr, ptr %fibers
  call void @begin_change()
  store ptr %end, ptr %top_place
  store ptr %next, ptr %next_place
  store ptr %domain, ptr %domain_place
  store i64 %task, ptr %task_place
  store i64 ptrtoint (ptr @null to i64), ptr %handler_place
  store ptr %fiber, ptr %fibers
  %alone = icmp eq ptr %next, null
  br i1 %alone, label %done, label %join
join:
  %previous_place = getelementptr %Fiber, ptr %next, i32 0, i32 5
  store ptr %fiber, ptr %previous_place
  br label %done
done:
  call void @end_change()
  ret void
}

; Takes the stack of a fiber that does not run, and whose Task ended, from the collector.
; Nothing that the Task used stays reachable from the fiber.
define internal i64 @retire_fiber(i64 %word) {
  %fiber = inttoptr i64 %word to ptr
  %registers_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 3
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %previous_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 5
  %carrier = load ptr, ptr @carrier
  %fibers = getelementptr %Carrier, ptr %carrier, i32 0, i32 3
  %registers = load ptr, ptr %registers_place
  call void @begin_change()
  %next = load ptr, ptr %next_place
  %previous = load ptr, ptr %previous_place
  %is_first = icmp eq ptr %previous, null
  %following_place = getelementptr %Fiber, ptr %previous, i32 0, i32 4
  %place = select i1 %is_first, ptr %fibers, ptr %following_place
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
  call void @end_change()
  ret i64 ptrtoint (ptr @null to i64)
}

; Makes the thread that runs this a carrier, with a fiber for the stack that it has.
define internal void @add_carrier(i64 %record) {
  %base = alloca ptr
  %thread = call ptr @GC_get_my_stackbottom(ptr %base)
  %end = load ptr, ptr %base
  %domain = call ptr @new_domain()
  %fiber = call ptr @add_fiber(ptr %end)
  %carrier = call ptr @allocate(i64 40)
  %thread_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 1
  %active_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 2
  %record_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 4
  store ptr %thread, ptr %thread_place
  store ptr %fiber, ptr %active_place
  store i64 %record, ptr %record_place
  store ptr %carrier, ptr @carrier
  store ptr %fiber, ptr @active
  store ptr %domain, ptr @domain
  call i64 @lock()
  call void @begin_change()
  %next = load ptr, ptr @carriers
  store ptr %next, ptr %carrier
  store ptr %carrier, ptr @carriers
  call void @end_change()
  call i64 @unlock()
  call void @register(ptr %fiber, ptr %domain, i64 ptrtoint (ptr @null to i64))
  ret void
}

; The first carrier, which runs the program.
define internal void @start_main_carrier() {
  call void @add_carrier(i64 ptrtoint (ptr @null to i64))
  %roots = call ptr @GC_get_push_other_roots()
  store ptr %roots, ptr @other_roots
  call void @GC_set_push_other_roots(ptr @push_stacks)
  call void @GC_set_start_callback(ptr @begin_collection)
  ret void
}

; What the thread of another carrier runs, with `@carry` of the prelude, which only a failure of
; the prelude ends.
define internal ptr @run_carrier(ptr %record) {
  %word = ptrtoint ptr %record to i64
  call void @add_carrier(i64 %word)
  call i64 @carry()
  call void @show_failure()
  call void @exit(i32 1)
  unreachable
}

; Starts a thread for a record of the prelude, and answers whether the system could.
define internal i64 @start_carrier(i64 %word) {
  %thread_place = alloca i64
  %record = inttoptr i64 %word to ptr
  %refused = call i32 @GC_pthread_create(ptr %thread_place, ptr null, ptr @run_carrier, ptr %record)
  %started = icmp eq i32 %refused, 0
  br i1 %started, label %detach, label %failed
detach:
  %thread = load i64, ptr %thread_place
  call i32 @GC_pthread_detach(i64 %thread)
  ret i64 ptrtoint (ptr @true to i64)
failed:
  ret i64 ptrtoint (ptr @false to i64)
}

define internal i64 @lock() {
  call i32 @pthread_mutex_lock(ptr @mutex)
  ret i64 ptrtoint (ptr @null to i64)
}

define internal i64 @unlock() {
  call i32 @pthread_mutex_unlock(ptr @mutex)
  ret i64 ptrtoint (ptr @null to i64)
}

; Lets the other threads of this processor run first.
define internal i64 @yield() {
  call i32 @sched_yield()
  ret i64 ptrtoint (ptr @null to i64)
}

; How many processors can run the threads of this process.
define internal i64 @processors() {
  %set = alloca [128 x i8]
  call void @llvm.memset.p0.i64(ptr %set, i8 0, i64 128, i1 false)
  call i32 @sched_getaffinity(i32 0, i64 128, ptr %set)
  %count = call i32 @__sched_cpucount(i64 128, ptr %set)
  %wide = sext i32 %count to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; The number of an open file that can be read after something writes 8 octets in it. It never
; waits, and a program that takes the place of this one does not have it.
define internal i64 @new_signal() {
  %file = call i32 @eventfd(i32 0, i32 526336)
  %failed = icmp slt i32 %file, 0
  br i1 %failed, label %full, label %answer
full:
  call void @stop(ptr @signal_file_message)
  unreachable
answer:
  %wide = sext i32 %file to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; The same, but a failure answers a negative number.
define internal i64 @open_signal() {
  %file = call i32 @eventfd(i32 0, i32 526336)
  %wide = sext i32 %file to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; The derivations of Argon2id, only in the programs that use passwords. Each one runs in a thread
; that the collector does not know, with a record from `malloc`: the file of its signal, the
; result of argon2, the size of the password, 16 octets of salt, 32 of hash, and the password.
; The thread uses no memory of the collector, no thread-local variable of the runtime and no
; function of the prelude. Writing to the eventfd and reading it in the other thread order the
; memory: what the derivation wrote in the record is seen after the read, and the derivation
; does not use the record after the write.
define internal ptr @run_derivation(ptr %record) {
  %one = alloca i64
  %result_place = getelementptr i8, ptr %record, i64 8
  %size_place = getelementptr i8, ptr %record, i64 16
  %salt = getelementptr i8, ptr %record, i64 24
  %hash = getelementptr i8, ptr %record, i64 40
  %password = getelementptr i8, ptr %record, i64 72
  %size = load i64, ptr %size_place
  ; 3 passes over 65536 KiB in 4 lanes.
  %code = call i32 @argon2id_hash_raw(i32 3, i32 65536, i32 4, ptr %password, i64 %size, ptr %salt, i64 16, ptr %hash, i64 32)
  %wide = sext i32 %code to i64
  store i64 %wide, ptr %result_place
  ; Volatile, so that the optimizer keeps it.
  call void @llvm.memset.p0.i64(ptr %password, i8 0, i64 %size, i1 true)
  %file_wide = load i64, ptr %record
  %file = trunc i64 %file_wide to i32
  store i64 1, ptr %one
  call i64 @write(i32 %file, ptr %one, i64 8)
  ret ptr null
}

; Copies the password and the salt, and starts a derivation that writes to `signal` when it has
; ended. Answers the address of its record, or 0 when it cannot start.
define internal i64 @start_derivation(i64 %password, i64 %size, i64 %salt, i64 %signal) {
start:
  %thread_place = alloca i64
  %octets = call i64 @number_of(i64 %size)
  %total = add i64 %octets, 72
  %record = call ptr @malloc(i64 %total)
  %absent = icmp eq ptr %record, null
  br i1 %absent, label %failed, label %copy
copy:
  %file = call i64 @number_of(i64 %signal)
  store i64 %file, ptr %record
  %size_place = getelementptr i8, ptr %record, i64 16
  store i64 %octets, ptr %size_place
  %salt_text = call ptr @text_of(i64 %salt)
  %salt_place = getelementptr i8, ptr %record, i64 24
  call void @llvm.memcpy.p0.p0.i64(ptr %salt_place, ptr %salt_text, i64 16, i1 false)
  %password_text = call ptr @text_of(i64 %password)
  %password_place = getelementptr i8, ptr %record, i64 72
  call void @llvm.memcpy.p0.p0.i64(ptr %password_place, ptr %password_text, i64 %octets, i1 false)
  %refused = call i32 @pthread_create(ptr %thread_place, ptr null, ptr @run_derivation, ptr %record)
  %started = icmp eq i32 %refused, 0
  br i1 %started, label %detach, label %release
detach:
  %thread = load i64, ptr %thread_place
  call i32 @pthread_detach(i64 %thread)
  %address = ptrtoint ptr %record to i64
  %integer = call i64 @integer_of(i64 %address)
  ret i64 %integer
release:
  call void @llvm.memset.p0.i64(ptr %record, i8 0, i64 %total, i1 true)
  call void @free(ptr %record)
  br label %failed
failed:
  %none = call i64 @integer_of(i64 0)
  ret i64 %none
}

; Copies the hash of a derivation that has ended to a buffer, releases its record, and answers
; the result of argon2, which is 0 when it is right.
define internal i64 @finish_derivation(i64 %address, i64 %buffer) {
  %number = call i64 @number_of(i64 %address)
  %record = inttoptr i64 %number to ptr
  %hash = getelementptr i8, ptr %record, i64 40
  %target = call ptr @text_of(i64 %buffer)
  call void @llvm.memcpy.p0.p0.i64(ptr %target, ptr %hash, i64 32, i1 false)
  %result_place = getelementptr i8, ptr %record, i64 8
  %result = load i64, ptr %result_place
  %size_place = getelementptr i8, ptr %record, i64 16
  %size = load i64, ptr %size_place
  %total = add i64 %size, 72
  call void @llvm.memset.p0.i64(ptr %record, i8 0, i64 %total, i1 true)
  call void @free(ptr %record)
  %integer = call i64 @integer_of(i64 %result)
  ret i64 %integer
}

; Shows the collector the stacks of the fibers that do not run now. Their registers are in
; the memory that it reads. It reads the others itself, up to the end that this says. All the
; other threads are stopped, and outside a change of fibers.
define internal void @push_stacks() {
start:
  %base = alloca ptr
  %first_carrier = load ptr, ptr @carriers
  br label %carriers
carriers:
  %carrier = phi ptr [ %first_carrier, %start ], [ %next_carrier, %loop ]
  %all = icmp eq ptr %carrier, null
  br i1 %all, label %others, label %running
running:
  %next_carrier = load ptr, ptr %carrier
  %thread_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 1
  %active_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 2
  %fibers = getelementptr %Carrier, ptr %carrier, i32 0, i32 3
  %thread = load ptr, ptr %thread_place
  %active = load ptr, ptr %active_place
  %active_end_place = getelementptr %Fiber, ptr %active, i32 0, i32 2
  %active_end = load ptr, ptr %active_end_place
  store ptr %active_end, ptr %base
  call void @GC_set_stackbottom(ptr %thread, ptr %base)
  %first = load ptr, ptr %fibers
  br label %loop
loop:
  %fiber = phi ptr [ %first, %running ], [ %next, %continue ]
  %ended = icmp eq ptr %fiber, null
  br i1 %ended, label %carriers, label %visit
visit:
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %next = load ptr, ptr %next_place
  %runs = icmp eq ptr %fiber, %active
  br i1 %runs, label %continue, label %push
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
  store atomic i32 0, ptr @collecting seq_cst, align 4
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

; What a fiber runs first. The change to it ends here. Only a failure of the prelude ends `@work`.
define internal void @run_fiber() {
  call void @end_change()
  call i64 @work()
  call void @show_failure()
  call void @exit(i32 1)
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
  call void (ptr, ptr, i32, ...) @makecontext(ptr %registers, ptr @run_fiber, i32 0)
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
  call void @begin_change()
  store ptr %top, ptr %top_place
  %domain_place = getelementptr %Fiber, ptr %new, i32 0, i32 6
  %domain = load ptr, ptr %domain_place
  store ptr %new, ptr @active
  call void @enter(ptr %domain)
  %carrier = load ptr, ptr @carrier
  %active_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 2
  store ptr %new, ptr %active_place
  ; With one thread, the collector measures the stack that runs to decide when it starts.
  %thread_place = getelementptr %Carrier, ptr %carrier, i32 0, i32 1
  %thread = load ptr, ptr %thread_place
  %end_place = getelementptr %Fiber, ptr %new, i32 0, i32 2
  %end = load ptr, ptr %end_place
  store ptr %end, ptr %base
  call void @GC_set_stackbottom(ptr %thread, ptr %base)
  %old_place = getelementptr %Fiber, ptr %old, i32 0, i32 3
  %new_place = getelementptr %Fiber, ptr %new, i32 0, i32 3
  %old_registers = load ptr, ptr %old_place
  %new_registers = load ptr, ptr %new_place
  %refused = call i32 @swapcontext(ptr %old_registers, ptr %new_registers)
  call void @end_change()
  %switched = icmp eq i32 %refused, 0
  br i1 %switched, label %done, label %failed
done:
  ret i64 ptrtoint (ptr @null to i64)
failed:
  call void @stop(ptr @stack_message)
  unreachable
}

; The functions from here to `@flush_printed` are the operations of the system. A text for them
; ends with the octet 0, and a failure answers a negative number.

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

; The answer of the system, or its failure as a negative number.
define internal i64 @outcome(i64 %answer) {
start:
  %failed = icmp slt i64 %answer, 0
  br i1 %failed, label %failure, label %done
failure:
  %place = call ptr @__errno_location()
  %number = load i32, ptr %place
  %wide = sext i32 %number to i64
  %negative = sub i64 0, %wide
  br label %done
done:
  %result = phi i64 [ %answer, %start ], [ %negative, %failure ]
  %integer = call i64 @integer_of(i64 %result)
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

; A buffer with an entry of the environment of the process, or null after the last one.
define internal i64 @environment_entry(i64 %index) {
  %position = call i64 @number_of(i64 %index)
  %values = load ptr, ptr @environ
  %place = getelementptr ptr, ptr %values, i64 %position
  %text = load ptr, ptr %place
  %ended = icmp eq ptr %text, null
  br i1 %ended, label %none, label %copy
copy:
  %buffer = call i64 @buffer_of(ptr %text)
  ret i64 %buffer
none:
  ret i64 ptrtoint (ptr @null to i64)
}

; Chooses the status of the process when the program ends well.
define internal i64 @end_with(i64 %code) {
  %number = call i64 @number_of(i64 %code)
  %status = trunc i64 %number to i32
  store i32 %status, ptr @exit_status
  ret i64 ptrtoint (ptr @null to i64)
}

; A buffer with the path of an entry that exists, without links, or a failure.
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
  %failure = call i64 @outcome(i64 -1)
  ret i64 %failure
}

; Writes in a buffer what a link says, and answers how many octets it has.
define internal i64 @read_link(i64 %path, i64 %buffer) {
  %text = call ptr @text_of(i64 %path)
  %target = call ptr @text_of(i64 %buffer)
  %octets = call i64 @octets(i64 %buffer)
  %limit = call i64 @number_of(i64 %octets)
  %size = call i64 @readlink(ptr %text, ptr %target, i64 %limit)
  %integer = call i64 @outcome(i64 %size)
  ret i64 %integer
}

; The number of a new open file. A new one gets those of these permissions that the process allows.
define internal i64 @open_file(i64 %path, i64 %options, i64 %permissions) {
  %text = call ptr @text_of(i64 %path)
  %number = call i64 @number_of(i64 %options)
  %flags = trunc i64 %number to i32
  %bits = call i64 @number_of(i64 %permissions)
  %mode = trunc i64 %bits to i32
  %file = call i32 (ptr, i32, ...) @open(ptr %text, i32 %flags, i32 %mode)
  %wide = sext i32 %file to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Writes in a buffer what `fstatat` says about an entry, without following a link, or about the
; open file itself when the path is empty.
define internal i64 @read_state(i64 %file, i64 %path, i64 %buffer) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %text = call ptr @text_of(i64 %path)
  %state = call ptr @text_of(i64 %buffer)
  %failed = call i32 @fstatat(i32 %descriptor, ptr %text, ptr %state, i32 4352)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Writes in a buffer some entries of an open directory, as `getdents64` describes, and answers how
; many octets they have. There are none at the end.
define internal i64 @read_entries(i64 %file, i64 %buffer) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %text = call ptr @text_of(i64 %buffer)
  %octets = call i64 @octets(i64 %buffer)
  %limit = call i64 @number_of(i64 %octets)
  %size = call i64 @getdents64(i32 %descriptor, ptr %text, i64 %limit)
  %integer = call i64 @outcome(i64 %size)
  ret i64 %integer
}

define internal i64 @create_directory(i64 %path, i64 %permissions) {
  %text = call ptr @text_of(i64 %path)
  %bits = call i64 @number_of(i64 %permissions)
  %mode = trunc i64 %bits to i32
  %failed = call i32 @mkdir(ptr %text, i32 %mode)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

define internal i64 @remove_entry(i64 %path) {
  %text = call ptr @text_of(i64 %path)
  %failed = call i32 @remove(ptr %text)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Gives an entry another name, which replaces what had it.
define internal i64 @rename_entry(i64 %from, i64 %to) {
  %old = call ptr @text_of(i64 %from)
  %new = call ptr @text_of(i64 %to)
  %failed = call i32 @rename(ptr %old, ptr %new)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

define internal i64 @change_permissions(i64 %file, i64 %permissions) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %bits = call i64 @number_of(i64 %permissions)
  %mode = trunc i64 %bits to i32
  %failed = call i32 @fchmod(i32 %descriptor, i32 %mode)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Changes the position of an open file, and answers the new one. It counts from the start when
; `origin` is 0, from the position when it is 1, and from the end when it is 2.
define internal i64 @seek_file(i64 %file, i64 %offset, i64 %origin) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %distance = call i64 @number_of(i64 %offset)
  %from = call i64 @number_of(i64 %origin)
  %start = trunc i64 %from to i32
  %position = call i64 @lseek(i32 %descriptor, i64 %distance, i32 %start)
  %integer = call i64 @outcome(i64 %position)
  ret i64 %integer
}

define internal i64 @truncate_file(i64 %file, i64 %size) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %limit = call i64 @number_of(i64 %size)
  %failed = call i32 @ftruncate(i32 %descriptor, i64 %limit)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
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

; Writes in a buffer the seconds of a clock and then its nanoseconds, with 8 octets each.
define internal i64 @read_clock(i64 %clock, i64 %buffer) {
  %number = call i64 @number_of(i64 %clock)
  %which = trunc i64 %number to i32
  %text = call ptr @text_of(i64 %buffer)
  %failed = call i32 @clock_gettime(i32 %which, ptr %text)
  %wide = sext i32 %failed to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; Writes `size` secure random octets in a buffer from `first`, and answers how many it could. It
; never waits.
define internal i64 @read_random(i64 %buffer, i64 %first, i64 %size) {
  %text = call ptr @text_of(i64 %buffer)
  %start = call i64 @number_of(i64 %first)
  %limit = call i64 @number_of(i64 %size)
  %place = getelementptr i8, ptr %text, i64 %start
  %count = call i64 @getrandom(ptr %place, i64 %limit, i32 1)
  %integer = call i64 @integer_of(i64 %count)
  ret i64 %integer
}

; Writes in a buffer two numbers of 4 octets, that of what reads a new pipe and that of what
; writes in it. A program that takes the place of this one does not have them.
define internal i64 @new_pipe(i64 %buffer) {
  %text = call ptr @text_of(i64 %buffer)
  %failed = call i32 @pipe2(ptr %text, i32 524288)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Another number, of at least 3, for an open file, which a program that takes the place of this one
; does not have either.
define internal i64 @raise_file(i64 %file) {
  %number = call i64 @number_of(i64 %file)
  %descriptor = trunc i64 %number to i32
  %other = call i32 (i32, i32, ...) @fcntl(i32 %descriptor, i32 1030, i32 3)
  %wide = sext i32 %other to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; The addresses of the texts of an Array, and then null. The collector sees them.
define internal ptr @texts_of(i64 %word) {
start:
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %entries = add i64 %size, 1
  %bytes = mul i64 %entries, 8
  %texts = call ptr @allocate(i64 %bytes)
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %write ]
  %ended = icmp eq i64 %index, %size
  br i1 %ended, label %done, label %write
write:
  %element_place = getelementptr i64, ptr %elements, i64 %index
  %element = load i64, ptr %element_place
  %text = call ptr @text_of(i64 %element)
  %place = getelementptr ptr, ptr %texts, i64 %index
  store ptr %text, ptr %place
  %next = add i64 %index, 1
  br label %loop
done:
  %last = getelementptr ptr, ptr %texts, i64 %size
  store ptr null, ptr %last
  ret ptr %texts
}

; Starts a program in a directory, with three open files as its standard streams and no other one,
; and answers the number of its process, or the failure as a negative number. It does not ignore
; SIGPIPE, as this one does, and blocks no signal. `flags` are those of `posix_spawnattr_t`.
define internal i64 @spawn(i64 %path, i64 %arguments, i64 %environment, i64 %directory, i64 %files, i64 %flags) {
  %actions = alloca [80 x i8], align 8
  %attributes = alloca [336 x i8], align 8
  %defaults = alloca [128 x i8], align 8
  %mask = alloca [128 x i8], align 8
  %process = alloca i32
  store i32 0, ptr %process
  %program = call ptr @text_of(i64 %path)
  %values = call ptr @texts_of(i64 %arguments)
  %variables = call ptr @texts_of(i64 %environment)
  %place = call ptr @text_of(i64 %directory)
  %array = inttoptr i64 %files to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %output_place = getelementptr i64, ptr %elements, i64 1
  %error_place = getelementptr i64, ptr %elements, i64 2
  %input_word = load i64, ptr %elements
  %output_word = load i64, ptr %output_place
  %error_word = load i64, ptr %error_place
  %input_number = call i64 @number_of(i64 %input_word)
  %output_number = call i64 @number_of(i64 %output_word)
  %error_number = call i64 @number_of(i64 %error_word)
  %input = trunc i64 %input_number to i32
  %output = trunc i64 %output_number to i32
  %error = trunc i64 %error_number to i32
  %wide_flags = call i64 @number_of(i64 %flags)
  %short_flags = trunc i64 %wide_flags to i16
  call i32 @posix_spawn_file_actions_init(ptr %actions)
  call i32 @posix_spawn_file_actions_adddup2(ptr %actions, i32 %input, i32 0)
  call i32 @posix_spawn_file_actions_adddup2(ptr %actions, i32 %output, i32 1)
  call i32 @posix_spawn_file_actions_adddup2(ptr %actions, i32 %error, i32 2)
  call i32 @posix_spawn_file_actions_addclosefrom_np(ptr %actions, i32 3)
  call i32 @posix_spawn_file_actions_addchdir_np(ptr %actions, ptr %place)
  call i32 @sigemptyset(ptr %defaults)
  call i32 @sigaddset(ptr %defaults, i32 13)
  call i32 @sigemptyset(ptr %mask)
  call i32 @posix_spawnattr_init(ptr %attributes)
  call i32 @posix_spawnattr_setsigdefault(ptr %attributes, ptr %defaults)
  call i32 @posix_spawnattr_setsigmask(ptr %attributes, ptr %mask)
  call i32 @posix_spawnattr_setflags(ptr %attributes, i16 signext %short_flags)
  %refused = call i32 @posix_spawn(ptr %process, ptr %program, ptr %actions, ptr %attributes, ptr %values, ptr %variables)
  call i32 @posix_spawnattr_destroy(ptr %attributes)
  call i32 @posix_spawn_file_actions_destroy(ptr %actions)
  %started = icmp eq i32 %refused, 0
  %id = load i32, ptr %process
  %failure = sub i32 0, %refused
  %answer = select i1 %started, i32 %id, i32 %failure
  %wide = sext i32 %answer to i64
  %integer = call i64 @integer_of(i64 %wide)
  ret i64 %integer
}

; The number of an open file that can be read when a process has ended, with `pidfd_open`.
define internal i64 @open_child(i64 %process) {
  %number = call i64 @number_of(i64 %process)
  %file = call i64 (i64, ...) @syscall(i64 434, i64 %number, i64 0)
  %integer = call i64 @outcome(i64 %file)
  ret i64 %integer
}

; Writes in a buffer what `waitid` says about a child.
define internal i64 @observe_child(i64 %process, i64 %options, i64 %buffer) {
  %number = call i64 @number_of(i64 %process)
  %id = trunc i64 %number to i32
  %chosen = call i64 @number_of(i64 %options)
  %which = trunc i64 %chosen to i32
  %text = call ptr @text_of(i64 %buffer)
  %failed = call i32 @waitid(i32 1, i32 %id, ptr %text, i32 %which)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Sends a signal to a process, or to a group when the number is negative.
define internal i64 @send_signal(i64 %process, i64 %signal) {
  %number = call i64 @number_of(i64 %process)
  %id = trunc i64 %number to i32
  %chosen = call i64 @number_of(i64 %signal)
  %which = trunc i64 %chosen to i32
  %failed = call i32 @kill(i32 %id, i32 %which)
  %wide = sext i32 %failed to i64
  %integer = call i64 @outcome(i64 %wide)
  ret i64 %integer
}

; Writes what `print` has kept, so that what is written directly comes after it.
define internal i64 @flush_printed() {
  call i32 @fflush(ptr null)
  ret i64 ptrtoint (ptr @null to i64)
}

; Prints a value that is not an object.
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
  br i1 %is_true, label %true, label %false
null:
  call i32 @puts(ptr @null_text)
  br label %done
true:
  call i32 @puts(ptr @true_text)
  br label %done
false:
  call i32 @puts(ptr @false_text)
  br label %done
done:
  ret i64 ptrtoint (ptr @null to i64)
}

; Prints the Error that leaves the fiber that runs.
define internal void @show_failure() {
  %fiber = load ptr, ptr @active
  %carried_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 10
  %carried = load i64, ptr %carried_place
  call void @show_failure_of(i64 %carried)
  ret void
}

define internal void @show_failure_of(i64 %carried) {
  %known = call i64 @own(i64 %carried, ptr @failure_name)
  %unknown = icmp eq i64 %known, 0
  %found = inttoptr i64 %known to ptr
  %failure = select i1 %unknown, ptr @signal_message, ptr %found
  call void @show(ptr %failure)
  ret void
}

; `@finish` of the prelude waits for the Tasks of the program. It receives its Error, or null.
define i32 @main(i32 %count, ptr %values) {
  %arguments = zext i32 %count to i64
  store i64 %arguments, ptr @all_arguments
  store ptr %values, ptr @argument_values
  call void @GC_init()
  ; Without a minimum, a program with few objects would collect after a few KB, and with several
  ; threads each collection stops all of them.
  call void @GC_set_min_bytes_allocd(i64 4194304)
  ; Each collection reads the objects in use, so the more there are, the longer it waits.
  call void @GC_set_free_space_divisor(i64 1)
  call void @__gmp_set_memory_functions(ptr @allocate, ptr @reallocate, ptr @release)
  ; Writing to a pipe that nothing reads fails, instead of ending the process with SIGPIPE.
  call i32 @sigaction(i32 13, ptr @ignored, ptr null)
  call void @start_main_carrier()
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
  call void @show_failure_of(i64 %carried)
  ret i32 1
}
