#include "MLBridge.h"
#include "onnxruntime_c_api.h"
#include "sherpa.h"
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <unistd.h>

static _Thread_local char error[512];
const char *sf_error(void) { return error; }
#define TRY(expr) do { OrtStatus *s_ = (expr); if (s_) { \
  snprintf(error,sizeof(error),"%s",a->GetErrorMessage(s_)); \
  a->ReleaseStatus(s_); goto fail; } } while(0)
struct SFEncoder {
  const OrtApi *a;
  OrtEnv *env;
  OrtSession *session;
  OrtMemoryInfo *memory;
  OrtAllocator *allocator;
  size_t inputs;
  char *names[4], *output;
  int64_t width;
};

void sf_close(SFEncoder *m) {
  if (!m) return;
  const OrtApi *a=m->a;
  for (int i=0;i<4;++i) if (m->names[i]) m->allocator->Free(m->allocator,m->names[i]);
  if (m->output) m->allocator->Free(m->allocator,m->output);
  if (m->memory) a->ReleaseMemoryInfo(m->memory);
  if (m->session) a->ReleaseSession(m->session);
  if (m->env) a->ReleaseEnv(m->env);
  free(m);
}
SFEncoder *sf_open(const char *file, int threads) {
  const OrtApi *a=OrtGetApiBase()->GetApi(ORT_API_VERSION);
  if (!a) return NULL;
  SFEncoder *m=calloc(1,sizeof(*m));
  if (!m) return NULL;
  m->a=a;
  OrtSessionOptions *opts=NULL;
  OrtTypeInfo *type=NULL;
  TRY(a->CreateEnv(ORT_LOGGING_LEVEL_ERROR,"ShotFinder",&m->env));
  TRY(a->CreateSessionOptions(&opts));
  TRY(a->SetIntraOpNumThreads(opts,threads));
  TRY(a->SetInterOpNumThreads(opts,1));
  TRY(a->AddSessionConfigEntry(opts,"session.intra_op.allow_spinning","0"));
  TRY(a->AddSessionConfigEntry(opts,"session.inter_op.allow_spinning","0"));
  TRY(a->SetSessionGraphOptimizationLevel(opts,ORT_ENABLE_ALL));
  TRY(a->CreateSession(m->env,file,opts,&m->session));
  TRY(a->CreateCpuMemoryInfo(OrtArenaAllocator,OrtMemTypeDefault,&m->memory));
  TRY(a->GetAllocatorWithDefaultOptions(&m->allocator));
  TRY(a->SessionGetInputCount(m->session,&m->inputs));
  if (!m->inputs || m->inputs>4) {snprintf(error,sizeof(error),"Unexpected model inputs");goto fail;}
  for (size_t i=0;i<m->inputs;++i) {
    TRY(a->SessionGetInputName(m->session,i,m->allocator,&m->names[i]));
    TRY(a->SessionGetInputTypeInfo(m->session,i,&type));
    const OrtTensorTypeAndShapeInfo *shape=NULL;
    size_t n=0;
    int64_t dims[5]={0};
    ONNXTensorElementDataType elem;
    TRY(a->CastTypeInfoToTensorInfo(type,&shape));
    TRY(a->GetDimensionsCount(shape,&n));
    if(n>5 || n<2) goto fail;
    TRY(a->GetDimensions(shape,dims,n));
    TRY(a->GetTensorElementType(shape,&elem));
    if(n==2) m->width=dims[1];
#ifdef SF_INSPECT
    printf("input %s type %d shape %lld %lld %lld %lld\n",m->names[i],elem,dims[0],dims[1],dims[2],dims[3]);
#endif
    a->ReleaseTypeInfo(type);type=NULL;
  }
  TRY(a->SessionGetOutputName(m->session,0,m->allocator,&m->output));
#ifdef SF_INSPECT
  printf("output %s\n",m->output);
#endif
  a->ReleaseSessionOptions(opts);
  return m;
fail:
  if(type) a->ReleaseTypeInfo(type);
  if(opts) a->ReleaseSessionOptions(opts);
  sf_close(m);
  return NULL;
}
int sf_infer(SFEncoder *m,const float *pixels,const int64_t *ids,int length,float *out) {
  const OrtApi *a=m->a;
  int success=0;
  OrtValue *values[4]={NULL},*result=NULL;
  OrtTensorTypeAndShapeInfo *shape=NULL;
  int64_t padded[128]={0},mask[128]={0},types[128]={0};
  if (ids && (length<2 || length>128 || m->width>128)) return 0;
  if(ids) {
    for(int i=0;i<length;++i) {padded[i]=ids[i];mask[i]=1;}
    if(m->width>0) length=(int)m->width;
  }
  for (size_t i=0;i<m->inputs;++i) {
    if (pixels) {
      int64_t dims[]={1,3,224,224};
      TRY(a->CreateTensorWithDataAsOrtValue(m->memory,(void*)pixels,3*224*224*sizeof(float),dims,4,ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT,&values[i]));
    } else {
      int64_t dims[]={1,length};
      int64_t *data=strstr(m->names[i],"mask")?mask:(strstr(m->names[i],"type")?types:padded);
      TRY(a->CreateTensorWithDataAsOrtValue(m->memory,data,length*sizeof(int64_t),dims,2,ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64,&values[i]));
    }
  }
  TRY(a->Run(m->session,NULL,(const char *const*)m->names,(const OrtValue *const*)values,m->inputs,(const char *const*)&m->output,1,&result));
  TRY(a->GetTensorTypeAndShape(result,&shape));
  size_t count=0;
  ONNXTensorElementDataType elem;
  TRY(a->GetTensorShapeElementCount(shape,&count));
  TRY(a->GetTensorElementType(shape,&elem));
  if (count!=512 || elem!=ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) {
    snprintf(error,sizeof(error),"Unexpected output %zu",count);goto fail;
  }
  float *data=NULL;
  TRY(a->GetTensorMutableData(result,(void**)&data));
  double norm=0;
  for(int i=0;i<512;i++) norm+=data[i]*data[i];
  if(!(norm>1e-12) || !isfinite(norm)) goto fail;
  float scale=1.0/sqrt(norm);
  for(int i=0;i<512;i++) out[i]=data[i]*scale;
  success=1;
fail:
  for(size_t i=0;i<m->inputs;++i) if(values[i]) a->ReleaseValue(values[i]);
  if(shape) a->ReleaseTensorTypeAndShapeInfo(shape);
  if(result) a->ReleaseValue(result);
  return success;
}

#define SF_RING (16000 * 24)
struct SFVoice {
  const SherpaOnnxOfflineRecognizer *rec;
  const SherpaOnnxVoiceActivityDetector *vad;
  char *text;
  int64_t total;
  float ring[SF_RING];
};
SFVoice *sf_voice(const char *model, const char *tokens, const char *vad) {
  if(access(model,R_OK)||access(tokens,R_OK)||access(vad,R_OK)) return NULL;
  SFVoice *v=calloc(1,sizeof(*v));
  if(!v) return NULL;
  SherpaOnnxOfflineRecognizerConfig c={0};
  c.feat_config.sample_rate=16000;
  c.feat_config.feature_dim=80;
  c.model_config.sense_voice.model=model;
  c.model_config.sense_voice.language="auto";
  c.model_config.sense_voice.use_itn=1;
  c.model_config.tokens=tokens;
  c.model_config.num_threads=3;
  c.model_config.provider="cpu";
  c.decoding_method="greedy_search";
  v->rec=SherpaOnnxCreateOfflineRecognizer(&c);
  if(!v->rec){sf_release(v);return NULL;}
  SherpaOnnxVadModelConfig vc={0};
  vc.silero_vad.model=vad;
  vc.silero_vad.threshold=0.4f;
  vc.silero_vad.min_silence_duration=0.38f;
  vc.silero_vad.min_speech_duration=0.17f;
  vc.silero_vad.max_speech_duration=8.0f;
  vc.silero_vad.window_size=512;
  vc.sample_rate=16000;
  vc.num_threads=1;
  vc.provider="cpu";
  v->vad=SherpaOnnxCreateVoiceActivityDetector(&vc,30);
  if(!v->vad){sf_release(v);return NULL;}
  return v;
}
void sf_feed(SFVoice *v,const float *data,int size) {
  if(size>0) {
    for(int i=0;i<size;++i) v->ring[(v->total+i)%SF_RING]=data[i];
    v->total+=size;
    SherpaOnnxVoiceActivityDetectorAcceptWaveform(v->vad,data,size);
  }
  else SherpaOnnxVoiceActivityDetectorFlush(v->vad);
}
const char *sf_next(SFVoice *v,double *start,double *end) {
  free(v->text);v->text=NULL;
  while(!SherpaOnnxVoiceActivityDetectorEmpty(v->vad)){
    const SherpaOnnxSpeechSegment *s=SherpaOnnxVoiceActivityDetectorFront(v->vad);
    if(!s) return NULL;
    *start=s->start/16000.0;
    *end=(s->start+s->n)/16000.0;
    const SherpaOnnxOfflineStream *stream=SherpaOnnxCreateOfflineStream(v->rec);
    if(stream) {
      // VAD can miss a quiet initial syllable. Only prepend real samples, never
      // subtract padding from the reported speech position.
      int64_t available=s->start-(v->total>SF_RING?v->total-SF_RING:0);
      int extra=available>0?(available>5600?5600:(int)available):0;
      float *padded=extra?malloc((s->n+extra)*sizeof(float)):NULL;
      if(padded) {
        for(int i=0;i<extra;++i) padded[i]=v->ring[(s->start-extra+i)%SF_RING];
        memcpy(padded+extra,s->samples,s->n*sizeof(float));
      }
      SherpaOnnxAcceptWaveformOffline(stream,16000,padded?padded:s->samples,s->n+(padded?extra:0));
      SherpaOnnxDecodeOfflineStream(v->rec,stream);
      free(padded);
      const SherpaOnnxOfflineRecognizerResult *r=SherpaOnnxGetOfflineStreamResult(stream);
      if(r) {
        if(r->text && r->text[0]) v->text=strdup(r->text);
        SherpaOnnxDestroyOfflineRecognizerResult(r);
      }
      SherpaOnnxDestroyOfflineStream(stream);
    }
    SherpaOnnxDestroySpeechSegment(s);
    SherpaOnnxVoiceActivityDetectorPop(v->vad);
    if(v->text) return v->text;
  }
  return NULL;
}
void sf_release(SFVoice *v) {
  if(!v) return;
  if(v->vad) SherpaOnnxDestroyVoiceActivityDetector(v->vad);
  if(v->rec) SherpaOnnxDestroyOfflineRecognizer(v->rec);
  free(v->text);free(v);
}
