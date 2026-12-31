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
; Modules, the methods that a message finds, Arrays, and the arguments of a call.

; The object of a module that starts, whose slots are the variables in `context`.
define internal i64 @new_module(ptr %state, ptr %context) {
  %object = call ptr @allocate(i64 32)
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %map = call ptr @new_map(i64 ptrtoint (ptr @execution_context to i64), i64 10, ptr null, ptr null, i64 0, ptr null)
  store ptr %map, ptr %object
  store ptr %context, ptr %slots_place
  %word = ptrtoint ptr %object to i64
  store i64 %word, ptr %state
  ret i64 %word
}

; The state of a module in a domain, which exists since the first time.
define internal ptr @state_of(ptr %domain, ptr %module) {
  %number_place = getelementptr %Module, ptr %module, i32 0, i32 1
  %number = load i64, ptr %number_place
  %place = getelementptr %Domain, ptr %domain, i32 0, i32 5, i64 %number
  %known = load ptr, ptr %place
  %absent = icmp eq ptr %known, null
  br i1 %absent, label %create, label %done
create:
  %size_place = getelementptr %Module, ptr %module, i32 0, i32 2
  %size = load i64, ptr %size_place
  %new = call ptr @allocate(i64 %size)
  store ptr %new, ptr %place
  ret ptr %new
done:
  ret ptr %known
}

; Makes a variable that a module has just created a slot of its object. `position` is
; that of the variable in the context. This happens once, so `@epoch` always changes.
define internal void @publish(i64 %word, ptr %name, i64 %position) {
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %count = add i64 %position, 1
  %new = call ptr @extended(ptr %map, ptr %name, i64 10, i64 %count)
  store ptr %new, ptr %object
  %epoch = load i64, ptr @epoch
  %next = add i64 %epoch, 1
  store i64 %next, ptr @epoch
  ret void
}

; The object of a module in this domain, where it runs when it has none. The code stores the
; object before anything else, and a module that is left loses it.
define internal i64 @import(ptr %module) {
  %domain = load ptr, ptr @domain
  %state = call ptr @state_of(ptr %domain, ptr %module)
  %known = load i64, ptr %state
  %absent = icmp eq i64 %known, 0
  br i1 %absent, label %start, label %done
start:
  %code = load ptr, ptr %module
  %answer = call i64 %code()
  %left = icmp eq i64 %answer, 0
  br i1 %left, label %forget, label %ready
forget:
  store i64 0, ptr %state
  ret i64 0
ready:
  %instance = load i64, ptr %state
  ret i64 %instance
done:
  ret i64 %known
}

; The same for the module in a position of `@modules`, an Integer.
define internal i64 @import_module(i64 %position) {
  %index = call i64 @number_of(i64 %position)
  %place = getelementptr ptr, ptr @modules, i64 %index
  %module = load ptr, ptr %place
  %object = call i64 @import(ptr %module)
  ret i64 %object
}

; What reading a slot of `owner` with this value answers: a Closure becomes a new
; one for `receiver`, with the same slots.
define internal i64 @read_value(i64 %value, i64 %receiver, i64 %owner) {
  %kind = call i64 @kind_of(i64 %value)
  %is_closure = icmp eq i64 %kind, 1
  br i1 %is_closure, label %extract, label %done
extract:
  %stored = inttoptr i64 %value to ptr
  %code_place = getelementptr %Closure, ptr %stored, i32 0, i32 1
  %context_place = getelementptr %Closure, ptr %stored, i32 0, i32 2
  %code = load ptr, ptr %code_place
  %context = load ptr, ptr %context_place
  %new = call i64 @new_closure(ptr %code, ptr %context, i64 %receiver, i64 %owner)
  %map = load ptr, ptr %stored
  %plain = icmp eq ptr %map, @closure_map
  br i1 %plain, label %extracted, label %copy
copy:
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %object = inttoptr i64 %new to ptr
  %slots_place = getelementptr %Object, ptr %stored, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %new_slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  store ptr %slots, ptr %new_slots_place
  store ptr %map, ptr %object
  call void @reserve(ptr %object, i64 %count, i64 %count)
  br label %extracted
extracted:
  ret i64 %new
done:
  ret i64 %value
}

; Reads a slot of a value or of its parents, without a site, or answers 0 when it fails.
define internal i64 @read_slot(i64 %receiver, ptr %name) cold {
  %place = call {i64, i64} @lookup(i64 %receiver, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail(ptr %name)
  ret i64 0
found:
  %value = call i64 @own(i64 %owner, ptr %name)
  %answer = call i64 @read_value(i64 %value, i64 %receiver, i64 %owner)
  ret i64 %answer
}

; The Closure that a call of `target` runs, or 0, and the object where it was found as a
; method, which is 0 when `target` runs itself. The names are those of the slots `call`
; and `construct`. What the standard `call` does is here, without running it. The site
; remembers the slot for objects with the same map.
define internal {i64, i64} @callable(ptr %site, i64 %target, ptr %call, ptr %construct) {
  %map = call ptr @map_of(i64 %target)
  %known_map = load ptr, ptr %site
  %same_map = icmp eq ptr %map, %known_map
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %known_epoch = load i64, ptr %epoch_place
  %same_epoch = icmp eq i64 %epoch, %known_epoch
  %known = and i1 %same_map, %same_epoch
  br i1 %known, label %method, label %search
search:
  %place = call {i64, i64} @lookup(i64 %target, ptr %call)
  %caller = extractvalue {i64, i64} %place, 0
  %inherited = icmp eq i64 %caller, ptrtoint (ptr @object to i64)
  br i1 %inherited, label %standard, label %found
standard:
  %kind = call i64 @kind_of(i64 %target)
  %is_closure = icmp eq i64 %kind, 1
  br i1 %is_closure, label %itself, label %object
itself:
  %function = insertvalue {i64, i64} zeroinitializer, i64 %target, 0
  ret {i64, i64} %function
object:
  %maker_place = call {i64, i64} @lookup(i64 %target, ptr %construct)
  br label %found
found:
  %slot = phi {i64, i64} [ %place, %search ], [ %maker_place, %object ]
  %slot_owner = extractvalue {i64, i64} %slot, 0
  %slot_index = extractvalue {i64, i64} %slot, 1
  %own = icmp eq i64 %slot_owner, %target
  %remembered = select i1 %own, i64 0, i64 %slot_owner
  call i1 @remember(ptr %site, i64 %target, i64 %remembered, i64 %slot_index)
  br label %method
method:
  %answer = call {i64, i64} @remembered_method(ptr %site, i64 %target)
  ret {i64, i64} %answer
}

; The Closure in the slot that the site remembers for `receiver`, or 0 when it is another
; value, and the object that has the slot.
define internal {i64, i64} @remembered_method(ptr %site, i64 %receiver) {
  %owner_place = getelementptr %Site, ptr %site, i32 0, i32 2
  %index_place = getelementptr %Site, ptr %site, i32 0, i32 3
  %known_owner = load i64, ptr %owner_place
  %index = load i64, ptr %index_place
  %is_own = icmp eq i64 %known_owner, 0
  %owner = select i1 %is_own, i64 %receiver, i64 %known_owner
  %owner_object = inttoptr i64 %owner to ptr
  %slots_place = getelementptr %Object, ptr %owner_object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %value_place = getelementptr i64, ptr %slots, i64 %index
  %value = load i64, ptr %value_place
  %value_kind = call i64 @kind_of(i64 %value)
  %runs = icmp eq i64 %value_kind, 1
  br i1 %runs, label %answer, label %reject
answer:
  %first = insertvalue {i64, i64} zeroinitializer, i64 %value, 0
  %both = insertvalue {i64, i64} %first, i64 %owner, 1
  ret {i64, i64} %both
reject:
  call void @fail(ptr @method_message)
  ret {i64, i64} zeroinitializer
}

; The same for the message `name`, which the site can have remembered or not.
define internal {i64, i64} @method(ptr %site, i64 %receiver, ptr %name) {
  %map = call ptr @map_of(i64 %receiver)
  %known_map = load ptr, ptr %site
  %same_map = icmp eq ptr %map, %known_map
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %known_epoch = load i64, ptr %epoch_place
  %same_epoch = icmp eq i64 %epoch, %known_epoch
  %known = and i1 %same_map, %same_epoch
  br i1 %known, label %method, label %search
search:
  %found = call i1 @find(ptr %site, i64 %receiver, ptr %name)
  br i1 %found, label %method, label %absent
absent:
  ret {i64, i64} zeroinitializer
method:
  %answer = call {i64, i64} @remembered_method(ptr %site, i64 %receiver)
  ret {i64, i64} %answer
}

; Whether the standard `construct` can create an object with this parent.
define internal i1 @constructs(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %simple = icmp eq ptr %map, @value_map
  %text = icmp eq ptr %map, @string_map
  %number = call i1 @is_number(i64 %word)
  %no_slots = or i1 %simple, %text
  %fixed = or i1 %no_slots, %number
  %constructs = xor i1 %fixed, true
  ret i1 %constructs
}

; Changes the state of an object to that of `mark`. A map with `name` has it.
define internal void @restrict(i64 %word, ptr %name, i64 %mark) {
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %kind_place
  %new_kind = or i64 %kind, %mark
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %new = call ptr @extended(ptr %map, ptr %name, i64 %new_kind, i64 %count)
  store ptr %new, ptr %object
  ret void
}

; Makes the slots of the object the last ones, without changes.
define internal i64 @freeze(i64 %word) {
  %done = call i1 @is_frozen(i64 %word)
  br i1 %done, label %answer, label %change
change:
  call void @restrict(i64 %word, ptr @frozen_message, i64 16)
  br label %answer
answer:
  ret i64 %word
}

; Makes the slots of the object the last ones, which can change.
define internal i64 @close_slots(i64 %word) {
  %open = call i1 @is_open(i64 %word)
  br i1 %open, label %change, label %answer
change:
  call void @restrict(i64 %word, ptr @closed_name, i64 32)
  br label %answer
answer:
  ret i64 %word
}

; An Array without elements, with place for `capacity` of them after it.
define internal i64 @new_array(i64 %capacity) {
  %bytes = mul i64 %capacity, 8
  %size = add i64 %bytes, 48
  %array = call ptr @allocate(i64 %size)
  %elements = getelementptr %Array, ptr %array, i32 1
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  store ptr @array_map, ptr %array
  store ptr %elements, ptr %elements_place
  %word = ptrtoint ptr %array to i64
  ret i64 %word
}

; Adds an element to a new Array, which has place for it.
define internal void @append(i64 %word, i64 %value) {
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %place = getelementptr i64, ptr %elements, i64 %size
  store i64 %value, ptr %place
  %more = add i64 %size, 1
  store i64 %more, ptr %size_place
  ret void
}

; Adds the elements of `source` to a new Array, and leaves place for `rest` more.
define internal i1 @append_all(i64 %word, i64 %source, i64 %rest) {
  %length = call i64 @length(i64 %source)
  %failed = icmp eq i64 %length, 0
  br i1 %failed, label %reject, label %copy
reject:
  ret i1 false
copy:
  %count = ashr i64 %length, 1
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %total = add i64 %size, %count
  %capacity = add i64 %total, %rest
  %bytes = mul i64 %capacity, 8
  %new = call ptr @allocate(i64 %bytes)
  %old_bytes = mul i64 %size, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %new, ptr %elements, i64 %old_bytes, i1 false)
  %from = inttoptr i64 %source to ptr
  %from_place = getelementptr %Array, ptr %from, i32 0, i32 1
  %from_elements = load ptr, ptr %from_place
  %to = getelementptr i64, ptr %new, i64 %size
  %more_bytes = mul i64 %count, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %to, ptr %from_elements, i64 %more_bytes, i1 false)
  store ptr %new, ptr %elements_place
  store i64 %total, ptr %size_place
  ret i1 true
}

; An Array with the arguments of a function after the first `skipped`. `length` is the
; word with their number, and `registers` has those that are in registers.
define internal i64 @array_of(i64 %length, ptr %registers, i64 %skipped) {
  %all = lshr i64 %length, 1
  %width = load i64, ptr @width
  %fits = icmp ule i64 %all, %width
  %fiber = load ptr, ptr @active
  %given_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 11
  %memory = load ptr, ptr %given_place
  %source = select i1 %fits, ptr %registers, ptr %memory
  %first = getelementptr i64, ptr %source, i64 %skipped
  %left = sub i64 %all, %skipped
  %some = icmp sgt i64 %left, 0
  %count = select i1 %some, i64 %left, i64 0
  %word = call i64 @new_array(i64 %count)
  %array = inttoptr i64 %word to ptr
  %elements = getelementptr %Array, ptr %array, i32 1
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %bytes = mul i64 %count, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %elements, ptr %first, i64 %bytes, i1 false)
  store i64 %count, ptr %size_place
  ret i64 %word
}

; The same, frozen.
define internal i64 @rest_of(i64 %length, ptr %registers, i64 %skipped) {
  %word = call i64 @array_of(i64 %length, ptr %registers, i64 %skipped)
  %array = inttoptr i64 %word to ptr
  store ptr @frozen_array_map, ptr %array
  ret i64 %word
}

; The elements of a new Array, with null after them up to the width.
define internal ptr @padded(i64 %word) {
  %array = inttoptr i64 %word to ptr
  %elements_place = getelementptr %Array, ptr %array, i32 0, i32 1
  %elements = load ptr, ptr %elements_place
  %size_place = getelementptr %Array, ptr %array, i32 0, i32 2
  %size = load i64, ptr %size_place
  %width = load i64, ptr @width
  %enough = icmp uge i64 %size, %width
  br i1 %enough, label %done, label %copy
done:
  ret ptr %elements
copy:
  %bytes = mul i64 %width, 8
  %new = call ptr @allocate(i64 %bytes)
  %used = mul i64 %size, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %new, ptr %elements, i64 %used, i1 false)
  br label %loop
loop:
  %index = phi i64 [ %size, %copy ], [ %next, %loop ]
  %place = getelementptr i64, ptr %new, i64 %index
  store i64 ptrtoint (ptr @null to i64), ptr %place
  %next = add i64 %index, 1
  %ended = icmp eq i64 %next, %width
  br i1 %ended, label %padded, label %loop
padded:
  ret ptr %new
}

; An Array with the arguments of a call in the order of the parameters of `code`. The last
; ones of `given` have the names in `labels`. Names are the same String when they are equal.
; Code that forwards its arguments receives them as they are, and takes the names from
; the `labels` of the fiber before anything else.
define internal i64 @arrange(ptr %code, i64 %given, ptr %labels) {
  %before = getelementptr i64, ptr %code, i64 -1
  %distance = load i64, ptr %before
  %parameters = getelementptr i8, ptr %code, i64 %distance
  %nameless = icmp eq i64 %distance, 0
  br i1 %nameless, label %reject, label %known
reject:
  call void @fail(ptr @names_message)
  ret i64 0
known:
  %forwards = icmp eq ptr %parameters, @forwarding
  br i1 %forwards, label %keep, label %measure
keep:
  %fiber = load ptr, ptr @active
  %labels_place = getelementptr %Fiber, ptr %fiber, i32 0, i32 12
  store ptr %labels, ptr %labels_place
  ret i64 %given
measure:
  %count = load i64, ptr %parameters
  %first = getelementptr i64, ptr %parameters, i64 1
  %named = load i64, ptr %labels
  %first_label = getelementptr i64, ptr %labels, i64 1
  %source = inttoptr i64 %given to ptr
  %size_place = getelementptr %Array, ptr %source, i32 0, i32 2
  %size = load i64, ptr %size_place
  %values_place = getelementptr %Array, ptr %source, i32 0, i32 1
  %values = load ptr, ptr %values_place
  %positional = sub i64 %size, %named
  %named_values = getelementptr i64, ptr %values, i64 %positional
  %fits = icmp ule i64 %positional, %count
  br i1 %fits, label %create, label %unknown
unknown:
  call void @fail(ptr @label_message)
  ret i64 0
create:
  %word = call i64 @new_array(i64 %count)
  %array = inttoptr i64 %word to ptr
  %elements = getelementptr %Array, ptr %array, i32 1
  %count_place = getelementptr %Array, ptr %array, i32 0, i32 2
  store i64 %count, ptr %count_place
  %bytes = mul i64 %positional, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %elements, ptr %values, i64 %bytes, i1 false)
  br label %fill
fill:
  %index = phi i64 [ %positional, %create ], [ %next, %absent ]
  %filled = icmp eq i64 %index, %count
  br i1 %filled, label %visit, label %absent
absent:
  %other_place = getelementptr %Parameter, ptr %first, i64 %index, i32 1
  %other = load i64, ptr %other_place
  %element_place = getelementptr i64, ptr %elements, i64 %index
  store i64 %other, ptr %element_place
  %next = add i64 %index, 1
  br label %fill
visit:
  %number = phi i64 [ 0, %fill ], [ %following, %found ]
  %ended = icmp eq i64 %number, %named
  br i1 %ended, label %done, label %label
label:
  %label_place = getelementptr i64, ptr %first_label, i64 %number
  %name = load i64, ptr %label_place
  br label %search
search:
  %position = phi i64 [ %positional, %label ], [ %after, %different ]
  %missing = icmp eq i64 %position, %count
  br i1 %missing, label %unknown, label %compare
compare:
  %parameter = getelementptr %Parameter, ptr %first, i64 %position
  %candidate = load i64, ptr %parameter
  %same = icmp eq i64 %candidate, %name
  br i1 %same, label %found, label %different
different:
  %after = add i64 %position, 1
  br label %search
found:
  %value_place = getelementptr i64, ptr %named_values, i64 %number
  %value = load i64, ptr %value_place
  %place = getelementptr i64, ptr %elements, i64 %position
  store i64 %value, ptr %place
  %following = add i64 %number, 1
  br label %visit
done:
  ret i64 %word
}

; Whether `each` accepts the value, which is null or 0. `name` is that of the slot `call`.
define internal i64 @accept(i64 %word, ptr %name) {
  %place = call {i64, i64} @lookup(i64 %word, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %accepted, label %check
check:
  %value = call i64 @own(i64 %owner, ptr %name)
  %kind = call i64 @kind_of(i64 %value)
  %is_closure = icmp eq i64 %kind, 1
  br i1 %is_closure, label %accepted, label %reject
accepted:
  ret i64 ptrtoint (ptr @null to i64)
reject:
  call void @fail(ptr @method_message)
  ret i64 0
}

; The parent of a value, or null for `Object`.
define internal i64 @parent(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %parent = load i64, ptr %map
  %root = icmp eq i64 %parent, 0
  %answer = select i1 %root, i64 ptrtoint (ptr @null to i64), i64 %parent
  ret i64 %answer
}
