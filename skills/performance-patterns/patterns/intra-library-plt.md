<!-- (C) 2026 Intel Corporation, MIT license -->
# Pattern: a shared library calling itself through the PLT → `-Wl,-Bsymbolic-functions`

## When to apply

A shared library (`.so`) has a hot path where one of its functions calls
**another function of the same library that is also exported** (visible to
programs that link the library). Nobody needs to replace that callee at
runtime.

On Linux, any exported function can by default be replaced at load time
("symbol interposition"). Examples are a library loaded with `LD_PRELOAD`, or
the main program defining a function with the same name. To keep that
possible, the library does not call `foo` directly even from its own code. It
calls a small stub, `foo@plt` (PLT = Procedure Linkage Table), which looks up
`foo`'s address in a table and jumps there.

### Source / build signals

- The library is built with `-fPIC -shared` (CMake `add_library(... SHARED)`)
  and its link line has no `-Wl,-Bsymbolic-functions`
- Hot calls between functions that are all part of the public API
  (`lib_decode()` → `lib_read_bits()`, both exported)
- The callees are small and called often, so call overhead is a large part
  of their cost

### Profiling signals

- `perf report --sort dso,sym` shows `foo@plt` in the same library as `foo`
  itself (for example `libfoo.so [.] foo@plt` next to `libfoo.so [.] foo`).
  For small callees this can take 10% or more of cycles.
- `perf annotate` on the caller shows `call foo@plt`, where `foo` is defined
  in that same library
- Static check without running anything. This lists functions the library
  both defines and calls through its own PLT:

```bash
comm -12 <(objdump -R lib.so | awk '/JUMP_SLOT/{sub(/@.*/,"",$3); print $3}' | sort -u) \
         <(nm -D --defined-only lib.so | awk '$2~/[TW]/{sub(/@.*/,"",$3); print $3}' | sort -u)
```

`@plt` calls into *other* libraries (libc, libm) are normal and are not this
pattern.

---

## Why this is slow

Each call takes a detour. The caller first jumps to the stub, and the stub
reads `foo`'s address from a table and jumps again. For a tiny function this
extra work is a large share of the call. In the bench, the call costs
about a third less once it goes straight to `foo`.

---

## The fix: `-Wl,-Bsymbolic-functions`

Add one linker flag where the **shared library** is linked:

```bash
gcc -shared -fPIC ... -Wl,-Bsymbolic-functions -o libfoo.so *.o
```

```cmake
target_link_options(foo PRIVATE "LINKER:-Bsymbolic-functions")
```

When code in the library calls a function the library itself defines, the
linker now connects that call directly to the library's own copy:
`call foo@plt` becomes `call foo`. No source change is needed. The library
still exports the same functions, so programs that use it are unaffected.
Only *function* calls change; global variables keep the default behaviour.
GNU ld, gold, lld, and mold all support the flag. It applies to shared
libraries only, because executables already call their own functions
directly.

### When NOT to apply

The flag means the library's own calls can no longer be redirected to a
replacement. Leave it off when that redirection is wanted:

- **The library is meant to be replaced or hooked.** Examples are `malloc` /
  `free` in a libc-like library, tracing or hook APIs, and functions users
  override with `LD_PRELOAD`. With the flag, the library's internal calls
  would skip the replacement.
- **Weak functions the main program is expected to override.** The flag
  connects these to the library's own copy too.
- **Code that compares function addresses across the library boundary**
  (`&foo == ptr`) while the main program is not built as PIE
  (position-independent executable). The program and the library may then
  see different addresses for `foo`.

---

## Verification

1. **Static**: the `comm` check above no longer lists the intended functions.
2. **Behaviour**: the test suite passes. Any `LD_PRELOAD`-based tools the
   project relies on still work, or were deliberately excluded.
3. **Profile**: `foo@plt` disappears from `perf report`, and the caller's
   cycles drop by about the stub's former share.
4. **Bench**: `patterns/tests/run-intra-library-plt-bench.sh [calls] [reps] [cc]`
   builds a small library with and without the flag and prints ns per call,
   the call instruction, the static check, and `perf report` for each.
   Sample output: `patterns/tests/intra-library-plt-results.md`.

---

## Presenting this to the user

1. Show `foo@plt` in the profile (or the `comm` output): the library is
   calling its own function through a stub.
2. "These calls take a detour only so that someone *could* replace `foo` at
   load time. If nobody needs that, one linker flag makes them direct calls."
3. Confirm that none of the "When NOT to apply" cases fit (hooks, allocator,
   `LD_PRELOAD` tools, weak overrides).
4. Recommend `-Wl,-Bsymbolic-functions`. Expect each small in-library call to
   cost about a third less. The end-to-end gain scales with the
   `@plt` share of the profile.
