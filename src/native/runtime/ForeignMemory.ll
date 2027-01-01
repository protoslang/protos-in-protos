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
; The memory of native libraries, which the collector does not manage. Only the programs that
; can use it have this file. An address is an Integer, as any other number of 64 bits.

declare ptr @calloc(i64, i64)
declare void @__gmpz_set_si(ptr, i64)
declare void @__gmpz_set_ui(ptr, i64)
declare i64 @__gmpz_get_ui(ptr)

; The 64 bits of an Integer that has them, with a sign or not.
define internal i64 @bits_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %shift, label %object
shift:
  %number = ashr i64 %word, 1
  ret i64 %number
object:
  %large = call ptr @large_of(i64 %word)
  %size_place = getelementptr i32, ptr %large, i64 1
  %size = load i32, ptr %size_place
  %negative = icmp slt i32 %size, 0
  %magnitude = call i64 @__gmpz_get_ui(ptr %large)
  %opposite = sub i64 0, %magnitude
  %bits = select i1 %negative, i64 %opposite, i64 %magnitude
  ret i64 %bits
}

; The Integer that 64 bits are with a sign.
define internal i64 @signed_word(i64 %bits) {
  %twice = shl i64 %bits, 1
  %back = ashr i64 %twice, 1
  %fits = icmp eq i64 %back, %bits
  br i1 %fits, label %small, label %large
small:
  %word = or i64 %twice, 1
  ret i64 %word
large:
  %new = call i64 @new_integer()
  %number = call ptr @large_of(i64 %new)
  call void @__gmpz_set_si(ptr %number, i64 %bits)
  %integer = call i64 @integer_word(i64 %new)
  ret i64 %integer
}

; The Integer that 64 bits are without a sign.
define internal i64 @unsigned_word(i64 %bits) {
  %signed = icmp slt i64 %bits, 0
  br i1 %signed, label %large, label %positive
positive:
  %word = call i64 @signed_word(i64 %bits)
  ret i64 %word
large:
  %new = call i64 @new_integer()
  %number = call ptr @large_of(i64 %new)
  call void @__gmpz_set_ui(ptr %number, i64 %bits)
  %integer = call i64 @integer_word(i64 %new)
  ret i64 %integer
}

; The address of zeroed memory, or 0 when there is none.
define internal i64 @allocate_memory(i64 %size) {
  %count = call i64 @bits_of(i64 %size)
  %memory = call ptr @calloc(i64 1, i64 %count)
  %bits = ptrtoint ptr %memory to i64
  %word = call i64 @unsigned_word(i64 %bits)
  ret i64 %word
}

define internal i64 @free_memory(i64 %address) {
  %bits = call i64 @bits_of(i64 %address)
  %memory = inttoptr i64 %bits to ptr
  call void @free(ptr %memory)
  ret i64 ptrtoint (ptr @null to i64)
}

; The address of the octets of a buffer, which only who keeps the buffer can use.
define internal i64 @address_of(i64 %buffer) {
  %text = call ptr @text_of(i64 %buffer)
  %bits = ptrtoint ptr %text to i64
  %word = call i64 @unsigned_word(i64 %bits)
  ret i64 %word
}

define internal i64 @copy_memory(i64 %to, i64 %from, i64 %size) {
  %to_bits = call i64 @bits_of(i64 %to)
  %from_bits = call i64 @bits_of(i64 %from)
  %count = call i64 @bits_of(i64 %size)
  %target = inttoptr i64 %to_bits to ptr
  %source = inttoptr i64 %from_bits to ptr
  call void @llvm.memmove.p0.p0.i64(ptr %target, ptr %source, i64 %count, i1 false)
  ret i64 ptrtoint (ptr @null to i64)
}

; The number at an address. Its type is 2 for 32 bits of a Float, 3 for 64, and, for an
; Integer, 5, 7, 9 and 11 for 8, 16, 32 and 64 bits without a sign, and the next one with it.
define internal i64 @read_memory(i64 %address, i64 %type) {
  %bits = call i64 @bits_of(i64 %address)
  %place = inttoptr i64 %bits to ptr
  %code = call i64 @number_of(i64 %type)
  switch i64 %code, label %signed64 [
    i64 2, label %float32
    i64 3, label %float64
    i64 5, label %unsigned8
    i64 6, label %signed8
    i64 7, label %unsigned16
    i64 8, label %signed16
    i64 9, label %unsigned32
    i64 10, label %signed32
    i64 11, label %unsigned64
  ]
float32:
  %single = load float, ptr %place
  %extended = fpext float %single to double
  %single_word = call i64 @new_float(double %extended)
  ret i64 %single_word
float64:
  %double = load double, ptr %place
  %double_word = call i64 @new_float(double %double)
  ret i64 %double_word
unsigned8:
  %u8 = load i8, ptr %place
  %u8_wide = zext i8 %u8 to i64
  br label %fits
signed8:
  %i8 = load i8, ptr %place
  %i8_wide = sext i8 %i8 to i64
  br label %fits
unsigned16:
  %u16 = load i16, ptr %place
  %u16_wide = zext i16 %u16 to i64
  br label %fits
signed16:
  %i16 = load i16, ptr %place
  %i16_wide = sext i16 %i16 to i64
  br label %fits
unsigned32:
  %u32 = load i32, ptr %place
  %u32_wide = zext i32 %u32 to i64
  br label %fits
signed32:
  %i32 = load i32, ptr %place
  %i32_wide = sext i32 %i32 to i64
  br label %fits
fits:
  %wide = phi i64 [ %u8_wide, %unsigned8 ], [ %i8_wide, %signed8 ], [ %u16_wide, %unsigned16 ], [ %i16_wide, %signed16 ], [ %u32_wide, %unsigned32 ], [ %i32_wide, %signed32 ]
  %small_word = call i64 @integer_of(i64 %wide)
  ret i64 %small_word
unsigned64:
  %u64 = load i64, ptr %place
  %u64_word = call i64 @unsigned_word(i64 %u64)
  ret i64 %u64_word
signed64:
  %i64 = load i64, ptr %place
  %i64_word = call i64 @signed_word(i64 %i64)
  ret i64 %i64_word
}

; Writes a number of a type, which the prelude has checked.
define internal i64 @write_memory(i64 %address, i64 %type, i64 %value) {
  %bits = call i64 @bits_of(i64 %address)
  %place = inttoptr i64 %bits to ptr
  %code = call i64 @number_of(i64 %type)
  %is_float = icmp ult i64 %code, 4
  br i1 %is_float, label %float, label %integer
float:
  %double = call double @float_in(i64 %value)
  %is_single = icmp eq i64 %code, 2
  br i1 %is_single, label %float32, label %float64
float32:
  %single = fptrunc double %double to float
  store float %single, ptr %place
  br label %done
float64:
  store double %double, ptr %place
  br label %done
integer:
  %number = call i64 @bits_of(i64 %value)
  switch i64 %code, label %width64 [
    i64 5, label %width8
    i64 6, label %width8
    i64 7, label %width16
    i64 8, label %width16
    i64 9, label %width32
    i64 10, label %width32
  ]
width8:
  %octet = trunc i64 %number to i8
  store i8 %octet, ptr %place
  br label %done
width16:
  %short = trunc i64 %number to i16
  store i16 %short, ptr %place
  br label %done
width32:
  %half = trunc i64 %number to i32
  store i32 %half, ptr %place
  br label %done
width64:
  store i64 %number, ptr %place
  br label %done
done:
  ret i64 ptrtoint (ptr @null to i64)
}
