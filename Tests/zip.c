#define _FILE_OFFSET_BITS 64
#include "MRZip.h"
#include <stdlib.h>
static int dump(const MRZipEntry *e,void *file) {
    unsigned char *bytes=MRZipRead(file,e);
    if (!bytes) return 0;
    printf("%s:",e->name);
    fwrite(bytes,1,e->size,stdout);
    free(bytes);
    return 1;
}
int main(int argc,char **argv) {
    if (argc!=2) return 2;
    FILE *f=fopen(argv[1],"rb");
    if (!f) return 1;
    int ok=MRZipList(f,dump,f);
    fclose(f);
    return !ok;
}
