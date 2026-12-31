#include "CSwiftLocalizationSections.h"

// The section names are those of `LocalizationTableRegistry` in the runtime,
// which the generated code is written with.

#if defined(__APPLE__)

#include <mach-o/dyld.h>
#include <mach-o/getsect.h>

int swloc_enumerate_table_sections(
    void *context,
    void (*body)(void *context, const void *start, size_t byte_count)
) {
    int found = 0;
    // An image that is unloaded during the walk has no records to run: the
    // generated code is never in a library that a program unloads on its own.
    for (uint32_t index = 0; index < _dyld_image_count(); index += 1) {
#ifdef __LP64__
        const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(index);
#else
        const struct mach_header *header = _dyld_get_image_header(index);
#endif
        if (header == NULL) continue;
        unsigned long size = 0;
        const void *start = getsectiondata(header, "__DATA", "__swloc_tables", &size);
        if (start == NULL || size == 0) continue;
        body(context, start, (size_t)size);
        found += 1;
    }
    return found;
}

#elif defined(__ELF__)

// Weak, so that a program without any record still links: the linker only
// defines the symbols when some object has the section.
extern const char __start_swloc_tables[] __attribute__((weak, visibility("hidden")));
extern const char __stop_swloc_tables[] __attribute__((weak, visibility("hidden")));

int swloc_enumerate_table_sections(
    void *context,
    void (*body)(void *context, const void *start, size_t byte_count)
) {
    if (__start_swloc_tables == NULL || __stop_swloc_tables <= __start_swloc_tables) return 0;
    body(context, __start_swloc_tables, (size_t)(__stop_swloc_tables - __start_swloc_tables));
    return 1;
}

#else

int swloc_enumerate_table_sections(
    void *context,
    void (*body)(void *context, const void *start, size_t byte_count)
) {
    return 0;
}

#endif
