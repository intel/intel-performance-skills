<!-- (C) 2026 Intel Corporation, MIT license -->
# intra-library-plt bench — sample results

Sample output from `run-intra-library-plt-bench.sh` on one server-class CPU.
Objects were compiled with GCC 11 or Clang 22; both were linked with the same
linker (GNU ld 2.35). Absolute ns vary by machine. What to check on any target
is the call instruction, the `@plt` line in the profile, and the ratio between
the two builds.

Sources are in `intra-library-plt/`. `libplt.so` exports a small function
`lib_step()` (`step.c`) and a function `lib_loop()` (`loop.c`) that calls
`lib_step()` in a loop. `main.c` is the timing driver. The same
object files are linked twice: once with default flags (baseline) and once
with `-Wl,-Bsymbolic-functions`.

## Timing and call instruction

    compile: gcc
    variant                         ns/call   call instruction in lib_loop
    baseline                          1.674   callq 1030 <lib_step@plt>
    -Wl,-Bsymbolic-functions          1.121   callq 1100 <lib_step>

    compile: clang
    variant                         ns/call   call instruction in lib_loop
    baseline                          1.673   callq 1030 <lib_step@plt>
    -Wl,-Bsymbolic-functions          1.065   callq 1100 <lib_step>

The flag changes only the link step: the call now goes straight to `lib_step`
instead of through the `lib_step@plt` stub. Each call costs about a third
less (33% with GCC, 36% with Clang).

The baseline cost depends on where the linker places the stub. With a
different linker version on the same machine, the baseline measured
2.0–2.3 ns, while the flagged build stayed at ~1.1 ns. Compare runs that use
the same linker.

## Static check

    Functions libplt.so defines AND calls through its own PLT
      baseline:                    lib_step
      -Wl,-Bsymbolic-functions:    (none)

## Profile (perf report --sort dso,sym)

    gcc, baseline                              gcc, -Wl,-Bsymbolic-functions
    40.94%  libplt.so  [.] lib_step            52.40%  libplt.so  [.] lib_step
    39.42%  libplt.so  [.] lib_loop            39.03%  libplt.so  [.] lib_loop
    19.44%  libplt.so  [.] lib_step@plt

    clang, baseline                            clang, -Wl,-Bsymbolic-functions
    40.82%  libplt.so  [.] lib_loop            66.49%  libplt.so  [.] lib_step
    40.64%  libplt.so  [.] lib_step            33.21%  libplt.so  [.] lib_loop
    17.94%  libplt.so  [.] lib_step@plt

`lib_step@plt` appears in the same library as `lib_step` and takes 18–19% of
cycles: that is the trigger signal. With the flag it is gone.
