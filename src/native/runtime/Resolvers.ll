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
; Native libraries, and the calls to their functions with libffi. Only the programs that can
; The addresses of a name, which the system can take long to find. Only the programs that can have
; the `resolver` have this file.

declare i32 @getaddrinfo(ptr, ptr, ptr, ptr)
declare void @freeaddrinfo(ptr)

; A lookup runs in a thread that the collector does not know, as a derivation in `System.ll`, with a
; record from `malloc`: the file of its signal, the answer of `getaddrinfo`, the list of addresses, and
; the name.
define internal ptr @run_lookup(ptr %record) {
  %one = alloca i64
  %hints = alloca [48 x i8], align 8
  %code_place = getelementptr i8, ptr %record, i64 8
  %list_place = getelementptr i8, ptr %record, i64 16
  %name = getelementptr i8, ptr %record, i64 24
  call void @llvm.memset.p0.i64(ptr %hints, i8 0, i64 48, i1 false)
  ; `SOCK_STREAM`, so each address comes once.
  %type_place = getelementptr i8, ptr %hints, i64 8
  store i32 1, ptr %type_place
  %code = call i32 @getaddrinfo(ptr %name, ptr null, ptr %hints, ptr %list_place)
  %wide = sext i32 %code to i64
  store i64 %wide, ptr %code_place
  %file_wide = load i64, ptr %record
  %file = trunc i64 %file_wide to i32
  store i64 1, ptr %one
  call i64 @write(i32 %file, ptr %one, i64 8)
  ret ptr null
}

; Starts to look for a name, which is a text for the system in a buffer. Answers the address of the
; record, or 0 when there is no memory or no thread.
define internal i64 @start_lookup(i64 %name, i64 %signal) {
start:
  %thread_place = alloca i64
  %octets = call i64 @octets(i64 %name)
  %size = call i64 @number_of(i64 %octets)
  %total = add i64 %size, 24
  %record = call ptr @malloc(i64 %total)
  %absent = icmp eq ptr %record, null
  br i1 %absent, label %failed, label %copy
copy:
  %file = call i64 @number_of(i64 %signal)
  store i64 %file, ptr %record
  %list_place = getelementptr i8, ptr %record, i64 16
  store ptr null, ptr %list_place
  %text = call ptr @text_of(i64 %name)
  %name_place = getelementptr i8, ptr %record, i64 24
  call void @llvm.memcpy.p0.p0.i64(ptr %name_place, ptr %text, i64 %size, i1 false)
  %refused = call i32 @pthread_create(ptr %thread_place, ptr null, ptr @run_lookup, ptr %record)
  %started = icmp eq i32 %refused, 0
  br i1 %started, label %detach, label %release
detach:
  %thread = load i64, ptr %thread_place
  call i32 @pthread_detach(i64 %thread)
  %address = ptrtoint ptr %record to i64
  %integer = call i64 @integer_of(i64 %address)
  ret i64 %integer
release:
  call void @free(ptr %record)
  br label %failed
failed:
  %none = call i64 @integer_of(i64 0)
  ret i64 %none
}

; Copies what is at an address to a buffer.
define internal i64 @copy_octets(i64 %buffer, i64 %address, i64 %size) {
  %target = call ptr @text_of(i64 %buffer)
  %number = call i64 @number_of(i64 %address)
  %source = inttoptr i64 %number to ptr
  %count = call i64 @number_of(i64 %size)
  call void @llvm.memcpy.p0.p0.i64(ptr %target, ptr %source, i64 %count, i1 false)
  ret i64 ptrtoint (ptr @null to i64)
}

; Frees a record whose thread has finished, with its list of addresses.
define internal i64 @release_lookup(i64 %address) {
  %number = call i64 @number_of(i64 %address)
  %record = inttoptr i64 %number to ptr
  %list_place = getelementptr i8, ptr %record, i64 16
  %list = load ptr, ptr %list_place
  %is_empty = icmp eq ptr %list, null
  br i1 %is_empty, label %done, label %release
release:
  call void @freeaddrinfo(ptr %list)
  br label %done
done:
  call void @free(ptr %record)
  ret i64 ptrtoint (ptr @null to i64)
}
