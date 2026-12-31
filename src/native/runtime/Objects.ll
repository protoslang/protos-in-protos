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
; Maps of objects, and the slots of objects.
;
; Two threads can make maps at once from an object that crossed between them as itself, such as
; an ActorRef. So a new map is complete before the others can find it. When both make the same one,
; the objects of the two only have different maps, as if they had got their slots in another order.

; Where the maps made from an object or a map are: `place`, one of its fields, or a place of
; the current domain when every domain has that object or map.
define internal ptr @maps_place(ptr %place) {
  %word = load i64, ptr %place
  %bit = and i64 %word, 1
  %shared = icmp ne i64 %bit, 0
  br i1 %shared, label %private, label %own
own:
  ret ptr %place
private:
  %index = lshr i64 %word, 1
  %domain = load ptr, ptr @domain
  %other = getelementptr %Domain, ptr %domain, i32 0, i32 4, i64 %index
  ret ptr %other
}

; The map of any value.
define internal ptr @map_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %number, label %object
number:
  ret ptr @small_integer_map
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  ret ptr %map
}

; The number in the word of an Integer. The prelude checks what the functions receive, so
; another value is a defect here, and ends the program.
define internal i64 @number_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %answer, label %reject, !prof !0
answer:
  %number = ashr i64 %word, 1
  ret i64 %number
reject:
  call void @stop(ptr @large_message)
  unreachable
}

; The kind of a value, frozen or not.
define internal i64 @kind_of(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %integer, label %object
integer:
  ret i64 14
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  %place = getelementptr %Map, ptr %map, i32 0, i32 1
  %all = load i64, ptr %place
  %kind = and i64 %all, 15
  ret i64 %kind
}

define internal i1 @is_integer(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %integer, label %object
integer:
  ret i1 true
object:
  %address = inttoptr i64 %word to ptr
  %map = load ptr, ptr %address
  %small_map = icmp eq ptr %map, @small_integer_map
  %big_map = icmp eq ptr %map, @big_integer_map
  %answer = or i1 %small_map, %big_map
  ret i1 %answer
}

define internal i1 @is_number(i64 %word) {
  %kind = call i64 @kind_of(i64 %word)
  %answer = icmp eq i64 %kind, 14
  ret i1 %answer
}

; Whether a value has this map, which says the family of a number.
define internal i1 @has_map(i64 %word, ptr %wanted) {
  %map = call ptr @map_of(i64 %word)
  %answer = icmp eq ptr %map, %wanted
  ret i1 %answer
}

; Whether the slots, and the elements of an Array, cannot change.
define internal i1 @is_frozen(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %place
  %mark = and i64 %kind, 16
  %frozen = icmp ne i64 %mark, 0
  ret i1 %frozen
}

; Whether the object can gain and lose slots.
define internal i1 @is_open(i64 %word) {
  %map = call ptr @map_of(i64 %word)
  %place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %place
  %marks = and i64 %kind, 48
  %open = icmp eq i64 %marks, 0
  ret i1 %open
}

; Whether a name in a map is not that of a slot of the program.
define internal i1 @is_hidden(ptr %name) {
  %frozen = icmp eq ptr %name, @frozen_message
  %closed = icmp eq ptr %name, @closed_name
  %record = icmp eq ptr %name, @record_name
  %state = or i1 %frozen, %closed
  %hidden = or i1 %state, %record
  ret i1 %hidden
}

; The position of a slot in the objects with this map, or -1.
define internal i64 @index_of(ptr %first, ptr %name) {
start:
  br label %loop
loop:
  %map = phi ptr [ %first, %start ], [ %previous, %compare ]
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %empty = icmp eq ptr %previous, null
  br i1 %empty, label %absent, label %compare
compare:
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %last = load ptr, ptr %name_place
  %same = icmp eq ptr %last, %name
  br i1 %same, label %found, label %loop
found:
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %index = sub i64 %count, 1
  ret i64 %index
absent:
  ret i64 -1
}

; The first object with the slot, from `start` through its parents, or 0, and the
; position of the slot.
define internal {i64, i64} @lookup(i64 %start, ptr %name) {
begin:
  br label %loop
loop:
  %word = phi i64 [ %start, %begin ], [ %parent, %next ]
  %none = icmp eq i64 %word, 0
  br i1 %none, label %absent, label %object
object:
  %map = call ptr @map_of(i64 %word)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %found = icmp sge i64 %index, 0
  br i1 %found, label %present, label %next
next:
  %parent = load i64, ptr %map
  br label %loop
present:
  %owner = insertvalue {i64, i64} zeroinitializer, i64 %word, 0
  %answer = insertvalue {i64, i64} %owner, i64 %index, 1
  ret {i64, i64} %answer
absent:
  ret {i64, i64} zeroinitializer
}

; Remembers in the site that objects with the map of `receiver` find the slot there.
define internal i1 @remember(ptr %site, i64 %receiver, i64 %owner, i64 %index) {
  %map = call ptr @map_of(i64 %receiver)
  %epoch = load i64, ptr @epoch
  %epoch_place = getelementptr %Site, ptr %site, i32 0, i32 1
  %owner_place = getelementptr %Site, ptr %site, i32 0, i32 2
  %index_place = getelementptr %Site, ptr %site, i32 0, i32 3
  store ptr %map, ptr %site
  store i64 %epoch, ptr %epoch_place
  store i64 %owner, ptr %owner_place
  store i64 %index, ptr %index_place
  ret i1 true
}

; Finds the slot of `receiver`, or of its parents.
define internal i1 @find(ptr %site, i64 %receiver, ptr %name) {
  %place = call {i64, i64} @lookup(i64 %receiver, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %index = extractvalue {i64, i64} %place, 1
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail(ptr %name)
  ret i1 false
found:
  %own = icmp eq i64 %owner, %receiver
  %remembered = select i1 %own, i64 0, i64 %owner
  %done = call i1 @remember(ptr %site, i64 %receiver, i64 %remembered, i64 %index)
  ret i1 %done
}

; Finds the slot only in `receiver`, to change it.
define internal i1 @find_own(ptr %site, i64 %receiver, ptr %name) {
  %map = call ptr @map_of(i64 %receiver)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail_as(ptr %name, i64 ptrtoint (ptr @error to i64))
  ret i1 false
found:
  %frozen = call i1 @is_frozen(i64 %receiver)
  br i1 %frozen, label %reject, label %open
reject:
  call void @fail(ptr @frozen_message)
  ret i1 false
open:
  %done = call i1 @remember(ptr %site, i64 %receiver, i64 0, i64 %index)
  ret i1 %done
}

; Finds the slot only in the parents of `home`.
define internal i1 @find_super(ptr %site, i64 %home, ptr %name) {
  %map = call ptr @map_of(i64 %home)
  %parent = load i64, ptr %map
  %place = call {i64, i64} @lookup(i64 %parent, ptr %name)
  %owner = extractvalue {i64, i64} %place, 0
  %index = extractvalue {i64, i64} %place, 1
  %absent = icmp eq i64 %owner, 0
  br i1 %absent, label %missing, label %found
missing:
  call void @fail(ptr %name)
  ret i1 false
found:
  %done = call i1 @remember(ptr %site, i64 %home, i64 %owner, i64 %index)
  ret i1 %done
}

; The value of a slot of the object itself, or 0.
define internal i64 @own(i64 %word, ptr %name) {
  %map = call ptr @map_of(i64 %word)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %absent = icmp slt i64 %index, 0
  br i1 %absent, label %missing, label %found
missing:
  ret i64 0
found:
  %object = inttoptr i64 %word to ptr
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %index
  %value = load i64, ptr %place
  ret i64 %value
}

define internal ptr @new_map(i64 %parent, i64 %kind, ptr %previous, ptr %name, i64 %count, ptr %sibling) {
  %map = call ptr @allocate(i64 56)
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %sibling_place = getelementptr %Map, ptr %map, i32 0, i32 5
  store i64 %parent, ptr %map
  store i64 %kind, ptr %kind_place
  store ptr %previous, ptr %previous_place
  store ptr %name, ptr %name_place
  store i64 %count, ptr %count_place
  store ptr %sibling, ptr %sibling_place
  ret ptr %map
}

; The map with one more slot, and this kind and count.
define internal ptr @extended(ptr %map, ptr %name, i64 %kind, i64 %count) {
start:
  %field = getelementptr %Map, ptr %map, i32 0, i32 6
  %extended_place = call ptr @maps_place(ptr %field)
  %first = load atomic ptr, ptr %extended_place monotonic, align 8
  br label %loop
loop:
  %next = phi ptr [ %first, %start ], [ %sibling, %other ]
  %ended = icmp eq ptr %next, null
  br i1 %ended, label %create, label %compare
compare:
  %name_place = getelementptr %Map, ptr %next, i32 0, i32 3
  %last = load ptr, ptr %name_place
  %same = icmp eq ptr %last, %name
  br i1 %same, label %found, label %other
other:
  %sibling_place = getelementptr %Map, ptr %next, i32 0, i32 5
  %sibling = load ptr, ptr %sibling_place
  br label %loop
found:
  ret ptr %next
create:
  %parent = load i64, ptr %map
  %new = call ptr @new_map(i64 %parent, i64 %kind, ptr %map, ptr %name, i64 %count, ptr %first)
  store atomic ptr %new, ptr %extended_place release, align 8
  ret ptr %new
}

; The map of the objects without slots and with this parent. A number or a String
; does not remember it.
define internal ptr @child_map(i64 %parent) {
  %bit = and i64 %parent, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %value, label %classify
classify:
  %address = inttoptr i64 %parent to ptr
  %map = load ptr, ptr %address
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %marks = load i64, ptr %kind_place
  %kind = and i64 %marks, 15
  %number = icmp eq i64 %kind, 14
  %text = icmp eq ptr %map, @string_map
  %forgets = or i1 %number, %text
  br i1 %forgets, label %value, label %object
value:
  %other = call ptr @new_map(i64 %parent, i64 0, ptr null, ptr null, i64 0, ptr null)
  ret ptr %other
object:
  %pointer = inttoptr i64 %parent to ptr
  %field = getelementptr %Object, ptr %pointer, i32 0, i32 3
  %place = call ptr @maps_place(ptr %field)
  %known = load atomic ptr, ptr %place monotonic, align 8
  %unknown = icmp eq ptr %known, null
  br i1 %unknown, label %create, label %found
found:
  ret ptr %known
create:
  %new = call ptr @new_map(i64 %parent, i64 0, ptr null, ptr null, i64 0, ptr null)
  store atomic ptr %new, ptr %place release, align 8
  ret ptr %new
}

; An object with place for `capacity` slots after it.
define internal i64 @new_object(i64 %parent, i64 %capacity) {
  %map = call ptr @child_map(i64 %parent)
  %bytes = mul i64 %capacity, 8
  %size = add i64 %bytes, 32
  %object = call ptr @allocate(i64 %size)
  %slots = getelementptr %Object, ptr %object, i32 1
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %capacity_place = getelementptr %Object, ptr %object, i32 0, i32 2
  store ptr %map, ptr %object
  store ptr %slots, ptr %slots_place
  store i64 %capacity, ptr %capacity_place
  %word = ptrtoint ptr %object to i64
  ret i64 %word
}

define internal i64 @new_closure(ptr %code, ptr %context, i64 %this, i64 %home) {
  %closure = call ptr @allocate(i64 64)
  %code_place = getelementptr %Closure, ptr %closure, i32 0, i32 1
  %context_place = getelementptr %Closure, ptr %closure, i32 0, i32 2
  %this_place = getelementptr %Closure, ptr %closure, i32 0, i32 3
  %home_place = getelementptr %Closure, ptr %closure, i32 0, i32 4
  store ptr @closure_map, ptr %closure
  store ptr %code, ptr %code_place
  store ptr %context, ptr %context_place
  store i64 %this, ptr %this_place
  store i64 %home, ptr %home_place
  %word = ptrtoint ptr %closure to i64
  ret i64 %word
}

; Gives the object place for `capacity` slots.
define internal void @reserve(ptr %object, i64 %count, i64 %capacity) {
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %capacity_place = getelementptr %Object, ptr %object, i32 0, i32 2
  %old = load ptr, ptr %slots_place
  %size = mul i64 %capacity, 8
  %used = mul i64 %count, 8
  %new = call ptr @allocate(i64 %size)
  call void @llvm.memcpy.p0.p0.i64(ptr %new, ptr %old, i64 %used, i1 false)
  store ptr %new, ptr %slots_place
  store i64 %capacity, ptr %capacity_place
  ret void
}

; Adds a slot to an object. The step remembers the map of an object that could have it.
define internal i1 @create(ptr %step, i64 %word, ptr %name, i64 %value) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %reject, label %open
open:
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %known = load ptr, ptr %step
  %new_place = getelementptr %Step, ptr %step, i32 0, i32 1
  %same = icmp eq ptr %map, %known
  br i1 %same, label %add, label %search, !prof !0
search:
  %kind = call i64 @kind_of(i64 %word)
  %changes = call i1 @is_open(i64 %word)
  br i1 %changes, label %look, label %reject
reject:
  call void @fail(ptr @fixed_message)
  ret i1 false
look:
  %index = call i64 @index_of(ptr %map, ptr %name)
  %present = icmp sge i64 %index, 0
  br i1 %present, label %exists, label %absent
exists:
  call void @fail(ptr @exists_message)
  ret i1 false
absent:
  %is_module = icmp eq i64 %kind, 10
  br i1 %is_module, label %module, label %extend
module:
  call void @fail(ptr @module_message)
  ret i1 false
extend:
  %position = add i64 %count, 1
  %extended = call ptr @extended(ptr %map, ptr %name, i64 %kind, i64 %position)
  store ptr %map, ptr %step
  store ptr %extended, ptr %new_place
  br label %add
add:
  %new = load ptr, ptr %new_place
  %capacity_place = getelementptr %Object, ptr %object, i32 0, i32 2
  %capacity = load i64, ptr %capacity_place
  %fits = icmp slt i64 %count, %capacity
  br i1 %fits, label %store, label %grow, !prof !0
grow:
  %twice = mul i64 %count, 2
  %more = add i64 %twice, 2
  call void @reserve(ptr %object, i64 %count, i64 %more)
  br label %store
store:
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %count
  store i64 %value, ptr %place
  store ptr %new, ptr %object
  %children_place = getelementptr %Object, ptr %object, i32 0, i32 3
  %children = load ptr, ptr %children_place
  %alone = icmp eq ptr %children, null
  br i1 %alone, label %done, label %parent
parent:
  %epoch = load i64, ptr @epoch
  %next = add i64 %epoch, 1
  store i64 %next, ptr @epoch
  br label %done
done:
  ret i1 true
}

; A name as the Integer that the prelude has for it. The address of a String is the name of
; the slots that only a String names.
define internal i64 @name_number(i64 %word) {
  %number = or i64 %word, 1
  ret i64 %number
}

define internal ptr @name_of(i64 %number) {
  %half = call i64 @number_of(i64 %number)
  %word = shl i64 %half, 1
  %name = inttoptr i64 %word to ptr
  ret ptr %name
}

; An Array with each name that the code has, a String, and its number.
define internal i64 @known_names() {
start:
  %count = load i64, ptr @name_count
  %size = mul i64 %count, 2
  %array = call i64 @new_array(i64 %size)
  br label %loop
loop:
  %index = phi i64 [ 0, %start ], [ %next, %add ]
  %ended = icmp eq i64 %index, %count
  br i1 %ended, label %done, label %add
add:
  %entry = getelementptr %Name, ptr @names, i64 %index
  %text = load i64, ptr %entry
  %name_place = getelementptr %Name, ptr %entry, i32 0, i32 1
  %name = load i64, ptr %name_place
  %number = call i64 @name_number(i64 %name)
  call void @append(i64 %array, i64 %text)
  call void @append(i64 %array, i64 %number)
  %next = add i64 %index, 1
  br label %loop
done:
  ret i64 %array
}

; An Array with the numbers of the names of the slots of an object, from the last one.
define internal i64 @slot_names(i64 %word) {
start:
  %first = call ptr @map_of(i64 %word)
  %count_place = getelementptr %Map, ptr %first, i32 0, i32 4
  %count = load i64, ptr %count_place
  %array = call i64 @new_array(i64 %count)
  br label %loop
loop:
  %map = phi ptr [ %first, %start ], [ %previous, %slot ], [ %previous, %add ]
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %ended = icmp eq ptr %previous, null
  br i1 %ended, label %done, label %slot
slot:
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %name = load ptr, ptr %name_place
  %hidden = call i1 @is_hidden(ptr %name)
  br i1 %hidden, label %loop, label %add
add:
  %address = ptrtoint ptr %name to i64
  %number = call i64 @name_number(i64 %address)
  call void @append(i64 %array, i64 %number)
  br label %loop
done:
  ret i64 %array
}

; The value of a slot of the object itself, or 0.
define internal i64 @stored(i64 %word, i64 %number) {
  %name = call ptr @name_of(i64 %number)
  %value = call i64 @own(i64 %word, ptr %name)
  ret i64 %value
}

; Adds a slot, and answers its value, or 0 when it fails.
define internal i64 @add_slot(i64 %word, i64 %number, i64 %value) {
  %step = alloca %Step
  store ptr null, ptr %step
  %name = call ptr @name_of(i64 %number)
  %created = call i1 @create(ptr %step, i64 %word, ptr %name, i64 %value)
  %answer = select i1 %created, i64 %value, i64 0
  ret i64 %answer
}

; Changes a slot that the object itself has.
define internal i64 @change_slot(i64 %word, i64 %number, i64 %value) {
  %name = call ptr @name_of(i64 %number)
  %map = call ptr @map_of(i64 %word)
  %index = call i64 @index_of(ptr %map, ptr %name)
  %object = inttoptr i64 %word to ptr
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %index
  store i64 %value, ptr %place
  ret i64 %value
}

; The map of the objects with the slots of `map`, which has this one, except it.
define internal ptr @shortened(ptr %map, ptr %name) {
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %last = load ptr, ptr %name_place
  %same = icmp eq ptr %last, %name
  br i1 %same, label %found, label %other
found:
  ret ptr %previous
other:
  %kind_place = getelementptr %Map, ptr %map, i32 0, i32 1
  %kind = load i64, ptr %kind_place
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %fewer = sub i64 %count, 1
  %start = call ptr @shortened(ptr %previous, ptr %name)
  %new = call ptr @extended(ptr %start, ptr %last, i64 %kind, i64 %fewer)
  ret ptr %new
}

; Removes a slot that the open object itself has, and answers its value. The next ones
; take its place. The sites that found it through a child look for it again.
define internal i64 @remove_slot(i64 %word, i64 %number) {
  %name = call ptr @name_of(i64 %number)
  %object = inttoptr i64 %word to ptr
  %map = load ptr, ptr %object
  %index = call i64 @index_of(ptr %map, ptr %name)
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %count = load i64, ptr %count_place
  %slots_place = getelementptr %Object, ptr %object, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  %place = getelementptr i64, ptr %slots, i64 %index
  %value = load i64, ptr %place
  %following = getelementptr i64, ptr %place, i64 1
  %fewer = sub i64 %count, 1
  %moved = sub i64 %fewer, %index
  %size = mul i64 %moved, 8
  call void @llvm.memmove.p0.p0.i64(ptr %place, ptr %following, i64 %size, i1 false)
  %last = getelementptr i64, ptr %slots, i64 %fewer
  store i64 0, ptr %last
  %new = call ptr @shortened(ptr %map, ptr %name)
  store ptr %new, ptr %object
  %epoch = load i64, ptr @epoch
  %next = add i64 %epoch, 1
  store i64 %next, ptr @epoch
  ret i64 %value
}

; Creates in `target` the slots of `source`, except those with the names in `reserved`.
define internal i1 @compose(i64 %target, i64 %source, ptr %reserved, i64 %count) {
start:
  %step = alloca %Step
  %accepted = call i1 @constructs(i64 %source)
  br i1 %accepted, label %object, label %reject
reject:
  call void @fail(ptr @compose_message)
  ret i1 false
object:
  %pointer = inttoptr i64 %source to ptr
  %first = load ptr, ptr %pointer
  %slots_place = getelementptr %Object, ptr %pointer, i32 0, i32 1
  %slots = load ptr, ptr %slots_place
  br label %loop
loop:
  %map = phi ptr [ %first, %object ], [ %previous, %next ]
  %previous_place = getelementptr %Map, ptr %map, i32 0, i32 2
  %previous = load ptr, ptr %previous_place
  %ended = icmp eq ptr %previous, null
  br i1 %ended, label %done, label %slot
slot:
  %name_place = getelementptr %Map, ptr %map, i32 0, i32 3
  %name = load ptr, ptr %name_place
  %hidden = call i1 @is_hidden(ptr %name)
  br i1 %hidden, label %next, label %search
search:
  %index = phi i64 [ 0, %slot ], [ %following, %other ]
  %free = icmp eq i64 %index, %count
  br i1 %free, label %copy, label %compare
compare:
  %entry = getelementptr ptr, ptr %reserved, i64 %index
  %taken = load ptr, ptr %entry
  %same = icmp eq ptr %taken, %name
  br i1 %same, label %next, label %other
other:
  %following = add i64 %index, 1
  br label %search
copy:
  %count_place = getelementptr %Map, ptr %map, i32 0, i32 4
  %position = load i64, ptr %count_place
  %offset = sub i64 %position, 1
  %place = getelementptr i64, ptr %slots, i64 %offset
  %value = load i64, ptr %place
  store ptr null, ptr %step
  %created = call i1 @create(ptr %step, i64 %target, ptr %name, i64 %value)
  br i1 %created, label %next, label %left
next:
  br label %loop
done:
  ret i1 true
left:
  ret i1 false
}
