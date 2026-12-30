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
; `+` of Strings, `==`, and when two values are identical or equal.

; What `+` answers when its operands are not two Integers in words. It receives the same as
; `@operate`. The optimizer inlines it in the functions that join Strings, which is frequent,
; although the path that sends the ordinary message makes it bigger than its threshold.
define internal i64 @join(ptr %site, i64 %left, i64 %right, ptr %name, i64 %count) alwaysinline {
  %left_is_text = call i1 @is_string(i64 %left)
  %right_is_text = call i1 @is_string(i64 %right)
  %both = and i1 %left_is_text, %right_is_text
  br i1 %both, label %strings, label %other
other:
  br i1 %left_is_text, label %reject, label %send
reject:
  call void @fail(ptr @join_message)
  ret i64 0
send:
  %answer = call coldcc i64 @operate(ptr %site, i64 %left, i64 %right, ptr %name, i64 %count)
  ret i64 %answer
strings:
  %first = inttoptr i64 %left to ptr
  %second = inttoptr i64 %right to ptr
  %first_octets_place = getelementptr %String, ptr %first, i32 0, i32 1
  %second_octets_place = getelementptr %String, ptr %second, i32 0, i32 1
  %first_octets = load i64, ptr %first_octets_place
  %second_octets = load i64, ptr %second_octets_place
  %octets = add i64 %first_octets, %second_octets
  %first_scalars_place = getelementptr %String, ptr %first, i32 0, i32 2
  %second_scalars_place = getelementptr %String, ptr %second, i32 0, i32 2
  %first_scalars = load i64, ptr %first_scalars_place
  %second_scalars = load i64, ptr %second_scalars_place
  %scalars = add i64 %first_scalars, %second_scalars
  %new = call ptr @new_string(i64 %octets, i64 %scalars)
  %text = getelementptr %String, ptr %new, i32 1
  %first_text = getelementptr %String, ptr %first, i32 1
  %second_text = getelementptr %String, ptr %second, i32 1
  call void @llvm.memcpy.p0.p0.i64(ptr %text, ptr %first_text, i64 %first_octets, i1 false)
  %end = getelementptr i8, ptr %text, i64 %first_octets
  call void @llvm.memcpy.p0.p0.i64(ptr %end, ptr %second_text, i64 %second_octets, i1 false)
  %word = ptrtoint ptr %new to i64
  ret i64 %word
}

; Whether two objects are Strings with the same scalars.
define internal i1 @same_string(i64 %left, i64 %right) {
  %left_is_text = call i1 @is_string(i64 %left)
  %right_is_text = call i1 @is_string(i64 %right)
  %both = and i1 %left_is_text, %right_is_text
  br i1 %both, label %strings, label %different
strings:
  %first = inttoptr i64 %left to ptr
  %second = inttoptr i64 %right to ptr
  %first_octets_place = getelementptr %String, ptr %first, i32 0, i32 1
  %second_octets_place = getelementptr %String, ptr %second, i32 0, i32 1
  %first_octets = load i64, ptr %first_octets_place
  %second_octets = load i64, ptr %second_octets_place
  %same_size = icmp eq i64 %first_octets, %second_octets
  br i1 %same_size, label %compare, label %different
compare:
  %first_text = getelementptr %String, ptr %first, i32 1
  %second_text = getelementptr %String, ptr %second, i32 1
  %order = call i32 @memcmp(ptr %first_text, ptr %second_text, i64 %first_octets)
  %same = icmp eq i32 %order, 0
  ret i1 %same
different:
  ret i1 false
}

; Whether two objects are Integers with the same number.
define internal i1 @same_integer(i64 %left, i64 %right) {
  %left_bit = and i64 %left, 1
  %right_bit = and i64 %right, 1
  %bits = or i64 %left_bit, %right_bit
  %objects = icmp eq i64 %bits, 0
  %left_is_integer = call i1 @is_integer(i64 %left)
  %right_is_integer = call i1 @is_integer(i64 %right)
  %both = and i1 %left_is_integer, %right_is_integer
  %large = and i1 %objects, %both
  br i1 %large, label %compare, label %different
compare:
  %first = call ptr @large_of(i64 %left)
  %second = call ptr @large_of(i64 %right)
  %order = call i32 @__gmpz_cmp(ptr %first, ptr %second)
  %same = icmp eq i32 %order, 0
  ret i1 %same
different:
  ret i1 false
}

; Whether `===` is true for two values: the same one, equal Strings, or numbers of the same
; family with the same parts. A Float is identical to one with its bits, and NaN to NaN.
define internal i1 @identical(i64 %left, i64 %right) {
  %same = icmp eq i64 %left, %right
  br i1 %same, label %yes, label %distinct
distinct:
  %text = call i1 @is_string(i64 %left)
  br i1 %text, label %texts, label %not_text
texts:
  %same_text = call i1 @same_string(i64 %left, i64 %right)
  ret i1 %same_text
not_text:
  %number = call i1 @is_number(i64 %left)
  br i1 %number, label %numbers, label %no
numbers:
  %left_map = call ptr @map_of(i64 %left)
  %right_map = call ptr @map_of(i64 %right)
  %same_map = icmp eq ptr %left_map, %right_map
  br i1 %same_map, label %family, label %no
family:
  %is_float = icmp eq ptr %left_map, @float_map
  br i1 %is_float, label %floats, label %not_float
floats:
  %left_float = call double @float_in(i64 %left)
  %right_float = call double @float_in(i64 %right)
  %left_bits = bitcast double %left_float to i64
  %right_bits = bitcast double %right_float to i64
  %same_bits = icmp eq i64 %left_bits, %right_bits
  %left_is_nan = fcmp uno double %left_float, %left_float
  %right_is_nan = fcmp uno double %right_float, %right_float
  %both_nan = and i1 %left_is_nan, %right_is_nan
  %same_float = or i1 %same_bits, %both_nan
  ret i1 %same_float
not_float:
  %is_fraction = icmp eq ptr %left_map, @fraction_map
  %is_complex = icmp eq ptr %left_map, @complex_map
  %is_pair = or i1 %is_fraction, %is_complex
  br i1 %is_pair, label %pairs, label %other
pairs:
  %left_first = call i64 @first_part(i64 %left)
  %right_first = call i64 @first_part(i64 %right)
  %same_first = call i1 @identical(i64 %left_first, i64 %right_first)
  br i1 %same_first, label %seconds, label %no
seconds:
  %left_second = call i64 @second_part(i64 %left)
  %right_second = call i64 @second_part(i64 %right)
  %same_second = call i1 @identical(i64 %left_second, i64 %right_second)
  ret i1 %same_second
other:
  %same_number = call i1 @same_integer(i64 %left, i64 %right)
  ret i1 %same_number
yes:
  ret i1 true
no:
  ret i1 false
}

; Whether a number is equal to another value: their exact numbers are the same, whatever
; their families are.
define internal i1 @equal_numbers(i64 %left, i64 %right) {
  %numeric = call i1 @is_number(i64 %right)
  br i1 %numeric, label %numbers, label %different
numbers:
  %left_is_complex = call i1 @has_map(i64 %left, ptr @complex_map)
  %right_is_complex = call i1 @has_map(i64 %right, ptr @complex_map)
  %some_complex = or i1 %left_is_complex, %right_is_complex
  br i1 %some_complex, label %complex, label %real
complex:
  %left_real = call i64 @real_part(i64 %left)
  %right_real = call i64 @real_part(i64 %right)
  %same_real = call i1 @equal_numbers(i64 %left_real, i64 %right_real)
  br i1 %same_real, label %imaginary, label %different
imaginary:
  %left_imaginary = call i64 @imaginary_part(i64 %left)
  %right_imaginary = call i64 @imaginary_part(i64 %right)
  %same_imaginary = call i1 @equal_numbers(i64 %left_imaginary, i64 %right_imaginary)
  ret i1 %same_imaginary
real:
  %left_is_float = call i1 @has_map(i64 %left, ptr @float_map)
  %right_is_float = call i1 @has_map(i64 %right, ptr @float_map)
  %floats = and i1 %left_is_float, %right_is_float
  br i1 %floats, label %float, label %mixed
float:
  %left_float = call double @float_in(i64 %left)
  %right_float = call double @float_in(i64 %right)
  %same_float = fcmp oeq double %left_float, %right_float
  ret i1 %same_float
mixed:
  %left_exact = call i64 @exact(i64 %left)
  %right_exact = call i64 @exact(i64 %right)
  %left_special = icmp eq i64 %left_exact, 0
  %right_special = icmp eq i64 %right_exact, 0
  %special = or i1 %left_special, %right_special
  br i1 %special, label %different, label %compare
compare:
  %same = call i1 @identical(i64 %left_exact, i64 %right_exact)
  ret i1 %same
different:
  ret i1 false
}

; The String that says which Paths are equal to an object, or `null` when it does not
; delegate to `Path`. Fails, and answers 0, when it does without being one.
define internal i64 @path_key(i64 %word) {
  %place = call {i64, i64} @lookup(i64 %word, ptr @key_name)
  %owner = extractvalue {i64, i64} %place, 0
  %other = icmp eq i64 %owner, 0
  br i1 %other, label %none, label %found
none:
  ret i64 ptrtoint (ptr @null to i64)
found:
  %key = call i64 @own(i64 %word, ptr @key_name)
  %inherited = icmp eq i64 %key, 0
  %prototype = icmp eq i64 %key, ptrtoint (ptr @null to i64)
  %wrong = or i1 %inherited, %prototype
  br i1 %wrong, label %reject, label %path
path:
  ret i64 %key
reject:
  call void @fail(ptr @path_message)
  ret i64 0
}

; What `==` answers when its operands are not two Integers in words, or 0 when it fails. It
; receives the same as `@operate`. An object with the standard `==` is equal only to itself.
define internal i64 @equal(ptr %site, i64 %left, i64 %right, ptr %name, i64 %count) {
  %text = call i1 @is_string(i64 %left)
  br i1 %text, label %compare, label %other
other:
  %number = call i1 @is_number(i64 %left)
  br i1 %number, label %compare, label %object
compare:
  %same = call i1 @same_key(i64 %left, i64 %right, ptr @table_map)
  %answer = select i1 %same, i64 ptrtoint (ptr @true to i64), i64 ptrtoint (ptr @false to i64)
  ret i64 %answer
object:
  %pair = call {i64, i64} @method(ptr %site, i64 %left, ptr %name)
  %method = extractvalue {i64, i64} %pair, 0
  %failed = icmp eq i64 %method, 0
  br i1 %failed, label %leave, label %found
leave:
  ret i64 0
found:
  %owner = extractvalue {i64, i64} %pair, 1
  %standard = icmp eq i64 %owner, ptrtoint (ptr @object to i64)
  br i1 %standard, label %identity, label %send
identity:
  %itself = icmp eq i64 %left, %right
  %known = select i1 %itself, i64 ptrtoint (ptr @true to i64), i64 ptrtoint (ptr @false to i64)
  ret i64 %known
send:
  %sent = call coldcc i64 @operate(ptr %site, i64 %left, i64 %right, ptr %name, i64 %count)
  ret i64 %sent
}

; Whether two Strings, numbers or different Paths are equal. Any other values are different.
define internal i1 @same_value(i64 %left, i64 %right) {
  %text = call i1 @is_string(i64 %left)
  br i1 %text, label %texts, label %other
texts:
  %same_text = call i1 @same_string(i64 %left, i64 %right)
  ret i1 %same_text
other:
  %number = call i1 @is_number(i64 %left)
  br i1 %number, label %numbers, label %objects
numbers:
  %same_number = call i1 @equal_numbers(i64 %left, i64 %right)
  ret i1 %same_number
objects:
  %left_key = call i64 @own(i64 %left, ptr @key_name)
  %keyless = icmp eq i64 %left_key, 0
  br i1 %keyless, label %different, label %path
path:
  %right_key = call i64 @own(i64 %right, ptr @key_name)
  %none = icmp eq i64 %right_key, 0
  br i1 %none, label %different, label %compare
compare:
  %same = call i1 @same_string(i64 %left_key, i64 %right_key)
  ret i1 %same
different:
  ret i1 false
}
