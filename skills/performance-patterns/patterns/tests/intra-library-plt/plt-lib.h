// (C) 2026 Intel Corporation, MIT license
//
// plt-lib.h - public API of the bench library libplt.so.
// Both functions are exported, so by default lib_loop() reaches lib_step()
// through lib_step@plt even though both live in libplt.so.

#ifndef PLT_LIB_H
#define PLT_LIB_H

#include <stdint.h>

#define API __attribute__((visibility("default")))

API uint32_t lib_step(uint32_t x);             // step.c
API uint32_t lib_loop(uint32_t seed, long n);  // loop.c

#endif
