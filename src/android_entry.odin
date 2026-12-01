// Android entry wiring.
//
// On Android raylib's android_main() starts the program by calling the C
// symbol `main`. Odin's Dynamic runtime only provides a placeholder `main`
// (it returns 0 without running anything), so this file is linked with
// `-Wl,--wrap=main`: every call to `main` is redirected to `__wrap_main`
// below, which runs the real Odin entry point on raylib's thread.
//
// A fresh context is installed first because `context` is thread-local and
// the load-time initialisation (DT_INIT) happened on another thread.
//
// The whole file is compiled only for Android targets.
package main

import "base:intrinsics"
import "base:runtime"

when ODIN_PLATFORM_SUBTARGET == .Android {
	// `require` keeps the procedure in the program: nothing in Odin code
	// references it — raylib reaches it through the linker's --wrap=main.
	@(link_name = "__wrap_main", linkage = "strong", require)
	android_wrap_main :: proc "c" (argc: i32, argv: [^]cstring) -> i32 {
		context = runtime.default_context()
		intrinsics.__entry_point()
		return 0
	}
}
