#pragma once
#include <stdint.h>
// One encoder per model. Calls from the same queue are serialized.
typedef struct SFEncoder SFEncoder;
SFEncoder *sf_open(const char *file, int threads);
void sf_close(SFEncoder *model);
int sf_infer(SFEncoder *model, const float *pixels, const int64_t *ids, int length, float *out);
const char *sf_error(void);
typedef struct SFVoice SFVoice;
SFVoice *sf_voice(const char *model, const char *tokens, const char *vad);
void sf_feed(SFVoice *v, const float *data, int size);
const char *sf_next(SFVoice *v, double *start, double *end);
void sf_release(SFVoice *v);
