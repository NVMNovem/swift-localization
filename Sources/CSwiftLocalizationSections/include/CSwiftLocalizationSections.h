#ifndef C_SWIFT_LOCALIZATION_SECTIONS_H
#define C_SWIFT_LOCALIZATION_SECTIONS_H

#include <stddef.h>

/// Calls `body` with the contents of every section of table records that is
/// loaded in this process and that this code can reach.
///
/// - Mach-O: the section `__DATA,__swloc_tables` of every loaded image.
/// - ELF: the section `swloc_tables` of the image this code is linked into,
///   between the `__start_` and `__stop_` symbols the linker defines.
/// - Other object formats: nothing.
///
/// Returns the number of sections `body` was called with.
int swloc_enumerate_table_sections(
    void *context,
    void (*body)(void *context, const void *start, size_t byte_count)
);

#endif
