// (C) 2026 Intel Corporation, MIT license
//
// main.c - timing driver (not part of libplt.so).
// Times lib_loop() and prints ns per lib_step() call.
//
// Usage: bench [label] [calls] [reps]

#define _GNU_SOURCE
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#include "plt-lib.h"

static double now_ns(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1e9 + ts.tv_nsec;
}

int main(int argc, char **argv)
{
    const char *label = argc > 1 ? argv[1] : "variant";
    long n   = argc > 2 ? atol(argv[2]) : 200000000L;
    int reps = argc > 3 ? atoi(argv[3]) : 5;

    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(0, &set);
    sched_setaffinity(0, sizeof set, &set);

    uint32_t sink = lib_loop(0, n / 10);   // warm up
    double best = 1e30;
    for (int r = 0; r < reps; r++) {        // best of `reps` runs
        double t0 = now_ns();
        sink ^= lib_loop((uint32_t)r, n);
        double t = now_ns() - t0;
        if (t < best) best = t;
    }

    printf("%-28s %10.3f   (sink %08x)\n", label, best / n, sink);
    return 0;
}
