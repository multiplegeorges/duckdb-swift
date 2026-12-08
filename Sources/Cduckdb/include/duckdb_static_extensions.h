#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

//! Registers the extensions built into this package. Returns 0 on success.
int32_t duckdb_register_static_extensions(void);

//! Loupe: registers the Vortex extension (extension/vortex/vortex_static_extension.cpp). Returns 0 on success.
int32_t duckdb_register_vortex_extension(void);

#ifdef __cplusplus
}
#endif
