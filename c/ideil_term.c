/* IDEIL terminal shim. Keep under 100 lines; every function listed in docs/PURITY.md. */
#include <lean/lean.h>
#include <termios.h>
#include <unistd.h>
#include <sys/ioctl.h>

static struct termios g_saved;
static int g_raw = 0;

/* enableRaw : IO Unit */
LEAN_EXPORT lean_obj_res ideil_term_enable_raw(lean_obj_arg w) {
  if (!g_raw) {
    if (tcgetattr(STDIN_FILENO, &g_saved) == 0) {
      struct termios t = g_saved;
      t.c_lflag &= ~(ECHO | ICANON | ISIG | IEXTEN);
      t.c_iflag &= ~(IXON | ICRNL | BRKINT | INPCK | ISTRIP);
      t.c_oflag &= ~(OPOST);
      t.c_cflag |= CS8;
      t.c_cc[VMIN] = 0;
      t.c_cc[VTIME] = 1; /* 100 ms read timeout */
      tcsetattr(STDIN_FILENO, TCSAFLUSH, &t);
      g_raw = 1;
    }
  }
  return lean_io_result_mk_ok(lean_box(0));
}

/* disableRaw : IO Unit */
LEAN_EXPORT lean_obj_res ideil_term_disable_raw(lean_obj_arg w) {
  if (g_raw) { tcsetattr(STDIN_FILENO, TCSAFLUSH, &g_saved); g_raw = 0; }
  return lean_io_result_mk_ok(lean_box(0));
}

/* winSize : IO (UInt32 × UInt32)  -- (cols, rows), 0,0 if unknown */
LEAN_EXPORT lean_obj_res ideil_term_win_size(lean_obj_arg w) {
  struct winsize ws;
  uint32_t cols = 0, rows = 0;
  if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0) { cols = ws.ws_col; rows = ws.ws_row; }
  lean_object *pair = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(pair, 0, lean_box_uint32(cols));
  lean_ctor_set(pair, 1, lean_box_uint32(rows));
  return lean_io_result_mk_ok(pair);
}
