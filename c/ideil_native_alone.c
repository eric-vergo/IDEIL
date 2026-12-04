/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * What the native view's test executable (ideil-native-test) links in place of the GUI's other parts:
 * the main thread's job loop (c/ideil_gui_main.c) and the idle wait (c/ideil_gui_idle.m) are the GUI's own,
 * and these stand in for the two parts of the GUI they call that draw (the cell run queue, empty here)
 * or resize (the live frame's poll flag, never set here). C: the stand-ins replace C entry points at the
 * link. */
#ifdef __APPLE__
void ideil_gui_runq_drain(void) {}  /* no cell runs are queued: nothing draws */
int ideil_gui_in_poll = 0;  /* no live frame: the idle wait reads it */
#endif
