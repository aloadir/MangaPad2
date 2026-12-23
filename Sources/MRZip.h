#pragma once
#include <stdint.h>
#include <stdio.h>
typedef struct {
    const char *name; // raw archive name, valid during the visitor call
    uint64_t offset, limit;
    uint32_t compressed, size, crc;
    uint16_t method;
} MRZipEntry;
typedef int (*MRVisit)(const MRZipEntry *, void *);
// Returns 1 on success. Discard collected entries on failure.
int MRZipList(FILE *file, MRVisit visit, void *context);
// Free the result after use. NULL means corrupt or unreadable.
unsigned char *MRZipRead(FILE *file, const MRZipEntry *entry);
