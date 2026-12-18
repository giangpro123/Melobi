#ifndef SFE_MINIAUDIO_CONFIG_H
#define SFE_MINIAUDIO_CONFIG_H
#define MA_NO_DECODING
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_NODE_GRAPH
#define MA_NO_ENGINE
#if defined(__APPLE__)
#define MA_NO_RUNTIME_LINKING
#endif
#include "third_party/miniaudio.h"
#endif
