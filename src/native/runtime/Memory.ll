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
; The memory of a program, and how it fails or leaves a function.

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
  %step = alloca %Step
  %category = load i64, ptr %failure
  %missing = icmp eq i64 %category, 0
  br i1 %missing, label %limit, label %error
limit:
  call void @stop(ptr %failure)
  unreachable
error:
  %new = call i64 @new_object(i64 %prototype, i64 1)
  %word = ptrtoint ptr %failure to i64
  store ptr null, ptr %step
  call i1 @create(ptr %step, i64 %new, ptr @failure_name, i64 %word)
  call i64 @signal(i64 %new)
  ret void
}

; Leaves the functions that are running, up to `destination`.
define internal i64 @leave(i64 %destination, i64 %value) {
  %fiber = load ptr, ptr @active
  %destination_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 9
  %carried_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 10
  store i64 %destination, ptr %destination_place
  store i64 %value, ptr %carried_place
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
