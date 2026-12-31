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
; Hashes, the Maps of the program, and what the prelude reads and changes in Arrays and Maps.

; What the hash of a value is made from becomes an Integer of the program, never 0.
define internal i64 @mix(i64 %bits) {
  %high = lshr i64 %bits, 32
  %folded = xor i64 %bits, %high
  %product = mul i64 %folded, -7046029254386353131
  %product_high = lshr i64 %product, 32
  %mixed = xor i64 %product, %product_high
  %twice = shl i64 %mixed, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
}

; The hash of some octets.
define internal i64 @hash_octets(ptr %first, i64 %octets) {
start:
  br label %loop
loop:
  %position = phi i64 [ 0, %start ], [ %next, %add ]
  %state = phi i64 [ -3750763034362895579, %start ], [ %new, %add ]
  %ended = icmp eq i64 %position, %octets
  br i1 %ended, label %end, label %add
add:
  %place = getelementptr i8, ptr %first, i64 %position
  %octet = load i8, ptr %place
  %wide = zext i8 %octet to i64
  %changed = xor i64 %state, %wide
  %new = mul i64 %changed, 1099511628211
  %next = add i64 %position, 1
  br label %loop
end:
  %hash = call i64 @mix(i64 %state)
  ret i64 %hash
}

; The standard hash of a value: of its octets in a String, of its number in a number, and of
; its word in any other value. It is never 0.
define internal i64 @hash_of(i64 %word) {
  %bit = and i64 %word, 1
  %integer = icmp ne i64 %bit, 0
  br i1 %integer, label %identity, label %object
object:
  %is_text = call i1 @is_string(i64 %word)
  br i1 %is_text, label %text, label %not_text
not_text:
  %is_large = call i1 @is_integer(i64 %word)
  br i1 %is_large, label %number, label %not_integer
not_integer:
  %is_number = call i1 @is_number(i64 %word)
  br i1 %is_number, label %numeric, label %identity
numeric:
  %of_numeric = call i64 @hash_of_number(i64 %word)
  ret i64 %of_numeric
identity:
  %of_word = call i64 @mix(i64 %word)
  ret i64 %of_word
text:
  %string = inttoptr i64 %word to ptr
  %octets_place = getelementptr %String, ptr %string, i32 0, i32 1
  %octets = load i64, ptr %octets_place
  %first = getelementptr %String, ptr %string, i32 1
  %of_text = call i64 @hash_octets(ptr %first, i64 %octets)
  ret i64 %of_text
number:
  %large = inttoptr i64 %word to ptr
  %count_place = getelementptr %Integer, ptr %large, i32 0, i32 2
  %count = load i32, ptr %count_place
  %digits_place = getelementptr %Integer, ptr %large, i32 0, i32 3
  %digits = load ptr, ptr %digits_place
  %negated = sub i32 0, %count
  %negative = icmp slt i32 %count, 0
  %size = select i1 %negative, i32 %negated, i32 %count
  %wide_size = zext i32 %size to i64
  %digit_octets = shl i64 %wide_size, 3
  %of_number = call i64 @hash_octets(ptr %digits, i64 %digit_octets)
  ret i64 %of_number
}

; The hash of a number that is not an Integer. Equal numbers have the same one: a Float has
; that of its exact number, and a Complex without imaginary part, that of its real part.
define internal i64 @hash_of_number(i64 %word) {
  %is_float = call i1 @has_map(i64 %word, ptr @float_map)
  br i1 %is_float, label %float, label %pair
float:
  %exact = call i64 @exact(i64 %word)
  %special = icmp eq i64 %exact, 0
  br i1 %special, label %bits, label %finite
finite:
  %of_exact = call i64 @hash_of(i64 %exact)
  ret i64 %of_exact
bits:
  ; Every NaN is the same number.
  %number = call double @float_in(i64 %word)
  %is_nan = fcmp uno double %number, %number
  %all = bitcast double %number to i64
  %chosen = select i1 %is_nan, i64 1, i64 %all
  %of_bits = call i64 @mix(i64 %chosen)
  ret i64 %of_bits
pair:
  %object = inttoptr i64 %word to ptr
  %first_place = getelementptr %Pair, ptr %object, i32 0, i32 1
  %second_place = getelementptr %Pair, ptr %object, i32 0, i32 2
  %first = load i64, ptr %first_place
  %second = load i64, ptr %second_place
  %of_first = call i64 @hash_of(i64 %first)
  %is_real = call i1 @equal_numbers(i64 %second, i64 1)
  br i1 %is_real, label %real, label %both
real:
  ret i64 %of_first
both:
  %of_second = call i64 @hash_of(i64 %second)
  %product = mul i64 %of_first, 31
  %joined = add i64 %product, %of_second
  %of_both = call i64 @mix(i64 %joined)
  ret i64 %of_both
}

; A Map or an IdentityMap, as `map` says.
define internal i64 @new_table(ptr %map) {
  %table = call ptr @allocate(i64 80)
  store ptr %map, ptr %table
  %word = ptrtoint ptr %table to i64
  ret i64 %word
}

; A Map or an IdentityMap whose parent is `factory`.
define internal i64 @child_table(i64 %factory, ptr %standard) {
  %map = call ptr @collection_map(i64 %factory, ptr %standard)
  %table = call i64 @new_table(ptr %map)
  ret i64 %table
}

; Changes the parent of a new Array or Bytes, which has no slots, to `factory`.
define internal i64 @adopt(i64 %word, i64 %factory) {
  %object = inttoptr i64 %word to ptr
  %standard = load ptr, ptr %object
  %map = call ptr @collection_map(i64 %factory, ptr %standard)
  store ptr %map, ptr %object
  ret i64 %word
}

; The map of the collections without slots and with the parent `factory`, which is the
; standard object that `standard` has as parent, or delegates to it. Another map is the
; sibling of that of the other children of `factory`: no object delegates to two of those
; standard objects, so there is only one.
define internal ptr @collection_map(i64 %factory, ptr %standard) {
  %maker = load i64, ptr %standard
  %fixed = icmp eq i64 %factory, %maker
  br i1 %fixed, label %same, label %derived
same:
  ret ptr %standard
derived:
  %children = call ptr @child_map(i64 %factory)
  %place = getelementptr %Map, ptr %children, i32 0, i32 5
  %known = load atomic ptr, ptr %place monotonic, align 8
  %unknown = icmp eq ptr %known, null
  br i1 %unknown, label %create, label %found
found:
  ret ptr %known
create:
  %kind_place = getelementptr %Map, ptr %standard, i32 0, i32 1
  %kind = load i64, ptr %kind_place
  %new = call ptr @new_map(i64 %factory, i64 %kind, ptr null, ptr null, i64 0, ptr null)
  store atomic ptr %new, ptr %place release, align 8
  ret ptr %new
}

; Whether the value is a Map of this kind. Fails when it is not.
define internal i1 @require_table(i64 %word, i64 %wanted) {
  %kind = call i64 @kind_of(i64 %word)
  %is_table = icmp eq i64 %kind, %wanted
  br i1 %is_table, label %done, label %reject
done:
  ret i1 true
reject:
  call void @fail(ptr @table_message)
  ret i1 false
}

; Whether `key` is the one of an entry, which is 0 when the entry was removed. An IdentityMap
; compares them as `===`, and a Map as `==`, as the map of the table says. Only NaN, and a
; Complex that has it, are not equal to themselves.
define internal i1 @same_key(i64 %key, i64 %stored, ptr %table_map) {
  %same = icmp eq i64 %key, %stored
  br i1 %same, label %itself, label %other
itself:
  %map = call ptr @map_of(i64 %key)
  %is_float = icmp eq ptr %map, @float_map
  %is_complex = icmp eq ptr %map, @complex_map
  %can_differ = or i1 %is_float, %is_complex
  br i1 %can_differ, label %compare, label %equal
other:
  %removed = icmp eq i64 %stored, 0
  br i1 %removed, label %different, label %present
present:
  %text = call i1 @is_string(i64 %key)
  br i1 %text, label %texts, label %compare
texts:
  %same_text = call i1 @same_string(i64 %key, i64 %stored)
  ret i1 %same_text
compare:
  %kind_place = getelementptr %Map, ptr %table_map, i32 0, i32 1
  %all = load i64, ptr %kind_place
  %kind = and i64 %all, 15
  %by_identity = icmp eq i64 %kind, 2
  br i1 %by_identity, label %identity, label %value
identity:
  %identical = call i1 @identical(i64 %key, i64 %stored)
  ret i1 %identical
value:
  %answer = call i1 @same_value(i64 %key, i64 %stored)
  ret i1 %answer
equal:
  ret i1 true
different:
  ret i1 false
}

; The number of the entry with the key, or -1.
define internal i64 @find_entry(ptr %table, i64 %key, i64 %hash) {
start:
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %empty = icmp eq i64 %capacity, 0
  br i1 %empty, label %absent, label %search
search:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %positions = load ptr, ptr %positions_place
  %count = shl i64 %capacity, 1
  %mask = sub i64 %count, 1
  %first = lshr i64 %hash, 1
  %table_map = load ptr, ptr %table
  br label %loop
loop:
  %attempt = phi i64 [ %first, %search ], [ %next, %other ]
  %position = and i64 %attempt, %mask
  %place = getelementptr i64, ptr %positions, i64 %position
  %known = load i64, ptr %place
  %free = icmp eq i64 %known, 0
  br i1 %free, label %absent, label %compare
compare:
  %index = sub i64 %known, 1
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %stored_hash = load i64, ptr %hash_place
  %same_hash = icmp eq i64 %stored_hash, %hash
  br i1 %same_hash, label %candidate, label %other
candidate:
  %stored = load i64, ptr %entry
  %same = call i1 @same_key(i64 %key, i64 %stored, ptr %table_map)
  br i1 %same, label %found, label %other
other:
  %next = add i64 %attempt, 1
  br label %loop
found:
  ret i64 %index
absent:
  ret i64 -1
}

; The object where a value finds a slot that every value has. The site remembers it.
define internal i64 @owner_of(ptr %site, i64 %word, ptr %name) {
  %map = call ptr @map_of(i64 %word)
  %known_map = load ptr, ptr %site
  %same_map = icmp eq ptr %map, %known_map
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %known_epoch = load i64, ptr %epoch_place
  %same_epoch = icmp eq i64 %epoch, %known_epoch
  %known = and i1 %same_map, %same_epoch
  br i1 %known, label %answer, label %search
search:
  call i1 @find(ptr %site, i64 %word, ptr %name)
  br label %answer
answer:
  %owner_place = getelementptr %Site, ptr %site, i32 0, i32 2
  %owner = load i64, ptr %owner_place
  %own = icmp eq i64 %owner, 0
  %object = select i1 %own, i64 %word, i64 %owner
  ret i64 %object
}

; Whether a key has a `hash` or a `==` that are not those of `Object`. The Strings and the
; numbers have standard ones that the runtime knows. The names are those of the slots.
define internal i1 @is_special(i64 %word, ptr %name, ptr %equal) {
  %text = call i1 @is_string(i64 %word)
  br i1 %text, label %no, label %other
other:
  %number = call i1 @is_number(i64 %word)
  br i1 %number, label %no, label %object
object:
  %domain = load ptr, ptr @domain
  %hash_site = getelementptr %Domain, ptr %domain, i32 0, i32 2
  %hash_owner = call i64 @owner_of(ptr %hash_site, i64 %word, ptr %name)
  %standard_hash = icmp eq i64 %hash_owner, ptrtoint (ptr @object to i64)
  br i1 %standard_hash, label %equality, label %yes
equality:
  %equality_site = getelementptr %Domain, ptr %domain, i32 0, i32 3
  %equality_owner = call i64 @owner_of(ptr %equality_site, i64 %word, ptr %equal)
  %standard = icmp eq i64 %equality_owner, ptrtoint (ptr @object to i64)
  br i1 %standard, label %no, label %yes
yes:
  ret i1 true
no:
  ret i1 false
}

; The hash of a key and the number of its entry, or -1. The hash is 0 when the search is
; left. The prelude searches the keys with their own `hash` or `==`. An IdentityMap has none.
define internal {i64, i64} @find_key(i64 %word, i64 %key, ptr %name, ptr %equal) {
  %table = inttoptr i64 %word to ptr
  %kind = call i64 @kind_of(i64 %word)
  %identity = icmp eq i64 %kind, 2
  br i1 %identity, label %standard, label %classify
classify:
  %special = call i1 @is_special(i64 %key, ptr %name, ptr %equal)
  br i1 %special, label %own, label %standard
standard:
  %hash = call i64 @hash_of(i64 %key)
  %index = call i64 @find_entry(ptr %table, i64 %key, i64 %hash)
  %first = insertvalue {i64, i64} zeroinitializer, i64 %hash, 0
  %both = insertvalue {i64, i64} %first, i64 %index, 1
  ret {i64, i64} %both
own:
  %found = call i64 @seek(i64 %word, i64 %key)
  %left = icmp eq i64 %found, 0
  br i1 %left, label %leave, label %read
leave:
  ret {i64, i64} zeroinitializer
read:
  ; An Array with the position that `@candidate` answered, and the hash.
  %position = call i64 @element(i64 %found, i64 1)
  %own_hash = call i64 @element(i64 %found, i64 3)
  %absent = icmp slt i64 %position, 0
  %words = ashr i64 %position, 1
  %number = sdiv i64 %words, 3
  %own_index = select i1 %absent, i64 -1, i64 %number
  %own_first = insertvalue {i64, i64} zeroinitializer, i64 %own_hash, 0
  %own_both = insertvalue {i64, i64} %own_first, i64 %own_index, 1
  ret {i64, i64} %own_both
}

; Where the search of a hash starts among the positions. A hash that is an object is a large
; Integer of the program.
define internal i64 @start_of(i64 %hash) {
  %bit = and i64 %hash, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %word, label %large, !prof !0
word:
  %start = lshr i64 %hash, 1
  ret i64 %start
large:
  %mixed = call i64 @hash_of(i64 %hash)
  %other = lshr i64 %mixed, 1
  ret i64 %other
}

; The position, among the words of the entries, of the first entry with this hash after the
; position `after`, or -1, both as Integers of the program: entry i is the word 6*i+1. The
; entries with the same hash are found in the order in which they were added, because each
; one takes the next free place and `@rebuild` keeps the order.
define internal i64 @candidate(i64 %word, i64 %hash, i64 %after) {
start:
  %table = inttoptr i64 %word to ptr
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %empty = icmp eq i64 %capacity, 0
  br i1 %empty, label %absent, label %search
search:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %positions = load ptr, ptr %positions_place
  %count = shl i64 %capacity, 1
  %mask = sub i64 %count, 1
  %first = call i64 @start_of(i64 %hash)
  br label %loop
loop:
  %attempt = phi i64 [ %first, %search ], [ %next, %other ]
  %place_number = and i64 %attempt, %mask
  %place = getelementptr i64, ptr %positions, i64 %place_number
  %known = load i64, ptr %place
  %free = icmp eq i64 %known, 0
  br i1 %free, label %absent, label %compare
compare:
  %index = sub i64 %known, 1
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %stored = load i64, ptr %entry
  %removed = icmp eq i64 %stored, 0
  br i1 %removed, label %other, label %hashes
hashes:
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %stored_hash = load i64, ptr %hash_place
  %same_word = icmp eq i64 %stored_hash, %hash
  br i1 %same_word, label %ordered, label %numbers
numbers:
  %same_number = call i1 @same_integer(i64 %stored_hash, i64 %hash)
  br i1 %same_number, label %ordered, label %other
ordered:
  %words = mul i64 %index, 6
  %position = add i64 %words, 1
  %earlier = icmp sle i64 %position, %after
  br i1 %earlier, label %other, label %found
other:
  %next = add i64 %attempt, 1
  br label %loop
found:
  ret i64 %position
absent:
  ret i64 -1
}

; Adds `change`, 1 or -1, to how many comparisons of the keys of a Map run now.
define internal i64 @hold(i64 %word, i64 %change) {
  %table = inttoptr i64 %word to ptr
  %place = getelementptr %Table, ptr %table, i32 0, i32 6
  %held = load i64, ptr %place
  %number = call i64 @number_of(i64 %change)
  %now = add i64 %held, %number
  store i64 %now, ptr %place
  ret i64 ptrtoint (ptr @null to i64)
}

; Whether the entries of a Map can change now. Fails when they cannot.
define internal i1 @require_changeable(i64 %word) {
  %frozen = call i1 @is_frozen(i64 %word)
  br i1 %frozen, label %reject, label %thawed
reject:
  call void @fail(ptr @frozen_message)
  ret i1 false
thawed:
  %table = inttoptr i64 %word to ptr
  %place = getelementptr %Table, ptr %table, i32 0, i32 6
  %held = load i64, ptr %place
  %idle = icmp eq i64 %held, 0
  br i1 %idle, label %done, label %busy
busy:
  call void @fail(ptr @comparing_message)
  ret i1 false
done:
  ret i1 true
}

; Writes an entry after the used ones, which has place, and its number in the first free
; position for its hash.
define internal void @write_entry(ptr %table, i64 %key, i64 %hash, i64 %value) {
start:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %entry = getelementptr %Entry, ptr %entries, i64 %used
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  store i64 %key, ptr %entry
  store i64 %hash, ptr %hash_place
  store i64 %value, ptr %value_place
  %number = add i64 %used, 1
  store i64 %number, ptr %used_place
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %positions = load ptr, ptr %positions_place
  %count = shl i64 %capacity, 1
  %mask = sub i64 %count, 1
  %first = call i64 @start_of(i64 %hash)
  br label %loop
loop:
  %attempt = phi i64 [ %first, %start ], [ %next, %taken ]
  %position = and i64 %attempt, %mask
  %place = getelementptr i64, ptr %positions, i64 %position
  %known = load i64, ptr %place
  %free = icmp eq i64 %known, 0
  br i1 %free, label %done, label %taken
taken:
  %next = add i64 %attempt, 1
  br label %loop
done:
  store i64 %number, ptr %place
  ret void
}

; Gives the Map new entries, without the removed ones. There is place for twice as many
; when at least half of them remain.
define internal void @rebuild(ptr %table) {
start:
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %positions_place = getelementptr %Table, ptr %table, i32 0, i32 5
  %twice_size = shl i64 %size, 1
  %grows = icmp sge i64 %twice_size, %capacity
  %twice = shl i64 %capacity, 1
  %wanted = select i1 %grows, i64 %twice, i64 %capacity
  %small = icmp slt i64 %wanted, 8
  %new_capacity = select i1 %small, i64 8, i64 %wanted
  %bytes = mul i64 %new_capacity, 24
  %new_entries = call ptr @allocate(i64 %bytes)
  ; The collector does not read the positions, and they do not come with zeros.
  %position_bytes = mul i64 %new_capacity, 16
  %memory = call ptr @GC_malloc_atomic(i64 %position_bytes)
  %positions = call ptr @require_memory(ptr %memory)
  call void @llvm.memset.p0.i64(ptr %positions, i8 0, i64 %position_bytes, i1 false)
  store ptr %new_entries, ptr %entries_place
  store i64 0, ptr %used_place
  store i64 %new_capacity, ptr %capacity_place
  store ptr %positions, ptr %positions_place
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %continue ]
  %ended = icmp eq i64 %index, %used
  br i1 %ended, label %done, label %visit
visit:
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %key = load i64, ptr %entry
  %removed = icmp eq i64 %key, 0
  br i1 %removed, label %continue, label %copy
copy:
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %hash = load i64, ptr %hash_place
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  %value = load i64, ptr %value_place
  call void @write_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  br label %continue
continue:
  %next = add i64 %index, 1
  br label %loop
done:
  ret void
}

; Adds an entry with a key that the Map does not have.
define internal void @add_entry(ptr %table, i64 %key, i64 %hash, i64 %value) {
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %capacity_place = getelementptr %Table, ptr %table, i32 0, i32 4
  %capacity = load i64, ptr %capacity_place
  %full = icmp eq i64 %used, %capacity
  br i1 %full, label %grow, label %add
grow:
  call void @rebuild(ptr %table)
  br label %add
add:
  call void @write_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %more = add i64 %size, 1
  store i64 %more, ptr %size_place
  ret void
}

; Adds an entry of `%{...}`, whose keys must be different. `name` is that of the slot `hash`,
; and `equal` that of `==`.
define internal i1 @define(i64 %word, i64 %key, i64 %value, ptr %name, ptr %equal) {
  %table = inttoptr i64 %word to ptr
  %found = call {i64, i64} @find_key(i64 %word, i64 %key, ptr %name, ptr %equal)
  %hash = extractvalue {i64, i64} %found, 0
  %index = extractvalue {i64, i64} %found, 1
  %failed = icmp eq i64 %hash, 0
  br i1 %failed, label %left, label %find
left:
  ret i1 false
find:
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %add, label %reject
add:
  call void @add_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  ret i1 true
reject:
  call void @fail(ptr @key_message)
  ret i1 false
}

; The functions from here, and those of `Strings.ll` to `@concat`, are for the prelude. The Integers that they
; receive and answer are those of the program. Only the ones that answer the size of an
; Array, a String or a Bytes, and those that receive the kind of a Map, check the value, and only the prelude checks the positions.

; The size of an Array.
define internal i64 @length(i64 %word) {
  %kind = call i64 @kind_of(i64 %word)
  %is_array = icmp eq i64 %kind, 6
  br i1 %is_array, label %answer, label %reject
answer:
  %array = inttoptr i64 %word to ptr
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %twice = shl i64 %size, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
reject:
  call void @fail(ptr @array_message)
  ret i64 0
}

define internal ptr @element_place(i64 %word, i64 %index) {
  %bit = and i64 %index, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %find, label %reject, !prof !0
find:
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %position = ashr i64 %index, 1
  %place = getelementptr i64, ptr %elements, i64 %position
  ret ptr %place
reject:
  call void @stop(ptr @large_message)
  unreachable
}

define internal i64 @element(i64 %word, i64 %index) {
  %place = call ptr @element_place(i64 %word, i64 %index)
  %value = load i64, ptr %place
  ret i64 %value
}

define internal i64 @replace(i64 %word, i64 %index, i64 %value) {
  %place = call ptr @element_place(i64 %word, i64 %index)
  store i64 %value, ptr %place
  ret i64 %value
}

; The position of the key of an entry among the words of the entries of a Map, or -1. Its
; hash and its value are the next ones, and `@element` reads them. `name` is that of the
; slot `hash`, and `equal` that of `==`.
define internal i64 @search(i64 %word, i64 %key, i64 %integer_kind, ptr %name, ptr %equal) {
  %wanted = call i64 @number_of(i64 %integer_kind)
  %valid = call i1 @require_table(i64 %word, i64 %wanted)
  br i1 %valid, label %find, label %left
left:
  ret i64 0
find:
  %found = call {i64, i64} @find_key(i64 %word, i64 %key, ptr %name, ptr %equal)
  %hash = extractvalue {i64, i64} %found, 0
  %index = extractvalue {i64, i64} %found, 1
  %failed = icmp eq i64 %hash, 0
  br i1 %failed, label %left, label %hashed
hashed:
  %absent = icmp slt i64 %index, 0
  %words = mul i64 %index, 6
  %position = add i64 %words, 1
  %answer = select i1 %absent, i64 -1, i64 %position
  ret i64 %answer
}

; Replaces the value of a key of a Map, or adds it.
define internal i64 @put(i64 %word, i64 %key, i64 %value, i64 %integer_kind, ptr %name, ptr %equal) {
  %wanted = call i64 @number_of(i64 %integer_kind)
  %valid = call i1 @require_table(i64 %word, i64 %wanted)
  br i1 %valid, label %find, label %left
left:
  ret i64 0
find:
  %table = inttoptr i64 %word to ptr
  %found = call {i64, i64} @find_key(i64 %word, i64 %key, ptr %name, ptr %equal)
  %hash = extractvalue {i64, i64} %found, 0
  %index = extractvalue {i64, i64} %found, 1
  %failed = icmp eq i64 %hash, 0
  br i1 %failed, label %left, label %hashed
hashed:
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %add, label %replace
add:
  %can_add = call i1 @require_changeable(i64 %word)
  br i1 %can_add, label %opened, label %left
opened:
  %open = call i1 @is_open(i64 %word)
  br i1 %open, label %append, label %full
full:
  call void @fail(ptr @full_message)
  ret i64 0
append:
  call void @add_entry(ptr %table, i64 %key, i64 %hash, i64 %value)
  ret i64 %value
replace:
  %can_replace = call i1 @require_changeable(i64 %word)
  br i1 %can_replace, label %write, label %left
write:
  ; The entries are read after the search, which can run code of the program.
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %place = getelementptr %Entry, ptr %entries, i64 %index, i32 2
  store i64 %value, ptr %place
  ret i64 %value
}

; Removes the entry at a position that `@search` answered.
define internal i64 @erase(i64 %word, i64 %position) {
  %changeable = call i1 @require_changeable(i64 %word)
  br i1 %changeable, label %remove, label %left
left:
  ret i64 0
remove:
  %entry = call ptr @element_place(i64 %word, i64 %position)
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  store i64 0, ptr %entry
  store i64 0, ptr %value_place
  %table = inttoptr i64 %word to ptr
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %less = sub i64 %size, 1
  store i64 %less, ptr %size_place
  ret i64 ptrtoint (ptr @null to i64)
}

; How many entries a Map has.
define internal i64 @associations(i64 %word, i64 %integer_kind) {
  %wanted = call i64 @number_of(i64 %integer_kind)
  %valid = call i1 @require_table(i64 %word, i64 %wanted)
  br i1 %valid, label %answer, label %left
left:
  ret i64 0
answer:
  %table = inttoptr i64 %word to ptr
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %twice = shl i64 %size, 1
  %integer = or i64 %twice, 1
  ret i64 %integer
}

; A new Map with the entries of another one, and their hashes. It does not compare the keys.
define internal i64 @copy_table(i64 %word) {
start:
  %copy = call i64 @new_table(ptr @table_map)
  %target = inttoptr i64 %copy to ptr
  %table = inttoptr i64 %word to ptr
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %continue ]
  %ended = icmp eq i64 %index, %used
  br i1 %ended, label %done, label %visit
visit:
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %key = load i64, ptr %entry
  %removed = icmp eq i64 %key, 0
  br i1 %removed, label %continue, label %add
add:
  %hash_place = getelementptr %Entry, ptr %entry, i32 0, i32 1
  %hash = load i64, ptr %hash_place
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  %value = load i64, ptr %value_place
  call void @add_entry(ptr %target, i64 %key, i64 %hash, i64 %value)
  br label %continue
continue:
  %next = add i64 %index, 1
  br label %loop
done:
  ret i64 %copy
}

; An Array with each key of a Map and, after it, its value.
define internal i64 @pairs(i64 %word) {
start:
  %table = inttoptr i64 %word to ptr
  %entries_place = getelementptr %Table, ptr %table, i32 0, i32 1
  %entries = load ptr, ptr %entries_place
  %used_place = getelementptr %Table, ptr %table, i32 0, i32 2
  %used = load i64, ptr %used_place
  %size_place = getelementptr %Table, ptr %table, i32 0, i32 3
  %size = load i64, ptr %size_place
  %count = shl i64 %size, 1
  %array = call i64 @new_array(i64 %count)
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %continue ]
  %ended = icmp eq i64 %index, %used
  br i1 %ended, label %done, label %visit
visit:
  %entry = getelementptr %Entry, ptr %entries, i64 %index
  %key = load i64, ptr %entry
  %removed = icmp eq i64 %key, 0
  br i1 %removed, label %continue, label %add
add:
  %value_place = getelementptr %Entry, ptr %entry, i32 0, i32 2
  %value = load i64, ptr %value_place
  call void @append(i64 %array, i64 %key)
  call void @append(i64 %array, i64 %value)
  br label %continue
continue:
  %next = add i64 %index, 1
  br label %loop
done:
  ret i64 %array
}
