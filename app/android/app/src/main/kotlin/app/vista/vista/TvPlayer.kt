package app.vista.vista

import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.graphics.Color
import android.hardware.display.DisplayManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.AudioTrackAudioOutputProvider
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.audio.DefaultAudioTrackBufferSizeProvider
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.video.VideoFrameMetadataListener
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import androidx.media3.ui.SubtitleView
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

@OptIn(UnstableApi::class)
class TvPlayers(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())
    private val players = mutableMapOf<Int, TvPlayer>()
    private val restoreMode = Runnable { setMode(0) }

    /** Quante volte lo schermo ha cambiato frequenza: ogni volta è un'interruzione. */
    private var switches = 0
    private var hertz = refreshRate()
    private val displays = activity.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
    private val watcher = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = Unit

        override fun onDisplayRemoved(displayId: Int) = Unit

        override fun onDisplayChanged(displayId: Int) {
            if (refreshRate() == hertz) return
            hertz = refreshRate()
            switches++
        }
    }

    init {
        channel.setMethodCallHandler(this)
        displays.registerDisplayListener(watcher, main)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id") ?: 0
        val player = players[id]
        when (call.method) {
            "open" -> {
                val p = player ?: TvPlayer(
                    this,
                    activity,
                    id,
                    live = call.argument<Boolean>("live") == true,
                    maxHeight = call.argument<Int>("maxHeight"),
                ).also { players[id] = it }
                main.removeCallbacks(restoreMode)
                p.stage.picture = call.argument<String>("picture") ?: "fit"
                call.argument<List<Int>>("bounds")?.let { p.stage.place(it) }
                p.volume(call.argument<Number>("volume")?.toFloat() ?: 1f)
                p.open(
                    turn = call.argument<Int>("turn") ?: 0,
                    url = call.argument<String>("url") ?: "",
                    headers = call.argument<Map<String, String>>("headers") ?: emptyMap(),
                    start = call.argument<Number>("start")?.toLong() ?: 0L,
                    play = call.argument<Boolean>("play") != false,
                    audio = call.argument<List<String>>("audio") ?: emptyList(),
                    text = call.argument<List<String>>("text") ?: emptyList(),
                )
                result.success(null)
            }
            "stop" -> {
                player?.stop()
                restoreModeLater()
                result.success(null)
            }
            "dispose" -> {
                players.remove(id)?.release()
                restoreModeLater()
                result.success(null)
            }
            "play" -> {
                player?.play()
                result.success(null)
            }
            "pause" -> {
                player?.pause()
                result.success(null)
            }
            "seek" -> {
                player?.seek(call.argument<Number>("to")?.toLong() ?: 0L)
                result.success(null)
            }
            "rate" -> {
                player?.rate(call.argument<Number>("rate")?.toFloat() ?: 1f)
                result.success(null)
            }
            "volume" -> {
                player?.volume(call.argument<Number>("volume")?.toFloat() ?: 1f)
                result.success(null)
            }
            "track" -> {
                player?.select(
                    call.argument<String>("type") ?: "",
                    call.argument<String>("track") ?: "auto",
                )
                result.success(null)
            }
            "picture" -> {
                player?.stage?.picture = call.argument<String>("format") ?: "fit"
                result.success(null)
            }
            "bounds" -> {
                call.argument<List<Int>>("bounds")?.let { player?.stage?.place(it) }
                result.success(null)
            }
            "seekable" -> result.success(player?.seekable() ?: false)
            "mode" -> {
                setMode(call.argument<Int>("mode") ?: 0)
                result.success(null)
            }
            "stats" -> result.success(
                player?.stats()?.plus(
                    mapOf(
                        "refresh" to refreshRate().toDouble(),
                        "asked" to (modes()[asked()] ?: 0.0),
                        "switches" to switches,
                    )
                )
            )
            else -> result.notImplemented()
        }
    }

    fun sleep() = players.values.forEach { it.sleep() }

    fun wake() = players.values.forEach { it.wake() }

    fun release() {
        main.removeCallbacksAndMessages(null)
        channel.setMethodCallHandler(null)
        displays.unregisterDisplayListener(watcher)
        players.values.forEach { it.release() }
        players.clear()
    }

    fun send(event: Map<String, Any?>) = channel.invokeMethod("event", event)

    /** Quale frequenza dare allo schermo lo decide Dart, che risponde con "mode". */
    fun rateKnown(p: TvPlayer, fps: Float) {
        main.post {
            if (!p.stage.visible) return@post
            p.send(
                "rate",
                "fps" to fps.toDouble(),
                "modes" to modes(),
                "asked" to asked(),
                "current" to display().mode.modeId,
            )
        }
    }

    fun onMain(block: () -> Unit) {
        main.post(block)
    }

    /** Senza più video lo schermo torna com'era, ma non fra un canale e l'altro. */
    private fun restoreModeLater() {
        if (players.values.any { it.stage.visible }) return
        main.removeCallbacks(restoreMode)
        main.postDelayed(restoreMode, 3_000)
    }

    @Suppress("DEPRECATION")
    private fun display() = activity.windowManager.defaultDisplay

    private fun refreshRate(): Float = display().refreshRate

    /** Le frequenze dello schermo a questa risoluzione. */
    private fun modes(): Map<Int, Double> {
        val now = display().mode
        return display().supportedModes
            .filter {
                it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight
            }
            .associate { it.modeId to it.refreshRate.toDouble() }
    }

    private fun asked(): Int = activity.window.attributes.preferredDisplayModeId

    private fun setMode(id: Int) {
        val attributes = activity.window.attributes
        if (attributes.preferredDisplayModeId == id) return
        attributes.preferredDisplayModeId = id
        activity.window.attributes = attributes
    }
}

/** Dove si vede il video di un player, sotto all'interfaccia. */
@OptIn(UnstableApi::class)
class Stage(activity: Activity) {
    private val root = activity.findViewById<ViewGroup>(android.R.id.content)
    private val box = FrameLayout(activity)
    val surface = SurfaceView(activity)
    private val subtitles = SubtitleView(activity)
    private val shutter = View(activity)
    private var width = 0
    private var height = 0
    private val cover = Runnable { shutter.visibility = View.VISIBLE }

    var picture = "fit"
        set(value) {
            field = value
            fit()
        }

    var visible = false
        private set(value) {
            field = value
            val v = if (value) View.VISIBLE else View.GONE
            surface.visibility = v
            box.visibility = v
        }

    init {
        box.setBackgroundColor(Color.BLACK)
        box.clipChildren = false
        val fill = ViewGroup.LayoutParams.MATCH_PARENT
        box.addView(surface, FrameLayout.LayoutParams(fill, fill, CENTER))
        shutter.setBackgroundColor(Color.BLACK)
        shutter.visibility = View.GONE
        box.addView(shutter, FrameLayout.LayoutParams(fill, fill))
        box.addView(subtitles, FrameLayout.LayoutParams(fill, fill))
        subtitles.setUserDefaultStyle()
        subtitles.setUserDefaultTextSize()
        visible = false
        // Sopra agli altri video, sotto all'interfaccia, che è l'ultima.
        root.addView(box, root.childCount - 1, FrameLayout.LayoutParams(fill, fill))
        box.addOnLayoutChangeListener { _, l, t, r, b, ol, ot, or, ob ->
            if (r - l != or - ol || b - t != ob - ot) box.post { fit() }
        }
    }

    /** Si apre un video: se tarda, l'ultima immagine di quello prima sparisce. */
    fun show() {
        visible = true
        subtitles.setCues(emptyList())
        box.removeCallbacks(cover)
        box.postDelayed(cover, 800)
    }

    /** È arrivata la prima immagine. */
    fun uncover() {
        box.removeCallbacks(cover)
        shutter.visibility = View.GONE
    }

    fun hide() {
        surface.keepScreenOn = false
        visible = false
        uncover()
    }

    /** Un riquadro invece di tutto lo schermo: sinistra, alto, larghezza, altezza. */
    fun place(bounds: List<Int>) {
        val (left, top, width, height) = bounds
        box.layoutParams = FrameLayout.LayoutParams(width, height).apply {
            leftMargin = left
            topMargin = top
        }
    }

    fun cues(group: CueGroup) = subtitles.setCues(group.cues)

    fun video(w: Int, h: Int) {
        if (w <= 0 || h <= 0) return
        width = w
        height = h
        fit()
    }

    fun remove() = root.removeView(box)

    private fun fit() {
        val bw = box.width
        val bh = box.height
        if (bw == 0 || bh == 0 || width == 0 || height == 0) return
        val ratio = when (picture) {
            "wide" -> 16f / 9f
            "classic" -> 4f / 3f
            else -> (width.toFloat() / height).let {
                // 848×480 non è proprio 16:9: sotto l'1% si riempie lo
                // schermo, come PlayerView, invece di lasciare due fili neri.
                val screen = bw.toFloat() / bh
                if (abs(it / screen - 1f) < 0.01f) screen else it
            }
        }
        val inside = min(bw.toFloat(), bh * ratio)
        val outside = max(bw.toFloat(), bh * ratio)
        val (w, h) = when (picture) {
            "stretch" -> bw to bh
            "zoom" -> outside.roundToInt() to (outside / ratio).roundToInt()
            else -> inside.roundToInt() to (inside / ratio).roundToInt()
        }
        val p = surface.layoutParams as FrameLayout.LayoutParams
        if (p.width == w && p.height == h) return
        p.width = w
        p.height = h
        p.gravity = CENTER
        surface.layoutParams = p
    }

    private companion object {
        const val CENTER = android.view.Gravity.CENTER
    }
}

@OptIn(UnstableApi::class)
class TvPlayer(
    private val owner: TvPlayers,
    private val activity: Activity,
    private val id: Int,
    private val live: Boolean,
    /** Per un riquadro: la qualità che basta. `null`: a schermo intero. */
    private val maxHeight: Int?,
) : Player.Listener, AnalyticsListener {
    val stage = Stage(activity)
    private var exo: ExoPlayer? = null
    private val http = DefaultHttpDataSource.Factory()
        .setAllowCrossProtocolRedirects(true)
        .setConnectTimeoutMs(10_000)
        .setReadTimeoutMs(15_000)
    private val ticker = Handler(Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            position()
            ticker.postDelayed(this, 500)
        }
    }

    private var turn = 0
    private var url = ""
    private var asHls = false
    private var asleep = false
    private var rendered = false
    private var decoder = ""
    private var clock: FrameClock? = null
    private var seeking = false
    private var stalls = 0
    private var underruns = 0
    private var audioErrors = 0

    private fun bufferMb(): Int {
        val am = activity.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return (am.memoryClass / 4).coerceIn(24, 64) / (if (maxHeight == null) 1 else 4)
    }

    /**
     * L'audio pronto per l'uscita dura il doppio del normale: un rallentamento
     * del dispositivo non si sente. Le code dei decoder hanno un thread loro
     * anche prima di Android 12.
     *
     * Un riquadro decodifica sempre l'audio: quello Dolby mandato così com'è
     * all'impianto è uno solo per volta, e non si può azzittire.
     */
    private fun renderers() = object : DefaultRenderersFactory(activity) {
        override fun buildAudioSink(
            context: Context,
            enableFloatOutput: Boolean,
            enableAudioOutputPlaybackParams: Boolean,
        ): AudioSink = DefaultAudioSink.Builder(context)
            .setEnableFloatOutput(enableFloatOutput)
            .setEnableAudioOutputPlaybackParameters(enableAudioOutputPlaybackParams)
            .setAudioOutputProvider(
                AudioTrackAudioOutputProvider.Builder(context.takeIf { maxHeight == null })
                    .setAudioTrackBufferSizeProvider(
                        DefaultAudioTrackBufferSizeProvider.Builder()
                            .setTargetPcmBufferDurationUs(1_000_000)
                            .setPassthroughBufferDurationUs(500_000)
                            .build()
                    )
                    .build()
            )
            .build()
    }.setEnableDecoderFallback(true).forceEnableMediaCodecAsynchronousQueueing()

    private fun ensure(): ExoPlayer = exo ?: run {
        val loads = DefaultLoadControl.Builder()
            .setTargetBufferBytes(bufferMb() * 1024 * 1024)
            .setPrioritizeTimeOverSizeThresholds(false)
            // Minimo e massimo uguali: il server manda dati di continuo, senza
            // pause in cui chiudere la connessione.
            .setBufferDurationsMs(50_000, 50_000, if (live) 2_000 else 1_500, 5_000)
            .build()
        val extractors = DefaultExtractorsFactory()
            .setTsExtractorFlags(DefaultTsPayloadReaderFactory.FLAG_ALLOW_NON_IDR_KEYFRAMES)
        ExoPlayer.Builder(activity)
            .setRenderersFactory(renderers())
            .setMediaSourceFactory(
                DefaultMediaSourceFactory(
                    DefaultDataSource.Factory(activity, http),
                    extractors,
                )
            )
            .setLoadControl(loads)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                    .build(),
                // Più riquadri insieme si toglierebbero l'audio a vicenda.
                maxHeight == null,
            )
            .setVideoChangeFrameRateStrategy(C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()
            .also {
                it.addListener(this)
                it.addAnalyticsListener(this)
                it.setVideoSurfaceView(stage.surface)
                if (maxHeight != null) {
                    it.trackSelectionParameters = it.trackSelectionParameters.buildUpon()
                        .setMaxVideoSize(Int.MAX_VALUE, maxHeight)
                        .build()
                }
                exo = it
            }
    }

    fun open(
        turn: Int,
        url: String,
        headers: Map<String, String>,
        start: Long,
        play: Boolean,
        audio: List<String>,
        text: List<String>,
    ) {
        val p = ensure()
        stage.show()
        this.turn = turn
        this.url = url
        asHls = false
        asleep = false
        rendered = false
        decoder = ""
        seeking = false
        stalls = 0
        underruns = 0
        audioErrors = 0
        val agent = headers.entries.firstOrNull { it.key.equals("User-Agent", true) }
        http.setUserAgent(agent?.value)
        http.setDefaultRequestProperties(headers.filterKeys { !it.equals("User-Agent", true) })
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .clearOverrides()
            .setPreferredAudioLanguages(*audio.toTypedArray())
            .setPreferredTextLanguages(*text.toTypedArray())
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, text.isEmpty())
            .build()
        p.playWhenReady = play
        load(start)
        ticker.removeCallbacks(tick)
        ticker.post(tick)
    }

    private fun load(start: Long) {
        val p = ensure()
        watchFrames(p)
        val uri = if (url.startsWith("/")) Uri.fromFile(File(url)) else Uri.parse(url)
        val item = MediaItem.Builder().setUri(uri)
        if (asHls) item.setMimeType(MimeTypes.APPLICATION_M3U8)
        // Accelerare per recuperare il ritardo farebbe perdere fotogrammi.
        if (live) {
            item.setLiveConfiguration(
                MediaItem.LiveConfiguration.Builder()
                    .setMinPlaybackSpeed(1f)
                    .setMaxPlaybackSpeed(1f)
                    .build()
            )
        }
        if (start > 0) p.setMediaItem(item.build(), start) else p.setMediaItem(item.build())
        p.prepare()
    }

    private fun watchFrames(p: ExoPlayer) {
        clock?.let { p.clearVideoFrameMetadataListener(it) }
        clock = FrameClock { fps -> owner.rateKnown(this, fps) }
            .also { p.setVideoFrameMetadataListener(it) }
    }

    fun stop() {
        ticker.removeCallbacks(tick)
        asleep = false
        exo?.stop()
        exo?.clearMediaItems()
        stage.hide()
    }

    fun release() {
        ticker.removeCallbacksAndMessages(null)
        exo?.release()
        exo = null
        stage.hide()
        stage.remove()
    }

    fun play() {
        wake()
        exo?.play()
    }

    fun pause() {
        exo?.pause()
    }

    fun sleep() {
        val p = exo ?: return
        p.pause()
        if (p.playbackState == Player.STATE_READY && p.isCurrentMediaItemSeekable) {
            asleep = true
            p.stop()
        }
    }

    fun wake() {
        if (!asleep) return
        asleep = false
        val p = exo ?: return
        if (p.mediaItemCount > 0 && p.playbackState == Player.STATE_IDLE) p.prepare()
    }

    fun seek(to: Long) {
        seeking = true
        exo?.seekTo(to)
        position()
    }

    fun rate(value: Float) {
        exo?.setPlaybackSpeed(value)
    }

    fun volume(value: Float) {
        ensure().volume = value
    }

    fun seekable() = exo?.isCurrentMediaItemSeekable ?: false

    fun select(type: String, track: String) {
        val p = exo ?: return
        val kind = when (type) {
            "video" -> C.TRACK_TYPE_VIDEO
            "audio" -> C.TRACK_TYPE_AUDIO
            else -> C.TRACK_TYPE_TEXT
        }
        val next = p.trackSelectionParameters.buildUpon()
            .clearOverridesOfType(kind)
            .setTrackTypeDisabled(kind, track == "no")
        val (g, t) = track.split(":").mapNotNull { it.toIntOrNull() }
            .let { if (it.size == 2) it[0] to it[1] else -1 to -1 }
        val group = p.currentTracks.groups.getOrNull(g)
        if (group != null && group.type == kind && t in 0 until group.length) {
            next.setOverrideForType(TrackSelectionOverride(group.mediaTrackGroup, t))
        }
        p.trackSelectionParameters = next.build()
        owner.onMain { exo?.let { onTracksChanged(it.currentTracks) } }
    }

    fun stats(): Map<String, Any?> {
        val p = exo ?: return emptyMap()
        val f = p.videoFormat
        val c = p.videoDecoderCounters?.also { it.ensureUpdated() }
        return mapOf(
            "decoder" to decoder,
            "width" to (f?.width ?: 0),
            "height" to (f?.height ?: 0),
            "codec" to (f?.sampleMimeType ?: ""),
            "audio" to (p.audioFormat?.sampleMimeType ?: ""),
            "fps" to (clock?.fps ?: 0f).toDouble(),
            "rendered" to (c?.renderedOutputBufferCount ?: 0),
            "dropped" to (c?.droppedBufferCount ?: 0),
            "buffered" to p.totalBufferedDuration,
            "stalls" to stalls,
            "underruns" to underruns,
            "audioErrors" to audioErrors,
        )
    }

    fun send(event: String, vararg values: Pair<String, Any?>) =
        owner.send(mapOf("id" to id, "turn" to turn, "event" to event) + values)

    private fun position() {
        val p = exo ?: return
        if (p.playbackState == Player.STATE_IDLE) return
        val length = p.duration
        send(
            "position",
            "position" to p.currentPosition,
            "duration" to if (length == C.TIME_UNSET) 0L else length,
            "buffered" to p.bufferedPosition,
            "ready" to (p.playbackState == Player.STATE_READY),
        )
    }

    private fun state() {
        val p = exo ?: return
        val s = p.playbackState
        val playing = p.playWhenReady && s != Player.STATE_ENDED && s != Player.STATE_IDLE
        stage.surface.keepScreenOn = playing
        send(
            "state",
            "playing" to playing,
            "buffering" to (s == Player.STATE_BUFFERING),
        )
    }

    override fun onPlaybackStateChanged(playbackState: Int) {
        if (playbackState == Player.STATE_READY) seeking = false
        if (playbackState == Player.STATE_BUFFERING && rendered && !seeking) stalls++
        state()
        if (playbackState == Player.STATE_ENDED) {
            position()
            send("completed")
        }
    }

    override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = state()

    override fun onVideoSizeChanged(videoSize: VideoSize) {
        if (videoSize.width == 0 || videoSize.height == 0) return
        val width = (videoSize.width * videoSize.pixelWidthHeightRatio).roundToInt()
        stage.video(width, videoSize.height)
        if (rendered) size(videoSize)
    }

    override fun onRenderedFirstFrame() {
        rendered = true
        stage.uncover()
        exo?.videoSize?.let { size(it) }
    }

    private fun size(v: VideoSize) = send("size", "width" to v.width, "height" to v.height)

    override fun onCues(cueGroup: CueGroup) = stage.cues(cueGroup)

    override fun onVideoDecoderInitialized(
        eventTime: AnalyticsListener.EventTime,
        decoderName: String,
        initializedTimestampMs: Long,
        initializationDurationMs: Long,
    ) {
        decoder = decoderName
    }

    override fun onAudioUnderrun(
        eventTime: AnalyticsListener.EventTime,
        bufferSize: Int,
        bufferSizeMs: Long,
        elapsedSinceLastFeedMs: Long,
    ) {
        underruns++
    }

    override fun onAudioSinkError(
        eventTime: AnalyticsListener.EventTime,
        audioSinkError: Exception,
    ) {
        audioErrors++
    }

    override fun onTracksChanged(tracks: Tracks) {
        if (tracks.isEmpty) return
        for (type in intArrayOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)) {
            if (tracks.containsType(type) && !tracks.isTypeSupported(type, true)) {
                fail("format", if (type == C.TRACK_TYPE_VIDEO) "video" else "audio")
                return
            }
        }
        val params = exo?.trackSelectionParameters ?: return
        send(
            "tracks",
            "tracks" to tracks.groups.flatMapIndexed { g, group ->
                val kind = when (group.type) {
                    C.TRACK_TYPE_VIDEO -> "video"
                    C.TRACK_TYPE_AUDIO -> "audio"
                    C.TRACK_TYPE_TEXT -> "text"
                    else -> return@flatMapIndexed emptyList()
                }
                // Le varianti HLS di sole immagini chiave (per l'avanti veloce)
                // non sono qualità da guardare.
                (0 until group.length).filter {
                    group.isTrackSupported(it, true) &&
                        group.getTrackFormat(it).roleFlags and C.ROLE_FLAG_TRICK_PLAY == 0
                }.map { t ->
                    val f = group.getTrackFormat(t)
                    mapOf(
                        "id" to "$g:$t",
                        "type" to kind,
                        "label" to f.label,
                        "language" to f.language,
                        "codec" to f.sampleMimeType?.substringAfter('/'),
                        "width" to known(f.width),
                        "height" to known(f.height),
                        "bitrate" to known(f.bitrate),
                        "channels" to known(f.channelCount),
                        "selected" to group.isTrackSelected(t),
                        "forced" to params.overrides.containsKey(group.mediaTrackGroup),
                    )
                }
            },
        )
    }

    private fun known(v: Int): Int? = v.takeIf { it != Format.NO_VALUE && it > 0 }

    override fun onPlayerError(error: PlaybackException) {
        val p = exo ?: return
        when (error.errorCode) {
            PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW -> {
                p.seekToDefaultPosition()
                p.prepare()
            }
            in 2000..2999 -> fail("network", error.errorCodeName)
            PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED ->
                if (asHls || rendered) {
                    fail("format", error.errorCodeName)
                } else {
                    asHls = true
                    load(0)
                }
            else -> fail("format", error.errorCodeName)
        }
    }

    private fun fail(kind: String, code: String) {
        val at = exo?.currentPosition ?: 0L
        ticker.removeCallbacks(tick)
        send("error", "kind" to kind, "code" to code, "rendered" to rendered, "position" to at)
    }
}

@OptIn(UnstableApi::class)
class FrameClock(private val found: (Float) -> Unit) : VideoFrameMetadataListener {
    private val times = LongArray(50)
    private var count = 0
    private var last = 0f

    @Volatile
    var fps = 0f
        private set

    override fun onVideoFrameAboutToBeRendered(
        presentationTimeUs: Long,
        releaseTimeNs: Long,
        format: Format,
        mediaFormat: android.media.MediaFormat?,
    ) {
        times[count++] = presentationTimeUs
        if (count < times.size) return
        count = 0
        val rate = rateOf(times)
        // Dopo la prima misura ne servono due uguali: la pubblicità o un buco
        // nel flusso non devono far cambiare lo schermo.
        if (rate > 0f && rate != fps && (fps == 0f || rate == last)) {
            fps = rate
            found(rate)
        }
        last = rate
    }

    companion object {
        private val KNOWN = floatArrayOf(23.976f, 24f, 25f, 29.97f, 30f, 50f, 59.94f, 60f)

        fun rateOf(times: LongArray): Float {
            val steps = LongArray(times.size - 1) { times[it + 1] - times[it] }
            val middle = steps.sortedArray()[steps.size / 2]
            if (middle <= 0) return 0f
            val regular = steps.filter { abs(it - middle) * 4 < middle }
            if (regular.size * 2 < steps.size) return 0f
            val rate = (1_000_000.0 / regular.average()).toFloat()
            return KNOWN.minByOrNull { abs(it - rate) }
                ?.takeIf { abs(it - rate) / it < 0.01f } ?: rate
        }
    }
}
