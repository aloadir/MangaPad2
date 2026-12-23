#include "MRCore.h"

int MRPair(int n, const unsigned char *flags, int cover, MRSpread *out) {
    if (n < 0 || (n && !out) || (size_t)n > (size_t)-1 / sizeof(*out)) return -1;
    int k = 0, open = 0;
    for (int i = 0; i < n; i++) {
        int f = flags ? flags[i] : 0;
        if (f & MRBlank) {
            if (open) {
                out[k-1].second = -1-i;
                out[k-1].count = 2;
                open = 0;
            } else if (!(f & MRWide)) {
                out[k++] = (MRSpread){-1-i, i, 2};
                continue;
            }
        }
        if (open && !(f & MRWide)) {
            out[k-1].second = i;
            out[k-1].count = 2;
            open = 0;
        } else {
            out[k++] = (MRSpread){i, 0, 1};
            open = !(f & MRWide) && !(i == 0 && cover);
        }
    }
    return k;
}

size_t MRKey(char *out, size_t cap, const char *source, const char *series, const char *chapter) {
    const char *parts[] = {"remote", source, series, chapter};
    const char hex[] = "0123456789ABCDEF";
    size_t n = 0;
    if (!out || !cap) return 0;
    for (int i = 0; i < (chapter ? 4 : 3); i++) {
        if (!parts[i] || !*parts[i]) return 0;
        if (i) {
            if (cap-n < 2) return 0;
            out[n++] = ':';
        }
        for (const unsigned char *p = (const unsigned char *)parts[i]; *p; p++) {
            unsigned c = *p;
            if (cap-n < 2) return 0;
            if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~')
                out[n++] = (char)c;
            else {
                if (cap-n < 4) return 0;
                out[n++] = '%';
                out[n++] = hex[c >> 4];
                out[n++] = hex[c & 15];
            }
        }
    }
    out[n] = 0;
    return n;
}

int MRRange(unsigned long long off, unsigned long long len, unsigned long long end) {
    return off <= end && len <= end-off;
}

static int same(const char *s, const char *target) {
    while (*s && *target) {
        int c = *s++;
        if (c >= 'A' && c <= 'Z') c += 32;
        if (c != *target++) return 0;
    }
    return !*s && !*target;
}

int MRImagePath(const char *s) {
    if (!s) return 0;
    const char *part = s, *ext = NULL;
    for (;; s++) {
        if (*s == ':' || *s == '\\' || (*s && (unsigned char)*s < 32)) return 0;
        if (*s == '.') ext = s+1;
        if (!*s || *s == '/') {
            if (s == part || *part == '.') return 0;
            if (s-part == 8) {
                char component[9] = {0};
                for (int j=0; j<8; j++) component[j] = part[j];
                if (same(component, "__macosx")) return 0;
            }
            if (!*s) break;
            part = s+1;
            ext = NULL;
        }
    }
    return ext && (same(ext,"jpg") || same(ext,"jpeg") || same(ext,"png") ||
                   same(ext,"gif") || same(ext,"webp"));
}
