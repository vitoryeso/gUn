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
      "<!doctype html>\n<html lang=\"pt-BR\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>gUn — DJ Console</title>\n<style>\n  :root {\n    color-scheme: dark;\n    --bg: #07070c;\n    --panel: rgba(17, 18, 28, 0.86);\n    --panel-2: rgba(27, 29, 44, 0.9);\n    --line: #272b3c;\n    --fg: #f4f5fa;\n    --muted: #939bb3;\n    --dim: #5f6780;\n    --accent: #ff2d55;\n    --accent-2: #ff6b81;\n    --accent-b: #22d3ee;\n    --accent-b2: #67e8f9;\n    --gold: #f5c542;\n    --ok: #34d399;\n    --danger: #fb7185;\n    --radius: 18px;\n  }\n  * { box-sizing: border-box; }\n  html, body { margin: 0; min-height: 100%; }\n  body {\n    background:\n      radial-gradient(1100px 520px at 8% -8%, rgba(255, 45, 85, 0.20), transparent 60%),\n      radial-gradient(900px 480px at 96% 4%, rgba(34, 211, 238, 0.15), transparent 55%),\n      radial-gradient(800px 600px at 50% 110%, rgba(245, 197, 66, 0.07), transparent 60%),\n      var(--bg);\n    color: var(--fg);\n    font: 14px/1.45 system-ui, -apple-system, \"Segoe UI\", Roboto, sans-serif;\n    min-height: 100vh;\n  }\n  body::before {\n    content: \"\";\n    position: fixed; inset: 0;\n    background-image: linear-gradient(rgba(255,255,255,.025) 1px, transparent 1px), linear-gradient(90deg, rgba(255,255,255,.025) 1px, transparent 1px);\n    background-size: 44px 44px;\n    pointer-events: none;\n    mask-image: radial-gradient(ellipse at center, black 30%, transparent 80%);\n  }\n  button { font: inherit; color: inherit; cursor: pointer; }\n  input { font: inherit; }\n\n  #app { position: relative; max-width: 1520px; margin: 0 auto; padding: 16px 18px 26px; }\n\n  /* ---------- top bar ---------- */\n  .topbar {\n    display: flex; align-items: center; gap: 18px; flex-wrap: wrap;\n    margin-bottom: 16px;\n  }\n  .brand { display: flex; align-items: baseline; gap: 10px; flex: none; }\n  .logo {\n    font-size: 30px; font-weight: 850; letter-spacing: -0.055em;\n    background: linear-gradient(100deg, var(--accent) 10%, var(--accent-2) 55%, var(--accent-b) 100%);\n    -webkit-background-clip: text; background-clip: text; color: transparent;\n    filter: drop-shadow(0 0 14px rgba(255, 45, 85, 0.35));\n  }\n  .tag {\n    font-size: 10px; letter-spacing: 0.22em; font-weight: 700; color: var(--muted);\n    border: 1px solid var(--line); border-radius: 999px; padding: 3px 8px;\n  }\n  .search { display: flex; gap: 8px; flex: 1; min-width: 260px; max-width: 620px; }\n  #q {\n    flex: 1; padding: 11px 16px; border-radius: 999px; border: 1px solid var(--line);\n    background: rgba(13, 14, 22, 0.85); color: var(--fg); font-size: 14px; outline: none;\n  }\n  #q:focus { border-color: var(--accent); box-shadow: 0 0 0 3px rgba(255, 45, 85, 0.2); }\n  .btn {\n    border: 1px solid var(--line); background: var(--panel-2); border-radius: 999px;\n    padding: 9px 16px; font-size: 13px; font-weight: 600;\n  }\n  .btn:hover { border-color: var(--accent); }\n  .top-status {\n    margin-left: auto; font-size: 12px; color: var(--muted);\n    padding: 7px 12px; border: 1px solid var(--line); border-radius: 999px;\n    background: rgba(13, 14, 22, 0.6); max-width: 380px;\n    white-space: nowrap; overflow: hidden; text-overflow: ellipsis;\n  }\n\n  /* ---------- layout ---------- */\n  .workspace { display: grid; grid-template-columns: 310px minmax(0, 1fr); gap: 16px; align-items: start; }\n  @media (max-width: 1180px) {\n    .workspace { grid-template-columns: 1fr; }\n    .library { order: -1; }\n    .library #results { max-height: 240px; }\n  }\n\n  /* ---------- library ---------- */\n  .library {\n    background: var(--panel); border: 1px solid var(--line); border-radius: var(--radius);\n    padding: 14px; backdrop-filter: blur(14px);\n    box-shadow: 0 18px 50px rgba(0, 0, 0, 0.35);\n  }\n  .panel-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 10px; }\n  .panel-head h2 {\n    margin: 0; font-size: 11px; letter-spacing: 0.16em; text-transform: uppercase; color: var(--muted);\n  }\n  #result-count { font-size: 11px; color: var(--dim); }\n  #results { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 5px; max-height: 640px; overflow: auto; }\n  .result {\n    display: grid; grid-template-columns: 44px minmax(0, 1fr) auto; gap: 9px; align-items: center;\n    padding: 6px; border-radius: 11px; border: 1px solid transparent; cursor: default;\n  }\n  .result:hover { background: var(--panel-2); border-color: var(--line); }\n  .result img { width: 44px; height: 44px; border-radius: 8px; object-fit: cover; background: #000; }\n  .result .meta { min-width: 0; }\n  .result .r-title { font-weight: 650; font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .result .r-sub { font-size: 11.5px; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .result .r-load { display: flex; gap: 4px; align-items: center; }\n  .load-btn {\n    width: 26px; height: 26px; border-radius: 8px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); font-size: 11px; font-weight: 800; display: grid; place-items: center;\n  }\n  .load-btn.a { color: var(--accent-2); }\n  .load-btn.b { color: var(--accent-b2); }\n  .load-btn.a:hover { border-color: var(--accent); background: rgba(255, 45, 85, 0.18); }\n  .load-btn.b:hover { border-color: var(--accent-b); background: rgba(34, 211, 238, 0.16); }\n  .result.ready .r-title::after { content: \" ●\"; color: var(--ok); font-size: 9px; vertical-align: middle; }\n  .library-hint { margin-top: 10px; font-size: 11px; color: var(--dim); line-height: 1.4; }\n\n  /* ---------- console ---------- */\n  .console { display: grid; grid-template-columns: minmax(0, 1fr) 232px minmax(0, 1fr); gap: 14px; align-items: start; }\n  @media (max-width: 980px) {\n    .console { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); }\n    .mixer { grid-column: 1 / -1; order: 3; }\n  }\n  @media (max-width: 640px) { .console { grid-template-columns: 1fr; } }\n\n  .deck {\n    --a: var(--accent); --a2: var(--accent-2); --ag: rgba(255, 45, 85, 0.22);\n    position: relative; border-radius: var(--radius); padding: 14px;\n    background: linear-gradient(180deg, rgba(26, 20, 30, 0.92), rgba(14, 15, 24, 0.92));\n    border: 1px solid var(--line);\n    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.45), inset 0 1px 0 rgba(255, 255, 255, 0.04);\n    transition: border-color .18s ease, box-shadow .18s ease;\n  }\n  .deck.deck-b { --a: var(--accent-b); --a2: var(--accent-b2); --ag: rgba(34, 211, 238, 0.16); }\n  .deck::before {\n    content: \"\"; position: absolute; inset: 0 0 auto 0; height: 3px; border-radius: var(--radius) var(--radius) 0 0;\n    background: linear-gradient(90deg, var(--a), transparent 80%); opacity: .9;\n  }\n  .deck.active { border-color: var(--a); box-shadow: 0 20px 70px rgba(0, 0, 0, 0.5), 0 0 0 1px var(--a), 0 0 36px var(--ag); }\n  .deck-head { display: flex; align-items: flex-start; gap: 10px; margin-bottom: 12px; }\n  .deck-badge {\n    flex: none; font-size: 10px; font-weight: 800; letter-spacing: 0.16em; padding: 4px 9px;\n    border-radius: 7px; color: #0a0a0f; background: linear-gradient(100deg, var(--a), var(--a2));\n  }\n  .track-meta { min-width: 0; flex: 1; }\n  .track-title { font-weight: 700; font-size: 15px; line-height: 1.25; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .track-artist { color: var(--muted); font-size: 12px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 2px; }\n  .deck-state { font-size: 10px; letter-spacing: 0.1em; text-transform: uppercase; color: var(--dim); padding-top: 3px; white-space: nowrap; }\n  .deck.loading .deck-state { color: var(--gold); }\n  .deck.playing .deck-state { color: var(--ok); }\n  .deck.error .deck-state { color: var(--danger); }\n\n  .deck-body { display: flex; gap: 14px; align-items: center; }\n  .platter-wrap { flex: none; width: 176px; height: 176px; position: relative; }\n  .platter {\n    position: absolute; inset: 0; border-radius: 50%;\n    background:\n      conic-gradient(from 220deg, rgba(255,255,255,.08), transparent 28%, rgba(255,255,255,.05) 42%, transparent 62%, rgba(255,255,255,.09) 80%, transparent),\n      repeating-radial-gradient(circle at center, #1c1d25 0 3px, #12131a 3px 6px);\n    border: 1px solid rgba(255, 255, 255, 0.10);\n    box-shadow: inset 0 0 0 10px #0b0c12, 0 12px 34px rgba(0, 0, 0, 0.55), 0 0 30px var(--ag);\n    animation: spin 5s linear infinite;\n    animation-play-state: paused;\n  }\n  .deck.playing .platter { animation-play-state: running; }\n  @keyframes spin { to { transform: rotate(360deg); } }\n  .platter .cover {\n    position: absolute; inset: 50% auto auto 50%; width: 96px; height: 96px; margin: -48px 0 0 -48px;\n    border-radius: 50%; object-fit: cover; background: #050508; border: 2px solid rgba(255,255,255,.18);\n  }\n  .platter .cover.empty { display: none; }\n  .platter .spindle {\n    position: absolute; left: 50%; top: 50%; width: 12px; height: 12px; margin: -6px 0 0 -6px;\n    border-radius: 50%; background: radial-gradient(circle at 35% 35%, #fff, #888 45%, #222);\n    border: 1px solid rgba(0,0,0,.5);\n  }\n  .platter .glow-ring {\n    position: absolute; inset: -5px; border-radius: 50%; border: 1px solid var(--a); opacity: 0.28;\n    box-shadow: 0 0 24px var(--a);\n  }\n  .deck.playing .platter .glow-ring { opacity: 0.85; }\n\n  .deck-controls { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 10px; }\n  .time-row { display: flex; align-items: baseline; gap: 5px; font-variant-numeric: tabular-nums; }\n  #elapsed-A, #elapsed-B, #duration-A, #duration-B { font-size: 24px; font-weight: 750; letter-spacing: -0.02em; }\n  #duration-A, #duration-B { font-size: 14px; color: var(--muted); font-weight: 600; }\n  .time-sep { color: var(--dim); font-size: 13px; }\n  .tempo { display: flex; flex-direction: column; gap: 4px; }\n  .tempo label { font-size: 10px; letter-spacing: 0.14em; color: var(--muted); display: flex; justify-content: space-between; }\n  .tempo label span { color: var(--a2); font-variant-numeric: tabular-nums; letter-spacing: 0; }\n  .tempo input, .seek {\n    -webkit-appearance: none; appearance: none; width: 100%; height: 22px; background: transparent; cursor: pointer;\n  }\n  .tempo input::-webkit-slider-runnable-track, .seek::-webkit-slider-runnable-track {\n    height: 5px; border-radius: 999px; background: linear-gradient(90deg, var(--a), var(--a2));\n    opacity: .85;\n  }\n  .tempo input { --range-bg: #2a2e40; }\n  .tempo input::-webkit-slider-runnable-track { background: #2a2e40; }\n  .tempo input::-webkit-slider-thumb, .seek::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 16px; height: 16px; border-radius: 50%;\n    margin-top: -5.5px; background: #fff; border: 2px solid var(--a); box-shadow: 0 0 10px var(--a);\n  }\n  .seek::-webkit-slider-runnable-track { background: #262a3b; }\n  .transport { display: flex; gap: 8px; align-items: center; margin-top: 2px; }\n  .btn-cue {\n    flex: 1; height: 44px; border-radius: 12px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); color: var(--muted); font-weight: 800; letter-spacing: 0.12em; font-size: 12px;\n  }\n  .btn-cue:hover { color: var(--gold); border-color: var(--gold); }\n  .btn-play {\n    width: 64px; height: 48px; border-radius: 14px; border: 0; font-size: 19px; font-weight: 800;\n    color: #0a0a0f; background: linear-gradient(100deg, var(--a), var(--a2));\n    box-shadow: 0 8px 24px var(--ag);\n    transition: transform .1s ease, filter .15s ease;\n  }\n  .btn-play:hover { filter: brightness(1.08); }\n  .btn-play:active { transform: scale(0.97); }\n  .btn-play.waiting { opacity: .65; cursor: progress; }\n\n  .wave-wrap { position: relative; height: 64px; margin-top: 12px; border-radius: 10px; overflow: hidden; background: rgba(5, 6, 11, 0.7); border: 1px solid var(--line); }\n  .wave { width: 100%; height: 100%; display: block; cursor: pointer; }\n  .seek-row { margin-top: 2px; }\n\n  .pads-section { margin-top: 10px; }\n  .pads-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 7px; }\n  .pads-tabs { display: flex; gap: 4px; padding: 3px; border-radius: 9px; background: rgba(0, 0, 0, 0.35); border: 1px solid var(--line); }\n  .pads-tabs .tab {\n    border: 0; background: transparent; color: var(--muted); font-size: 9.5px; font-weight: 800;\n    letter-spacing: 0.06em; padding: 5px 9px; border-radius: 6px; white-space: nowrap;\n  }\n  .pads-tabs .tab.active { background: var(--a); color: #0a0a0f; }\n  .pads-hint { font-size: 10.5px; color: var(--dim); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .pads { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 7px; }\n  .pad {\n    position: relative; height: 50px; border-radius: 11px; border: 1px solid var(--line);\n    background: linear-gradient(180deg, rgba(36, 39, 56, 0.9), rgba(18, 19, 28, 0.92));\n    display: flex; flex-direction: column; align-items: flex-start; justify-content: center;\n    padding: 7px 9px; transition: transform .08s ease, border-color .12s ease, box-shadow .15s ease;\n    user-select: none;\n  }\n  .pad:hover { border-color: var(--a); transform: translateY(-1px); }\n  .pad .p-label { font-size: 11px; font-weight: 800; letter-spacing: 0.06em; color: var(--muted); }\n  .pad .p-sub { font-size: 10px; color: var(--dim); font-variant-numeric: tabular-nums; margin-top: 1px; }\n  .pad.set { border-color: var(--a); box-shadow: 0 0 16px var(--ag), inset 0 0 16px var(--ag); }\n  .pad.set .p-label { color: var(--a2); }\n  .pad.active {\n    background: linear-gradient(100deg, var(--a), var(--a2)); border-color: transparent;\n    box-shadow: 0 0 22px var(--a); transform: translateY(-1px);\n  }\n  .pad.active .p-label, .pad.active .p-sub { color: #0a0a0f; }\n  .pad:active { transform: scale(0.97); }\n\n  /* ---------- mixer ---------- */\n  .mixer {\n    background: linear-gradient(180deg, rgba(22, 23, 36, 0.95), rgba(12, 13, 21, 0.95));\n    border: 1px solid var(--line); border-radius: var(--radius); padding: 14px 12px;\n    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.45), inset 0 1px 0 rgba(255,255,255,.04);\n    display: flex; flex-direction: column; gap: 12px;\n  }\n  .mixer-head { display: flex; align-items: center; justify-content: space-between; }\n  .mixer-badge { font-size: 10px; font-weight: 800; letter-spacing: 0.2em; color: var(--gold); }\n  .cache-pill { font-size: 10px; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 2px 7px; white-space: nowrap; }\n  .mixer-channels { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 8px; align-items: end; }\n  .channel { display: flex; flex-direction: column; align-items: center; gap: 7px; }\n  .ch-label { font-size: 10px; font-weight: 800; letter-spacing: 0.1em; color: var(--muted); }\n  .channel-a .ch-label { color: var(--accent-2); }\n  .channel-b .ch-label { color: var(--accent-b2); }\n  .master-block .ch-label { color: var(--gold); }\n  .level {\n    width: 12px; height: 84px; border-radius: 999px; background: #10111a; border: 1px solid var(--line);\n    display: flex; align-items: flex-end; overflow: hidden;\n  }\n  .level span { display: block; width: 100%; height: 0%; border-radius: 999px; transition: height .08s linear; }\n  .channel-a .level span { background: linear-gradient(0deg, var(--accent), var(--accent-2)); box-shadow: 0 0 12px rgba(255, 45, 85, 0.6); }\n  .channel-b .level span { background: linear-gradient(0deg, var(--accent-b), var(--accent-b2)); box-shadow: 0 0 12px rgba(34, 211, 238, 0.55); }\n  .master-block .level span { background: linear-gradient(0deg, #d9a514, var(--gold)); box-shadow: 0 0 12px rgba(245, 197, 66, 0.5); }\n\n  .vslider {\n    -webkit-appearance: none; appearance: none;\n    writing-mode: vertical-lr; direction: rtl;\n    width: 30px; height: 132px; background: transparent; cursor: pointer;\n  }\n  .vslider::-webkit-slider-runnable-track {\n    width: 5px; border-radius: 999px; background: linear-gradient(0deg, #3a3f57, #202333);\n  }\n  .vslider::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 24px; height: 14px; border-radius: 5px;\n    background: linear-gradient(180deg, #f4f5fa, #b8bfd4); border: 1px solid #0b0c13;\n    box-shadow: 0 2px 8px rgba(0,0,0,.6);\n  }\n  .ch-val { font-size: 10px; color: var(--muted); font-variant-numeric: tabular-nums; }\n\n  .xfader-block { display: flex; flex-direction: column; gap: 4px; padding-top: 4px; border-top: 1px solid var(--line); }\n  .xf-labels { display: flex; justify-content: space-between; font-size: 9px; letter-spacing: 0.12em; color: var(--dim); }\n  .xf-labels span:first-child { color: var(--accent-2); font-weight: 800; }\n  .xf-labels span:last-child { color: var(--accent-b2); font-weight: 800; }\n  .xfader {\n    -webkit-appearance: none; appearance: none; width: 100%; height: 26px; background: transparent; cursor: pointer;\n  }\n  .xfader::-webkit-slider-runnable-track {\n    height: 8px; border-radius: 999px;\n    background: linear-gradient(90deg, rgba(255, 45, 85, 0.85), rgba(140, 145, 170, 0.35) 50%, rgba(34, 211, 238, 0.85));\n    border: 1px solid rgba(255,255,255,.08);\n  }\n  .xfader::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 24px; height: 24px; border-radius: 7px; margin-top: -9px;\n    background: linear-gradient(180deg, #ffffff, #cdd3e6); border: 1px solid #0a0a10;\n    box-shadow: 0 2px 10px rgba(0,0,0,.7);\n  }\n  .mixer-foot { display: flex; flex-direction: column; gap: 3px; font-size: 10px; color: var(--dim); border-top: 1px solid var(--line); padding-top: 8px; line-height: 1.35; }\n  .mixer-foot b { color: var(--muted); font-weight: 600; }\n</style>\n</head>\n<body>\n<div id=\"app\">\n  <header class=\"topbar\">\n    <div class=\"brand\"><span class=\"logo\">gUn</span><span class=\"tag\">DJ CONSOLE</span></div>\n    <form id=\"search-form\" class=\"search\">\n      <input id=\"q\" type=\"search\" placeholder=\"Buscar músicas no YouTube Music…\" autocomplete=\"off\" autofocus>\n      <button type=\"submit\" class=\"btn\">Buscar</button>\n    </form>\n    <div class=\"top-status\" id=\"status\">Pronto — busque uma música para começar.</div>\n  </header>\n\n  <main class=\"workspace\">\n    <aside class=\"library\">\n      <div class=\"panel-head\"><h2>Biblioteca</h2><span id=\"result-count\">0 faixas</span></div>\n      <ul id=\"results\"></ul>\n      <div class=\"library-hint\">Clique em <b>A</b> ou <b>B</b> para carregar e tocar no deck. O ponto verde marca faixas já resolvidas no cache.</div>\n    </aside>\n\n    <section class=\"console\">\n      <!-- DECK A -->\n      <article class=\"deck deck-a active\" id=\"deck-A\" data-deck=\"A\">\n        <div class=\"deck-head\">\n          <span class=\"deck-badge\">DECK A</span>\n          <div class=\"track-meta\">\n            <div class=\"track-title\" id=\"title-A\">Nenhuma faixa</div>\n            <div class=\"track-artist\" id=\"artist-A\">Carregue uma música da biblioteca</div>\n          </div>\n          <span class=\"deck-state\" id=\"state-A\">idle</span>\n        </div>\n        <div class=\"deck-body\">\n          <div class=\"platter-wrap\">\n            <div class=\"glow-ring\"></div>\n            <div class=\"platter\" id=\"platter-A\">\n              <img class=\"cover empty\" id=\"cover-A\" alt=\"\">\n              <div class=\"spindle\"></div>\n            </div>\n          </div>\n          <div class=\"deck-controls\">\n            <div class=\"time-row\"><span id=\"elapsed-A\">0:00</span><span class=\"time-sep\">/</span><span id=\"duration-A\">0:00</span></div>\n            <div class=\"tempo\">\n              <label>TEMPO <span id=\"tempo-val-A\">0.0%</span></label>\n              <input id=\"tempo-A\" type=\"range\" min=\"0.5\" max=\"1.5\" step=\"0.01\" value=\"1\" aria-label=\"Tempo deck A\">\n            </div>\n            <div class=\"transport\">\n              <button class=\"btn-cue\" id=\"cue-A\" title=\"Cue (Shift+clique define o ponto de cue)\">CUE</button>\n              <button class=\"btn-play\" id=\"play-A\" aria-label=\"Tocar deck A\">▶</button>\n            </div>\n          </div>\n        </div>\n        <div class=\"wave-wrap\"><canvas id=\"wave-A\" class=\"wave\"></canvas></div>\n        <div class=\"seek-row\"><input id=\"seek-A\" class=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Seek deck A\"></div>\n        <div class=\"pads-section\">\n          <div class=\"pads-head\">\n            <div class=\"pads-tabs\" data-deck=\"A\">\n              <button class=\"tab active\" data-bank=\"cue\">HOT CUE</button>\n              <button class=\"tab\" data-bank=\"loop\">LOOP</button>\n            </div>\n            <span class=\"pads-hint\" id=\"pads-hint-A\">Vazio: marca · clique: pula · dir.: limpa</span>\n          </div>\n          <div class=\"pads\" id=\"pads-A\"></div>\n        </div>\n        <audio id=\"audio-A\" preload=\"auto\"></audio>\n      </article>\n\n      <!-- MIXER -->\n      <article class=\"mixer\">\n        <div class=\"mixer-head\"><span class=\"mixer-badge\">MIXER</span><span class=\"cache-pill\" id=\"cache-pill\">cache 0</span></div>\n        <div class=\"mixer-channels\">\n          <div class=\"channel channel-a\">\n            <span class=\"ch-label\">A</span>\n            <div class=\"level\" title=\"Nível de saída (fader × crossfader × master)\"><span id=\"level-A\"></span></div>\n            <input id=\"fader-A\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.85\" aria-label=\"Fader canal A\">\n            <span class=\"ch-val\" id=\"fader-val-A\">85</span>\n          </div>\n          <div class=\"channel channel-b\">\n            <span class=\"ch-label\">B</span>\n            <div class=\"level\" title=\"Nível de saída (fader × crossfader × master)\"><span id=\"level-B\"></span></div>\n            <input id=\"fader-B\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.85\" aria-label=\"Fader canal B\">\n            <span class=\"ch-val\" id=\"fader-val-B\">85</span>\n          </div>\n          <div class=\"channel master-block\">\n            <span class=\"ch-label\">MASTER</span>\n            <div class=\"level\" title=\"Volume master\"><span id=\"level-M\"></span></div>\n            <input id=\"master\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.8\" aria-label=\"Volume master\">\n            <span class=\"ch-val\" id=\"master-val\">80</span>\n          </div>\n        </div>\n        <div class=\"xfader-block\">\n          <div class=\"xf-labels\"><span>A</span><span>CENTER</span><span>B</span></div>\n          <input id=\"xfader\" class=\"xfader\" type=\"range\" min=\"-1\" max=\"1\" step=\"0.01\" value=\"0\" aria-label=\"Crossfader\">\n        </div>\n        <div class=\"mixer-foot\">\n          <span><b>Space</b> play/pause do deck ativo</span>\n          <span><b>A / B</b> seleciona deck · <b>1–8</b> pads</span>\n        </div>\n      </article>\n\n      <!-- DECK B -->\n      <article class=\"deck deck-b\" id=\"deck-B\" data-deck=\"B\">\n        <div class=\"deck-head\">\n          <span class=\"deck-badge\">DECK B</span>\n          <div class=\"track-meta\">\n            <div class=\"track-title\" id=\"title-B\">Nenhuma faixa</div>\n            <div class=\"track-artist\" id=\"artist-B\">Carregue uma música da biblioteca</div>\n          </div>\n          <span class=\"deck-state\" id=\"state-B\">idle</span>\n        </div>\n        <div class=\"deck-body\">\n          <div class=\"platter-wrap\">\n            <div class=\"glow-ring\"></div>\n            <div class=\"platter\" id=\"platter-B\">\n              <img class=\"cover empty\" id=\"cover-B\" alt=\"\">\n              <div class=\"spindle\"></div>\n            </div>\n          </div>\n          <div class=\"deck-controls\">\n            <div class=\"time-row\"><span id=\"elapsed-B\">0:00</span><span class=\"time-sep\">/</span><span id=\"duration-B\">0:00</span></div>\n            <div class=\"tempo\">\n              <label>TEMPO <span id=\"tempo-val-B\">0.0%</span></label>\n              <input id=\"tempo-B\" type=\"range\" min=\"0.5\" max=\"1.5\" step=\"0.01\" value=\"1\" aria-label=\"Tempo deck B\">\n            </div>\n            <div class=\"transport\">\n              <button class=\"btn-cue\" id=\"cue-B\" title=\"Cue (Shift+clique define o ponto de cue)\">CUE</button>\n              <button class=\"btn-play\" id=\"play-B\" aria-label=\"Tocar deck B\">▶</button>\n            </div>\n          </div>\n        </div>\n        <div class=\"wave-wrap\"><canvas id=\"wave-B\" class=\"wave\"></canvas></div>\n        <div class=\"seek-row\"><input id=\"seek-B\" class=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Seek deck B\"></div>\n        <div class=\"pads-section\">\n          <div class=\"pads-head\">\n            <div class=\"pads-tabs\" data-deck=\"B\">\n              <button class=\"tab active\" data-bank=\"cue\">HOT CUE</button>\n              <button class=\"tab\" data-bank=\"loop\">LOOP</button>\n            </div>\n            <span class=\"pads-hint\" id=\"pads-hint-B\">Vazio: marca · clique: pula · dir.: limpa</span>\n          </div>\n          <div class=\"pads\" id=\"pads-B\"></div>\n        </div>\n        <audio id=\"audio-B\" preload=\"auto\"></audio>\n      </article>\n    </section>\n  </main>\n</div>\n\n<script>\n(function () {\n  'use strict';\n\n  var CACHE_KEY = 'gun.urlcache.v1';\n  var CACHE_TTL = 2 * 60 * 60 * 1000;\n  var LOOP_LENGTHS = [0.5, 1, 2, 4, 8, 16, 32, 60];\n  var PREFETCH_LIMIT = 3;\n\n  function $(id) { return document.getElementById(id); }\n  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }\n  function fmt(sec) {\n    if (!isFinite(sec) || sec < 0) return '0:00';\n    var s = Math.floor(sec);\n    var m = Math.floor(s / 60);\n    s = s % 60;\n    return m + ':' + (s < 10 ? '0' : '') + s;\n  }\n\n  var state = {\n    urls: {},\n    inflight: {},\n    cache: {},\n    results: [],\n    activeDeck: 'A',\n    prefetchToken: 0,\n    mixer: { master: 0.8, faders: { A: 0.85, B: 0.85 }, cross: 0 }\n  };\n\n  function setStatus(msg) { $('status').textContent = msg; }\n\n  /* ---------------- URL cache + resolve ---------------- */\n  function loadCache() {\n    try {\n      var raw = localStorage.getItem(CACHE_KEY);\n      if (!raw) { state.cache = {}; return; }\n      var data = JSON.parse(raw);\n      var now = Date.now();\n      var out = {};\n      var keys = Object.keys(data);\n      for (var i = 0; i < keys.length; i++) {\n        var k = keys[i];\n        var e = data[k];\n        if (e && typeof e.url === 'string' && now - e.ts < CACHE_TTL) out[k] = e;\n      }\n      state.cache = out;\n      saveCache();\n    } catch (e) { state.cache = {}; }\n  }\n  function saveCache() {\n    try {\n      var keys = Object.keys(state.cache);\n      if (keys.length > 60) {\n        keys.sort(function (a, b) { return state.cache[a].ts - state.cache[b].ts; });\n        for (var i = 0; i < keys.length - 60; i++) delete state.cache[keys[i]];\n      }\n      localStorage.setItem(CACHE_KEY, JSON.stringify(state.cache));\n    } catch (e) {}\n  }\n  function deleteCached(id) {\n    delete state.urls[id];\n    delete state.cache[id];\n    saveCache();\n    updateCachePill();\n  }\n  function cachedUrl(id) {\n    if (state.urls[id]) return state.urls[id];\n    var e = state.cache[id];\n    if (e && Date.now() - e.ts < CACHE_TTL) {\n      state.urls[id] = e.url;\n      return e.url;\n    }\n    return '';\n  }\n  function updateCachePill() {\n    $('cache-pill').textContent = 'cache ' + Object.keys(state.cache).length;\n    var items = document.querySelectorAll('#results .result');\n    for (var i = 0; i < items.length; i++) {\n      var id = items[i].getAttribute('data-id');\n      if (id && cachedUrl(id)) items[i].classList.add('ready');\n    }\n  }\n  function resolveUrl(track) {\n    var id = track.id;\n    var have = cachedUrl(id);\n    if (have) return Promise.resolve(have);\n    if (state.inflight[id]) return state.inflight[id];\n    var p = fetch('/api/stream/' + encodeURIComponent(id)).then(function (res) {\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (data) {\n      if (!data || !data.url) throw new Error('URL de áudio ausente');\n      state.urls[id] = data.url;\n      state.cache[id] = { url: data.url, ts: Date.now() };\n      saveCache();\n      updateCachePill();\n      return data.url;\n    });\n    state.inflight[id] = p;\n    p.catch(function () {}).then(function () { delete state.inflight[id]; });\n    return p;\n  }\n  function prefetchResults(tracks) {\n    var token = ++state.prefetchToken;\n    var queue = tracks.slice(0, PREFETCH_LIMIT);\n    var i = 0;\n    function nextOne() {\n      if (token !== state.prefetchToken || i >= queue.length) return;\n      var t = queue[i++];\n      if (cachedUrl(t.id)) { nextOne(); return; }\n      resolveUrl(t).catch(function () {}).then(function () {\n        if (token !== state.prefetchToken) return;\n        nextOne();\n      });\n    }\n    nextOne();\n  }\n\n  /* ---------------- decks ---------------- */\n  var decks = {};\n\n  function makeDeck(id) {\n    var audio = $('audio-' + id);\n    var deck = {\n      id: id,\n      audio: audio,\n      title: '',\n      track: null,\n      loading: false,\n      reqId: 0,\n      retried: 0,\n      bank: 'cue',\n      cues: [null, null, null, null, null, null, null, null],\n      cuePoint: 0,\n      loop: null,\n      seeking: false,\n      seed: 1,\n      lastWave: 0\n    };\n    decks[id] = deck;\n\n    audio.volume = 0;\n    audio.addEventListener('play', function () {\n      deck.loading = false;\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('pause', function () { updateDeckUI(deck); });\n    audio.addEventListener('ended', function () {\n      deck.loop = null;\n      renderPads(deck);\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('loadedmetadata', function () {\n      $('duration-' + id).textContent = fmt(audio.duration);\n      renderWave(deck);\n    });\n    audio.addEventListener('error', function () {\n      if (!audio.src) return;\n      var t = deck.track;\n      if (t && deck.retried < 1) {\n        deck.retried += 1;\n        deleteCached(t.id);\n        loadTrack(id, t, true);\n        return;\n      }\n      deck.loading = false;\n      setDeckState(deck, 'error', 'erro');\n      setStatus('Erro ao carregar \"' + (deck.title || 'faixa') + '\".');\n    });\n    $('play-' + id).addEventListener('click', function () { togglePlay(deck); });\n    $('cue-' + id).addEventListener('click', function (ev) { cueAction(deck, ev); });\n    $('tempo-' + id).addEventListener('input', function () {\n      var v = parseFloat($('tempo-' + id).value);\n      audio.playbackRate = v;\n      $('tempo-val-' + id).textContent = ((v - 1) * 100).toFixed(1) + '%';\n    });\n    $('tempo-' + id).addEventListener('dblclick', function () {\n      $('tempo-' + id).value = '1';\n      audio.playbackRate = 1;\n      $('tempo-val-' + id).textContent = '0.0%';\n    });\n    $('seek-' + id).addEventListener('input', function () {\n      if (!isFinite(audio.duration) || audio.duration <= 0) return;\n      audio.currentTime = (parseInt($('seek-' + id).value, 10) / 1000) * audio.duration;\n      renderWave(deck, true);\n    });\n    $('seek-' + id).addEventListener('pointerdown', function () { deck.seeking = true; });\n    window.addEventListener('pointerup', function () { deck.seeking = false; });\n    $('wave-' + id).addEventListener('click', function (ev) {\n      if (!isFinite(audio.duration) || audio.duration <= 0) return;\n      var rect = this.getBoundingClientRect();\n      audio.currentTime = clamp((ev.clientX - rect.left) / rect.width, 0, 1) * audio.duration;\n      renderWave(deck, true);\n    });\n    $('deck-' + id).addEventListener('pointerdown', function () { setActiveDeck(id); });\n    var tabs = document.querySelectorAll('.pads-tabs[data-deck=\"' + id + '\"] .tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].addEventListener('click', function (ev) {\n        deck.bank = ev.currentTarget.getAttribute('data-bank');\n        var all = document.querySelectorAll('.pads-tabs[data-deck=\"' + id + '\"] .tab');\n        for (var j = 0; j < all.length; j++) all[j].classList.toggle('active', all[j] === ev.currentTarget);\n        $('pads-hint-' + id).textContent = deck.bank === 'cue'\n          ? 'Vazio: marca · clique: pula · dir.: limpa'\n          : 'Clique: ativa loop · clique de novo: desliga';\n        renderPads(deck);\n      });\n    }\n    renderPads(deck);\n    return deck;\n  }\n\n  function setActiveDeck(id) {\n    state.activeDeck = id;\n    $('deck-A').classList.toggle('active', id === 'A');\n    $('deck-B').classList.toggle('active', id === 'B');\n  }\n\n  function setDeckState(deck, cls, text) {\n    var el = $('state-' + deck.id);\n    if (el) el.textContent = text;\n    var root = $('deck-' + deck.id);\n    root.classList.remove('loading', 'playing', 'error');\n    if (cls) root.classList.add(cls);\n  }\n  function updateDeckUI(deck) {\n    var a = deck.audio;\n    var title = $('title-' + deck.id);\n    var artist = $('artist-' + deck.id);\n    if (deck.track) {\n      title.textContent = deck.track.title;\n      artist.textContent = deck.track.artist || deck.track.subtitle || '';\n    } else {\n      title.textContent = 'Nenhuma faixa';\n      artist.textContent = 'Carregue uma música da biblioteca';\n    }\n    var btn = $('play-' + deck.id);\n    btn.textContent = deck.loading ? '…' : (a.paused ? '▶' : '⏸');\n    btn.classList.toggle('waiting', deck.loading);\n    var cls = deck.loading ? 'loading' : (a.paused ? '' : 'playing');\n    var text = deck.loading ? 'resolvendo' : (a.paused ? (deck.track ? 'pausado' : 'idle') : 'tocando');\n    if ($('deck-' + deck.id).classList.contains('error')) { cls = 'error'; text = 'erro'; }\n    setDeckState(deck, cls, text);\n  }\n\n  function hashSeed(s) {\n    var h = 2166136261;\n    for (var i = 0; i < s.length; i++) {\n      h ^= s.charCodeAt(i);\n      h = Math.imul(h, 16777619);\n    }\n    return h >>> 0;\n  }\n\n  function renderWave(deck, force) {\n    var canvas = $('wave-' + deck.id);\n    if (!canvas) return;\n    var now = Date.now();\n    if (!force && now - deck.lastWave < 50) return;\n    deck.lastWave = now;\n    var rect = canvas.getBoundingClientRect();\n    if (rect.width < 10 || rect.height < 10) return;\n    var dpr = window.devicePixelRatio || 1;\n    if (canvas.width !== Math.round(rect.width * dpr) || canvas.height !== Math.round(rect.height * dpr)) {\n      canvas.width = Math.round(rect.width * dpr);\n      canvas.height = Math.round(rect.height * dpr);\n    }\n    var ctx = canvas.getContext('2d');\n    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);\n    ctx.clearRect(0, 0, rect.width, rect.height);\n\n    var a = deck.audio;\n    var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n    var prog = dur > 0 ? clamp(a.currentTime / dur, 0, 1) : 0;\n    var isB = deck.id === 'B';\n    var accent = isB ? '34, 211, 238' : '255, 45, 85';\n    var accent2 = isB ? '103, 232, 249' : '255, 107, 129';\n\n    var bars = Math.max(36, Math.floor(rect.width / 5));\n    var seed = deck.seed;\n    var rnd = function () {\n      seed ^= seed << 13; seed >>>= 0;\n      seed ^= seed >>> 17;\n      seed ^= seed << 5; seed >>>= 0;\n      return (seed >>> 0) / 4294967296;\n    };\n    var bw = rect.width / bars;\n    var mid = rect.height / 2;\n    var maxH = rect.height * 0.40;\n    for (var i = 0; i < bars; i++) {\n      var r = rnd();\n      var shape = 0.35 + 0.65 * Math.abs(Math.sin((i / bars) * Math.PI * 2 * 1.7 + (deck.seed % 10)));\n      var h = Math.max(2, (0.18 + 0.82 * r) * shape * maxH);\n      var x = i * bw;\n      var played = dur > 0 && (i / bars) < prog;\n      var grad = ctx.createLinearGradient(0, mid - h, 0, mid + h);\n      if (played) {\n        grad.addColorStop(0, 'rgba(' + accent2 + ',0.95)');\n        grad.addColorStop(0.5, 'rgba(' + accent + ',0.95)');\n        grad.addColorStop(1, 'rgba(' + accent2 + ',0.7)');\n      } else {\n        grad.addColorStop(0, 'rgba(125, 135, 165, 0.45)');\n        grad.addColorStop(0.5, 'rgba(90, 98, 128, 0.35)');\n        grad.addColorStop(1, 'rgba(125, 135, 165, 0.25)');\n      }\n      ctx.fillStyle = grad;\n      ctx.beginPath();\n      var pad = Math.max(0.6, bw * 0.22);\n      ctx.roundRect ? ctx.roundRect(x + pad, mid - h, Math.max(1, bw - pad * 2), h * 2, 2) : ctx.rect(x + pad, mid - h, Math.max(1, bw - pad * 2), h * 2);\n      ctx.fill();\n    }\n    // center line\n    ctx.fillStyle = 'rgba(255,255,255,0.07)';\n    ctx.fillRect(0, mid - 0.5, rect.width, 1);\n    // cue point marker\n    if (dur > 0 && deck.cuePoint > 0) {\n      var cx = (deck.cuePoint / dur) * rect.width;\n      ctx.fillStyle = 'rgba(245, 197, 66, 0.9)';\n      ctx.fillRect(cx, 0, 1.5, 8);\n    }\n    // hot cue markers\n    for (var c = 0; c < deck.cues.length; c++) {\n      if (deck.cues[c] == null || dur <= 0) continue;\n      var mx = (deck.cues[c] / dur) * rect.width;\n      ctx.fillStyle = 'rgba(' + accent2 + ',0.85)';\n      ctx.fillRect(mx, rect.height - 8, 2, 8);\n    }\n    // playhead\n    if (dur > 0) {\n      var px = prog * rect.width;\n      ctx.fillStyle = 'rgba(255,255,255,0.9)';\n      ctx.fillRect(px - 1, 0, 2, rect.height);\n    }\n  }\n\n  function renderPads(deck) {\n    var host = $('pads-' + deck.id);\n    if (!host) return;\n    host.innerHTML = '';\n    for (var i = 0; i < 8; i++) {\n      var btn = document.createElement('button');\n      btn.type = 'button';\n      btn.className = 'pad';\n      btn.setAttribute('data-pad', String(i));\n      var label = document.createElement('span');\n      label.className = 'p-label';\n      var sub = document.createElement('span');\n      sub.className = 'p-sub';\n      if (deck.bank === 'cue') {\n        label.textContent = 'C' + (i + 1);\n        var c = deck.cues[i];\n        if (c != null) { btn.classList.add('set'); sub.textContent = fmt(c); }\n        else sub.textContent = '—';\n      } else {\n        var dur = LOOP_LENGTHS[i];\n        label.textContent = dur < 1 ? (dur === 0.5 ? '½s' : dur + 's') : dur + 's';\n        var active = deck.loop && Math.abs(deck.loop.duration - dur) < 0.001;\n        if (active) btn.classList.add('active');\n        sub.textContent = active ? 'ON' : 'loop';\n      }\n      btn.appendChild(label);\n      btn.appendChild(sub);\n      (function (idx) {\n        btn.addEventListener('click', function (ev) {\n          if (deck.bank === 'cue') triggerCue(deck, idx, ev.shiftKey);\n          else toggleLoop(deck, LOOP_LENGTHS[idx]);\n        });\n        btn.addEventListener('contextmenu', function (ev) {\n          ev.preventDefault();\n          if (deck.bank === 'cue') {\n            deck.cues[idx] = null;\n            renderPads(deck);\n            renderWave(deck, true);\n            setStatus('Hot cue C' + (idx + 1) + ' apagado (deck ' + deck.id + ').');\n          } else {\n            deck.loop = null;\n            renderPads(deck);\n            setStatus('Loop desligado (deck ' + deck.id + ').');\n          }\n        });\n      })(i);\n      host.appendChild(btn);\n    }\n  }\n\n  function triggerCue(deck, idx, clear) {\n    if (!deck.audio.src) return;\n    if (clear) {\n      deck.cues[idx] = null;\n      renderPads(deck);\n      renderWave(deck, true);\n      return;\n    }\n    if (deck.cues[idx] == null) {\n      deck.cues[idx] = deck.audio.currentTime;\n      renderPads(deck);\n      renderWave(deck, true);\n      setStatus('Hot cue C' + (idx + 1) + ' marcado em ' + fmt(deck.cues[idx]) + ' (deck ' + deck.id + ').');\n    } else {\n      deck.audio.currentTime = deck.cues[idx];\n      if (deck.audio.paused) deck.audio.play().catch(function () {});\n      renderWave(deck, true);\n    }\n  }\n\n  function toggleLoop(deck, dur) {\n    if (!deck.audio.src) return;\n    if (deck.loop && Math.abs(deck.loop.duration - dur) < 0.001) {\n      deck.loop = null;\n      setStatus('Loop desligado (deck ' + deck.id + ').');\n    } else {\n      var start = deck.audio.currentTime;\n      deck.loop = { start: start, end: start + dur, duration: dur };\n      setStatus('Loop de ' + dur + 's ativo (deck ' + deck.id + ').');\n    }\n    renderPads(deck);\n    renderWave(deck, true);\n  }\n\n  function loadTrack(id, track, isRetry) {\n    var deck = decks[id];\n    var audio = deck.audio;\n    var req = ++deck.reqId;\n    if (!isRetry) deck.retried = 0;\n    deck.track = track;\n    deck.title = track.title;\n    deck.loading = true;\n    deck.cues = [null, null, null, null, null, null, null, null];\n    deck.cuePoint = 0;\n    deck.loop = null;\n    deck.seed = hashSeed(track.id) || 1;\n    audio.pause();\n    audio.removeAttribute('src');\n    audio.load();\n    $('elapsed-' + id).textContent = '0:00';\n    $('duration-' + id).textContent = '0:00';\n    $('seek-' + id).value = '0';\n    var cover = $('cover-' + id);\n    cover.classList.remove('empty');\n    cover.src = 'https://i.ytimg.com/vi/' + encodeURIComponent(track.id) + '/mqdefault.jpg';\n    cover.onerror = function () { cover.classList.add('empty'); };\n    setActiveDeck(id);\n    updateDeckUI(deck);\n    setDeckState(deck, 'loading', 'resolvendo');\n    renderPads(deck);\n    renderWave(deck, true);\n    setStatus('Carregando \"' + track.title + '\" no deck ' + id + '…');\n    resolveUrl(track).then(function (url) {\n      if (req !== deck.reqId) return;\n      audio.src = url;\n      audio.playbackRate = parseFloat($('tempo-' + id).value);\n      applyVolumes();\n      audio.load();\n      return audio.play().then(function () {\n        if (req !== deck.reqId) return;\n        deck.loading = false;\n        updateDeckUI(deck);\n        renderWave(deck, true);\n        setStatus('Deck ' + id + ' tocando \"' + track.title + '\".');\n      }).catch(function (err) {\n        if (req !== deck.reqId) return;\n        if (err && err.name === 'AbortError') return;\n        deck.loading = false;\n        updateDeckUI(deck);\n        if (err && err.name === 'NotAllowedError') {\n          setStatus('Deck ' + id + ' pronto — clique em ▶ para tocar.');\n        } else {\n          setStatus('Não foi possível tocar \"' + track.title + '\": ' + (err && err.message ? err.message : 'erro de áudio'));\n        }\n      });\n    }).catch(function (err) {\n      if (req !== deck.reqId) return;\n      deck.loading = false;\n      setDeckState(deck, 'error', 'erro');\n      $('play-' + id).textContent = '▶';\n      setStatus('Não foi possível carregar \"' + track.title + '\": ' + (err && err.message ? err.message : 'falha na resolução'));\n    });\n  }\n\n  function togglePlay(deck) {\n    var audio = deck.audio;\n    if (!audio.src || deck.loading) return;\n    if (audio.paused) {\n      audio.play().catch(function (err) { setStatus('Play bloqueado: ' + err.message); });\n    } else {\n      audio.pause();\n    }\n  }\n\n  function cueAction(deck, ev) {\n    var audio = deck.audio;\n    if (!audio.src) return;\n    if (ev && ev.shiftKey) {\n      deck.cuePoint = audio.currentTime;\n      renderWave(deck, true);\n      setStatus('Cue point do deck ' + deck.id + ' em ' + fmt(deck.cuePoint) + '.');\n      return;\n    }\n    if (!audio.paused) {\n      audio.pause();\n      audio.currentTime = deck.cuePoint;\n    } else {\n      audio.currentTime = deck.cuePoint;\n      audio.play().catch(function () {});\n    }\n    renderWave(deck, true);\n  }\n\n  /* ---------------- mixer ---------------- */\n  function crossGains() {\n    var x = state.mixer.cross; // -1 = A, +1 = B, equal-power curve\n    var theta = (x + 1) * Math.PI / 4;\n    return { A: Math.cos(theta), B: Math.sin(theta) };\n  }\n  function effectiveVolume(id) {\n    var g = crossGains();\n    return clamp(state.mixer.master * state.mixer.faders[id] * g[id], 0, 1);\n  }\n  function applyVolumes() {\n    ['A', 'B'].forEach(function (id) {\n      var v = effectiveVolume(id);\n      var audio = decks[id] && decks[id].audio;\n      if (audio) audio.volume = v;\n    });\n    updateMeters();\n  }\n  function updateMeters() {\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      var v = effectiveVolume(id);\n      var playing = deck && deck.audio && !deck.audio.paused;\n      $('level-' + id).style.height = Math.round((playing ? v : 0) * 100) + '%';\n    });\n    var maxV = Math.max(effectiveVolume('A'), effectiveVolume('B'));\n    var anyPlaying = ['A', 'B'].some(function (id) { return decks[id] && !decks[id].audio.paused; });\n    $('level-M').style.height = Math.round(state.mixer.master * (anyPlaying ? Math.max(0.25, maxV / Math.max(0.001, state.mixer.master)) : 0) * 100) + '%';\n  }\n  function bindMixer() {\n    $('master').addEventListener('input', function () {\n      state.mixer.master = parseFloat(this.value);\n      $('master-val').textContent = Math.round(state.mixer.master * 100);\n      applyVolumes();\n    });\n    ['A', 'B'].forEach(function (id) {\n      $('fader-' + id).addEventListener('input', function () {\n        state.mixer.faders[id] = parseFloat(this.value);\n        $('fader-val-' + id).textContent = Math.round(state.mixer.faders[id] * 100);\n        applyVolumes();\n      });\n    });\n    $('xfader').addEventListener('input', function () {\n      state.mixer.cross = parseFloat(this.value);\n      applyVolumes();\n    });\n    $('xfader').addEventListener('dblclick', function () {\n      this.value = '0';\n      state.mixer.cross = 0;\n      applyVolumes();\n    });\n  }\n\n  /* ---------------- animation loop ---------------- */\n  var lastMeter = 0;\n  function tick() {\n    var now = performance.now();\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      if (!deck) return;\n      var a = deck.audio;\n      if (!a.src) return;\n      var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n      $('elapsed-' + id).textContent = fmt(a.currentTime);\n      if (dur > 0) {\n        $('duration-' + id).textContent = fmt(dur);\n        if (!deck.seeking) $('seek-' + id).value = String(Math.round((a.currentTime / dur) * 1000));\n      }\n      if (deck.loop && !a.paused && dur > 0 && a.currentTime >= deck.loop.end - 0.02) {\n        a.currentTime = deck.loop.start;\n      }\n      renderWave(deck);\n    });\n    if (now - lastMeter > 80) {\n      lastMeter = now;\n      updateMeters();\n    }\n    requestAnimationFrame(tick);\n  }\n\n  /* ---------------- search / library ---------------- */\n  function renderResults(tracks) {\n    state.results = tracks;\n    var list = $('results');\n    list.innerHTML = '';\n    $('result-count').textContent = tracks.length + (tracks.length === 1 ? ' faixa' : ' faixas');\n    tracks.forEach(function (t) {\n      var li = document.createElement('li');\n      li.className = 'result';\n      li.setAttribute('data-id', t.id);\n      var img = document.createElement('img');\n      img.src = 'https://i.ytimg.com/vi/' + encodeURIComponent(t.id) + '/mqdefault.jpg';\n      img.alt = '';\n      img.loading = 'lazy';\n      var meta = document.createElement('div');\n      meta.className = 'meta';\n      var title = document.createElement('div');\n      title.className = 'r-title';\n      title.textContent = t.title;\n      var sub = document.createElement('div');\n      sub.className = 'r-sub';\n      sub.textContent = t.artist || t.subtitle || '';\n      meta.appendChild(title);\n      meta.appendChild(sub);\n      var load = document.createElement('div');\n      load.className = 'r-load';\n      ['A', 'B'].forEach(function (deckId) {\n        var b = document.createElement('button');\n        b.type = 'button';\n        b.className = 'load-btn ' + deckId.toLowerCase();\n        b.textContent = deckId;\n        b.title = 'Carregar no deck ' + deckId;\n        b.addEventListener('click', function () { loadTrack(deckId, t, false); });\n        load.appendChild(b);\n      });\n      li.appendChild(img);\n      li.appendChild(meta);\n      li.appendChild(load);\n      list.appendChild(li);\n    });\n    if (cachedUrl) updateCachePill();\n    prefetchResults(tracks);\n  }\n\n  async function doSearch(q) {\n    q = q.trim();\n    if (!q) return;\n    setStatus('Buscando \"' + q + '\"…');\n    $('results').innerHTML = '';\n    $('result-count').textContent = 'buscando…';\n    try {\n      var res = await fetch('/api/search/' + encodeURIComponent(q));\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      var tracks = await res.json();\n      renderResults(tracks);\n      setStatus(tracks.length ? tracks.length + ' resultados — escolha A ou B para tocar.' : 'Nenhum resultado para \"' + q + '\".');\n    } catch (err) {\n      $('result-count').textContent = '0 faixas';\n      setStatus('Falha na busca: ' + err.message);\n    }\n  }\n\n  /* ---------------- boot ---------------- */\n  loadCache();\n  makeDeck('A');\n  makeDeck('B');\n  bindMixer();\n  applyVolumes();\n  updateCachePill();\n\n  $('search-form').addEventListener('submit', function (ev) {\n    ev.preventDefault();\n    doSearch($('q').value);\n  });\n\n  document.addEventListener('keydown', function (ev) {\n    var tag = ev.target && ev.target.tagName;\n    if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return;\n    if (ev.code === 'Space') {\n      ev.preventDefault();\n      togglePlay(decks[state.activeDeck]);\n      return;\n    }\n    var k = ev.key.toLowerCase();\n    if (k === 'a') { setActiveDeck('A'); return; }\n    if (k === 'b') { setActiveDeck('B'); return; }\n    if (k === 'c') { cueAction(decks[state.activeDeck], ev); return; }\n    if (/^[1-8]$/.test(k)) {\n      var deck = decks[state.activeDeck];\n      var idx = parseInt(k, 10) - 1;\n      if (deck.bank === 'cue') triggerCue(deck, idx, ev.shiftKey);\n      else toggleLoop(deck, LOOP_LENGTHS[idx]);\n    }\n  });\n\n  window.addEventListener('resize', function () {\n    renderWave(decks.A, true);\n    renderWave(decks.B, true);\n  });\n\n  window.gunState = state;\n  window.gunDecks = decks;\n  requestAnimationFrame(tick);\n})();\n</script>\n</body>\n</html>\n"))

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
