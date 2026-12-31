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
; Runs a program in the first domain, which is its own `@main` with the name `@first`, and
; then again in another one. The test adds this to its IR. The status says what failed.

@statm = private constant [18 x i8] c"/proc/self/statm\00\00"
@size_format = private constant [35 x i8] c"%ld pages of addresses at the end\0A\00"
declare i64 @atol(ptr)

define i32 @main(i32 %count, ptr %values) {
  %octets = alloca [64 x i8]
  %status = call i32 @first(i32 %count, ptr %values)
  %ended = icmp eq i32 %status, 0
  br i1 %ended, label %again, label %wrong_program
again:
  %domain = load ptr, ptr @domain
  %state = call ptr @state_of(ptr %domain, ptr @module1)
  %module = load i64, ptr %state
  %other = call ptr @new_domain()
  %fiber = load ptr, ptr @active
  %place = getelementptr %Fiber, ptr %fiber, i32 0, i32 6
  store ptr %other, ptr %place
  call void @enter(ptr %other)
  %other_module = call i64 @import(ptr @module1)
  %finished = icmp ne i64 %other_module, 0
  br i1 %finished, label %finish, label %wrong_program
finish:
  call i64 @finish(i64 ptrtoint (ptr @null to i64))
  %same_module = icmp eq i64 %module, %other_module
  br i1 %same_module, label %wrong_module, label %maps
maps:
  ; The maps made from that of the Closures, which every domain has.
  %maps_place = getelementptr %Domain, ptr %domain, i32 0, i32 4, i64 0
  %other_maps_place = getelementptr %Domain, ptr %other, i32 0, i32 4, i64 0
  %map = load ptr, ptr %maps_place
  %other_map = load ptr, ptr %other_maps_place
  %none = icmp eq ptr %map, null
  %same = icmp eq ptr %map, %other_map
  %shared = or i1 %none, %same
  br i1 %shared, label %wrong_maps, label %return
return:
  ; The first domain keeps its module, which does not run again.
  store ptr %domain, ptr %place
  call void @enter(ptr %domain)
  %kept = call i64 @import(ptr @module1)
  %is_kept = icmp eq i64 %kept, %module
  br i1 %is_kept, label %stacks, label %wrong_module
stacks:
  ; The collector knows only the stack of the program, and few others are left.
  %carrier = load ptr, ptr @carrier
  %fibers = getelementptr %Carrier, ptr %carrier, i32 0, i32 3
  %only = load ptr, ptr %fibers
  %next_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 4
  %next = load ptr, ptr %next_place
  %is_first = icmp eq ptr %only, %fiber
  %is_last = icmp eq ptr %next, null
  %alone = and i1 %is_first, %is_last
  br i1 %alone, label %size, label %wrong_fibers
size:
  %file = call i32 (ptr, i32, ...) @open(ptr @statm, i32 0)
  call void @llvm.memset.p0.i64(ptr %octets, i8 0, i64 64, i1 false)
  %read = call i64 @read(i32 %file, ptr %octets, i64 63)
  %pages = call i64 @atol(ptr %octets)
  call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @size_format, i64 %pages)
  %some = icmp sgt i64 %pages, 0
  ; 1 GB, less than half of what the Tasks that waited at once needed.
  %few = icmp slt i64 %pages, 262144
  %bounded = and i1 %some, %few
  br i1 %bounded, label %passed, label %wrong_size
passed:
  ret i32 0
wrong_program:
  ret i32 2
wrong_module:
  ret i32 3
wrong_maps:
  ret i32 4
wrong_fibers:
  ret i32 5
wrong_size:
  ret i32 6
}
