package io.github.ccch1mneyyy.dsh_app.voice

/**
 * JNI entry points of the vendored TinyASR library (`libtinyasr_jni.so`, built by
 * `tooling/build-tinyasr.sh`). Calls on one model/session must stay on one thread.
 */
object TinyAsrNative {
    init {
        System.loadLibrary("tinyasr_jni")
    }

    external fun nativeVersion(): Int
    external fun nativePinBigCores(): Int
    external fun nativeLoad(asrPath: String, vadPath: String, paraPath: String?, threads: Int): Long
    external fun nativeSessionNew(
        models: Long,
        language: String,
        title: String?,
        description: String?,
        caption: String?,
    ): Long
    external fun nativePush(session: Long, pcm: FloatArray): String?
    external fun nativeFinish(session: Long): String?
    external fun nativeFreeSession(session: Long)
    external fun nativeFreeModels(models: Long)
    external fun nativeLastError(): String?
}
