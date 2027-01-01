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
; load a library have this file, after `ForeignMemory.ll`.

declare ptr @GC_dlopen(ptr, i32)
declare ptr @GC_do_blocking(ptr, ptr)
declare ptr @dlsym(ptr, ptr)
declare i32 @ffi_prep_cif(ptr, i32, i32, ptr, ptr)
declare i32 @ffi_prep_cif_var(ptr, i32, i32, i32, ptr, ptr)
declare void @ffi_call(ptr, ptr, ptr, ptr)

@ffi_type_void = external constant i8
@ffi_type_float = external constant i8
@ffi_type_double = external constant i8
@ffi_type_uint8 = external constant i8
@ffi_type_sint8 = external constant i8
@ffi_type_uint16 = external constant i8
@ffi_type_sint16 = external constant i8
@ffi_type_uint32 = external constant i8
@ffi_type_sint32 = external constant i8
@ffi_type_uint64 = external constant i8
@ffi_type_sint64 = external constant i8

; The descriptions of the types of `@read_memory`, and that of no value, which is 0.
@foreign_types = internal constant [13 x ptr] [
  ptr @ffi_type_void, ptr null, ptr @ffi_type_float, ptr @ffi_type_double, ptr null,
  ptr @ffi_type_uint8, ptr @ffi_type_sint8, ptr @ffi_type_uint16, ptr @ffi_type_sint16,
  ptr @ffi_type_uint32, ptr @ffi_type_sint32, ptr @ffi_type_uint64, ptr @ffi_type_sint64
]

; Opens the library that a text names, and answers 0 when that fails.
define internal i64 @open_library(i64 %name) {
  %text = call ptr @text_of(i64 %name)
  %library = call ptr @GC_dlopen(ptr %text, i32 1)
  %bits = ptrtoint ptr %library to i64
  %word = call i64 @unsigned_word(i64 %bits)
  ret i64 %word
}

; The address of what a library exports with a name, or 0.
define internal i64 @find_symbol(i64 %library, i64 %name) {
  %bits = call i64 @bits_of(i64 %library)
  %handle = inttoptr i64 %bits to ptr
  %text = call ptr @text_of(i64 %name)
  %symbol = call ptr @dlsym(ptr %handle, ptr %text)
  %address = ptrtoint ptr %symbol to i64
  %word = call i64 @unsigned_word(i64 %address)
  ret i64 %word
}

; The address of the description of a type.
define internal i64 @foreign_type(i64 %type) {
  %code = call i64 @number_of(i64 %type)
  %place = getelementptr [13 x ptr], ptr @foreign_types, i64 0, i64 %code
  %description = load ptr, ptr %place
  %bits = ptrtoint ptr %description to i64
  %word = call i64 @unsigned_word(i64 %bits)
  ret i64 %word
}

; Prepares a call at the start of a buffer, where the descriptions of the types of the `count`
; arguments are after 32 octets. `fixed` is how many come before the variable ones, or -1.
define internal i64 @prepare_call(i64 %buffer, i64 %fixed, i64 %count, i64 %returns) {
  %call = call ptr @text_of(i64 %buffer)
  %types = getelementptr i8, ptr %call, i64 32
  %fixed_number = call i64 @number_of(i64 %fixed)
  %count_number = call i64 @number_of(i64 %count)
  %arguments = trunc i64 %count_number to i32
  %returns_bits = call i64 @bits_of(i64 %returns)
  %answer = inttoptr i64 %returns_bits to ptr
  %is_fixed = icmp slt i64 %fixed_number, 0
  br i1 %is_fixed, label %plain, label %variadic
plain:
  %plain_status = call i32 @ffi_prep_cif(ptr %call, i32 2, i32 %arguments, ptr %answer, ptr %types)
  br label %done
variadic:
  %named = trunc i64 %fixed_number to i32
  %variadic_status = call i32 @ffi_prep_cif_var(ptr %call, i32 2, i32 %named, i32 %arguments, ptr %answer, ptr %types)
  br label %done
done:
  %status = phi i32 [ %plain_status, %plain ], [ %variadic_status, %variadic ]
  %wide = zext i32 %status to i64
  %word = call i64 @integer_of(i64 %wide)
  ret i64 %word
}

; Calls the function at an address. The addresses of the arguments are at the octet `place` of
; the block. The collector can run meanwhile, and finds both buffers in this stack.
define internal i64 @make_call(i64 %buffer, i64 %function, i64 %block, i64 %place, i64 %answer) {
  %given = alloca { ptr, ptr, ptr, ptr, i64, i64 }
  %call = call ptr @text_of(i64 %buffer)
  %function_bits = call i64 @bits_of(i64 %function)
  %code = inttoptr i64 %function_bits to ptr
  %answer_bits = call i64 @bits_of(i64 %answer)
  %result = inttoptr i64 %answer_bits to ptr
  %start = call ptr @text_of(i64 %block)
  %offset = call i64 @number_of(i64 %place)
  %values = getelementptr i8, ptr %start, i64 %offset
  %code_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 1
  %result_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 2
  %values_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 3
  %buffer_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 4
  %block_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 5
  store ptr %call, ptr %given
  store ptr %code, ptr %code_place
  store ptr %result, ptr %result_place
  store ptr %values, ptr %values_place
  store i64 %buffer, ptr %buffer_place
  store i64 %block, ptr %block_place
  call ptr @GC_do_blocking(ptr @enter_function, ptr %given)
  ret i64 ptrtoint (ptr @null to i64)
}

define internal ptr @enter_function(ptr %given) {
  %code_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 1
  %result_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 2
  %values_place = getelementptr { ptr, ptr, ptr, ptr, i64, i64 }, ptr %given, i32 0, i32 3
  %call = load ptr, ptr %given
  %code = load ptr, ptr %code_place
  %result = load ptr, ptr %result_place
  %values = load ptr, ptr %values_place
  call void @ffi_call(ptr %call, ptr %code, ptr %result, ptr %values)
  ret ptr null
}
