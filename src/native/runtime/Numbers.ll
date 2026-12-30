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
; Integers that do not fit in a word, Floats, Fractions and Complex numbers.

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
