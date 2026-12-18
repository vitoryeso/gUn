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
        Std.Files.Read.Service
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

    (op stream ((id String) (q (Std.Http.Query StreamQuery)))
      (returns Std.Http.EncodedBody) (get "api" "stream" (param id)))

    (op library ((filter String) (q String))
      (returns Std.Http.EncodedBody) (get "api" "library" (param filter) (param q)))

    (op browse ((kind String) (id String))
      (returns Std.Http.EncodedBody) (get "api" "browse" (param kind) (param id)))

    (op audio ((id String) (q (Std.Http.Query AudioQuery)))
      (returns Std.Http.EncodedBody) (get "api" "audio" (param id)))

    (op thumb ((q (Std.Http.Query ThumbQuery))) (returns Std.Http.EncodedBody) (get "api" "thumb")))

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

    (fn stream (id q)
      (do
        (let t0 (Std.Time.Clock.Service.monotonic_nanos))
        (match (Audio.resolve id (.v (.value q)))
          (res
            (do
              (let dur_ms (/ (/ (- (Std.Time.Clock.Service.monotonic_nanos) t0) 1000) 1000))
              (match (Std.Json.encode
                  (StreamReply
                    .url (.url res)
                    .visitor (.visitor res)
                    .source (.source res)
                    .cookies (.cookies res)))
                (json
                  (Std.Http.EncodedBody.of
                    (~status 200)
                    (~content_type "application/json; charset=utf-8")
                    (~headers
                      [
                        (Std.Http.Header.text "connection" "close")
                        (Std.Http.Header.text
                          "server-timing"
                          (++ "gun_resolve;dur=" (Std.Int.to_string dur_ms)))
                      ])
                    (Std.String.to_bytes json)))
                ((error _)
                  (Std.Http.EncodedBody.of
                    (~status 500)
                    (~content_type "application/json; charset=utf-8")
                    (~headers [(Std.Http.Header.text "connection" "close")])
                    (Std.String.to_bytes "{\"error\":\"encode_failed\"}"))))))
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

    (fn library (filter q)
      (match (Search.search_library q filter)
        (items
          (match (Std.Json.encode items)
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
            (Std.String.to_bytes "{\"error\":\"library_failed\"}")))))

    (fn browse (kind id)
      (match (Search.browse kind id)
        (page
          (match (Std.Json.encode page)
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
            (Std.String.to_bytes "{\"error\":\"browse_failed\"}")))))

    (fn audio (id q)
      (do
        (let range
          (match (Std.Http.RequestHeaders.Service.get_text "range")
            ((Std.Option.Some h) (Audio.parse_range h))
            (Std.Option.None Std.Option.None)))
        (Audio.proxy (.u (.value q)) range)))

    (fn thumb (q) (Audio.thumb_url (.u (.value q)))))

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
          (Std.Array.empty))))

    (type FilteredSearchBody (record (.context SearchContext) (.query String) (.params String)))
    (type BrowseBody (record (.context SearchContext) (.browseId String)))

    (fn flex_text ((item Std.Wire.Value) (idx Int)) (returns String)
      (match (Std.Wire.Value.get item "flexColumns")
        ((Std.Option.Some (Std.Wire.Value.Array cols))
          (if (> (Std.Array.len cols) idx) (column_text (Std.Array.at cols idx)) ""))
        (_ "")))

    (fn thumb_or_default ((thumb String) (id String)) (returns String)
      (if (== thumb "") (++ (++ "https://i.ytimg.com/vi/" id) "/mqdefault.jpg") thumb))

    (fn split_parts ((s String)) (returns (Std.Array String)) (Std.String.split s (~on " • ")))

    (fn part_or ((arr (Std.Array String)) (i Int)) (returns String)
      (if (> (Std.Array.len arr) i) (Std.Array.at arr i) ""))

    (fn drop_first ((arr (Std.Array String))) (returns String)
      (do
        (let (mut out) (type (Std.Array String)) (Std.Array.empty))
        (let (mut i) 1)
        (while (< i (Std.Array.len arr))
          (do (set out (Std.Array.push out (Std.Array.at arr i))) (set i (+ i 1))))
        (Std.String.join out (~sep " • "))))

    (fn filter_params ((filter String)) (returns String)
      (if (== filter "artists")
        "EgWKAQIgAWoMEA4QChADEAQQCRAF"
        (if (== filter "albums")
          "EgWKAQIYAWoMEA4QChADEAQQCRAF"
          (if (== filter "playlists")
            "EgWKAQIoAWoMEA4QChADEAQQCRAF"
            "EgWKAQIIAWoMEA4QChADEAQQCRAF"))))

    (fn search_context () (returns SearchContext)
      (SearchContext
        .client (SearchClient
          .clientName "WEB_REMIX"
          .clientVersion "1.20241125.01.00"
          .hl "pt-BR"
          .gl "BR")))

    (fn first_shelf_items ((root Std.Wire.Value)) (returns (Std.Array Std.Wire.Value))
      (match (dig root ["contents" "tabbedSearchResultsRenderer" "tabs"])
        ((Std.Option.Some (Std.Wire.Value.Array tabs))
          (if (== (Std.Array.len tabs) 0)
            (Std.Array.empty)
            (match (dig
                (Std.Array.at tabs 0)
                ["tabRenderer" "content" "sectionListRenderer" "contents"])
              ((Std.Option.Some (Std.Wire.Value.Array sections))
                (do
                  (let (mut out) (type (Std.Array Std.Wire.Value)) (Std.Array.empty))
                  (for (section sections)
                    (match (Std.Wire.Value.get section "musicShelfRenderer")
                      ((Std.Option.Some shelf)
                        (match (Std.Wire.Value.get shelf "contents")
                          ((Std.Option.Some (Std.Wire.Value.Array items))
                            (set out (Std.Array.append out items)))
                          (_ ())))
                      (_ ())))
                  out))
              (_ (Std.Array.empty)))))
        (_ (Std.Array.empty))))

    (fn fixed_text ((item Std.Wire.Value) (idx Int)) (returns String)
      (match (Std.Wire.Value.get item "fixedColumns")
        ((Std.Option.Some (Std.Wire.Value.Array cols))
          (if (> (Std.Array.len cols) idx)
            (match (Std.Wire.Value.get
                (Std.Array.at cols idx)
                "musicResponsiveListItemFixedColumnRenderer")
              ((Std.Option.Some inner)
                (match (Std.Wire.Value.get inner "text")
                  ((Std.Option.Some t) (runs_text t))
                  (_ "")))
              (_ ""))
            ""))
        (_ "")))

    (fn thumbnail_url ((node Std.Wire.Value)) (returns String)
      (match (dig node ["thumbnail" "musicThumbnailRenderer" "thumbnail" "thumbnails"])
        ((Std.Option.Some (Std.Wire.Value.Array arr))
          (if (== (Std.Array.len arr) 0)
            ""
            (match (string_field (Std.Array.at arr 0) "url")
              ((Std.Option.Some u) u)
              (_ ""))))
        (_
          (match (dig node ["thumbnail" "thumbnails"])
            ((Std.Option.Some (Std.Wire.Value.Array arr))
              (if (== (Std.Array.len arr) 0)
                ""
                (match (string_field (Std.Array.at arr 0) "url")
                  ((Std.Option.Some u) u)
                  (_ ""))))
            (_ "")))))

    (fn parse_song_item ((item Std.Wire.Value)) (returns (Std.Option Item))
      (match (nested_string item "playlistItemData" "videoId")
        ((Std.Option.Some id)
          (do
            (let title (flex_text item 0))
            (let ps (split_parts (flex_text item 1)))
            (if (== title "")
              Std.Option.None
              (Std.Option.Some
                (Item
                  .kind "song"
                  .id id
                  .title title
                  .subtitle (part_or ps 0)
                  .detail (part_or ps 1)
                  .duration (part_or ps 2)
                  .thumb (thumb_or_default "" id)
                  .subtype "")))))
        (_ Std.Option.None)))

    (fn parse_collection_item ((item Std.Wire.Value) (filter String)) (returns (Std.Option Item))
      (do
        (let kind (if (== filter "artists") "artist" (if (== filter "albums") "album" "playlist")))
        (let title (flex_text item 0))
        (let full (flex_text item 1))
        (let ps (split_parts full))
        (let subtype (if (== kind "playlist") "Playlist" (part_or ps 0)))
        (let display_sub (if (== kind "playlist") full (drop_first ps)))
        (if (== title "")
          Std.Option.None
          (match (dig item ["navigationEndpoint" "browseEndpoint" "browseId"])
            ((Std.Option.Some (Std.Wire.Value.String id))
              (Std.Option.Some
                (Item
                  .kind kind
                  .id id
                  .title title
                  .subtitle display_sub
                  .detail ""
                  .duration ""
                  .thumb (thumbnail_url item)
                  .subtype subtype)))
            (_ Std.Option.None)))))

    (fn parse_library_raw ((raw String) (filter String)) (returns (Std.Array Item))
      (match (Std.Json.parse raw)
        ((error _) (Std.Array.empty))
        (root
          (do
            (let items (first_shelf_items root))
            (Std.Array.filter_map
              items
              (~f
                (fn (it)
                  (match (Std.Wire.Value.get it "musicResponsiveListItemRenderer")
                    ((Std.Option.Some inner)
                      (if (== filter "songs")
                        (parse_song_item inner)
                        (parse_collection_item inner filter)))
                    (_ Std.Option.None)))))))))

    (fn search_library ((q String) (filter String)) (returns (Std.Array Item))
      (do
        (let url
          (Std.Url.Web.parse "https://music.youtube.com/youtubei/v1/search?prettyPrint=false"))
        (let body
          (Std.Json.encode
            (FilteredSearchBody .context (search_context) .query q .params (filter_params filter))))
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
          (parse_library_raw (Std.Bytes.to_utf8_lossy (.body resp)) filter)
          (Std.Array.empty))))

    (fn tabs_sections ((root Std.Wire.Value)) (returns (Std.Array Std.Wire.Value))
      (match (dig root ["contents" "twoColumnBrowseResultsRenderer" "tabs"])
        ((Std.Option.Some (Std.Wire.Value.Array tabs))
          (if (== (Std.Array.len tabs) 0)
            (Std.Array.empty)
            (match (dig
                (Std.Array.at tabs 0)
                ["tabRenderer" "content" "sectionListRenderer" "contents"])
              ((Std.Option.Some (Std.Wire.Value.Array secs)) secs)
              (_ (Std.Array.empty)))))
        (_
          (match (dig root ["contents" "singleColumnBrowseResultsRenderer" "tabs"])
            ((Std.Option.Some (Std.Wire.Value.Array tabs))
              (if (== (Std.Array.len tabs) 0)
                (Std.Array.empty)
                (match (dig
                    (Std.Array.at tabs 0)
                    ["tabRenderer" "content" "sectionListRenderer" "contents"])
                  ((Std.Option.Some (Std.Wire.Value.Array secs)) secs)
                  (_ (Std.Array.empty)))))
            (_ (Std.Array.empty))))))

    (fn secondary_sections ((root Std.Wire.Value)) (returns (Std.Array Std.Wire.Value))
      (match (dig
          root
          ["contents" "twoColumnBrowseResultsRenderer" "secondaryContents" "sectionListRenderer"
            "contents"])
        ((Std.Option.Some (Std.Wire.Value.Array secs)) secs)
        (_ (Std.Array.empty))))

    (fn header_of ((root Std.Wire.Value)) (returns (Std.Option Std.Wire.Value))
      (match (dig root ["header" "musicImmersiveHeaderRenderer"])
        ((Std.Option.Some h) (Std.Option.Some h))
        (_
          (do
            (let secs (tabs_sections root))
            (let (mut found) (type (Std.Option Std.Wire.Value)) Std.Option.None)
            (let (mut i) 0)
            (while (&&
                (< i (Std.Array.len secs))
                (match found
                  ((Std.Option.Some _) false)
                  (_ true)))
              (do
                (match (Std.Wire.Value.get (Std.Array.at secs i) "musicResponsiveHeaderRenderer")
                  ((Std.Option.Some h) (set found (Std.Option.Some h)))
                  (_ ()))
                (set i (+ i 1))))
            found))))

    (fn header_text ((header Std.Wire.Value) (key String)) (returns String)
      (match (Std.Wire.Value.get header key)
        ((Std.Option.Some node) (runs_text node))
        (_ "")))

    (fn parse_browse_track ((item Std.Wire.Value) (kind String) (album_artist String))
      (returns (Std.Option Track))
      (match (nested_string item "playlistItemData" "videoId")
        ((Std.Option.Some id)
          (do
            (let title (flex_text item 0))
            (let col1 (flex_text item 1))
            (let col3 (flex_text item 3))
            (let dur (fixed_text item 0))
            (let artist (if (== kind "playlist") col1 (if (== col1 "") album_artist col1)))
            (let sub (if (== kind "artist") (if (== col3 "") dur col3) dur))
            (if (== title "")
              Std.Option.None
              (Std.Option.Some (Track .id id .title title .artist artist .subtitle sub)))))
        (_ Std.Option.None)))

    (fn collect_browse_tracks
      ((sections (Std.Array Std.Wire.Value)) (kind String) (album_artist String))
      (returns (Std.Array Track))
      (do
        (let (mut out) (type (Std.Array Track)) (Std.Array.empty))
        (for (section sections)
          (do
            (match (Std.Wire.Value.get section "musicShelfRenderer")
              ((Std.Option.Some shelf)
                (match (Std.Wire.Value.get shelf "contents")
                  ((Std.Option.Some (Std.Wire.Value.Array items))
                    (for (item items)
                      (match (Std.Wire.Value.get item "musicResponsiveListItemRenderer")
                        ((Std.Option.Some inner)
                          (match (parse_browse_track inner kind album_artist)
                            ((Std.Option.Some t) (set out (Std.Array.push out t)))
                            (_ ())))
                        (_ ()))))
                  (_ ())))
              (_ ()))
            (match (Std.Wire.Value.get section "musicPlaylistShelfRenderer")
              ((Std.Option.Some shelf)
                (match (Std.Wire.Value.get shelf "contents")
                  ((Std.Option.Some (Std.Wire.Value.Array items))
                    (for (item items)
                      (match (Std.Wire.Value.get item "musicResponsiveListItemRenderer")
                        ((Std.Option.Some inner)
                          (match (parse_browse_track inner kind album_artist)
                            ((Std.Option.Some t) (set out (Std.Array.push out t)))
                            (_ ())))
                        (_ ()))))
                  (_ ())))
              (_ ()))))
        out))

    (fn no_tracks () (returns (Std.Array Track)) (Std.Array.empty))

    (fn parse_browse_raw ((raw String) (kind String) (id String)) (returns BrowsePage)
      (match (Std.Json.parse raw)
        ((error _)
          (BrowsePage
            .kind kind
            .id id
            .title ""
            .subtitle ""
            .thumb ""
            .description ""
            .meta ""
            .tracks (no_tracks)
            .sections (no_sections)))
        (root
          (do
            (let (mut title_s) "")
            (let (mut subtitle_s) "")
            (let (mut thumb_s) "")
            (let (mut album_artist) "")
            (let (mut meta_s) "")
            (let (mut desc_s) "")
            (let sections_raw (tabs_sections root))
            (match (header_of root)
              ((Std.Option.Some header)
                (do
                  (set title_s (header_text header "title"))
                  (let hsub (header_text header "subtitle"))
                  (let strap (header_text header "straplineTextOne"))
                  (let second (header_text header "secondSubtitle"))
                  (let monthly
                    (match (Std.Wire.Value.get header "monthlyListenerCount")
                      ((Std.Option.Some n) (runs_text n))
                      (_ "")))
                  (set thumb_s (thumbnail_url header))
                  (set album_artist strap)
                  (set meta_s (if (== kind "artist") monthly ""))
                  (set subtitle_s
                    (if (== kind "artist")
                      (if (== monthly "") "Artista" (++ "Artista • " monthly))
                      (do
                        (let (mut ps) (type (Std.Array String)) (Std.Array.empty))
                        (if (!= hsub "") (set ps (Std.Array.push ps hsub)) ())
                        (if (!= strap "") (set ps (Std.Array.push ps strap)) ())
                        (if (!= second "") (set ps (Std.Array.push ps second)) ())
                        (Std.String.join ps (~sep " • ")))))))
              (_ ()))
            (match (find_description_shelf sections_raw)
              ((Std.Option.Some ds)
                (do
                  (let dtext
                    (match (Std.Wire.Value.get ds "description")
                      ((Std.Option.Some dn) (runs_text dn))
                      (_ "")))
                  (set desc_s (if (== kind "artist") dtext ""))))
              (_ ()))
            (let sections (if (== kind "artist") (tabs_sections root) (secondary_sections root)))
            (let tracks (collect_browse_tracks sections kind album_artist))
            (let extra (if (== kind "artist") (artist_sections root sections_raw id) (no_sections)))
            (BrowsePage
              .kind kind
              .id id
              .title title_s
              .subtitle subtitle_s
              .thumb thumb_s
              .description desc_s
              .meta meta_s
              .tracks tracks
              .sections extra)))))

    (fn browse ((kind String) (id String)) (returns BrowsePage)
      (do
        (let url
          (Std.Url.Web.parse "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false"))
        (let body (Std.Json.encode (BrowseBody .context (search_context) .browseId id)))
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
          (parse_browse_raw (Std.Bytes.to_utf8_lossy (.body resp)) kind id)
          (parse_browse_raw "" kind id))))

    (type BrowseParamsBody (record (.context SearchContext) (.browseId String) (.params String)))

    (fn thumb_from_thumbnails ((node Std.Wire.Value)) (returns String)
      (match (Std.Wire.Value.get node "thumbnails")
        ((Std.Option.Some (Std.Wire.Value.Array arr))
          (if (== (Std.Array.len arr) 0)
            ""
            (match (string_field (Std.Array.at arr 0) "url")
              ((Std.Option.Some u) u)
              (_ ""))))
        (_ "")))

    (fn two_row_thumb ((item Std.Wire.Value)) (returns String)
      (match (dig item ["thumbnailRenderer" "musicThumbnailRenderer" "thumbnail"])
        ((Std.Option.Some th) (thumb_from_thumbnails th))
        (_ "")))

    (fn list_item_thumb ((item Std.Wire.Value) (id String)) (returns String)
      (match (dig item ["thumbnail" "musicThumbnailRenderer" "thumbnail"])
        ((Std.Option.Some th)
          (do (let u (thumb_from_thumbnails th)) (if (== u "") (thumb_or_default "" id) u)))
        (_ (thumb_or_default "" id))))

    (fn plural_kind ((k String)) (returns String)
      (if (== k "album")
        "albums"
        (if (== k "song")
          "songs"
          (if (== k "artist") "artists" (if (== k "playlist") "playlists" k)))))

    (fn no_sections () (returns (Std.Array BrowseSection)) (Std.Array.empty))

    (fn find_description_shelf ((sections (Std.Array Std.Wire.Value)))
      (returns (Std.Option Std.Wire.Value))
      (do
        (let (mut found) (type (Std.Option Std.Wire.Value)) Std.Option.None)
        (for (section sections)
          (match found
            ((Std.Option.Some _) ())
            (_
              (match (Std.Wire.Value.get section "musicDescriptionShelfRenderer")
                ((Std.Option.Some d) (set found (Std.Option.Some d)))
                (_ ())))))
        found))

    (fn shelf_playlist_id ((sections (Std.Array Std.Wire.Value))) (returns (Std.Option String))
      (do
        (let (mut found) (type (Std.Option String)) Std.Option.None)
        (for (section sections)
          (match found
            ((Std.Option.Some _) ())
            (_
              (match (dig
                  section
                  ["musicShelfRenderer" "bottomEndpoint" "browseEndpoint" "browseId"])
                ((Std.Option.Some (Std.Wire.Value.String id)) (set found (Std.Option.Some id)))
                (_ ())))))
        found))

    (fn parse_top_song_item ((item Std.Wire.Value)) (returns (Std.Option Item))
      (match (nested_string item "playlistItemData" "videoId")
        ((Std.Option.Some id)
          (do
            (let title (flex_text item 0))
            (if (== title "")
              Std.Option.None
              (Std.Option.Some
                (Item
                  .kind "song"
                  .id id
                  .title title
                  .subtitle (flex_text item 1)
                  .detail (flex_text item 3)
                  .duration (fixed_text item 0)
                  .thumb (list_item_thumb item id)
                  .subtype "")))))
        (_ Std.Option.None)))

    (fn parse_two_row_item ((item Std.Wire.Value) (default_kind String)) (returns (Std.Option Item))
      (do
        (let title
          (match (Std.Wire.Value.get item "title")
            ((Std.Option.Some n) (runs_text n))
            (_ "")))
        (let subtitle
          (match (Std.Wire.Value.get item "subtitle")
            ((Std.Option.Some n) (runs_text n))
            (_ "")))
        (let thumb (two_row_thumb item))
        (if (== title "")
          Std.Option.None
          (match (dig item ["navigationEndpoint" "watchEndpoint" "videoId"])
            ((Std.Option.Some (Std.Wire.Value.String vid))
              (Std.Option.Some
                (Item
                  .kind "song"
                  .id vid
                  .title title
                  .subtitle subtitle
                  .detail ""
                  .duration ""
                  .thumb thumb
                  .subtype "")))
            (_
              (match (dig item ["navigationEndpoint" "browseEndpoint" "browseId"])
                ((Std.Option.Some (Std.Wire.Value.String bid))
                  (do
                    (let ptype
                      (match (dig
                          item
                          ["navigationEndpoint" "browseEndpoint"
                            "browseEndpointContextSupportedConfigs"
                            "browseEndpointContextMusicConfig" "pageType"])
                        ((Std.Option.Some (Std.Wire.Value.String s)) s)
                        (_ "")))
                    (let kind
                      (if (== ptype "MUSIC_PAGE_TYPE_ALBUM")
                        "album"
                        (if (== ptype "MUSIC_PAGE_TYPE_ARTIST")
                          "artist"
                          (if (== ptype "MUSIC_PAGE_TYPE_PLAYLIST") "playlist" default_kind))))
                    (let subtype
                      (if (== kind "album")
                        (do
                          (let parts (split_parts subtitle))
                          (let first (part_or parts 0))
                          (if (== first "EP") "EP" (if (== first "Single") "Single" "Álbum")))
                        (if (== kind "artist") "Artista" (if (== kind "playlist") "Playlist" ""))))
                    (Std.Option.Some
                      (Item
                        .kind kind
                        .id bid
                        .title title
                        .subtitle subtitle
                        .detail ""
                        .duration ""
                        .thumb thumb
                        .subtype subtype))))
                (_ Std.Option.None)))))))

    (fn parse_carousel_section ((section Std.Wire.Value)) (returns (Std.Option BrowseSection))
      (match (Std.Wire.Value.get section "musicCarouselShelfRenderer")
        ((Std.Option.Some carousel)
          (do
            (let title
              (match (dig carousel ["header" "musicCarouselShelfBasicHeaderRenderer" "title"])
                ((Std.Option.Some t) (runs_text t))
                (_ "")))
            (let (mut items) (type (Std.Array Item)) (Std.Array.empty))
            (let (mut k) "")
            (match (Std.Wire.Value.get carousel "contents")
              ((Std.Option.Some (Std.Wire.Value.Array arr))
                (for (item arr)
                  (match (Std.Wire.Value.get item "musicTwoRowItemRenderer")
                    ((Std.Option.Some inner)
                      (match (parse_two_row_item inner "")
                        ((Std.Option.Some it)
                          (do
                            (if (== k "") (set k (.kind it)) ())
                            (set items (Std.Array.push items it))))
                        (_ ())))
                    (_ ()))))
              (_ ()))
            (if (|| (== (Std.Array.len items) 0) (== k ""))
              Std.Option.None
              (Std.Option.Some (BrowseSection .title title .kind (plural_kind k) .items items)))))
        (_ Std.Option.None)))

    (fn shelf_song_items ((sections (Std.Array Std.Wire.Value))) (returns (Std.Array Item))
      (do
        (let (mut out) (type (Std.Array Item)) (Std.Array.empty))
        (for (section sections)
          (match (Std.Wire.Value.get section "musicShelfRenderer")
            ((Std.Option.Some shelf)
              (match (Std.Wire.Value.get shelf "contents")
                ((Std.Option.Some (Std.Wire.Value.Array items))
                  (for (item items)
                    (match (Std.Wire.Value.get item "musicResponsiveListItemRenderer")
                      ((Std.Option.Some inner)
                        (match (parse_top_song_item inner)
                          ((Std.Option.Some it) (set out (Std.Array.push out it)))
                          (_ ())))
                      (_ ()))))
                (_ ())))
            (_ ())))
        out))

    (fn fetch_browse_raw ((browse_id String) (params String)) (returns String)
      (do
        (let url
          (Std.Url.Web.parse "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false"))
        (let body
          (Std.Json.encode
            (BrowseParamsBody .context (search_context) .browseId browse_id .params params)))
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
        (if (== (.status resp) 200) (Std.Bytes.to_utf8_lossy (.body resp)) "")))

    (fn fetch_top_songs_items ((playlist_id String)) (returns (Std.Array Item))
      (match (Std.Json.parse (fetch_browse_raw playlist_id ""))
        ((error _) (Std.Array.empty))
        (root
          (do
            (let (mut out) (type (Std.Array Item)) (Std.Array.empty))
            (match (dig
                root
                ["contents" "twoColumnBrowseResultsRenderer" "secondaryContents"
                  "sectionListRenderer" "contents"])
              ((Std.Option.Some (Std.Wire.Value.Array secs))
                (for (section secs)
                  (do
                    (match (Std.Wire.Value.get section "musicPlaylistShelfRenderer")
                      ((Std.Option.Some shelf)
                        (match (Std.Wire.Value.get shelf "contents")
                          ((Std.Option.Some (Std.Wire.Value.Array items))
                            (for (item items)
                              (match (Std.Wire.Value.get item "musicResponsiveListItemRenderer")
                                ((Std.Option.Some inner)
                                  (match (parse_top_song_item inner)
                                    ((Std.Option.Some it) (set out (Std.Array.push out it)))
                                    (_ ())))
                                (_ ()))))
                          (_ ())))
                      (_ ()))
                    (match (Std.Wire.Value.get section "musicShelfRenderer")
                      ((Std.Option.Some shelf)
                        (match (Std.Wire.Value.get shelf "contents")
                          ((Std.Option.Some (Std.Wire.Value.Array items))
                            (for (item items)
                              (match (Std.Wire.Value.get item "musicResponsiveListItemRenderer")
                                ((Std.Option.Some inner)
                                  (match (parse_top_song_item inner)
                                    ((Std.Option.Some it) (set out (Std.Array.push out it)))
                                    (_ ())))
                                (_ ()))))
                          (_ ())))
                      (_ ())))))
              (_ ()))
            out))))

    (fn parse_discography_raw ((raw String) (default_kind String)) (returns (Std.Array Item))
      (match (Std.Json.parse raw)
        ((error _) (Std.Array.empty))
        (root
          (do
            (let (mut out) (type (Std.Array Item)) (Std.Array.empty))
            (let sections
              (match (dig root ["contents" "singleColumnBrowseResultsRenderer" "tabs"])
                ((Std.Option.Some (Std.Wire.Value.Array tabs))
                  (if (== (Std.Array.len tabs) 0)
                    (Std.Array.empty)
                    (match (dig
                        (Std.Array.at tabs 0)
                        ["tabRenderer" "content" "sectionListRenderer" "contents"])
                      ((Std.Option.Some (Std.Wire.Value.Array secs)) secs)
                      (_ (Std.Array.empty)))))
                (_ (Std.Array.empty))))
            (for (section sections)
              (do
                (match (Std.Wire.Value.get section "gridRenderer")
                  ((Std.Option.Some grid)
                    (match (Std.Wire.Value.get grid "items")
                      ((Std.Option.Some (Std.Wire.Value.Array items))
                        (for (item items)
                          (match (Std.Wire.Value.get item "musicTwoRowItemRenderer")
                            ((Std.Option.Some inner)
                              (match (parse_two_row_item inner default_kind)
                                ((Std.Option.Some it) (set out (Std.Array.push out it)))
                                (_ ())))
                            (_ ()))))
                      (_ ())))
                  (_ ()))
                (match (Std.Wire.Value.get section "musicShelfRenderer")
                  ((Std.Option.Some shelf)
                    (match (Std.Wire.Value.get shelf "contents")
                      ((Std.Option.Some (Std.Wire.Value.Array items))
                        (for (item items)
                          (match (Std.Wire.Value.get item "musicTwoRowItemRenderer")
                            ((Std.Option.Some inner)
                              (match (parse_two_row_item inner default_kind)
                                ((Std.Option.Some it) (set out (Std.Array.push out it)))
                                (_ ())))
                            (_ ()))))
                      (_ ())))
                  (_ ()))))
            out))))

    (fn artist_sections
      ((root Std.Wire.Value) (sections (Std.Array Std.Wire.Value)) (artist_id String))
      (returns (Std.Array BrowseSection))
      (do
        (let (mut out) (type (Std.Array BrowseSection)) (Std.Array.empty))
        (let top_items
          (match (shelf_playlist_id sections)
            ((Std.Option.Some pid)
              (do
                (let fetched (fetch_top_songs_items pid))
                (if (> (Std.Array.len fetched) 0) fetched (shelf_song_items sections))))
            (_ (shelf_song_items sections))))
        (if (> (Std.Array.len top_items) 0)
          (set out
            (Std.Array.push
              out
              (BrowseSection .title "Top músicas" .kind "songs" .items top_items)))
          ())
        (let alb_items
          (parse_discography_raw
            (fetch_browse_raw (++ "MPAD" artist_id) "ggMIegYIARoCAQI%3D")
            "album"))
        (let single_items
          (parse_discography_raw
            (fetch_browse_raw (++ "MPAD" artist_id) "ggMIegYIAhoCAQI%3D")
            "album"))
        (if (> (Std.Array.len alb_items) 0)
          (set out
            (Std.Array.push out (BrowseSection .title "Álbuns" .kind "albums" .items alb_items)))
          ())
        (if (> (Std.Array.len single_items) 0)
          (set out
            (Std.Array.push
              out
              (BrowseSection .title "Singles e EPs" .kind "albums" .items single_items)))
          ())
        (let has_disc (|| (> (Std.Array.len alb_items) 0) (> (Std.Array.len single_items) 0)))
        (for (section sections)
          (match (parse_carousel_section section)
            ((Std.Option.Some bs)
              (if (&& has_disc (== (.kind bs) "albums")) () (set out (Std.Array.push out bs))))
            (_ ())))
        out)))

  (module Page
    (doc "Self-contained gUn web player page: search UI, queue, and YouTube IFrame player.")
    (fn html () (returns String)
      "<!doctype html>\n<html lang=\"pt-BR\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>gUn — DJ Console</title>\n<link rel=\"icon\" type=\"image/png\" href=\"/icon.png\">\n<link rel=\"apple-touch-icon\" href=\"/icon.png\">\n<style>\n  :root {\n    color-scheme: dark;\n    --bg: #030303;\n    --panel: #0b0b0c;\n    --panel-2: #161618;\n    --line: rgba(255, 255, 255, 0.10);\n    --line-2: rgba(255, 255, 255, 0.18);\n    --fg: #f5f5f5;\n    --muted: #a3a3a8;\n    --dim: #6e6e74;\n    --accent: #e52d3b;\n    --accent-2: #ff5c68;\n    --accent-b: #c7c7cc;\n    --accent-b2: #e5e5ea;\n    --gold: #d4a74b;\n    --ok: #e52d3b;\n    --danger: #ff4f5e;\n    --radius: 12px;\n  }\n  * { box-sizing: border-box; }\n  html, body { margin: 0; height: 100%; }\n  body {\n    background: var(--bg);\n    color: var(--fg);\n    font: 13.5px/1.42 Roboto, \"Segoe UI\", system-ui, -apple-system, sans-serif;\n    min-height: 100vh;\n    overflow: hidden;\n  }\n  button { font: inherit; color: inherit; cursor: pointer; }\n  input { font: inherit; }\n\n  #app {\n    position: relative; width: 100%; max-width: none; height: 100vh;\n    margin: 0; padding: 0;\n    display: grid; grid-template-rows: 62px minmax(0, 1fr);\n    overflow: hidden;\n  }\n\n  /* ---------- top bar (YTM: hamburger left, gUn logo centered, search/actions right) ---------- */\n  .topbar {\n    display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; gap: 16px;\n    height: 62px; margin: 0; padding: 0 18px;\n    background: #050505; border-bottom: 1px solid var(--line);\n  }\n  .top-left { display: flex; align-items: center; }\n  .menu-btn {\n    width: 40px; height: 40px; border-radius: 50%; border: 0; background: transparent;\n    color: var(--fg); display: grid; place-items: center; padding: 0;\n  }\n  .menu-btn:hover { background: rgba(255, 255, 255, 0.08); }\n  .menu-btn svg { width: 22px; height: 22px; fill: currentColor; }\n  .brand { display: flex; align-items: center; justify-content: center; gap: 10px; flex: none; }\n  .brand-gun { height: 42px; width: auto; display: block; object-fit: contain; }\n  .brand-wm { height: 30px; width: auto; display: block; object-fit: contain; }\n  .top-right { display: flex; align-items: center; justify-content: flex-end; gap: 10px; min-width: 0; }\n  .search { display: flex; gap: 6px; flex: 1; max-width: 380px; min-width: 180px; }\n  #q {\n    flex: 1; padding: 8px 13px; border-radius: 8px; border: 1px solid var(--line);\n    background: #141416; color: var(--fg); font-size: 13px; outline: none; min-width: 0;\n  }\n  #q:focus { border-color: var(--accent); box-shadow: 0 0 0 2px rgba(229, 45, 59, 0.22); }\n  .btn {\n    border: 1px solid var(--line); background: var(--panel-2); border-radius: 8px;\n    padding: 7px 13px; font-size: 12.5px; font-weight: 600;\n  }\n  .btn:hover { border-color: var(--accent); }\n  .top-status {\n    font-size: 11px; color: var(--muted);\n    padding: 6px 10px; border: 1px solid var(--line); border-radius: 999px;\n    background: #111113; max-width: 220px;\n    white-space: nowrap; overflow: hidden; text-overflow: ellipsis;\n  }\n  @media (max-width: 1080px) {\n    .topbar { grid-template-columns: auto 1fr; }\n    .brand { justify-self: start; }\n    .top-right { grid-column: 1 / -1; justify-content: stretch; }\n    .topbar { height: auto; padding: 10px 18px; }\n    .search { max-width: none; }\n    .top-status { display: none; }\n  }\n\n  /* ---------- layout (YTM: console left/full-bleed, library docked right) ---------- */\n  .workspace {\n    display: grid; grid-template-columns: minmax(0, 1fr) 420px;\n    grid-template-areas: \"console library\";\n    height: 100%; min-height: 0; gap: 0; align-items: stretch;\n  }\n  .workspace.lib-collapsed { grid-template-columns: minmax(0, 1fr); grid-template-areas: \"console\"; }\n  .workspace.lib-collapsed .library { display: none; }\n  @media (min-width: 2100px) {\n    .workspace { grid-template-columns: minmax(0, 1fr) 480px; }\n  }\n  @media (max-width: 1240px) {\n    body { overflow: auto; }\n    #app { height: auto; min-height: 100vh; overflow: visible; grid-template-rows: auto 1fr; }\n    .workspace { grid-template-columns: 1fr; grid-template-areas: \"library\" \"console\"; height: auto; }\n    .library { max-height: 520px; border-left: 0; border-bottom: 1px solid var(--line); }\n    .library #results { max-height: 380px; flex: none; }\n  }\n\n  /* ---------- library (docked right panel, YTM style) ---------- */\n  .library {\n    grid-area: library;\n    background: #050505;\n    border-left: 1px solid var(--line);\n    border-radius: 0;\n    padding: 14px 16px 12px;\n    height: 100%; max-height: none;\n    display: flex; flex-direction: column; min-height: 0;\n  }\n  .panel-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; margin-bottom: 11px; }\n  .panel-title-wrap { display: flex; flex-direction: column; gap: 2px; }\n  .panel-head h2 { margin: 0; font-size: 12px; letter-spacing: 0.18em; text-transform: uppercase; color: var(--fg); }\n  .panel-sub { font-size: 9.5px; color: var(--dim); letter-spacing: 0.1em; text-transform: uppercase; }\n  #result-count { font-size: 10.5px; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 3px 8px; white-space: nowrap; }\n  #results { list-style: none; margin: 0; padding: 0 2px 2px 0; display: flex; flex-direction: column; gap: 5px; flex: 1; min-height: 120px; overflow: auto; scrollbar-width: thin; }\n  #results.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(116px, 1fr)); gap: 10px; align-content: start; }\n  .result {\n    display: grid; grid-template-columns: 50px minmax(0, 1fr) auto; gap: 10px; align-items: center;\n    padding: 6px; border-radius: 12px; border: 1px solid transparent; cursor: default;\n  }\n  .result:hover { background: var(--panel-2); border-color: var(--line); }\n  .result img { width: 50px; height: 50px; border-radius: 9px; object-fit: cover; background: #000; }\n  .result.has-index { grid-template-columns: 22px 50px minmax(0, 1fr) auto; }\n  .r-index { font-size: 10px; color: var(--dim); text-align: right; font-variant-numeric: tabular-nums; }\n  .result .meta { min-width: 0; }\n  .result .r-title { font-weight: 650; font-size: 13.5px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .result .r-sub { font-size: 11.5px; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 1px; }\n  .result .r-load { display: flex; gap: 4px; align-items: center; }\n  .load-btn {\n    width: 26px; height: 26px; border-radius: 8px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); font-size: 11px; font-weight: 800; display: grid; place-items: center;\n  }\n  .load-btn.a { color: var(--accent-2); }\n  .load-btn.b { color: var(--accent-b2); }\n  .load-btn.a:hover { border-color: var(--accent); background: rgba(229, 45, 59, 0.22); }\n  .load-btn.b:hover { border-color: var(--accent-b); background: rgba(199, 199, 204, 0.16); }\n  .result.ready .r-title::after { content: \" ●\"; color: var(--accent); font-size: 9px; vertical-align: middle; }\n  .library-hint { margin-top: 9px; font-size: 10.5px; color: var(--dim); line-height: 1.4; flex: none; }\n  .lib-tabs { display: flex; flex-wrap: wrap; gap: 4px; margin-bottom: 10px; flex: none; }\n  .lib-tab {\n    border: 1px solid var(--line); background: #141416; color: var(--muted);\n    font-size: 10.5px; font-weight: 600; letter-spacing: 0.02em; padding: 5px 10px; border-radius: 7px;\n  }\n  .lib-tab:hover { border-color: var(--line-2); color: var(--fg); }\n  .lib-tab.active {\n    background: #f5f5f5; color: #050505; border-color: transparent;\n  }\n  .result.kind-artist img { border-radius: 50%; }\n  .result.clickable { cursor: pointer; }\n\n  /* collection cards */\n  .result.card {\n    display: flex; flex-direction: column; align-items: stretch; gap: 6px;\n    padding: 8px; border-radius: 14px; border: 1px solid rgba(255,255,255,.07);\n    background: rgba(0, 0, 0, 0.22); cursor: pointer; min-width: 0;\n    transition: transform .12s ease, border-color .12s ease, background .12s ease;\n  }\n  .result.card:hover { background: #1e1e22; border-color: rgba(229, 45, 59, 0.5); transform: translateY(-1px); }\n  .result.card > img { width: 100%; height: auto; aspect-ratio: 1 / 1; border-radius: 10px; }\n  .result.card.kind-artist > img { border-radius: 50%; }\n  .result.card .card-body { min-width: 0; display: flex; flex-direction: column; gap: 3px; }\n  .result.card .r-title {\n    font-size: 12px; line-height: 1.25; font-weight: 650; white-space: normal;\n    display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden;\n  }\n  .result.card .r-sub { font-size: 10.5px; line-height: 1.25; margin-top: 0; }\n  .result .r-badge {\n    font-size: 8.5px; font-weight: 800; letter-spacing: 0.08em; padding: 2px 6px; border-radius: 5px;\n    border: 1px solid var(--line); color: var(--muted); white-space: nowrap;\n  }\n  .result .r-badge.album { color: var(--accent-2); border-color: rgba(255, 107, 129, 0.4); }\n  .result .r-badge.ep, .result .r-badge.single { color: var(--accent-b2); border-color: rgba(103, 232, 249, 0.4); }\n  .result.card .r-badge { align-self: flex-start; margin-top: 1px; }\n  .result .r-open { color: var(--dim); font-size: 18px; line-height: 1; padding: 0 2px; }\n  .result.clickable:hover .r-open { color: var(--fg); }\n  .fav-btn {\n    border: 0; background: transparent; color: var(--dim); font-size: 15px; line-height: 1;\n    width: 24px; height: 26px; padding: 0; display: grid; place-items: center;\n  }\n  .fav-btn:hover { color: var(--gold); }\n  .fav-btn.on { color: var(--gold); }\n  .lib-empty { padding: 18px 8px; color: var(--muted); font-size: 12px; text-align: center; line-height: 1.5; list-style: none; }\n\n  /* browse hero + sections */\n  .browse-head {\n    position: relative; overflow: clip; display: flex; flex-direction: column; gap: 8px;\n    padding: 10px; margin-bottom: 10px; flex: none;\n    border: 1px solid var(--line); border-radius: 16px; background: rgba(10, 11, 18, 0.65);\n  }\n  .browse-head.hidden { display: none; }\n  .browse-bg-img {\n    position: absolute; inset: -25%; width: 150%; height: 150%; object-fit: cover;\n    filter: blur(22px) saturate(1.25); opacity: .32; pointer-events: none;\n  }\n  .browse-head::after {\n    content: \"\"; position: absolute; inset: 0; pointer-events: none;\n    background: linear-gradient(180deg, rgba(10, 11, 18, 0.12), rgba(10, 11, 18, 0.88));\n  }\n  .browse-top { position: relative; z-index: 1; display: flex; align-items: center; justify-content: space-between; gap: 8px; }\n  .browse-kind { font-size: 9px; font-weight: 800; letter-spacing: .14em; text-transform: uppercase; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 3px 8px; background: rgba(0,0,0,.25); }\n  .browse-main { position: relative; z-index: 1; display: flex; align-items: center; gap: 12px; }\n  .browse-main img { width: 84px; height: 84px; border-radius: 16px; object-fit: cover; background: #000; flex: none; box-shadow: 0 8px 26px rgba(0, 0, 0, 0.55); }\n  .browse-head.kind-artist .browse-main img { border-radius: 50%; }\n  .browse-meta { min-width: 0; flex: 1; }\n  .browse-title { font-weight: 800; font-size: 20px; line-height: 1.1; letter-spacing: -0.02em; overflow-wrap: anywhere; }\n  .browse-sub { font-size: 11.5px; color: var(--muted); margin-top: 4px; line-height: 1.35; }\n  .browse-chips { display: flex; flex-wrap: wrap; gap: 5px; margin-top: 7px; }\n  .browse-chip { font-size: 9.5px; color: var(--muted); border: 1px solid var(--line); background: rgba(0, 0, 0, 0.28); border-radius: 999px; padding: 2px 7px; }\n  .browse-desc { position: relative; z-index: 1; font-size: 11px; line-height: 1.5; color: #b8bfd4; background: rgba(0, 0, 0, 0.25); border: 1px solid rgba(255,255,255,.05); border-radius: 10px; padding: 8px 10px; max-height: 148px; overflow-y: auto; scrollbar-width: thin; }\n  .browse-desc.clamped { display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; max-height: none; }\n  .browse-desc-toggle { position: relative; z-index: 1; align-self: flex-start; border: 0; background: none; color: var(--accent-b2); font-size: 10px; font-weight: 700; padding: 0 2px; }\n  .back-btn {\n    flex: none; width: 30px; height: 30px; border-radius: 9px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); color: var(--fg); font-size: 15px; display: grid; place-items: center;\n  }\n  .back-btn:hover { border-color: var(--accent); }\n\n  /* browse sections */\n  .browse-section { list-style: none; margin: 0 0 12px; padding: 0; }\n  .browse-section:last-child { margin-bottom: 0; }\n  .sec-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin: 2px 0 8px; }\n  .sec-title-wrap { display: flex; align-items: baseline; gap: 5px; min-width: 0; }\n  .sec-title { font-size: 12px; font-weight: 800; letter-spacing: 0.03em; color: var(--fg); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .sec-count { font-size: 10px; color: var(--dim); white-space: nowrap; }\n  .sec-toggle { border: 1px solid var(--line); background: rgba(0, 0, 0, 0.25); color: var(--muted); font-size: 10px; font-weight: 700; border-radius: 999px; padding: 3px 8px; white-space: nowrap; }\n  .sec-toggle:hover { color: var(--fg); border-color: var(--accent); }\n  .section-list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 5px; }\n  .section-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(112px, 1fr)); gap: 10px; }\n  .deck-fav {\n    border: 0; background: transparent; color: var(--dim); font-size: 18px; line-height: 1;\n    padding: 2px 2px 0 0; flex: none;\n  }\n  .deck-fav:hover { color: var(--gold); }\n  .deck-fav.on { color: var(--gold); }\n  .deck-fav:disabled { opacity: .35; cursor: default; }\n\n  /* ---------- console (full-bleed grid filling 100% height) ---------- */\n  .console {\n    grid-area: console;\n    display: grid;\n    grid-template-columns: minmax(0, 1fr) 276px minmax(0, 1fr);\n    grid-template-rows: minmax(0, 1fr) 196px;\n    gap: 12px; padding: 12px 14px;\n    height: 100%; min-height: 0;\n    align-items: stretch;\n  }\n  @media (min-width: 2100px) {\n    .console {\n      grid-template-columns: minmax(0, 1fr) 316px minmax(0, 1fr);\n      grid-template-rows: minmax(0, 1fr) 224px;\n      gap: 16px; padding: 16px 18px;\n    }\n  }\n  @media (max-width: 1240px) {\n    .console { height: auto; grid-template-rows: auto auto; }\n  }\n  @media (max-width: 980px) {\n    .console { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); }\n    .mixer { grid-column: 1 / -1; order: 3; }\n  }\n  @media (max-width: 640px) { .console { grid-template-columns: 1fr; } }\n\n  .deck {\n    --a: var(--accent); --a2: var(--accent-2); --ag: rgba(229, 45, 59, 0.14);\n    position: relative; border-radius: var(--radius); padding: 14px 16px;\n    background: var(--panel);\n    border: 1px solid var(--line);\n    display: flex; flex-direction: column; height: 100%; min-height: 0;\n    transition: border-color .18s ease;\n  }\n  .deck.deck-b { --a: var(--accent-b); --a2: var(--accent-b2); --ag: rgba(199, 199, 204, 0.10); }\n  .deck::before {\n    content: \"\"; position: absolute; inset: 0 0 auto 0; height: 2px; border-radius: var(--radius) var(--radius) 0 0;\n    background: linear-gradient(90deg, var(--a), transparent 75%); opacity: .85;\n  }\n  .deck.active { border-color: rgba(229, 45, 59, 0.55); }\n  .deck.deck-b.active { border-color: rgba(199, 199, 204, 0.5); }\n  .deck-head { display: flex; align-items: flex-start; gap: 10px; margin-bottom: 12px; }\n  .deck-badge {\n    flex: none; font-size: 10px; font-weight: 800; letter-spacing: 0.12em; padding: 4px 9px;\n    border-radius: 5px; color: #fff; background: var(--a);\n  }\n  .deck.deck-b .deck-badge { color: #08080a; }\n  .track-meta { min-width: 0; flex: 1; }\n  .track-title { font-weight: 700; font-size: 15px; line-height: 1.25; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .track-artist { color: var(--muted); font-size: 12px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 2px; }\n  .deck-state { font-size: 10px; letter-spacing: 0.1em; text-transform: uppercase; color: var(--dim); padding-top: 3px; white-space: nowrap; }\n  .deck.loading .deck-state { color: var(--gold); }\n  .deck.playing .deck-state { color: var(--ok); }\n  .deck.error .deck-state { color: var(--danger); }\n\n  .deck-body { display: flex; gap: 18px; align-items: center; flex: none; }\n  .platter-wrap { flex: none; width: 210px; height: 210px; position: relative; cursor: grab; user-select: none; touch-action: none; }\n  @media (min-width: 2100px) {\n    .platter-wrap { width: 268px; height: 268px; }\n    .platter .cover { width: 132px; height: 132px; margin: -66px 0 0 -66px; }\n    .pad { height: 64px; }\n    .time-big #elapsed-A, .time-big #elapsed-B, #elapsed-A, #elapsed-B { font-size: 32px; }\n  }\n  .platter-wrap.dragging { cursor: grabbing; }\n  .platter {\n    position: absolute; inset: 0; border-radius: 50%;\n    background:\n      repeating-radial-gradient(circle at center, #18181b 0 2px, #09090b 2px 5px);\n    border: 2px solid #2e2e32;\n    box-shadow: inset 0 0 0 10px #08080a;\n    animation: spin 5s linear infinite;\n    animation-play-state: paused;\n  }\n  .platter::after {\n    content: \"\"; position: absolute; top: 8px; left: 50%; width: 3px; height: 14px;\n    margin-left: -1.5px; border-radius: 2px; background: var(--a);\n  }\n  .deck.playing .platter { animation-play-state: running; }\n  .platter-wrap.dragging .platter { animation-play-state: paused; }\n  @keyframes spin { to { transform: rotate(360deg); } }\n  .platter .cover {\n    position: absolute; inset: 50% auto auto 50%; width: 98px; height: 98px; margin: -49px 0 0 -49px;\n    border-radius: 50%; object-fit: cover; background: #050507; border: 2px solid #2e2e32;\n  }\n  .platter .cover.empty { display: none; }\n  .platter .spindle {\n    position: absolute; left: 50%; top: 50%; width: 14px; height: 14px; margin: -7px 0 0 -7px;\n    border-radius: 50%; background: #09090b;\n    border: 2px solid #71717a;\n  }\n  .platter .glow-ring {\n    position: absolute; inset: -4px; border-radius: 50%; border: 2px solid var(--a); opacity: 0.22;\n  }\n  .deck.playing .platter .glow-ring { opacity: 0.85; }\n\n  .deck-controls { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 10px; }\n  .time-row { display: flex; align-items: baseline; gap: 5px; font-variant-numeric: tabular-nums; }\n  #elapsed-A, #elapsed-B, #duration-A, #duration-B { font-size: 24px; font-weight: 750; letter-spacing: -0.02em; }\n  #duration-A, #duration-B { font-size: 14px; color: var(--muted); font-weight: 600; }\n  .time-sep { color: var(--dim); font-size: 13px; }\n  .tempo { display: flex; flex-direction: column; gap: 4px; }\n  .tempo label { font-size: 10px; letter-spacing: 0.14em; color: var(--muted); display: flex; justify-content: space-between; }\n  .tempo label span { color: var(--a2); font-variant-numeric: tabular-nums; letter-spacing: 0; }\n  .tempo input, .seek {\n    -webkit-appearance: none; appearance: none; width: 100%; height: 22px; background: transparent; cursor: pointer;\n  }\n  .tempo input::-webkit-slider-runnable-track, .seek::-webkit-slider-runnable-track {\n    height: 5px; border-radius: 999px; background: linear-gradient(90deg, var(--a), var(--a2));\n    opacity: .85;\n  }\n  .tempo input { --range-bg: #2a2e40; }\n  .tempo input::-webkit-slider-runnable-track { background: #2a2e40; }\n  .tempo input::-webkit-slider-thumb, .seek::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 16px; height: 16px; border-radius: 50%;\n    margin-top: -5.5px; background: #fff; border: 2px solid var(--a); box-shadow: 0 0 10px var(--a);\n  }\n  .seek::-webkit-slider-runnable-track { background: #262a3b; }\n  .transport { display: flex; gap: 8px; align-items: center; margin-top: 2px; }\n  .btn-cue {\n    flex: 1; height: 44px; border-radius: 8px; border: 1px solid var(--line-2);\n    background: var(--panel-2); color: var(--fg); font-weight: 700; letter-spacing: 0.1em; font-size: 12px;\n  }\n  .btn-cue:hover { background: #26262a; border-color: var(--a); }\n  .deck-pfl {\n    flex: none; font-size: 9.5px; font-weight: 700; letter-spacing: 0.08em;\n    padding: 4px 8px; border-radius: 6px; border: 1px solid var(--line);\n    background: #141416; color: var(--muted); margin-top: 1px;\n  }\n  .deck-pfl:hover { color: var(--fg); border-color: var(--accent); }\n  .deck-pfl.active {\n    background: var(--accent); color: #fff; border-color: var(--accent);\n  }\n  .btn-play {\n    width: 64px; height: 44px; border-radius: 8px; border: 0; font-size: 18px; font-weight: 800;\n    color: #fff; background: var(--a);\n    transition: transform .1s ease, filter .15s ease;\n  }\n  .deck.deck-b .btn-play { color: #050505; }\n  .btn-play:hover { filter: brightness(1.08); }\n  .btn-play:active { transform: scale(0.97); }\n  .btn-play.waiting { opacity: .65; cursor: progress; }\n\n  .wave-wrap { position: relative; flex: 1; min-height: 92px; height: auto; margin-top: 12px; border-radius: 8px; overflow: hidden; background: #070708; border: 1px solid var(--line); }\n  .wave { width: 100%; height: 100%; display: block; cursor: pointer; }\n  .seek-row { margin-top: 4px; flex: none; }\n\n  .pads-section { margin-top: 10px; flex: none; }\n  .pads-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 7px; }\n  .pads-tabs { display: flex; gap: 4px; padding: 3px; border-radius: 7px; background: #141416; border: 1px solid var(--line); }\n  .pads-tabs .tab {\n    border: 0; background: transparent; color: var(--muted); font-size: 9.5px; font-weight: 700;\n    letter-spacing: 0.06em; padding: 5px 9px; border-radius: 5px; white-space: nowrap;\n  }\n  .pads-tabs .tab.active { background: var(--a); color: #fff; }\n  .deck.deck-b .pads-tabs .tab.active { color: #050505; }\n  .pads-hint { font-size: 10.5px; color: var(--dim); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .pads { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 7px; }\n  .pad {\n    position: relative; height: 50px; border-radius: 7px; border: 1px solid var(--line);\n    background: #141416;\n    display: flex; flex-direction: column; align-items: flex-start; justify-content: center;\n    padding: 7px 9px; transition: transform .08s ease, border-color .12s ease;\n    user-select: none;\n  }\n  .pad:hover { border-color: var(--a); background: #1c1c20; }\n  .pad .p-label { font-size: 11px; font-weight: 700; letter-spacing: 0.06em; color: var(--muted); }\n  .pad .p-sub { font-size: 10px; color: var(--dim); font-variant-numeric: tabular-nums; margin-top: 1px; }\n  .pad.set { border-color: rgba(229, 45, 59, 0.55); background: rgba(229, 45, 59, 0.12); }\n  .deck.deck-b .pad.set { border-color: rgba(199, 199, 204, 0.55); background: rgba(199, 199, 204, 0.10); }\n  .pad.set .p-label { color: var(--fg); }\n  .pad.active {\n    background: var(--a); border-color: transparent;\n  }\n  .pad.active .p-label, .pad.active .p-sub { color: #fff; }\n  .deck.deck-b .pad.active .p-label, .deck.deck-b .pad.active .p-sub { color: #050505; }\n  .pad:active { transform: scale(0.97); }\n\n  /* ---------- mixer ---------- */\n  .mixer {\n    background: var(--panel);\n    border: 1px solid var(--line); border-radius: var(--radius); padding: 14px 12px;\n    display: flex; flex-direction: column; gap: 12px;\n    height: 100%; min-height: 0; justify-content: space-between;\n  }\n  .mixer-head { display: flex; align-items: center; justify-content: space-between; flex: none; }\n  .mixer-badge { font-size: 10px; font-weight: 800; letter-spacing: 0.18em; color: var(--fg); }\n  .cache-pill { font-size: 10px; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 2px 7px; white-space: nowrap; }\n  .mixer-channels { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 8px; align-items: stretch; flex: 1; min-height: 190px; }\n  .channel { display: flex; flex-direction: column; align-items: center; gap: 7px; height: 100%; min-height: 0; }\n  .ch-label { font-size: 10px; font-weight: 800; letter-spacing: 0.1em; color: var(--muted); flex: none; }\n  .channel-a .ch-label { color: var(--accent); }\n  .channel-b .ch-label { color: var(--accent-b); }\n  .master-block .ch-label { color: var(--fg); }\n  .level {\n    width: 8px; flex: 1; min-height: 70px; max-height: 220px; border-radius: 999px; background: #18181b; border: 1px solid var(--line);\n    display: flex; align-items: flex-end; overflow: hidden;\n  }\n  .level span { display: block; width: 100%; height: 0%; border-radius: 999px; transition: height .08s linear; }\n  .channel-a .level span { background: linear-gradient(0deg, #52525b, #a1a1aa 50%, var(--accent) 85%); }\n  .channel-b .level span { background: linear-gradient(0deg, #52525b, #c7c7cc 70%, var(--accent) 96%); }\n  .master-block .level span { background: linear-gradient(0deg, #52525b, #e5e5e7 65%, var(--accent) 90%); }\n\n  .vslider {\n    -webkit-appearance: none; appearance: none;\n    writing-mode: vertical-lr; direction: rtl;\n    width: 30px; flex: 1.4; min-height: 140px; max-height: 290px; background: transparent; cursor: pointer;\n  }\n  .vslider::-webkit-slider-runnable-track {\n    width: 5px; border-radius: 999px; background: linear-gradient(0deg, #3a3f57, #202333);\n  }\n  .vslider::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 24px; height: 14px; border-radius: 5px;\n    background: linear-gradient(180deg, #f4f5fa, #b8bfd4); border: 1px solid #0b0c13;\n    box-shadow: 0 2px 8px rgba(0,0,0,.6);\n  }\n  .ch-val { font-size: 10px; color: var(--muted); font-variant-numeric: tabular-nums; }\n\n  .xfader-block { display: flex; flex-direction: column; gap: 4px; padding-top: 4px; border-top: 1px solid var(--line); }\n  .xf-labels { display: flex; justify-content: space-between; font-size: 9px; letter-spacing: 0.12em; color: var(--dim); }\n  .xf-labels span:first-child { color: var(--accent-2); font-weight: 800; }\n  .xf-labels span:last-child { color: var(--accent-b2); font-weight: 800; }\n  .xfader {\n    -webkit-appearance: none; appearance: none; width: 100%; height: 26px; background: transparent; cursor: pointer;\n  }\n  .xfader::-webkit-slider-runnable-track {\n    height: 6px; border-radius: 999px;\n    background: linear-gradient(90deg, rgba(229, 45, 59, 0.85), rgba(82, 82, 91, 0.55) 50%, rgba(199, 199, 204, 0.85));\n    border: 1px solid rgba(255,255,255,.08);\n  }\n  .xfader::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 20px; height: 22px; border-radius: 5px; margin-top: -9px;\n    background: #f5f5f5; border: 1px solid #050505;\n  }\n  .mixer-foot { display: flex; flex-direction: column; gap: 3px; font-size: 10px; color: var(--dim); border-top: 1px solid var(--line); padding-top: 8px; line-height: 1.35; }\n  .mixer-foot b { color: var(--muted); font-weight: 600; }\n  .out-block { display: flex; flex-direction: column; gap: 6px; border-top: 1px solid var(--line); padding-top: 8px; }\n  .out-head { display: flex; align-items: center; justify-content: space-between; gap: 6px; }\n  .out-head-actions { display: flex; align-items: center; gap: 4px; }\n  .out-title-wrap { display: flex; align-items: center; gap: 4px; min-width: 0; }\n  .out-title { font-size: 9.5px; font-weight: 800; letter-spacing: 0.16em; color: var(--muted); }\n  .out-help {\n    flex: none; width: 16px; height: 16px; padding: 0; border-radius: 50%;\n    border: 1px solid var(--line); background: transparent; color: var(--muted);\n    font-size: 9px; font-weight: 800; line-height: 1;\n  }\n  .out-help:hover { color: var(--fg); border-color: var(--accent-b); }\n  .out-enable {\n    border: 1px solid var(--line); background: rgba(0, 0, 0, 0.3); color: var(--gold);\n    font-size: 8.5px; font-weight: 800; letter-spacing: 0.08em; border-radius: 999px; padding: 2px 7px; white-space: nowrap;\n  }\n  .out-enable:hover { border-color: var(--gold); }\n  .out-enable.hidden { display: none; }\n  .out-split { color: var(--accent-b2); }\n  .out-split:hover { border-color: var(--accent-b); }\n  .out-split.active { background: var(--accent-b); color: #050505; border-color: transparent; }\n  .out-row { display: grid; grid-template-columns: 38px minmax(0, 1fr); gap: 5px; align-items: center; font-size: 9px; color: var(--dim); }\n  .out-row.out-row-vol { grid-template-columns: 38px minmax(0, 1fr) 24px; }\n  .out-row.out-row-delay { grid-template-columns: 38px minmax(0, 1fr) 40px; }\n  .out-row.out-row-test { grid-template-columns: auto minmax(0, 1fr); gap: 6px; }\n  .out-row select:disabled { opacity: 0.45; cursor: not-allowed; }\n  .out-test { color: var(--accent-b2); }\n  .out-test:hover { border-color: var(--accent-b); }\n  .out-row select {\n    min-width: 0; width: 100%; background: #141416; color: var(--fg); border: 1px solid var(--line);\n    border-radius: 6px; font-size: 9px; padding: 4px 5px; outline: none;\n  }\n  .out-row select:focus { border-color: var(--accent-b); }\n  .out-row input[type=\"range\"] { width: 100%; min-width: 0; accent-color: var(--gold); height: 14px; }\n  .out-val { font-size: 9px; color: var(--muted); font-variant-numeric: tabular-nums; text-align: right; }\n  .out-status { font-size: 9px; color: var(--dim); line-height: 1.3; overflow-wrap: anywhere; }\n  .out-status.warn { color: var(--gold); }\n  .out-status.err { color: var(--danger); }\n  .out-hint { padding: 4px 6px; border-radius: 7px; background: rgba(0, 0, 0, 0.24); border: 1px solid rgba(255,255,255,.05); }\n  .out-hint.warn { border-color: rgba(245, 197, 66, 0.28); background: rgba(245, 197, 66, 0.06); }\n  .out-hint.ok { color: var(--ok); border-color: rgba(52, 211, 153, 0.2); background: rgba(52, 211, 153, 0.05); }\n  .routing-modal { width: min(760px, 100%); }\n  .routing-help { display: flex; flex-direction: column; gap: 10px; font-size: 12px; line-height: 1.5; color: var(--muted); }\n  .routing-help h4 { margin: 0 0 2px; color: var(--fg); font-size: 10.5px; letter-spacing: 0.14em; text-transform: uppercase; }\n  .routing-help p { margin: 0; }\n  .routing-help ul { margin: 0; padding-left: 18px; display: flex; flex-direction: column; gap: 4px; }\n  .routing-help code { color: var(--fg); background: rgba(255,255,255,.06); padding: 1px 4px; border-radius: 4px; }\n  .routing-help .warn-line { color: var(--gold); }\n  .routing-devices { display: flex; flex-wrap: wrap; gap: 4px; margin-top: 4px; }\n  .routing-devices span { border: 1px solid var(--line); border-radius: 999px; padding: 2px 7px; font-size: 10px; color: var(--fg); background: rgba(0,0,0,.22); }\n\n  /* ---------- eq rack ---------- */\n  .eq-rack {\n    grid-column: 1 / -1;\n    display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.5fr) minmax(0, 1fr); gap: 12px;\n    background: var(--panel);\n    border: 1px solid var(--line); border-radius: var(--radius); padding: 12px 14px;\n    height: 100%; min-height: 0; align-items: stretch;\n  }\n  @media (max-width: 980px) { .eq-rack { order: 4; height: auto; } }\n  @media (max-width: 780px) { .eq-rack { grid-template-columns: 1fr; } }\n  .eq-group { border: 1px solid var(--line); border-radius: 9px; padding: 10px 12px; background: #101012; display: flex; flex-direction: column; min-height: 0; }\n  .eq-group-a { border-color: rgba(229, 45, 59, 0.35); }\n  .eq-group-b { border-color: rgba(199, 199, 204, 0.30); }\n  .eq-group-m { border-color: rgba(255, 255, 255, 0.22); }\n  .eq-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; flex: none; }\n  .eq-title { font-size: 10px; font-weight: 800; letter-spacing: 0.14em; color: var(--muted); }\n  .eq-group-a .eq-title { color: var(--accent); }\n  .eq-group-b .eq-title { color: var(--accent-b); }\n  .eq-group-m .eq-title { color: var(--fg); }\n  .eq-reset {\n    border: 1px solid var(--line); background: rgba(0, 0, 0, 0.35); color: var(--dim);\n    font-size: 8.5px; font-weight: 800; letter-spacing: 0.1em; border-radius: 999px; padding: 2px 7px;\n  }\n  .eq-reset:hover { color: var(--fg); border-color: var(--accent); }\n  .eq-bands { display: flex; justify-content: space-around; gap: 4px; flex: 1; min-height: 0; align-items: stretch; }\n  .eq-band { display: flex; flex-direction: column; align-items: center; gap: 4px; flex: 1; min-width: 0; min-height: 0; }\n  .eq-freq { font-size: 9px; font-weight: 700; color: var(--muted); letter-spacing: 0.04em; flex: none; }\n  .eq-val { font-size: 9px; color: var(--dim); font-variant-numeric: tabular-nums; min-width: 28px; text-align: center; flex: none; }\n  .eq-slider-wrap { position: relative; display: flex; justify-content: center; flex: 1; min-height: 60px; }\n  .eq-slider-wrap::before {\n    content: \"\"; position: absolute; left: 50%; top: 50%; width: 14px; height: 1px;\n    background: rgba(255,255,255,.3); transform: translate(-50%, -50%); pointer-events: none;\n  }\n  .eq-slider {\n    -webkit-appearance: none; appearance: none; writing-mode: vertical-lr; direction: rtl;\n    width: 22px; height: 100%; min-height: 60px; background: transparent; cursor: pointer; position: relative; z-index: 1;\n  }\n  .eq-slider::-webkit-slider-runnable-track { width: 4px; border-radius: 999px; background: linear-gradient(0deg, #34384e, #222536); }\n  .eq-slider::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 18px; height: 11px; border-radius: 4px;\n    background: linear-gradient(180deg, #f4f5fa, #b8bfd4); border: 1px solid #0b0c13;\n    box-shadow: 0 2px 6px rgba(0,0,0,.6);\n  }\n  .eq-group-a .eq-slider::-webkit-slider-thumb { background: var(--accent); }\n  .eq-group-b .eq-slider::-webkit-slider-thumb { background: var(--accent-b); }\n  .eq-group-m .eq-slider::-webkit-slider-thumb { background: #f5f5f5; }\n\n  /* ---------- latency proof modal ---------- */\n  .lat-btn {\n    border: 1px solid var(--line); background: #141416;\n    border-radius: 999px; padding: 7px 11px; font-size: 10px; font-weight: 700;\n    letter-spacing: 0.12em; color: var(--muted); white-space: nowrap;\n  }\n  .lat-btn:hover { color: var(--fg); border-color: var(--accent-b); }\n  .modal-backdrop {\n    position: fixed; inset: 0; z-index: 50; padding: 26px;\n    background: rgba(3, 4, 8, 0.72); backdrop-filter: blur(8px);\n    display: flex; align-items: flex-start; justify-content: center; overflow: auto;\n  }\n  .modal-backdrop.hidden { display: none; }\n  .modal {\n    width: min(980px, 100%); background: #101012;\n    border: 1px solid var(--line); border-radius: 18px; padding: 18px;\n    box-shadow: 0 28px 90px rgba(0, 0, 0, 0.6);\n  }\n  .modal-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin-bottom: 10px; }\n  .modal-head h3 { margin: 0; font-size: 15px; letter-spacing: 0.12em; text-transform: uppercase; }\n  .modal-close { border: 1px solid var(--line); background: transparent; border-radius: 999px; width: 30px; height: 30px; color: var(--muted); font-size: 18px; line-height: 1; }\n  .modal-close:hover { color: var(--fg); border-color: var(--accent); }\n  .lat-env { margin: 0 0 12px; color: var(--muted); font-size: 11.5px; line-height: 1.5; word-break: break-word; }\n  .lat-actions { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 10px; }\n  .lat-primary { border-color: var(--accent); color: var(--fg); }\n  .lat-status { margin: 0 0 10px; min-height: 18px; color: var(--gold); font-size: 12px; }\n  .lat-table { width: 100%; border-collapse: collapse; font-size: 11.5px; margin-bottom: 12px; }\n  .lat-table th, .lat-table td { border-bottom: 1px solid rgba(255,255,255,0.07); padding: 6px 7px; text-align: right; font-variant-numeric: tabular-nums; }\n  .lat-table th:first-child, .lat-table td:first-child { text-align: left; }\n  .lat-table th { color: var(--dim); text-transform: uppercase; letter-spacing: 0.08em; font-size: 9.5px; font-weight: 600; }\n  .lat-table td.k { color: var(--muted); }\n  .lat-note { color: var(--dim); font-size: 10.5px; line-height: 1.5; margin: 6px 0 0; }\n  .lat-pre { max-height: 180px; overflow: auto; border: 1px solid var(--line); border-radius: 10px; padding: 9px; background: rgba(0,0,0,0.28); color: var(--muted); font-size: 10.5px; white-space: pre-wrap; margin: 0; }\n\n  /* ============================================================\n     REDESIGN v2 — controladora + capas + painel YTM + barra dupla\n     Overrides at the end so the original audio logic/CSS keeps intact.\n     ============================================================ */\n  #app {\n    --side-w: 200px;\n    --panel-w: 380px;\n    --mixer-w: 248px;\n    display: grid;\n    grid-template-columns: var(--side-w) minmax(0, 1fr);\n    grid-template-rows: 60px minmax(0, 1fr) 56px;\n    grid-template-areas: \"top top\" \"side main\" \"bar bar\";\n    height: 100vh; min-height: 0; max-width: none; padding: 0;\n    overflow: hidden; background: var(--bg);\n  }\n  @media (max-width: 1600px) {\n    #app { --side-w: 176px; --panel-w: 328px; --mixer-w: 214px; }\n  }\n  body.browsing #app { --panel-w: 0px; }\n  body { overflow: hidden; background: #030303; }\n  .topbar {\n    grid-area: top; height: 100%; padding: 0 14px; gap: 12px; margin: 0;\n    background: #050505; border-bottom: 1px solid var(--line);\n  }\n  .brand-gun { height: 36px; }\n  .brand-wm { height: 25px; }\n  .top-right { gap: 8px; }\n  .search { max-width: 300px; }\n  #q { padding: 7px 11px; font-size: 12.5px; }\n  .btn { padding: 6px 11px; font-size: 12px; }\n  .top-status { max-width: 190px; padding: 5px 9px; }\n  .lat-btn { padding: 6px 9px; }\n\n  /* left sidebar */\n  .side {\n    grid-area: side; min-height: 0; overflow: hidden;\n    display: flex; flex-direction: column;\n    background: #040404; border-right: 1px solid var(--line);\n    padding: 10px 8px;\n  }\n  .side-nav { display: flex; flex-direction: column; gap: 2px; flex: none; }\n  .nav-item {\n    display: flex; align-items: center; gap: 12px; height: 40px; padding: 0 11px;\n    border: 0; border-radius: 8px; background: transparent; color: var(--muted);\n    font-size: 13px; font-weight: 500; text-align: left;\n  }\n  .nav-item svg { width: 18px; height: 18px; fill: currentColor; flex: none; }\n  .nav-item:hover { background: rgba(255, 255, 255, 0.06); color: var(--fg); }\n  .nav-item.on { background: rgba(255, 255, 255, 0.08); color: var(--fg); }\n  .side hr { border: 0; border-top: 1px solid var(--line); margin: 10px 8px; width: auto; }\n  .new-set-btn {\n    height: 32px; margin: 0 4px 10px; border-radius: 999px; flex: none;\n    border: 1px solid var(--line); background: #1a1a1c; color: var(--fg);\n    font-size: 12.5px; font-weight: 500;\n  }\n  .new-set-btn:hover { background: #222224; border-color: var(--line-2); }\n  .sets-list { overflow: auto; scrollbar-width: thin; display: flex; flex-direction: column; gap: 2px; min-height: 0; }\n  .set-row {\n    display: flex; align-items: center; justify-content: space-between; gap: 6px;\n    width: 100%; padding: 7px 9px; border: 0; border-radius: 6px;\n    background: transparent; color: var(--fg); text-align: left;\n  }\n  .set-row:hover { background: rgba(255, 255, 255, 0.06); }\n  .set-meta { min-width: 0; flex: 1; }\n  .set-row > .set-meta {\n    display: block; padding: 0; border: 0; background: transparent; color: inherit;\n    font: inherit; text-align: left; cursor: pointer;\n  }\n  .set-row b { display: block; font-size: 12.5px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .set-row span { display: block; margin-top: 1px; font-size: 10.5px; color: var(--dim); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .set-del {\n    flex: none; width: 20px; height: 20px; padding: 0; border: 0; border-radius: 4px;\n    background: transparent; color: var(--dim); font-size: 14px; line-height: 1;\n  }\n  .set-del:hover { color: var(--danger); background: rgba(255, 255, 255, 0.08); }\n  #app.side-collapsed { grid-template-columns: 0 minmax(0, 1fr); }\n  #app.side-collapsed .side { display: none; }\n\n  /* main area: console left, panel right, browse full */\n  .workspace {\n    grid-area: main; display: grid; grid-template-columns: minmax(0, 1fr) var(--panel-w);\n    min-height: 0; height: 100%; overflow: hidden; gap: 0; align-items: stretch;\n  }\n  .console {\n    grid-column: 1; grid-row: 1; height: 100%; min-height: 0; overflow: hidden;\n    display: grid; grid-template-columns: minmax(0, 1fr) var(--mixer-w) minmax(0, 1fr);\n    grid-template-rows: minmax(0, 1fr) auto auto; gap: 10px; padding: 12px 12px 10px;\n    align-items: stretch;\n  }\n  .library.panel {\n    grid-column: 2; grid-row: 1; grid-area: auto;\n    height: 100%; max-height: none; min-height: 0; overflow: hidden;\n    display: flex; flex-direction: column; padding: 0;\n    background: #050505; border: 0; border-left: 1px solid var(--line); border-radius: 0;\n  }\n  .panel-tabs { display: flex; gap: 18px; padding: 0 14px; border-bottom: 1px solid var(--line); flex: none; }\n  .panel-tab {\n    position: relative; height: 40px; padding: 0; margin-bottom: -1px;\n    border: 0; border-bottom: 2px solid transparent; background: none;\n    color: var(--dim); font-size: 10.5px; font-weight: 700; letter-spacing: 0.1em;\n    display: inline-flex; align-items: center; gap: 6px; white-space: nowrap;\n  }\n  .panel-tab:hover { color: var(--fg); }\n  .panel-tab.on { color: var(--fg); border-bottom-color: var(--accent); }\n  .panel-count {\n    min-width: 16px; padding: 1px 5px; border-radius: 999px; background: #1c1c1e;\n    color: var(--muted); font-size: 9px; font-weight: 700; letter-spacing: 0; text-align: center;\n  }\n  .panel-tab.on .panel-count { background: var(--accent); color: #fff; }\n  .panel-pane { display: flex; flex-direction: column; flex: 1; min-height: 0; padding: 12px 14px 10px; }\n  .panel-pane.hidden { display: none; }\n  .list-host { flex: 1; min-height: 0; display: flex; flex-direction: column; }\n  .panel-head { margin-bottom: 6px; justify-content: flex-end; }\n  .panel-head .panel-title-wrap { display: none; }\n  .panel-title-wrap h2 { font-size: 11px; letter-spacing: 0.14em; }\n  #results {\n    flex: 1; min-height: 0; overflow: auto; scrollbar-width: thin;\n    display: flex; flex-direction: column; gap: 2px; padding: 0 2px 2px 0;\n  }\n  #results.grid { grid-template-columns: repeat(auto-fill, minmax(104px, 1fr)); gap: 8px; }\n  .result {\n    grid-template-columns: 44px minmax(0, 1fr) auto; gap: 9px;\n    padding: 5px 6px; border: 0; border-radius: 6px;\n  }\n  .result:hover { background: rgba(255, 255, 255, 0.06); border-color: transparent; }\n  .result img { width: 44px; height: 44px; border-radius: 4px; }\n  .result.has-index { grid-template-columns: 18px 44px minmax(0, 1fr) auto; }\n  .result .r-title { font-size: 13px; font-weight: 500; }\n  .result .r-sub { font-size: 11px; color: var(--dim); }\n  .r-load { gap: 4px; }\n  .load-btn {\n    width: 25px; height: 25px; border-radius: 50%; border: 1px solid var(--line-2);\n    background: transparent; color: var(--muted); font-size: 10.5px; font-weight: 700;\n  }\n  .load-btn.a, .load-btn.b { color: var(--muted); }\n  .load-btn.a:hover { background: var(--accent); border-color: var(--accent); color: #fff; }\n  .load-btn.b:hover { background: var(--accent-b); border-color: var(--accent-b); color: #050505; }\n  .load-btn.queue-btn { color: var(--muted); font-size: 16px; line-height: 1; }\n  .load-btn.queue-btn:hover { background: rgba(229, 45, 59, 0.16); border-color: var(--accent); color: var(--fg); }\n  .lib-tabs { gap: 6px; margin-bottom: 8px; }\n  .lib-tab {\n    height: 26px; padding: 0 10px; border-radius: 6px; background: #1a1a1c;\n    border: 1px solid var(--line); color: var(--muted); font-size: 11px; font-weight: 500; letter-spacing: 0;\n  }\n  .lib-tab:hover { color: var(--fg); border-color: var(--line-2); }\n  .lib-tab.active { background: #f5f5f5; color: #050505; border-color: #f5f5f5; }\n  .result.card { border: 0; background: transparent; border-radius: 6px; padding: 4px; }\n  .result.card:hover { background: rgba(255, 255, 255, 0.05); border-color: transparent; transform: none; }\n  .result.card > img { border-radius: 6px; }\n  .result .r-badge.album, .result .r-badge.ep { color: var(--muted); border-color: var(--line); }\n  .library-hint { margin-top: 7px; font-size: 9.5px; line-height: 1.35; color: var(--dim); }\n\n  /* A SEGUIR queue pane */\n  .queue-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 8px; margin-bottom: 8px; flex: none; }\n  .queue-title b { display: block; font-size: 10px; letter-spacing: 0.14em; color: var(--fg); }\n  .queue-title span { display: block; margin-top: 2px; font-size: 10.5px; color: var(--dim); }\n  .queue-clear {\n    flex: none; padding: 4px 7px; border: 1px solid var(--line); border-radius: 6px;\n    background: transparent; color: var(--muted); font-size: 9px; font-weight: 700; letter-spacing: 0.08em;\n  }\n  .queue-clear:hover { color: var(--fg); border-color: var(--accent); }\n  .queue-list {\n    list-style: none; margin: 0; padding: 0 2px 2px 0; flex: 1; min-height: 0; overflow: auto;\n    display: flex; flex-direction: column; gap: 2px;\n  }\n  .queue-list .result { grid-template-columns: 18px 44px minmax(0, 1fr) auto; }\n  .remove-queue {\n    width: 22px; height: 22px; padding: 0; border-radius: 50%;\n    border: 1px solid var(--line); background: transparent; color: var(--dim); font-size: 13px; line-height: 1;\n  }\n  .remove-queue:hover { color: var(--danger); border-color: var(--danger); }\n\n  /* full-page browse / artist */\n  .browse-view { display: none; grid-column: 1 / -1; grid-row: 1; min-height: 0; overflow: auto; background: var(--bg); }\n  body.browsing .workspace { grid-template-columns: minmax(0, 1fr); }\n  body.browsing .console, body.browsing .library.panel { display: none; }\n  body.browsing .browse-view { display: block; }\n  #browse-view .browse-head {\n    position: relative; min-height: 310px; margin: 0; padding: 42px 42px 28px;\n    border: 0; border-radius: 0; background: #08080a; overflow: hidden;\n    display: flex; flex-direction: column; justify-content: flex-end; gap: 12px;\n  }\n  #browse-view .browse-head::after {\n    background: linear-gradient(180deg, rgba(3, 3, 3, 0.08) 0%, rgba(3, 3, 3, 0.72) 58%, #030303 100%);\n  }\n  #browse-view .browse-bg-img { filter: blur(9px) saturate(0.85); opacity: 0.38; inset: -12%; width: 124%; height: 124%; }\n  #browse-view .browse-top { position: absolute; top: 18px; left: 28px; right: 28px; z-index: 3; }\n  #browse-view .back-btn { width: 34px; height: 34px; border-radius: 50%; background: #111113; }\n  #browse-view .browse-kind { background: rgba(0, 0, 0, 0.45); }\n  #browse-view .browse-main { gap: 20px; align-items: flex-end; }\n  #browse-view .browse-main img { width: 150px; height: 150px; border-radius: 6px; box-shadow: 0 18px 44px rgba(0, 0, 0, 0.65); }\n  #browse-view .browse-head.kind-artist .browse-main img { border-radius: 50%; }\n  #browse-view .browse-title { font-size: clamp(30px, 4vw, 52px); font-weight: 700; letter-spacing: -0.03em; line-height: 1.02; }\n  #browse-view .browse-sub { font-size: 12.5px; color: var(--muted); margin-top: 6px; }\n  #browse-view .browse-chips { margin-top: 8px; gap: 6px; }\n  #browse-view .browse-chip { font-size: 10px; background: rgba(0, 0, 0, 0.35); color: var(--muted); }\n  #browse-view .browse-desc { max-height: 92px; background: rgba(12, 12, 14, 0.58); border-color: var(--line); color: var(--muted); font-size: 11.5px; }\n  #browse-view .browse-desc-toggle { color: var(--fg); }\n  .browse-list-host { padding: 14px 42px 70px; max-width: 1500px; }\n  body.browsing #browse-view #results { display: block; overflow: visible; min-height: 0; flex: none; }\n  #browse-view .browse-section { margin-bottom: 24px; }\n  #browse-view .sec-title { font-size: 19px; font-weight: 700; letter-spacing: -0.01em; }\n  #browse-view .sec-count { color: var(--dim); }\n  #browse-view .sec-head { margin-bottom: 9px; }\n  #browse-view .section-list { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 2px 28px; }\n  #browse-view .section-grid { grid-template-columns: repeat(auto-fill, minmax(146px, 1fr)); gap: 16px; }\n  #browse-view .result { padding: 6px 8px; border-radius: 6px; }\n  #browse-view .result:hover { background: rgba(255, 255, 255, 0.055); }\n  #browse-view .result img { width: 46px; height: 46px; }\n  #browse-view .result.card { padding: 0; background: transparent; border: 0; }\n  #browse-view .result.card > img { width: 100%; height: auto; aspect-ratio: 1 / 1; border-radius: 6px; }\n  #browse-view .result.card .card-body { padding: 6px 2px 0; }\n  #browse-view .result.card .r-title { font-size: 13px; font-weight: 500; }\n\n  /* decks */\n  .deck { padding: 9px 11px; gap: 5px; border-radius: 12px; overflow: hidden; }\n  .deck-head { margin-bottom: 0; align-items: center; gap: 8px; }\n  .deck-badge { font-size: 9.5px; padding: 3px 7px; letter-spacing: 0.08em; border-radius: 4px; }\n  .track-title { font-size: 14px; }\n  .track-artist { font-size: 11px; margin-top: 1px; }\n  .deck-state { font-size: 9px; letter-spacing: 0.08em; padding: 3px 6px; border-radius: 4px; background: #19191b; color: var(--dim); }\n  .deck.playing .deck-state { background: rgba(229, 45, 59, 0.22); color: #ff9aa0; }\n  .deck.deck-b.playing .deck-state { background: rgba(199, 199, 204, 0.16); color: var(--fg); }\n  .deck-pfl { height: 26px; padding: 0 7px; margin-top: 0; border-radius: 5px; }\n  .deck-fav { font-size: 16px; padding: 0 2px; }\n  .deck-body { gap: 12px; flex: none; }\n  .platter-wrap { width: clamp(112px, 14.5vh, 196px); height: clamp(112px, 14.5vh, 196px); }\n  .platter .cover { width: 50%; height: 50%; inset: 50% auto auto 50%; margin: 0; transform: translate(-50%, -50%); border: 0; border-radius: 50%; }\n  .platter .spindle { width: 12px; height: 12px; margin: -6px 0 0 -6px; z-index: 3; }\n  .platter-wrap .glow-ring {\n    inset: -4px; border: 0; opacity: 1; pointer-events: none; border-radius: 50%;\n    background: conic-gradient(var(--a) calc(var(--prog, 0) * 1turn), rgba(255, 255, 255, 0.10) 0);\n    -webkit-mask: radial-gradient(farthest-side, transparent calc(100% - 3px), #000 calc(100% - 2.5px));\n    mask: radial-gradient(farthest-side, transparent calc(100% - 3px), #000 calc(100% - 2.5px));\n  }\n  .deck.playing .platter-wrap .glow-ring { opacity: 1; }\n  .deck-controls { gap: 7px; }\n  .time-row { gap: 4px; }\n  #elapsed-A, #elapsed-B { font-size: clamp(22px, 3vh, 32px); font-weight: 700; letter-spacing: -0.03em; line-height: 1; }\n  #duration-A, #duration-B { font-size: 12.5px; color: var(--dim); font-weight: 500; }\n  .time-sep { color: var(--dim); font-size: 12px; }\n  .tempo { gap: 4px; }\n  .tempo label { font-size: 9px; letter-spacing: 0.12em; color: var(--dim); font-weight: 600; }\n  .tempo input { height: 18px; }\n  .tempo input::-webkit-slider-runnable-track { height: 4px; border-radius: 2px; background: #2a2a2e; opacity: 1; }\n  .tempo input::-webkit-slider-thumb { width: 12px; height: 16px; border-radius: 3px; margin-top: -6px; background: #f5f5f5; border: 1px solid #050505; box-shadow: none; }\n  .transport { gap: 8px; margin-top: 0; }\n  .btn-cue { height: 40px; border-radius: 7px; border-color: var(--line-2); background: #1a1a1c; font-size: 12px; font-weight: 700; }\n  .btn-cue:hover { background: #242426; }\n  .btn-play { width: 58px; height: 40px; border-radius: 7px; background: #f5f5f5; color: #050505; font-size: 16px; font-weight: 700; }\n  .deck.playing .btn-play { background: var(--a); color: #fff; }\n  .deck.deck-b.playing .btn-play { color: #050505; }\n  .wave-wrap { height: auto; min-height: 46px; margin-top: 2px; flex: 1; border-radius: 7px; background: #070708; }\n  .wave { min-height: 44px; }\n  .seek-row { margin-top: 0; flex: none; }\n  .seek { height: 16px; }\n  .seek::-webkit-slider-runnable-track { height: 3px; border-radius: 2px; background: #2a2a2e; }\n  .seek::-webkit-slider-thumb { width: 10px; height: 14px; border-radius: 2px; margin-top: -5.5px; background: var(--a); border: 1px solid #050505; box-shadow: none; }\n  .pads-section { margin-top: 3px; }\n  .pads-head { margin-bottom: 5px; }\n  .pads-tabs { padding: 2px; border-radius: 6px; background: #141416; }\n  .pads-tabs .tab { font-size: 9px; padding: 3px 8px; border-radius: 4px; }\n  .pads { gap: 5px; }\n  .pad { height: 34px; padding: 3px 6px; border-radius: 6px; background: #18181a; justify-content: center; gap: 1px; }\n  .pad .p-label { font-size: 10px; }\n  .pad .p-sub { font-size: 9.5px; }\n  .pads-hint { font-size: 9.5px; }\n\n  /* mixer strip */\n  .mixer { padding: 10px 8px; gap: 7px; overflow: hidden; border-radius: 12px; }\n  .mixer-head { height: 18px; flex: none; }\n  .mixer-badge { font-size: 10px; letter-spacing: 0.14em; }\n  .mixer-eq { display: grid; grid-template-columns: 1fr 1fr; gap: 5px; flex: none; }\n  .mixer-eq .eq-group { padding: 5px 3px 4px; border-radius: 7px; background: #101012; border: 1px solid var(--line); display: flex; flex-direction: column; }\n  .mixer-eq .eq-head { margin-bottom: 2px; gap: 2px; }\n  .mixer-eq .eq-title { font-size: 8px; letter-spacing: 0.05em; white-space: nowrap; }\n  .mixer-eq .eq-reset { font-size: 7px; padding: 1px 4px; }\n  .mixer-eq .eq-bands { gap: 0; flex: 1; }\n  .mixer-eq .eq-band { gap: 1px; }\n  .mixer-eq .eq-freq { font-size: 7.5px; }\n  .mixer-eq .eq-val { font-size: 7.5px; min-width: 16px; }\n  .mixer-eq .eq-slider-wrap { height: 48px; min-height: 0; flex: none; }\n  .mixer-eq .eq-slider { height: 48px; min-height: 0; width: 18px; }\n  .mixer-eq .eq-slider::-webkit-slider-thumb { width: 16px; height: 9px; border-radius: 2px; background: var(--accent); border: 0; box-shadow: none; }\n  .mixer-eq .eq-group-b .eq-slider::-webkit-slider-thumb { background: var(--accent-b); }\n  .mixer-channels { flex: 1; min-height: 0; gap: 4px; }\n  .channel { gap: 4px; }\n  .ch-label { font-size: 9.5px; }\n  .level { width: 6px; min-height: 44px; flex: 1; max-height: none; }\n  .vslider { flex: 1; min-height: 60px; max-height: none; width: 24px; }\n  .vslider::-webkit-slider-thumb { width: 20px; height: 11px; border-radius: 3px; background: #e5e5e7; border: 1px solid #09090b; box-shadow: none; }\n  .ch-val { font-size: 9.5px; }\n  .xfader-block { padding-top: 4px; flex: none; }\n  .xf-labels { font-size: 8.5px; margin-bottom: 2px; }\n  .xfader { height: 22px; }\n  .xfader::-webkit-slider-thumb { width: 14px; height: 18px; border-radius: 3px; }\n  .mixer-foot { display: none; }\n\n  /* master output STFT heat / FFT / scope */\n  .output-rack {\n    grid-column: 1 / -1; height: 104px;\n    background: var(--panel); border: 1px solid var(--line); border-radius: 12px;\n    padding: 7px 12px 9px; display: flex; flex-direction: column; gap: 5px;\n    min-width: 0; overflow: hidden;\n  }\n  @media (min-width: 2100px) { .output-rack { height: 132px; } }\n  .output-head { display: flex; align-items: center; justify-content: space-between; gap: 10px; flex: none; }\n  .output-title-wrap { display: flex; align-items: center; gap: 10px; min-width: 0; }\n  .output-badge {\n    font-size: 9.5px; font-weight: 800; letter-spacing: 0.14em; color: var(--fg);\n    display: inline-flex; align-items: center; gap: 6px;\n  }\n  .output-badge::before { content: \"\"; width: 6px; height: 6px; border-radius: 50%; background: var(--accent); }\n  .output-meta { font-size: 9.5px; color: var(--dim); font-variant-numeric: tabular-nums; white-space: nowrap; }\n  .output-modes { display: flex; align-items: center; gap: 3px; background: #141416; border: 1px solid var(--line); border-radius: 6px; padding: 2px; }\n  .out-mode {\n    border: 0; background: transparent; color: var(--muted);\n    font-size: 9px; font-weight: 700; letter-spacing: 0.08em;\n    padding: 2px 8px; border-radius: 4px;\n  }\n  .out-mode:hover { color: var(--fg); }\n  .out-mode.active { background: var(--accent); color: #fff; }\n  .output-canvas-wrap {\n    position: relative; flex: 1; min-height: 48px;\n    border-radius: 6px; overflow: hidden;\n    background: #050506; border: 1px solid var(--line);\n  }\n  .output-wave { width: 100%; height: 100%; display: block; cursor: pointer; }\n  .output-scale {\n    position: absolute; left: 6px; top: 3px; bottom: 3px;\n    display: flex; flex-direction: column; justify-content: space-between;\n    pointer-events: none; font-size: 8px; color: rgba(255,255,255,0.45);\n    font-variant-numeric: tabular-nums; text-shadow: 0 1px 2px #000;\n  }\n\n  /* bottom rack: master EQ + outputs */\n  .eq-rack {\n    grid-column: 1 / -1; height: 132px; padding: 0; gap: 10px;\n    background: transparent; border: 0; border-radius: 0;\n    display: grid; grid-template-columns: minmax(280px, 420px) minmax(0, 1fr);\n    align-items: stretch; overflow: hidden;\n  }\n  .rack-card { min-width: 0; min-height: 0; overflow: hidden; padding: 8px 12px; border-radius: 12px; background: var(--panel); border: 1px solid var(--line); }\n  .rack-eq { display: flex; }\n  .rack-eq .eq-group { flex: 1; min-height: 0; padding: 0; border: 0; background: transparent; display: flex; flex-direction: column; }\n  .rack-eq .eq-head { margin-bottom: 3px; }\n  .rack-eq .eq-title { font-size: 9.5px; letter-spacing: 0.1em; }\n  .rack-eq .eq-reset { font-size: 8px; padding: 2px 6px; }\n  .rack-eq .eq-bands { flex: 1; min-height: 0; gap: 2px; }\n  .rack-eq .eq-band { gap: 2px; }\n  .rack-eq .eq-freq { font-size: 8.5px; }\n  .rack-eq .eq-val { font-size: 8.5px; min-width: 20px; }\n  .rack-eq .eq-slider-wrap { height: 60px; min-height: 0; flex: none; }\n  .rack-eq .eq-slider { height: 60px; min-height: 0; width: 20px; }\n  .rack-eq .eq-slider::-webkit-slider-thumb { width: 18px; height: 10px; border-radius: 2px; }\n  .rack-outputs .out-block { display: grid; grid-template-columns: 1fr 1fr; gap: 3px 14px; border: 0; padding: 0; height: 100%; align-content: start; }\n  .rack-outputs .out-head { grid-column: 1 / -1; margin-bottom: 1px; }\n  .rack-outputs .out-title { font-size: 9.5px; letter-spacing: 0.12em; color: var(--fg); }\n  .rack-outputs .out-enable { font-size: 8px; padding: 2px 6px; }\n  .rack-outputs .out-help { width: 15px; height: 15px; }\n  .rack-outputs .out-row { grid-template-columns: 42px minmax(0, 1fr); gap: 5px; font-size: 8.5px; }\n  .rack-outputs .out-row.out-row-vol, .rack-outputs .out-row.out-row-delay { grid-template-columns: 42px minmax(0, 1fr) 30px; }\n  .rack-outputs .out-row.out-row-test { grid-column: 1 / -1; display: flex; align-items: center; gap: 7px; }\n  .rack-outputs .out-row select { height: 22px; padding: 2px 4px; font-size: 8.5px; }\n  .rack-outputs .out-row input[type=\"range\"] { height: 12px; }\n  .rack-outputs .out-val { font-size: 8.5px; }\n  .rack-outputs .out-status { grid-column: 1 / -1; font-size: 8.5px; line-height: 1.25; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .rack-outputs .out-status.out-hint { display: none; }\n  .rack-outputs .out-test { font-size: 8px; padding: 2px 7px; }\n\n  /* bottom mini-player bar */\n  .bar {\n    grid-area: bar; position: relative; min-width: 0; height: 100%;\n    display: grid; grid-template-columns: minmax(0, 1fr) 280px minmax(0, 1fr);\n    align-items: center; gap: 14px; padding: 0 14px;\n    background: #0b0b0c; border-top: 1px solid var(--line);\n  }\n  .prog { position: absolute; top: -1px; height: 2px; width: 50%; background: rgba(255, 255, 255, 0.08); overflow: hidden; pointer-events: none; }\n  .prog.pa { left: 0; }\n  .prog.pb { right: 0; }\n  .prog i { display: block; height: 100%; width: 0%; background: var(--accent); }\n  .prog.pb i { background: var(--accent-b); }\n  .mini { display: flex; align-items: center; gap: 9px; min-width: 0; height: 100%; padding: 0; border: 0; background: transparent; color: inherit; text-align: left; }\n  .mini.r { flex-direction: row-reverse; justify-content: flex-start; }\n  .mini .dk { flex: none; font-size: 9.5px; font-weight: 800; letter-spacing: 0.06em; color: var(--accent); }\n  .mini.r .dk { color: var(--accent-b); }\n  .mini-cover { width: 34px; height: 34px; border-radius: 4px; object-fit: cover; background: #1a1a1c; flex: none; }\n  .mini-cover.empty { visibility: hidden; }\n  .mini-meta { min-width: 0; flex: 0 1 auto; display: flex; flex-direction: column; gap: 1px; }\n  .mini.r .mini-meta { text-align: right; }\n  .mini-meta b { display: block; font-size: 12px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: var(--fg); }\n  .mini-meta span { display: block; font-size: 10.5px; color: var(--dim); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .mini .tm { flex: none; font-size: 10.5px; color: var(--muted); font-variant-numeric: tabular-nums; white-space: nowrap; }\n  .mini:hover .mini-meta b { color: #fff; }\n  .mini-mid { display: flex; align-items: center; gap: 8px; min-width: 0; }\n  .mini-xlab { font-size: 9px; font-weight: 700; color: var(--dim); }\n  .mini-xf { position: relative; flex: 1; height: 3px; border-radius: 2px; background: #2a2a2e; }\n  .mini-xf i { position: absolute; top: 50%; left: 50%; width: 10px; height: 15px; border-radius: 2px; background: #f5f5f5; transform: translate(-50%, -50%); }\n\n  /* modal de sets (sem window.prompt/confirm, compatível com WebView2) */\n  .set-modal { width: min(430px, 100%); }\n  .set-modal p { margin: 0 0 12px; color: var(--muted); font-size: 12px; line-height: 1.45; }\n  .set-modal input {\n    width: 100%; height: 38px; padding: 0 11px; margin-bottom: 14px;\n    border: 1px solid var(--line-2); border-radius: 7px; background: #141416; color: var(--fg);\n    font-size: 13px; outline: none;\n  }\n  .set-modal input:focus { border-color: var(--accent); box-shadow: 0 0 0 2px rgba(229, 45, 59, 0.18); }\n  .set-modal-actions { display: flex; justify-content: flex-end; gap: 8px; }\n  .set-modal .lat-primary { border-color: var(--accent); }\n\n  @media (max-width: 1120px) {\n    html, body { height: auto; overflow: auto; }\n    #app { height: auto; min-height: 100vh; grid-template-columns: 1fr; grid-template-rows: auto auto 56px; grid-template-areas: \"top\" \"main\" \"bar\"; }\n    .side { display: none; }\n    .topbar { height: auto; min-height: 58px; padding: 8px 12px; }\n    .workspace { display: flex; flex-direction: column; height: auto; overflow: visible; }\n    .console { height: auto; overflow: visible; grid-template-rows: auto auto; }\n    .library.panel { height: 520px; border-left: 0; border-top: 1px solid var(--line); }\n    .browse-view { min-height: 70vh; }\n    .bar { position: sticky; bottom: 0; z-index: 20; }\n  }\n</style>\n</head>\n<body>\n<div id=\"app\">\n  <header class=\"topbar\">\n    <div class=\"top-left\">\n      <button type=\"button\" class=\"menu-btn\" id=\"menu-btn\" title=\"Mostrar/ocultar biblioteca\" aria-label=\"Mostrar ou ocultar biblioteca\">\n        <svg viewBox=\"0 0 24 24\"><path d=\"M3 18h18v-2H3v2zm0-5h18v-2H3v2zm0-7v2h18V6H3z\"/></svg>\n      </button>\n    </div>\n    <div class=\"brand\">\n      <img class=\"brand-gun\" src=\"data:image/webp;base64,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\" alt=\"\">\n      <img class=\"brand-wm\" src=\"data:image/webp;base64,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\" alt=\"gUn\">\n    </div>\n    <div class=\"top-right\">\n      <form id=\"search-form\" class=\"search\">\n        <input id=\"q\" type=\"search\" placeholder=\"Buscar músicas…\" autocomplete=\"off\" autofocus>\n        <button type=\"submit\" class=\"btn\">Buscar</button>\n      </form>\n      <div class=\"top-status\" id=\"status\">Pronto — busque uma música para começar.</div>\n      <button type=\"button\" class=\"lat-btn\" id=\"latency-btn\" title=\"Abrir provas de latência\">PROVA</button>\n    </div>\n  </header>\n\n  <aside class=\"side\" id=\"side-nav\" aria-label=\"Navegação\">\n    <nav class=\"side-nav\">\n      <button type=\"button\" class=\"nav-item on\" id=\"nav-controls\" title=\"Controladora\">\n        <svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm0 18a8 8 0 1 1 0-16 8 8 0 0 1 0 16zm0-11a3 3 0 1 0 0 6 3 3 0 0 0 0-6z\"/></svg>\n        <span>Controladora</span>\n      </button>\n      <button type=\"button\" class=\"nav-item\" id=\"nav-explore\" title=\"Explorar e buscar\">\n        <svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm0 18c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8zm-5.5-2.5l7.51-3.49L17.5 6.5 9.99 9.99 6.5 17.5zm5.5-6.6c.61 0 1.1.49 1.1 1.1s-.49 1.1-1.1 1.1-1.1-.49-1.1-1.1.49-1.1 1.1-1.1z\"/></svg>\n        <span>Explorar</span>\n      </button>\n      <button type=\"button\" class=\"nav-item\" id=\"nav-library\" title=\"Biblioteca local\">\n        <svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M17 3H7c-1.1 0-2 .9-2 2v16l7-3 7 3V5c0-1.1-.9-2-2-2zm0 15l-5-2.18L7 18V5h10v13z\"/></svg>\n        <span>Biblioteca</span>\n      </button>\n    </nav>\n    <hr>\n    <button type=\"button\" class=\"new-set-btn\" id=\"new-set-btn\" title=\"Salvar a fila A SEGUIR como um set\">+ Novo set</button>\n    <div class=\"sets-list\" id=\"sets-list\" aria-label=\"Favoritos, recentes e sets\"></div>\n  </aside>\n\n  <main class=\"workspace\">\n    <aside class=\"library panel\" id=\"right-panel\">\n      <div class=\"panel-tabs\" role=\"tablist\">\n        <button type=\"button\" class=\"panel-tab on\" data-panel=\"library\" role=\"tab\" aria-selected=\"true\">BIBLIOTECA</button>\n        <button type=\"button\" class=\"panel-tab\" data-panel=\"queue\" role=\"tab\" aria-selected=\"false\">A SEGUIR <span class=\"panel-count\" id=\"queue-count\">0</span></button>\n      </div>\n      <div class=\"panel-pane\" data-pane=\"library\">\n      <div class=\"panel-head\">\n        <div class=\"panel-title-wrap\"><h2>Biblioteca</h2><span class=\"panel-sub\">YouTube Music</span></div>\n        <span id=\"result-count\">0 faixas</span>\n      </div>\n      <div class=\"lib-tabs\" id=\"lib-tabs\">\n        <button type=\"button\" class=\"lib-tab active\" data-tab=\"songs\">Músicas</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"artists\">Artistas</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"albums\">Álbuns</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"eps\">EPs</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"playlists\">Playlists</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"recent\">Recentes</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"favorites\">Favoritos</button>\n      </div>\n      <div id=\"library-list-host\" class=\"list-host\">\n        <ul id=\"results\"></ul>\n      </div>\n      <div class=\"library-hint\" id=\"library-hint\">Clique em <b>A</b> ou <b>B</b> para carregar a faixa no deck (o play não inicia sozinho). O ponto verde marca faixas já resolvidas no cache.</div>\n      </div>\n      <div class=\"panel-pane hidden\" data-pane=\"queue\">\n        <div class=\"queue-head\">\n          <div class=\"queue-title\"><b>A SEGUIR</b><span id=\"queue-sub\">Fila de preparação · 0 faixas</span></div>\n          <button type=\"button\" class=\"queue-clear\" id=\"queue-clear\" title=\"Limpar a fila A SEGUIR\">LIMPAR</button>\n        </div>\n        <div id=\"queue-list-host\" class=\"list-host\">\n          <ul id=\"queue-list\" class=\"queue-list\"></ul>\n        </div>\n        <div class=\"library-hint\">Adicione músicas pelo <b>＋</b> dos resultados. Sets salvos ficam na barra lateral; clique num set para carregá-lo em A SEGUIR.</div>\n      </div>\n    </aside>\n\n    <section class=\"console\">\n      <!-- DECK A -->\n      <article class=\"deck deck-a active\" id=\"deck-A\" data-deck=\"A\">\n        <div class=\"deck-head\">\n          <span class=\"deck-badge\">DECK A</span>\n          <div class=\"track-meta\">\n            <div class=\"track-title\" id=\"title-A\">Nenhuma faixa</div>\n            <div class=\"track-artist\" id=\"artist-A\">Carregue uma música da biblioteca</div>\n          </div>\n          <button class=\"deck-fav\" id=\"fav-A\" type=\"button\" title=\"Favoritar faixa\" disabled>☆</button>\n          <button class=\"deck-pfl\" id=\"pfl-A\" type=\"button\" title=\"PFL: ouvir este deck no fone (pré-fader)\" aria-pressed=\"false\">PFL</button>\n          <span class=\"deck-state\" id=\"state-A\">idle</span>\n        </div>\n        <div class=\"deck-body\">\n          <div class=\"platter-wrap\">\n            <div class=\"glow-ring\"></div>\n            <div class=\"platter\" id=\"platter-A\">\n              <img class=\"cover empty\" id=\"cover-A\" alt=\"\">\n              <div class=\"spindle\"></div>\n            </div>\n          </div>\n          <div class=\"deck-controls\">\n            <div class=\"time-row\"><span id=\"elapsed-A\">0:00</span><span class=\"time-sep\">/</span><span id=\"duration-A\">0:00</span></div>\n            <div class=\"tempo\">\n              <label>TEMPO <span id=\"tempo-val-A\">0.0%</span></label>\n              <input id=\"tempo-A\" type=\"range\" min=\"0.5\" max=\"1.5\" step=\"0.01\" value=\"1\" aria-label=\"Tempo deck A\">\n            </div>\n            <div class=\"transport\">\n              <button class=\"btn-cue\" id=\"cue-A\" title=\"Cue (Shift+clique define o ponto de cue)\">CUE</button>\n              <button class=\"btn-play\" id=\"play-A\" aria-label=\"Tocar deck A\">▶</button>\n            </div>\n          </div>\n        </div>\n        <div class=\"wave-wrap\"><canvas id=\"wave-A\" class=\"wave\"></canvas></div>\n        <div class=\"seek-row\"><input id=\"seek-A\" class=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Seek deck A\"></div>\n        <div class=\"pads-section\">\n          <div class=\"pads-head\">\n            <div class=\"pads-tabs\" data-deck=\"A\">\n              <button class=\"tab active\" data-bank=\"cue\">HOT CUE</button>\n              <button class=\"tab\" data-bank=\"loop\">LOOP</button>\n            </div>\n            <span class=\"pads-hint\" id=\"pads-hint-A\">Vazio: marca · clique: pula · dir.: limpa</span>\n          </div>\n          <div class=\"pads\" id=\"pads-A\"></div>\n        </div>\n        <audio id=\"audio-A\" preload=\"metadata\"></audio>\n      </article>\n\n      <!-- MIXER -->\n      <article class=\"mixer\">\n        <div class=\"mixer-head\"><span class=\"mixer-badge\">MIXER</span><span class=\"cache-pill\" id=\"cache-pill\">cache 0</span></div>\n        <div class=\"mixer-eq\">\n          <div class=\"eq-group eq-group-a\">\n            <div class=\"eq-head\"><span class=\"eq-title\">EQ A</span><button type=\"button\" class=\"eq-reset\" data-eq-reset=\"A\" title=\"Zerar EQ do deck A\">FLAT</button></div>\n            <div class=\"eq-bands\" id=\"eq-bands-A\"></div>\n          </div>\n          <div class=\"eq-group eq-group-b\">\n            <div class=\"eq-head\"><span class=\"eq-title\">EQ B</span><button type=\"button\" class=\"eq-reset\" data-eq-reset=\"B\" title=\"Zerar EQ do deck B\">FLAT</button></div>\n            <div class=\"eq-bands\" id=\"eq-bands-B\"></div>\n          </div>\n        </div>\n        <div class=\"mixer-channels\">\n          <div class=\"channel channel-a\">\n            <span class=\"ch-label\">A</span>\n            <div class=\"level\" title=\"Nível de saída (fader × crossfader × master)\"><span id=\"level-A\"></span></div>\n            <input id=\"fader-A\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.85\" aria-label=\"Fader canal A\">\n            <span class=\"ch-val\" id=\"fader-val-A\">85</span>\n          </div>\n          <div class=\"channel channel-b\">\n            <span class=\"ch-label\">B</span>\n            <div class=\"level\" title=\"Nível de saída (fader × crossfader × master)\"><span id=\"level-B\"></span></div>\n            <input id=\"fader-B\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.85\" aria-label=\"Fader canal B\">\n            <span class=\"ch-val\" id=\"fader-val-B\">85</span>\n          </div>\n          <div class=\"channel master-block\">\n            <span class=\"ch-label\">MASTER</span>\n            <div class=\"level\" title=\"Volume master\"><span id=\"level-M\"></span></div>\n            <input id=\"master\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.8\" aria-label=\"Volume master\">\n            <span class=\"ch-val\" id=\"master-val\">80</span>\n          </div>\n        </div>\n        <div class=\"xfader-block\">\n          <div class=\"xf-labels\"><span>A</span><span>CENTER</span><span>B</span></div>\n          <input id=\"xfader\" class=\"xfader\" type=\"range\" min=\"-1\" max=\"1\" step=\"0.01\" value=\"0\" aria-label=\"Crossfader\">\n        </div>\n      </article>\n\n      <!-- DECK B -->\n      <article class=\"deck deck-b\" id=\"deck-B\" data-deck=\"B\">\n        <div class=\"deck-head\">\n          <span class=\"deck-badge\">DECK B</span>\n          <div class=\"track-meta\">\n            <div class=\"track-title\" id=\"title-B\">Nenhuma faixa</div>\n            <div class=\"track-artist\" id=\"artist-B\">Carregue uma música da biblioteca</div>\n          </div>\n          <button class=\"deck-fav\" id=\"fav-B\" type=\"button\" title=\"Favoritar faixa\" disabled>☆</button>\n          <button class=\"deck-pfl\" id=\"pfl-B\" type=\"button\" title=\"PFL: ouvir este deck no fone (pré-fader)\" aria-pressed=\"false\">PFL</button>\n          <span class=\"deck-state\" id=\"state-B\">idle</span>\n        </div>\n        <div class=\"deck-body\">\n          <div class=\"platter-wrap\">\n            <div class=\"glow-ring\"></div>\n            <div class=\"platter\" id=\"platter-B\">\n              <img class=\"cover empty\" id=\"cover-B\" alt=\"\">\n              <div class=\"spindle\"></div>\n            </div>\n          </div>\n          <div class=\"deck-controls\">\n            <div class=\"time-row\"><span id=\"elapsed-B\">0:00</span><span class=\"time-sep\">/</span><span id=\"duration-B\">0:00</span></div>\n            <div class=\"tempo\">\n              <label>TEMPO <span id=\"tempo-val-B\">0.0%</span></label>\n              <input id=\"tempo-B\" type=\"range\" min=\"0.5\" max=\"1.5\" step=\"0.01\" value=\"1\" aria-label=\"Tempo deck B\">\n            </div>\n            <div class=\"transport\">\n              <button class=\"btn-cue\" id=\"cue-B\" title=\"Cue (Shift+clique define o ponto de cue)\">CUE</button>\n              <button class=\"btn-play\" id=\"play-B\" aria-label=\"Tocar deck B\">▶</button>\n            </div>\n          </div>\n        </div>\n        <div class=\"wave-wrap\"><canvas id=\"wave-B\" class=\"wave\"></canvas></div>\n        <div class=\"seek-row\"><input id=\"seek-B\" class=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Seek deck B\"></div>\n        <div class=\"pads-section\">\n          <div class=\"pads-head\">\n            <div class=\"pads-tabs\" data-deck=\"B\">\n              <button class=\"tab active\" data-bank=\"cue\">HOT CUE</button>\n              <button class=\"tab\" data-bank=\"loop\">LOOP</button>\n            </div>\n            <span class=\"pads-hint\" id=\"pads-hint-B\">Vazio: marca · clique: pula · dir.: limpa</span>\n          </div>\n          <div class=\"pads\" id=\"pads-B\"></div>\n        </div>\n        <audio id=\"audio-B\" preload=\"metadata\"></audio>\n      </article>\n\n      <!-- MASTER OUTPUT (STFT HEAT / FFT / SCOPE) -->\n      <article class=\"output-rack\" id=\"output-rack\" aria-label=\"Saída Master\">\n        <div class=\"output-head\">\n          <div class=\"output-title-wrap\">\n            <span class=\"output-badge\">MASTER OUTPUT</span>\n            <span class=\"output-meta\" id=\"output-readout\">STFT LOG · −∞ dB</span>\n          </div>\n          <div class=\"output-modes\" id=\"output-modes\">\n            <button type=\"button\" class=\"out-mode active\" data-out-mode=\"heat\" title=\"Espectrograma Waterfall STFT logarítmico\">HEAT</button>\n            <button type=\"button\" class=\"out-mode\" data-out-mode=\"fft\" title=\"Espectro logarítmico com peak-hold\">FFT</button>\n            <button type=\"button\" class=\"out-mode\" data-out-mode=\"scope\" title=\"Osciloscópio em tempo real\">SCOPE</button>\n          </div>\n        </div>\n        <div class=\"output-canvas-wrap\">\n          <canvas id=\"wave-output\" class=\"output-wave\"></canvas>\n          <div class=\"output-scale\" id=\"output-scale\">\n            <span>16k</span>\n            <span>2k</span>\n            <span>250</span>\n            <span>60</span>\n          </div>\n        </div>\n      </article>\n\n      <!-- BOTTOM RACK: MASTER EQ + SAÍDAS -->\n      <article class=\"eq-rack\" id=\"eq-rack\" aria-label=\"Equalizador master e saídas\">\n        <div class=\"rack-card rack-eq\">\n          <div class=\"eq-group eq-group-m\">\n            <div class=\"eq-head\"><span class=\"eq-title\">MASTER EQ</span><button type=\"button\" class=\"eq-reset\" data-eq-reset=\"master\" title=\"Zerar EQ master\">FLAT</button></div>\n            <div class=\"eq-bands\" id=\"eq-bands-master\"></div>\n          </div>\n        </div>\n        <div class=\"rack-card rack-outputs\">\n          <div class=\"out-block\" id=\"out-block\">\n            <div class=\"out-head\">\n              <div class=\"out-title-wrap\">\n                <span class=\"out-title\">SAÍDAS</span>\n                <button type=\"button\" class=\"out-help\" id=\"out-help\" title=\"Como ligar caixa/PA e fone\" aria-label=\"Ajuda de roteamento de saídas\">?</button>\n              </div>\n              <div class=\"out-head-actions\">\n                <button type=\"button\" class=\"out-enable out-auto\" id=\"cue-auto\" title=\"Calibrar automaticamente o PFL DLY pela latência dos AudioContexts\">AUTO</button>\n                <button type=\"button\" class=\"out-enable out-split\" id=\"split-cue\" aria-pressed=\"false\" title=\"Split cue: MASTER no canal L e FONE no canal R da saída MASTER (para uma única saída estéreo)\">SPLIT</button>\n                <button type=\"button\" class=\"out-enable\" id=\"sink-enable\" title=\"Liberar a lista de saídas (o Chrome pede permissão de microfone só para listar os dispositivos)\">HABILITAR</button>\n              </div>\n            </div>\n            <label class=\"out-row\"><span>MASTER</span><select id=\"sink-master\" aria-label=\"Saída master\"><option value=\"default\">Padrão do sistema</option></select></label>\n            <label class=\"out-row\"><span>FONE</span><select id=\"sink-cue\" aria-label=\"Saída do fone\"><option value=\"default\">Padrão do sistema</option></select></label>\n            <div class=\"out-row out-row-vol\"><span>CUE VOL</span><input id=\"cue-level\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.8\" aria-label=\"Volume do fone\"><span class=\"out-val\" id=\"cue-level-val\">80</span></div>\n            <div class=\"out-row out-row-delay\"><span title=\"Compensação de delay: positivo atrasa o FONE, negativo atrasa o MASTER\">PFL DLY</span><input id=\"cue-delay\" type=\"range\" min=\"-150\" max=\"150\" step=\"1\" value=\"0\" aria-label=\"Compensação de delay do PFL em milissegundos (positivo atrasa o fone)\"><span class=\"out-val\" id=\"cue-delay-val\">0 ms</span></div>\n            <div class=\"out-row out-row-test\"><button type=\"button\" class=\"out-enable out-test\" id=\"cue-test\" title=\"Tocar um beep de teste no MASTER e no FONE (L/R no split)\">TESTE</button><span class=\"out-status\" id=\"cue-auto-info\"></span></div>\n            <div class=\"out-status\" id=\"sink-status\">Ative as saídas para escolher dispositivos.</div>\n            <div class=\"out-status out-hint\" id=\"routing-hint\"></div>\n          </div>\n        </div>\n      </article>\n    </section>\n\n    <section class=\"browse-view\" id=\"browse-view\" aria-label=\"Explorar\">\n      <div id=\"browse-head\" class=\"browse-head hidden\"></div>\n      <div id=\"browse-list-host\" class=\"browse-list-host\"></div>\n    </section>\n  </main>\n\n  <footer class=\"bar\" id=\"mini-bar\">\n    <div class=\"prog pa\"><i id=\"mini-prog-A\"></i></div>\n    <div class=\"prog pb\"><i id=\"mini-prog-B\"></i></div>\n    <button type=\"button\" class=\"mini mini-a\" id=\"mini-A\" title=\"Deck A — selecionar\">\n      <span class=\"dk\">A</span>\n      <img class=\"mini-cover\" id=\"mini-cover-A\" alt=\"\">\n      <span class=\"mini-meta\"><b id=\"mini-title-A\">Nenhuma faixa</b><span id=\"mini-artist-A\">—</span></span>\n      <span class=\"tm\" id=\"mini-time-A\">0:00 / 0:00</span>\n    </button>\n    <div class=\"mini-mid\" aria-hidden=\"true\">\n      <span class=\"mini-xlab\">A</span>\n      <div class=\"mini-xf\"><i id=\"mini-xfader\"></i></div>\n      <span class=\"mini-xlab\">B</span>\n    </div>\n    <button type=\"button\" class=\"mini mini-b r\" id=\"mini-B\" title=\"Deck B — selecionar\">\n      <span class=\"dk\">B</span>\n      <img class=\"mini-cover\" id=\"mini-cover-B\" alt=\"\">\n      <span class=\"mini-meta\"><b id=\"mini-title-B\">Nenhuma faixa</b><span id=\"mini-artist-B\">—</span></span>\n      <span class=\"tm\" id=\"mini-time-B\">0:00 / 0:00</span>\n    </button>\n  </footer>\n\n  <div class=\"modal-backdrop hidden\" id=\"set-modal\" role=\"dialog\" aria-modal=\"true\" aria-labelledby=\"set-modal-title\">\n    <div class=\"modal set-modal\">\n      <div class=\"modal-head\">\n        <h3 id=\"set-modal-title\">Novo set</h3>\n        <button type=\"button\" class=\"modal-close\" id=\"set-modal-close\" aria-label=\"Fechar\">×</button>\n      </div>\n      <p id=\"set-modal-note\">Salva a fila A SEGUIR como um set local neste navegador.</p>\n      <input id=\"set-name-input\" type=\"text\" maxlength=\"80\" placeholder=\"Nome do set\" autocomplete=\"off\" aria-label=\"Nome do set\">\n      <div class=\"set-modal-actions\">\n        <button type=\"button\" class=\"btn\" id=\"set-modal-cancel\">Cancelar</button>\n        <button type=\"button\" class=\"btn lat-primary\" id=\"set-modal-save\">Salvar set</button>\n      </div>\n    </div>\n  </div>\n\n  <div class=\"modal-backdrop hidden\" id=\"routing-modal\" role=\"dialog\" aria-modal=\"true\" aria-labelledby=\"routing-title\">\n    <div class=\"modal routing-modal\">\n      <div class=\"modal-head\">\n        <h3 id=\"routing-title\">Como ligar MASTER e FONE</h3>\n        <button type=\"button\" class=\"modal-close\" id=\"routing-close\" aria-label=\"Fechar\">×</button>\n      </div>\n      <div class=\"routing-help\" id=\"routing-help-body\"></div>\n    </div>\n  </div>\n\n  <div class=\"modal-backdrop hidden\" id=\"latency-modal\" role=\"dialog\" aria-modal=\"true\" aria-labelledby=\"lat-title\">\n    <div class=\"modal\">\n      <div class=\"modal-head\">\n        <h3 id=\"lat-title\">Provas de latência</h3>\n        <button type=\"button\" class=\"modal-close\" id=\"lat-close\" aria-label=\"Fechar\">×</button>\n      </div>\n      <p class=\"lat-env\" id=\"lat-env\">Carregando medições…</p>\n      <div class=\"lat-actions\">\n        <button type=\"button\" class=\"btn lat-primary\" id=\"lat-bench\">Rodar benchmark</button>\n        <button type=\"button\" class=\"btn\" id=\"lat-export\">Exportar JSON</button>\n        <button type=\"button\" class=\"btn\" id=\"lat-clear\">Limpar</button>\n      </div>\n      <p class=\"lat-status\" id=\"lat-status\">Métricas instrumentadas: resolve (yt-dlp), load (proxy Range), play (clique → sinal no AudioContext), seek e latência do dispositivo.</p>\n      <table class=\"lat-table\" id=\"lat-table\"></table>\n      <p class=\"lat-note\">TTFA pipeline = clique em ▶ até sinal no AnalyserNode master. Saída estimada = sinal + baseLatency + outputLatency do AudioContext. Para prova física use um loopback de áudio/cabo: o navegador não vê o buffer de hardware.</p>\n      <pre class=\"lat-pre\" id=\"lat-recent\"></pre>\n    </div>\n  </div>\n</div>\n\n<script>\n(function () {\n  'use strict';\n\n  var CACHE_KEY = 'gun.urlcache.v1';\n  var VISITOR_KEY = 'gun.visitor.v1';\n  var HISTORY_KEY = 'gun.recent.v1';\n  var FAV_KEY = 'gun.favorites.v1';\n  var QUEUE_KEY = 'gun.queue.v1';\n  var SETS_KEY = 'gun.sets.v1';\n  var OUTPUT_KEY = 'gun.output.v1';\n  var CACHE_TTL = 2 * 60 * 60 * 1000;\n  var LOOP_LENGTHS = [0.5, 1, 2, 4, 8, 16, 32, 60];\n  var PREFETCH_LIMIT = 1;\n  var TAB_FILTER = { songs: 'songs', artists: 'artists', albums: 'albums', eps: 'albums', playlists: 'playlists' };\n  var TAB_PLACEHOLDER = {\n    songs: 'Buscar músicas…', artists: 'Buscar artistas…', albums: 'Buscar álbuns…',\n    eps: 'Buscar EPs…', playlists: 'Buscar playlists…',\n    recent: 'Filtrar recentes…', favorites: 'Filtrar favoritos…'\n  };\n  var PLACEHOLDER_IMG = 'data:image/svg+xml;utf8,' + encodeURIComponent('<' +\n    'svg xmlns=\"http://www.w3.org/2000/svg\" width=\"80\" height=\"80\">' +\n    '<defs><linearGradient id=\"g\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\">' +\n    '<stop offset=\"0\" stop-color=\"#e52d3b\"/><stop offset=\"1\" stop-color=\"#52525b\"/>' +\n    '</linearGradient></defs><rect width=\"80\" height=\"80\" fill=\"#171926\"/>' +\n    '<circle cx=\"40\" cy=\"40\" r=\"20\" fill=\"url(#g)\" opacity=\"0.9\"/>' +\n    '<path d=\"M34 50V31l14-3v16\" stroke=\"#0b0c12\" stroke-width=\"3.5\" fill=\"none\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>' +\n    '<circle cx=\"32\" cy=\"51\" r=\"4.5\" fill=\"#0b0c12\"/><circle cx=\"46\" cy=\"47\" r=\"4.5\" fill=\"#0b0c12\"/></svg>');\n  var EQ_KEY = 'gun.eq.v1';\n  var EQ_DECK_BANDS = [\n    { key: 'low', label: 'LOW', freq: 250, type: 'lowshelf' },\n    { key: 'mid', label: 'MID', freq: 1000, type: 'peaking', q: 1 },\n    { key: 'high', label: 'HIGH', freq: 6000, type: 'highshelf' }\n  ];\n  var EQ_MASTER_BANDS = [\n    { key: 'b60', label: '60', freq: 60, type: 'lowshelf' },\n    { key: 'b230', label: '230', freq: 230, type: 'peaking', q: 0.8 },\n    { key: 'b910', label: '910', freq: 910, type: 'peaking', q: 0.8 },\n    { key: 'b3600', label: '3.6k', freq: 3600, type: 'peaking', q: 0.8 },\n    { key: 'b14000', label: '14k', freq: 14000, type: 'highshelf' }\n  ];\n\n  function $(id) { return document.getElementById(id); }\n  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }\n  function fmt(sec) {\n    if (!isFinite(sec) || sec < 0) return '0:00';\n    var s = Math.floor(sec);\n    var m = Math.floor(s / 60);\n    s = s % 60;\n    return m + ':' + (s < 10 ? '0' : '') + s;\n  }\n\n  var state = {\n    urls: {},\n    inflight: {},\n    cache: {},\n    visitor: '',\n    results: [],\n    activeDeck: 'A',\n    prefetchToken: 0,\n    mixer: { master: 0.8, faders: { A: 0.85, B: 0.85 }, cross: 0 },\n    output: { masterSink: 'default', cueSink: 'default', cueLevel: 0.8, cueDelayMs: 0, split: false, devices: [], ready: false },\n    eq: {\n      A: { low: 0, mid: 0, high: 0 },\n      B: { low: 0, mid: 0, high: 0 },\n      master: { b60: 0, b230: 0, b910: 0, b3600: 0, b14000: 0 }\n    },\n    libraryTab: 'songs',\n    query: '',\n    searchCache: {},\n    browse: null,\n    browseStack: [],\n    sectionExpanded: {},\n    recent: [],\n    favorites: [],\n    queue: [],\n    sets: [],\n    panelTab: 'library'\n  };\n\n  var audioGraph = null;\n  var cueGraph = null;\n\n  /* ---------------- latency proof instrumentation ---------------- */\n  var lat = (function () {\n    var seq = 0;\n    var records = [];\n    var active = {};\n    var startedAt = performance.now();\n    var benchRunning = false;\n\n    function round(v, digits) {\n      if (!isFinite(v)) return null;\n      var p = Math.pow(10, digits == null ? 3 : digits);\n      return Math.round(v * p) / p;\n    }\n    function now() { return performance.now(); }\n    function resourceCopy(e) {\n      var st = [];\n      if (e.serverTiming && e.serverTiming.length) {\n        for (var i = 0; i < e.serverTiming.length; i++) {\n          st.push({ name: e.serverTiming[i].name, duration: round(e.serverTiming[i].duration), description: e.serverTiming[i].description || '' });\n        }\n      }\n      return {\n        name: e.name,\n        startTime: round(e.startTime),\n        duration: round(e.duration),\n        requestStart: e.requestStart ? round(e.requestStart) : null,\n        responseStart: e.responseStart ? round(e.responseStart) : null,\n        responseEnd: e.responseEnd ? round(e.responseEnd) : null,\n        transferSize: e.transferSize || 0,\n        encodedBodySize: e.encodedBodySize || 0,\n        serverTiming: st\n      };\n    }\n    function resourcesFor(rec) {\n      var out = [];\n      if (!rec) return out;\n      var since = rec.startAbs - 20;\n      var until = (rec.endAbs || now()) + 80;\n      var tid = rec.meta && rec.meta.trackId ? rec.meta.trackId : '';\n      var enc = tid ? encodeURIComponent(tid) : '';\n      var skipStream = !!(rec.meta && rec.meta.cached);\n      var entries = performance.getEntriesByType('resource') || [];\n      for (var i = 0; i < entries.length; i++) {\n        var e = entries[i];\n        if (e.name.indexOf('/api/audio/') < 0 && e.name.indexOf('/api/stream/') < 0) continue;\n        if (enc && e.name.indexOf('/api/audio/' + enc) < 0 && e.name.indexOf('/api/stream/' + enc) < 0) continue;\n        if (skipStream && e.name.indexOf('/api/stream/') >= 0) continue;\n        var eStart = e.startTime || 0;\n        var eEnd = e.responseEnd || (eStart + (e.duration || 0));\n        // For load spans attribute only requests that start during the span.\n        // For play spans include any request overlapping it (already in-flight at click).\n        if (rec.kind !== 'play' && eStart < since - 5) continue;\n        if (eStart <= until && eEnd >= since) out.push(resourceCopy(e));\n      }\n      out.sort(function (a, b) { return (a.startTime || 0) - (b.startTime || 0); });\n      return out;\n    }\n    function begin(kind, meta) {\n      var rec = {\n        id: 'L' + (++seq),\n        kind: kind,\n        startAbs: now(),\n        endAbs: null,\n        marks: {},\n        meta: meta || {}\n      };\n      active[rec.id] = rec;\n      return rec;\n    }\n    function mark(rec, name, extra) {\n      if (!rec || rec.finished || rec.marks[name] != null) return;\n      rec.marks[name] = round(now() - rec.startAbs);\n      if (extra && typeof extra === 'object') {\n        Object.keys(extra).forEach(function (k) { rec.meta[k] = extra[k]; });\n      }\n    }\n    function finish(rec, outcome, extra) {\n      if (!rec || rec.finished) return rec;\n      rec.finished = true;\n      rec.endAbs = now();\n      rec.total_ms = round(rec.endAbs - rec.startAbs);\n      rec.outcome = outcome || 'ok';\n      if (extra && typeof extra === 'object') {\n        Object.keys(extra).forEach(function (k) { rec.meta[k] = extra[k]; });\n      }\n      if (audioGraph && audioGraph.ctx) {\n        var ctx = audioGraph.ctx;\n        rec.audio = {\n          state: ctx.state,\n          sampleRate: ctx.sampleRate,\n          base_latency_ms: round((ctx.baseLatency || 0) * 1000),\n          output_latency_ms: round((ctx.outputLatency || 0) * 1000)\n        };\n      }\n      delete active[rec.id];\n      records.push(rec);\n      if (records.length > 2000) records.splice(0, records.length - 2000);\n      if (!rec.meta.noRender) render();\n      return rec;\n    }\n    function startPlay(deck, trigger) {\n      if (!deck) return null;\n      if (deck.latPlay && !deck.latPlay.finished) finish(deck.latPlay, 'superseded');\n      var audio = deck.audio;\n      var rec = begin('play', {\n        deck: deck.id,\n        trackId: deck.track ? deck.track.id : '',\n        title: deck.track ? deck.track.title : '',\n        trigger: trigger || 'button',\n        readyState: audio.readyState,\n        preloaded: audio.readyState >= 2,\n        noRender: true\n      });\n      deck.latPlay = rec;\n      mark(rec, 'play_called');\n      return rec;\n    }\n    function watchSignal(deck, rec) {\n      if (!deck || !rec || rec.finished) return;\n      var pollStart = now();\n      var gd = audioGraph && audioGraph.decks && audioGraph.decks[deck.id];\n      var an = gd && gd.analyser;\n      var ctx = audioGraph && audioGraph.ctx;\n      var floatBuf = an && an.getFloatTimeDomainData ? new Float32Array(an.fftSize) : null;\n      var byteBuf = (!floatBuf && an) ? new Uint8Array(an.fftSize) : null;\n      var polls = 0;\n      function check() {\n        if (rec.finished || deck.latPlay !== rec) return;\n        var peak = 0;\n        if (an && floatBuf) {\n          an.getFloatTimeDomainData(floatBuf);\n          for (var i = 0; i < floatBuf.length; i++) {\n            var v = Math.abs(floatBuf[i]);\n            if (v > peak) peak = v;\n          }\n        } else if (an && byteBuf) {\n          an.getByteTimeDomainData(byteBuf);\n          for (var j = 0; j < byteBuf.length; j++) {\n            var b = Math.abs((byteBuf[j] - 128) / 128);\n            if (b > peak) peak = b;\n          }\n        }\n        polls += 1;\n        if (peak > 0.00001) {\n          rec.meta.signal_peak = round(peak, 4);\n          rec.meta.signal_polls = polls;\n          rec.meta.signal_poll_resolution_ms = round((now() - pollStart) / Math.max(1, polls));\n          rec.meta.audio_time_at_signal_s = round(deck.audio.currentTime, 3);\n          if (ctx) {\n            rec.meta.base_latency_ms = round((ctx.baseLatency || 0) * 1000);\n            rec.meta.output_latency_ms = round((ctx.outputLatency || 0) * 1000);\n          }\n          mark(rec, 'signal');\n          var device = (ctx ? (ctx.baseLatency || 0) + (ctx.outputLatency || 0) : 0) * 1000;\n          rec.meta.ttfa_signal_ms = rec.marks.signal;\n          rec.meta.ttfa_output_est_ms = round(rec.marks.signal + device);\n          finish(rec, 'signal');\n          return;\n        }\n        if (now() - rec.startAbs > 15000) {\n          finish(rec, 'timeout');\n          return;\n        }\n        setTimeout(check, 2);\n      }\n      setTimeout(check, 0);\n    }\n    function clear() {\n      records = [];\n      active = {};\n      render();\n    }\n    function stats(values) {\n      var arr = values.filter(function (v) { return typeof v === 'number' && isFinite(v); }).sort(function (a, b) { return a - b; });\n      if (!arr.length) return null;\n      function pct(p) {\n        var idx = (arr.length - 1) * p;\n        var lo = Math.floor(idx);\n        var hi = Math.ceil(idx);\n        return round(arr[lo] + (arr[hi] - arr[lo]) * (idx - lo), 2);\n      }\n      var sum = 0;\n      for (var i = 0; i < arr.length; i++) sum += arr[i];\n      return { n: arr.length, min: round(arr[0], 2), p50: pct(0.50), p95: pct(0.95), p99: pct(0.99), max: round(arr[arr.length - 1], 2), mean: round(sum / arr.length, 2) };\n    }\n    function report() {\n      var rows = [];\n      var buckets = {};\n      function add(metric, value, scenario) {\n        if (value == null || !isFinite(value)) return;\n        var key = (scenario || 'manual') + '|' + metric;\n        if (!buckets[key]) buckets[key] = { scenario: scenario || 'manual', metric: metric, values: [] };\n        buckets[key].values.push(value);\n      }\n      records.forEach(function (rec) {\n        var scenario = rec.meta.scenario || '';\n        if (rec.kind === 'load') {\n          if (rec.outcome !== 'ready') return;\n          var cached = !!rec.meta.cached;\n          var resolveMs = rec.meta.resolve_ms != null\n            ? rec.meta.resolve_ms\n            : (cached ? 0 : (rec.marks.resolve_start != null ? (rec.marks.url_ready != null ? rec.marks.url_ready - rec.marks.resolve_start : rec.marks.url_ready) : rec.marks.url_ready));\n          add('load.resolve_ms', resolveMs, scenario);\n          add('load.url_ready_ms', rec.marks.url_ready, scenario);\n          add('load.src_set_ms', rec.marks.src_set, scenario);\n          add('load.metadata_ms', rec.marks.loadedmetadata, scenario);\n          add('load.canplay_ms', rec.marks.canplay, scenario);\n          add('load.total_ms', rec.total_ms, scenario);\n          var res = resourcesFor(rec);\n          rec._resourceCount = res.length;\n          res.forEach(function (r) {\n            if (r.name.indexOf('/api/audio/') >= 0 && r.responseStart != null && r.requestStart != null) {\n              add('proxy.ttfb_ms', r.responseStart - r.requestStart, scenario);\n              add('proxy.download_ms', r.responseEnd - r.responseStart, scenario);\n            }\n            if (r.serverTiming && r.serverTiming.length) {\n              r.serverTiming.forEach(function (st) {\n                if (st.name === 'gun_proxy') add('proxy.server_upstream_ms', st.duration, scenario);\n                if (st.name === 'gun_resolve') add('resolve.server_ms', st.duration, scenario);\n              });\n            }\n            if (r.name.indexOf('/api/stream/') >= 0) {\n              add('resolve.fetch_duration_ms', r.duration, scenario);\n            }\n          });\n        } else if (rec.kind === 'play') {\n          if (rec.outcome !== 'signal') return;\n          var playRes = resourcesFor(rec);\n          var startedDuringPlay = playRes.filter(function (r) {\n            return r.startTime != null && rec.startAbs - 5 <= r.startTime && r.startTime <= (rec.endAbs || now()) + 5;\n          }).length;\n          add('play.new_requests', startedDuringPlay, scenario);\n          add('play.overlapping_requests', playRes.length, scenario);\n          add('play.playing_ms', rec.marks.playing, scenario);\n          add('play.ttfa_signal_ms', rec.marks.signal, scenario);\n          add('play.ttfa_output_est_ms', rec.meta.ttfa_output_est_ms, scenario);\n          add('device.base_latency_ms', rec.meta.base_latency_ms, scenario);\n          add('device.output_latency_ms', rec.meta.output_latency_ms, scenario);\n          if (rec.meta.signal_polls) add('play.signal_polls', rec.meta.signal_polls, scenario);\n        } else if (rec.kind === 'seek') {\n          if (rec.outcome !== 'seeked') return;\n          add('seek.seeked_ms', rec.marks.seeked != null ? rec.marks.seeked : rec.total_ms, scenario);\n        }\n      });\n      Object.keys(buckets).forEach(function (key) {\n        var b = buckets[key];\n        var s = stats(b.values);\n        if (s) rows.push(Object.assign({ scenario: b.scenario, metric: b.metric }, s));\n      });\n      rows.sort(function (a, b) {\n        var sc = String(a.scenario).localeCompare(String(b.scenario));\n        return sc !== 0 ? sc : String(a.metric).localeCompare(String(b.metric));\n      });\n      var ctx = audioGraph && audioGraph.ctx;\n      return {\n        generated_at: new Date().toISOString(),\n        env: {\n          user_agent: navigator.userAgent,\n          hardware_concurrency: navigator.hardwareConcurrency || null,\n          device_memory_gb: navigator.deviceMemory || null,\n          viewport: { width: window.innerWidth, height: window.innerHeight, dpr: window.devicePixelRatio || 1 },\n          audio_context: ctx ? { state: ctx.state, sampleRate: ctx.sampleRate, baseLatency_ms: round((ctx.baseLatency || 0) * 1000), outputLatency_ms: round((ctx.outputLatency || 0) * 1000) } : null,\n          url_cache_entries: Object.keys(state.cache || {}).length,\n          uptime_s: round((now() - startedAt) / 1000),\n          records: records.length\n        },\n        rows: rows,\n        records: records.map(function (rec) {\n          var out = {\n            id: rec.id, kind: rec.kind, outcome: rec.outcome, total_ms: rec.total_ms,\n            marks: rec.marks, meta: rec.meta, audio: rec.audio || null,\n            resources: resourcesFor(rec)\n          };\n          return out;\n        })\n      };\n    }\n    function fmtMs(v) {\n      if (v == null || !isFinite(v)) return '—';\n      if (v >= 1000) return (v / 1000).toFixed(2) + ' s';\n      return v.toFixed(v < 10 ? 2 : 1) + ' ms';\n    }\n    function render() {\n      if (!$('lat-table')) return;\n      var rep = report();\n      var e = rep.env;\n      var ctx = e.audio_context;\n      $('lat-env').textContent =\n        'AudioContext: ' + (ctx ? (ctx.state + ' · ' + ctx.sampleRate + ' Hz · base ' + fmtMs(ctx.baseLatency_ms) + ' + output ' + fmtMs(ctx.outputLatency_ms)) : 'indisponível') +\n        ' · cache de URL: ' + e.url_cache_entries + ' faixas · amostras: ' + e.records + ' · ' + e.user_agent;\n      var table = $('lat-table');\n      table.innerHTML = '';\n      if (!rep.rows.length) {\n        var tr = document.createElement('tr');\n        var td = document.createElement('td');\n        td.colSpan = 7; td.className = 'k'; td.textContent = 'Nenhuma medição ainda. Carregue/execute uma faixa e pressione ▶ (ou rode o benchmark).';\n        tr.appendChild(td); table.appendChild(tr);\n      } else {\n        var head = document.createElement('tr');\n        ['Métrica', 'n', 'p50', 'p95', 'p99', 'min', 'max'].forEach(function (label) {\n          var th = document.createElement('th'); th.textContent = label; head.appendChild(th);\n        });\n        table.appendChild(head);\n        function fmtCell(metric, v) {\n          if (v == null || !isFinite(v)) return '—';\n          if (metric === 'play.new_requests' || metric === 'play.overlapping_requests' || metric === 'play.signal_polls') return String(Math.round(v * 100) / 100);\n          return fmtMs(v);\n        }\n        rep.rows.forEach(function (row) {\n          var tr = document.createElement('tr');\n          var label = (row.scenario !== 'manual' ? row.scenario + ' · ' : '') + row.metric;\n          [label, String(row.n), fmtCell(row.metric, row.p50), fmtCell(row.metric, row.p95), fmtCell(row.metric, row.p99), fmtCell(row.metric, row.min), fmtCell(row.metric, row.max)].forEach(function (v, idx) {\n            var td = document.createElement('td');\n            if (idx === 0) td.className = 'k';\n            td.textContent = v;\n            tr.appendChild(td);\n          });\n          table.appendChild(tr);\n        });\n      }\n      var recent = records.slice(-8).reverse();\n      $('lat-recent').textContent = recent.length ? recent.map(function (rec) {\n        var parts = [rec.id, rec.kind, rec.meta.scenario || 'manual', rec.meta.deck || '', rec.meta.title || rec.meta.trackId || ''];\n        parts.push('total=' + fmtMs(rec.total_ms));\n        if (rec.kind === 'play') parts.push('signal=' + fmtMs(rec.marks.signal) + ' est_out=' + fmtMs(rec.meta.ttfa_output_est_ms));\n        if (rec.kind === 'load') parts.push('resolve=' + fmtMs(rec.marks.resolve_ms) + ' canplay=' + fmtMs(rec.marks.canplay));\n        return parts.join(' · ');\n      }).join('\\n') : 'Sem registros.';\n    }\n    function waitFor(pred, timeoutMs, label) {\n      return new Promise(function (resolve, reject) {\n        var t0 = now();\n        (function loop() {\n          var ok = false;\n          try { ok = pred(); } catch (e) { return reject(e); }\n          if (ok) return resolve(true);\n          if (now() - t0 > timeoutMs) return reject(new Error('timeout: ' + label));\n          setTimeout(loop, 8);\n        })();\n      });\n    }\n    async function pickTrack(overrideId) {\n      if (overrideId) {\n        if (decks.A && decks.A.track && decks.A.track.id === overrideId) return decks.A.track;\n        if (decks.B && decks.B.track && decks.B.track.id === overrideId) return decks.B.track;\n        return normalizeTrack({ id: overrideId, title: overrideId, artist: 'benchmark', album: '', duration: '', thumb: '' });\n      }\n      if (decks.A && decks.A.track) return decks.A.track;\n      if (decks.B && decks.B.track) return decks.B.track;\n      for (var i = 0; i < (state.results || []).length; i++) {\n        if (state.results[i] && state.results[i].kind === 'song') return itemToTrack(state.results[i]);\n      }\n      try {\n        var res = await fetch('/api/library/songs/queen');\n        var items = await res.json();\n        for (var j = 0; j < (items || []).length; j++) {\n          if (items[j] && items[j].kind === 'song') return itemToTrack(items[j]);\n        }\n      } catch (e) {}\n      return normalizeTrack({ id: 'DXB9oMH_n6c', title: 'Bohemian Rhapsody', artist: 'Queen', album: '', duration: '', thumb: '' });\n    }\n    async function benchmark(opts) {\n      opts = opts || {};\n      if (benchRunning) throw new Error('benchmark já está rodando');\n      benchRunning = true;\n      var coldRuns = opts.coldRuns != null ? opts.coldRuns : 3;\n      var warmRuns = opts.warmRuns != null ? opts.warmRuns : 10;\n      var cueRuns = opts.cueRuns != null ? opts.cueRuns : 5;\n      var deckId = opts.deck || 'A';\n      var deck = decks[deckId];\n      var statusEl = $('lat-status');\n      var dontClear = opts.keepRecords === true;\n      if (!dontClear) clear();\n      function status(msg) { if (statusEl) statusEl.textContent = msg; setStatus(msg); }\n      var track = null;\n      var audio = deck.audio;\n      var saved = { master: state.mixer.master, fader: state.mixer.faders[deckId], cross: state.mixer.cross };\n      try {\n        status('Benchmark: escolhendo faixa…');\n        track = await pickTrack(opts.trackId);\n        if (!track) throw new Error('nenhuma faixa disponível para benchmark');\n        // Make sure output isn't muted by user mixer settings; save and restore.\n        if (saved.master < 0.1) { state.mixer.master = 0.8; state.mixer.faders[deckId] = Math.max(0.85, state.mixer.faders[deckId]); state.mixer.cross = 0; }\n        if (state.mixer.faders[deckId] < 0.1) state.mixer.faders[deckId] = 0.85;\n        var cg = crossGains()[deckId];\n        if (cg < 0.1) { state.mixer.cross = 0; }\n        applyVolumes();\n        resumeAudio();\n        function resetDeck() {\n          try { audio.pause(); } catch (e) {}\n          deck.wantPlay = false;\n          deck.loading = false;\n          if (deck.latPlay && !deck.latPlay.finished) finish(deck.latPlay, 'bench_reset');\n          if (deck.latLoad && !deck.latLoad.finished) finish(deck.latLoad, 'bench_reset');\n          if (deck.latSeek && !deck.latSeek.finished) finish(deck.latSeek, 'bench_reset');\n          deck.latPlay = null;\n          deck.latLoad = null;\n          deck.latSeek = null;\n        }\n        async function oneRun(scenario, mode) {\n          mode = mode || {};\n          resetDeck();\n          deck.benchScenario = scenario;\n          loadTrack(deckId, track, false, false);\n          var loadRec = deck.latLoad;\n          if (loadRec) { loadRec.meta.scenario = scenario; loadRec.meta.noRender = true; loadRec.meta.title = track.title; }\n          await waitFor(function () { return loadRec && loadRec.finished; }, 30000, 'load ' + scenario);\n          await waitFor(function () { return audio.readyState >= 2; }, 10000, 'readyState ' + scenario);\n          if (mode.cue && isFinite(audio.duration) && audio.duration > 10) {\n            deck.latSeek = null;\n            audio.currentTime = Math.min(30, audio.duration * 0.25);\n            await waitFor(function () { return deck.latSeek && deck.latSeek.finished; }, 8000, 'cue seek ' + scenario);\n            await new Promise(function (r) { setTimeout(r, 60); });\n          }\n          var playRec = startPlay(deck, 'benchmark');\n          playRec.meta.scenario = scenario;\n          playRec.meta.noRender = true;\n          playRec.meta.title = track.title;\n          playRec.meta.cue = !!mode.cue;\n          deck.wantPlay = true;\n          audio.preload = 'auto';\n          try {\n            await audio.play();\n          } catch (err) {\n            finish(playRec, 'play_error', { error: String(err && err.name || err) });\n            throw err;\n          }\n          await waitFor(function () { return playRec.finished; }, 20000, 'signal ' + scenario);\n          if (mode.seek && isFinite(audio.duration) && audio.duration > 10) {\n            deck.latSeek = null;\n            audio.currentTime = Math.min(30, audio.duration * 0.25);\n            await waitFor(function () { return deck.latSeek && deck.latSeek.finished; }, 8000, 'seek ' + scenario);\n          }\n          try { audio.pause(); } catch (e) {}\n          deck.wantPlay = false;\n          await new Promise(function (r) { setTimeout(r, 80); });\n          return { loadRec: loadRec, playRec: playRec };\n        }\n        status('Benchmark: ' + coldRuns + ' COLD + ' + warmRuns + ' WARM + ' + cueRuns + ' CUED em \"' + track.title + '\"…');\n        for (var c = 0; c < coldRuns; c++) {\n          deleteCached(track.id);\n          status('Benchmark COLD ' + (c + 1) + '/' + coldRuns + ' — \"' + track.title + '\"…');\n          await oneRun('bench_cold', {});\n        }\n        deleteCached(track.id);\n        await resolveUrl(track);\n        for (var w = 0; w < warmRuns; w++) {\n          status('Benchmark WARM ' + (w + 1) + '/' + warmRuns + ' — \"' + track.title + '\"…');\n          await oneRun('bench_warm', { seek: true });\n        }\n        for (var q = 0; q < cueRuns; q++) {\n          status('Benchmark CUED ' + (q + 1) + '/' + cueRuns + ' — \"' + track.title + '\"…');\n          await oneRun('bench_cue', { cue: true });\n        }\n        // restore saved mixer state\n        state.mixer.master = saved.master;\n        state.mixer.faders[deckId] = saved.fader;\n        state.mixer.cross = saved.cross;\n        applyVolumes();\n        status('Benchmark concluído: ' + coldRuns + ' cold + ' + warmRuns + ' warm + ' + cueRuns + ' cued (veja a tabela).');\n        render();\n        return report();\n      } catch (err) {\n        status('Benchmark interrompido: ' + (err && err.message ? err.message : err));\n        render();\n        throw err;\n      } finally {\n        state.mixer.master = saved.master;\n        state.mixer.faders[deckId] = saved.fader;\n        state.mixer.cross = saved.cross;\n        applyVolumes();\n        try { if (!audio.paused) audio.pause(); } catch (e) {}\n        deck.wantPlay = false;\n        benchRunning = false;\n        deck.benchScenario = '';\n      }\n    }\n    return {\n      begin: begin, mark: mark, finish: finish, resourcesFor: resourcesFor,\n      startPlay: startPlay, watchSignal: watchSignal, report: report, render: render,\n      clear: clear, benchmark: benchmark, fmtMs: fmtMs,\n      get active() { return active; },\n      get records() { return records; },\n      isBenchRunning: function () { return benchRunning; }\n    };\n  })();\n\n  function setStatus(msg) { $('status').textContent = msg; }\n\n  /* ---------------- URL cache + resolve ---------------- */\n  function loadCache() {\n    try {\n      var raw = localStorage.getItem(CACHE_KEY);\n      if (!raw) { state.cache = {}; return; }\n      var data = JSON.parse(raw);\n      var now = Date.now();\n      var out = {};\n      var keys = Object.keys(data);\n      for (var i = 0; i < keys.length; i++) {\n        var k = keys[i];\n        var e = data[k];\n        if (e && typeof e.url === 'string' && now - e.ts < CACHE_TTL) out[k] = e;\n      }\n      state.cache = out;\n      saveCache();\n    } catch (e) { state.cache = {}; }\n  }\n  function saveCache() {\n    try {\n      var keys = Object.keys(state.cache);\n      if (keys.length > 60) {\n        keys.sort(function (a, b) { return state.cache[a].ts - state.cache[b].ts; });\n        for (var i = 0; i < keys.length - 60; i++) delete state.cache[keys[i]];\n      }\n      localStorage.setItem(CACHE_KEY, JSON.stringify(state.cache));\n    } catch (e) {}\n  }\n  function deleteCached(id) {\n    delete state.urls[id];\n    delete state.cache[id];\n    saveCache();\n    updateCachePill();\n  }\n  function cachedUrl(id) {\n    if (state.urls[id]) return state.urls[id];\n    var e = state.cache[id];\n    if (e && Date.now() - e.ts < CACHE_TTL) {\n      state.urls[id] = e.url;\n      return e.url;\n    }\n    return '';\n  }\n  function updateCachePill() {\n    $('cache-pill').textContent = 'cache ' + Object.keys(state.cache).length;\n    var items = document.querySelectorAll('#results .result');\n    for (var i = 0; i < items.length; i++) {\n      var id = items[i].getAttribute('data-id');\n      var kind = items[i].getAttribute('data-kind') || 'song';\n      if (kind === 'song' && id && cachedUrl(id)) items[i].classList.add('ready');\n      else items[i].classList.remove('ready');\n    }\n  }\n  function resolveUrl(track, latRec) {\n    var id = track.id;\n    var have = cachedUrl(id);\n    if (have) {\n      if (latRec) { latRec.meta.cached = true; latRec.meta.resolve_ms = 0; lat.mark(latRec, 'cache_hit'); }\n      return Promise.resolve(have);\n    }\n    if (latRec) latRec.meta.cached = false;\n    if (state.inflight[id]) {\n      if (latRec) { latRec.meta.inflight = true; lat.mark(latRec, 'inflight_wait'); }\n      return state.inflight[id].then(function (u) {\n        if (latRec) lat.mark(latRec, 'url_ready');\n        return u;\n      });\n    }\n    var resolveStart = performance.now();\n    if (latRec) lat.mark(latRec, 'resolve_start');\n    var streamUrl = '/api/stream/' + encodeURIComponent(id);\n    if (state.visitor) streamUrl += '?v=' + encodeURIComponent(state.visitor);\n    var p = fetch(streamUrl).then(function (res) {\n      if (latRec) {\n        latRec.meta.resolve_http_status = res.status;\n        var st = res.headers && res.headers.get ? res.headers.get('server-timing') : '';\n        if (st) latRec.meta.resolve_server_timing = st;\n      }\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (data) {\n      if (!data || !data.url) throw new Error('URL de áudio ausente');\n      if (typeof data.visitor === 'string' && data.visitor) {\n        state.visitor = data.visitor;\n        try { localStorage.setItem(VISITOR_KEY, data.visitor); } catch (e) {}\n      }\n      state.urls[id] = data.url;\n      state.cache[id] = { url: data.url, ts: Date.now() };\n      saveCache();\n      updateCachePill();\n      if (latRec) {\n        latRec.meta.cached = false;\n        latRec.meta.resolve_ms = Math.round((performance.now() - resolveStart) * 1000) / 1000;\n        if (data.source) latRec.meta.resolve_source = data.source;\n        lat.mark(latRec, 'url_ready');\n      }\n      return data.url;\n    });\n    state.inflight[id] = p;\n    p.catch(function () {}).then(function () { delete state.inflight[id]; });\n    return p;\n  }\n  function prefetchResults(tracks) {\n    var token = ++state.prefetchToken;\n    var queue = tracks.slice(0, PREFETCH_LIMIT);\n    var i = 0;\n    function nextOne() {\n      if (token !== state.prefetchToken || i >= queue.length) return;\n      var t = queue[i++];\n      if (cachedUrl(t.id)) { nextOne(); return; }\n      resolveUrl(t).catch(function () {}).then(function () {\n        if (token !== state.prefetchToken) return;\n        nextOne();\n      });\n    }\n    nextOne();\n  }\n\n  /* ---------------- decks ---------------- */\n  var decks = {};\n\n  function makeDeck(id) {\n    var audio = $('audio-' + id);\n    var cueAudio = new Audio();\n    cueAudio.preload = 'metadata';\n    cueAudio.volume = 1;\n    cueAudio.hidden = true;\n    document.body.appendChild(cueAudio);\n    var deck = {\n      id: id,\n      audio: audio,\n      cueAudio: cueAudio,\n      pfl: false,\n      title: '',\n      track: null,\n      loading: false,\n      reqId: 0,\n      retried: 0,\n      wantPlay: false,\n      bank: 'cue',\n      cues: [null, null, null, null, null, null, null, null],\n      cuePoint: 0,\n      loop: null,\n      seeking: false,\n      seed: 1,\n      lastWave: 0\n    };\n    decks[id] = deck;\n\n    audio.volume = 0;\n    audio.addEventListener('play', function () {\n      deck.loading = false;\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('playing', function () {\n      if (deck.latLoad) lat.mark(deck.latLoad, 'playing');\n      if (deck.latPlay && !deck.latPlay.finished) {\n        lat.mark(deck.latPlay, 'playing');\n        lat.watchSignal(deck, deck.latPlay);\n      }\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('pause', function () {\n      if (deck.loading === false) audio.preload = 'none';\n      if (deck.latPlay && !deck.latPlay.finished) {\n        lat.mark(deck.latPlay, 'paused');\n        lat.finish(deck.latPlay, 'paused');\n      }\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('ended', function () {\n      if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'ended');\n      deck.loop = null;\n      deck.wantPlay = false;\n      renderPads(deck);\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('loadstart', function () {\n      if (deck.latLoad) lat.mark(deck.latLoad, 'loadstart');\n    });\n    audio.addEventListener('loadedmetadata', function () {\n      if (deck.latLoad) lat.mark(deck.latLoad, 'loadedmetadata');\n      $('duration-' + id).textContent = fmt(audio.duration);\n      renderWave(deck);\n    });\n    audio.addEventListener('canplay', function () {\n      if (deck.latLoad) {\n        lat.mark(deck.latLoad, 'canplay');\n        if (!deck.latLoad.finished) lat.finish(deck.latLoad, 'ready');\n      }\n    });\n    audio.addEventListener('seeking', function () {\n      if (deck.latSeek && !deck.latSeek.finished) lat.finish(deck.latSeek, 'superseded');\n      deck.latSeek = lat.begin('seek', {\n        deck: id, trackId: deck.track ? deck.track.id : '',\n        title: deck.track ? deck.track.title : '', scenario: deck.benchScenario || '', noRender: true\n      });\n    });\n    audio.addEventListener('seeked', function () {\n      if (deck.latSeek && !deck.latSeek.finished) {\n        lat.mark(deck.latSeek, 'seeked');\n        lat.finish(deck.latSeek, 'seeked');\n      }\n    });\n    audio.addEventListener('waiting', function () {\n      if (deck.latPlay) lat.mark(deck.latPlay, 'waiting');\n    });\n    audio.addEventListener('error', function () {\n      if (!audio.src) return;\n      var t = deck.track;\n      if (t && deck.retried < 1) {\n        deck.retried += 1;\n        if (deck.latLoad) lat.mark(deck.latLoad, 'retry');\n        deleteCached(t.id);\n        loadTrack(id, t, true, deck.wantPlay);\n        return;\n      }\n      if (deck.latLoad && !deck.latLoad.finished) lat.finish(deck.latLoad, 'error', { error: 'audio_error' });\n      if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'error', { error: 'audio_error' });\n      deck.loading = false;\n      setDeckState(deck, 'error', 'erro');\n      setStatus('Erro ao carregar \"' + (deck.title || 'faixa') + '\".');\n    });\n    audio.addEventListener('play', function () {\n      if (deck.pfl) startCue(deck);\n    });\n    audio.addEventListener('pause', function () {\n      pauseCue(deck);\n    });\n    audio.addEventListener('ended', function () {\n      pauseCue(deck);\n    });\n    audio.addEventListener('seeked', function () {\n      if (deck.pfl) syncCuePosition(deck);\n    });\n    audio.addEventListener('ratechange', function () {\n      if (deck.cueAudio) deck.cueAudio.playbackRate = audio.playbackRate || 1;\n    });\n    $('play-' + id).addEventListener('click', function () { togglePlay(deck); });\n    $('cue-' + id).addEventListener('click', function (ev) { cueAction(deck, ev); });\n    $('pfl-' + id).addEventListener('click', function () { setPfl(deck, !deck.pfl); });\n    $('tempo-' + id).addEventListener('input', function () {\n      var v = parseFloat($('tempo-' + id).value);\n      audio.playbackRate = v;\n      $('tempo-val-' + id).textContent = ((v - 1) * 100).toFixed(1) + '%';\n    });\n    $('tempo-' + id).addEventListener('dblclick', function () {\n      $('tempo-' + id).value = '1';\n      audio.playbackRate = 1;\n      $('tempo-val-' + id).textContent = '0.0%';\n    });\n    $('seek-' + id).addEventListener('input', function () {\n      if (!isFinite(audio.duration) || audio.duration <= 0) return;\n      audio.currentTime = (parseInt($('seek-' + id).value, 10) / 1000) * audio.duration;\n      renderWave(deck, true);\n    });\n    $('seek-' + id).addEventListener('pointerdown', function () { deck.seeking = true; });\n    window.addEventListener('pointerup', function () { deck.seeking = false; });\n    $('wave-' + id).addEventListener('click', function (ev) {\n      if (!isFinite(audio.duration) || audio.duration <= 0) return;\n      var rect = this.getBoundingClientRect();\n      audio.currentTime = clamp((ev.clientX - rect.left) / rect.width, 0, 1) * audio.duration;\n      renderWave(deck, true);\n    });\n    $('deck-' + id).addEventListener('pointerdown', function () { setActiveDeck(id); });\n    var tabs = document.querySelectorAll('.pads-tabs[data-deck=\"' + id + '\"] .tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].addEventListener('click', function (ev) {\n        deck.bank = ev.currentTarget.getAttribute('data-bank');\n        var all = document.querySelectorAll('.pads-tabs[data-deck=\"' + id + '\"] .tab');\n        for (var j = 0; j < all.length; j++) all[j].classList.toggle('active', all[j] === ev.currentTarget);\n        $('pads-hint-' + id).textContent = deck.bank === 'cue'\n          ? 'Vazio: marca · clique: pula · dir.: limpa'\n          : 'Clique: ativa loop · clique de novo: desliga';\n        renderPads(deck);\n      });\n    }\n    renderPads(deck);\n    return deck;\n  }\n\n  function setActiveDeck(id) {\n    state.activeDeck = id;\n    $('deck-A').classList.toggle('active', id === 'A');\n    $('deck-B').classList.toggle('active', id === 'B');\n  }\n\n  function setDeckState(deck, cls, text) {\n    var el = $('state-' + deck.id);\n    if (el) el.textContent = text;\n    var root = $('deck-' + deck.id);\n    root.classList.remove('loading', 'playing', 'error');\n    if (cls) root.classList.add(cls);\n  }\n  function updateDeckUI(deck) {\n    var a = deck.audio;\n    var title = $('title-' + deck.id);\n    var artist = $('artist-' + deck.id);\n    if (deck.track) {\n      title.textContent = deck.track.title;\n      artist.textContent = deck.track.artist || deck.track.subtitle || '';\n    } else {\n      title.textContent = 'Nenhuma faixa';\n      artist.textContent = 'Carregue uma música da biblioteca';\n    }\n    var btn = $('play-' + deck.id);\n    btn.textContent = deck.loading ? '…' : (a.paused ? '▶' : '⏸');\n    btn.classList.toggle('waiting', deck.loading);\n    var cls = deck.loading ? 'loading' : (a.paused ? '' : 'playing');\n    var text = deck.loading ? 'resolvendo' : (a.paused ? (deck.track ? 'pronta' : 'idle') : 'tocando');\n    if ($('deck-' + deck.id).classList.contains('error')) { cls = 'error'; text = 'erro'; }\n    setDeckState(deck, cls, text);\n    if (typeof updateMiniBar === 'function') updateMiniBar();\n  }\n\n  function hashSeed(s) {\n    var h = 2166136261;\n    for (var i = 0; i < s.length; i++) {\n      h ^= s.charCodeAt(i);\n      h = Math.imul(h, 16777619);\n    }\n    return h >>> 0;\n  }\n\n  function renderWave(deck, force) {\n    var canvas = $('wave-' + deck.id);\n    if (!canvas) return;\n    var now = Date.now();\n    if (!force && now - deck.lastWave < 50) return;\n    deck.lastWave = now;\n    var rect = canvas.getBoundingClientRect();\n    if (rect.width < 10 || rect.height < 10) return;\n    var dpr = window.devicePixelRatio || 1;\n    if (canvas.width !== Math.round(rect.width * dpr) || canvas.height !== Math.round(rect.height * dpr)) {\n      canvas.width = Math.round(rect.width * dpr);\n      canvas.height = Math.round(rect.height * dpr);\n    }\n    var ctx = canvas.getContext('2d');\n    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);\n    ctx.clearRect(0, 0, rect.width, rect.height);\n\n    var a = deck.audio;\n    var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n    var prog = dur > 0 ? clamp(a.currentTime / dur, 0, 1) : 0;\n    var isB = deck.id === 'B';\n    var accent = isB ? '199, 199, 204' : '229, 45, 59';\n    var accent2 = isB ? '229, 229, 234' : '255, 92, 104';\n\n    var bars = Math.max(36, Math.floor(rect.width / 5));\n    var seed = deck.seed;\n    var rnd = function () {\n      seed ^= seed << 13; seed >>>= 0;\n      seed ^= seed >>> 17;\n      seed ^= seed << 5; seed >>>= 0;\n      return (seed >>> 0) / 4294967296;\n    };\n    var bw = rect.width / bars;\n    var mid = rect.height / 2;\n    var maxH = rect.height * 0.40;\n    for (var i = 0; i < bars; i++) {\n      var r = rnd();\n      var shape = 0.35 + 0.65 * Math.abs(Math.sin((i / bars) * Math.PI * 2 * 1.7 + (deck.seed % 10)));\n      var h = Math.max(2, (0.18 + 0.82 * r) * shape * maxH);\n      var x = i * bw;\n      var played = dur > 0 && (i / bars) < prog;\n      var grad = ctx.createLinearGradient(0, mid - h, 0, mid + h);\n      if (played) {\n        grad.addColorStop(0, 'rgba(' + accent2 + ',0.95)');\n        grad.addColorStop(0.5, 'rgba(' + accent + ',0.95)');\n        grad.addColorStop(1, 'rgba(' + accent2 + ',0.7)');\n      } else {\n        grad.addColorStop(0, 'rgba(90, 90, 96, 0.55)');\n        grad.addColorStop(0.5, 'rgba(62, 62, 68, 0.42)');\n        grad.addColorStop(1, 'rgba(90, 90, 96, 0.30)');\n      }\n      ctx.fillStyle = grad;\n      ctx.beginPath();\n      var pad = Math.max(0.6, bw * 0.22);\n      ctx.roundRect ? ctx.roundRect(x + pad, mid - h, Math.max(1, bw - pad * 2), h * 2, 2) : ctx.rect(x + pad, mid - h, Math.max(1, bw - pad * 2), h * 2);\n      ctx.fill();\n    }\n    // center line\n    ctx.fillStyle = 'rgba(255,255,255,0.07)';\n    ctx.fillRect(0, mid - 0.5, rect.width, 1);\n    // cue point marker\n    if (dur > 0 && deck.cuePoint > 0) {\n      var cx = (deck.cuePoint / dur) * rect.width;\n      ctx.fillStyle = 'rgba(245, 197, 66, 0.9)';\n      ctx.fillRect(cx, 0, 1.5, 8);\n    }\n    // hot cue markers\n    for (var c = 0; c < deck.cues.length; c++) {\n      if (deck.cues[c] == null || dur <= 0) continue;\n      var mx = (deck.cues[c] / dur) * rect.width;\n      ctx.fillStyle = 'rgba(' + accent2 + ',0.85)';\n      ctx.fillRect(mx, rect.height - 8, 2, 8);\n    }\n    // playhead\n    if (dur > 0) {\n      var px = prog * rect.width;\n      ctx.fillStyle = isB ? 'rgba(229, 45, 59, 0.95)' : 'rgba(255,255,255,0.92)';\n      ctx.fillRect(px - 1, 0, 2, rect.height);\n    }\n  }\n\n  function renderPads(deck) {\n    var host = $('pads-' + deck.id);\n    if (!host) return;\n    host.innerHTML = '';\n    for (var i = 0; i < 8; i++) {\n      var btn = document.createElement('button');\n      btn.type = 'button';\n      btn.className = 'pad';\n      btn.setAttribute('data-pad', String(i));\n      var label = document.createElement('span');\n      label.className = 'p-label';\n      var sub = document.createElement('span');\n      sub.className = 'p-sub';\n      if (deck.bank === 'cue') {\n        label.textContent = 'C' + (i + 1);\n        var c = deck.cues[i];\n        if (c != null) { btn.classList.add('set'); sub.textContent = fmt(c); }\n        else sub.textContent = '—';\n      } else {\n        var dur = LOOP_LENGTHS[i];\n        label.textContent = dur < 1 ? (dur === 0.5 ? '½s' : dur + 's') : dur + 's';\n        var active = deck.loop && Math.abs(deck.loop.duration - dur) < 0.001;\n        if (active) btn.classList.add('active');\n        sub.textContent = active ? 'ON' : 'loop';\n      }\n      btn.appendChild(label);\n      btn.appendChild(sub);\n      (function (idx) {\n        btn.addEventListener('click', function (ev) {\n          if (deck.bank === 'cue') triggerCue(deck, idx, ev.shiftKey);\n          else toggleLoop(deck, LOOP_LENGTHS[idx]);\n        });\n        btn.addEventListener('contextmenu', function (ev) {\n          ev.preventDefault();\n          if (deck.bank === 'cue') {\n            deck.cues[idx] = null;\n            renderPads(deck);\n            renderWave(deck, true);\n            setStatus('Hot cue C' + (idx + 1) + ' apagado (deck ' + deck.id + ').');\n          } else {\n            deck.loop = null;\n            renderPads(deck);\n            setStatus('Loop desligado (deck ' + deck.id + ').');\n          }\n        });\n      })(i);\n      host.appendChild(btn);\n    }\n  }\n\n  function triggerCue(deck, idx, clear) {\n    if (!deck.audio.src) return;\n    if (clear) {\n      deck.cues[idx] = null;\n      renderPads(deck);\n      renderWave(deck, true);\n      return;\n    }\n    if (deck.cues[idx] == null) {\n      deck.cues[idx] = deck.audio.currentTime;\n      renderPads(deck);\n      renderWave(deck, true);\n      setStatus('Hot cue C' + (idx + 1) + ' marcado em ' + fmt(deck.cues[idx]) + ' (deck ' + deck.id + ').');\n    } else {\n      deck.audio.currentTime = deck.cues[idx];\n      if (deck.audio.paused) {\n        deck.wantPlay = true;\n        lat.startPlay(deck, 'hotcue');\n        deck.audio.preload = 'auto';\n        deck.audio.play().catch(function () {\n          deck.wantPlay = false;\n          if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'play_error', { error: 'hotcue_play_failed' });\n        });\n      }\n      renderWave(deck, true);\n    }\n  }\n\n  function toggleLoop(deck, dur) {\n    if (!deck.audio.src) return;\n    if (deck.loop && Math.abs(deck.loop.duration - dur) < 0.001) {\n      deck.loop = null;\n      setStatus('Loop desligado (deck ' + deck.id + ').');\n    } else {\n      var start = deck.audio.currentTime;\n      deck.loop = { start: start, end: start + dur, duration: dur };\n      setStatus('Loop de ' + dur + 's ativo (deck ' + deck.id + ').');\n    }\n    renderPads(deck);\n    renderWave(deck, true);\n  }\n\n  function loadTrack(id, track, isRetry, autoPlay) {\n    resumeAudio();\n    var deck = decks[id];\n    var audio = deck.audio;\n    var req = ++deck.reqId;\n    if (!isRetry) {\n      deck.retried = 0;\n      deck.wantPlay = !!autoPlay;\n      if (deck.latLoad && !deck.latLoad.finished) lat.finish(deck.latLoad, 'superseded');\n      deck.latLoad = lat.begin('load', {\n        deck: id, trackId: track ? track.id : '', title: track ? track.title : '',\n        cached: !!(track && cachedUrl(track.id)), noRender: true\n      });\n    }\n    track = normalizeTrack(track);\n    var latLoad = deck.latLoad || (deck.latLoad = lat.begin('load', {\n      deck: id, trackId: track.id, title: track.title, cached: !!cachedUrl(track.id), noRender: true\n    }));\n    latLoad.meta.trackId = track.id;\n    latLoad.meta.title = track.title;\n    if (cachedUrl(track.id)) latLoad.meta.cached = true;\n    deck.track = track;\n    deck.title = track.title;\n    if (!isRetry) addToHistory(track);\n    updateDeckFav(id);\n    deck.loading = true;\n    deck.cues = [null, null, null, null, null, null, null, null];\n    deck.cuePoint = 0;\n    deck.loop = null;\n    deck.seed = hashSeed(track.id) || 1;\n    audio.pause();\n    audio.removeAttribute('src');\n    audio.load();\n    if (deck.cueAudio) {\n      try { deck.cueAudio.pause(); } catch (e) {}\n      deck.cueAudio.removeAttribute('src');\n      deck.cueAudio.load();\n      deck.cueAudio.volume = cueGraph ? 1 : clamp(state.output.cueLevel, 0, 1);\n    }\n    $('elapsed-' + id).textContent = '0:00';\n    $('duration-' + id).textContent = '0:00';\n    $('seek-' + id).value = '0';\n    var cover = $('cover-' + id);\n    cover.classList.remove('empty');\n    cover.src = thumbSrc(track.thumb) || fallbackThumb(track.id);\n    cover.onerror = function () {\n      if (cover.src.indexOf('i.ytimg.com') < 0) {\n        cover.src = fallbackThumb(track.id);\n      } else {\n        cover.onerror = null;\n        cover.classList.add('empty');\n      }\n    };\n    setActiveDeck(id);\n    updateDeckUI(deck);\n    setDeckState(deck, 'loading', 'resolvendo');\n    renderPads(deck);\n    renderWave(deck, true);\n    setStatus('Carregando \"' + track.title + '\" no deck ' + id + '…');\n    resolveUrl(track, latLoad).then(function (url) {\n      if (req !== deck.reqId) return;\n      lat.mark(latLoad, 'url_ready');\n      audio.preload = 'metadata';\n      audio.src = proxySrc(track.id, url);\n      lat.mark(latLoad, 'src_set');\n      audio.playbackRate = parseFloat($('tempo-' + id).value);\n      if (deck.cueAudio) {\n        deck.cueAudio.src = audio.src;\n        deck.cueAudio.preload = deck.pfl ? 'auto' : 'metadata';\n        deck.cueAudio.playbackRate = audio.playbackRate || 1;\n        deck.cueAudio.volume = cueGraph ? 1 : clamp(state.output.cueLevel, 0, 1);\n        deck.cueAudio.load();\n      }\n      applyVolumes();\n      audio.load();\n      if (!deck.wantPlay) {\n        deck.loading = false;\n        updateDeckUI(deck);\n        renderWave(deck, true);\n        setStatus('Deck ' + id + ' carregado com \"' + track.title + '\" — pressione ▶ ou CUE para tocar.');\n        return;\n      }\n      var autoPlayRec = lat.startPlay(deck, 'autoplay');\n      autoPlayRec.meta.trackId = track.id;\n      autoPlayRec.meta.title = track.title;\n      audio.preload = 'auto';\n      return audio.play().then(function () {\n        if (req !== deck.reqId) return;\n        deck.loading = false;\n        updateDeckUI(deck);\n        renderWave(deck, true);\n        setStatus('Deck ' + id + ' tocando \"' + track.title + '\".');\n      }).catch(function (err) {\n        if (req !== deck.reqId) return;\n        if (err && err.name === 'AbortError') return;\n        if (autoPlayRec && !autoPlayRec.finished) lat.finish(autoPlayRec, 'play_error', { error: String(err && err.name || err) });\n        deck.loading = false;\n        deck.wantPlay = false;\n        updateDeckUI(deck);\n        if (err && err.name === 'NotAllowedError') {\n          setStatus('Deck ' + id + ' pronto — clique em ▶ para tocar.');\n        } else {\n          setStatus('Não foi possível tocar \"' + track.title + '\": ' + (err && err.message ? err.message : 'erro de áudio'));\n        }\n      });\n    }).catch(function (err) {\n      if (req !== deck.reqId) return;\n      lat.finish(latLoad, 'error', { error: String(err && err.message || err) });\n      deck.loading = false;\n      setDeckState(deck, 'error', 'erro');\n      $('play-' + id).textContent = '▶';\n      setStatus('Não foi possível carregar \"' + track.title + '\": ' + (err && err.message ? err.message : 'falha na resolução'));\n    });\n  }\n\n  function togglePlay(deck) {\n    resumeAudio();\n    var audio = deck.audio;\n    if (!audio.src || deck.loading) return;\n    if (audio.paused) {\n      deck.wantPlay = true;\n      lat.startPlay(deck, 'button');\n      audio.preload = 'auto';\n      audio.play().then(function () { updateDeckUI(deck); }).catch(function (err) {\n        deck.wantPlay = false;\n        if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'play_error', { error: String(err && err.name || err) });\n        setStatus('Play bloqueado: ' + err.message);\n      });\n    } else {\n      deck.wantPlay = false;\n      audio.pause();\n    }\n  }\n\n  function cueAction(deck, ev) {\n    var audio = deck.audio;\n    if (!audio.src) return;\n    if (ev && ev.shiftKey) {\n      deck.cuePoint = audio.currentTime;\n      renderWave(deck, true);\n      setStatus('Cue point do deck ' + deck.id + ' em ' + fmt(deck.cuePoint) + '.');\n      return;\n    }\n    if (!audio.paused) {\n      deck.wantPlay = false;\n      audio.pause();\n      audio.currentTime = deck.cuePoint;\n    } else {\n      deck.wantPlay = true;\n      audio.currentTime = deck.cuePoint;\n      lat.startPlay(deck, 'cue');\n      audio.preload = 'auto';\n      audio.play().catch(function () {\n        deck.wantPlay = false;\n        if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'play_error', { error: 'cue_play_failed' });\n      });\n    }\n    renderWave(deck, true);\n  }\n\n  /* ---------------- multi-output: master + cue/phones ---------------- */\n  function loadOutputPrefs() {\n    try {\n      var raw = localStorage.getItem(OUTPUT_KEY);\n      if (!raw) return;\n      var data = JSON.parse(raw);\n      if (data && typeof data === 'object') {\n        if (typeof data.masterSink === 'string' && data.masterSink) state.output.masterSink = data.masterSink;\n        if (typeof data.cueSink === 'string' && data.cueSink) state.output.cueSink = data.cueSink;\n        var lvl = parseFloat(data.cueLevel);\n        if (isFinite(lvl)) state.output.cueLevel = clamp(lvl, 0, 1);\n        var dly = parseFloat(data.cueDelayMs);\n        if (isFinite(dly)) state.output.cueDelayMs = clamp(dly, -150, 150);\n        if (typeof data.split === 'boolean') state.output.split = data.split;\n      }\n    } catch (e) {}\n  }\n  function saveOutputPrefs() {\n    try {\n      localStorage.setItem(OUTPUT_KEY, JSON.stringify({\n        masterSink: state.output.masterSink,\n        cueSink: state.output.cueSink,\n        cueLevel: state.output.cueLevel,\n        cueDelayMs: state.output.cueDelayMs,\n        split: !!state.output.split\n      }));\n    } catch (e) {}\n  }\n  function isDefaultSink(id) { return !id || id === 'default'; }\n  function sinkExists(id) {\n    if (isDefaultSink(id)) return true;\n    for (var i = 0; i < state.output.devices.length; i++) {\n      if (state.output.devices[i].deviceId === id) return true;\n    }\n    return false;\n  }\n  function sinkLabel(id) {\n    if (isDefaultSink(id)) return 'Padrão do sistema';\n    for (var i = 0; i < state.output.devices.length; i++) {\n      if (state.output.devices[i].deviceId === id) return state.output.devices[i].label || ('Saída ' + (i + 1));\n    }\n    return 'Saída salva';\n  }\n  function outputSummary() {\n    var m = sinkLabel(state.output.masterSink);\n    if (state.output.split) return 'SPLIT M→L · F→R · saída: ' + m;\n    var c = sinkLabel(state.output.cueSink);\n    var same = state.output.masterSink === state.output.cueSink;\n    return 'M: ' + m + ' · F: ' + c + (same ? ' (mesma saída)' : '');\n  }\n  function updateCueLevelUI() {\n    var range = $('cue-level');\n    if (range) range.value = String(state.output.cueLevel);\n    var val = $('cue-level-val');\n    if (val) val.textContent = String(Math.round(state.output.cueLevel * 100));\n    var delay = $('cue-delay');\n    if (delay) delay.value = String(state.output.cueDelayMs || 0);\n    var dval = $('cue-delay-val');\n    if (dval) {\n      var d = Math.round(state.output.cueDelayMs || 0);\n      dval.textContent = (d > 0 ? '+' : '') + d + ' ms';\n    }\n    var split = $('split-cue');\n    if (split) {\n      split.classList.toggle('active', !!state.output.split);\n      split.setAttribute('aria-pressed', state.output.split ? 'true' : 'false');\n      split.textContent = state.output.split ? 'SPLIT ON' : 'SPLIT';\n    }\n    var cueSel = $('sink-cue');\n    if (cueSel) cueSel.disabled = !!state.output.split;\n  }\n  function applyCueLevel() {\n    var lvl = clamp(state.output.cueLevel, 0, 1);\n    ['A', 'B'].forEach(function (id) {\n      var d = decks[id];\n      if (d && d.cueAudio) d.cueAudio.volume = cueGraph ? 1 : lvl;\n    });\n    if (cueGraph && cueGraph.gain) {\n      cueGraph.gain.gain.setTargetAtTime(lvl, cueGraph.ctx.currentTime, 0.015);\n    }\n    if (audioGraph && audioGraph.cueBus) {\n      audioGraph.cueBus.gain.setTargetAtTime(lvl, audioGraph.ctx.currentTime, 0.015);\n    }\n  }\n  function applyCueDelay() {\n    var ms = clamp(state.output.cueDelayMs || 0, -150, 150);\n    var cueSec = Math.max(0, ms) / 1000;\n    var masterSec = Math.max(0, -ms) / 1000;\n    if (cueGraph && cueGraph.delay) {\n      cueGraph.delay.delayTime.setTargetAtTime(cueSec, cueGraph.ctx.currentTime, 0.015);\n    }\n    if (audioGraph) {\n      var now = audioGraph.ctx.currentTime;\n      if (audioGraph.masterOutDelay) audioGraph.masterOutDelay.delayTime.setTargetAtTime(masterSec, now, 0.015);\n      if (audioGraph.masterSplitDelay) audioGraph.masterSplitDelay.delayTime.setTargetAtTime(masterSec, now, 0.015);\n      if (audioGraph.splitCueDelay) audioGraph.splitCueDelay.delayTime.setTargetAtTime(cueSec, now, 0.015);\n    }\n  }\n  function setAutoInfo(message, cls) {\n    var el = $('cue-auto-info');\n    if (!el) return;\n    el.textContent = message || '';\n    el.className = 'out-status' + (cls ? ' ' + cls : '');\n  }\n  function measureContextLatency(ctx) {\n    if (!ctx) return Promise.resolve(null);\n    var ready = ctx.state === 'suspended' ? ctx.resume().catch(function () {}) : Promise.resolve();\n    return ready.then(function () {\n      var base = isFinite(ctx.baseLatency) ? ctx.baseLatency : 0;\n      var out = isFinite(ctx.outputLatency) ? ctx.outputLatency : 0;\n      var prop = (base + out) * 1000;\n      var tsVal = null;\n      var nowPerf = performance.now();\n      if (typeof ctx.getOutputTimestamp === 'function') {\n        try {\n          var ts = ctx.getOutputTimestamp();\n          if (ts && isFinite(ts.contextTime) && ts.contextTime > 0 &&\n              isFinite(ts.performanceTime) && isFinite(ctx.currentTime) &&\n              Math.abs(nowPerf - ts.performanceTime) < 500) {\n            var d = (ctx.currentTime - ts.contextTime) * 1000;\n            if (d >= 0 && d < 500) tsVal = d;\n          }\n        } catch (e) {}\n      }\n      return { ts: tsVal, prop: prop };\n    });\n  }\n  function autoCalibratePfl() {\n    resumeAudio();\n    var btn = $('cue-auto');\n    if (btn) btn.disabled = true;\n    function finish() { if (btn) btn.disabled = false; }\n    if (state.output.split) {\n      state.output.cueDelayMs = 0;\n      updateCueLevelUI();\n      applyCueDelay();\n      saveOutputPrefs();\n      var smsg = 'AUTO 0 ms · split cue usa a mesma saída';\n      setAutoInfo(smsg, '');\n      setStatus('AUTO PFL DLY: ' + smsg);\n      finish();\n      return Promise.resolve(0);\n    }\n    if (!audioGraph || !cueGraph) {\n      setAutoInfo('AUTO indisponível (AudioContext ausente).', 'err');\n      finish();\n      return Promise.resolve(null);\n    }\n    setAutoInfo('Medindo latência dos AudioContexts…', 'warn');\n    return Promise.all([\n      measureContextLatency(audioGraph.ctx),\n      measureContextLatency(cueGraph.ctx)\n    ]).then(function (res) {\n      var m = res[0], c = res[1];\n      if (!m || !c) {\n        setAutoInfo('AUTO falhou: sem métricas dos AudioContexts.', 'err');\n        finish();\n        return null;\n      }\n      var sameDevice = state.output.masterSink === state.output.cueSink;\n      var useTs = m.ts != null && c.ts != null;\n      var mMs = useTs ? m.ts : m.prop;\n      var cMs = useTs ? c.ts : c.prop;\n      var diff = sameDevice ? 0 : Math.round(mMs - cMs);\n      diff = clamp(diff, -150, 150);\n      state.output.cueDelayMs = diff;\n      updateCueLevelUI();\n      applyCueDelay();\n      saveOutputPrefs();\n      var msg = 'AUTO ' + (diff > 0 ? '+' : '') + diff + ' ms · M ' + mMs.toFixed(1) + ' · F ' + cMs.toFixed(1) + ' ms' +\n        (useTs ? '' : ' (base+output)') + (sameDevice ? ' (mesma saída)' : '');\n      setAutoInfo(msg, '');\n      setStatus('AUTO PFL DLY: ' + msg);\n      finish();\n      return diff;\n    }).catch(function (err) {\n      setAutoInfo('AUTO falhou: ' + (err && err.message ? err.message : err), 'err');\n      finish();\n      return null;\n    });\n  }\n  function scheduleTestPing(ctx, dest, when) {\n    if (!ctx || !dest) return;\n    try {\n      var osc = ctx.createOscillator();\n      var g = ctx.createGain();\n      osc.type = 'sine';\n      osc.frequency.value = 1000;\n      var dur = 0.09;\n      g.gain.setValueAtTime(0, when);\n      g.gain.linearRampToValueAtTime(0.16, when + 0.006);\n      g.gain.setValueAtTime(0.16, when + dur - 0.012);\n      g.gain.linearRampToValueAtTime(0, when + dur);\n      osc.connect(g);\n      g.connect(dest);\n      osc.start(when);\n      osc.stop(when + dur + 0.03);\n    } catch (e) {}\n  }\n  function contextTimeForPerf(ctx, perfTargetMs) {\n    if (!ctx) return null;\n    var nowPerf = performance.now();\n    return ctx.currentTime + Math.max(0.02, (perfTargetMs - nowPerf) / 1000);\n  }\n  function playCueTest() {\n    resumeAudio();\n    if (!audioGraph || !audioGraph.masterGain) {\n      setStatus('Tom de teste indisponível: grafo de áudio não inicializado.');\n      return;\n    }\n    var targetPerf = performance.now() + 250;\n    var tm = contextTimeForPerf(audioGraph.ctx, targetPerf);\n    scheduleTestPing(audioGraph.ctx, audioGraph.masterGain, tm);\n    if (state.output.split) {\n      scheduleTestPing(audioGraph.ctx, audioGraph.cueBus, tm);\n    } else if (cueGraph && cueGraph.delay) {\n      var tc = contextTimeForPerf(cueGraph.ctx, targetPerf);\n      scheduleTestPing(cueGraph.ctx, cueGraph.delay, tc);\n    }\n    setStatus('Tom de teste no MASTER e no FONE (L/R no split) — se ouvir dois cliques, ajuste PFL DLY.');\n    var targetEpochMs = performance.timeOrigin + targetPerf;\n    var pageNowEpochMs = performance.timeOrigin + performance.now();\n    return {\n      targetPerf: targetPerf,\n      targetEpochMs: targetEpochMs,\n      pageNowEpochMs: pageNowEpochMs,\n      delayMs: targetEpochMs - pageNowEpochMs\n    };\n  }\n  function applySplitRouting() {\n    var split = !!state.output.split;\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      if (!deck) return;\n      var gd = audioGraph && audioGraph.decks[id];\n      if (gd && gd.cueSend) gd.cueSend.gain.setTargetAtTime((split && deck.pfl) ? 1 : 0, audioGraph.ctx.currentTime, 0.01);\n      if (split) {\n        pauseCue(deck);\n      } else if (deck.pfl && cueDirectAllowed() && deck.audio && !deck.audio.paused) {\n        startCue(deck);\n      } else {\n        pauseCue(deck);\n      }\n    });\n    if (audioGraph) {\n      var now = audioGraph.ctx.currentTime;\n      if (audioGraph.normalOut) audioGraph.normalOut.gain.setTargetAtTime(split ? 0 : 1, now, 0.01);\n      if (audioGraph.splitOut) audioGraph.splitOut.gain.setTargetAtTime(split ? 1 : 0, now, 0.01);\n    }\n    applyCueLevel();\n    applyCueDelay();\n  }\n  function setSplitCue(on) {\n    resumeAudio();\n    state.output.split = !!on;\n    setAutoInfo('');\n    saveOutputPrefs();\n    updateCueLevelUI();\n    applySplitRouting();\n    applyOutputRouting();\n    setStatus(state.output.split ? 'Split cue ligado: MASTER no L · FONE no R (saída MASTER).' : 'Split cue desligado.');\n  }\n  function announceRouting() {\n    if (state.output.split) {\n      setStatus('Split cue: L=MASTER · R=FONE (saída ' + sinkLabel(state.output.masterSink) + ').');\n    } else if (state.output.masterSink === state.output.cueSink) {\n      setStatus('MASTER e FONE na mesma saída: PFL fica silencioso; ative SPLIT ou escolha outra saída em FONE.');\n    } else {\n      setStatus('Roteamento: MASTER→' + sinkLabel(state.output.masterSink) + ' · FONE→' + sinkLabel(state.output.cueSink) + '.');\n    }\n  }\n  function setOutputStatus(message, cls) {\n    var el = $('sink-status');\n    if (!el) return;\n    el.textContent = message || '';\n    el.className = 'out-status' + (cls ? ' ' + cls : '');\n    updateRoutingHint();\n  }\n  function updateRoutingHint() {\n    var el = $('routing-hint');\n    if (!el) return;\n    var hasDevices = state.output.devices.some(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n    var cls = 'out-status out-hint';\n    var text = '';\n    if (!hasDevices) {\n      text = 'HABILITAR libera a lista de saídas (o Chrome pede mic só para listar).';\n    } else if (state.output.split) {\n      text = 'SPLIT CUE: L=MASTER (' + sinkLabel(state.output.masterSink) + ') · R=FONE (PFL). No fone estéreo: esquerda=master, direita=cue; na caixa use só o canal L.';\n      cls += ' warn';\n    } else if (state.output.masterSink === state.output.cueSink) {\n      text = 'Mesma saída: PFL não separa (caixa e fone ouvem o mesmo mix, então o PFL fica silencioso). Ligue SPLIT (L=MASTER / R=FONE) ou escolha outra saída em FONE.';\n      cls += ' warn';\n    } else {\n      text = 'Separado: MASTER→' + sinkLabel(state.output.masterSink) + ' · FONE→' + sinkLabel(state.output.cueSink) + '. Ligue PFL no deck B e dê play em B.';\n      cls += ' ok';\n    }\n    el.textContent = text;\n    el.className = cls;\n  }\n  function renderRoutingHelp() {\n    var host = $('routing-help-body');\n    if (!host) return;\n    host.innerHTML = '';\n    function el(tag, cls, text) {\n      var n = document.createElement(tag);\n      if (cls) n.className = cls;\n      if (text != null) n.textContent = text;\n      return n;\n    }\n    var devs = state.output.devices.filter(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n\n    var s1 = el('div');\n    s1.appendChild(el('h4', '', 'O que cada barramento faz'));\n    var ul1 = el('ul');\n    [\n      'MASTER → caixa/PA: mix normal com faders, crossfader, master e EQs.',\n      'FONE → fones: só os decks com PFL ligado, pré-fader e pré-EQ.',\n      'Para ouvir o deck B antes de soltar: ligue PFL no deck B, dê play em B e deixe o deck A tocando no MASTER.'\n    ].forEach(function (t) { ul1.appendChild(el('li', '', t)); });\n    s1.appendChild(ul1);\n    host.appendChild(s1);\n\n    var s2 = el('div');\n    s2.appendChild(el('h4', '', 'Saídas que o Chrome está vendo agora'));\n    if (devs.length) {\n      var chips = el('div', 'routing-devices');\n      devs.forEach(function (d) { chips.appendChild(el('span', '', d.label || 'Saída')); });\n      s2.appendChild(chips);\n    } else {\n      s2.appendChild(el('p', '', 'Clique em HABILITAR no painel SAÍDAS para liberar a lista (o Chrome pede permissão de microfone só para enumerar os dispositivos; nada é gravado).'));\n    }\n    host.appendChild(s2);\n\n    var s3 = el('div');\n    s3.appendChild(el('h4', '', 'Como separar a caixa do fone'));\n    var ul3 = el('ul');\n    if (devs.length >= 2) {\n      ul3.appendChild(el('li', '', 'Modo recomendado: escolha MASTER = saída ligada à caixa/PA e FONE = saída dos fones (ou outra saída estéreo). Clique TESTE e ajuste PFL DLY/AUTO se ouvir dois cliques.'));\n    }\n    ul3.appendChild(el('li', '', 'Com a Behringer UMC 202HD sozinha o Windows expõe uma única saída estéreo (OUT 1-2): o jack de fone e as saídas principais compartilham o mesmo stream. Se caixa e fone estiverem os dois nela, os dois ouvem a mesma coisa.'));\n    ul3.appendChild(el('li', '', 'Nessa situação de saída única, use SPLIT CUE (botão SPLIT): L=MASTER, R=FONE. Num fone estéreo você ouve deck A em um ouvido e deck B no outro. Se a caixa também estiver no mesmo par estéreo, ela recebe os dois canais (o R com PFL).'));\n    ul3.appendChild(el('li', '', 'Para separação de verdade: mova o fone ou a caixa para outra saída do PC e selecione-a em MASTER ou FONE. Saídas ativas neste PC podem incluir o monitor LG (HDMI/DP, NVIDIA) ou uma saída USB/interface extra.'));\n    ul3.appendChild(el('li', '', 'P3 da placa-mãe: o Chrome só lista se o Windows expuser a saída analógica (Realtek/High Definition Audio com driver/BIOS ativos). Neste PC só aparece Digital Audio (S/PDIF), que é saída digital (não é o P3 analógico). Para usar o P3, ative o codec/driver de áudio da placa-mãe no Windows/BIOS.'));\n    ul3.appendChild(el('li', 'warn-line', 'Evite S/PDIF para o fone quando possível: é digital e teve ~45,6 ms de buffer extra no nosso loopback; prefira analógica/USB/monitor.'));\n    s3.appendChild(ul3);\n    if (state.output.masterSink === state.output.cueSink && !state.output.split) {\n      s3.appendChild(el('p', 'warn-line', 'Agora MASTER e FONE estão na mesma saída. PFL soma ao mesmo mix; escolha outra saída em FONE ou ative SPLIT.'));\n    }\n    host.appendChild(s3);\n  }\n  function bindRoutingHelp() {\n    var modal = $('routing-modal');\n    if (!modal) return;\n    function open() {\n      renderRoutingHelp();\n      modal.classList.remove('hidden');\n    }\n    function close() {\n      modal.classList.add('hidden');\n    }\n    var btn = $('out-help');\n    if (btn) btn.addEventListener('click', open);\n    var closeBtn = $('routing-close');\n    if (closeBtn) closeBtn.addEventListener('click', close);\n    modal.addEventListener('click', function (ev) { if (ev.target === modal) close(); });\n    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') close(); });\n  }\n  function syncCuePosition(deck) {\n    var cue = deck.cueAudio;\n    var master = deck.audio;\n    if (!cue || !cue.src) return;\n    try {\n      if (isFinite(master.currentTime)) cue.currentTime = master.currentTime;\n    } catch (e) {}\n    cue.playbackRate = master.playbackRate || 1;\n  }\n  function cueDirectAllowed() {\n    return !state.output.split && state.output.masterSink !== state.output.cueSink;\n  }\n  function startCue(deck) {\n    var cue = deck.cueAudio;\n    var master = deck.audio;\n    if (!cue || !deck.pfl || !master.src) return;\n    if (!cueDirectAllowed()) return;\n    if (cueGraph && cueGraph.ctx.state === 'suspended') cueGraph.ctx.resume().catch(function () {});\n    if (cue.src !== master.src) {\n      cue.src = master.src;\n      cue.preload = 'auto';\n      cue.load();\n    }\n    cue.volume = 1;\n    cue.playbackRate = master.playbackRate || 1;\n    try { cue.currentTime = master.currentTime; } catch (e) {}\n    cue.preload = 'auto';\n    var p;\n    try { p = cue.play(); } catch (e) { p = null; }\n    if (p && p.catch) p.catch(function () {});\n  }\n  function pauseCue(deck) {\n    if (!deck || !deck.cueAudio) return;\n    try { deck.cueAudio.pause(); } catch (e) {}\n  }\n  function setPfl(deck, on) {\n    if (!deck) return;\n    deck.pfl = !!on;\n    var btn = $('pfl-' + deck.id);\n    if (btn) {\n      btn.classList.toggle('active', deck.pfl);\n      btn.setAttribute('aria-pressed', deck.pfl ? 'true' : 'false');\n    }\n    var cue = deck.cueAudio;\n    if (!cue) return;\n    if (deck.pfl) {\n      if (deck.audio.src && cue.src !== deck.audio.src) {\n        cue.src = deck.audio.src;\n        cue.load();\n      }\n      cue.preload = cueDirectAllowed() ? 'auto' : 'metadata';\n      syncCuePosition(deck);\n    } else {\n      pauseCue(deck);\n    }\n    applySplitRouting();\n    if (deck.pfl) {\n      if (!state.output.split && state.output.masterSink === state.output.cueSink) {\n        setStatus('Deck ' + deck.id + ' PFL — MASTER e FONE na mesma saída. Ative SPLIT (L=MASTER / R=FONE) ou escolha outra saída em FONE.');\n      } else {\n        setStatus('Deck ' + deck.id + ' no fone' + (state.output.split ? ' (split cue).' : ' (PFL).'));\n      }\n    } else {\n      setStatus('Deck ' + deck.id + ' fora do fone.');\n    }\n  }\n  var outputApplySeq = 0;\n  function applyOutputRouting(note, noteCls) {\n    var seq = ++outputApplySeq;\n    var errors = [];\n    var haveDevices = state.output.devices.some(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n    if (!haveDevices) {\n      if (state.output.split) {\n        setOutputStatus(note ? (note + ' · ' + outputSummary()) : outputSummary(), noteCls || 'warn');\n      } else if (note) {\n        setOutputStatus(note, noteCls || '');\n      } else {\n        setOutputStatus('Saídas não liberadas — HABILITAR (Chrome pede mic só para listar).', '');\n      }\n      return Promise.resolve();\n    }\n    var jobs = [];\n    var masterSink = state.output.masterSink || 'default';\n    if (audioGraph && audioGraph.ctx) {\n      if (!sinkExists(masterSink)) {\n        errors.push('MASTER: saída indisponível');\n      } else if (typeof audioGraph.ctx.setSinkId === 'function') {\n        try {\n          jobs.push(Promise.resolve(audioGraph.ctx.setSinkId(isDefaultSink(masterSink) ? 'default' : masterSink)).then(function () {\n            return wakeAudioContext(audioGraph.ctx);\n          }).catch(function (err) {\n            errors.push('MASTER: ' + (err && err.name ? err.name : 'falha'));\n          }));\n        } catch (e) {\n          errors.push('MASTER: ' + (e && e.name ? e.name : 'falha'));\n        }\n      } else {\n        errors.push('MASTER: troca de saída não suportada');\n      }\n    }\n    var cueSink = state.output.cueSink || 'default';\n    if (!state.output.split) {\n      if (cueGraph && cueGraph.ctx) {\n        if (!sinkExists(cueSink)) {\n          errors.push('FONE: saída indisponível');\n        } else if (typeof cueGraph.ctx.setSinkId === 'function') {\n          try {\n            jobs.push(Promise.resolve(cueGraph.ctx.setSinkId(isDefaultSink(cueSink) ? 'default' : cueSink)).then(function () {\n              return wakeAudioContext(cueGraph.ctx);\n            }).catch(function (err) {\n              var msg = 'FONE: ' + (err && err.name ? err.name : 'falha');\n              if (errors.indexOf(msg) < 0) errors.push(msg);\n            }));\n          } catch (e) {\n            var emsg = 'FONE: ' + (e && e.name ? e.name : 'falha');\n            if (errors.indexOf(emsg) < 0) errors.push(emsg);\n          }\n        } else {\n          errors.push('FONE: troca de saída não suportada');\n        }\n      } else {\n        ['A', 'B'].forEach(function (id) {\n          var d = decks[id];\n          var cue = d && d.cueAudio;\n          if (!cue) return;\n          cue.volume = clamp(state.output.cueLevel, 0, 1);\n          if (!sinkExists(cueSink)) {\n            if (errors.indexOf('FONE: saída indisponível') < 0) errors.push('FONE: saída indisponível');\n            return;\n          }\n          if (typeof cue.setSinkId !== 'function') {\n            if (errors.indexOf('FONE: troca de saída não suportada') < 0) errors.push('FONE: troca de saída não suportada');\n            return;\n          }\n          try {\n            jobs.push(Promise.resolve(cue.setSinkId(isDefaultSink(cueSink) ? 'default' : cueSink)).catch(function (err) {\n              var msg = 'FONE: ' + (err && err.name ? err.name : 'falha');\n              if (errors.indexOf(msg) < 0) errors.push(msg);\n            }));\n          } catch (e) {\n            var emsg = 'FONE: ' + (e && e.name ? e.name : 'falha');\n            if (errors.indexOf(emsg) < 0) errors.push(emsg);\n          }\n        });\n      }\n    }\n    return Promise.all(jobs).then(function () {\n      if (seq !== outputApplySeq) return;\n      applySplitRouting();\n      var msg = outputSummary();\n      var cls = (!state.output.split && state.output.masterSink === state.output.cueSink) ? 'warn' : '';\n      if (errors.length) {\n        msg = msg + ' · ' + errors.join(' · ');\n        cls = 'err';\n      }\n      if (note) {\n        msg = note + ' · ' + msg;\n        if (noteCls) cls = noteCls;\n      }\n      setOutputStatus(msg, cls);\n    });\n  }\n  function populateOutputSelects() {\n    var opts = [{ id: 'default', label: 'Padrão do sistema' }];\n    var seen = { default: true };\n    state.output.devices.forEach(function (d, idx) {\n      if (!d.deviceId || d.deviceId === 'default' || seen[d.deviceId]) return;\n      seen[d.deviceId] = true;\n      opts.push({ id: d.deviceId, label: d.label || ('Saída ' + (idx + 1)) });\n    });\n    [state.output.masterSink, state.output.cueSink].forEach(function (id) {\n      if (id && !seen[id]) {\n        seen[id] = true;\n        opts.push({ id: id, label: 'Saída salva (habilitar)' });\n      }\n    });\n    [['sink-master', state.output.masterSink], ['sink-cue', state.output.cueSink]].forEach(function (pair) {\n      var sel = $(pair[0]);\n      if (!sel) return;\n      var cur = pair[1] || 'default';\n      sel.innerHTML = '';\n      opts.forEach(function (o) {\n        var op = document.createElement('option');\n        op.value = o.id;\n        op.textContent = o.label;\n        if (o.id === cur) op.selected = true;\n        sel.appendChild(op);\n      });\n    });\n    var hasDevices = state.output.devices.some(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n    var btn = $('sink-enable');\n    if (btn) btn.classList.toggle('hidden', hasDevices);\n    return hasDevices;\n  }\n  function enumerateOutputDevices() {\n    if (!navigator.mediaDevices || !navigator.mediaDevices.enumerateDevices) return Promise.resolve([]);\n    return navigator.mediaDevices.enumerateDevices().then(function (list) {\n      return list.filter(function (d) { return d.kind === 'audiooutput'; }).map(function (d, idx) {\n        return { deviceId: d.deviceId || '', label: d.label || ('Saída ' + (idx + 1)) };\n      });\n    }).catch(function () { return []; });\n  }\n  function refreshOutputDevices(askPermission) {\n    if (!navigator.mediaDevices || !navigator.mediaDevices.enumerateDevices) {\n      populateOutputSelects();\n      setOutputStatus('Multi-saída indisponível neste navegador.', 'warn');\n      return Promise.resolve();\n    }\n    var denied = '';\n    var p = Promise.resolve();\n    if (askPermission && navigator.mediaDevices.getUserMedia) {\n      setOutputStatus('Solicitando permissão para listar saídas…', 'warn');\n      p = navigator.mediaDevices.getUserMedia({ audio: true }).then(function (stream) {\n        stream.getTracks().forEach(function (t) { try { t.stop(); } catch (e) {} });\n      }).catch(function (err) {\n        denied = 'Permissão de mídia negada (' + (err && err.name ? err.name : 'erro') + ') — usando padrão.';\n      });\n    }\n    return p.then(enumerateOutputDevices).then(function (devs) {\n      state.output.devices = devs || [];\n      var has = populateOutputSelects();\n      state.output.ready = has;\n      if (denied) return applyOutputRouting(denied, 'err');\n      if (askPermission && !has) return applyOutputRouting('Nenhuma saída listada. Mantendo a padrão.', 'warn');\n      if (askPermission && has) return applyOutputRouting('Saídas liberadas.', '');\n      return applyOutputRouting();\n    });\n  }\n  function bindOutput() {\n    var btn = $('sink-enable');\n    if (btn) btn.addEventListener('click', function () {\n      refreshOutputDevices(true);\n    });\n    var m = $('sink-master');\n    if (m) m.addEventListener('change', function () {\n      state.output.masterSink = this.value || 'default';\n      setAutoInfo('');\n      saveOutputPrefs();\n      announceRouting();\n      applyOutputRouting();\n    });\n    var c = $('sink-cue');\n    if (c) c.addEventListener('change', function () {\n      state.output.cueSink = this.value || 'default';\n      setAutoInfo('');\n      saveOutputPrefs();\n      announceRouting();\n      applyOutputRouting();\n    });\n    var lvl = $('cue-level');\n    if (lvl) lvl.addEventListener('input', function () {\n      state.output.cueLevel = clamp(parseFloat(this.value), 0, 1);\n      $('cue-level-val').textContent = String(Math.round(state.output.cueLevel * 100));\n      applyCueLevel();\n      saveOutputPrefs();\n    });\n    var delay = $('cue-delay');\n    if (delay) delay.addEventListener('input', function () {\n      state.output.cueDelayMs = clamp(parseFloat(this.value) || 0, -150, 150);\n      updateCueLevelUI();\n      applyCueDelay();\n      saveOutputPrefs();\n      setAutoInfo('');\n    });\n    var autoBtn = $('cue-auto');\n    if (autoBtn) autoBtn.addEventListener('click', function () {\n      autoCalibratePfl();\n    });\n    var testBtn = $('cue-test');\n    if (testBtn) testBtn.addEventListener('click', function () {\n      playCueTest();\n    });\n    var splitBtn = $('split-cue');\n    if (splitBtn) splitBtn.addEventListener('click', function () {\n      setSplitCue(!state.output.split);\n    });\n    if (navigator.mediaDevices && navigator.mediaDevices.addEventListener) {\n      navigator.mediaDevices.addEventListener('devicechange', function () { refreshOutputDevices(false); });\n    }\n    updateCueLevelUI();\n  }\n\n  /* ---------------- equalizer + audio graph ---------------- */\n  function proxySrc(id, cdnUrl) {\n    return '/api/audio/' + encodeURIComponent(id) + '?u=' + encodeURIComponent(cdnUrl);\n  }\n  function fmtDb(v) { return (v > 0 ? '+' : '') + v; }\n  function loadEq() {\n    try {\n      var raw = localStorage.getItem(EQ_KEY);\n      if (!raw) return;\n      var data = JSON.parse(raw);\n      ['A', 'B'].forEach(function (id) {\n        if (!data || !data[id]) return;\n        EQ_DECK_BANDS.forEach(function (b) {\n          var v = parseFloat(data[id][b.key]);\n          if (isFinite(v)) state.eq[id][b.key] = clamp(v, -12, 12);\n        });\n      });\n      if (data && data.master) {\n        EQ_MASTER_BANDS.forEach(function (b) {\n          var v = parseFloat(data.master[b.key]);\n          if (isFinite(v)) state.eq.master[b.key] = clamp(v, -12, 12);\n        });\n      }\n    } catch (e) {}\n  }\n  function saveEq() {\n    try {\n      localStorage.setItem(EQ_KEY, JSON.stringify({ A: state.eq.A, B: state.eq.B, master: state.eq.master }));\n    } catch (e) {}\n  }\n  function ensureAudioGraph() {\n    if (audioGraph) return audioGraph;\n    var Ctx = window.AudioContext || window.webkitAudioContext;\n    if (!Ctx) return null;\n    try {\n      var ctx = new Ctx();\n      var masterBands = {};\n      var firstMaster = null;\n      var lastMaster = null;\n      for (var i = 0; i < EQ_MASTER_BANDS.length; i++) {\n        var def = EQ_MASTER_BANDS[i];\n        var node = ctx.createBiquadFilter();\n        node.type = def.type;\n        node.frequency.value = def.freq;\n        if (def.q) node.Q.value = def.q;\n        node.gain.value = state.eq.master[def.key] || 0;\n        if (lastMaster) lastMaster.connect(node);\n        else firstMaster = node;\n        lastMaster = node;\n        masterBands[def.key] = node;\n      }\n      var masterGain = ctx.createGain();\n      masterGain.gain.value = state.mixer.master;\n      var masterAnalyser = ctx.createAnalyser();\n      masterAnalyser.fftSize = 1024;\n    masterAnalyser.smoothingTimeConstant = 0.72;\n      lastMaster.connect(masterGain);\n      masterGain.connect(masterAnalyser);\n\n      var normalOut = ctx.createGain();\n      normalOut.gain.value = state.output.split ? 0 : 1;\n      var masterOutDelay = ctx.createDelay(0.5);\n      masterOutDelay.delayTime.value = Math.max(0, -(state.output.cueDelayMs || 0)) / 1000;\n      masterAnalyser.connect(normalOut);\n      normalOut.connect(masterOutDelay);\n      masterOutDelay.connect(ctx.destination);\n\n      var splitMerger = ctx.createChannelMerger(2);\n      var masterSplitDelay = ctx.createDelay(0.5);\n      masterSplitDelay.delayTime.value = Math.max(0, -(state.output.cueDelayMs || 0)) / 1000;\n      var splitCueDelay = ctx.createDelay(0.5);\n      splitCueDelay.delayTime.value = Math.max(0, (state.output.cueDelayMs || 0)) / 1000;\n      var cueBus = ctx.createGain();\n      cueBus.gain.value = clamp(state.output.cueLevel, 0, 1);\n      masterAnalyser.connect(masterSplitDelay);\n      masterSplitDelay.connect(splitMerger, 0, 0);\n      cueBus.connect(splitCueDelay);\n      splitCueDelay.connect(splitMerger, 0, 1);\n      var splitOut = ctx.createGain();\n      splitOut.gain.value = state.output.split ? 1 : 0;\n      splitMerger.connect(splitOut);\n      splitOut.connect(ctx.destination);\n\n      var graph = {\n        ctx: ctx, masterIn: firstMaster, masterBands: masterBands,\n        masterGain: masterGain, masterAnalyser: masterAnalyser,\n        masterBuf: new Uint8Array(masterAnalyser.fftSize),\n        normalOut: normalOut, masterOutDelay: masterOutDelay,\n        splitMerger: splitMerger, masterSplitDelay: masterSplitDelay,\n        splitCueDelay: splitCueDelay, splitOut: splitOut, cueBus: cueBus,\n        decks: {}\n      };\n      ['A', 'B'].forEach(function (id) {\n        var deck = decks[id];\n        if (!deck) return;\n        var audio = deck.audio;\n        var source = ctx.createMediaElementSource(audio);\n        var bands = {};\n        var first = null;\n        var last = null;\n        for (var j = 0; j < EQ_DECK_BANDS.length; j++) {\n          var d = EQ_DECK_BANDS[j];\n          var n = ctx.createBiquadFilter();\n          n.type = d.type;\n          n.frequency.value = d.freq;\n          if (d.q) n.Q.value = d.q;\n          n.gain.value = state.eq[id][d.key] || 0;\n          if (last) last.connect(n);\n          else first = n;\n          last = n;\n          bands[d.key] = n;\n        }\n        var gain = ctx.createGain();\n        gain.gain.value = state.mixer.faders[id] * crossGains()[id];\n        var an = ctx.createAnalyser();\n        an.fftSize = 256;\n        var cueSend = ctx.createGain();\n        cueSend.gain.value = (state.output.split && deck.pfl) ? 1 : 0;\n        source.connect(first);\n        source.connect(cueSend);\n        cueSend.connect(cueBus);\n        last.connect(gain);\n        gain.connect(an);\n        an.connect(firstMaster);\n        graph.decks[id] = {\n          source: source, bands: bands, gain: gain, analyser: an,\n          buf: new Uint8Array(an.fftSize), cueSend: cueSend\n        };\n      });\n      try {\n        var cueCtx = new Ctx();\n        var cueDelay = cueCtx.createDelay(0.5);\n        cueDelay.delayTime.value = Math.max(0, state.output.cueDelayMs || 0) / 1000;\n        var cueGain = cueCtx.createGain();\n        cueGain.gain.value = clamp(state.output.cueLevel, 0, 1);\n        cueDelay.connect(cueGain);\n        cueGain.connect(cueCtx.destination);\n        var cg = { ctx: cueCtx, delay: cueDelay, gain: cueGain, decks: {} };\n        ['A', 'B'].forEach(function (id) {\n          var deck = decks[id];\n          if (!deck || !deck.cueAudio) return;\n          try {\n            var csrc = cueCtx.createMediaElementSource(deck.cueAudio);\n            csrc.connect(cueDelay);\n            cg.decks[id] = { source: csrc };\n            deck.cueAudio.volume = 1;\n          } catch (e) {}\n        });\n        cueGraph = cg;\n      } catch (e) {\n        cueGraph = null;\n      }\n      audioGraph = graph;\n      applyEq();\n      applyVolumes();\n      return graph;\n    } catch (e) {\n      audioGraph = null;\n      return null;\n    }\n  }\n  function wakeAudioContext(ctx) {\n    if (!ctx || ctx.state !== 'running') return Promise.resolve();\n    return ctx.suspend().then(function () {\n      return ctx.resume();\n    }).catch(function () {});\n  }\n  function resumeAudio() {\n    var g = ensureAudioGraph();\n    if (g && g.ctx.state === 'suspended') {\n      g.ctx.resume().catch(function () {});\n    }\n    if (cueGraph && cueGraph.ctx.state === 'suspended') {\n      cueGraph.ctx.resume().catch(function () {});\n    }\n  }\n  function applyEq() {\n    if (!audioGraph) return;\n    var now = audioGraph.ctx.currentTime;\n    ['A', 'B'].forEach(function (id) {\n      var gd = audioGraph.decks[id];\n      if (!gd) return;\n      EQ_DECK_BANDS.forEach(function (b) {\n        var n = gd.bands[b.key];\n        if (n) n.gain.setTargetAtTime(state.eq[id][b.key] || 0, now, 0.015);\n      });\n    });\n    EQ_MASTER_BANDS.forEach(function (b) {\n      var n = audioGraph.masterBands[b.key];\n      if (n) n.gain.setTargetAtTime(state.eq.master[b.key] || 0, now, 0.015);\n    });\n  }\n  function buildEqUI() {\n    var groups = [\n      { id: 'A', bands: EQ_DECK_BANDS },\n      { id: 'master', bands: EQ_MASTER_BANDS },\n      { id: 'B', bands: EQ_DECK_BANDS }\n    ];\n    groups.forEach(function (grp) {\n      var host = $('eq-bands-' + grp.id);\n      if (!host) return;\n      host.innerHTML = '';\n      grp.bands.forEach(function (b) {\n        var wrap = document.createElement('div');\n        wrap.className = 'eq-band';\n        var freq = document.createElement('span');\n        freq.className = 'eq-freq';\n        freq.textContent = b.label;\n        var trackWrap = document.createElement('div');\n        trackWrap.className = 'eq-slider-wrap';\n        var slider = document.createElement('input');\n        slider.type = 'range';\n        slider.className = 'eq-slider';\n        slider.min = '-12'; slider.max = '12'; slider.step = '1';\n        slider.value = String(state.eq[grp.id][b.key] || 0);\n        slider.setAttribute('aria-label', (grp.id === 'master' ? 'Master ' : ('Deck ' + grp.id + ' ')) + b.label + ' dB');\n        slider.setAttribute('data-eq-group', grp.id);\n        slider.setAttribute('data-eq-band', b.key);\n        var val = document.createElement('span');\n        val.className = 'eq-val';\n        val.id = 'eq-val-' + grp.id + '-' + b.key;\n        val.textContent = fmtDb(state.eq[grp.id][b.key] || 0);\n        slider.addEventListener('input', function () {\n          state.eq[grp.id][b.key] = parseFloat(this.value);\n          val.textContent = fmtDb(state.eq[grp.id][b.key]);\n          applyEq();\n          saveEq();\n        });\n        slider.addEventListener('dblclick', function () {\n          this.value = '0';\n          state.eq[grp.id][b.key] = 0;\n          val.textContent = '0';\n          applyEq();\n          saveEq();\n        });\n        trackWrap.appendChild(slider);\n        wrap.appendChild(freq);\n        wrap.appendChild(trackWrap);\n        wrap.appendChild(val);\n        host.appendChild(wrap);\n      });\n    });\n  }\n  function bindEq() {\n    var btns = document.querySelectorAll('.eq-reset');\n    for (var i = 0; i < btns.length; i++) {\n      btns[i].addEventListener('click', function (ev) {\n        var group = ev.currentTarget.getAttribute('data-eq-reset');\n        var defs = group === 'master' ? EQ_MASTER_BANDS : EQ_DECK_BANDS;\n        defs.forEach(function (b) { state.eq[group][b.key] = 0; });\n        var sliders = document.querySelectorAll('.eq-slider[data-eq-group=\"' + group + '\"]');\n        for (var j = 0; j < sliders.length; j++) {\n          sliders[j].value = '0';\n          var v = $('eq-val-' + group + '-' + sliders[j].getAttribute('data-eq-band'));\n          if (v) v.textContent = '0';\n        }\n        applyEq();\n        saveEq();\n        setStatus('EQ ' + (group === 'master' ? 'MASTER' : 'deck ' + group) + ' zerado (flat).');\n      });\n    }\n  }\n  function analyserLevel(an, buf) {\n    if (!an || !buf) return 0;\n    an.getByteTimeDomainData(buf);\n    var sum = 0;\n    for (var i = 0; i < buf.length; i++) {\n      var v = (buf[i] - 128) / 128;\n      sum += v * v;\n    }\n    var rms = Math.sqrt(sum / buf.length);\n    if (rms < 0.003) return 0;\n    return Math.min(1, Math.sqrt(rms) * 2.0);\n  }\n\n  /* ---------------- mixer ---------------- */\n  function crossGains() {\n    var x = state.mixer.cross; // -1 = A, +1 = B, equal-power curve\n    var theta = (x + 1) * Math.PI / 4;\n    return { A: Math.cos(theta), B: Math.sin(theta) };\n  }\n  function effectiveVolume(id) {\n    var g = crossGains();\n    return clamp(state.mixer.master * state.mixer.faders[id] * g[id], 0, 1);\n  }\n  function applyVolumes() {\n    var g = crossGains();\n    ['A', 'B'].forEach(function (id) {\n      var audio = decks[id] && decks[id].audio;\n      if (!audio) return;\n      if (audioGraph && audioGraph.decks[id]) {\n        audio.volume = 1;\n        audioGraph.decks[id].gain.gain.setTargetAtTime(state.mixer.faders[id] * g[id], audioGraph.ctx.currentTime, 0.015);\n      } else {\n        audio.volume = clamp(state.mixer.master * state.mixer.faders[id] * g[id], 0, 1);\n      }\n    });\n    if (audioGraph && audioGraph.masterGain) {\n      audioGraph.masterGain.gain.setTargetAtTime(state.mixer.master, audioGraph.ctx.currentTime, 0.015);\n    }\n    updateMeters();\n  }\n  function updateMeters() {\n    if (audioGraph) {\n      ['A', 'B'].forEach(function (id) {\n        var gd = audioGraph.decks[id];\n        var playing = decks[id] && decks[id].audio && !decks[id].audio.paused;\n        var lvl = playing && gd ? analyserLevel(gd.analyser, gd.buf) : 0;\n        $('level-' + id).style.height = Math.round(lvl * 100) + '%';\n      });\n      var anyPlaying = ['A', 'B'].some(function (id) { return decks[id] && !decks[id].audio.paused; });\n      var m = anyPlaying ? analyserLevel(audioGraph.masterAnalyser, audioGraph.masterBuf) : 0;\n      $('level-M').style.height = Math.round(m * 100) + '%';\n      return;\n    }\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      var v = effectiveVolume(id);\n      var playing = deck && deck.audio && !deck.audio.paused;\n      $('level-' + id).style.height = Math.round((playing ? v : 0) * 100) + '%';\n    });\n    var maxV = Math.max(effectiveVolume('A'), effectiveVolume('B'));\n    var anyPlaying = ['A', 'B'].some(function (id) { return decks[id] && !decks[id].audio.paused; });\n    $('level-M').style.height = Math.round(state.mixer.master * (anyPlaying ? Math.max(0.25, maxV / Math.max(0.001, state.mixer.master)) : 0) * 100) + '%';\n  }\n  function bindMixer() {\n    $('master').addEventListener('input', function () {\n      state.mixer.master = parseFloat(this.value);\n      $('master-val').textContent = Math.round(state.mixer.master * 100);\n      applyVolumes();\n    });\n    ['A', 'B'].forEach(function (id) {\n      $('fader-' + id).addEventListener('input', function () {\n        state.mixer.faders[id] = parseFloat(this.value);\n        $('fader-val-' + id).textContent = Math.round(state.mixer.faders[id] * 100);\n        applyVolumes();\n      });\n    });\n    $('xfader').addEventListener('input', function () {\n      state.mixer.cross = parseFloat(this.value);\n      applyVolumes();\n    });\n    $('xfader').addEventListener('dblclick', function () {\n      this.value = '0';\n      state.mixer.cross = 0;\n      applyVolumes();\n    });\n  }\n\n  /* ---------------- animation loop ---------------- */\n  var lastMeter = 0;\n  function tick() {\n    var now = performance.now();\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      if (!deck) return;\n      var a = deck.audio;\n      if (!a.src) return;\n      var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n      $('elapsed-' + id).textContent = fmt(a.currentTime);\n      if (dur > 0) {\n        $('duration-' + id).textContent = fmt(dur);\n        if (!deck.seeking) $('seek-' + id).value = String(Math.round((a.currentTime / dur) * 1000));\n      }\n      if (deck.loop && !a.paused && dur > 0 && a.currentTime >= deck.loop.end - 0.02) {\n        a.currentTime = deck.loop.start;\n        if (deck.pfl && deck.cueAudio) {\n          try { deck.cueAudio.currentTime = deck.loop.start; } catch (e) {}\n        }\n      }\n      if (deck.cueAudio && deck.cueAudio.src) {\n        var cue = deck.cueAudio;\n        var cueRate = a.playbackRate || 1;\n        if (Math.abs((cue.playbackRate || 1) - cueRate) > 0.001) cue.playbackRate = cueRate;\n        if (!cueDirectAllowed()) {\n          if (!cue.paused) { try { cue.pause(); } catch (e) {} }\n        } else if (deck.pfl) {\n          if (!a.paused) {\n            if (cue.paused) {\n              if (now - (deck.lastCuePlay || 0) > 500) {\n                deck.lastCuePlay = now;\n                try { cue.currentTime = a.currentTime; } catch (e) {}\n                var pr = null;\n                try { pr = cue.play(); } catch (e) { pr = null; }\n                if (pr && pr.catch) pr.catch(function () {});\n              }\n            } else if (Math.abs(cue.currentTime - a.currentTime) > 0.12) {\n              try { cue.currentTime = a.currentTime; } catch (e) {}\n            }\n          } else if (!cue.paused) {\n            try { cue.pause(); } catch (e) {}\n          }\n        } else if (!cue.paused) {\n          try { cue.pause(); } catch (e) {}\n        }\n      }\n      renderWave(deck);\n    });\n    if (now - lastMeter > 80) {\n      lastMeter = now;\n      updateMeters();\n      if (typeof updateMiniBar === 'function') updateMiniBar();\n    }\n    if (typeof renderOutputWave === 'function') renderOutputWave();\n    requestAnimationFrame(tick);\n  }\n\n  /* ---------------- library / search ---------------- */\n  function loadList(key, maxLen) {\n    try {\n      var raw = localStorage.getItem(key);\n      if (!raw) return [];\n      var arr = JSON.parse(raw);\n      if (!Array.isArray(arr)) return [];\n      return arr.filter(function (x) { return x && typeof x.id === 'string' && x.id; }).slice(0, maxLen || 50);\n    } catch (e) { return []; }\n  }\n  function saveList(key, arr) {\n    try { localStorage.setItem(key, JSON.stringify(arr)); } catch (e) {}\n  }\n  function loadQueue() {\n    try {\n      var raw = localStorage.getItem(QUEUE_KEY);\n      var arr = raw ? JSON.parse(raw) : [];\n      if (!Array.isArray(arr)) return [];\n      return arr.filter(function (x) { return x && typeof x.id === 'string' && x.id; }).map(normalizeTrack).filter(Boolean).slice(0, 100);\n    } catch (e) { return []; }\n  }\n  function saveQueue() {\n    try { localStorage.setItem(QUEUE_KEY, JSON.stringify(state.queue)); } catch (e) {}\n  }\n  function loadSets() {\n    try {\n      var raw = localStorage.getItem(SETS_KEY);\n      var arr = raw ? JSON.parse(raw) : [];\n      if (!Array.isArray(arr)) return [];\n      return arr.filter(function (s) { return s && typeof s.name === 'string'; }).map(function (s) {\n        return {\n          name: s.name.slice(0, 80),\n          tracks: (Array.isArray(s.tracks) ? s.tracks : []).map(normalizeTrack).filter(Boolean).slice(0, 100)\n        };\n      }).slice(0, 30);\n    } catch (e) { return []; }\n  }\n  function saveSets() {\n    try { localStorage.setItem(SETS_KEY, JSON.stringify(state.sets)); } catch (e) {}\n  }\n  function setActiveNav(id) {\n    ['nav-controls', 'nav-explore', 'nav-library'].forEach(function (x) {\n      var el = $(x);\n      if (el) el.classList.toggle('on', x === id);\n    });\n  }\n  function enterBrowseView() {\n    var host = $('browse-list-host');\n    var results = $('results');\n    if (host && results && results.parentElement !== host) host.appendChild(results);\n    document.body.classList.add('browsing');\n    setActiveNav('nav-explore');\n  }\n  function exitBrowseView() {\n    var host = $('library-list-host');\n    var results = $('results');\n    if (host && results && results.parentElement !== host) host.appendChild(results);\n    document.body.classList.remove('browsing');\n  }\n  function switchPanel(panel) {\n    state.panelTab = panel || 'library';\n    var tabs = document.querySelectorAll('.panel-tab');\n    for (var i = 0; i < tabs.length; i++) {\n      var on = tabs[i].getAttribute('data-panel') === state.panelTab;\n      tabs[i].classList.toggle('on', on);\n      tabs[i].setAttribute('aria-selected', on ? 'true' : 'false');\n    }\n    var panes = document.querySelectorAll('.panel-pane');\n    for (var j = 0; j < panes.length; j++) {\n      panes[j].classList.toggle('hidden', panes[j].getAttribute('data-pane') !== state.panelTab);\n    }\n    if (state.panelTab === 'queue') renderQueue();\n  }\n  function renderQueue() {\n    var list = $('queue-list');\n    if (!list) return;\n    var count = state.queue.length;\n    $('queue-count').textContent = String(count);\n    $('queue-sub').textContent = 'Fila de preparação · ' + count + (count === 1 ? ' faixa' : ' faixas');\n    list.innerHTML = '';\n    if (!count) {\n      var empty = document.createElement('li');\n      empty.className = 'lib-empty';\n      empty.textContent = 'A SEGUIR está vazia. Use o ＋ nos resultados para enfileirar a próxima faixa.';\n      list.appendChild(empty);\n      return;\n    }\n    state.queue.forEach(function (t, idx) {\n      var li = songRow(t, { index: idx + 1, noQueue: true });\n      var load = li.querySelector('.r-load');\n      if (load) {\n        var rm = document.createElement('button');\n        rm.type = 'button';\n        rm.className = 'remove-queue';\n        rm.textContent = '×';\n        rm.title = 'Remover de A SEGUIR';\n        rm.addEventListener('click', function (ev) {\n          ev.stopPropagation();\n          state.queue.splice(idx, 1);\n          saveQueue();\n          renderQueue();\n          setStatus('Removida de A SEGUIR: \"' + t.title + '\".');\n        });\n        load.appendChild(rm);\n      }\n      list.appendChild(li);\n    });\n  }\n  function enqueueTrack(rawTrack) {\n    var t = normalizeTrack(rawTrack);\n    if (!t) return;\n    if (state.queue.some(function (x) { return x.id === t.id; })) {\n      setStatus('Já está em A SEGUIR: \"' + t.title + '\".');\n      return;\n    }\n    state.queue.push(t);\n    if (state.queue.length > 100) state.queue.shift();\n    saveQueue();\n    renderQueue();\n    setStatus('Adicionada a A SEGUIR: \"' + t.title + '\".');\n  }\n  function renderSetsSidebar() {\n    var host = $('sets-list');\n    if (!host) return;\n    host.innerHTML = '';\n    function addShortcut(title, sub, tab) {\n      var b = document.createElement('button');\n      b.type = 'button';\n      b.className = 'set-row';\n      var meta = document.createElement('span');\n      meta.className = 'set-meta';\n      var t = document.createElement('b');\n      t.textContent = title;\n      var s = document.createElement('span');\n      s.textContent = sub;\n      meta.appendChild(t);\n      meta.appendChild(s);\n      b.appendChild(meta);\n      b.addEventListener('click', function () {\n        exitBrowseView();\n        switchPanel('library');\n        setActiveNav(tab === 'favorites' ? 'nav-library' : 'nav-explore');\n        setTab(tab);\n      });\n      host.appendChild(b);\n    }\n    addShortcut('Favoritos', '★ Automática · ' + state.favorites.length, 'favorites');\n    addShortcut('Recentes', '↺ Automática · ' + state.recent.length, 'recent');\n    state.sets.forEach(function (set, idx) {\n      var row = document.createElement('div');\n      row.className = 'set-row';\n      var btn = document.createElement('button');\n      btn.type = 'button';\n      btn.className = 'set-meta';\n      btn.title = 'Carregar set em A SEGUIR';\n      var t = document.createElement('b');\n      t.textContent = set.name;\n      var s = document.createElement('span');\n      s.textContent = 'Set · ' + set.tracks.length + (set.tracks.length === 1 ? ' faixa' : ' faixas');\n      btn.appendChild(t);\n      btn.appendChild(s);\n      btn.addEventListener('click', function () {\n        state.queue = set.tracks.map(normalizeTrack).filter(Boolean);\n        saveQueue();\n        state.browse = null;\n        state.browseStack = [];\n        state.sectionExpanded = {};\n        exitBrowseView();\n        hideBrowseHead();\n        switchPanel('queue');\n        renderQueue();\n        setActiveNav('nav-controls');\n        setStatus('Set \"' + set.name + '\" carregado em A SEGUIR (' + state.queue.length + (state.queue.length === 1 ? ' faixa' : ' faixas') + ').');\n      });\n      var del = document.createElement('button');\n      del.type = 'button';\n      del.className = 'set-del';\n      del.title = 'Remover set';\n      del.textContent = '×';\n      del.addEventListener('click', function (ev) {\n        ev.stopPropagation();\n        openSetModal('delete', idx);\n      });\n      row.appendChild(btn);\n      row.appendChild(del);\n      host.appendChild(row);\n    });\n  }\n  var setModalState = { mode: 'save', index: -1 };\n  function openSetModal(mode, idx) {\n    var modal = $('set-modal');\n    if (!modal) return;\n    setModalState.mode = mode;\n    setModalState.index = typeof idx === 'number' ? idx : -1;\n    var input = $('set-name-input');\n    var note = $('set-modal-note');\n    var save = $('set-modal-save');\n    var title = $('set-modal-title');\n    if (mode === 'delete') {\n      var target = state.sets[setModalState.index];\n      if (!target) return;\n      title.textContent = 'Remover set';\n      note.textContent = 'Remover o set \"' + target.name + '\"? A fila A SEGUIR atual não é alterada.';\n      input.style.display = 'none';\n      save.textContent = 'Remover';\n      modal.classList.remove('hidden');\n      save.focus();\n      return;\n    }\n    if (!state.queue.length) {\n      state.browse = null;\n      state.browseStack = [];\n      state.sectionExpanded = {};\n      exitBrowseView();\n      hideBrowseHead();\n      switchPanel('queue');\n      setStatus('A SEGUIR está vazia — adicione faixas pelo ＋ antes de salvar um set.');\n      return;\n    }\n    title.textContent = 'Novo set';\n    note.textContent = 'Salva a fila A SEGUIR (' + state.queue.length + (state.queue.length === 1 ? ' faixa' : ' faixas') + ') como um set local neste navegador.';\n    input.style.display = '';\n    input.value = 'Set ' + new Date().toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });\n    save.textContent = 'Salvar set';\n    modal.classList.remove('hidden');\n    input.focus();\n    input.select();\n  }\n  function closeSetModal() {\n    var modal = $('set-modal');\n    if (modal) modal.classList.add('hidden');\n  }\n  function confirmSetModal() {\n    if (setModalState.mode === 'delete') {\n      var target = state.sets[setModalState.index];\n      if (!target) { closeSetModal(); return; }\n      state.sets.splice(setModalState.index, 1);\n      saveSets();\n      renderSetsSidebar();\n      closeSetModal();\n      setStatus('Set \"' + target.name + '\" removido.');\n      return;\n    }\n    var input = $('set-name-input');\n    var name = input ? input.value.trim().slice(0, 80) : '';\n    if (!name) {\n      $('set-modal-note').textContent = 'Digite um nome para salvar o set.';\n      if (input) input.focus();\n      return;\n    }\n    if (!state.queue.length) {\n      closeSetModal();\n      setStatus('A SEGUIR está vazia — set não salvo.');\n      return;\n    }\n    state.sets.unshift({ name: name, tracks: state.queue.map(function (t) { return Object.assign({}, t); }) });\n    if (state.sets.length > 30) state.sets.length = 30;\n    saveSets();\n    renderSetsSidebar();\n    closeSetModal();\n    setStatus('Set \"' + name + '\" salvo com ' + state.queue.length + (state.queue.length === 1 ? ' faixa' : ' faixas') + '.');\n  }\n  function saveQueueAsSet() {\n    openSetModal('save');\n  }\n  function bindShell() {\n    var tabs = document.querySelectorAll('.panel-tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].addEventListener('click', function (ev) {\n        switchPanel(ev.currentTarget.getAttribute('data-panel'));\n      });\n    }\n    var nc = $('nav-controls');\n    if (nc) nc.addEventListener('click', function () {\n      if (state.browse) closeBrowse();\n      exitBrowseView();\n      switchPanel('library');\n      setActiveNav('nav-controls');\n    });\n    var ne = $('nav-explore');\n    if (ne) ne.addEventListener('click', function () {\n      if (state.browse) closeBrowse();\n      exitBrowseView();\n      switchPanel('library');\n      setActiveNav('nav-explore');\n      setTab('songs');\n      $('q').focus();\n      if (!$('q').value.trim()) setStatus('Explore: busque músicas, artistas, álbuns, EPs ou playlists.');\n    });\n    var nl = $('nav-library');\n    if (nl) nl.addEventListener('click', function () {\n      if (state.browse) closeBrowse();\n      exitBrowseView();\n      switchPanel('library');\n      setActiveNav('nav-library');\n      setTab('favorites');\n      setStatus('Biblioteca: favoritos e recentes ficam aqui na lateral e no painel.');\n    });\n    var menu = $('menu-btn');\n    if (menu) menu.addEventListener('click', function () {\n      $('app').classList.toggle('side-collapsed');\n      renderWave(decks.A, true);\n      renderWave(decks.B, true);\n    });\n    var newSet = $('new-set-btn');\n    if (newSet) newSet.addEventListener('click', saveQueueAsSet);\n    var setModal = $('set-modal');\n    if (setModal) {\n      var smClose = $('set-modal-close');\n      var smCancel = $('set-modal-cancel');\n      var smSave = $('set-modal-save');\n      var smInput = $('set-name-input');\n      if (smClose) smClose.addEventListener('click', closeSetModal);\n      if (smCancel) smCancel.addEventListener('click', closeSetModal);\n      if (smSave) smSave.addEventListener('click', confirmSetModal);\n      if (smInput) smInput.addEventListener('keydown', function (ev) {\n        if (ev.key === 'Enter') { ev.preventDefault(); confirmSetModal(); }\n      });\n      setModal.addEventListener('click', function (ev) { if (ev.target === setModal) closeSetModal(); });\n      document.addEventListener('keydown', function (ev) {\n        if (ev.key === 'Escape' && !setModal.classList.contains('hidden')) closeSetModal();\n      });\n    }\n    var clear = $('queue-clear');\n    if (clear) clear.addEventListener('click', function () {\n      if (!state.queue.length) return;\n      state.queue = [];\n      saveQueue();\n      renderQueue();\n      setStatus('Fila A SEGUIR limpa.');\n    });\n    ['A', 'B'].forEach(function (id) {\n      var mini = $('mini-' + id);\n      if (mini) mini.addEventListener('click', function () { setActiveDeck(id); });\n    });\n    renderSetsSidebar();\n  }\n  function updateMiniBar() {\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      if (!deck) return;\n      var a = deck.audio;\n      var t = deck.track;\n      var title = $('mini-title-' + id);\n      var artist = $('mini-artist-' + id);\n      var time = $('mini-time-' + id);\n      var cov = $('mini-cover-' + id);\n      var pr = $('mini-prog-' + id);\n      if (title) title.textContent = t ? t.title : 'Nenhuma faixa';\n      if (artist) artist.textContent = t ? (t.artist || t.album || '—') : '—';\n      var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n      if (time) time.textContent = fmt(a.currentTime || 0) + ' / ' + (dur ? fmt(dur) : '0:00');\n      if (pr) pr.style.width = (dur > 0 ? clamp((a.currentTime || 0) / dur, 0, 1) * 100 : 0).toFixed(1) + '%';\n      if (cov) {\n        var src = t ? (thumbSrc(t.thumb) || fallbackThumb(t.id)) : '';\n        cov.classList.toggle('empty', !src);\n        if (src && cov.getAttribute('data-src') !== src) {\n          cov.src = src;\n          cov.setAttribute('data-src', src);\n        }\n      }\n      var deckEl = $('deck-' + id);\n      if (deckEl) deckEl.style.setProperty('--prog', dur > 0 ? clamp((a.currentTime || 0) / dur, 0, 1).toFixed(4) : '0');\n    });\n    var xf = $('mini-xfader');\n    if (xf) xf.style.left = (((state.mixer.cross || 0) + 1) / 2 * 100).toFixed(1) + '%';\n  }\n  function fallbackThumb(id) {\n    return 'https://i.ytimg.com/vi/' + encodeURIComponent(id) + '/mqdefault.jpg';\n  }\n  function thumbSrc(url) {\n    if (!url) return '';\n    if (url.indexOf('yt3.googleusercontent.com') >= 0 || url.indexOf('yt3.ggpht.com') >= 0 || url.indexOf('lh3.googleusercontent.com') >= 0) {\n      return '/api/thumb?u=' + encodeURIComponent(url);\n    }\n    return url;\n  }\n  function normalizeTrack(t) {\n    if (!t) return null;\n    var artist = t.artist || '';\n    var album = t.album || '';\n    var duration = t.duration || '';\n    var sub = t.subtitle || '';\n    if (t.kind === 'song') {\n      artist = t.subtitle || '';\n      album = t.detail || '';\n      duration = t.duration || '';\n    } else if (sub) {\n      if (/^\\d+:\\d{2}$/.test(sub)) {\n        if (!duration) duration = sub;\n      } else if (!album) {\n        album = sub;\n      }\n    }\n    return {\n      id: t.id,\n      title: t.title || '',\n      artist: artist,\n      album: album,\n      duration: duration,\n      thumb: t.thumb || fallbackThumb(t.id)\n    };\n  }\n  function itemToTrack(item) {\n    return normalizeTrack({\n      kind: 'song', id: item.id, title: item.title, subtitle: item.subtitle,\n      detail: item.detail, duration: item.duration, thumb: item.thumb\n    });\n  }\n  function trackMeta(t) {\n    var parts = [];\n    if (t.artist) parts.push(t.artist);\n    if (t.album) parts.push(t.album);\n    if (t.duration) parts.push(t.duration);\n    return parts.join(' • ');\n  }\n  function relativeTime(ts) {\n    if (!ts) return '';\n    var diff = Date.now() - ts;\n    var m = Math.floor(diff / 60000);\n    if (m < 1) return 'agora';\n    if (m < 60) return 'há ' + m + ' min';\n    var h = Math.floor(m / 60);\n    if (h < 24) return 'há ' + h + ' h';\n    var d = Math.floor(h / 24);\n    if (d === 1) return 'ontem';\n    if (d < 7) return 'há ' + d + ' dias';\n    try { return new Date(ts).toLocaleDateString('pt-BR', { day: '2-digit', month: 'short' }); }\n    catch (e) { return ''; }\n  }\n  function isFavorite(id) {\n    for (var i = 0; i < state.favorites.length; i++) {\n      if (state.favorites[i].id === id) return true;\n    }\n    return false;\n  }\n  function addToHistory(track) {\n    var t = normalizeTrack(track);\n    if (!t) return;\n    var entry = Object.assign({}, t, { playedAt: Date.now() });\n    state.recent = state.recent.filter(function (x) { return x.id !== t.id; });\n    state.recent.unshift(entry);\n    if (state.recent.length > 50) state.recent.length = 50;\n    saveList(HISTORY_KEY, state.recent);\n    if (typeof renderSetsSidebar === 'function') renderSetsSidebar();\n    if (state.libraryTab === 'recent' && !state.browse && !state.query) renderLocal();\n  }\n  function syncFavoriteUI(id) {\n    var on = isFavorite(id);\n    var btns = document.querySelectorAll('.fav-btn');\n    for (var i = 0; i < btns.length; i++) {\n      if (btns[i].getAttribute('data-id') === id) {\n        btns[i].textContent = on ? '★' : '☆';\n        btns[i].classList.toggle('on', on);\n      }\n    }\n  }\n  function toggleFavorite(rawTrack) {\n    var t = normalizeTrack(rawTrack);\n    if (!t) return;\n    var on = !isFavorite(t.id);\n    if (on) {\n      state.favorites = state.favorites.filter(function (x) { return x.id !== t.id; });\n      state.favorites.unshift(Object.assign({}, t, { favAt: Date.now() }));\n    } else {\n      state.favorites = state.favorites.filter(function (x) { return x.id !== t.id; });\n    }\n    saveList(FAV_KEY, state.favorites);\n    if (typeof renderSetsSidebar === 'function') renderSetsSidebar();\n    syncFavoriteUI(t.id);\n    updateDeckFav('A');\n    updateDeckFav('B');\n    if (state.libraryTab === 'favorites' && !state.browse) renderLocal();\n    setStatus(on ? 'Favoritado: \"' + t.title + '\".' : 'Removido dos favoritos: \"' + t.title + '\".');\n  }\n  function updateDeckFav(id) {\n    var deck = decks[id];\n    var el = $('fav-' + id);\n    if (!deck || !el) return;\n    var has = !!(deck.track && isFavorite(deck.track.id));\n    el.textContent = has ? '★' : '☆';\n    el.classList.toggle('on', has);\n    el.disabled = !deck.track;\n  }\n  function bindDeckFavs() {\n    ['A', 'B'].forEach(function (id) {\n      $('fav-' + id).addEventListener('click', function () {\n        if (decks[id] && decks[id].track) toggleFavorite(decks[id].track);\n      });\n    });\n    updateDeckFav('A');\n    updateDeckFav('B');\n  }\n  function isLocalTab() {\n    return state.libraryTab === 'recent' || state.libraryTab === 'favorites';\n  }\n  function showEmpty(msg) {\n    var host = $('results');\n    host.className = '';\n    host.innerHTML = '';\n    var li = document.createElement('li');\n    li.className = 'lib-empty';\n    li.textContent = msg;\n    host.appendChild(li);\n  }\n  function hideBrowseHead() {\n    var h = $('browse-head');\n    h.className = 'browse-head hidden';\n    h.innerHTML = '';\n  }\n  function makeFavButton(track) {\n    var t = normalizeTrack(track);\n    var on = isFavorite(t.id);\n    var b = document.createElement('button');\n    b.type = 'button';\n    b.className = 'fav-btn' + (on ? ' on' : '');\n    b.textContent = on ? '★' : '☆';\n    b.title = on ? 'Remover dos favoritos' : 'Favoritar';\n    b.setAttribute('data-id', t.id);\n    b.addEventListener('click', function (ev) {\n      ev.stopPropagation();\n      toggleFavorite(t);\n    });\n    return b;\n  }\n  function makeLoadButtons(track, opts) {\n    var load = document.createElement('div');\n    load.className = 'r-load';\n    load.appendChild(makeFavButton(track));\n    ['A', 'B'].forEach(function (deckId) {\n      var b = document.createElement('button');\n      b.type = 'button';\n      b.className = 'load-btn ' + deckId.toLowerCase();\n      b.textContent = deckId;\n      b.title = 'Carregar no deck ' + deckId + ' (sem tocar)';\n      b.addEventListener('click', function (ev) {\n        ev.stopPropagation();\n        loadTrack(deckId, normalizeTrack(track), false, false);\n      });\n      load.appendChild(b);\n    });\n    if (!opts || !opts.noQueue) {\n      var q = document.createElement('button');\n      q.type = 'button';\n      q.className = 'load-btn queue-btn';\n      q.textContent = '＋';\n      q.title = 'Adicionar a A SEGUIR';\n      q.addEventListener('click', function (ev) {\n        ev.stopPropagation();\n        enqueueTrack(track);\n      });\n      load.appendChild(q);\n    }\n    return load;\n  }\n  function songRow(rawTrack, opts) {\n    opts = opts || {};\n    var t = normalizeTrack(rawTrack);\n    var li = document.createElement('li');\n    li.className = 'result kind-song' + (opts.index ? ' has-index' : '');\n    li.setAttribute('data-id', t.id);\n    li.setAttribute('data-kind', 'song');\n    li.title = 'Duplo clique: carregar no deck ativo';\n    if (opts.index) {\n      var idx = document.createElement('span');\n      idx.className = 'r-index';\n      idx.textContent = String(opts.index);\n      li.appendChild(idx);\n    }\n\n    var img = document.createElement('img');\n    img.src = thumbSrc(t.thumb) || fallbackThumb(t.id);\n    img.alt = '';\n    img.loading = 'lazy';\n    img.onerror = function () {\n      if (img.src.indexOf('i.ytimg.com') < 0) { img.src = fallbackThumb(t.id); return; }\n      img.onerror = function () { img.src = PLACEHOLDER_IMG; };\n      img.src = PLACEHOLDER_IMG;\n    };\n\n    var meta = document.createElement('div');\n    meta.className = 'meta';\n    var title = document.createElement('div');\n    title.className = 'r-title';\n    title.textContent = t.title;\n    var sub = document.createElement('div');\n    sub.className = 'r-sub';\n    var subText = trackMeta(t);\n    if (opts.playedAt) {\n      subText = relativeTime(opts.playedAt) + (subText ? ' • ' + subText : '');\n    }\n    sub.textContent = subText;\n    meta.appendChild(title);\n    meta.appendChild(sub);\n\n    li.appendChild(img);\n    li.appendChild(meta);\n    li.appendChild(makeLoadButtons(t, opts));\n    li.addEventListener('dblclick', function () { loadTrack(state.activeDeck, t, false, false); });\n    return li;\n  }\n  function badgeLabel(item) {\n    if (item.kind === 'artist') return 'ARTISTA';\n    if (item.kind === 'playlist') return 'PLAYLIST';\n    return (item.subtype || 'ÁLBUM').toUpperCase();\n  }\n  function collectionCard(item) {\n    var li = document.createElement('li');\n    li.className = 'result card clickable kind-' + item.kind;\n    li.setAttribute('data-id', item.id);\n    li.setAttribute('data-kind', item.kind);\n    li.title = item.kind === 'artist' ? 'Abrir artista' : (item.kind === 'album' ? 'Abrir álbum' : 'Abrir playlist');\n\n    var img = document.createElement('img');\n    img.src = thumbSrc(item.thumb) || fallbackThumb(item.id);\n    img.alt = '';\n    img.loading = 'lazy';\n    img.onerror = function () {\n      if (img.src.indexOf('i.ytimg.com') < 0) {\n        img.onerror = function () { this.onerror = null; this.src = PLACEHOLDER_IMG; };\n        img.src = 'https://i.ytimg.com/vi/' + encodeURIComponent(item.id) + '/mqdefault.jpg';\n      } else {\n        this.onerror = null;\n        this.src = PLACEHOLDER_IMG;\n      }\n    };\n\n    var body = document.createElement('div');\n    body.className = 'card-body';\n    var title = document.createElement('div');\n    title.className = 'r-title';\n    title.textContent = item.title;\n    var sub = document.createElement('div');\n    sub.className = 'r-sub';\n    sub.textContent = item.subtitle || '';\n    var badge = document.createElement('span');\n    badge.className = 'r-badge ' + (item.subtype || '').toLowerCase();\n    badge.textContent = badgeLabel(item);\n    body.appendChild(title);\n    body.appendChild(sub);\n    body.appendChild(badge);\n\n    li.appendChild(img);\n    li.appendChild(body);\n    li.addEventListener('click', function () { openBrowse(item); });\n    return li;\n  }\n  function renderSearchItems(items) {\n    state.results = items;\n    var list = $('results');\n    list.innerHTML = '';\n    list.scrollTop = 0;\n    if (!items.length) {\n      showEmpty('Nenhum resultado encontrado.');\n      $('result-count').textContent = '0 itens';\n      updateCachePill();\n      return;\n    }\n    var songTracks = [];\n    var collectionCount = 0;\n    items.forEach(function (item) {\n      if (item.kind === 'song') {\n        var t = itemToTrack(item);\n        songTracks.push(t);\n      } else {\n        collectionCount += 1;\n      }\n    });\n    var isCollection = collectionCount > 0 && songTracks.length === 0;\n    list.className = isCollection ? 'grid' : '';\n    items.forEach(function (item) {\n      if (item.kind === 'song') {\n        list.appendChild(songRow(itemToTrack(item)));\n      } else {\n        list.appendChild(collectionCard(item));\n      }\n    });\n    $('result-count').textContent = items.length + (items.length === 1 ? ' item' : ' itens');\n    updateCachePill();\n    if (songTracks.length) prefetchResults(songTracks);\n  }\n  function applyItemsForTab(tab, items) {\n    var out = items;\n    if (tab === 'eps') {\n      out = items.filter(function (it) {\n        return (it.subtype || '').toLowerCase() === 'ep';\n      });\n    }\n    renderSearchItems(out);\n  }\n  function fetchTabSearch(tab, q) {\n    var filter = TAB_FILTER[tab];\n    var apiQ = tab === 'eps' && !/\\bep$/i.test(q) ? q + ' ep' : q;\n    var key = (tab === 'eps' ? 'eps' : filter) + '|' + q.toLowerCase();\n    if (state.searchCache[key]) {\n      applyItemsForTab(tab, state.searchCache[key]);\n      return;\n    }\n    $('results').className = '';\n    $('results').innerHTML = '';\n    $('result-count').textContent = 'buscando…';\n    setStatus('Buscando ' + TAB_PLACEHOLDER[tab].replace('Buscar ', '').replace('…', '') + ' para \"' + q + '\"…');\n    fetch('/api/library/' + filter + '/' + encodeURIComponent(apiQ)).then(function (res) {\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (items) {\n      if (!Array.isArray(items)) items = [];\n      state.searchCache[key] = items;\n      if (state.libraryTab !== tab || state.query !== q) return;\n      applyItemsForTab(tab, items);\n      var count = document.querySelectorAll('#results .result').length;\n      var noun = tab === 'songs' ? ' — escolha A ou B para carregar.' : ' — clique para abrir.';\n      setStatus(count ? count + ' itens em ' + TAB_PLACEHOLDER[tab].replace('Buscar ', '').replace('…', '') + noun : 'Nenhum resultado para \"' + q + '\".');\n    }).catch(function (err) {\n      if (state.libraryTab !== tab || state.query !== q) return;\n      $('result-count').textContent = '0 itens';\n      showEmpty('Falha na busca: ' + err.message);\n      setStatus('Falha na busca: ' + err.message);\n    });\n  }\n  var KIND_LABEL = { artist: 'ARTISTA', album: 'ÁLBUM', playlist: 'PLAYLIST' };\n  function showBrowseHeader(item, page) {\n    var h = $('browse-head');\n    var kind = page ? page.kind : item.kind;\n    h.className = 'browse-head kind-' + kind;\n    h.innerHTML = '';\n    var thumb = page ? page.thumb : (item.thumb || '');\n    if (thumb) {\n      var bg = document.createElement('img');\n      bg.className = 'browse-bg-img';\n      bg.src = thumbSrc(thumb);\n      bg.alt = '';\n      bg.onerror = function () { this.style.display = 'none'; };\n      h.appendChild(bg);\n    }\n    var top = document.createElement('div');\n    top.className = 'browse-top';\n    var back = document.createElement('button');\n    back.type = 'button';\n    back.className = 'back-btn';\n    back.textContent = '←';\n    back.title = 'Voltar';\n    back.addEventListener('click', closeBrowse);\n    var kindPill = document.createElement('span');\n    kindPill.className = 'browse-kind';\n    kindPill.textContent = KIND_LABEL[kind] || String(kind || '').toUpperCase();\n    top.appendChild(back);\n    top.appendChild(kindPill);\n    h.appendChild(top);\n\n    var main = document.createElement('div');\n    main.className = 'browse-main';\n    var img = document.createElement('img');\n    img.src = thumbSrc(thumb) || PLACEHOLDER_IMG;\n    img.alt = '';\n    img.onerror = function () { this.onerror = null; this.src = PLACEHOLDER_IMG; };\n    var meta = document.createElement('div');\n    meta.className = 'browse-meta';\n    var title = document.createElement('div');\n    title.className = 'browse-title';\n    title.textContent = page ? (page.title || item.title || '') : (item.title || '');\n    meta.appendChild(title);\n    var subText = page ? (page.subtitle || '') : (item.subtitle || '');\n    if (subText) {\n      var sub = document.createElement('div');\n      sub.className = 'browse-sub';\n      sub.textContent = subText;\n      meta.appendChild(sub);\n    }\n    if (page) {\n      var chips = [];\n      var sections = regionSafeSections(page);\n      if (sections.length) {\n        sections.slice(0, 4).forEach(function (sec) {\n          var n = (sec.items || []).length;\n          if (n > 0) chips.push((sec.title || 'Faixas') + ' · ' + n);\n        });\n      } else if ((page.tracks || []).length) {\n        var tn = page.tracks.length;\n        chips.push(tn + (tn === 1 ? ' faixa' : ' faixas'));\n      }\n      if (chips.length) {\n        var chipWrap = document.createElement('div');\n        chipWrap.className = 'browse-chips';\n        chips.forEach(function (txt) {\n          var c = document.createElement('span');\n          c.className = 'browse-chip';\n          c.textContent = txt;\n          chipWrap.appendChild(c);\n        });\n        meta.appendChild(chipWrap);\n      }\n    }\n    main.appendChild(img);\n    main.appendChild(meta);\n    h.appendChild(main);\n\n    if (page && page.description) {\n      var desc = document.createElement('div');\n      desc.className = 'browse-desc clamped';\n      desc.textContent = page.description;\n      h.appendChild(desc);\n      if (page.description.length > 220) {\n        var tg = document.createElement('button');\n        tg.type = 'button';\n        tg.className = 'browse-desc-toggle';\n        tg.textContent = 'ler mais';\n        tg.addEventListener('click', function () {\n          var clamped = desc.classList.toggle('clamped');\n          tg.textContent = clamped ? 'ler mais' : 'ler menos';\n        });\n        h.appendChild(tg);\n      }\n    }\n  }\n  function regionSafeSections(page) {\n    var out = [];\n    ((page && page.sections) || []).forEach(function (sec) {\n      if (sec && sec.items && sec.items.length) out.push(sec);\n    });\n    return out;\n  }\n  function buildBrowseSection(sec, si) {\n    var items = sec.items || [];\n    var limit = sec.kind === 'songs' ? 10 : 12;\n    var expanded = !!state.sectionExpanded[si];\n    var shown = expanded ? items.length : Math.min(limit, items.length);\n    var li = document.createElement('li');\n    li.className = 'browse-section';\n    var head = document.createElement('div');\n    head.className = 'sec-head';\n    var tw = document.createElement('div');\n    tw.className = 'sec-title-wrap';\n    var title = document.createElement('span');\n    title.className = 'sec-title';\n    title.textContent = sec.title || 'Faixas';\n    var count = document.createElement('span');\n    count.className = 'sec-count';\n    count.textContent = String(items.length);\n    tw.appendChild(title);\n    tw.appendChild(count);\n    head.appendChild(tw);\n    if (items.length > limit) {\n      var toggle = document.createElement('button');\n      toggle.type = 'button';\n      toggle.className = 'sec-toggle';\n      toggle.textContent = expanded ? 'Ver menos' : 'Ver todas (' + items.length + ')';\n      toggle.addEventListener('click', function () {\n        state.sectionExpanded[si] = !expanded;\n        var fresh = buildBrowseSection(sec, si);\n        if (li.parentNode) li.parentNode.replaceChild(fresh, li);\n      });\n      head.appendChild(toggle);\n    }\n    li.appendChild(head);\n    if (sec.kind === 'songs') {\n      var ul = document.createElement('ul');\n      ul.className = 'section-list';\n      for (var i = 0; i < shown; i++) {\n        var t = normalizeTrack(items[i]);\n        ul.appendChild(songRow(t, { index: i + 1 }));\n      }\n      li.appendChild(ul);\n    } else {\n      var grid = document.createElement('div');\n      grid.className = 'section-grid';\n      for (var j = 0; j < shown; j++) {\n        grid.appendChild(collectionCard(items[j]));\n      }\n      li.appendChild(grid);\n    }\n    return li;\n  }\n  function renderBrowse(page) {\n    showBrowseHeader({ kind: page.kind, title: page.title, subtitle: page.subtitle, thumb: page.thumb }, page);\n    var list = $('results');\n    list.innerHTML = '';\n    list.className = '';\n    list.scrollTop = 0;\n    state.sectionExpanded = {};\n    var sections = regionSafeSections(page);\n    if (sections.length) {\n      var prefetchTracks = [];\n      var totalItems = 0;\n      sections.forEach(function (sec, si) {\n        totalItems += (sec.items || []).length;\n        if (si === 0 && sec.kind === 'songs') {\n          var n = Math.min(PREFETCH_LIMIT, (sec.items || []).length);\n          for (var p = 0; p < n; p++) prefetchTracks.push(normalizeTrack(sec.items[p]));\n        }\n        list.appendChild(buildBrowseSection(sec, si));\n      });\n      $('result-count').textContent = sections.length + (sections.length === 1 ? ' seção' : ' seções');\n      updateCachePill();\n      if (prefetchTracks.length) prefetchResults(prefetchTracks);\n      setStatus((page.title || '') + ' — ' + sections.length + ' seções, ' + totalItems + ' itens.');\n      return;\n    }\n    var tracks = page.tracks || [];\n    if (!tracks.length) {\n      showEmpty('Nenhuma faixa encontrada.');\n      $('result-count').textContent = '0 faixas';\n      updateCachePill();\n      return;\n    }\n    var normalized = [];\n    tracks.forEach(function (t, idx) {\n      var nt = normalizeTrack(t);\n      normalized.push(nt);\n      list.appendChild(songRow(nt, { index: idx + 1 }));\n    });\n    $('result-count').textContent = tracks.length + (tracks.length === 1 ? ' faixa' : ' faixas');\n    updateCachePill();\n    prefetchResults(normalized.slice(0, PREFETCH_LIMIT));\n    setStatus(page.title + ' — ' + tracks.length + ' faixas.');\n  }\n  function openBrowse(item, opts) {\n    opts = opts || {};\n    if (state.browse && state.browse.page) state.browseStack.push(state.browse);\n    state.sectionExpanded = {};\n    state.browse = { loading: true, kind: item.kind, id: item.id, item: item };\n    enterBrowseView();\n    showBrowseHeader(item, null);\n    showEmpty(item.kind === 'artist' ? 'Abrindo artista…' : (item.kind === 'album' ? 'Abrindo álbum…' : 'Abrindo playlist…'));\n    $('result-count').textContent = '…';\n    setStatus('Abrindo \"' + item.title + '\"…');\n    fetch('/api/browse/' + item.kind + '/' + encodeURIComponent(item.id)).then(function (res) {\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (page) {\n      if (!state.browse || state.browse.id !== item.id || state.browse.kind !== item.kind) return;\n      state.browse = { loading: false, kind: page.kind, id: page.id, item: item, page: page };\n      renderBrowse(page);\n    }).catch(function (err) {\n      if (!state.browse || state.browse.id !== item.id || state.browse.kind !== item.kind) return;\n      $('result-count').textContent = '0 faixas';\n      showEmpty('Falha ao abrir: ' + err.message);\n      setStatus('Falha ao abrir \"' + item.title + '\": ' + err.message);\n    });\n  }\n  function closeBrowse() {\n    if (state.browseStack.length) {\n      var prev = state.browseStack.pop();\n      if (prev && prev.page) {\n        state.browse = prev;\n        state.sectionExpanded = {};\n        renderBrowse(prev.page);\n        return;\n      }\n    }\n    state.browse = null;\n    state.browseStack = [];\n    state.sectionExpanded = {};\n    exitBrowseView();\n    setActiveNav('nav-controls');\n    switchPanel('library');\n    hideBrowseHead();\n    if (isLocalTab()) { renderLocal(); return; }\n    if (state.query) { fetchTabSearch(state.libraryTab, state.query); return; }\n    $('results').innerHTML = '';\n    $('result-count').textContent = '0 faixas';\n    showEmpty('Digite uma busca para encontrar ' + TAB_PLACEHOLDER[state.libraryTab].replace('Buscar ', '').replace('…', '') + '.');\n  }\n  function renderLocal() {\n    hideBrowseHead();\n    $('results').className = '';\n    var tab = state.libraryTab;\n    var list = tab === 'recent' ? state.recent : state.favorites;\n    var q = (state.query || '').trim().toLowerCase();\n    if (q) {\n      list = list.filter(function (t) {\n        return ((t.title || '') + ' ' + (t.artist || '') + ' ' + (t.album || '')).toLowerCase().indexOf(q) >= 0;\n      });\n    }\n    state.results = list;\n    var host = $('results');\n    host.innerHTML = '';\n    host.scrollTop = 0;\n    if (!list.length) {\n      $('result-count').textContent = '0 faixas';\n      showEmpty(tab === 'recent'\n        ? (q ? 'Nada encontrado nos recentes.' : 'Nenhuma música tocada ainda. Carregue uma faixa em A ou B.')\n        : (q ? 'Nada encontrado nos favoritos.' : 'Nenhum favorito ainda. Toque na estrela de uma faixa ou de uma música no deck.'));\n      updateCachePill();\n      return;\n    }\n    list.forEach(function (t) {\n      host.appendChild(songRow(t, tab === 'recent' ? { playedAt: t.playedAt } : {}));\n    });\n    $('result-count').textContent = list.length + (list.length === 1 ? ' faixa' : ' faixas');\n    updateCachePill();\n    prefetchResults(list.slice(0, PREFETCH_LIMIT));\n  }\n  function setTab(tab) {\n    var wasLocal = isLocalTab();\n    state.libraryTab = tab;\n    state.browse = null;\n    state.browseStack = [];\n    state.sectionExpanded = {};\n    exitBrowseView();\n    hideBrowseHead();\n    if (!wasLocal && (tab === 'recent' || tab === 'favorites')) {\n      $('q').value = '';\n    }\n    var tabs = document.querySelectorAll('.lib-tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].classList.toggle('active', tabs[i].getAttribute('data-tab') === tab);\n    }\n    $('q').placeholder = TAB_PLACEHOLDER[tab];\n    var hint = $('library-hint');\n    if (tab === 'recent') hint.innerHTML = 'Ordenadas pela última vez que carregaram no gUn. Duplo clique carrega no deck ativo sem tocar.';\n    else if (tab === 'favorites') hint.innerHTML = 'Estrelas salvas neste navegador. Clique na estrela para remover.';\n    else hint.innerHTML = 'Clique em <b>A</b> ou <b>B</b> para carregar a faixa no deck (o play não inicia sozinho). O ponto verde marca faixas já resolvidas no cache.';\n    var q = $('q').value.trim();\n    if (tab === 'recent' || tab === 'favorites') {\n      state.query = q;\n      renderLocal();\n      return;\n    }\n    state.query = q;\n    if (q) {\n      fetchTabSearch(tab, q);\n    } else {\n      $('results').innerHTML = '';\n      $('result-count').textContent = '0 faixas';\n      showEmpty('Digite uma busca para encontrar ' + TAB_PLACEHOLDER[tab].replace('Buscar ', '').replace('…', '') + '.');\n      updateCachePill();\n    }\n  }\n  function doSearch(q) {\n    q = (q || '').trim();\n    if (state.browse) { state.browse = null; state.browseStack = []; state.sectionExpanded = {}; }\n    exitBrowseView();\n    switchPanel('library');\n    hideBrowseHead();\n    if (!q) {\n      state.query = '';\n      if (isLocalTab()) renderLocal();\n      else {\n        $('results').innerHTML = '';\n        $('result-count').textContent = '0 faixas';\n        showEmpty('Digite uma busca para encontrar ' + TAB_PLACEHOLDER[state.libraryTab].replace('Buscar ', '').replace('…', '') + '.');\n      }\n      return;\n    }\n    state.query = q;\n    state.browse = null;\n    state.browseStack = [];\n    state.sectionExpanded = {};\n    hideBrowseHead();\n    if (isLocalTab()) { renderLocal(); return; }\n    fetchTabSearch(state.libraryTab, q);\n  }\n  function bindLibrary() {\n    var tabs = document.querySelectorAll('.lib-tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].addEventListener('click', function (ev) {\n        setTab(ev.currentTarget.getAttribute('data-tab'));\n      });\n    }\n    $('search-form').addEventListener('submit', function (ev) {\n      ev.preventDefault();\n      doSearch($('q').value);\n    });\n    $('q').addEventListener('input', function () {\n      if (isLocalTab()) {\n        state.query = this.value;\n        renderLocal();\n      }\n    });\n  }\n\n  function bindLatency() {\n    var modal = $('latency-modal');\n    if (!modal) return;\n    function openModal() { modal.classList.remove('hidden'); lat.render(); }\n    function closeModal() { modal.classList.add('hidden'); }\n    $('latency-btn').addEventListener('click', openModal);\n    $('lat-close').addEventListener('click', closeModal);\n    modal.addEventListener('click', function (ev) { if (ev.target === modal) closeModal(); });\n    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') closeModal(); });\n    $('lat-export').addEventListener('click', function () {\n      var json = JSON.stringify(lat.report(), null, 2);\n      var blob = new Blob([json], { type: 'application/json' });\n      var url = URL.createObjectURL(blob);\n      var a = document.createElement('a');\n      a.href = url;\n      a.download = 'gun-latency-' + new Date().toISOString().replace(/[:.]/g, '-') + '.json';\n      document.body.appendChild(a);\n      a.click();\n      setTimeout(function () { URL.revokeObjectURL(url); a.remove(); }, 1000);\n      $('lat-status').textContent = 'Relatório JSON exportado (' + json.length + ' bytes).';\n    });\n    $('lat-clear').addEventListener('click', function () {\n      lat.clear();\n      $('lat-status').textContent = 'Registros de latência limpos.';\n    });\n    $('lat-bench').addEventListener('click', function () {\n      var btn = this;\n      if (lat.isBenchRunning()) return;\n      btn.disabled = true;\n      $('lat-status').textContent = 'Iniciando benchmark…';\n      lat.benchmark().catch(function (err) {\n        $('lat-status').textContent = 'Benchmark falhou: ' + (err && err.message ? err.message : err);\n      }).then(function () { btn.disabled = false; });\n    });\n  }\n\n  /* ---------------- boot ---------------- */\n  loadCache();\n  try { state.visitor = localStorage.getItem(VISITOR_KEY) || ''; } catch (e) { state.visitor = ''; }\n  loadEq();\n  loadOutputPrefs();\n  state.recent = loadList(HISTORY_KEY, 50);\n  state.favorites = loadList(FAV_KEY, 100);\n  state.queue = loadQueue();\n  state.sets = loadSets();\n  makeDeck('A');\n  makeDeck('B');\n  ensureAudioGraph();\n  buildEqUI();\n  bindEq();\n  bindMixer();\n  bindOutput();\n  updateCueLevelUI();\n  applySplitRouting();\n  refreshOutputDevices(false);\n  bindDeckFavs();\n  bindLibrary();\n  bindLatency();\n  bindRoutingHelp();\n  bindShell();\n  applyVolumes();\n  updateCachePill();\n  switchPanel('library');\n  setTab('songs');\n  renderQueue();\n  updateMiniBar();\n\n  document.addEventListener('keydown', function (ev) {\n    var tag = ev.target && ev.target.tagName;\n    if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return;\n    if (ev.code === 'Space') {\n      ev.preventDefault();\n      togglePlay(decks[state.activeDeck]);\n      return;\n    }\n    var k = ev.key.toLowerCase();\n    if (k === 'a') { setActiveDeck('A'); return; }\n    if (k === 'b') { setActiveDeck('B'); return; }\n    if (k === 'c') { cueAction(decks[state.activeDeck], ev); return; }\n    if (k === 'p') {\n      var pdeck = decks[state.activeDeck];\n      if (pdeck) setPfl(pdeck, !pdeck.pfl);\n      return;\n    }\n    if (/^[1-8]$/.test(k)) {\n      var deck = decks[state.activeDeck];\n      var idx = parseInt(k, 10) - 1;\n      if (deck.bank === 'cue') triggerCue(deck, idx, ev.shiftKey);\n      else toggleLoop(deck, LOOP_LENGTHS[idx]);\n    }\n  });\n\n  document.addEventListener('pointerdown', resumeAudio, true);\n  document.addEventListener('keydown', resumeAudio, true);\n  window.addEventListener('resize', function () {\n    renderWave(decks.A, true);\n    renderWave(decks.B, true);\n  });\n\n  window.gunState = state;\n  window.gunDecks = decks;\n  window.gunAudio = {\n    graph: function () { return audioGraph; },\n    cueGraph: function () { return cueGraph; },\n    resume: resumeAudio,\n    applyOutputRouting: applyOutputRouting,\n    refreshOutputDevices: refreshOutputDevices,\n    autoCalibratePfl: autoCalibratePfl,\n    playCueTest: playCueTest\n  };\n  window.gunLatency = {\n    report: function () { return lat.report(); },\n    benchmark: function (opts) { return lat.benchmark(opts); },\n    clear: function () { lat.clear(); },\n    render: function () { lat.render(); },\n    records: function () { return lat.records; },\n    fmtMs: lat.fmtMs,\n    resourcesFor: lat.resourcesFor\n  };\n  function wirePlatter(id) {\n    var deck = decks[id];\n    var platter = $('platter-' + id);\n    if (!platter || !platter.parentElement) return;\n    var wrap = platter.parentElement;\n    var dragging = false;\n    var moved = false;\n    var lastAngle = 0;\n    var scratchAngle = 0;\n    var SECS_PER_TURN = 1.8;\n\n    function pointerAngle(ev) {\n      var r = wrap.getBoundingClientRect();\n      var cx = r.left + r.width / 2;\n      var cy = r.top + r.height / 2;\n      return Math.atan2(ev.clientY - cy, ev.clientX - cx);\n    }\n\n    function applyScratch(deltaRad) {\n      var a = deck.audio;\n      var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n      if (dur <= 0) return;\n      var dt = (deltaRad / (Math.PI * 2)) * SECS_PER_TURN;\n      var next = clamp((a.currentTime || 0) + dt, 0, Math.max(0, dur - 0.05));\n      a.currentTime = next;\n      scratchAngle += (deltaRad * 180) / Math.PI;\n      platter.style.transform = 'rotate(' + scratchAngle.toFixed(1) + 'deg)';\n      renderWave(deck, true);\n    }\n\n    wrap.addEventListener('pointerdown', function (ev) {\n      if (ev.button !== 0) return;\n      setActiveDeck(id);\n      dragging = true;\n      moved = false;\n      lastAngle = pointerAngle(ev);\n      wrap.classList.add('dragging');\n      if (wrap.setPointerCapture) wrap.setPointerCapture(ev.pointerId);\n      ev.preventDefault();\n    });\n\n    wrap.addEventListener('pointermove', function (ev) {\n      if (!dragging) return;\n      var ang = pointerAngle(ev);\n      var d = ang - lastAngle;\n      if (d > Math.PI) d -= Math.PI * 2;\n      if (d < -Math.PI) d += Math.PI * 2;\n      if (Math.abs(d) > 0.01) moved = true;\n      lastAngle = ang;\n      if (moved) applyScratch(d);\n    });\n\n    function endDrag(ev) {\n      if (!dragging) return;\n      dragging = false;\n      wrap.classList.remove('dragging');\n      platter.style.transform = '';\n      if (wrap.releasePointerCapture && ev && ev.pointerId != null) {\n        try { wrap.releasePointerCapture(ev.pointerId); } catch (e) {}\n      }\n      if (!moved && deck.track) {\n        togglePlay(id);\n      }\n    }\n    wrap.addEventListener('pointerup', endDrag);\n    wrap.addEventListener('pointercancel', endDrag);\n\n    wrap.addEventListener('wheel', function (ev) {\n      var a = deck.audio;\n      var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n      if (dur <= 0) return;\n      ev.preventDefault();\n      var step = ev.shiftKey ? 2.0 : 0.5;\n      var dir = ev.deltaY > 0 ? 1 : -1;\n      a.currentTime = clamp((a.currentTime || 0) + dir * step, 0, Math.max(0, dur - 0.05));\n      renderWave(deck, true);\n    }, { passive: false });\n  }\n  wirePlatter('A');\n  wirePlatter('B');\n\n  /* ---------------- master output visualizer (STFT HEAT / FFT / SCOPE) ---------------- */\n  var outCanvas = $('wave-output');\n  var outReadout = $('output-readout');\n  var outScale = $('output-scale');\n  var outMode = 'heat';\n  var outFreqBuf = null;\n  var outTimeBuf = null;\n  var outPeaks = new Float32Array(96);\n  var outOffCanvas = null;\n\n  function heatColor(v) {\n    // Paleta térmica gUn: preto -> chumbo -> cinza aço -> vermelho vivo -> branco quente\n    v = clamp(v, 0, 1);\n    var stops = [\n      [0.00, 5, 5, 7],\n      [0.20, 32, 32, 38],\n      [0.42, 92, 92, 100],\n      [0.64, 178, 42, 52],\n      [0.84, 229, 45, 59],\n      [1.00, 255, 232, 234]\n    ];\n    for (var i = 1; i < stops.length; i++) {\n      if (v <= stops[i][0]) {\n        var a = stops[i - 1], b = stops[i];\n        var t = (v - a[0]) / (b[0] - a[0]);\n        return [\n          Math.round(a[1] + (b[1] - a[1]) * t),\n          Math.round(a[2] + (b[2] - a[2]) * t),\n          Math.round(a[3] + (b[3] - a[3]) * t)\n        ];\n      }\n    }\n    return [255, 232, 234];\n  }\n\n  function setOutputMode(mode) {\n    outMode = mode;\n    document.querySelectorAll('#output-modes .out-mode').forEach(function (btn) {\n      btn.classList.toggle('active', btn.dataset.outMode === mode);\n    });\n    if (outScale) {\n      outScale.style.display = mode === 'heat' ? 'flex' : 'none';\n    }\n    if (outCanvas) {\n      var cctx = outCanvas.getContext('2d');\n      if (cctx) {\n        cctx.fillStyle = '#050506';\n        cctx.fillRect(0, 0, outCanvas.width, outCanvas.height);\n      }\n    }\n  }\n\n  document.querySelectorAll('#output-modes .out-mode').forEach(function (btn) {\n    btn.addEventListener('click', function () { setOutputMode(btn.dataset.outMode); });\n  });\n  if (outCanvas) {\n    outCanvas.addEventListener('click', function () {\n      var order = ['heat', 'fft', 'scope'];\n      setOutputMode(order[(order.indexOf(outMode) + 1) % order.length]);\n    });\n  }\n\n  function renderOutputWave() {\n    if (!outCanvas) return;\n    var rect = outCanvas.getBoundingClientRect();\n    if (rect.width < 20 || rect.height < 16) return;\n    var w = Math.round(rect.width);\n    var h = Math.round(rect.height);\n    if (outCanvas.width !== w || outCanvas.height !== h) {\n      outCanvas.width = w;\n      outCanvas.height = h;\n      var initCtx = outCanvas.getContext('2d');\n      initCtx.fillStyle = '#050506';\n      initCtx.fillRect(0, 0, w, h);\n    }\n    var ctx = outCanvas.getContext('2d');\n    var an = audioGraph && audioGraph.masterAnalyser ? audioGraph.masterAnalyser : null;\n    var sr = audioGraph && audioGraph.ctx ? audioGraph.ctx.sampleRate : 48000;\n    var anyPlaying = !!((decks.A && !decks.A.audio.paused && !decks.A.audio.ended) || (decks.B && !decks.B.audio.paused && !decks.B.audio.ended));\n\n    if (an && (!outFreqBuf || outFreqBuf.length !== an.frequencyBinCount)) {\n      outFreqBuf = new Uint8Array(an.frequencyBinCount);\n      outTimeBuf = new Uint8Array(an.fftSize);\n    }\n\n    var rmsDb = -Infinity;\n    if (an && anyPlaying) {\n      an.getByteFrequencyData(outFreqBuf);\n      an.getByteTimeDomainData(outTimeBuf);\n      var sum = 0;\n      for (var s = 0; s < outTimeBuf.length; s++) {\n        var norm = (outTimeBuf[s] - 128) / 128;\n        sum += norm * norm;\n      }\n      var rms = Math.sqrt(sum / outTimeBuf.length);\n      rmsDb = rms > 0.0001 ? 20 * Math.log10(rms) : -Infinity;\n    } else if (outFreqBuf) {\n      outFreqBuf.fill(0);\n      outTimeBuf.fill(128);\n    }\n\n    if (outReadout) {\n      var modeLabel = outMode === 'heat' ? 'STFT LOG' : (outMode === 'fft' ? 'FFT PEAK' : 'SCOPE');\n      var dbText = isFinite(rmsDb) ? rmsDb.toFixed(1) + ' dB' : '−∞ dB';\n      outReadout.textContent = modeLabel + ' · ' + dbText;\n    }\n\n    if (outMode === 'heat') {\n      var shift = 2;\n      if (!outOffCanvas) outOffCanvas = document.createElement('canvas');\n      if (outOffCanvas.width !== w || outOffCanvas.height !== h) {\n        outOffCanvas.width = w;\n        outOffCanvas.height = h;\n      }\n      var octx = outOffCanvas.getContext('2d');\n      octx.drawImage(outCanvas, 0, 0);\n      ctx.drawImage(outOffCanvas, -shift, 0);\n\n      var col = ctx.createImageData(shift, h);\n      var d = col.data;\n      var bins = outFreqBuf ? outFreqBuf.length : 0;\n      var minF = 35, maxF = Math.min(18000, sr / 2);\n      var logMin = Math.log(minF), logMax = Math.log(maxF);\n      for (var y = 0; y < h; y++) {\n        var normY = 1 - y / Math.max(1, h - 1);\n        var freq = Math.exp(logMin + normY * (logMax - logMin));\n        var idx = bins ? clamp(Math.floor((freq / (sr / 2)) * bins), 0, bins - 1) : 0;\n        var mag = (bins && anyPlaying) ? Math.pow(outFreqBuf[idx] / 255, 1.15) : (y % 18 === 0 ? 0.08 : 0.0);\n        var rgb = heatColor(mag);\n        for (var dx = 0; dx < shift; dx++) {\n          var p = (y * shift + dx) * 4;\n          d[p] = rgb[0]; d[p + 1] = rgb[1]; d[p + 2] = rgb[2]; d[p + 3] = 255;\n        }\n      }\n      ctx.putImageData(col, w - shift, 0);\n      return;\n    }\n\n    ctx.fillStyle = '#050506';\n    ctx.fillRect(0, 0, w, h);\n\n    if (outMode === 'fft') {\n      var nb = 64;\n      var bw = w / nb;\n      var binsF = outFreqBuf ? outFreqBuf.length : 0;\n      var minFf = 35, maxFf = Math.min(18000, sr / 2);\n      var lMin = Math.log(minFf), lMax = Math.log(maxFf);\n      for (var i = 0; i < nb; i++) {\n        var f0 = Math.exp(lMin + (i / nb) * (lMax - lMin));\n        var f1 = Math.exp(lMin + ((i + 1) / nb) * (lMax - lMin));\n        var i0 = binsF ? clamp(Math.floor((f0 / (sr / 2)) * binsF), 0, binsF - 1) : 0;\n        var i1 = binsF ? clamp(Math.ceil((f1 / (sr / 2)) * binsF), i0 + 1, binsF) : 1;\n        var peakVal = 0;\n        if (binsF && anyPlaying) {\n          for (var k = i0; k < i1; k++) {\n            if (outFreqBuf[k] > peakVal) peakVal = outFreqBuf[k];\n          }\n        }\n        var v = peakVal / 255;\n        if (v > outPeaks[i]) outPeaks[i] = v;\n        else outPeaks[i] = Math.max(0, outPeaks[i] - 0.012);\n        var bh = Math.max(2, v * (h - 6));\n        var c = heatColor(v);\n        ctx.fillStyle = 'rgb(' + c[0] + ',' + c[1] + ',' + c[2] + ')';\n        ctx.fillRect(i * bw + 1, h - bh, Math.max(1, bw - 2), bh);\n        var py = h - Math.max(2, outPeaks[i] * (h - 6));\n        ctx.fillStyle = outPeaks[i] > 0.72 ? '#e52d3b' : 'rgba(255,255,255,0.65)';\n        ctx.fillRect(i * bw + 1, py, Math.max(1, bw - 2), 1.5);\n      }\n      return;\n    }\n\n    ctx.strokeStyle = 'rgba(255,255,255,0.08)';\n    ctx.lineWidth = 1;\n    ctx.beginPath();\n    ctx.moveTo(0, h / 2);\n    ctx.lineTo(w, h / 2);\n    ctx.stroke();\n    ctx.strokeStyle = anyPlaying ? '#e52d3b' : '#4b4b50';\n    ctx.lineWidth = 1.8;\n    ctx.beginPath();\n    var len = outTimeBuf ? outTimeBuf.length : 256;\n    for (var j = 0; j < len; j++) {\n      var x = (j / (len - 1)) * w;\n      var yv = (outTimeBuf && anyPlaying) ? (outTimeBuf[j] / 255) * h : h / 2;\n      if (j === 0) ctx.moveTo(x, yv);\n      else ctx.lineTo(x, yv);\n    }\n    ctx.stroke();\n  }\n\n  requestAnimationFrame(tick);\n})();\n</script>\n</body>\n</html>\n"))

  (module Audio
    (doc "Resolve playable audio stream URLs via yt-dlp.")
    (fn watch_url ((id String)) (returns String) (++ "https://music.youtube.com/watch?v=" id))

    (fn first_line
      (doc "First line of a string.")
      ((s String)) (returns String)
      (do
        (let lines (Std.String.split s (~on "\n")))
        (if (== (Std.Array.len lines) 0) "" (Std.Array.at lines 0))))

    (fn env_value ((name String)) (returns String)
      (do
        (let out (Std.Process.output (Std.Process.command "printenv" (~args [name]))))
        (if (Std.Process.is_success (.status out))
          (Std.String.trim (Std.Bytes.to_utf8_lossy (.stdout out)))
          "")))

    (fn cookies_path
      (doc "Path to the optional Netscape cookies file: GUN_COOKIES env var or ~/.config/gun/cookies.txt.")
      () (returns String)
      (do
        (let home (env_value "HOME"))
        (let configured (env_value "GUN_COOKIES"))
        (let default_path (if (== home "") "" (++ home "/.config/gun/cookies.txt")))
        (let candidate (if (!= configured "") configured default_path))
        (if (&& (!= candidate "") (Std.Files.Read.Service.exists candidate)) candidate "")))

    (fn cookies_from_browser
      (doc "Optional yt-dlp browser cookie source, e.g. GUN_COOKIES_FROM_BROWSER=chrome:Default.")
      () (returns String)
      (env_value "GUN_COOKIES_FROM_BROWSER"))

    (fn cookie_header
      (doc "Netscape cookies file converted into an HTTP Cookie header for youtube.com and google.com.")
      () (returns String)
      (do
        (let path (cookies_path))
        (if (== path "")
          ""
          (do
            (let read (Std.Process.output (Std.Process.command "cat" (~args [path]))))
            (if (Std.Process.is_success (.status read))
              (do
                (let text (Std.Bytes.to_utf8_lossy (.stdout read)))
                (let lines (Std.String.split text (~on "\n")))
                (let (mut out) "")
                (for (line lines)
                  (let trimmed (Std.String.trim line))
                  (if (!= trimmed "")
                    (do
                      (let clean
                        (if (Std.String.starts_with trimmed (~prefix "#HttpOnly_"))
                          (match (Std.String.split_once trimmed (~on "#HttpOnly_"))
                            ((Std.Option.Some parts) (.after parts))
                            (_ trimmed))
                          trimmed))
                      (let fields (Std.String.split clean (~on "\t")))
                      (if (>= (Std.Array.len fields) 7)
                        (do
                          (let domain (Std.Array.at fields 0))
                          (let name (Std.Array.at fields 5))
                          (let value (Std.Array.at fields 6))
                          (if (&&
                              (!= name "")
                              (||
                                (Std.String.ends_with domain (~suffix "youtube.com"))
                                (Std.String.ends_with domain (~suffix "google.com"))))
                            (set out
                              (if (== out "")
                                (++ name (++ "=" value))
                                (++ out (++ "; " (++ name (++ "=" value))))))))
                        ()))))
                out)
              "")))))

    (fn resolve
      (doc "Resolve a direct audio stream URL: direct InnerTube player first (with cached visitorData), yt-dlp as fallback.")
      ((id String) (known (Std.Option String))) (returns Resolved)
      (do
        (let has_cookies (!= (cookie_header) ""))
        (let (mut visitor)
          (match known
            ((Std.Option.Some v) v)
            (_ "")))
        (let (mut done) false)
        (let (mut url) "")
        (let (mut source) "")
        (let (mut last_err) "resolver failed")
        (if (!= visitor "")
          (match (direct_url id visitor)
            ((Std.Option.Some u)
              (if (allowed_url u)
                (do (set url u) (set source "innertube") (set done true))
                (set last_err "audio url rejected")))
            (_ (set last_err "innertube empty"))))
        (if (Std.Bool.not done)
          (match (fetch_visitor)
            ((Std.Option.Some v)
              (do
                (set visitor v)
                (match (direct_url id v)
                  ((Std.Option.Some u)
                    (if (allowed_url u)
                      (do (set url u) (set source "innertube") (set done true))
                      (set last_err "audio url rejected")))
                  (_ (set last_err "innertube empty")))))
            (_ (set last_err "visitor unavailable"))))
        (if (Std.Bool.not done)
          (match (resolve_ytdlp id)
            (u (do (set url u) (set source "yt-dlp") (set done true)))
            ((error (:audio msg)) (do (set last_err msg)))
            ((error _) (do (set last_err "yt-dlp failed")))))
        (if done
          (Resolved .url url .visitor visitor .source source .cookies has_cookies)
          (error (:audio last_err)))))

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
        ((error _) false)))

    (fn allowed_url
      (doc "Allow only direct audio URLs hosted on googlevideo.com.")
      ((url String)) (returns Bool)
      (if (Std.String.starts_with url (~prefix "https://"))
        (match (Std.Url.Web.parse url)
          (parsed
            (do
              (let host (.host parsed))
              (||
                (Std.String.ends_with host (~suffix ".googlevideo.com"))
                (== host "googlevideo.com"))))
          ((error _) false))
        false))

    (fn parse_range
      (doc "Parse a single Range header value, returning None for unsupported forms.")
      ((hdr String)) (returns (Std.Option ByteRange))
      (do
        (let trimmed (Std.String.trim_ascii hdr))
        (if (Std.Bool.not (Std.String.starts_with trimmed (~prefix "bytes=")))
          Std.Option.None
          (match (Std.String.split_once trimmed (~on "="))
            ((Std.Option.Some eqparts)
              (do
                (let spec
                  (match (Std.String.split_once (.after eqparts) (~on ","))
                    ((Std.Option.Some multi) (.before multi))
                    (Std.Option.None (.after eqparts))))
                (match (Std.String.split_once spec (~on "-"))
                  ((Std.Option.Some parts)
                    (do
                      (let start_s (Std.String.trim_ascii (.before parts)))
                      (let end_s (Std.String.trim_ascii (.after parts)))
                      (match (Std.String.to_int start_s)
                        ((Std.Option.Some start)
                          (if (== end_s "")
                            (Std.Option.Some (ByteRange .start start .end Std.Option.None))
                            (match (Std.String.to_int end_s)
                              ((Std.Option.Some end)
                                (Std.Option.Some
                                  (ByteRange .start start .end (Std.Option.Some end))))
                              (Std.Option.None
                                (Std.Option.Some (ByteRange .start start .end Std.Option.None))))))
                        (Std.Option.None Std.Option.None))))
                  (Std.Option.None Std.Option.None))))
            (Std.Option.None Std.Option.None)))))

    (fn proxy
      (doc "Fetch a capped byte range (or full body when no Range is requested) from an allowed googlevideo URL, with Server-Timing metadata.")
      ((url String) (range (Std.Option ByteRange))) (returns Std.Http.EncodedBody) (errors)
      (if (Std.Bool.not (allowed_url url))
        (Std.Http.EncodedBody.of
          (~status 400)
          (~content_type "text/plain; charset=utf-8")
          (Std.String.to_bytes "invalid audio url"))
        (do
          (let t0 (Std.Time.Clock.Service.monotonic_nanos))
          (let (mut req_headers) [(Std.Http.Header.text "user-agent" "Mozilla/5.0")])
          (match range
            ((Std.Option.Some r)
              (do
                (let cap (+ (.start r) 262143))
                (let end
                  (match (.end r)
                    ((Std.Option.Some e) (if (< e cap) e cap))
                    (Std.Option.None cap)))
                (set req_headers
                  (Std.Array.push
                    req_headers
                    (Std.Http.Header.text
                      "range"
                      (++
                        (++ "bytes=" (Std.Int.to_string (.start r)))
                        (++ "-" (Std.Int.to_string end))))))))
            (Std.Option.None ()))
          (match (Std.Url.Web.parse url)
            (parsed
              (do
                (let req
                  (Std.Http.Request.make Std.Http.Method.Get parsed req_headers (Std.Bytes.empty)))
                (match (Std.Http.send req)
                  (resp
                    (do
                      (let t1 (Std.Time.Clock.Service.monotonic_nanos))
                      (let dur_us (/ (- t1 t0) 1000))
                      (let dur_ms (/ dur_us 1000))
                      (let ct
                        (match (Std.Http.Header.get_text (.headers resp) "content-type")
                          ((Std.Option.Some v) v)
                          (Std.Option.None "application/octet-stream")))
                      (let (mut out_headers)
                        [
                          (Std.Http.Header.text "accept-ranges" "bytes")
                          (Std.Http.Header.text "cache-control" "private, max-age=3600")
                          (Std.Http.Header.text
                            "server-timing"
                            (++ "gun_proxy;dur=" (Std.Int.to_string dur_ms)))
                          (Std.Http.Header.text "x-gun-proxy-us" (Std.Int.to_string dur_us))
                        ])
                      (match (Std.Http.Header.get_text (.headers resp) "content-range")
                        ((Std.Option.Some cr)
                          (set out_headers
                            (Std.Array.push out_headers (Std.Http.Header.text "content-range" cr))))
                        (Std.Option.None ()))
                      (Std.Http.EncodedBody.of
                        (~status (.status resp))
                        (~content_type ct)
                        (~headers out_headers)
                        (.body resp))))
                  ((error _)
                    (Std.Http.EncodedBody.of
                      (~status 502)
                      (~content_type "text/plain; charset=utf-8")
                      (Std.String.to_bytes "upstream_failed"))))))
            ((error _)
              (Std.Http.EncodedBody.of
                (~status 400)
                (~content_type "text/plain; charset=utf-8")
                (Std.String.to_bytes "invalid audio url")))))))

    (fn thumb_url (u)
      (if (Std.String.starts_with u (~prefix "https://"))
        (match (Std.Url.Web.parse u)
          (parsed
            (do
              (let host (.host parsed))
              (if (||
                  (Std.String.ends_with host (~suffix ".ytimg.com"))
                  (Std.String.ends_with host (~suffix ".googleusercontent.com"))
                  (Std.String.ends_with host (~suffix ".ggpht.com")))
                (do
                  (let headers [(Std.Http.Header.text "user-agent" "Mozilla/5.0")])
                  (let req
                    (Std.Http.Request.make Std.Http.Method.Get parsed headers (Std.Bytes.empty)))
                  (match (Std.Http.send req)
                    (resp
                      (if (== (.status resp) 200)
                        (do
                          (let ct
                            (match (Std.Http.Header.get_text (.headers resp) "content-type")
                              ((Std.Option.Some v) v)
                              (Std.Option.None "image/jpeg")))
                          (Std.Http.EncodedBody.of
                            (~status 200)
                            (~content_type ct)
                            (~headers
                              [(Std.Http.Header.text "cache-control" "private, max-age=86400")])
                            (.body resp)))
                        (Std.Http.EncodedBody.of
                          (~status (.status resp))
                          (~content_type "text/plain; charset=utf-8")
                          (Std.String.to_bytes "upstream image failed"))))
                    ((error _)
                      (Std.Http.EncodedBody.of
                        (~status 502)
                        (~content_type "text/plain; charset=utf-8")
                        (Std.String.to_bytes "image_failed")))))
                (Std.Http.EncodedBody.of
                  (~status 400)
                  (~content_type "text/plain; charset=utf-8")
                  (Std.String.to_bytes "invalid image url")))))
          ((error _)
            (Std.Http.EncodedBody.of
              (~status 400)
              (~content_type "text/plain; charset=utf-8")
              (Std.String.to_bytes "invalid image url"))))
        (Std.Http.EncodedBody.of
          (~status 400)
          (~content_type "text/plain; charset=utf-8")
          (Std.String.to_bytes "invalid image url"))))

    (type Resolved (record (.url String) (.visitor String) (.source String) (.cookies Bool)))

    (type PlayerClient
      (record
        (.clientName String)
        (.clientVersion String)
        (.deviceMake String)
        (.deviceModel String)
        (.userAgent String)
        (.osName String)
        (.osVersion String)
        (.hl String)
        (.gl String)
        (.visitorData String)))

    (type PlayerContext (record (.client PlayerClient)))

    (type PlayerBody
      (record
        (.context PlayerContext)
        (.videoId String)
        (.contentCheckOk Bool)
        (.racyCheckOk Bool)))

    (fn string_field ((v Std.Wire.Value) (key String)) (returns (Std.Option String))
      (match (Std.Wire.Value.get v key)
        ((Std.Option.Some (Std.Wire.Value.String s)) (Std.Option.Some s))
        (_ Std.Option.None)))

    (fn dig ((v Std.Wire.Value) (keys (Std.Array String))) (returns (Std.Option Std.Wire.Value))
      (Std.Array.fold
        keys
        (~init (Std.Option.Some v))
        (~f
          (fn (acc key)
            (match acc
              ((Std.Option.Some cur) (Std.Wire.Value.get cur key))
              (_ Std.Option.None))))))

    (fn extract_visitor ((html String)) (returns (Std.Option String))
      (match (Std.String.split_once html (~on "\"visitorData\":\""))
        ((Std.Option.Some first)
          (match (Std.String.split_once (.after first) (~on "\""))
            ((Std.Option.Some second)
              (if (== (.before second) "") Std.Option.None (Std.Option.Some (.before second))))
            (_ Std.Option.None)))
        (_ Std.Option.None)))

    (fn fetch_visitor () (returns (Std.Option String))
      (do
        (let url (Std.Url.Web.parse "https://music.youtube.com/"))
        (let base_headers
          [
            (Std.Http.Header.text
              "user-agent"
              "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15")
            (Std.Http.Header.text "accept-language" "pt-BR,pt;q=0.9")
          ])
        (let cookie (cookie_header))
        (let headers
          (if (!= cookie "")
            (Std.Array.push base_headers (Std.Http.Header.text "cookie" cookie))
            base_headers))
        (let req (Std.Http.Request.make Std.Http.Method.Get url headers (Std.Bytes.empty)))
        (let resp (Std.Http.send req))
        (if (== (.status resp) 200)
          (extract_visitor (Std.Bytes.to_utf8_lossy (.body resp)))
          Std.Option.None)))

    (fn audio_rate ((item Std.Wire.Value)) (returns Int)
      (match (Std.Wire.Value.get item "bitrate")
        ((Std.Option.Some (Std.Wire.Value.Number text))
          (match (Std.String.to_int text)
            ((Std.Option.Some n) n)
            (_ 0)))
        (_ 0)))

    (fn is_audio_item ((item Std.Wire.Value)) (returns Bool)
      (match (string_field item "mimeType")
        ((Std.Option.Some mime) (Std.String.contains mime (~needle "audio")))
        (_ false)))

    (fn item_url ((item Std.Wire.Value)) (returns (Std.Option String))
      (match (string_field item "url")
        ((Std.Option.Some u) (if (== u "") Std.Option.None (Std.Option.Some u)))
        (_ Std.Option.None)))

    (fn best_audio ((arr (Std.Array Std.Wire.Value))) (returns (Std.Option String))
      (do
        (let (mut best) "")
        (let (mut best_rate) -1)
        (for (item arr)
          (if (is_audio_item item)
            (match (item_url item)
              ((Std.Option.Some cand)
                (do
                  (let rate (audio_rate item))
                  (if (> rate best_rate) (do (set best cand) (set best_rate rate)) ())))
              (_ ()))
            ()))
        (if (== best "") Std.Option.None (Std.Option.Some best))))

    (fn parse_player ((raw String)) (returns (Std.Option String))
      (match (Std.Json.parse raw)
        ((error _) Std.Option.None)
        (root
          (match (dig root ["streamingData" "adaptiveFormats"])
            ((Std.Option.Some (Std.Wire.Value.Array arr)) (best_audio arr))
            (_ Std.Option.None)))))

    (fn direct_url ((id String) (visitor String)) (returns (Std.Option String))
      (do
        (let url
          (Std.Url.Web.parse "https://music.youtube.com/youtubei/v1/player?prettyPrint=false"))
        (let base_headers
          [
            (Std.Http.Header.text "content-type" "application/json")
            (Std.Http.Header.text
              "user-agent"
              "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15")
            (Std.Http.Header.text "origin" "https://music.youtube.com")
            (Std.Http.Header.text "referer" "https://music.youtube.com/")
          ])
        (let cookie (cookie_header))
        (let headers
          (if (!= cookie "")
            (Std.Array.push base_headers (Std.Http.Header.text "cookie" cookie))
            base_headers))
        (let body
          (Std.Json.encode
            (PlayerBody
              .context (PlayerContext
                .client (PlayerClient
                  .clientName "VISIONOS"
                  .clientVersion "1.02"
                  .deviceMake "Apple"
                  .deviceModel "RealityDevice17,1"
                  .userAgent "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
                  .osName "visionOS"
                  .osVersion "26.5.23O471"
                  .hl "pt-BR"
                  .gl "BR"
                  .visitorData visitor))
              .videoId id
              .contentCheckOk true
              .racyCheckOk true)))
        (let req
          (Std.Http.Request.make Std.Http.Method.Post url headers (Std.String.to_bytes body)))
        (let resp (Std.Http.send req))
        (if (== (.status resp) 200)
          (parse_player (Std.Bytes.to_utf8_lossy (.body resp)))
          Std.Option.None)))

    (fn resolve_ytdlp
      (doc "Fallback resolver via yt-dlp, validating the returned URL. Uses a temp copy of the cookies file so yt-dlp cannot rewrite the original.")
      ((id String)) (returns String)
      (do
        (let cookie_path (cookies_path))
        (let browser (cookies_from_browser))
        (let temp_path "/tmp/gun-ytdlp-cookies.txt")
        (let (mut use_cookie_file) (!= cookie_path ""))
        (let (mut args) ["-f" "bestaudio/best" "-g" "--no-playlist" "--no-warnings" (watch_url id)])
        (if use_cookie_file
          (do
            (set args (Std.Array.push args "--cookies"))
            (set args (Std.Array.push args temp_path))))
        (if (&& (!= browser "") (Std.Bool.not use_cookie_file))
          (do
            (set args (Std.Array.push args "--cookies-from-browser"))
            (set args (Std.Array.push args browser))))
        (let (mut attempt) 0)
        (let (mut done) false)
        (let (mut url) "")
        (let (mut last_err) "yt-dlp failed")
        (while (&& (< attempt 4) (Std.Bool.not done))
          (do
            (set attempt (+ attempt 1))
            (if use_cookie_file
              (do
                (let _copy
                  (Std.Process.output (Std.Process.command "cp" (~args [cookie_path temp_path]))))
                ())
              ())
            (let out (Std.Process.output (Std.Process.command "yt-dlp" (~args args))))
            (let stdout_text (Std.String.trim (Std.Bytes.to_utf8_lossy (.stdout out))))
            (if (&& (Std.Process.is_success (.status out)) (!= stdout_text ""))
              (do
                (let candidate (first_line stdout_text))
                (if (url_works candidate)
                  (do (set url candidate) (set done true))
                  (set last_err "audio url rejected by CDN")))
              (set last_err (Std.String.trim (Std.Bytes.to_utf8_lossy (.stderr out)))))))
        (if done url (error (:audio last_err))))))

  (type StreamReply
    (doc "Direct audio stream URL returned to the browser.")
    (record (.url String) (.visitor String) (.source String) (.cookies Bool)))

  (type Item
    (doc "Search/library item")
    (record
      (.kind String)
      (.id String)
      (.title String)
      (.subtitle String)
      (.detail String)
      (.duration String)
      (.thumb String)
      (.subtype String)))

  (type BrowsePage
    (doc "Browse page")
    (record
      (.kind String)
      (.id String)
      (.title String)
      (.subtitle String)
      (.thumb String)
      (.description String)
      (.meta String)
      (.tracks (Std.Array Track))
      (.sections (Std.Array BrowseSection))))

  (type ByteRange
    (doc "Requested byte range for audio proxy")
    (record (.start Int) (.end (Std.Option Int))))

  (type AudioQuery (doc "Query params for same-origin audio streaming proxy") (record (.u String)))

  (type BrowseSection
    (doc "A section on a browse page")
    (record (.title String) (.kind String) (.items (Std.Array Item))))

  (type ThumbQuery (doc "Query params for same-origin thumbnail proxy") (record (.u String)))

  (type StreamQuery
    (doc "Optional visitorData cache passed by the client to skip the homepage fetch.")
    (record (.v (Std.Option String) (= Std.Option.None)))))
