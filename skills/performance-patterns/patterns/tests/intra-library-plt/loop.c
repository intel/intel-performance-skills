// (C) 2026 Intel Corporation, MIT license
//
// loop.c - calls lib_step() in a loop (part of libplt.so).
//
// lib_step() is defined in step.c, a different source file, so the compiler
// cannot inline it here; it can only emit a call. Without
// -Wl,-Bsymbolic-functions that call is `call lib_step@plt`.

#include "plt-lib.h"

API uint32_t lib_loop(uint32_t seed, long n)
{
    uint32_t acc = seed;
    for (long i = 0; i < n; i++)
        acc += lib_step(seed + (uint32_t)i);   // independent calls
    return acc;
}
