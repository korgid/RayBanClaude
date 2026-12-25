// Stands in for the meeting's recognition engine in the simulator (screenshots only): it is built for the iPhone alone,
// and without a recognizer the app says that the model could not be opened. Never linked into the app that is delivered.
#include <stdint.h>
const void *SherpaOnnxCreateOfflineRecognizer(const void *config) { return 0; }
void SherpaOnnxDestroyOfflineRecognizer(const void *recognizer) {}
const void *SherpaOnnxCreateOfflineStream(const void *recognizer) { return 0; }
void SherpaOnnxDestroyOfflineStream(const void *stream) {}
void SherpaOnnxAcceptWaveformOffline(const void *stream, int32_t rate, const float *samples, int32_t count) {}
void SherpaOnnxDecodeOfflineStream(const void *recognizer, const void *stream) {}
const void *SherpaOnnxGetOfflineStreamResult(const void *stream) { return 0; }
void SherpaOnnxDestroyOfflineRecognizerResult(const void *result) {}
// The app's own voice: not there either, the simulator speaks with the iPhone's
const void *SherpaOnnxCreateOfflineTts(const void *config) { return 0; }
void SherpaOnnxDestroyOfflineTts(const void *tts) {}
const void *SherpaOnnxOfflineTtsGenerateWithConfig(const void *tts, const char *text, const void *config, void *callback, void *arg) { return 0; }
void SherpaOnnxDestroyOfflineTtsGeneratedAudio(const void *audio) {}
