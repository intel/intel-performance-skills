// (C) 2026 Intel Corporation, MIT license
//
// step.c - the small exported function being called (part of libplt.so).

#include "plt-lib.h"

API uint32_t lib_step(uint32_t x)
{
    // Small body: a few ALU ops, so call overhead is a visible fraction.
    x ^= x >> 15;
    x *= 0x2c1b3c6du;
    x ^= x >> 12;
    return x;
}
