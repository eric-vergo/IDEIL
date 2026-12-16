/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
 * Check directory reads at a limit, at end of input and on a read error after one name.
 * With T set to the pinned Lean toolchain root, build and run in the checkout:
 * clang -I"$T/include" tests/build/directory_error.c -L"$T/lib/lean" -lleanshared \
 *   -Wl,-rpath,"$T/lib/lean" -o "$out" && "$out"
 * C lets this test supply the readdir and closedir calls without hooks in the product. */
#include <dirent.h>
#include <errno.h>
#include <stddef.h>
static int reads, closes, fail;

/* The first call gives a name. The second gives either an error or end of input. */
static struct dirent *read_name(DIR *dir) {
  static struct dirent entry = { .d_name = "sample" };
  (void)dir;
  if (++reads == 1) { errno = EINVAL; return &entry; }
  if (fail) errno = EIO;
  return NULL;
}

/* A close can overwrite the error of the read. */
static int close_dir(DIR *dir) {
  int rc = closedir(dir);
  ++closes;
  errno = EINVAL;
  return rc;
}

#define readdir read_name
#define closedir close_dir
#include "../../c/ideil_sys.c"
void lean_initialize_runtime_module(void);
lean_object *initialize_Init(uint8_t builtin);

/* Each call closes the directory once. Only a complete read or an explicit limit can succeed. */
static int check_read(uint32_t limit, int inject) {
  fail = inject;
  reads = closes = 0;
  lean_object *path = lean_mk_string(".");
  lean_object *result = ideil_sys_list_dir_max(path, limit, lean_box(0));
  int ok = closes == 1 && reads == limit &&
           (inject ? lean_io_result_is_error(result) :
                     lean_io_result_is_ok(result) && lean_array_size(lean_io_result_get_value(result)) == 1);
  lean_dec(result);
  lean_dec(path);
  return ok;
}

/* Initialize the Lean runtime for the wrapper's strings, arrays and IO errors. */
int main(void) {
  lean_initialize_runtime_module();
  lean_object *init = initialize_Init(1);
  if (lean_io_result_is_error(init)) return 1;
  lean_dec(init);
  lean_io_mark_end_initialization();
  return check_read(1, 0) && check_read(2, 0) && check_read(2, 1) ? 0 : 1;
}
