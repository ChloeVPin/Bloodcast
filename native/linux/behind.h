// What lies behind the window, as far as Linux lets an app see it.
#pragma once
#include "gpu.h"

typedef struct Behind Behind;

typedef struct {
    const uint8_t *rgba;
    int   w, h;
    float x, y;  // where the frame begins in it
    float scale; // its pixels per point of the frame
} BehindPicture;

Behind *bloodcast_behind_open(BloodcastGpuKind kind);
void    bloodcast_behind_close(Behind *b);
// Its Xlib display, which the renderer draws through as well. NULL when there is none.
void   *bloodcast_behind_display(Behind *b);
int     bloodcast_behind_depth(void *display, unsigned visual);
void    bloodcast_behind_place(Behind *b, const char *output, float x, float y, float w_pt, float h_pt, float scale, float margin_pt, uint32_t window);
bool    bloodcast_behind_look(Behind *b, bool light);
void    bloodcast_behind_forget(Behind *b);
bool    bloodcast_behind_changed(Behind *b);
int     bloodcast_behind_fd(Behind *b);
const BehindPicture *bloodcast_behind_picture(Behind *b);
// For tests: this is what lies behind, until `forget`.
Behind *bloodcast_gpu_behind(BloodcastGpu *g);
void    bloodcast_behind_pretend(Behind *b, const uint8_t *rgba, int w, int h, float x, float y, float scale);
