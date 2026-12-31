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
; Strings and Bytes.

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

; Copies the octets of `source` from `first` to `last` to the octet `position` of a buffer,
; which can be `source`.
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
  call void @llvm.memmove.p0.p0.i64(ptr %to, ptr %from, i64 %count, i1 false)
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

; A String with place for its octets, which the collector does not read. One that is not ASCII
; has after them, aligned to 8, a word for each 64 scalars, where 0 means not known.
define internal ptr @new_string(i64 %octets, i64 %scalars) {
start:
  %size = add i64 %octets, 24
  %mixed = icmp ne i64 %octets, %scalars
  %long = icmp uge i64 %scalars, 64
  %indexed = and i1 %mixed, %long
  %rounded = add i64 %size, 7
  %words_at = and i64 %rounded, -8
  %words = lshr i64 %scalars, 6
  %words_size = shl i64 %words, 3
  %total = add i64 %words_at, %words_size
  %needed = select i1 %indexed, i64 %total, i64 %size
  %memory = call ptr @GC_malloc_atomic(i64 %needed)
  %string = call ptr @require_memory(ptr %memory)
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %scalars_place = getelementptr %String, ptr %string, i32 0, i32 2
  store ptr @string_map, ptr %string
  store i64 %octets, ptr %octets_place
  store i64 %scalars, ptr %scalars_place
  br i1 %indexed, label %clear, label %done
clear:
  %first = getelementptr i8, ptr %string, i64 %words_at
  call void @llvm.memset.p0.i64(ptr %first, i8 0, i64 %words_size, i1 false)
  br label %done
done:
  ret ptr %string
}

; The word `index` of those after the octets.
define internal ptr @start_place(i64 %word, i64 %index) {
  %string = inttoptr i64 %word to ptr
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %octets = load i64, ptr %octets_place
  %rounded = add i64 %octets, 7
  %padded = and i64 %rounded, -8
  %text = getelementptr %String, ptr %string, i32 1
  %words = getelementptr i8, ptr %text, i64 %padded
  %number = call i64 @number_of(i64 %index)
  %place = getelementptr i64, ptr %words, i64 %number
  ret ptr %place
}

; The octet where the scalar 64 * (index + 1) begins, or 0. Several threads can read and write
; it, and all of them write the same.
define internal i64 @known_start(i64 %word, i64 %index) {
  %place = call ptr @start_place(i64 %word, i64 %index)
  %position = load atomic i64, ptr %place monotonic, align 8
  %twice = shl i64 %position, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
}

define internal i64 @keep_start(i64 %word, i64 %index, i64 %position) {
  %place = call ptr @start_place(i64 %word, i64 %index)
  %number = call i64 @number_of(i64 %position)
  store atomic i64 %number, ptr %place monotonic, align 8
  ret i64 %position
}
