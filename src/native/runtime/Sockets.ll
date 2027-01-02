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
; Calls to the system. Only the programs that can have a connection have this file.

; What the system receives for a word: the number of an Integer, or the address of the octets of a
; buffer.
define internal i64 @system_word(i64 %word) {
  %bit = and i64 %word, 1
  %small = icmp ne i64 %bit, 0
  br i1 %small, label %integer, label %buffer
integer:
  %number = ashr i64 %word, 1
  ret i64 %number
buffer:
  %text = call ptr @text_of(i64 %word)
  %address = ptrtoint ptr %text to i64
  ret i64 %address
}

; The answer of the call to the system with a number, or the negative of its error.
define internal i64 @system_call(i64 %number, i64 %first, i64 %second, i64 %third, i64 %fourth, i64 %fifth) {
  %call = call i64 @number_of(i64 %number)
  %a = call i64 @system_word(i64 %first)
  %b = call i64 @system_word(i64 %second)
  %c = call i64 @system_word(i64 %third)
  %d = call i64 @system_word(i64 %fourth)
  %e = call i64 @system_word(i64 %fifth)
  %answer = call i64 (i64, ...) @syscall(i64 %call, i64 %a, i64 %b, i64 %c, i64 %d, i64 %e)
  %integer = call i64 @outcome(i64 %answer)
  ret i64 %integer
}
