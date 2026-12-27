package io.github.ccch1mneyyy.dsh_app.speech

/**
 * Whether a voice call is driving the microphone and the communication audio
 * route. `CompanionVoicePlugin` (Edge TTS, the phone's own voice and external
 * services) reads it so a call's replies play through the communication
 * attributes: the platform echo canceller then references the app's own voice
 * instead of the microphone hearing it as the person speaking.
 */
internal object CallAudio {
    @Volatile
    var active: Boolean = false
}
