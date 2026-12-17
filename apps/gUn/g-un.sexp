(author "vyeso")
(why "Add gUn app")

(mount Std)

(add
  (module App
    (fn (program) main
      (doc "Serve the gUn web player on 127.0.0.1:8787.")
      ((_args (Std.Array String)))
      (returns Std.Exit)
      (effects
        Std.Console.Service
        Std.Crypto.KeyExchange.Service
        Std.Crypto.Random.Service
        Std.Fiber.Control
        Std.Net.Tcp.Service
        Std.Process.Service
        Std.Reactor.Service
        Std.Time.Clock.Service)
      (provide ((DevStub Std.Http.Network.DevHost))
        (provide ((Std.Http.Network.Live Std.Http.Network.Service))
          (provide ((Std.Net.Live Std.Net.Service))
            (match (provide (((Std.Http.Client.Live
                      (with (Std.Http.ClientConfig.default)
                        .max_response_bytes (Std.NonNegativeInt 67108864)))
                    Std.Http.Client.Service))
                (match (Std.Http.listen (Std.Http.Bind.of "127.0.0.1" 8787))
                  (listener
                    (do
                      (Std.Console.Service.print "gUn listening on http://127.0.0.1:8787")
                      (provide ((Server Std.Http.Handler.Service)) (Std.Http.serve_in listener))
                      Std.Exit.Success))
                  ((error (:unavailable msg))
                    (do (Std.Console.Service.eprint msg) (Std.Exit.Failure 1)))))
              (exit_code exit_code)
              ((error (:http err))
                (do
                  (Std.Console.Service.eprint "error: could not initialize HTTP client")
                  (Std.Exit.Failure 1)))))))))

  (module (api) Api
    (op home () (returns Std.Http.RawHtml) (get))
    (op search ((q String)) (returns Std.Http.EncodedBody) (get "api" "search" (param q)))
    (op stream ((id String)) (returns Std.Http.EncodedBody) (get "api" "stream" (param id))))

  (module (server) Server (<: Api)
    (fn home () (Std.Http.RawHtml.of (Page.html)))

    (fn search (q)
      (match (Search.search q)
        (tracks
          (match (Std.Json.encode tracks)
            (json
              (Std.Http.EncodedBody.of
                (~status 200)
                (~content_type "application/json; charset=utf-8")
                (Std.String.to_bytes json)))
            ((error _)
              (Std.Http.EncodedBody.of
                (~status 500)
                (~content_type "application/json; charset=utf-8")
                (Std.String.to_bytes "{\"error\":\"encode_failed\"}")))))
        ((error _)
          (Std.Http.EncodedBody.of
            (~status 502)
            (~content_type "application/json; charset=utf-8")
            (Std.String.to_bytes "{\"error\":\"search_failed\"}")))))

    (fn stream (id)
      (match (Audio.resolve id)
        (url
          (match (Std.Json.encode (StreamReply .url url))
            (json
              (Std.Http.EncodedBody.of
                (~status 200)
                (~content_type "application/json; charset=utf-8")
                (~headers [(Std.Http.Header.text "connection" "close")])
                (Std.String.to_bytes json)))
            ((error _)
              (Std.Http.EncodedBody.of
                (~status 500)
                (~content_type "application/json; charset=utf-8")
                (~headers [(Std.Http.Header.text "connection" "close")])
                (Std.String.to_bytes "{\"error\":\"encode_failed\"}")))))
        ((error (:audio msg))
          (Std.Http.EncodedBody.of
            (~status 502)
            (~content_type "text/plain; charset=utf-8")
            (~headers [(Std.Http.Header.text "connection" "close")])
            (Std.String.to_bytes msg)))
        ((error _)
          (Std.Http.EncodedBody.of
            (~status 502)
            (~content_type "text/plain; charset=utf-8")
            (~headers [(Std.Http.Header.text "connection" "close")])
            (Std.String.to_bytes "stream_failed"))))))

  (module (struct) DevStub (<: Std.Http.Network.DevHost)
    (type t Unit)

    (fn init () (returns t) (effects) (errors) ())
    (fn active ((self t)) (returns Bool) (effects) (errors) false)

    (fn listen ((self t) (address String)) (returns Int) (effects) (errors (:unavailable String))
      (error (:unavailable "dev host inactive")))

    (fn address ((self t) (socket Int)) (returns String) (effects) (errors) "")
    (fn port ((self t) (socket Int)) (returns Int) (effects) (errors) 0)
    (fn accept ((self t) (socket Int)) (returns Int) (effects) (errors :stopped) (error :stopped))
    (fn method ((self t) (connection Int)) (returns String) (effects) (errors) "")
    (fn path ((self t) (connection Int)) (returns String) (effects) (errors) "")
    (fn query ((self t) (connection Int)) (returns String) (effects) (errors) "")
    (fn headers ((self t) (connection Int)) (returns Std.Bytes) (effects) (errors) b"")
    (fn body ((self t) (connection Int)) (returns Std.Bytes) (effects) (errors) b"")

    (fn respond ((self t) (connection Int) (status Int) (headers Std.Bytes) (body Std.Bytes))
      (returns Unit) (effects) (errors)
      ())

    (fn begin_stream
      ((self t) (connection Int) (status Int) (headers Std.Bytes) (keepalive Std.Bytes))
      (returns Bool) (effects) (errors)
      false)

    (fn write_chunk ((self t) (connection Int) (chunk Std.Bytes)) (returns Bool) (effects) (errors)
      false)

    (fn end_stream ((self t) (connection Int)) (returns Unit) (effects) (errors) ())
    (fn abort_stream ((self t) (connection Int)) (returns Unit) (effects) (errors) ())
    (fn close ((self t) (socket Int)) (returns Unit) (effects) (errors) ())
    (fn event_listening ((self t) (address String)) (returns Unit) (effects) (errors) ())

    (fn event_asked ((self t) (connection Int) (method String) (target String))
      (returns Unit) (effects) (errors)
      ())

    (fn event_answered ((self t) (connection Int) (status Int) (body_len Int) (sent Bool))
      (returns Unit) (effects) (errors)
      ())

    (fn drop ((self t) (exit Std.Provided)) (returns Unit) (effects) (errors) ()))

  (type Track
    (doc "A track returned by YouTube Music search.")
    (record (.id String) (.title String) (.artist String) (.subtitle String)))

  (module Search
    (doc "YouTube Music InnerTube search: builds the request, sends it, and parses results into typed Track rows.")
    (type SearchClient
      (record
        (.clientName String (meta (Std.Wire.name "clientName")))
        (.clientVersion String (meta (Std.Wire.name "clientVersion")))
        (.hl String)
        (.gl String)))

    (type SearchContext (record (.client SearchClient)))
    (type SearchBody (record (.context SearchContext) (.query String)))

    (fn string_field ((v Std.Wire.Value) (key String)) (returns (Std.Option String))
      (match (Std.Wire.Value.get v key)
        ((Std.Option.Some (Std.Wire.Value.String s)) (Std.Option.Some s))
        (_ Std.Option.None)))

    (fn nested_string ((v Std.Wire.Value) (k1 String) (k2 String)) (returns (Std.Option String))
      (match (Std.Wire.Value.get v k1)
        ((Std.Option.Some inner) (string_field inner k2))
        (_ Std.Option.None)))

    (fn runs_text ((node Std.Wire.Value)) (returns String)
      (match (Std.Wire.Value.get node "runs")
        ((Std.Option.Some (Std.Wire.Value.Array runs))
          (Std.String.join
            (Std.Array.map
              runs
              (~f
                (fn (run)
                  (match (Std.Wire.Value.get run "text")
                    ((Std.Option.Some (Std.Wire.Value.String s)) s)
                    (_ "")))))
            (~sep "")))
        (_ "")))

    (fn column_text ((col Std.Wire.Value)) (returns String)
      (match (Std.Wire.Value.get col "musicResponsiveListItemFlexColumnRenderer")
        ((Std.Option.Some inner)
          (match (Std.Wire.Value.get inner "text")
            ((Std.Option.Some t) (runs_text t))
            (_ "")))
        (_
          (match (Std.Wire.Value.get col "musicResponsiveListItemRenderer")
            ((Std.Option.Some inner)
              (match (Std.Wire.Value.get inner "text")
                ((Std.Option.Some t) (runs_text t))
                (_ "")))
            (_ "")))))

    (fn last_segment ((s String)) (returns String)
      (do
        (let parts (Std.String.split s (~on " • ")))
        (if (== (Std.Array.len parts) 0) s (Std.Array.at parts (- (Std.Array.len parts) 1)))))

    (fn parse_track ((item Std.Wire.Value)) (returns (Std.Option Track))
      (match (nested_string item "playlistItemData" "videoId")
        ((Std.Option.Some id)
          (match (Std.Wire.Value.get item "flexColumns")
            ((Std.Option.Some (Std.Wire.Value.Array cols))
              (if (== (Std.Array.len cols) 0)
                Std.Option.None
                (do
                  (let title (column_text (Std.Array.at cols 0)))
                  (let subtitle
                    (if (> (Std.Array.len cols) 1) (column_text (Std.Array.at cols 1)) ""))
                  (let artist
                    (if (||
                        (Std.String.starts_with subtitle (~prefix "Música • "))
                        (Std.String.starts_with subtitle (~prefix "Music • ")))
                      (last_segment subtitle)
                      subtitle))
                  (if (== title "")
                    Std.Option.None
                    (Std.Option.Some
                      (Track .id id .title title .artist artist .subtitle subtitle))))))
            (_ Std.Option.None)))
        (_ Std.Option.None)))

    (fn contents_tracks ((node Std.Wire.Value)) (returns (Std.Array Track))
      (match (Std.Wire.Value.get node "contents")
        ((Std.Option.Some (Std.Wire.Value.Array items))
          (Std.Array.filter_map
            items
            (~f
              (fn (item)
                (match (Std.Wire.Value.get item "musicResponsiveListItemRenderer")
                  ((Std.Option.Some inner) (parse_track inner))
                  (_ Std.Option.None))))))
        (_ (Std.Array.empty))))

    (fn section_tracks ((section Std.Wire.Value)) (returns (Std.Array Track))
      (match (Std.Wire.Value.get section "itemSectionRenderer")
        ((Std.Option.Some isr) (contents_tracks isr))
        (_
          (match (Std.Wire.Value.get section "musicShelfRenderer")
            ((Std.Option.Some shelf) (contents_tracks shelf))
            (_ (Std.Array.empty))))))

    (fn take_tracks ((xs (Std.Array Track)) (n Int)) (returns (Std.Array Track))
      (if (<= (Std.Array.len xs) n)
        xs
        (do
          (let (mut out) (type (Std.Array Track)) (Std.Array.empty))
          (let (mut i) 0)
          (while (< i n) (do (set out (Std.Array.push out (Std.Array.at xs i))) (set i (+ i 1))))
          out)))

    (fn dig ((v Std.Wire.Value) (keys (Std.Array String))) (returns (Std.Option Std.Wire.Value))
      (Std.Array.fold
        keys
        (~init (Std.Option.Some v))
        (~f
          (fn (acc key)
            (match acc
              ((Std.Option.Some cur) (Std.Wire.Value.get cur key))
              (_ Std.Option.None))))))

    (fn parse_results ((raw String)) (returns (Std.Array Track))
      (match (Std.Json.parse raw)
        ((error _) (Std.Array.empty))
        (root
          (match (dig root ["contents" "tabbedSearchResultsRenderer" "tabs"])
            ((Std.Option.Some (Std.Wire.Value.Array tabs))
              (if (== (Std.Array.len tabs) 0)
                (Std.Array.empty)
                (match (dig
                    (Std.Array.at tabs 0)
                    ["tabRenderer" "content" "sectionListRenderer" "contents"])
                  ((Std.Option.Some (Std.Wire.Value.Array sections))
                    (do
                      (let (mut out) (type (Std.Array Track)) (Std.Array.empty))
                      (for (section sections)
                        (set out (Std.Array.append out (section_tracks section))))
                      (take_tracks out 20)))
                  (_ (Std.Array.empty)))))
            (_ (Std.Array.empty))))))

    (fn request_body ((q String)) (returns SearchBody)
      (SearchBody
        .context (SearchContext
          .client (SearchClient
            .clientName "WEB_REMIX"
            .clientVersion "1.20241125.01.00"
            .hl "pt-BR"
            .gl "BR"))
        .query q))

    (fn search ((q String)) (returns (Std.Array Track))
      (do
        (let url
          (Std.Url.Web.parse "https://music.youtube.com/youtubei/v1/search?prettyPrint=false"))
        (let body (Std.Json.encode (request_body q)))
        (let headers
          [
            (Std.Http.Header.text "content-type" "application/json")
            (Std.Http.Header.text "user-agent" "Mozilla/5.0")
            (Std.Http.Header.text "origin" "https://music.youtube.com")
            (Std.Http.Header.text "referer" "https://music.youtube.com/")
          ])
        (let req
          (Std.Http.Request.make Std.Http.Method.Post url headers (Std.String.to_bytes body)))
        (let resp (Std.Http.send req))
        (if (== (.status resp) 200)
          (parse_results (Std.Bytes.to_utf8_lossy (.body resp)))
          (Std.Array.empty)))))

  (module Page
    (doc "Self-contained gUn web player page: search UI, queue, and YouTube IFrame player.")
    (fn html () (returns String)
      "<!doctype html>\n<html lang=\"pt-BR\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>gUn — YouTube Music</title>\n<style>\n  :root {\n    color-scheme: dark;\n    --bg: #0e0f12;\n    --panel: #17191e;\n    --panel-2: #1f2229;\n    --line: #2c303a;\n    --fg: #f2f3f5;\n    --muted: #9aa1ad;\n    --accent: #ff2d55;\n    --accent-2: #ff6b81;\n    --radius: 12px;\n  }\n  * { box-sizing: border-box; }\n  html, body { margin: 0; height: 100%; }\n  body {\n    background: radial-gradient(circle at 20% -10%, #2a1220 0%, var(--bg) 45%);\n    color: var(--fg);\n    font: 15px/1.45 system-ui, -apple-system, \"Segoe UI\", Roboto, sans-serif;\n  }\n  #app { max-width: 1120px; margin: 0 auto; padding: 20px; }\n  header { display: flex; gap: 16px; align-items: center; flex-wrap: wrap; margin-bottom: 18px; }\n  h1 {\n    margin: 0; font-size: 28px; letter-spacing: -0.04em;\n    background: linear-gradient(90deg, var(--accent), var(--accent-2));\n    -webkit-background-clip: text; background-clip: text; color: transparent;\n  }\n  #search-form { display: flex; gap: 8px; flex: 1; min-width: 260px; }\n  #q {\n    flex: 1; padding: 10px 14px; border-radius: 999px; border: 1px solid var(--line);\n    background: var(--panel); color: var(--fg); font-size: 15px; outline: none;\n  }\n  #q:focus { border-color: var(--accent); box-shadow: 0 0 0 3px #ff2d5533; }\n  button {\n    cursor: pointer; border: 1px solid var(--line); background: var(--panel-2);\n    color: var(--fg); border-radius: 999px; padding: 9px 16px; font-size: 14px;\n  }\n  button:hover { border-color: var(--accent); }\n  main { display: grid; grid-template-columns: minmax(0, 1fr) 340px; gap: 18px; align-items: start; }\n  @media (max-width: 800px) { main { grid-template-columns: 1fr; } }\n  section, aside {\n    background: var(--panel); border: 1px solid var(--line);\n    border-radius: var(--radius); padding: 16px;\n  }\n  h2 { margin: 0 0 10px; font-size: 13px; text-transform: uppercase; letter-spacing: 0.08em; color: var(--muted); }\n  h3 { margin: 18px 0 8px; font-size: 13px; text-transform: uppercase; letter-spacing: 0.08em; color: var(--muted); }\n  #status { color: var(--muted); font-size: 13px; min-height: 18px; margin-bottom: 8px; }\n  ul, ol { list-style: none; margin: 0; padding: 0; }\n  #results { display: flex; flex-direction: column; gap: 6px; }\n  .track {\n    display: flex; align-items: center; gap: 12px; padding: 8px;\n    border-radius: 10px; cursor: pointer; border: 1px solid transparent;\n    width: 100%; text-align: left; background: transparent;\n  }\n  .track:hover { background: var(--panel-2); border-color: var(--line); }\n  .track img { width: 48px; height: 48px; border-radius: 8px; object-fit: cover; background: #000; flex: none; }\n  .track .meta { min-width: 0; }\n  .track .title { font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .track .sub { color: var(--muted); font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  aside { position: sticky; top: 20px; }\n  #now-title { font-size: 18px; font-weight: 650; line-height: 1.25; }\n  #now-artist { color: var(--muted); margin-top: 4px; }\n  .progress { margin-top: 14px; }\n  #seek { width: 100%; accent-color: var(--accent); }\n  .times { display: flex; justify-content: space-between; color: var(--muted); font-size: 12px; font-variant-numeric: tabular-nums; }\n  .controls { display: flex; gap: 10px; align-items: center; margin-top: 10px; }\n  .controls button { flex: 1; padding: 10px 0; font-size: 16px; }\n  #play { background: linear-gradient(90deg, var(--accent), var(--accent-2)); border: 0; font-weight: 700; }\n  .volume { display: flex; align-items: center; gap: 10px; margin-top: 14px; color: var(--muted); font-size: 13px; }\n  .volume input { flex: 1; accent-color: var(--accent); }\n  #queue { display: flex; flex-direction: column; gap: 4px; max-height: 320px; overflow: auto; }\n  #queue li {\n    display: flex; gap: 8px; align-items: baseline; padding: 7px 9px;\n    border-radius: 8px; cursor: pointer; font-size: 14px; color: var(--muted);\n  }\n  #queue li:hover { background: var(--panel-2); color: var(--fg); }\n  #queue li .idx { color: var(--muted); font-variant-numeric: tabular-nums; font-size: 12px; }\n  #queue li.current { color: var(--fg); background: #ff2d551f; border: 1px solid #ff2d5544; }\n  #queue li .q-title { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n</style>\n</head>\n<body>\n<div id=\"app\">\n  <header>\n    <h1>gUn</h1>\n    <form id=\"search-form\">\n      <input id=\"q\" type=\"search\" placeholder=\"Buscar músicas no YouTube Music…\" autocomplete=\"off\" autofocus>\n      <button type=\"submit\">Buscar</button>\n    </form>\n  </header>\n  <main>\n    <section>\n      <h2>Resultados</h2>\n      <div id=\"status\">Pesquise uma música para começar.</div>\n      <ul id=\"results\"></ul>\n    </section>\n    <aside>\n      <h2>Tocando agora</h2>\n      <div id=\"now-title\">Nada tocando</div>\n      <div id=\"now-artist\"></div>\n      <div class=\"progress\">\n        <input id=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Progresso\">\n        <div class=\"times\"><span id=\"elapsed\">0:00</span><span id=\"duration\">0:00</span></div>\n      </div>\n      <div class=\"controls\">\n        <button id=\"prev\" type=\"button\" aria-label=\"Anterior\">⏮</button>\n        <button id=\"play\" type=\"button\" aria-label=\"Tocar ou pausar\">▶</button>\n        <button id=\"next\" type=\"button\" aria-label=\"Próxima\">⏭</button>\n      </div>\n      <label class=\"volume\">Volume\n        <input id=\"vol\" type=\"range\" min=\"0\" max=\"100\" value=\"70\">\n      </label>\n      <h3>Fila</h3>\n      <ol id=\"queue\"></ol>\n      <audio id=\"audio\" preload=\"none\"></audio>\n    </aside>\n  </main>\n</div>\n<script>\n(function () {\n  'use strict';\n\n  var audio = document.getElementById('audio');\n\n  var state = {\n    queue: [],\n    current: -1,\n    reqId: 0,\n    loading: false,\n    retried: 0,\n    urls: {},\n    audio: audio\n  };\n\n  window.gunState = state;\n\n  function $(id) { return document.getElementById(id); }\n\n  function setStatus(msg) {\n    $('status').textContent = msg;\n  }\n\n  function fmt(sec) {\n    if (!isFinite(sec) || sec < 0) return '0:00';\n    var s = Math.floor(sec);\n    var m = Math.floor(s / 60);\n    s = s % 60;\n    return m + ':' + (s < 10 ? '0' : '') + s;\n  }\n\n  function renderResults(tracks) {\n    var list = $('results');\n    list.textContent = '';\n    tracks.forEach(function (t) {\n      var li = document.createElement('li');\n      li.className = 'track';\n\n      var img = document.createElement('img');\n      img.src = 'https://i.ytimg.com/vi/' + encodeURIComponent(t.id) + '/mqdefault.jpg';\n      img.alt = '';\n      img.loading = 'lazy';\n\n      var meta = document.createElement('div');\n      meta.className = 'meta';\n\n      var title = document.createElement('div');\n      title.className = 'title';\n      title.textContent = t.title;\n\n      var sub = document.createElement('div');\n      sub.className = 'sub';\n      sub.textContent = t.artist || t.subtitle || '';\n\n      meta.appendChild(title);\n      meta.appendChild(sub);\n      li.appendChild(img);\n      li.appendChild(meta);\n      li.addEventListener('click', function () { enqueue(t); });\n      list.appendChild(li);\n    });\n  }\n\n  function renderQueue() {\n    var list = $('queue');\n    list.textContent = '';\n    state.queue.forEach(function (t, i) {\n      var li = document.createElement('li');\n      li.className = i === state.current ? 'current' : '';\n      li.title = t.title;\n\n      var idx = document.createElement('span');\n      idx.className = 'idx';\n      idx.textContent = String(i + 1);\n\n      var title = document.createElement('span');\n      title.className = 'q-title';\n      title.textContent = t.title;\n\n      li.appendChild(idx);\n      li.appendChild(title);\n      li.addEventListener('click', function () { playAt(i); });\n      list.appendChild(li);\n    });\n  }\n\n  function enqueue(t) {\n    state.queue.push(t);\n    renderQueue();\n    playAt(state.queue.length - 1);\n  }\n\n  function resolveUrl(track) {\n    if (state.urls[track.id]) return Promise.resolve(state.urls[track.id]);\n    return fetch('/api/stream/' + encodeURIComponent(track.id)).then(function (res) {\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (data) {\n      if (!data || !data.url) throw new Error('URL de áudio ausente');\n      state.urls[track.id] = data.url;\n      return data.url;\n    });\n  }\n\n  function playFailure(t, req, err, fallback) {\n    if (req !== state.reqId) return;\n    if (err && err.name === 'AbortError') return;\n    if (state.retried < 1) {\n      state.retried += 1;\n      delete state.urls[t.id];\n      playAt(state.current, true);\n      return;\n    }\n    state.loading = false;\n    $('play').textContent = '▶';\n    setStatus('Não foi possível tocar \"' + t.title + '\": ' + (err && err.message ? err.message : fallback));\n  }\n\n  function playAt(i, retry) {\n    if (i < 0 || i >= state.queue.length) return;\n    if (!retry) state.retried = 0;\n    state.current = i;\n    var t = state.queue[i];\n    var req = ++state.reqId;\n    state.loading = true;\n    audio.pause();\n    $('now-title').textContent = t.title;\n    $('now-artist').textContent = t.artist || t.subtitle || '';\n    $('play').textContent = '…';\n    $('seek').value = '0';\n    $('elapsed').textContent = '0:00';\n    $('duration').textContent = '0:00';\n    renderQueue();\n    resolveUrl(t).then(function (url) {\n      if (req !== state.reqId) return;\n      audio.src = url;\n      audio.volume = parseInt($('vol').value, 10) / 100;\n      return audio.play();\n    }).catch(function (err) {\n      playFailure(t, req, err, 'falha ao resolver o áudio');\n    });\n  }\n\n  function next() {\n    if (state.current + 1 < state.queue.length) playAt(state.current + 1);\n  }\n\n  function prev() {\n    if (state.current > 0) {\n      playAt(state.current - 1);\n    } else if (state.current === 0 && state.queue.length) {\n      audio.currentTime = 0;\n      if (audio.paused) audio.play();\n    }\n  }\n\n  function togglePlay() {\n    if (!state.queue.length || state.loading) return;\n    if (state.current < 0) { playAt(0); return; }\n    if (audio.paused) {\n      if (!audio.src || audio.error) { playAt(state.current); return; }\n      audio.play().catch(function (err) {\n        if (err && err.name === 'AbortError') return;\n        setStatus('Falha ao tocar: ' + err.message);\n      });\n    } else {\n      audio.pause();\n    }\n  }\n\n  function volume() {\n    audio.volume = parseInt($('vol').value, 10) / 100;\n  }\n\n  audio.addEventListener('play', function () {\n    state.loading = false;\n    $('play').textContent = '⏸';\n  });\n  audio.addEventListener('pause', function () {\n    if (!state.loading) $('play').textContent = '▶';\n  });\n  audio.addEventListener('ended', function () {\n    if (state.current + 1 < state.queue.length) {\n      playAt(state.current + 1);\n    } else {\n      $('play').textContent = '▶';\n    }\n  });\n  audio.addEventListener('error', function () {\n    if (!audio.src) return;\n    var t = state.queue[state.current];\n    if (t && state.retried < 1) {\n      state.retried += 1;\n      delete state.urls[t.id];\n      playAt(state.current, true);\n      return;\n    }\n    state.loading = false;\n    $('play').textContent = '▶';\n    setStatus('Erro ao carregar o áudio. Tente novamente.');\n  });\n  audio.addEventListener('loadedmetadata', function () {\n    $('duration').textContent = fmt(audio.duration);\n  });\n  audio.addEventListener('timeupdate', function () {\n    $('elapsed').textContent = fmt(audio.currentTime);\n    if (isFinite(audio.duration) && audio.duration > 0) {\n      $('seek').value = String(Math.round((audio.currentTime / audio.duration) * 1000));\n    }\n  });\n\n  $('seek').addEventListener('input', function () {\n    if (isFinite(audio.duration) && audio.duration > 0) {\n      audio.currentTime = (parseInt($('seek').value, 10) / 1000) * audio.duration;\n    }\n  });\n\n  async function doSearch(q) {\n    q = q.trim();\n    if (!q) return;\n    setStatus('Buscando…');\n    $('results').textContent = '';\n    try {\n      var res = await fetch('/api/search/' + encodeURIComponent(q));\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      var tracks = await res.json();\n      renderResults(tracks);\n      setStatus(tracks.length ? tracks.length + ' resultado(s) — clique para tocar' : 'Nenhum resultado');\n    } catch (err) {\n      setStatus('Falha na busca: ' + err.message);\n    }\n  }\n\n  $('search-form').addEventListener('submit', function (ev) {\n    ev.preventDefault();\n    doSearch($('q').value);\n  });\n  $('play').addEventListener('click', togglePlay);\n  $('next').addEventListener('click', next);\n  $('prev').addEventListener('click', prev);\n  $('vol').addEventListener('input', volume);\n\n  document.addEventListener('keydown', function (ev) {\n    if (ev.target && (ev.target.tagName === 'INPUT' || ev.target.tagName === 'TEXTAREA')) return;\n    if (ev.code === 'Space') { ev.preventDefault(); togglePlay(); }\n  });\n})();\n</script>\n</body>\n</html>\n"))

  (module Audio
    (doc "Resolve playable audio stream URLs via yt-dlp.")
    (fn watch_url ((id String)) (returns String) (++ "https://music.youtube.com/watch?v=" id))

    (fn first_line
      (doc "First line of a string.")
      ((s String)) (returns String)
      (do
        (let lines (Std.String.split s (~on "\n")))
        (if (== (Std.Array.len lines) 0) "" (Std.Array.at lines 0))))

    (fn resolve
      (doc "Resolve and validate a direct audio stream URL for a track id via yt-dlp.")
      ((id String)) (returns String)
      (do
        (let (mut attempt) 0)
        (let (mut done) false)
        (let (mut url) "")
        (let (mut last_err) "yt-dlp failed")
        (while (&& (< attempt 4) (Std.Bool.not done))
          (do
            (set attempt (+ attempt 1))
            (let out
              (Std.Process.output
                (Std.Process.command
                  "yt-dlp"
                  (~args
                    ["-f" "bestaudio/best" "-g" "--no-playlist" "--no-warnings" (watch_url id)]))))
            (let stdout_text (Std.String.trim (Std.Bytes.to_utf8_lossy (.stdout out))))
            (if (&& (Std.Process.is_success (.status out)) (!= stdout_text ""))
              (do
                (let candidate (first_line stdout_text))
                (if (url_works candidate)
                  (do (set url candidate) (set done true))
                  (set last_err "audio url rejected by CDN")))
              (set last_err (Std.String.trim (Std.Bytes.to_utf8_lossy (.stderr out)))))))
        (if done url (error (:audio last_err)))))

    (fn url_works
      (doc "Check that a resolved audio URL serves bytes for a small range request.")
      ((url String)) (returns Bool)
      (match (Std.Url.Web.parse url)
        (parsed
          (do
            (let req
              (Std.Http.Request.make
                Std.Http.Method.Get
                parsed
                [
                  (Std.Http.Header.text "range" "bytes=0-1023")
                  (Std.Http.Header.text "user-agent" "Mozilla/5.0")
                ]
                (Std.Bytes.empty)))
            (match (Std.Http.send req)
              (resp
                (&&
                  (>= (.status resp) 200)
                  (< (.status resp) 300)
                  (> (Std.Bytes.len (.body resp)) 0)))
              ((error _) false))))
        ((error _) false))))

  (type StreamReply
    (doc "Direct audio stream URL returned to the browser.")
    (record (.url String))))
