/* Sway offers windows by an older protocol version than a nested Hyprland asks for; wlroots itself knows the newer one. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>
void *wlr_xdg_shell_create(void *display, uint32_t version) {
  void *(*real)(void *, uint32_t) = dlsym(RTLD_NEXT, "wlr_xdg_shell_create");
  return real(display, version < 6 ? 6 : version);
}
