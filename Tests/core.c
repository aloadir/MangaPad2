#include "MRCore.h"
#include "MRRate.h"
#define CHECK(x) do { if (!(x)) return __LINE__; } while (0)
static int equal(const char *x,const char *y) {
    while (*x && *x == *y) { x++; y++; }
    return *x == *y;
}
int main(void) {
    MRRate rate={0};
    for (int i=0;i<35;i++) {
        CHECK(MRBegin(&rate,i,0.25,1));
        CHECK(!MRBegin(&rate,i+0.24,0.25,1));
    }
    CHECK(!MRBegin(&rate,59.9,0.25,1));
    CHECK(MRBegin(&rate,59.5,0.25,0));
    CHECK(MRBegin(&rate,60,0.25,1));
    MRPause(&rate,60,75);
    CHECK(!MRBegin(&rate,134,0.25,0));
    CHECK(MRBegin(&rate,135,0.25,1));
    char key[80];
    CHECK(MRKey(key,sizeof key,"a:b","%","1") && equal(key,"remote:a%3Ab:%25:1"));
    CHECK(MRKey(key,sizeof key,"a","b:%","1") && equal(key,"remote:a:b%3A%25:1"));
    CHECK(!MRKey(key,5,"a","b",NULL));
    CHECK(MRRange(4294967296ULL,9,4294967305ULL));
    CHECK(!MRRange(~0ULL-3,10,~0ULL));
    CHECK(MRImagePath("São/1.JPG") && !MRImagePath("../1.png") && !MRImagePath("__MACOSX/1.jpg"));
    MRSpread out[8];
    if (sizeof(size_t)==4) CHECK(MRPair(0x7fffffff,NULL,1,out)==-1);
    for (unsigned mask=0;mask<65536;mask++) {
        unsigned char flags[8];
        for (int i=0;i<8;i++) flags[i]=(mask>>(i*2))&3;
        for (int cover=0;cover<=1;cover++) {
            int count=MRPair(8,flags,cover,out), next=0;
            for (int i=0;i<count;i++) {
                MRSpread s=out[i];
                CHECK(s.count==1 || s.count==2);
                if (s.first<0) CHECK(s.count==2 && s.second>=0);
                for (int j=0;j<s.count;j++) {
                    int p=j?s.second:s.first;
                    CHECK(next<8);
                    if (p<0) CHECK(-1-p==next && (flags[next]&MRBlank));
                    else {
                        CHECK(p==next && (!(flags[next]&MRWide) || s.count==1));
                        next++;
                    }
                }
            }
            CHECK(next==8);
        }
    }
    return 0;
}
