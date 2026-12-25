// Sous Linux, Flutter dessine 60 images par seconde quel que soit l'écran :
// l'intervalle est une constante de son moteur (VsyncWaiterFallback), que rien
// ne permet de régler. Sur un écran 240 Hz, tout défilement paraît haché.
//
// On remplace donc cette constante en mémoire, avant le démarrage du moteur :
// jamais le fichier. Le code attendu est vérifié octet par octet ; s'il a changé
// (nouvelle version de Flutter), on ne touche à rien et Kinos reste à 60.
//
// KINOS_FRAME_RATE=60 le désactive, une autre valeur force la cadence.

#include "frame_rate.h"

#include <gtk/gtk.h>

#include <cstdint>
#include <cstdlib>

#if defined(__x86_64__)
#include <link.h>
#include <sys/mman.h>
#include <unistd.h>

#include <cstring>

namespace {

// Un soixantième de seconde, en nanosecondes, tel que le moteur l'arrondit.
constexpr uint32_t kSixtieth = 16666666;

struct Code {
  uint8_t* start = nullptr;
  size_t size = 0;
};

int find_engine(dl_phdr_info* info, size_t, void* data) {
  if (!info->dlpi_name || !strstr(info->dlpi_name, "libflutter_linux_gtk.so")) {
    return 0;
  }
  for (int i = 0; i < info->dlpi_phnum; i++) {
    const auto& segment = info->dlpi_phdr[i];
    if (segment.p_type == PT_LOAD && (segment.p_flags & PF_X)) {
      auto* code = static_cast<Code*>(data);
      code->start =
          reinterpret_cast<uint8_t*>(info->dlpi_addr + segment.p_vaddr);
      code->size = segment.p_memsz;
      return 1;
    }
  }
  return 0;
}

uint8_t* find(uint8_t* from, size_t size, const void* bytes, size_t length) {
  return static_cast<uint8_t*>(memmem(from, size, bytes, length));
}

// Le compilateur divise par l'intervalle en multipliant par son inverse, puis
// en décalant : les deux changent avec lui.
uint8_t shift_for(uint32_t interval) {
  return static_cast<uint8_t>(31 - __builtin_clz(interval));
}

uint64_t inverse_of(uint32_t interval) {
  const auto scaled = static_cast<unsigned __int128>(1)
                      << (64 + shift_for(interval));
  return static_cast<uint64_t>((scaled + interval - 1) / interval);
}

bool set_interval(uint32_t interval) {
  Code code;
  dl_iterate_phdr(find_engine, &code);
  if (!code.start) return false;

  // movabs $inverse,%rdx
  uint8_t load[10] = {0x48, 0xba};
  const uint64_t inverse = inverse_of(kSixtieth);
  memcpy(load + 2, &inverse, sizeof inverse);
  uint8_t* const at = find(code.start, code.size, load, sizeof load);
  if (!at) return false;
  const size_t left = code.start + code.size - at;
  if (left < 128 || find(at + 1, left - 1, load, sizeof load)) return false;

  // sar $23,%rdx
  const uint8_t shift[4] = {0x48, 0xc1, 0xfa, shift_for(kSixtieth)};
  uint8_t* const shift_at = find(at, 48, shift, sizeof shift);
  if (!shift_at) return false;

  // Le reste, l'arrondi à l'image suivante, puis son échéance.
  uint8_t* uses[3];
  uint8_t* next = at;
  for (auto& use : uses) {
    use = find(next, at + 96 - next, &kSixtieth, sizeof kSixtieth);
    if (!use) return false;
    next = use + sizeof kSixtieth;
  }
  if (find(next, at + 128 - next, &kSixtieth, sizeof kSixtieth)) return false;

  const auto page = static_cast<uintptr_t>(sysconf(_SC_PAGESIZE));
  const auto first = reinterpret_cast<uintptr_t>(at) & ~(page - 1);
  const auto last = (reinterpret_cast<uintptr_t>(at) + 128 + page) & ~(page - 1);
  auto* const pages = reinterpret_cast<void*>(first);
  if (mprotect(pages, last - first, PROT_READ | PROT_WRITE)) return false;
  const uint64_t new_inverse = inverse_of(interval);
  memcpy(at + 2, &new_inverse, sizeof new_inverse);
  shift_at[3] = shift_for(interval);
  for (auto* use : uses) memcpy(use, &interval, sizeof interval);
  if (mprotect(pages, last - first, PROT_READ | PROT_EXEC)) {
    g_error("Le moteur de Flutter n'est plus exécutable.");
  }
  return true;
}

}  // namespace
#endif  // defined(__x86_64__)

void kinos_match_frame_rate() {
#if defined(__x86_64__)
  // En millihertz, comme GDK.
  int64_t rate = 0;
  if (const char* forced = getenv("KINOS_FRAME_RATE")) {
    rate = strtoll(forced, nullptr, 10) * 1000;
  } else if (GdkDisplay* display = gdk_display_get_default()) {
    for (int i = 0; i < gdk_display_get_n_monitors(display); i++) {
      GdkMonitor* monitor = gdk_display_get_monitor(display, i);
      rate = MAX(rate, gdk_monitor_get_refresh_rate(monitor));
    }
  }
  if (rate <= 61000 || rate > 1000000) return;
  if (!set_interval(static_cast<uint32_t>(1000000000000 / rate))) {
    g_message("Cadence de l'écran non suivie : Kinos reste à 60 images par seconde.");
  }
#endif
}
