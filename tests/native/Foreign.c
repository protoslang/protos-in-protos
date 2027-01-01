// THE LICENSED WORK IS PROVIDED UNDER THE TERMS OF THE ADAPTIVE PUBLIC LICENSE
// ("LICENSE") AS FIRST COMPLETED BY: Guillermo Adrián Molina. ANY USE, PUBLIC
// DISPLAY, PUBLIC PERFORMANCE, REPRODUCTION OR DISTRIBUTION OF, OR PREPARATION
// OF DERIVATIVE WORKS BASED ON, THE LICENSED WORK CONSTITUTES RECIPIENT'S
// ACCEPTANCE OF THIS LICENSE AND ITS TERMS, WHETHER OR NOT SUCH RECIPIENT
// READS THE TERMS OF THE LICENSE. "LICENSED WORK" AND "RECIPIENT" ARE DEFINED
// IN THE LICENSE. A COPY OF THE LICENSE IS LOCATED IN THE TEXT FILE ENTITLED
// "LICENSE.TXT" ACCOMPANYING THE CONTENTS OF THIS FILE. IF A COPY OF THE
// LICENSE DOES NOT ACCOMPANY THIS FILE, A COPY OF THE LICENSE MAY ALSO BE
// OBTAINED AT THE FOLLOWING WEB SITE:
// https://github.com/protoslang/protos-in-protos
//
// Software distributed under the License is distributed on an "AS IS" basis,
// WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
// the specific language governing rights and limitations under the License.
// The functions that the tests of native libraries call.

#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

// ---- Numbers

#define SAME(name, type) type same_##name(type value) { return value; }
SAME(i8, int8_t) SAME(u8, uint8_t) SAME(i16, int16_t) SAME(u16, uint16_t)
SAME(i32, int32_t) SAME(u32, uint32_t) SAME(i64, int64_t) SAME(u64, uint64_t)
SAME(f32, float) SAME(f64, double)
#define OUT(name, type) int out_##name(type value, type *result) { *result = value; return 7; }
OUT(i8, int8_t) OUT(u8, uint8_t) OUT(i16, int16_t) OUT(u16, uint16_t)
OUT(i32, int32_t) OUT(u32, uint32_t) OUT(i64, int64_t) OUT(u64, uint64_t)
OUT(f32, float) OUT(f64, double)

// More arguments than registers, where each one counts with its position.
int64_t many_integers(int8_t a, uint8_t b, int16_t c, uint16_t d, int32_t e, uint32_t f, int64_t g, int8_t h,
    uint16_t i, int32_t j) {
  return a + 2 * b + 3 * c + 4 * d + 5 * (int64_t)e + 6 * (int64_t)f + 7 * g + 8 * h + 9 * i + 10 * (int64_t)j;
}
double many_floats(float a, double b, float c, double d, float e, double f, float g, double h, float i, double j) {
  return a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g + 8 * h + 9 * i + 10 * j;
}
double many_mixed(int32_t a, double b, int64_t c, float d, int32_t e, double f, int64_t g, float h, int32_t i,
    double j, int64_t k, float l, int32_t m, double n, int64_t o, float p, int32_t q, double r) {
  return a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g + 8 * h + 9 * i + 10 * j + 11 * k + 12 * l + 13 * m +
         14 * n + 15 * o + 16 * p + 17 * q + 18 * r;
}

// ---- Groups of 1 to 40 octets

// Each one adds a number to every octet of a group, in registers or after they are full.
#define OCTETS(size)                                                                                       \
  typedef struct { uint8_t octets[size]; } octets_##size;                                                  \
  octets_##size add_##size(octets_##size group, int32_t number) {                                          \
    for (int i = 0; i < size; i++) group.octets[i] += number;                                              \
    return group;                                                                                          \
  }                                                                                                        \
  octets_##size late_##size(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, octets_##size group,    \
      int32_t number, int32_t last) {                                                                      \
    for (int i = 0; i < size; i++) group.octets[i] += number + last + (a + b + c + d + e - 15);            \
    return group;                                                                                          \
  }
OCTETS(1) OCTETS(2) OCTETS(3) OCTETS(4) OCTETS(5) OCTETS(6) OCTETS(7) OCTETS(8) OCTETS(9) OCTETS(10)
OCTETS(11) OCTETS(12) OCTETS(13) OCTETS(14) OCTETS(15) OCTETS(16) OCTETS(17) OCTETS(18) OCTETS(19) OCTETS(20)
OCTETS(21) OCTETS(22) OCTETS(23) OCTETS(24) OCTETS(25) OCTETS(26) OCTETS(27) OCTETS(28) OCTETS(29) OCTETS(30)
OCTETS(31) OCTETS(32) OCTETS(33) OCTETS(34) OCTETS(35) OCTETS(36) OCTETS(37) OCTETS(38) OCTETS(39) OCTETS(40)

// The same with Floats of 4 octets, which go in other registers.
#define FLOATS(count)                                                                                      \
  typedef struct { float numbers[count]; } floats_##count;                                                 \
  floats_##count double_##count(floats_##count group, double number) {                                     \
    for (int i = 0; i < count; i++) group.numbers[i] = 2 * group.numbers[i] + number;                      \
    return group;                                                                                          \
  }
FLOATS(1) FLOATS(2) FLOATS(3) FLOATS(4) FLOATS(5) FLOATS(6) FLOATS(7) FLOATS(8) FLOATS(9) FLOATS(10)

// Each 8 octets in a register of another class.
typedef struct { double real; int64_t whole; } float_first;
typedef struct { int32_t whole; float near; double real; } float_last;
typedef struct { float first; float second; int16_t whole; } float_pair;
float_first turn_float_first(float_last group) { return (float_first){group.real + group.near, group.whole}; }
float_last turn_float_last(float_first group) { return (float_last){group.whole, 0.5f, group.real}; }
float_pair turn_float_pair(float_pair group) {
  return (float_pair){group.second, group.first, group.whole + 1};
}
// Two groups of 16 octets leave two registers of integers, and the third one does not fit.
typedef struct { int64_t first; int64_t second; } words;
int64_t add_words(words a, words b, int64_t c, words d, int64_t e) {
  return a.first + 2 * a.second + 3 * b.first + 4 * b.second + 5 * c + 6 * d.first + 7 * d.second + 8 * e;
}

// Unions of integers and Floats.
typedef union { int64_t whole; double real; } word_or_float;
typedef union { float near; double real; } any_float;
typedef struct { any_float number; word_or_float other; } two_unions;
typedef union { double numbers[2]; struct { double real; int32_t whole; } pair; } mixed_union;
typedef union { float numbers[4]; double pair[2]; } float_union;
typedef union { double numbers[3]; int8_t octet; } long_union;
word_or_float turn_word(word_or_float value) { value.whole = ~value.whole; return value; }
any_float turn_float(any_float value) { value.real = -value.real; return value; }
two_unions turn_two(two_unions value) { value.number.real += 1; value.other.whole += 1; return value; }
mixed_union turn_mixed(mixed_union value) { value.pair.real += 1; value.pair.whole += 1; return value; }
float_union turn_floats(float_union value) { value.pair[0] += 1; value.pair[1] += 2; return value; }
long_union turn_long(long_union value) { value.numbers[0] += 1; value.numbers[2] += 3; return value; }

// ---- Variable arguments

// Adds `count` arguments, whose types are the letters of a text.
double add_all(const char *types, ...) {
  va_list given;
  double total = 0;
  va_start(given, types);
  for (; *types; types++) {
    if (*types == 'i') total += va_arg(given, int);
    if (*types == 'u') total += va_arg(given, unsigned);
    if (*types == 'l') total += va_arg(given, int64_t);
    if (*types == 'd') total += va_arg(given, double);
    if (*types == 's') total += strlen(va_arg(given, const char *));
  }
  va_end(given);
  return total;
}

// ---- Texts, pointers and resources

int32_t text_size(const char *text) { return strlen(text); }
int32_t sum_octets(const uint8_t *octets, int32_t count) {
  int32_t total = 0;
  for (int i = 0; i < count; i++) total += octets[i];
  return total;
}
static int32_t numbers[4] = {1, 2, 3, 4};
int32_t *static_numbers(void) { return numbers; }
void *nothing(void) { return NULL; }

// A resource whose end is printed, with the order of all of them.
typedef struct { int32_t number; } thing;
static thing things[16];
thing *open_thing(int32_t number) { things[number].number = number; return &things[number]; }
int32_t number_of_thing(const thing *given) { return given->number; }
int32_t close_thing(thing *given) {
  printf("closed %d\n", given->number);
  fflush(stdout);
  given->number = -1;
  return 5;
}

// ---- Time

void wait_milliseconds(int32_t count) { usleep(count * 1000); }
