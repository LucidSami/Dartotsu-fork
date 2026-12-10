package com.weebverse.runtimehost.aniyomi

import android.util.Log
import eu.kanade.tachiyomi.PreferenceScreen
import eu.kanade.tachiyomi.animesource.AnimeCatalogueSource
import eu.kanade.tachiyomi.animesource.AnimeSource
import eu.kanade.tachiyomi.animesource.ConfigurableAnimeSource
import eu.kanade.tachiyomi.animesource.model.AnimeFilter
import eu.kanade.tachiyomi.animesource.model.AnimeFilterList
import eu.kanade.tachiyomi.animesource.model.AnimesPage
import eu.kanade.tachiyomi.animesource.model.FetchType
import eu.kanade.tachiyomi.animesource.model.Hoster
import eu.kanade.tachiyomi.animesource.model.Hoster.Companion.NO_HOSTER_LIST
import eu.kanade.tachiyomi.animesource.model.HttpServer
import eu.kanade.tachiyomi.animesource.model.SAnime
import eu.kanade.tachiyomi.animesource.model.SEpisode
import eu.kanade.tachiyomi.animesource.model.Video
import eu.kanade.tachiyomi.animesource.model.copyFrom
import eu.kanade.tachiyomi.animesource.online.AnimeHttpSource
import eu.kanade.tachiyomi.network.normalizeMediaUrl
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.util.awaitSingle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get

class AnimeSourceMethods(sourceID: String, langIndex: Int = 0) : AniyomiSourceMethods {

    val source: AnimeCatalogueSource

    @Volatile
    var activeHttpServer: HttpServer? = null
        private set

    init {
        val manager = Injekt.get<AniyomiExtensionManager>()

        val src = manager.installedAnimeExtensions
            .asSequence()
            .flatMap { it.sources.asSequence() }
            .firstOrNull { it.id.toString() == sourceID }
            ?: throw IllegalArgumentException("Anime source with ID '$sourceID' not found.")

        source = src as? AnimeHttpSource
            ?: src as? AnimeCatalogueSource
            ?: throw IllegalArgumentException(
                "Source with ID '$sourceID' is not an AnimeHttpSource or AnimeCatalogueSource"
            )
    }

    override var baseUrl = (source as? AnimeHttpSource)?.baseUrl
    override var parameters: Map<String, Any?>? = null

    @Suppress("DEPRECATION")
    override suspend fun getPopular(page: Int): AnimesPage {
        val result = try {
            source.getPopularAnime(page)
        } catch (e: Throwable) {
            if (!isUnimplementedError(e)) throw e
            source.fetchPopularAnime(page).awaitSingle()
        }
        result.animes.forEach { it.url = normalizeMediaUrl(it.url, baseUrl) }
        return result
    }

    @Suppress("DEPRECATION")
    override suspend fun getLatestUpdates(page: Int): AnimesPage {
        val result = try {
            source.getLatestUpdates(page)
        } catch (e: Throwable) {
            if (!isUnimplementedError(e)) throw e
            source.fetchLatestUpdates(page).awaitSingle()
        }
        result.animes.forEach { it.url = normalizeMediaUrl(it.url, baseUrl) }
        return result
    }

    @Suppress("DEPRECATION")
    override suspend fun getSearchResults(query: String, page: Int): AnimesPage {
        val filterList = source.getFilterList()
        @Suppress("UNCHECKED_CAST")
        val filtersData = parameters?.get("filters") as? List<Map<String, Any?>>
        if (filtersData != null) {
            applyAnimeFilters(filterList, filtersData)
        }
        val result = try {
            source.getSearchAnime(page = page, query = query, filters = filterList)
        } catch (e: Throwable) {
            if (!isUnimplementedError(e)) throw e
            source.fetchSearchAnime(page = page, query = query, filters = filterList).awaitSingle()
        }
        result.animes.forEach { it.url = normalizeMediaUrl(it.url, baseUrl) }
        return result
    }

    private fun applyAnimeFilters(filterList: AnimeFilterList, filtersData: List<Map<String, Any?>>) {
        for (i in 0 until minOf(filterList.list.size, filtersData.size)) {
            val filter = filterList.list[i]
            val data = filtersData[i]
            val state = data["state"]
            if (state != null) {
                applyAnimeFilterState(filter, state)
            }
        }
    }

    private fun applyAnimeFilterState(filter: AnimeFilter<*>, state: Any?) {
        when (filter) {
            is AnimeFilter.CheckBox -> if (state is Boolean) filter.state = state
            is AnimeFilter.TriState -> if (state is Number) filter.state = state.toInt()
            is AnimeFilter.Select<*> -> if (state is Number) filter.state = state.toInt()
            is AnimeFilter.Text -> if (state is String) filter.state = state
            is AnimeFilter.Sort -> {
                if (state is Map<*, *>) {
                    val index = (state["index"] as? Number)?.toInt() ?: filter.state?.index ?: 0
                    val ascending = (state["ascending"] as? Boolean) ?: filter.state?.ascending ?: true
                    filter.state = AnimeFilter.Sort.Selection(index, ascending)
                }
            }
            is AnimeFilter.Group<*> -> {
                if (state is List<*>) {
                    val subFilters = filter.state
                    for (j in 0 until minOf(subFilters.size, state.size)) {
                        val subFilter = subFilters[j] as? AnimeFilter<*>
                        val subState = (state[j] as? Map<*, *>)?.get("state")
                        if (subFilter != null && subState != null) {
                            applyAnimeFilterState(subFilter, subState)
                        }
                    }
                }
            }
            else -> {}
        }
    }

    @Suppress("DEPRECATION")
    override suspend fun getDetails(media: SAnime): SAnime {
        media.url = normalizeMediaUrl(media.url, baseUrl)
        val details = try {
            source.getAnimeDetails(media)
        } catch (e: Throwable) {
            if (!isUnimplementedError(e)) throw e
            try {
                val update = source.getAnimeEpisodeUpdate(media, emptyList(), fetchDetails = true, fetchEpisodes = false)
                update.anime
            } catch (e2: Throwable) {
                if (!isUnimplementedError(e2)) throw e2
                source.fetchAnimeDetails(media).awaitSingle()
            }
        }
        details.url = normalizeMediaUrl(details.url, baseUrl)
        return details
    }

    @Suppress("DEPRECATION")
    private suspend fun AnimeSource.getEpisodeListCompat(anime: SAnime): List<SEpisode> {
        return try {
            val update = getAnimeEpisodeUpdate(anime, emptyList(), fetchDetails = false, fetchEpisodes = true)
            if (update.episodes.isNotEmpty()) {
                update.episodes
            } else {
                try {
                    getEpisodeList(anime)
                } catch (e: Throwable) {
                    if (!isUnimplementedError(e)) throw e
                    fetchEpisodeList(anime).awaitSingle()
                }
            }
        } catch (e: Throwable) {
            if (!isUnimplementedError(e)) throw e
            try {
                getEpisodeList(anime)
            } catch (e2: Throwable) {
                if (!isUnimplementedError(e2)) throw e2
                fetchEpisodeList(anime).awaitSingle()
            }
        }
    }

    private fun hasCustomSeasonSupport(src: AnimeSource): Boolean {
        if (src !is AnimeHttpSource) return true
        return hasCustomMethod(
            src,
            AnimeHttpSource::class.java,
            "seasonListParse",
            okhttp3.Response::class.java,
        ) || hasCustomMethod(
            src,
            AnimeHttpSource::class.java,
            "getSeasonList",
            SAnime::class.java,
            kotlin.coroutines.Continuation::class.java,
        ) || hasCustomMethod(
            src,
            AnimeHttpSource::class.java,
            "getAnimeSeasonUpdate",
            SAnime::class.java,
            List::class.java,
            Boolean::class.javaPrimitiveType!!,
            Boolean::class.javaPrimitiveType!!,
            kotlin.coroutines.Continuation::class.java,
        )
    }

    private fun hasCustomHosterSupport(src: AnimeSource): Boolean {
        if (src !is AnimeHttpSource) return true
        return hasCustomMethod(
            src,
            AnimeHttpSource::class.java,
            "hosterListParse",
            okhttp3.Response::class.java,
        ) || hasCustomMethod(
            src,
            AnimeHttpSource::class.java,
            "getHosterList",
            SEpisode::class.java,
            kotlin.coroutines.Continuation::class.java,
        )
    }

    @Suppress("DEPRECATION")
    private suspend fun AnimeSource.getSeasonListCompat(anime: SAnime): List<SAnime> {
        return try {
            val update = getAnimeSeasonUpdate(anime, emptyList(), fetchDetails = false, fetchSeasons = true)
            if (update.seasons.isNotEmpty()) {
                update.seasons
            } else {
                try {
                    getSeasonList(anime)
                } catch (e: Throwable) {
                    if (!isUnimplementedError(e)) throw e
                    emptyList()
                }
            }
        } catch (e: Throwable) {
            if (!isUnimplementedError(e)) throw e
            try {
                getSeasonList(anime)
            } catch (e2: Throwable) {
                if (!isUnimplementedError(e2)) throw e2
                emptyList()
            }
        }
    }

    private suspend fun fetchSeasonEpisodes(
        sAnime: SAnime,
        seasons: List<SAnime>?,
        parentTitle: String? = null,
        depth: Int = 0
    ): List<SEpisode> {
        if (seasons.isNullOrEmpty()) {
            val episodes = source.getEpisodeListCompat(sAnime)
            if (!parentTitle.isNullOrBlank()) {
                episodes.forEach { ep ->
                    if (ep.scanlator.isNullOrBlank()) {
                        ep.scanlator = parentTitle
                    }
                }
            }
            return episodes
        }
        val semaphore = Semaphore(3)
        val allEpisodes = coroutineScope {
            seasons.map { season ->
                async {
                    semaphore.withPermit {
                        val fetchedSeason = runCatching {
                            getDetails(season.copy())
                        }.getOrNull()
                        val seasonAnime = season.copy().apply {
                            if (fetchedSeason != null) {
                                copyFrom(fetchedSeason)
                            }
                        }
                        val currentTitle = seasonAnime.title.ifBlank { null } ?: season.title
                        val fullTitle = if (!parentTitle.isNullOrBlank()) "$parentTitle / $currentTitle" else currentTitle

                        val subSeasons = if (depth < 5) {
                            runCatching { source.getSeasonListCompat(seasonAnime) }.getOrNull()
                        } else null

                        if (!subSeasons.isNullOrEmpty()) {
                            fetchSeasonEpisodes(seasonAnime, subSeasons, fullTitle, depth + 1)
                        } else {
                            val seasonEpisodes = runCatching {
                                source.getEpisodeListCompat(seasonAnime)
                            }.getOrDefault(emptyList())
                            seasonEpisodes.forEach { ep ->
                                if (ep.scanlator.isNullOrBlank()) {
                                    ep.scanlator = fullTitle
                                }
                            }
                            seasonEpisodes
                        }
                    }
                }
            }.awaitAll().flatten()
        }
        return if (allEpisodes.isEmpty()) {
            source.getEpisodeListCompat(sAnime)
        } else {
            allEpisodes
        }
    }

    private fun isCloudflareError(t: Throwable?): Boolean {
        var cur = t
        var depth = 0
        while (cur != null && depth < 8) {
            val msg = cur.message ?: ""
            if (msg.contains("CLOUDFLARE_CHALLENGE:", ignoreCase = true) ||
                cur.javaClass.simpleName.contains("Cloudflare", ignoreCase = true)
            ) {
                return true
            }
            cur = cur.cause
            depth++
        }
        return false
    }

    override suspend fun getEpisodeList(media: SAnime): List<SEpisode> {
        media.url = normalizeMediaUrl(media.url, baseUrl)
        val seasons = try {
            source.getSeasonListCompat(media)
        } catch (e: Throwable) {
            if (isCloudflareError(e)) throw e
            if (!isUnimplementedError(e)) {
                Log.w("AniyomiRuntime", "getSeasonList failed for ${source.name}: ${e.message}")
            }
            null
        }
        val episodes = fetchSeasonEpisodes(media, seasons)
        episodes.forEach { it.url = normalizeMediaUrl(it.url, baseUrl) }
        return episodes
    }

    private fun ensureHttpServerStarted(video: Video): Video {
        if (!video.usesHttpServer() || source !is AnimeHttpSource) return video
        return synchronized(this) {
            val server = activeHttpServer?.takeIf { it.isAlive } ?: source.createHttpServer()?.also {
                runCatching {
                    it.start()
                    activeHttpServer = it
                }.onFailure { err ->
                    Log.w("AniyomiRuntime", "Failed to start extension HttpServer: ${err.message}")
                }
            }
            val port = server?.listeningPort ?: 0
            if (port > 0) video.copyHttpServer(port) else video
        }
    }

    fun stopHttpServer(): Boolean {
        var stopped = false
        synchronized(this) {
            activeHttpServer?.let { srv ->
                runCatching {
                    if (srv.isAlive || srv.isRunning()) {
                        srv.stop()
                        stopped = true
                    }
                }
                activeHttpServer = null
            }
        }
        (source as? AnimeHttpSource)?.server?.let { srcSrv ->
            runCatching {
                if (srcSrv.isAlive || srcSrv.isRunning()) {
                    srcSrv.stop()
                    stopped = true
                }
            }
        }
        return stopped
    }

    private fun getActiveHostersToFetch(hosters: List<Hoster>): List<Hoster> {
        val sortedHosters = runCatching {
            if (source is AnimeHttpSource) source.run { hosters.sortHosters() } else hosters
        }.getOrElse { hosters }

        val activeHosters = sortedHosters.filterNot { it.lazy }
        return if (activeHosters.isEmpty() && sortedHosters.isNotEmpty()) {
            listOf(sortedHosters.first())
        } else {
            activeHosters
        }
    }

    private fun isFullyResolved(video: Video?): Boolean {
        if (video == null) return false
        val url = video.videoUrl
        return url.isNotBlank() && url != "null"
    }

    private suspend fun tryModernResolve(video: Video): Video? {
        val resolved = runCatching {
            if (source is AnimeHttpSource) source.resolveVideo(video) else null
        }.getOrNull()
        return if (isFullyResolved(resolved)) resolved else null
    }

    @Suppress("DEPRECATION")
    private suspend fun tryLegacyResolve(video: Video): Video? {
        val newUrl = runCatching {
            if (source is AnimeHttpSource) source.getVideoUrl(video) else null
        }.getOrNull()
        return if (!newUrl.isNullOrEmpty() && newUrl != "null") {
            Video(
                videoUrl = newUrl,
                videoTitle = video.videoTitle,
                resolution = video.resolution,
                bitrate = video.bitrate,
                headers = video.headers,
                preferred = video.preferred,
                subtitleTracks = video.subtitleTracks,
                audioTracks = video.audioTracks,
                timestamps = video.timestamps,
                mpvArgs = video.mpvArgs,
                ffmpegStreamArgs = video.ffmpegStreamArgs,
                ffmpegVideoArgs = video.ffmpegVideoArgs,
                internalData = video.internalData,
                initialized = true,
                memo = video.memo,
            )
        } else {
            null
        }
    }

    private suspend fun resolveVideo(video: Video): Video = withContext(Dispatchers.IO) {
        if (video.initialized && isFullyResolved(video)) {
            return@withContext ensureHttpServerStarted(video)
        }

        val modern = tryModernResolve(video)
        if (modern != null) return@withContext ensureHttpServerStarted(modern)

        if (!isFullyResolved(video)) {
            val legacy = tryLegacyResolve(video)
            if (legacy != null) return@withContext ensureHttpServerStarted(legacy)
        }

        return@withContext ensureHttpServerStarted(video)
    }

    private fun videoIdentifier(video: Video): String {
        return if (video.videoUrl.isNotBlank() && video.videoUrl != "null") video.videoUrl
        else if (video.url.isNotBlank() && video.url != "null") video.url
        else video.videoTitle
    }

    private fun isValidVideo(video: Video): Boolean {
        val hasVideoUrl = video.videoUrl.isNotBlank() && video.videoUrl != "null"
        val hasUrl = video.url.isNotBlank() && video.url != "null"
        return hasVideoUrl || hasUrl
    }

    private fun filterAndDeduplicateVideos(videos: List<Video>): List<Video> {
        return videos
            .distinctBy { videoIdentifier(it) }
            .filter { isValidVideo(it) }
    }

    private fun decorateHosterVideo(hoster: Hoster, resolved: Video): Video {
        val named = hoster.hosterName.isNotBlank() && hoster.hosterName != NO_HOSTER_LIST
        val title = if (named && !resolved.videoTitle.contains(hoster.hosterName, ignoreCase = true)) {
            "${hoster.hosterName} - ${resolved.videoTitle.ifBlank { "Default" }}"
        } else {
            resolved.videoTitle.ifBlank { hoster.hosterName.ifBlank { "Default" } }
        }
        val newMemo = if (named) {
            JsonObject(resolved.memo + ("hoster" to JsonPrimitive(hoster.hosterName)))
        } else {
            resolved.memo
        }
        return Video(
            videoUrl = resolved.videoUrl,
            videoTitle = title,
            resolution = resolved.resolution,
            bitrate = resolved.bitrate,
            headers = resolved.headers,
            preferred = resolved.preferred,
            subtitleTracks = resolved.subtitleTracks,
            audioTracks = resolved.audioTracks,
            timestamps = resolved.timestamps,
            mpvArgs = resolved.mpvArgs,
            ffmpegStreamArgs = resolved.ffmpegStreamArgs,
            ffmpegVideoArgs = resolved.ffmpegVideoArgs,
            internalData = resolved.internalData,
            initialized = true,
            memo = newMemo,
        )
    }

    private suspend fun fetchHosterVideos(
        hostersToFetch: List<Hoster>,
        onVideoFound: ((Video) -> Unit)? = null,
        onError: ((Throwable) -> Unit)? = null
    ): List<Video> {
        if (hostersToFetch.isEmpty()) return emptyList()
        return coroutineScope {
            hostersToFetch.map { hoster ->
                async(Dispatchers.IO) {
                    val videos = when {
                        !hoster.videoList.isNullOrEmpty() -> hoster.videoList
                        else -> try {
                            source.getVideoList(hoster)
                        } catch (e: Throwable) {
                            onError?.invoke(e)
                            emptyList()
                        }
                    }
                    videos.mapNotNull { rawVideo ->
                        try {
                            val resolved = resolveVideo(rawVideo)
                            val decorated = decorateHosterVideo(hoster, resolved)
                            if (isValidVideo(decorated)) {
                                onVideoFound?.invoke(decorated)
                                decorated
                            } else null
                        } catch (e: Throwable) {
                            onError?.invoke(e)
                            null
                        }
                    }
                }
            }.awaitAll().flatten()
        }
    }

    private suspend fun resolveDirectVideos(
        directVideos: List<Video>,
        onVideoFound: ((Video) -> Unit)? = null,
        onError: ((Throwable) -> Unit)? = null
    ): List<Video> {
        if (directVideos.isEmpty()) return emptyList()
        return coroutineScope {
            directVideos.map { rawVideo ->
                async(Dispatchers.IO) {
                    try {
                        val resolved = resolveVideo(rawVideo)
                        if (isValidVideo(resolved)) {
                            onVideoFound?.invoke(resolved)
                            resolved
                        } else null
                    } catch (e: Throwable) {
                        onError?.invoke(e)
                        null
                    }
                }
            }.awaitAll().filterNotNull()
        }
    }

    @Suppress("DEPRECATION")
    override suspend fun getVideoList(episode: SEpisode): List<Video> {
        return getVideoListStream(episode) {}
    }

    @Suppress("DEPRECATION")
    override suspend fun getVideoListStream(
        episode: SEpisode,
        onVideoFound: (Video) -> Unit
    ): List<Video> = withContext(Dispatchers.IO) {
        episode.url = normalizeMediaUrl(episode.url, baseUrl)

        var hosterError: Throwable? = null
        val cloudflareRef = java.util.concurrent.atomic.AtomicReference<Throwable?>(null)
        val recordError: (Throwable) -> Unit = { err ->
            if (isCloudflareError(err)) {
                cloudflareRef.compareAndSet(null, err)
            }
        }

        val hosters = if (hasCustomHosterSupport(source)) {
            try {
                source.getHosterList(episode)
            } catch (e: Throwable) {
                if (!isUnimplementedError(e)) {
                    hosterError = e
                    recordError(e)
                }
                emptyList()
            }
        } else {
            emptyList()
        }

        // If hosters exist (ext lib 16), don't call deprecated getVideoList(episode) which throws.
        val directVideos = if (hosters.isEmpty()) {
            try {
                source.getVideoList(episode)
            } catch (e: Throwable) {
                if (!isUnimplementedError(e)) throw e
                try {
                    source.fetchVideoList(episode).awaitSingle()
                } catch (e2: Throwable) {
                    if (isUnimplementedError(e2)) {
                        if (hosterError != null) throw hosterError
                        emptyList()
                    } else {
                        throw e2
                    }
                }
            }
        } else {
            emptyList()
        }

        val emittedKeys = java.util.Collections.synchronizedSet(mutableSetOf<String>())
        val emitSafe: (Video) -> Unit = { v ->
            val key = videoIdentifier(v)
            if (isValidVideo(v) && emittedKeys.add(key)) {
                onVideoFound(v)
            }
        }

        val hostersToFetch = getActiveHostersToFetch(hosters)
        val collected = coroutineScope {
            val hosterDeferred = async { fetchHosterVideos(hostersToFetch, emitSafe, recordError) }
            val directDeferred = async { resolveDirectVideos(directVideos, emitSafe, recordError) }
            filterAndDeduplicateVideos(directDeferred.await() + hosterDeferred.await())
        }

        if (collected.isEmpty()) {
            cloudflareRef.get()?.let { throw it }
            hosterError?.let { throw it }
        }

        runCatching {
            if (source is AnimeHttpSource) source.run { collected.sortVideos() } else collected
        }.getOrElse { collected }
    }

    override suspend fun getChapterList(media: SAnime): List<SEpisode> =
        throw UnsupportedOperationException("Chapters are not supported in anime sources.")

    override suspend fun getPageList(chapter: SChapter): List<Page> =
        throw UnsupportedOperationException("Pages are not supported in anime sources.")

    override fun setupPreferenceScreen(screen: PreferenceScreen) {
        if (source is ConfigurableAnimeSource) {
            source.setupPreferenceScreen(screen)
        } else {
            throw NoPreferenceScreenException("This source does not support preferences.")
        }
    }

    override fun getHttpSource(): Any? = source as? AnimeHttpSource
}

class NoPreferenceScreenException(message: String) : Exception(message)
