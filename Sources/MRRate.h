#pragma once

// Call on the single catalog queue. Times are monotonic seconds.
typedef struct {
    double next;
    double recent[35];
    unsigned count;
} MRRate;

static inline double MRDelay(MRRate *rate, double now, int home) {
    unsigned kept=0;
    for (unsigned i=0;i<rate->count;i++)
        if (now-rate->recent[i]<60) rate->recent[kept++]=rate->recent[i];
    rate->count=kept;
    double ready=rate->next;
    if (home && kept==35 && rate->recent[0]+60>ready) ready=rate->recent[0]+60;
    return ready>now ? ready-now : 0;
}

static inline int MRBegin(MRRate *rate, double now, double gap, int home) {
    if (MRDelay(rate,now,home)>0) return 0;
    if (home) rate->recent[rate->count++]=now;
    rate->next=now+gap;
    return 1;
}

static inline void MRPause(MRRate *rate, double now, double seconds) {
    if (now+seconds>rate->next) rate->next=now+seconds;
}
