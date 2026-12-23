#pragma once
#include <stddef.h>

typedef struct { int first, second, count; } MRSpread;
enum { MRWide = 1, MRBlank = 2 };
// Supply room for n spreads. A negative page encodes a blank before ~page.
int MRPair(int n, const unsigned char *flags, int cover, MRSpread *out);
// Return zero for invalid input or insufficient space. IDs are UTF-8.
size_t MRKey(char *out, size_t capacity, const char *source, const char *series,
             const char *chapter);
int MRImagePath(const char *name);
int MRRange(unsigned long long offset, unsigned long long length, unsigned long long end);
