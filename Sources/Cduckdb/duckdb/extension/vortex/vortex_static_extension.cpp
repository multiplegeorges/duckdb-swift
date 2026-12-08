// Loupe: registers the Vortex extension (github.com/vortex-data/duckdb-vortex)
// as a static extension of this package. Its implementation is the Rust static
// library in Vortex/VortexDuckDB.xcframework, built against this tree's headers;
// this file replaces duckdb-vortex's src/vortex_extension.cpp, whose entry
// points are for DuckDB's CMake build, with the descriptor the package's
// loader expects (see generated_extension_loader_package_build.cpp).

#include "duckdb.h"
#include "duckdb/main/database.hpp"
#include "duckdb/main/extension/extension_loader.hpp"
#include "duckdb_static_extension.h"

extern "C" {
void vortex_init_rust(void *db);
const char *vortex_extension_version_rust();
}

extern "C" void vortex_loupe_cpp_init(duckdb::ExtensionLoader &loader) {
	// The same hand-off as duckdb-vortex's VortexExtension::Load.
	vortex_init_rust(reinterpret_cast<duckdb_database>(&loader.GetDatabaseInstance()));
}

static int32_t duckdb_extension_vortex_describe(duckdb_extension_descriptor *descriptor) {
	if (descriptor->version < 1) {
		descriptor->set_error(descriptor, "extension vortex needs descriptor layout 1");
		return 1;
	}
	descriptor->version = 1;
	descriptor->name = "vortex";
	descriptor->extension_version = vortex_extension_version_rust();
	descriptor->api_version = "8d78114e90";
	descriptor->entry_cpp = (void (*)(void))vortex_loupe_cpp_init;
	return 0;
}

extern "C" int32_t duckdb_register_vortex_extension(void) {
	return duckdb_register_static_extension(duckdb_extension_vortex_describe);
}
