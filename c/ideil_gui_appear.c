/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The system's light or dark appearance, for a theme that follows it (IdeilGui.Loop reads it at most twice
 * a second while following is on). The global preferences domain's AppleInterfaceStyle is "Dark" in the
 * dark appearance and absent in the light one, also while the system switches by itself ("Auto").
 * CFPreferencesAppSynchronize drops this process's cached copy of the domain first, so a change made since
 * the last read is seen; it writes nothing, since this process sets no value there. Read only: no system
 * setting is changed. Any thread. C: CoreFoundation's preferences API is C, so no Objective-C is needed. */
#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#include <lean/lean.h>
/* 1 when the system's appearance is light, 0 when it is dark. */
LEAN_EXPORT lean_obj_res ideil_gui_system_light(void) {
  CFPreferencesAppSynchronize(kCFPreferencesAnyApplication);
  CFPropertyListRef v =
      CFPreferencesCopyAppValue(CFSTR("AppleInterfaceStyle"), kCFPreferencesAnyApplication);
  int dark = 0;
  if (v) {
    dark = CFGetTypeID(v) == CFStringGetTypeID() &&
           CFStringCompare((CFStringRef)v, CFSTR("Dark"), kCFCompareCaseInsensitive) == kCFCompareEqualTo;
    CFRelease(v);
  }
  return lean_io_result_mk_ok(lean_box(dark ? 0 : 1));
}
#endif
