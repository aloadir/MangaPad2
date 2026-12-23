#define _FILE_OFFSET_BITS 64
#define _POSIX_C_SOURCE 200809L
#include "MRZip.h"
#include "MRCore.h"
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

typedef unsigned char Byte8;
#define MAX_PAGE (100ULL * 1024 * 1024)
static uint16_t u16(const Byte8 *p) { return (uint16_t)(p[0] | p[1]<<8); }
static uint32_t u32(const Byte8 *p) { return u16(p) | ((uint32_t)u16(p+2)<<16); }
static uint64_t u64(const Byte8 *p) { return u32(p) | ((uint64_t)u32(p+4)<<32); }
static int at(FILE *f,uint64_t pos,void *buf,size_t n) {
    return pos<=INT64_MAX && !fseeko(f,(off_t)pos,SEEK_SET) && fread(buf,1,n,f)==n;
}

static int extended(Byte8 *p,size_t left,uint64_t *size,uint64_t *packed,uint64_t *offset) {
    uint64_t *fields[]={size,packed,offset};
    while (left>=4) {
        size_t len=u16(p+2);
        if (len>left-4) return 0;
        if (u16(p)==1) {
            p+=4;
            for (int i=0;i<3;i++) if (*fields[i]==UINT32_MAX) {
                if (len<8) return 0;
                *fields[i]=u64(p);
                p+=8;
                len-=8;
            }
            return 1;
        }
        left-=len+4;
        p+=len+4;
    }
    return 0;
}

static int directory(FILE *f,uint64_t end,uint64_t count,uint64_t bytes,uint64_t offset,
                     MRVisit visit,void *context) {
    if (!MRRange(offset,bytes,end) || count>bytes/46) return 0;
    uint64_t start=end-bytes, base=start-offset, pos=start;
    for (uint64_t i=0;i<count;i++) {
        Byte8 h[46];
        if (!MRRange(pos,46,end) || !at(f,pos,h,46) || u32(h)!=0x02014b50 ||
            u16(h+34) || (u16(h+8)&0x41)) return 0;
        size_t n=u16(h+28), x=u16(h+30), rest=n+x+u16(h+32);
        pos+=46;
        if (!n || !MRRange(pos,rest,end)) return 0;
        Byte8 *data=malloc(n+x+1);
        if (!data) return 0;
        uint64_t size=u32(h+24), packed=u32(h+20), local=u32(h+42);
        int ok=at(f,pos,data,n+x) && !memchr(data,0,n);
        if (ok && (size==UINT32_MAX || packed==UINT32_MAX || local==UINT32_MAX))
            ok=extended(data+n,x,&size,&packed,&local);
        data[n]=0;
        uint16_t method=u16(h+10);
        if (ok && MRImagePath((char *)data)) {
            ok=size<=MAX_PAGE && packed<=MAX_PAGE && (method==0 || method==8)
                && MRRange(local,30+packed,offset);
            if (ok) {
                MRZipEntry entry={(char *)data,base+local,start,(uint32_t)packed,
                                  (uint32_t)size,u32(h+16),method};
                ok=visit(&entry,context);
            }
        }
        free(data);
        if (!ok) return 0;
        pos+=rest;
    }
    return pos==end;
}

int MRZipList(FILE *f,MRVisit visit,void *context) {
    if (!f || !visit || fseeko(f,0,SEEK_END)) return 0;
    off_t length=ftello(f);
    if (length<22) return 0;
    size_t n=length>65557?65557:(size_t)length;
    Byte8 *tail=malloc(n);
    if (!tail) return 0;
    int ok=0;
    if (!at(f,length-n,tail,n)) goto done;
    for (size_t j=n-21;j>0;j--) {
        Byte8 *p=tail+j-1;
        if (u32(p)!=0x06054b50 || u16(p+20)!=n-(j-1)-22) continue;
        if (u32(p+4) || u16(p+8)!=u16(p+10)) break;
        uint64_t end=length-n+j-1, count=u16(p+10), bytes=u32(p+12), off=u32(p+16);
        Byte8 loc[20], z[56];
        if (end>=20 && at(f,end-20,loc,20) && u32(loc)==0x07064b50) {
            if (end<76 || u32(loc+4) || u32(loc+16)!=1) break;
            uint64_t where=u64(loc+8);
            if (where>end-76 || !at(f,where,z,56) || u32(z)!=0x06064b50) {
                where=end-76; // ordinary ZIP64 record after a prepended prefix
                if (!at(f,where,z,56) || u32(z)!=0x06064b50) break;
            }
            if (u64(z+4)!=end-where-32 || u64(z+16) || u64(z+24)!=u64(z+32)) break;
            end=where;
            count=u64(z+32);
            bytes=u64(z+40);
            off=u64(z+48);
        }
        ok=directory(f,end,count,bytes,off,visit,context);
        break;
    }
done:
    free(tail);
    return ok;
}

unsigned char *MRZipRead(FILE *f,const MRZipEntry *e) {
    Byte8 h[30];
    if (!f || !e || e->size>MAX_PAGE || e->compressed>MAX_PAGE ||
        !MRRange(e->offset,30,e->limit) || !at(f,e->offset,h,30) ||
        u32(h)!=0x04034b50 || (u16(h+6)&0x41) || u16(h+8)!=e->method) return NULL;
    size_t skip=30u+u16(h+26)+u16(h+28);
    if (!MRRange(e->offset,skip+e->compressed,e->limit)) return NULL;
    Byte8 *out=malloc(e->size+1);
    if (!out) return NULL;
    if (e->method==0 && e->compressed==e->size) {
        if (!at(f,e->offset+skip,out,e->size)) goto fail;
    } else if (e->method==8) {
        z_stream stream={0};
        if (fseeko(f,(off_t)(e->offset+skip),SEEK_SET) ||
            inflateInit2(&stream,-MAX_WBITS)!=Z_OK) goto fail;
        stream.next_out=out;
        stream.avail_out=e->size+1;
        Byte8 buf[16384];
        int rc=Z_OK;
        while (rc==Z_OK) {
            if (!stream.avail_in) {
                size_t n=e->compressed-stream.total_in;
                if (n>sizeof buf) n=sizeof buf;
                if (!n || fread(buf,1,n,f)!=n) break;
                stream.next_in=buf;
                stream.avail_in=(uInt)n;
            }
            rc=inflate(&stream,Z_NO_FLUSH);
        }
        inflateEnd(&stream);
        if (rc!=Z_STREAM_END || stream.total_in!=e->compressed || stream.total_out!=e->size)
            goto fail;
    } else goto fail;
    if (crc32(0,out,e->size)!=e->crc) goto fail;
    return out;
fail:
    free(out);
    return NULL;
}
