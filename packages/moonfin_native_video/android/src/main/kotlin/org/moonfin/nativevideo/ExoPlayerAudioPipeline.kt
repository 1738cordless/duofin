package org.moonfin.nativevideo

import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import java.util.concurrent.Executors
import kotlin.math.log10
import kotlin.math.roundToInt

/**
 * Every effect call goes through the audio server, which can stall for
 * seconds while it sets up a passthrough track, so they all run on one
 * background thread and the main thread never waits on them.
 */
class ExoPlayerAudioPipeline {
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var equalizer: Equalizer? = null

    @Volatile
    var normalizationGainDb: Float? = null
        set(value) {
            field = value
            effectThread.execute(::applyGain)
        }

    @Volatile
    var userBoostMb: Int = 0
        set(value) {
            field = value.coerceIn(0, MAX_BOOST_MB)
            effectThread.execute(::applyGain)
        }

    @Volatile
    var equalizerPreset: String = "off"
        set(value) {
            field = value.trim().lowercase()
            effectThread.execute(::applyEqualizer)
        }

    fun setAudioSessionId(audioSessionId: Int) {
        effectThread.execute {
            loudnessEnhancer?.release()
            loudnessEnhancer = runCatching {
                LoudnessEnhancer(audioSessionId)
            }.getOrNull()
            equalizer?.release()
            equalizer = if (audioSessionId > 0) {
                runCatching { Equalizer(0, audioSessionId) }.getOrNull()
            } else {
                null
            }
            applyGain()
            applyEqualizer()
        }
    }

    fun release() {
        effectThread.execute {
            loudnessEnhancer?.release()
            loudnessEnhancer = null
            equalizer?.release()
            equalizer = null
        }
    }

    private fun applyGain() {
        val enhancer = loudnessEnhancer ?: return
        val normalizationMb = normalizationGainDb?.times(100f)?.toInt() ?: 0
        val targetGain = (normalizationMb + userBoostMb).coerceIn(-6000, 6000)
        val enabled = normalizationGainDb != null || userBoostMb > 0
        runCatching {
            enhancer.setEnabled(enabled)
            enhancer.setTargetGain(if (enabled) targetGain else 0)
        }.onFailure {
            loudnessEnhancer?.release()
            loudnessEnhancer = null
        }
    }

    private fun applyEqualizer() {
        val eq = equalizer ?: return
        val gains = curveFor(equalizerPreset)
        if (gains == null) {
            runCatching { eq.enabled = false }
            return
        }
        runCatching {
            val range = eq.bandLevelRange
            val minMb = range[0].toInt()
            val maxMb = range[1].toInt()
            val bandCount = eq.numberOfBands.toInt()
            eq.enabled = true
            for (band in 0 until bandCount) {
                val centerHz = eq.getCenterFreq(band.toShort()) / 1000.0
                val gainDb = interpolateGain(gains, BAND_FREQUENCIES, centerHz)
                val levelMb = (gainDb * 100.0).roundToInt().coerceIn(minMb, maxMb)
                eq.setBandLevel(band.toShort(), levelMb.toShort())
            }
        }.onFailure {
            runCatching { eq.release() }
            equalizer = null
        }
    }

    companion object {
        private val effectThread = Executors.newSingleThreadExecutor { runnable ->
            Thread(runnable, "moonfin-audio-effects").apply { isDaemon = true }
        }

        /** 150% output is about +3.52 dB; never let user boost exceed that. */
        private const val MAX_BOOST_MB = 352
        const val MAX_BOOST_LEVEL = 5

        private val BAND_FREQUENCIES = doubleArrayOf(
            31.0, 62.0, 125.0, 250.0, 500.0,
            1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
        )

        // Kept in sync with lib/playback/audio_effects.dart. Gains stay at or
        // below +4.5 dB so equalizer boosts do not clip or sound harsh.
        private val PRESET_CURVES: Map<String, DoubleArray> = mapOf(
            "bass" to doubleArrayOf(4.5, 4.0, 3.0, 1.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
            "vocal" to doubleArrayOf(-1.0, -1.0, 0.0, 1.5, 3.5, 3.5, 2.5, 1.5, 1.0, 0.0),
            "movie" to doubleArrayOf(2.5, 2.5, 1.5, 1.0, 0.0, 1.0, 1.5, 2.5, 3.5, 2.5),
            "night" to doubleArrayOf(-2.5, -2.0, -1.0, 0.0, 1.5, 2.5, 2.5, 1.5, 0.0, -1.0),
            "rock" to doubleArrayOf(4.0, 3.5, 2.0, 0.0, -1.0, 0.0, 1.5, 3.0, 4.0, 3.0),
            "jazz" to doubleArrayOf(2.5, 2.0, 1.0, 1.5, -1.0, -1.0, 1.0, 1.5, 2.5, 2.5),
            "classical" to doubleArrayOf(3.5, 2.5, 1.5, 1.0, 0.0, -1.0, -1.0, -1.5, -2.5, -2.5),
            "podcast" to doubleArrayOf(-2.5, -2.5, -1.5, 0.0, 2.5, 3.5, 3.5, 2.5, 1.0, 0.0),
        )

        @JvmStatic
        fun boostMbForLevel(level: Int): Int {
            val clamped = level.coerceIn(0, MAX_BOOST_LEVEL)
            return (2000.0 * log10(1.0 + clamped * 0.1)).roundToInt()
                .coerceIn(0, MAX_BOOST_MB)
        }

        private fun curveFor(preset: String): DoubleArray? {
            if (preset == "off" || preset.isEmpty()) return null
            val gains = PRESET_CURVES[preset] ?: return null
            return if (gains.all { it == 0.0 }) null else gains
        }

        private fun interpolateGain(gains: DoubleArray, freqs: DoubleArray, hz: Double): Double {
            if (hz <= freqs.first()) return gains.first()
            if (hz >= freqs.last()) return gains.last()
            for (i in 0 until freqs.size - 1) {
                val f0 = freqs[i]
                val f1 = freqs[i + 1]
                if (hz <= f1) {
                    val t = (log10(hz) - log10(f0)) / (log10(f1) - log10(f0))
                    return gains[i] + (gains[i + 1] - gains[i]) * t.coerceIn(0.0, 1.0)
                }
            }
            return gains.last()
        }
    }
}
