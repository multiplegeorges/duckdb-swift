# VortexDuckDB

The [duckdb-vortex](https://github.com/vortex-data/duckdb-vortex) extension, at `b25d855`,
built as a universal static library for macOS. `Package.swift` downloads it from the
release `vortex-b25d855-duckdb-2.0.1`; it is too large to commit.

It has to be rebuilt whenever the DuckDB sources in this package change, because its C++ is
compiled against their headers.

1. Check out duckdb-vortex and the DuckDB sources this package was generated from
   (`v2.0.1`, `8d78114e90`).
2. Build both slices from `duckdb-vortex/vortex-extension`:

   ```bash
   for t in aarch64-apple-darwin x86_64-apple-darwin; do
     DUCKDB_VERSION=v2.0.1 DUCKDB_SOURCE_DIR=<duckdb sources> MACOSX_DEPLOYMENT_TARGET=26.0 \
       cargo rustc --lib --profile release-lto --target $t --crate-type staticlib || break
   done
   ```

3. Strip each `target/<triple>/release-lto/libvortex_duckdb.a` with `strip -S -x`, and merge them with
   `lipo -create … -output libvortex_duckdb.a`.
4. Write `headers/vortex_duckdb.h`:

   ```c
   void vortex_init_rust(void *db);
   const char *vortex_version_rust(void);
   const char *vortex_extension_version_rust(void);
   ```

5. Package and zip it:

   ```bash
   xcodebuild -create-xcframework -library libvortex_duckdb.a -headers headers \
     -output VortexDuckDB.xcframework
   ditto -c -k --norsrc --noextattr --noqtn --noacl --keepParent \
     VortexDuckDB.xcframework VortexDuckDB.xcframework.zip
   swift package compute-checksum VortexDuckDB.xcframework.zip
   ```

6. Attach the zip to a new release and update the URL and checksum in `Package.swift`.

To build against a local copy instead, put `VortexDuckDB.xcframework` in this folder (it is
git-ignored) and change the binary target to `path: "Vortex/VortexDuckDB.xcframework"`.
