// JNI bridge for the vendored TinyASR C API (Apache-2.0, see third_party/tinyasr).
// All calls for one session must happen on the same worker thread; TinyAsrRunner
// guarantees that. Errors from the C API are surfaced through nativeLastError().

#define _GNU_SOURCE
#include <jni.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

#include "tinyasr.h"

static _Thread_local char g_error[512];

static void set_error(const char *msg, const char *fallback) {
    const char *text = (msg != NULL && msg[0] != '\0') ? msg : fallback;
    snprintf(g_error, sizeof g_error, "%s", text != NULL ? text : "tinyasr error");
}

static char *copy_utf(JNIEnv *env, jstring value) {
    if (value == NULL) return NULL;
    const char *chars = (*env)->GetStringUTFChars(env, value, NULL);
    if (chars == NULL) return NULL;
    char *copy = strdup(chars);
    (*env)->ReleaseStringUTFChars(env, value, chars);
    return copy;
}

JNIEXPORT jstring JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeLastError(JNIEnv *env, jclass clazz) {
    (void) clazz;
    return (*env)->NewStringUTF(env, g_error[0] != '\0' ? g_error : "tinyasr error");
}

JNIEXPORT jint JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeVersion(JNIEnv *env, jclass clazz) {
    (void) env;
    (void) clazz;
    return (jint) tinyasr_version();
}

// Pins the calling thread to the fastest CPU cluster and returns how many cores
// it found there (0 when unknown). Must run on the thread that drives tinyasr.
JNIEXPORT jint JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativePinBigCores(JNIEnv *env, jclass clazz) {
    (void) env;
    (void) clazz;
    int cap[CPU_SETSIZE], n = 0, max = 0, big = 0;
    for (; n < CPU_SETSIZE; n++) {
        char path[64];
        snprintf(path, sizeof path, "/sys/devices/system/cpu/cpu%d/cpu_capacity", n);
        FILE *f = fopen(path, "r");
        if (f == NULL) break;
        if (fscanf(f, "%d", &cap[n]) != 1) cap[n] = 0;
        fclose(f);
        if (cap[n] > max) max = cap[n];
    }
    cpu_set_t set;
    CPU_ZERO(&set);
    for (int i = 0; i < n; i++) {
        if (max > 0 && cap[i] * 10 >= max * 9) {
            CPU_SET(i, &set);
            big++;
        }
    }
    if (big > 0) sched_setaffinity(0, sizeof set, &set);
    return (jint) big;
}

JNIEXPORT jlong JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeLoad(
    JNIEnv *env, jclass clazz, jstring asr_path, jstring vad_path, jstring para_path, jint threads) {
    (void) clazz;
    g_error[0] = '\0';
    char *asr = copy_utf(env, asr_path);
    char *vad = copy_utf(env, vad_path);
    char *para = copy_utf(env, para_path);
    if (asr == NULL || vad == NULL) {
        free(asr);
        free(vad);
        free(para);
        set_error("missing model path", NULL);
        return 0;
    }
    char err[512];
    err[0] = '\0';
    tinyasr_models *models = tinyasr_load_file(asr, vad, err, sizeof err);
    if (models == NULL) {
        set_error(err, "could not load tinyasr models");
        free(asr);
        free(vad);
        free(para);
        return 0;
    }
    if (para != NULL && para[0] != '\0') {
        err[0] = '\0';
        if (tinyasr_set_para_file(models, para, err, sizeof err) != 1) {
            set_error(err, "could not load tinyasr paragraph model");
            tinyasr_free(models);
            free(asr);
            free(vad);
            free(para);
            return 0;
        }
    }
    uint32_t width = threads > 0 ? (uint32_t) threads : 1u;
    tinyasr_set_threads(models, width);
    free(asr);
    free(vad);
    free(para);
    return (jlong) (intptr_t) models;
}

JNIEXPORT jlong JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeSessionNew(
    JNIEnv *env, jclass clazz, jlong models, jstring language, jstring title, jstring description,
    jstring caption) {
    (void) clazz;
    g_error[0] = '\0';
    tinyasr_models *m = (tinyasr_models *) (intptr_t) models;
    if (m == 0) {
        set_error("models not loaded", NULL);
        return 0;
    }
    char *lang = copy_utf(env, language);
    if (lang == NULL || lang[0] == '\0') {
        free(lang);
        set_error("missing language", NULL);
        return 0;
    }
    char err[512];
    err[0] = '\0';
    tinyasr_session *s = tinyasr_session_new(m, lang, NULL, 0, 0, err, sizeof err);
    free(lang);
    if (s == NULL) {
        set_error(err, "could not create tinyasr session");
        return 0;
    }
    if (title != NULL || description != NULL || caption != NULL) {
        char *t = copy_utf(env, title);
        char *d = copy_utf(env, description);
        char *c = copy_utf(env, caption);
        tinyasr_session_set_context(s, t, d, c, 0.0f);
        free(t);
        free(d);
        free(c);
    }
    return (jlong) (intptr_t) s;
}

JNIEXPORT jstring JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativePush(
    JNIEnv *env, jclass clazz, jlong session, jfloatArray pcm) {
    (void) clazz;
    tinyasr_session *s = (tinyasr_session *) (intptr_t) session;
    if (s == 0 || pcm == NULL) return NULL;
    jsize length = (*env)->GetArrayLength(env, pcm);
    if (length <= 0) return NULL;
    jfloat *samples = (*env)->GetFloatArrayElements(env, pcm, NULL);
    if (samples == NULL) return NULL;
    const char *json = tinyasr_session_push(s, samples, (size_t) length);
    (*env)->ReleaseFloatArrayElements(env, pcm, samples, JNI_ABORT);
    if (json == NULL) return NULL;
    return (*env)->NewStringUTF(env, json);
}

JNIEXPORT jstring JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeFinish(
    JNIEnv *env, jclass clazz, jlong session) {
    (void) clazz;
    tinyasr_session *s = (tinyasr_session *) (intptr_t) session;
    if (s == 0) return NULL;
    const char *json = tinyasr_session_finish(s);
    if (json == NULL) return NULL;
    return (*env)->NewStringUTF(env, json);
}

JNIEXPORT void JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeFreeSession(
    JNIEnv *env, jclass clazz, jlong session) {
    (void) env;
    (void) clazz;
    tinyasr_session *s = (tinyasr_session *) (intptr_t) session;
    if (s != NULL) tinyasr_session_free(s);
}

JNIEXPORT void JNICALL
Java_io_github_ccch1mneyyy_dsh_1app_voice_TinyAsrNative_nativeFreeModels(
    JNIEnv *env, jclass clazz, jlong models) {
    (void) env;
    (void) clazz;
    tinyasr_models *m = (tinyasr_models *) (intptr_t) models;
    if (m != NULL) tinyasr_free(m);
}
