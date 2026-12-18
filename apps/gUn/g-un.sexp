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
                  (StreamReply .url (.url res) .visitor (.visitor res) .source (.source res) .cookies (.cookies res)))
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
      "<!doctype html>\n<html lang=\"pt-BR\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>gUn — DJ Console</title>\n<style>\n  :root {\n    color-scheme: dark;\n    --bg: #07070c;\n    --panel: rgba(17, 18, 28, 0.86);\n    --panel-2: rgba(27, 29, 44, 0.9);\n    --line: #272b3c;\n    --fg: #f4f5fa;\n    --muted: #939bb3;\n    --dim: #5f6780;\n    --accent: #ff2d55;\n    --accent-2: #ff6b81;\n    --accent-b: #22d3ee;\n    --accent-b2: #67e8f9;\n    --gold: #f5c542;\n    --ok: #34d399;\n    --danger: #fb7185;\n    --radius: 18px;\n  }\n  * { box-sizing: border-box; }\n  html, body { margin: 0; min-height: 100%; }\n  body {\n    background:\n      radial-gradient(1100px 520px at 8% -8%, rgba(255, 45, 85, 0.20), transparent 60%),\n      radial-gradient(900px 480px at 96% 4%, rgba(34, 211, 238, 0.15), transparent 55%),\n      radial-gradient(800px 600px at 50% 110%, rgba(245, 197, 66, 0.07), transparent 60%),\n      var(--bg);\n    color: var(--fg);\n    font: 14px/1.45 system-ui, -apple-system, \"Segoe UI\", Roboto, sans-serif;\n    min-height: 100vh;\n  }\n  body::before {\n    content: \"\";\n    position: fixed; inset: 0;\n    background-image: linear-gradient(rgba(255,255,255,.025) 1px, transparent 1px), linear-gradient(90deg, rgba(255,255,255,.025) 1px, transparent 1px);\n    background-size: 44px 44px;\n    pointer-events: none;\n    mask-image: radial-gradient(ellipse at center, black 30%, transparent 80%);\n  }\n  button { font: inherit; color: inherit; cursor: pointer; }\n  input { font: inherit; }\n\n  #app { position: relative; max-width: 1520px; margin: 0 auto; padding: 16px 18px 26px; }\n\n  /* ---------- top bar ---------- */\n  .topbar {\n    display: flex; align-items: center; gap: 18px; flex-wrap: wrap;\n    margin-bottom: 16px;\n  }\n  .brand { display: flex; align-items: baseline; gap: 10px; flex: none; }\n  .logo {\n    font-size: 30px; font-weight: 850; letter-spacing: -0.055em;\n    background: linear-gradient(100deg, var(--accent) 10%, var(--accent-2) 55%, var(--accent-b) 100%);\n    -webkit-background-clip: text; background-clip: text; color: transparent;\n    filter: drop-shadow(0 0 14px rgba(255, 45, 85, 0.35));\n  }\n  .tag {\n    font-size: 10px; letter-spacing: 0.22em; font-weight: 700; color: var(--muted);\n    border: 1px solid var(--line); border-radius: 999px; padding: 3px 8px;\n  }\n  .search { display: flex; gap: 8px; flex: 1; min-width: 260px; max-width: 620px; }\n  #q {\n    flex: 1; padding: 11px 16px; border-radius: 999px; border: 1px solid var(--line);\n    background: rgba(13, 14, 22, 0.85); color: var(--fg); font-size: 14px; outline: none;\n  }\n  #q:focus { border-color: var(--accent); box-shadow: 0 0 0 3px rgba(255, 45, 85, 0.2); }\n  .btn {\n    border: 1px solid var(--line); background: var(--panel-2); border-radius: 999px;\n    padding: 9px 16px; font-size: 13px; font-weight: 600;\n  }\n  .btn:hover { border-color: var(--accent); }\n  .top-status {\n    margin-left: auto; font-size: 12px; color: var(--muted);\n    padding: 7px 12px; border: 1px solid var(--line); border-radius: 999px;\n    background: rgba(13, 14, 22, 0.6); max-width: 380px;\n    white-space: nowrap; overflow: hidden; text-overflow: ellipsis;\n  }\n\n  /* ---------- layout ---------- */\n  .workspace { display: grid; grid-template-columns: 420px minmax(0, 1fr); gap: 16px; align-items: start; }\n  @media (max-width: 1240px) {\n    .workspace { grid-template-columns: 1fr; }\n    .library { order: -1; position: static; max-height: none; }\n    .library #results { max-height: 460px; flex: none; }\n  }\n\n  /* ---------- library ---------- */\n  .library {\n    background: linear-gradient(180deg, rgba(20, 22, 35, 0.94), rgba(11, 12, 20, 0.92));\n    border: 1px solid var(--line); border-radius: var(--radius);\n    padding: 15px 15px 13px; backdrop-filter: blur(14px);\n    box-shadow: 0 18px 50px rgba(0, 0, 0, 0.35), inset 0 1px 0 rgba(255,255,255,.04);\n    position: sticky; top: 12px; max-height: calc(100vh - 105px);\n    display: flex; flex-direction: column; min-height: 0;\n  }\n  .panel-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; margin-bottom: 11px; }\n  .panel-title-wrap { display: flex; flex-direction: column; gap: 2px; }\n  .panel-head h2 { margin: 0; font-size: 12px; letter-spacing: 0.18em; text-transform: uppercase; color: var(--fg); }\n  .panel-sub { font-size: 9.5px; color: var(--dim); letter-spacing: 0.1em; text-transform: uppercase; }\n  #result-count { font-size: 10.5px; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 3px 8px; white-space: nowrap; }\n  #results { list-style: none; margin: 0; padding: 0 2px 2px 0; display: flex; flex-direction: column; gap: 5px; flex: 1; min-height: 120px; overflow: auto; scrollbar-width: thin; }\n  #results.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(116px, 1fr)); gap: 10px; align-content: start; }\n  .result {\n    display: grid; grid-template-columns: 50px minmax(0, 1fr) auto; gap: 10px; align-items: center;\n    padding: 6px; border-radius: 12px; border: 1px solid transparent; cursor: default;\n  }\n  .result:hover { background: var(--panel-2); border-color: var(--line); }\n  .result img { width: 50px; height: 50px; border-radius: 9px; object-fit: cover; background: #000; }\n  .result.has-index { grid-template-columns: 22px 50px minmax(0, 1fr) auto; }\n  .r-index { font-size: 10px; color: var(--dim); text-align: right; font-variant-numeric: tabular-nums; }\n  .result .meta { min-width: 0; }\n  .result .r-title { font-weight: 650; font-size: 13.5px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .result .r-sub { font-size: 11.5px; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 1px; }\n  .result .r-load { display: flex; gap: 4px; align-items: center; }\n  .load-btn {\n    width: 26px; height: 26px; border-radius: 8px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); font-size: 11px; font-weight: 800; display: grid; place-items: center;\n  }\n  .load-btn.a { color: var(--accent-2); }\n  .load-btn.b { color: var(--accent-b2); }\n  .load-btn.a:hover { border-color: var(--accent); background: rgba(255, 45, 85, 0.18); }\n  .load-btn.b:hover { border-color: var(--accent-b); background: rgba(34, 211, 238, 0.16); }\n  .result.ready .r-title::after { content: \" ●\"; color: var(--ok); font-size: 9px; vertical-align: middle; }\n  .library-hint { margin-top: 9px; font-size: 10.5px; color: var(--dim); line-height: 1.4; flex: none; }\n  .lib-tabs { display: flex; flex-wrap: wrap; gap: 4px; margin-bottom: 10px; flex: none; }\n  .lib-tab {\n    border: 1px solid var(--line); background: rgba(0, 0, 0, 0.28); color: var(--muted);\n    font-size: 10.5px; font-weight: 700; letter-spacing: 0.04em; padding: 5px 9px; border-radius: 999px;\n  }\n  .lib-tab:hover { border-color: var(--accent); color: var(--fg); }\n  .lib-tab.active {\n    background: linear-gradient(100deg, var(--accent), var(--accent-2)); color: #0a0a0f; border-color: transparent;\n  }\n  .result.kind-artist img { border-radius: 50%; }\n  .result.clickable { cursor: pointer; }\n\n  /* collection cards */\n  .result.card {\n    display: flex; flex-direction: column; align-items: stretch; gap: 6px;\n    padding: 8px; border-radius: 14px; border: 1px solid rgba(255,255,255,.07);\n    background: rgba(0, 0, 0, 0.22); cursor: pointer; min-width: 0;\n    transition: transform .12s ease, border-color .12s ease, background .12s ease;\n  }\n  .result.card:hover { background: rgba(29, 32, 50, 0.95); border-color: rgba(255, 45, 85, 0.45); transform: translateY(-1px); }\n  .result.card > img { width: 100%; height: auto; aspect-ratio: 1 / 1; border-radius: 10px; }\n  .result.card.kind-artist > img { border-radius: 50%; }\n  .result.card .card-body { min-width: 0; display: flex; flex-direction: column; gap: 3px; }\n  .result.card .r-title {\n    font-size: 12px; line-height: 1.25; font-weight: 650; white-space: normal;\n    display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden;\n  }\n  .result.card .r-sub { font-size: 10.5px; line-height: 1.25; margin-top: 0; }\n  .result .r-badge {\n    font-size: 8.5px; font-weight: 800; letter-spacing: 0.08em; padding: 2px 6px; border-radius: 5px;\n    border: 1px solid var(--line); color: var(--muted); white-space: nowrap;\n  }\n  .result .r-badge.album { color: var(--accent-2); border-color: rgba(255, 107, 129, 0.4); }\n  .result .r-badge.ep, .result .r-badge.single { color: var(--accent-b2); border-color: rgba(103, 232, 249, 0.4); }\n  .result.card .r-badge { align-self: flex-start; margin-top: 1px; }\n  .result .r-open { color: var(--dim); font-size: 18px; line-height: 1; padding: 0 2px; }\n  .result.clickable:hover .r-open { color: var(--fg); }\n  .fav-btn {\n    border: 0; background: transparent; color: var(--dim); font-size: 15px; line-height: 1;\n    width: 24px; height: 26px; padding: 0; display: grid; place-items: center;\n  }\n  .fav-btn:hover { color: var(--gold); }\n  .fav-btn.on { color: var(--gold); }\n  .lib-empty { padding: 18px 8px; color: var(--muted); font-size: 12px; text-align: center; line-height: 1.5; list-style: none; }\n\n  /* browse hero + sections */\n  .browse-head {\n    position: relative; overflow: clip; display: flex; flex-direction: column; gap: 8px;\n    padding: 10px; margin-bottom: 10px; flex: none;\n    border: 1px solid var(--line); border-radius: 16px; background: rgba(10, 11, 18, 0.65);\n  }\n  .browse-head.hidden { display: none; }\n  .browse-bg-img {\n    position: absolute; inset: -25%; width: 150%; height: 150%; object-fit: cover;\n    filter: blur(22px) saturate(1.25); opacity: .32; pointer-events: none;\n  }\n  .browse-head::after {\n    content: \"\"; position: absolute; inset: 0; pointer-events: none;\n    background: linear-gradient(180deg, rgba(10, 11, 18, 0.12), rgba(10, 11, 18, 0.88));\n  }\n  .browse-top { position: relative; z-index: 1; display: flex; align-items: center; justify-content: space-between; gap: 8px; }\n  .browse-kind { font-size: 9px; font-weight: 800; letter-spacing: .14em; text-transform: uppercase; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 3px 8px; background: rgba(0,0,0,.25); }\n  .browse-main { position: relative; z-index: 1; display: flex; align-items: center; gap: 12px; }\n  .browse-main img { width: 84px; height: 84px; border-radius: 16px; object-fit: cover; background: #000; flex: none; box-shadow: 0 8px 26px rgba(0, 0, 0, 0.55); }\n  .browse-head.kind-artist .browse-main img { border-radius: 50%; }\n  .browse-meta { min-width: 0; flex: 1; }\n  .browse-title { font-weight: 800; font-size: 20px; line-height: 1.1; letter-spacing: -0.02em; overflow-wrap: anywhere; }\n  .browse-sub { font-size: 11.5px; color: var(--muted); margin-top: 4px; line-height: 1.35; }\n  .browse-chips { display: flex; flex-wrap: wrap; gap: 5px; margin-top: 7px; }\n  .browse-chip { font-size: 9.5px; color: var(--muted); border: 1px solid var(--line); background: rgba(0, 0, 0, 0.28); border-radius: 999px; padding: 2px 7px; }\n  .browse-desc { position: relative; z-index: 1; font-size: 11px; line-height: 1.5; color: #b8bfd4; background: rgba(0, 0, 0, 0.25); border: 1px solid rgba(255,255,255,.05); border-radius: 10px; padding: 8px 10px; max-height: 148px; overflow-y: auto; scrollbar-width: thin; }\n  .browse-desc.clamped { display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; max-height: none; }\n  .browse-desc-toggle { position: relative; z-index: 1; align-self: flex-start; border: 0; background: none; color: var(--accent-b2); font-size: 10px; font-weight: 700; padding: 0 2px; }\n  .back-btn {\n    flex: none; width: 30px; height: 30px; border-radius: 9px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); color: var(--fg); font-size: 15px; display: grid; place-items: center;\n  }\n  .back-btn:hover { border-color: var(--accent); }\n\n  /* browse sections */\n  .browse-section { list-style: none; margin: 0 0 12px; padding: 0; }\n  .browse-section:last-child { margin-bottom: 0; }\n  .sec-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin: 2px 0 8px; }\n  .sec-title-wrap { display: flex; align-items: baseline; gap: 5px; min-width: 0; }\n  .sec-title { font-size: 12px; font-weight: 800; letter-spacing: 0.03em; color: var(--fg); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .sec-count { font-size: 10px; color: var(--dim); white-space: nowrap; }\n  .sec-toggle { border: 1px solid var(--line); background: rgba(0, 0, 0, 0.25); color: var(--muted); font-size: 10px; font-weight: 700; border-radius: 999px; padding: 3px 8px; white-space: nowrap; }\n  .sec-toggle:hover { color: var(--fg); border-color: var(--accent); }\n  .section-list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 5px; }\n  .section-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(112px, 1fr)); gap: 10px; }\n  .deck-fav {\n    border: 0; background: transparent; color: var(--dim); font-size: 18px; line-height: 1;\n    padding: 2px 2px 0 0; flex: none;\n  }\n  .deck-fav:hover { color: var(--gold); }\n  .deck-fav.on { color: var(--gold); }\n  .deck-fav:disabled { opacity: .35; cursor: default; }\n\n  /* ---------- console ---------- */\n  .console { display: grid; grid-template-columns: minmax(0, 1fr) 232px minmax(0, 1fr); gap: 14px; align-items: start; }\n  @media (max-width: 980px) {\n    .console { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); }\n    .mixer { grid-column: 1 / -1; order: 3; }\n  }\n  @media (max-width: 640px) { .console { grid-template-columns: 1fr; } }\n\n  .deck {\n    --a: var(--accent); --a2: var(--accent-2); --ag: rgba(255, 45, 85, 0.22);\n    position: relative; border-radius: var(--radius); padding: 14px;\n    background: linear-gradient(180deg, rgba(26, 20, 30, 0.92), rgba(14, 15, 24, 0.92));\n    border: 1px solid var(--line);\n    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.45), inset 0 1px 0 rgba(255, 255, 255, 0.04);\n    transition: border-color .18s ease, box-shadow .18s ease;\n  }\n  .deck.deck-b { --a: var(--accent-b); --a2: var(--accent-b2); --ag: rgba(34, 211, 238, 0.16); }\n  .deck::before {\n    content: \"\"; position: absolute; inset: 0 0 auto 0; height: 3px; border-radius: var(--radius) var(--radius) 0 0;\n    background: linear-gradient(90deg, var(--a), transparent 80%); opacity: .9;\n  }\n  .deck.active { border-color: var(--a); box-shadow: 0 20px 70px rgba(0, 0, 0, 0.5), 0 0 0 1px var(--a), 0 0 36px var(--ag); }\n  .deck-head { display: flex; align-items: flex-start; gap: 10px; margin-bottom: 12px; }\n  .deck-badge {\n    flex: none; font-size: 10px; font-weight: 800; letter-spacing: 0.16em; padding: 4px 9px;\n    border-radius: 7px; color: #0a0a0f; background: linear-gradient(100deg, var(--a), var(--a2));\n  }\n  .track-meta { min-width: 0; flex: 1; }\n  .track-title { font-weight: 700; font-size: 15px; line-height: 1.25; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .track-artist { color: var(--muted); font-size: 12px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 2px; }\n  .deck-state { font-size: 10px; letter-spacing: 0.1em; text-transform: uppercase; color: var(--dim); padding-top: 3px; white-space: nowrap; }\n  .deck.loading .deck-state { color: var(--gold); }\n  .deck.playing .deck-state { color: var(--ok); }\n  .deck.error .deck-state { color: var(--danger); }\n\n  .deck-body { display: flex; gap: 14px; align-items: center; }\n  .platter-wrap { flex: none; width: 176px; height: 176px; position: relative; }\n  .platter {\n    position: absolute; inset: 0; border-radius: 50%;\n    background:\n      conic-gradient(from 220deg, rgba(255,255,255,.08), transparent 28%, rgba(255,255,255,.05) 42%, transparent 62%, rgba(255,255,255,.09) 80%, transparent),\n      repeating-radial-gradient(circle at center, #1c1d25 0 3px, #12131a 3px 6px);\n    border: 1px solid rgba(255, 255, 255, 0.10);\n    box-shadow: inset 0 0 0 10px #0b0c12, 0 12px 34px rgba(0, 0, 0, 0.55), 0 0 30px var(--ag);\n    animation: spin 5s linear infinite;\n    animation-play-state: paused;\n  }\n  .deck.playing .platter { animation-play-state: running; }\n  @keyframes spin { to { transform: rotate(360deg); } }\n  .platter .cover {\n    position: absolute; inset: 50% auto auto 50%; width: 96px; height: 96px; margin: -48px 0 0 -48px;\n    border-radius: 50%; object-fit: cover; background: #050508; border: 2px solid rgba(255,255,255,.18);\n  }\n  .platter .cover.empty { display: none; }\n  .platter .spindle {\n    position: absolute; left: 50%; top: 50%; width: 12px; height: 12px; margin: -6px 0 0 -6px;\n    border-radius: 50%; background: radial-gradient(circle at 35% 35%, #fff, #888 45%, #222);\n    border: 1px solid rgba(0,0,0,.5);\n  }\n  .platter .glow-ring {\n    position: absolute; inset: -5px; border-radius: 50%; border: 1px solid var(--a); opacity: 0.28;\n    box-shadow: 0 0 24px var(--a);\n  }\n  .deck.playing .platter .glow-ring { opacity: 0.85; }\n\n  .deck-controls { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 10px; }\n  .time-row { display: flex; align-items: baseline; gap: 5px; font-variant-numeric: tabular-nums; }\n  #elapsed-A, #elapsed-B, #duration-A, #duration-B { font-size: 24px; font-weight: 750; letter-spacing: -0.02em; }\n  #duration-A, #duration-B { font-size: 14px; color: var(--muted); font-weight: 600; }\n  .time-sep { color: var(--dim); font-size: 13px; }\n  .tempo { display: flex; flex-direction: column; gap: 4px; }\n  .tempo label { font-size: 10px; letter-spacing: 0.14em; color: var(--muted); display: flex; justify-content: space-between; }\n  .tempo label span { color: var(--a2); font-variant-numeric: tabular-nums; letter-spacing: 0; }\n  .tempo input, .seek {\n    -webkit-appearance: none; appearance: none; width: 100%; height: 22px; background: transparent; cursor: pointer;\n  }\n  .tempo input::-webkit-slider-runnable-track, .seek::-webkit-slider-runnable-track {\n    height: 5px; border-radius: 999px; background: linear-gradient(90deg, var(--a), var(--a2));\n    opacity: .85;\n  }\n  .tempo input { --range-bg: #2a2e40; }\n  .tempo input::-webkit-slider-runnable-track { background: #2a2e40; }\n  .tempo input::-webkit-slider-thumb, .seek::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 16px; height: 16px; border-radius: 50%;\n    margin-top: -5.5px; background: #fff; border: 2px solid var(--a); box-shadow: 0 0 10px var(--a);\n  }\n  .seek::-webkit-slider-runnable-track { background: #262a3b; }\n  .transport { display: flex; gap: 8px; align-items: center; margin-top: 2px; }\n  .btn-cue {\n    flex: 1; height: 44px; border-radius: 12px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); color: var(--muted); font-weight: 800; letter-spacing: 0.12em; font-size: 12px;\n  }\n  .btn-cue:hover { color: var(--gold); border-color: var(--gold); }\n  .deck-pfl {\n    flex: none; font-size: 9px; font-weight: 800; letter-spacing: 0.08em;\n    padding: 3px 6px; border-radius: 6px; border: 1px solid var(--line);\n    background: rgba(0, 0, 0, 0.35); color: var(--muted); margin-top: 1px;\n  }\n  .deck-pfl:hover { color: var(--gold); border-color: var(--gold); }\n  .deck-pfl.active {\n    background: linear-gradient(100deg, var(--gold), #ffe58a); color: #0a0a0f;\n    border-color: transparent; box-shadow: 0 0 14px rgba(245, 197, 66, 0.35);\n  }\n  .btn-play {\n    width: 64px; height: 48px; border-radius: 14px; border: 0; font-size: 19px; font-weight: 800;\n    color: #0a0a0f; background: linear-gradient(100deg, var(--a), var(--a2));\n    box-shadow: 0 8px 24px var(--ag);\n    transition: transform .1s ease, filter .15s ease;\n  }\n  .btn-play:hover { filter: brightness(1.08); }\n  .btn-play:active { transform: scale(0.97); }\n  .btn-play.waiting { opacity: .65; cursor: progress; }\n\n  .wave-wrap { position: relative; height: 64px; margin-top: 12px; border-radius: 10px; overflow: hidden; background: rgba(5, 6, 11, 0.7); border: 1px solid var(--line); }\n  .wave { width: 100%; height: 100%; display: block; cursor: pointer; }\n  .seek-row { margin-top: 2px; }\n\n  .pads-section { margin-top: 10px; }\n  .pads-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 7px; }\n  .pads-tabs { display: flex; gap: 4px; padding: 3px; border-radius: 9px; background: rgba(0, 0, 0, 0.35); border: 1px solid var(--line); }\n  .pads-tabs .tab {\n    border: 0; background: transparent; color: var(--muted); font-size: 9.5px; font-weight: 800;\n    letter-spacing: 0.06em; padding: 5px 9px; border-radius: 6px; white-space: nowrap;\n  }\n  .pads-tabs .tab.active { background: var(--a); color: #0a0a0f; }\n  .pads-hint { font-size: 10.5px; color: var(--dim); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }\n  .pads { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 7px; }\n  .pad {\n    position: relative; height: 50px; border-radius: 11px; border: 1px solid var(--line);\n    background: linear-gradient(180deg, rgba(36, 39, 56, 0.9), rgba(18, 19, 28, 0.92));\n    display: flex; flex-direction: column; align-items: flex-start; justify-content: center;\n    padding: 7px 9px; transition: transform .08s ease, border-color .12s ease, box-shadow .15s ease;\n    user-select: none;\n  }\n  .pad:hover { border-color: var(--a); transform: translateY(-1px); }\n  .pad .p-label { font-size: 11px; font-weight: 800; letter-spacing: 0.06em; color: var(--muted); }\n  .pad .p-sub { font-size: 10px; color: var(--dim); font-variant-numeric: tabular-nums; margin-top: 1px; }\n  .pad.set { border-color: var(--a); box-shadow: 0 0 16px var(--ag), inset 0 0 16px var(--ag); }\n  .pad.set .p-label { color: var(--a2); }\n  .pad.active {\n    background: linear-gradient(100deg, var(--a), var(--a2)); border-color: transparent;\n    box-shadow: 0 0 22px var(--a); transform: translateY(-1px);\n  }\n  .pad.active .p-label, .pad.active .p-sub { color: #0a0a0f; }\n  .pad:active { transform: scale(0.97); }\n\n  /* ---------- mixer ---------- */\n  .mixer {\n    background: linear-gradient(180deg, rgba(22, 23, 36, 0.95), rgba(12, 13, 21, 0.95));\n    border: 1px solid var(--line); border-radius: var(--radius); padding: 14px 12px;\n    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.45), inset 0 1px 0 rgba(255,255,255,.04);\n    display: flex; flex-direction: column; gap: 12px;\n  }\n  .mixer-head { display: flex; align-items: center; justify-content: space-between; }\n  .mixer-badge { font-size: 10px; font-weight: 800; letter-spacing: 0.2em; color: var(--gold); }\n  .cache-pill { font-size: 10px; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 2px 7px; white-space: nowrap; }\n  .mixer-channels { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 8px; align-items: end; }\n  .channel { display: flex; flex-direction: column; align-items: center; gap: 7px; }\n  .ch-label { font-size: 10px; font-weight: 800; letter-spacing: 0.1em; color: var(--muted); }\n  .channel-a .ch-label { color: var(--accent-2); }\n  .channel-b .ch-label { color: var(--accent-b2); }\n  .master-block .ch-label { color: var(--gold); }\n  .level {\n    width: 12px; height: 84px; border-radius: 999px; background: #10111a; border: 1px solid var(--line);\n    display: flex; align-items: flex-end; overflow: hidden;\n  }\n  .level span { display: block; width: 100%; height: 0%; border-radius: 999px; transition: height .08s linear; }\n  .channel-a .level span { background: linear-gradient(0deg, var(--accent), var(--accent-2)); box-shadow: 0 0 12px rgba(255, 45, 85, 0.6); }\n  .channel-b .level span { background: linear-gradient(0deg, var(--accent-b), var(--accent-b2)); box-shadow: 0 0 12px rgba(34, 211, 238, 0.55); }\n  .master-block .level span { background: linear-gradient(0deg, #d9a514, var(--gold)); box-shadow: 0 0 12px rgba(245, 197, 66, 0.5); }\n\n  .vslider {\n    -webkit-appearance: none; appearance: none;\n    writing-mode: vertical-lr; direction: rtl;\n    width: 30px; height: 132px; background: transparent; cursor: pointer;\n  }\n  .vslider::-webkit-slider-runnable-track {\n    width: 5px; border-radius: 999px; background: linear-gradient(0deg, #3a3f57, #202333);\n  }\n  .vslider::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 24px; height: 14px; border-radius: 5px;\n    background: linear-gradient(180deg, #f4f5fa, #b8bfd4); border: 1px solid #0b0c13;\n    box-shadow: 0 2px 8px rgba(0,0,0,.6);\n  }\n  .ch-val { font-size: 10px; color: var(--muted); font-variant-numeric: tabular-nums; }\n\n  .xfader-block { display: flex; flex-direction: column; gap: 4px; padding-top: 4px; border-top: 1px solid var(--line); }\n  .xf-labels { display: flex; justify-content: space-between; font-size: 9px; letter-spacing: 0.12em; color: var(--dim); }\n  .xf-labels span:first-child { color: var(--accent-2); font-weight: 800; }\n  .xf-labels span:last-child { color: var(--accent-b2); font-weight: 800; }\n  .xfader {\n    -webkit-appearance: none; appearance: none; width: 100%; height: 26px; background: transparent; cursor: pointer;\n  }\n  .xfader::-webkit-slider-runnable-track {\n    height: 8px; border-radius: 999px;\n    background: linear-gradient(90deg, rgba(255, 45, 85, 0.85), rgba(140, 145, 170, 0.35) 50%, rgba(34, 211, 238, 0.85));\n    border: 1px solid rgba(255,255,255,.08);\n  }\n  .xfader::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 24px; height: 24px; border-radius: 7px; margin-top: -9px;\n    background: linear-gradient(180deg, #ffffff, #cdd3e6); border: 1px solid #0a0a10;\n    box-shadow: 0 2px 10px rgba(0,0,0,.7);\n  }\n  .mixer-foot { display: flex; flex-direction: column; gap: 3px; font-size: 10px; color: var(--dim); border-top: 1px solid var(--line); padding-top: 8px; line-height: 1.35; }\n  .mixer-foot b { color: var(--muted); font-weight: 600; }\n  .out-block { display: flex; flex-direction: column; gap: 6px; border-top: 1px solid var(--line); padding-top: 8px; }\n  .out-head { display: flex; align-items: center; justify-content: space-between; gap: 6px; }\n  .out-head-actions { display: flex; align-items: center; gap: 4px; }\n  .out-title-wrap { display: flex; align-items: center; gap: 4px; min-width: 0; }\n  .out-title { font-size: 9.5px; font-weight: 800; letter-spacing: 0.16em; color: var(--muted); }\n  .out-help {\n    flex: none; width: 16px; height: 16px; padding: 0; border-radius: 50%;\n    border: 1px solid var(--line); background: transparent; color: var(--muted);\n    font-size: 9px; font-weight: 800; line-height: 1;\n  }\n  .out-help:hover { color: var(--fg); border-color: var(--accent-b); }\n  .out-enable {\n    border: 1px solid var(--line); background: rgba(0, 0, 0, 0.3); color: var(--gold);\n    font-size: 8.5px; font-weight: 800; letter-spacing: 0.08em; border-radius: 999px; padding: 2px 7px; white-space: nowrap;\n  }\n  .out-enable:hover { border-color: var(--gold); }\n  .out-enable.hidden { display: none; }\n  .out-split { color: var(--accent-b2); }\n  .out-split:hover { border-color: var(--accent-b); }\n  .out-split.active { background: var(--accent-b); color: #0a0a0f; border-color: transparent; box-shadow: 0 0 12px rgba(34, 211, 238, 0.3); }\n  .out-row { display: grid; grid-template-columns: 38px minmax(0, 1fr); gap: 5px; align-items: center; font-size: 9px; color: var(--dim); }\n  .out-row.out-row-vol { grid-template-columns: 38px minmax(0, 1fr) 24px; }\n  .out-row.out-row-delay { grid-template-columns: 38px minmax(0, 1fr) 40px; }\n  .out-row.out-row-test { grid-template-columns: auto minmax(0, 1fr); gap: 6px; }\n  .out-row select:disabled { opacity: 0.45; cursor: not-allowed; }\n  .out-test { color: var(--accent-b2); }\n  .out-test:hover { border-color: var(--accent-b); }\n  .out-row select {\n    min-width: 0; width: 100%; background: #0d0e17; color: var(--fg); border: 1px solid var(--line);\n    border-radius: 6px; font-size: 9px; padding: 4px 5px; outline: none;\n  }\n  .out-row select:focus { border-color: var(--accent-b); }\n  .out-row input[type=\"range\"] { width: 100%; min-width: 0; accent-color: var(--gold); height: 14px; }\n  .out-val { font-size: 9px; color: var(--muted); font-variant-numeric: tabular-nums; text-align: right; }\n  .out-status { font-size: 9px; color: var(--dim); line-height: 1.3; overflow-wrap: anywhere; }\n  .out-status.warn { color: var(--gold); }\n  .out-status.err { color: var(--danger); }\n  .out-hint { padding: 4px 6px; border-radius: 7px; background: rgba(0, 0, 0, 0.24); border: 1px solid rgba(255,255,255,.05); }\n  .out-hint.warn { border-color: rgba(245, 197, 66, 0.28); background: rgba(245, 197, 66, 0.06); }\n  .out-hint.ok { color: var(--ok); border-color: rgba(52, 211, 153, 0.2); background: rgba(52, 211, 153, 0.05); }\n  .routing-modal { width: min(760px, 100%); }\n  .routing-help { display: flex; flex-direction: column; gap: 10px; font-size: 12px; line-height: 1.5; color: var(--muted); }\n  .routing-help h4 { margin: 0 0 2px; color: var(--fg); font-size: 10.5px; letter-spacing: 0.14em; text-transform: uppercase; }\n  .routing-help p { margin: 0; }\n  .routing-help ul { margin: 0; padding-left: 18px; display: flex; flex-direction: column; gap: 4px; }\n  .routing-help code { color: var(--fg); background: rgba(255,255,255,.06); padding: 1px 4px; border-radius: 4px; }\n  .routing-help .warn-line { color: var(--gold); }\n  .routing-devices { display: flex; flex-wrap: wrap; gap: 4px; margin-top: 4px; }\n  .routing-devices span { border: 1px solid var(--line); border-radius: 999px; padding: 2px 7px; font-size: 10px; color: var(--fg); background: rgba(0,0,0,.22); }\n\n  /* ---------- eq rack ---------- */\n  .eq-rack {\n    grid-column: 1 / -1;\n    display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.5fr) minmax(0, 1fr); gap: 12px;\n    background: linear-gradient(180deg, rgba(22, 23, 36, 0.95), rgba(12, 13, 21, 0.95));\n    border: 1px solid var(--line); border-radius: var(--radius); padding: 12px 14px;\n    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.45), inset 0 1px 0 rgba(255,255,255,.04);\n  }\n  @media (max-width: 980px) { .eq-rack { order: 4; } }\n  @media (max-width: 780px) { .eq-rack { grid-template-columns: 1fr; } }\n  .eq-group { border: 1px solid var(--line); border-radius: 12px; padding: 8px 10px 10px; background: rgba(0, 0, 0, 0.28); }\n  .eq-group-a { border-color: rgba(255, 45, 85, 0.28); }\n  .eq-group-b { border-color: rgba(34, 211, 238, 0.28); }\n  .eq-group-m { border-color: rgba(245, 197, 66, 0.3); }\n  .eq-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 6px; }\n  .eq-title { font-size: 10px; font-weight: 800; letter-spacing: 0.16em; color: var(--muted); }\n  .eq-group-a .eq-title { color: var(--accent-2); }\n  .eq-group-b .eq-title { color: var(--accent-b2); }\n  .eq-group-m .eq-title { color: var(--gold); }\n  .eq-reset {\n    border: 1px solid var(--line); background: rgba(0, 0, 0, 0.35); color: var(--dim);\n    font-size: 8.5px; font-weight: 800; letter-spacing: 0.1em; border-radius: 999px; padding: 2px 7px;\n  }\n  .eq-reset:hover { color: var(--fg); border-color: var(--accent); }\n  .eq-bands { display: flex; justify-content: space-around; gap: 4px; }\n  .eq-band { display: flex; flex-direction: column; align-items: center; gap: 4px; flex: 1; min-width: 0; }\n  .eq-freq { font-size: 9px; font-weight: 700; color: var(--muted); letter-spacing: 0.04em; }\n  .eq-val { font-size: 9px; color: var(--dim); font-variant-numeric: tabular-nums; min-width: 28px; text-align: center; }\n  .eq-slider-wrap { position: relative; display: flex; justify-content: center; }\n  .eq-slider-wrap::before {\n    content: \"\"; position: absolute; left: 50%; top: 50%; width: 14px; height: 1px;\n    background: rgba(255,255,255,.3); transform: translate(-50%, -50%); pointer-events: none;\n  }\n  .eq-slider {\n    -webkit-appearance: none; appearance: none; writing-mode: vertical-lr; direction: rtl;\n    width: 22px; height: 78px; background: transparent; cursor: pointer; position: relative; z-index: 1;\n  }\n  .eq-slider::-webkit-slider-runnable-track { width: 4px; border-radius: 999px; background: linear-gradient(0deg, #34384e, #222536); }\n  .eq-slider::-webkit-slider-thumb {\n    -webkit-appearance: none; appearance: none; width: 18px; height: 11px; border-radius: 4px;\n    background: linear-gradient(180deg, #f4f5fa, #b8bfd4); border: 1px solid #0b0c13;\n    box-shadow: 0 2px 6px rgba(0,0,0,.6);\n  }\n  .eq-group-a .eq-slider::-webkit-slider-thumb { background: linear-gradient(180deg, #ffd0d9, var(--accent)); }\n  .eq-group-b .eq-slider::-webkit-slider-thumb { background: linear-gradient(180deg, #c9f8ff, var(--accent-b)); }\n  .eq-group-m .eq-slider::-webkit-slider-thumb { background: linear-gradient(180deg, #fff3c4, var(--gold)); }\n\n  /* ---------- latency proof modal ---------- */\n  .lat-btn {\n    border: 1px solid var(--line); background: rgba(13, 14, 22, 0.85);\n    border-radius: 999px; padding: 7px 11px; font-size: 10px; font-weight: 700;\n    letter-spacing: 0.12em; color: var(--muted); white-space: nowrap;\n  }\n  .lat-btn:hover { color: var(--fg); border-color: var(--accent-b); }\n  .modal-backdrop {\n    position: fixed; inset: 0; z-index: 50; padding: 26px;\n    background: rgba(3, 4, 8, 0.72); backdrop-filter: blur(8px);\n    display: flex; align-items: flex-start; justify-content: center; overflow: auto;\n  }\n  .modal-backdrop.hidden { display: none; }\n  .modal {\n    width: min(980px, 100%); background: linear-gradient(180deg, #151725, #0c0d15);\n    border: 1px solid var(--line); border-radius: 18px; padding: 18px;\n    box-shadow: 0 28px 90px rgba(0, 0, 0, 0.6);\n  }\n  .modal-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin-bottom: 10px; }\n  .modal-head h3 { margin: 0; font-size: 15px; letter-spacing: 0.12em; text-transform: uppercase; }\n  .modal-close { border: 1px solid var(--line); background: transparent; border-radius: 999px; width: 30px; height: 30px; color: var(--muted); font-size: 18px; line-height: 1; }\n  .modal-close:hover { color: var(--fg); border-color: var(--accent); }\n  .lat-env { margin: 0 0 12px; color: var(--muted); font-size: 11.5px; line-height: 1.5; word-break: break-word; }\n  .lat-actions { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 10px; }\n  .lat-primary { border-color: var(--accent); color: var(--fg); }\n  .lat-status { margin: 0 0 10px; min-height: 18px; color: var(--gold); font-size: 12px; }\n  .lat-table { width: 100%; border-collapse: collapse; font-size: 11.5px; margin-bottom: 12px; }\n  .lat-table th, .lat-table td { border-bottom: 1px solid rgba(255,255,255,0.07); padding: 6px 7px; text-align: right; font-variant-numeric: tabular-nums; }\n  .lat-table th:first-child, .lat-table td:first-child { text-align: left; }\n  .lat-table th { color: var(--dim); text-transform: uppercase; letter-spacing: 0.08em; font-size: 9.5px; font-weight: 600; }\n  .lat-table td.k { color: var(--muted); }\n  .lat-note { color: var(--dim); font-size: 10.5px; line-height: 1.5; margin: 6px 0 0; }\n  .lat-pre { max-height: 180px; overflow: auto; border: 1px solid var(--line); border-radius: 10px; padding: 9px; background: rgba(0,0,0,0.28); color: var(--muted); font-size: 10.5px; white-space: pre-wrap; margin: 0; }\n</style>\n</head>\n<body>\n<div id=\"app\">\n  <header class=\"topbar\">\n    <div class=\"brand\"><span class=\"logo\">gUn</span><span class=\"tag\">DJ CONSOLE</span></div>\n    <form id=\"search-form\" class=\"search\">\n      <input id=\"q\" type=\"search\" placeholder=\"Buscar músicas…\" autocomplete=\"off\" autofocus>\n      <button type=\"submit\" class=\"btn\">Buscar</button>\n    </form>\n    <div class=\"top-status\" id=\"status\">Pronto — busque uma música para começar.</div>\n    <button type=\"button\" class=\"lat-btn\" id=\"latency-btn\" title=\"Abrir provas de latência\">PROVA</button>\n  </header>\n\n  <main class=\"workspace\">\n    <aside class=\"library\">\n      <div class=\"panel-head\">\n        <div class=\"panel-title-wrap\"><h2>Biblioteca</h2><span class=\"panel-sub\">YouTube Music</span></div>\n        <span id=\"result-count\">0 faixas</span>\n      </div>\n      <div class=\"lib-tabs\" id=\"lib-tabs\">\n        <button type=\"button\" class=\"lib-tab active\" data-tab=\"songs\">Músicas</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"artists\">Artistas</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"albums\">Álbuns</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"eps\">EPs</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"playlists\">Playlists</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"recent\">Recentes</button>\n        <button type=\"button\" class=\"lib-tab\" data-tab=\"favorites\">Favoritos</button>\n      </div>\n      <div id=\"browse-head\" class=\"browse-head hidden\"></div>\n      <ul id=\"results\"></ul>\n      <div class=\"library-hint\" id=\"library-hint\">Clique em <b>A</b> ou <b>B</b> para carregar a faixa no deck (o play não inicia sozinho). O ponto verde marca faixas já resolvidas no cache.</div>\n    </aside>\n\n    <section class=\"console\">\n      <!-- DECK A -->\n      <article class=\"deck deck-a active\" id=\"deck-A\" data-deck=\"A\">\n        <div class=\"deck-head\">\n          <span class=\"deck-badge\">DECK A</span>\n          <div class=\"track-meta\">\n            <div class=\"track-title\" id=\"title-A\">Nenhuma faixa</div>\n            <div class=\"track-artist\" id=\"artist-A\">Carregue uma música da biblioteca</div>\n          </div>\n          <button class=\"deck-fav\" id=\"fav-A\" type=\"button\" title=\"Favoritar faixa\" disabled>☆</button>\n          <button class=\"deck-pfl\" id=\"pfl-A\" type=\"button\" title=\"PFL: ouvir este deck no fone (pré-fader)\" aria-pressed=\"false\">PFL</button>\n          <span class=\"deck-state\" id=\"state-A\">idle</span>\n        </div>\n        <div class=\"deck-body\">\n          <div class=\"platter-wrap\">\n            <div class=\"glow-ring\"></div>\n            <div class=\"platter\" id=\"platter-A\">\n              <img class=\"cover empty\" id=\"cover-A\" alt=\"\">\n              <div class=\"spindle\"></div>\n            </div>\n          </div>\n          <div class=\"deck-controls\">\n            <div class=\"time-row\"><span id=\"elapsed-A\">0:00</span><span class=\"time-sep\">/</span><span id=\"duration-A\">0:00</span></div>\n            <div class=\"tempo\">\n              <label>TEMPO <span id=\"tempo-val-A\">0.0%</span></label>\n              <input id=\"tempo-A\" type=\"range\" min=\"0.5\" max=\"1.5\" step=\"0.01\" value=\"1\" aria-label=\"Tempo deck A\">\n            </div>\n            <div class=\"transport\">\n              <button class=\"btn-cue\" id=\"cue-A\" title=\"Cue (Shift+clique define o ponto de cue)\">CUE</button>\n              <button class=\"btn-play\" id=\"play-A\" aria-label=\"Tocar deck A\">▶</button>\n            </div>\n          </div>\n        </div>\n        <div class=\"wave-wrap\"><canvas id=\"wave-A\" class=\"wave\"></canvas></div>\n        <div class=\"seek-row\"><input id=\"seek-A\" class=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Seek deck A\"></div>\n        <div class=\"pads-section\">\n          <div class=\"pads-head\">\n            <div class=\"pads-tabs\" data-deck=\"A\">\n              <button class=\"tab active\" data-bank=\"cue\">HOT CUE</button>\n              <button class=\"tab\" data-bank=\"loop\">LOOP</button>\n            </div>\n            <span class=\"pads-hint\" id=\"pads-hint-A\">Vazio: marca · clique: pula · dir.: limpa</span>\n          </div>\n          <div class=\"pads\" id=\"pads-A\"></div>\n        </div>\n        <audio id=\"audio-A\" preload=\"metadata\"></audio>\n      </article>\n\n      <!-- MIXER -->\n      <article class=\"mixer\">\n        <div class=\"mixer-head\"><span class=\"mixer-badge\">MIXER</span><span class=\"cache-pill\" id=\"cache-pill\">cache 0</span></div>\n        <div class=\"mixer-channels\">\n          <div class=\"channel channel-a\">\n            <span class=\"ch-label\">A</span>\n            <div class=\"level\" title=\"Nível de saída (fader × crossfader × master)\"><span id=\"level-A\"></span></div>\n            <input id=\"fader-A\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.85\" aria-label=\"Fader canal A\">\n            <span class=\"ch-val\" id=\"fader-val-A\">85</span>\n          </div>\n          <div class=\"channel channel-b\">\n            <span class=\"ch-label\">B</span>\n            <div class=\"level\" title=\"Nível de saída (fader × crossfader × master)\"><span id=\"level-B\"></span></div>\n            <input id=\"fader-B\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.85\" aria-label=\"Fader canal B\">\n            <span class=\"ch-val\" id=\"fader-val-B\">85</span>\n          </div>\n          <div class=\"channel master-block\">\n            <span class=\"ch-label\">MASTER</span>\n            <div class=\"level\" title=\"Volume master\"><span id=\"level-M\"></span></div>\n            <input id=\"master\" class=\"vslider\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.8\" aria-label=\"Volume master\">\n            <span class=\"ch-val\" id=\"master-val\">80</span>\n          </div>\n        </div>\n        <div class=\"xfader-block\">\n          <div class=\"xf-labels\"><span>A</span><span>CENTER</span><span>B</span></div>\n          <input id=\"xfader\" class=\"xfader\" type=\"range\" min=\"-1\" max=\"1\" step=\"0.01\" value=\"0\" aria-label=\"Crossfader\">\n        </div>\n        <div class=\"out-block\" id=\"out-block\">\n          <div class=\"out-head\">\n            <div class=\"out-title-wrap\">\n              <span class=\"out-title\">SAÍDAS</span>\n              <button type=\"button\" class=\"out-help\" id=\"out-help\" title=\"Como ligar caixa/PA e fone\" aria-label=\"Ajuda de roteamento de saídas\">?</button>\n            </div>\n            <div class=\"out-head-actions\">\n              <button type=\"button\" class=\"out-enable out-auto\" id=\"cue-auto\" title=\"Calibrar automaticamente o PFL DLY pela latência dos AudioContexts\">AUTO</button>\n              <button type=\"button\" class=\"out-enable out-split\" id=\"split-cue\" aria-pressed=\"false\" title=\"Split cue: MASTER no canal L e FONE no canal R da saída MASTER (para uma única saída estéreo)\">SPLIT</button>\n              <button type=\"button\" class=\"out-enable\" id=\"sink-enable\" title=\"Liberar a lista de saídas (o Chrome pede permissão de microfone só para listar os dispositivos)\">HABILITAR</button>\n            </div>\n          </div>\n          <label class=\"out-row\"><span>MASTER</span><select id=\"sink-master\" aria-label=\"Saída master\"><option value=\"default\">Padrão do sistema</option></select></label>\n          <label class=\"out-row\"><span>FONE</span><select id=\"sink-cue\" aria-label=\"Saída do fone\"><option value=\"default\">Padrão do sistema</option></select></label>\n          <div class=\"out-row out-row-vol\"><span>CUE VOL</span><input id=\"cue-level\" type=\"range\" min=\"0\" max=\"1\" step=\"0.01\" value=\"0.8\" aria-label=\"Volume do fone\"><span class=\"out-val\" id=\"cue-level-val\">80</span></div>\n          <div class=\"out-row out-row-delay\"><span title=\"Compensação de delay: positivo atrasa o FONE, negativo atrasa o MASTER\">PFL DLY</span><input id=\"cue-delay\" type=\"range\" min=\"-150\" max=\"150\" step=\"1\" value=\"0\" aria-label=\"Compensação de delay do PFL em milissegundos (positivo atrasa o fone)\"><span class=\"out-val\" id=\"cue-delay-val\">0 ms</span></div>\n          <div class=\"out-row out-row-test\"><button type=\"button\" class=\"out-enable out-test\" id=\"cue-test\" title=\"Tocar um beep de teste no MASTER e no FONE (L/R no split)\">TESTE</button><span class=\"out-status\" id=\"cue-auto-info\"></span></div>\n          <div class=\"out-status\" id=\"sink-status\">Ative as saídas para escolher dispositivos.</div>\n          <div class=\"out-status out-hint\" id=\"routing-hint\"></div>\n        </div>\n        <div class=\"mixer-foot\">\n          <span><b>Space</b> play/pause do deck ativo</span>\n          <span><b>A / B</b> seleciona deck · <b>1–8</b> pads</span>\n          <span><b>P</b> PFL do deck ativo no fone</span>\n        </div>\n      </article>\n\n      <!-- DECK B -->\n      <article class=\"deck deck-b\" id=\"deck-B\" data-deck=\"B\">\n        <div class=\"deck-head\">\n          <span class=\"deck-badge\">DECK B</span>\n          <div class=\"track-meta\">\n            <div class=\"track-title\" id=\"title-B\">Nenhuma faixa</div>\n            <div class=\"track-artist\" id=\"artist-B\">Carregue uma música da biblioteca</div>\n          </div>\n          <button class=\"deck-fav\" id=\"fav-B\" type=\"button\" title=\"Favoritar faixa\" disabled>☆</button>\n          <button class=\"deck-pfl\" id=\"pfl-B\" type=\"button\" title=\"PFL: ouvir este deck no fone (pré-fader)\" aria-pressed=\"false\">PFL</button>\n          <span class=\"deck-state\" id=\"state-B\">idle</span>\n        </div>\n        <div class=\"deck-body\">\n          <div class=\"platter-wrap\">\n            <div class=\"glow-ring\"></div>\n            <div class=\"platter\" id=\"platter-B\">\n              <img class=\"cover empty\" id=\"cover-B\" alt=\"\">\n              <div class=\"spindle\"></div>\n            </div>\n          </div>\n          <div class=\"deck-controls\">\n            <div class=\"time-row\"><span id=\"elapsed-B\">0:00</span><span class=\"time-sep\">/</span><span id=\"duration-B\">0:00</span></div>\n            <div class=\"tempo\">\n              <label>TEMPO <span id=\"tempo-val-B\">0.0%</span></label>\n              <input id=\"tempo-B\" type=\"range\" min=\"0.5\" max=\"1.5\" step=\"0.01\" value=\"1\" aria-label=\"Tempo deck B\">\n            </div>\n            <div class=\"transport\">\n              <button class=\"btn-cue\" id=\"cue-B\" title=\"Cue (Shift+clique define o ponto de cue)\">CUE</button>\n              <button class=\"btn-play\" id=\"play-B\" aria-label=\"Tocar deck B\">▶</button>\n            </div>\n          </div>\n        </div>\n        <div class=\"wave-wrap\"><canvas id=\"wave-B\" class=\"wave\"></canvas></div>\n        <div class=\"seek-row\"><input id=\"seek-B\" class=\"seek\" type=\"range\" min=\"0\" max=\"1000\" value=\"0\" aria-label=\"Seek deck B\"></div>\n        <div class=\"pads-section\">\n          <div class=\"pads-head\">\n            <div class=\"pads-tabs\" data-deck=\"B\">\n              <button class=\"tab active\" data-bank=\"cue\">HOT CUE</button>\n              <button class=\"tab\" data-bank=\"loop\">LOOP</button>\n            </div>\n            <span class=\"pads-hint\" id=\"pads-hint-B\">Vazio: marca · clique: pula · dir.: limpa</span>\n          </div>\n          <div class=\"pads\" id=\"pads-B\"></div>\n        </div>\n        <audio id=\"audio-B\" preload=\"metadata\"></audio>\n      </article>\n\n      <!-- EQUALIZER RACK -->\n      <article class=\"eq-rack\" id=\"eq-rack\" aria-label=\"Equalizador\">\n        <div class=\"eq-group eq-group-a\">\n          <div class=\"eq-head\"><span class=\"eq-title\">EQ · DECK A</span><button type=\"button\" class=\"eq-reset\" data-eq-reset=\"A\" title=\"Zerar EQ do deck A\">FLAT</button></div>\n          <div class=\"eq-bands\" id=\"eq-bands-A\"></div>\n        </div>\n        <div class=\"eq-group eq-group-m\">\n          <div class=\"eq-head\"><span class=\"eq-title\">MASTER EQ</span><button type=\"button\" class=\"eq-reset\" data-eq-reset=\"master\" title=\"Zerar EQ master\">FLAT</button></div>\n          <div class=\"eq-bands\" id=\"eq-bands-master\"></div>\n        </div>\n        <div class=\"eq-group eq-group-b\">\n          <div class=\"eq-head\"><span class=\"eq-title\">EQ · DECK B</span><button type=\"button\" class=\"eq-reset\" data-eq-reset=\"B\" title=\"Zerar EQ do deck B\">FLAT</button></div>\n          <div class=\"eq-bands\" id=\"eq-bands-B\"></div>\n        </div>\n      </article>\n    </section>\n  </main>\n\n  <div class=\"modal-backdrop hidden\" id=\"routing-modal\" role=\"dialog\" aria-modal=\"true\" aria-labelledby=\"routing-title\">\n    <div class=\"modal routing-modal\">\n      <div class=\"modal-head\">\n        <h3 id=\"routing-title\">Como ligar MASTER e FONE</h3>\n        <button type=\"button\" class=\"modal-close\" id=\"routing-close\" aria-label=\"Fechar\">×</button>\n      </div>\n      <div class=\"routing-help\" id=\"routing-help-body\"></div>\n    </div>\n  </div>\n\n  <div class=\"modal-backdrop hidden\" id=\"latency-modal\" role=\"dialog\" aria-modal=\"true\" aria-labelledby=\"lat-title\">\n    <div class=\"modal\">\n      <div class=\"modal-head\">\n        <h3 id=\"lat-title\">Provas de latência</h3>\n        <button type=\"button\" class=\"modal-close\" id=\"lat-close\" aria-label=\"Fechar\">×</button>\n      </div>\n      <p class=\"lat-env\" id=\"lat-env\">Carregando medições…</p>\n      <div class=\"lat-actions\">\n        <button type=\"button\" class=\"btn lat-primary\" id=\"lat-bench\">Rodar benchmark</button>\n        <button type=\"button\" class=\"btn\" id=\"lat-export\">Exportar JSON</button>\n        <button type=\"button\" class=\"btn\" id=\"lat-clear\">Limpar</button>\n      </div>\n      <p class=\"lat-status\" id=\"lat-status\">Métricas instrumentadas: resolve (yt-dlp), load (proxy Range), play (clique → sinal no AudioContext), seek e latência do dispositivo.</p>\n      <table class=\"lat-table\" id=\"lat-table\"></table>\n      <p class=\"lat-note\">TTFA pipeline = clique em ▶ até sinal no AnalyserNode master. Saída estimada = sinal + baseLatency + outputLatency do AudioContext. Para prova física use um loopback de áudio/cabo: o navegador não vê o buffer de hardware.</p>\n      <pre class=\"lat-pre\" id=\"lat-recent\"></pre>\n    </div>\n  </div>\n</div>\n\n<script>\n(function () {\n  'use strict';\n\n  var CACHE_KEY = 'gun.urlcache.v1';\n  var VISITOR_KEY = 'gun.visitor.v1';\n  var HISTORY_KEY = 'gun.recent.v1';\n  var FAV_KEY = 'gun.favorites.v1';\n  var OUTPUT_KEY = 'gun.output.v1';\n  var CACHE_TTL = 2 * 60 * 60 * 1000;\n  var LOOP_LENGTHS = [0.5, 1, 2, 4, 8, 16, 32, 60];\n  var PREFETCH_LIMIT = 1;\n  var TAB_FILTER = { songs: 'songs', artists: 'artists', albums: 'albums', eps: 'albums', playlists: 'playlists' };\n  var TAB_PLACEHOLDER = {\n    songs: 'Buscar músicas…', artists: 'Buscar artistas…', albums: 'Buscar álbuns…',\n    eps: 'Buscar EPs…', playlists: 'Buscar playlists…',\n    recent: 'Filtrar recentes…', favorites: 'Filtrar favoritos…'\n  };\n  var PLACEHOLDER_IMG = 'data:image/svg+xml;utf8,' + encodeURIComponent('<' +\n    'svg xmlns=\"http://www.w3.org/2000/svg\" width=\"80\" height=\"80\">' +\n    '<defs><linearGradient id=\"g\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\">' +\n    '<stop offset=\"0\" stop-color=\"#ff2d55\"/><stop offset=\"1\" stop-color=\"#22d3ee\"/>' +\n    '</linearGradient></defs><rect width=\"80\" height=\"80\" fill=\"#171926\"/>' +\n    '<circle cx=\"40\" cy=\"40\" r=\"20\" fill=\"url(#g)\" opacity=\"0.9\"/>' +\n    '<path d=\"M34 50V31l14-3v16\" stroke=\"#0b0c12\" stroke-width=\"3.5\" fill=\"none\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>' +\n    '<circle cx=\"32\" cy=\"51\" r=\"4.5\" fill=\"#0b0c12\"/><circle cx=\"46\" cy=\"47\" r=\"4.5\" fill=\"#0b0c12\"/></svg>');\n  var EQ_KEY = 'gun.eq.v1';\n  var EQ_DECK_BANDS = [\n    { key: 'low', label: 'LOW', freq: 250, type: 'lowshelf' },\n    { key: 'mid', label: 'MID', freq: 1000, type: 'peaking', q: 1 },\n    { key: 'high', label: 'HIGH', freq: 6000, type: 'highshelf' }\n  ];\n  var EQ_MASTER_BANDS = [\n    { key: 'b60', label: '60', freq: 60, type: 'lowshelf' },\n    { key: 'b230', label: '230', freq: 230, type: 'peaking', q: 0.8 },\n    { key: 'b910', label: '910', freq: 910, type: 'peaking', q: 0.8 },\n    { key: 'b3600', label: '3.6k', freq: 3600, type: 'peaking', q: 0.8 },\n    { key: 'b14000', label: '14k', freq: 14000, type: 'highshelf' }\n  ];\n\n  function $(id) { return document.getElementById(id); }\n  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }\n  function fmt(sec) {\n    if (!isFinite(sec) || sec < 0) return '0:00';\n    var s = Math.floor(sec);\n    var m = Math.floor(s / 60);\n    s = s % 60;\n    return m + ':' + (s < 10 ? '0' : '') + s;\n  }\n\n  var state = {\n    urls: {},\n    inflight: {},\n    cache: {},\n    visitor: '',\n    results: [],\n    activeDeck: 'A',\n    prefetchToken: 0,\n    mixer: { master: 0.8, faders: { A: 0.85, B: 0.85 }, cross: 0 },\n    output: { masterSink: 'default', cueSink: 'default', cueLevel: 0.8, cueDelayMs: 0, split: false, devices: [], ready: false },\n    eq: {\n      A: { low: 0, mid: 0, high: 0 },\n      B: { low: 0, mid: 0, high: 0 },\n      master: { b60: 0, b230: 0, b910: 0, b3600: 0, b14000: 0 }\n    },\n    libraryTab: 'songs',\n    query: '',\n    searchCache: {},\n    browse: null,\n    browseStack: [],\n    sectionExpanded: {},\n    recent: [],\n    favorites: []\n  };\n\n  var audioGraph = null;\n  var cueGraph = null;\n\n  /* ---------------- latency proof instrumentation ---------------- */\n  var lat = (function () {\n    var seq = 0;\n    var records = [];\n    var active = {};\n    var startedAt = performance.now();\n    var benchRunning = false;\n\n    function round(v, digits) {\n      if (!isFinite(v)) return null;\n      var p = Math.pow(10, digits == null ? 3 : digits);\n      return Math.round(v * p) / p;\n    }\n    function now() { return performance.now(); }\n    function resourceCopy(e) {\n      var st = [];\n      if (e.serverTiming && e.serverTiming.length) {\n        for (var i = 0; i < e.serverTiming.length; i++) {\n          st.push({ name: e.serverTiming[i].name, duration: round(e.serverTiming[i].duration), description: e.serverTiming[i].description || '' });\n        }\n      }\n      return {\n        name: e.name,\n        startTime: round(e.startTime),\n        duration: round(e.duration),\n        requestStart: e.requestStart ? round(e.requestStart) : null,\n        responseStart: e.responseStart ? round(e.responseStart) : null,\n        responseEnd: e.responseEnd ? round(e.responseEnd) : null,\n        transferSize: e.transferSize || 0,\n        encodedBodySize: e.encodedBodySize || 0,\n        serverTiming: st\n      };\n    }\n    function resourcesFor(rec) {\n      var out = [];\n      if (!rec) return out;\n      var since = rec.startAbs - 20;\n      var until = (rec.endAbs || now()) + 80;\n      var tid = rec.meta && rec.meta.trackId ? rec.meta.trackId : '';\n      var enc = tid ? encodeURIComponent(tid) : '';\n      var skipStream = !!(rec.meta && rec.meta.cached);\n      var entries = performance.getEntriesByType('resource') || [];\n      for (var i = 0; i < entries.length; i++) {\n        var e = entries[i];\n        if (e.name.indexOf('/api/audio/') < 0 && e.name.indexOf('/api/stream/') < 0) continue;\n        if (enc && e.name.indexOf('/api/audio/' + enc) < 0 && e.name.indexOf('/api/stream/' + enc) < 0) continue;\n        if (skipStream && e.name.indexOf('/api/stream/') >= 0) continue;\n        var eStart = e.startTime || 0;\n        var eEnd = e.responseEnd || (eStart + (e.duration || 0));\n        // For load spans attribute only requests that start during the span.\n        // For play spans include any request overlapping it (already in-flight at click).\n        if (rec.kind !== 'play' && eStart < since - 5) continue;\n        if (eStart <= until && eEnd >= since) out.push(resourceCopy(e));\n      }\n      out.sort(function (a, b) { return (a.startTime || 0) - (b.startTime || 0); });\n      return out;\n    }\n    function begin(kind, meta) {\n      var rec = {\n        id: 'L' + (++seq),\n        kind: kind,\n        startAbs: now(),\n        endAbs: null,\n        marks: {},\n        meta: meta || {}\n      };\n      active[rec.id] = rec;\n      return rec;\n    }\n    function mark(rec, name, extra) {\n      if (!rec || rec.finished || rec.marks[name] != null) return;\n      rec.marks[name] = round(now() - rec.startAbs);\n      if (extra && typeof extra === 'object') {\n        Object.keys(extra).forEach(function (k) { rec.meta[k] = extra[k]; });\n      }\n    }\n    function finish(rec, outcome, extra) {\n      if (!rec || rec.finished) return rec;\n      rec.finished = true;\n      rec.endAbs = now();\n      rec.total_ms = round(rec.endAbs - rec.startAbs);\n      rec.outcome = outcome || 'ok';\n      if (extra && typeof extra === 'object') {\n        Object.keys(extra).forEach(function (k) { rec.meta[k] = extra[k]; });\n      }\n      if (audioGraph && audioGraph.ctx) {\n        var ctx = audioGraph.ctx;\n        rec.audio = {\n          state: ctx.state,\n          sampleRate: ctx.sampleRate,\n          base_latency_ms: round((ctx.baseLatency || 0) * 1000),\n          output_latency_ms: round((ctx.outputLatency || 0) * 1000)\n        };\n      }\n      delete active[rec.id];\n      records.push(rec);\n      if (records.length > 2000) records.splice(0, records.length - 2000);\n      if (!rec.meta.noRender) render();\n      return rec;\n    }\n    function startPlay(deck, trigger) {\n      if (!deck) return null;\n      if (deck.latPlay && !deck.latPlay.finished) finish(deck.latPlay, 'superseded');\n      var audio = deck.audio;\n      var rec = begin('play', {\n        deck: deck.id,\n        trackId: deck.track ? deck.track.id : '',\n        title: deck.track ? deck.track.title : '',\n        trigger: trigger || 'button',\n        readyState: audio.readyState,\n        preloaded: audio.readyState >= 2,\n        noRender: true\n      });\n      deck.latPlay = rec;\n      mark(rec, 'play_called');\n      return rec;\n    }\n    function watchSignal(deck, rec) {\n      if (!deck || !rec || rec.finished) return;\n      var pollStart = now();\n      var gd = audioGraph && audioGraph.decks && audioGraph.decks[deck.id];\n      var an = gd && gd.analyser;\n      var ctx = audioGraph && audioGraph.ctx;\n      var floatBuf = an && an.getFloatTimeDomainData ? new Float32Array(an.fftSize) : null;\n      var byteBuf = (!floatBuf && an) ? new Uint8Array(an.fftSize) : null;\n      var polls = 0;\n      function check() {\n        if (rec.finished || deck.latPlay !== rec) return;\n        var peak = 0;\n        if (an && floatBuf) {\n          an.getFloatTimeDomainData(floatBuf);\n          for (var i = 0; i < floatBuf.length; i++) {\n            var v = Math.abs(floatBuf[i]);\n            if (v > peak) peak = v;\n          }\n        } else if (an && byteBuf) {\n          an.getByteTimeDomainData(byteBuf);\n          for (var j = 0; j < byteBuf.length; j++) {\n            var b = Math.abs((byteBuf[j] - 128) / 128);\n            if (b > peak) peak = b;\n          }\n        }\n        polls += 1;\n        if (peak > 0.00001) {\n          rec.meta.signal_peak = round(peak, 4);\n          rec.meta.signal_polls = polls;\n          rec.meta.signal_poll_resolution_ms = round((now() - pollStart) / Math.max(1, polls));\n          rec.meta.audio_time_at_signal_s = round(deck.audio.currentTime, 3);\n          if (ctx) {\n            rec.meta.base_latency_ms = round((ctx.baseLatency || 0) * 1000);\n            rec.meta.output_latency_ms = round((ctx.outputLatency || 0) * 1000);\n          }\n          mark(rec, 'signal');\n          var device = (ctx ? (ctx.baseLatency || 0) + (ctx.outputLatency || 0) : 0) * 1000;\n          rec.meta.ttfa_signal_ms = rec.marks.signal;\n          rec.meta.ttfa_output_est_ms = round(rec.marks.signal + device);\n          finish(rec, 'signal');\n          return;\n        }\n        if (now() - rec.startAbs > 15000) {\n          finish(rec, 'timeout');\n          return;\n        }\n        setTimeout(check, 2);\n      }\n      setTimeout(check, 0);\n    }\n    function clear() {\n      records = [];\n      active = {};\n      render();\n    }\n    function stats(values) {\n      var arr = values.filter(function (v) { return typeof v === 'number' && isFinite(v); }).sort(function (a, b) { return a - b; });\n      if (!arr.length) return null;\n      function pct(p) {\n        var idx = (arr.length - 1) * p;\n        var lo = Math.floor(idx);\n        var hi = Math.ceil(idx);\n        return round(arr[lo] + (arr[hi] - arr[lo]) * (idx - lo), 2);\n      }\n      var sum = 0;\n      for (var i = 0; i < arr.length; i++) sum += arr[i];\n      return { n: arr.length, min: round(arr[0], 2), p50: pct(0.50), p95: pct(0.95), p99: pct(0.99), max: round(arr[arr.length - 1], 2), mean: round(sum / arr.length, 2) };\n    }\n    function report() {\n      var rows = [];\n      var buckets = {};\n      function add(metric, value, scenario) {\n        if (value == null || !isFinite(value)) return;\n        var key = (scenario || 'manual') + '|' + metric;\n        if (!buckets[key]) buckets[key] = { scenario: scenario || 'manual', metric: metric, values: [] };\n        buckets[key].values.push(value);\n      }\n      records.forEach(function (rec) {\n        var scenario = rec.meta.scenario || '';\n        if (rec.kind === 'load') {\n          if (rec.outcome !== 'ready') return;\n          var cached = !!rec.meta.cached;\n          var resolveMs = rec.meta.resolve_ms != null\n            ? rec.meta.resolve_ms\n            : (cached ? 0 : (rec.marks.resolve_start != null ? (rec.marks.url_ready != null ? rec.marks.url_ready - rec.marks.resolve_start : rec.marks.url_ready) : rec.marks.url_ready));\n          add('load.resolve_ms', resolveMs, scenario);\n          add('load.url_ready_ms', rec.marks.url_ready, scenario);\n          add('load.src_set_ms', rec.marks.src_set, scenario);\n          add('load.metadata_ms', rec.marks.loadedmetadata, scenario);\n          add('load.canplay_ms', rec.marks.canplay, scenario);\n          add('load.total_ms', rec.total_ms, scenario);\n          var res = resourcesFor(rec);\n          rec._resourceCount = res.length;\n          res.forEach(function (r) {\n            if (r.name.indexOf('/api/audio/') >= 0 && r.responseStart != null && r.requestStart != null) {\n              add('proxy.ttfb_ms', r.responseStart - r.requestStart, scenario);\n              add('proxy.download_ms', r.responseEnd - r.responseStart, scenario);\n            }\n            if (r.serverTiming && r.serverTiming.length) {\n              r.serverTiming.forEach(function (st) {\n                if (st.name === 'gun_proxy') add('proxy.server_upstream_ms', st.duration, scenario);\n                if (st.name === 'gun_resolve') add('resolve.server_ms', st.duration, scenario);\n              });\n            }\n            if (r.name.indexOf('/api/stream/') >= 0) {\n              add('resolve.fetch_duration_ms', r.duration, scenario);\n            }\n          });\n        } else if (rec.kind === 'play') {\n          if (rec.outcome !== 'signal') return;\n          var playRes = resourcesFor(rec);\n          var startedDuringPlay = playRes.filter(function (r) {\n            return r.startTime != null && rec.startAbs - 5 <= r.startTime && r.startTime <= (rec.endAbs || now()) + 5;\n          }).length;\n          add('play.new_requests', startedDuringPlay, scenario);\n          add('play.overlapping_requests', playRes.length, scenario);\n          add('play.playing_ms', rec.marks.playing, scenario);\n          add('play.ttfa_signal_ms', rec.marks.signal, scenario);\n          add('play.ttfa_output_est_ms', rec.meta.ttfa_output_est_ms, scenario);\n          add('device.base_latency_ms', rec.meta.base_latency_ms, scenario);\n          add('device.output_latency_ms', rec.meta.output_latency_ms, scenario);\n          if (rec.meta.signal_polls) add('play.signal_polls', rec.meta.signal_polls, scenario);\n        } else if (rec.kind === 'seek') {\n          if (rec.outcome !== 'seeked') return;\n          add('seek.seeked_ms', rec.marks.seeked != null ? rec.marks.seeked : rec.total_ms, scenario);\n        }\n      });\n      Object.keys(buckets).forEach(function (key) {\n        var b = buckets[key];\n        var s = stats(b.values);\n        if (s) rows.push(Object.assign({ scenario: b.scenario, metric: b.metric }, s));\n      });\n      rows.sort(function (a, b) {\n        var sc = String(a.scenario).localeCompare(String(b.scenario));\n        return sc !== 0 ? sc : String(a.metric).localeCompare(String(b.metric));\n      });\n      var ctx = audioGraph && audioGraph.ctx;\n      return {\n        generated_at: new Date().toISOString(),\n        env: {\n          user_agent: navigator.userAgent,\n          hardware_concurrency: navigator.hardwareConcurrency || null,\n          device_memory_gb: navigator.deviceMemory || null,\n          viewport: { width: window.innerWidth, height: window.innerHeight, dpr: window.devicePixelRatio || 1 },\n          audio_context: ctx ? { state: ctx.state, sampleRate: ctx.sampleRate, baseLatency_ms: round((ctx.baseLatency || 0) * 1000), outputLatency_ms: round((ctx.outputLatency || 0) * 1000) } : null,\n          url_cache_entries: Object.keys(state.cache || {}).length,\n          uptime_s: round((now() - startedAt) / 1000),\n          records: records.length\n        },\n        rows: rows,\n        records: records.map(function (rec) {\n          var out = {\n            id: rec.id, kind: rec.kind, outcome: rec.outcome, total_ms: rec.total_ms,\n            marks: rec.marks, meta: rec.meta, audio: rec.audio || null,\n            resources: resourcesFor(rec)\n          };\n          return out;\n        })\n      };\n    }\n    function fmtMs(v) {\n      if (v == null || !isFinite(v)) return '—';\n      if (v >= 1000) return (v / 1000).toFixed(2) + ' s';\n      return v.toFixed(v < 10 ? 2 : 1) + ' ms';\n    }\n    function render() {\n      if (!$('lat-table')) return;\n      var rep = report();\n      var e = rep.env;\n      var ctx = e.audio_context;\n      $('lat-env').textContent =\n        'AudioContext: ' + (ctx ? (ctx.state + ' · ' + ctx.sampleRate + ' Hz · base ' + fmtMs(ctx.baseLatency_ms) + ' + output ' + fmtMs(ctx.outputLatency_ms)) : 'indisponível') +\n        ' · cache de URL: ' + e.url_cache_entries + ' faixas · amostras: ' + e.records + ' · ' + e.user_agent;\n      var table = $('lat-table');\n      table.innerHTML = '';\n      if (!rep.rows.length) {\n        var tr = document.createElement('tr');\n        var td = document.createElement('td');\n        td.colSpan = 7; td.className = 'k'; td.textContent = 'Nenhuma medição ainda. Carregue/execute uma faixa e pressione ▶ (ou rode o benchmark).';\n        tr.appendChild(td); table.appendChild(tr);\n      } else {\n        var head = document.createElement('tr');\n        ['Métrica', 'n', 'p50', 'p95', 'p99', 'min', 'max'].forEach(function (label) {\n          var th = document.createElement('th'); th.textContent = label; head.appendChild(th);\n        });\n        table.appendChild(head);\n        function fmtCell(metric, v) {\n          if (v == null || !isFinite(v)) return '—';\n          if (metric === 'play.new_requests' || metric === 'play.overlapping_requests' || metric === 'play.signal_polls') return String(Math.round(v * 100) / 100);\n          return fmtMs(v);\n        }\n        rep.rows.forEach(function (row) {\n          var tr = document.createElement('tr');\n          var label = (row.scenario !== 'manual' ? row.scenario + ' · ' : '') + row.metric;\n          [label, String(row.n), fmtCell(row.metric, row.p50), fmtCell(row.metric, row.p95), fmtCell(row.metric, row.p99), fmtCell(row.metric, row.min), fmtCell(row.metric, row.max)].forEach(function (v, idx) {\n            var td = document.createElement('td');\n            if (idx === 0) td.className = 'k';\n            td.textContent = v;\n            tr.appendChild(td);\n          });\n          table.appendChild(tr);\n        });\n      }\n      var recent = records.slice(-8).reverse();\n      $('lat-recent').textContent = recent.length ? recent.map(function (rec) {\n        var parts = [rec.id, rec.kind, rec.meta.scenario || 'manual', rec.meta.deck || '', rec.meta.title || rec.meta.trackId || ''];\n        parts.push('total=' + fmtMs(rec.total_ms));\n        if (rec.kind === 'play') parts.push('signal=' + fmtMs(rec.marks.signal) + ' est_out=' + fmtMs(rec.meta.ttfa_output_est_ms));\n        if (rec.kind === 'load') parts.push('resolve=' + fmtMs(rec.marks.resolve_ms) + ' canplay=' + fmtMs(rec.marks.canplay));\n        return parts.join(' · ');\n      }).join('\\n') : 'Sem registros.';\n    }\n    function waitFor(pred, timeoutMs, label) {\n      return new Promise(function (resolve, reject) {\n        var t0 = now();\n        (function loop() {\n          var ok = false;\n          try { ok = pred(); } catch (e) { return reject(e); }\n          if (ok) return resolve(true);\n          if (now() - t0 > timeoutMs) return reject(new Error('timeout: ' + label));\n          setTimeout(loop, 8);\n        })();\n      });\n    }\n    async function pickTrack(overrideId) {\n      if (overrideId) {\n        if (decks.A && decks.A.track && decks.A.track.id === overrideId) return decks.A.track;\n        if (decks.B && decks.B.track && decks.B.track.id === overrideId) return decks.B.track;\n        return normalizeTrack({ id: overrideId, title: overrideId, artist: 'benchmark', album: '', duration: '', thumb: '' });\n      }\n      if (decks.A && decks.A.track) return decks.A.track;\n      if (decks.B && decks.B.track) return decks.B.track;\n      for (var i = 0; i < (state.results || []).length; i++) {\n        if (state.results[i] && state.results[i].kind === 'song') return itemToTrack(state.results[i]);\n      }\n      try {\n        var res = await fetch('/api/library/songs/queen');\n        var items = await res.json();\n        for (var j = 0; j < (items || []).length; j++) {\n          if (items[j] && items[j].kind === 'song') return itemToTrack(items[j]);\n        }\n      } catch (e) {}\n      return normalizeTrack({ id: 'DXB9oMH_n6c', title: 'Bohemian Rhapsody', artist: 'Queen', album: '', duration: '', thumb: '' });\n    }\n    async function benchmark(opts) {\n      opts = opts || {};\n      if (benchRunning) throw new Error('benchmark já está rodando');\n      benchRunning = true;\n      var coldRuns = opts.coldRuns != null ? opts.coldRuns : 3;\n      var warmRuns = opts.warmRuns != null ? opts.warmRuns : 10;\n      var cueRuns = opts.cueRuns != null ? opts.cueRuns : 5;\n      var deckId = opts.deck || 'A';\n      var deck = decks[deckId];\n      var statusEl = $('lat-status');\n      var dontClear = opts.keepRecords === true;\n      if (!dontClear) clear();\n      function status(msg) { if (statusEl) statusEl.textContent = msg; setStatus(msg); }\n      var track = null;\n      var audio = deck.audio;\n      var saved = { master: state.mixer.master, fader: state.mixer.faders[deckId], cross: state.mixer.cross };\n      try {\n        status('Benchmark: escolhendo faixa…');\n        track = await pickTrack(opts.trackId);\n        if (!track) throw new Error('nenhuma faixa disponível para benchmark');\n        // Make sure output isn't muted by user mixer settings; save and restore.\n        if (saved.master < 0.1) { state.mixer.master = 0.8; state.mixer.faders[deckId] = Math.max(0.85, state.mixer.faders[deckId]); state.mixer.cross = 0; }\n        if (state.mixer.faders[deckId] < 0.1) state.mixer.faders[deckId] = 0.85;\n        var cg = crossGains()[deckId];\n        if (cg < 0.1) { state.mixer.cross = 0; }\n        applyVolumes();\n        resumeAudio();\n        function resetDeck() {\n          try { audio.pause(); } catch (e) {}\n          deck.wantPlay = false;\n          deck.loading = false;\n          if (deck.latPlay && !deck.latPlay.finished) finish(deck.latPlay, 'bench_reset');\n          if (deck.latLoad && !deck.latLoad.finished) finish(deck.latLoad, 'bench_reset');\n          if (deck.latSeek && !deck.latSeek.finished) finish(deck.latSeek, 'bench_reset');\n          deck.latPlay = null;\n          deck.latLoad = null;\n          deck.latSeek = null;\n        }\n        async function oneRun(scenario, mode) {\n          mode = mode || {};\n          resetDeck();\n          deck.benchScenario = scenario;\n          loadTrack(deckId, track, false, false);\n          var loadRec = deck.latLoad;\n          if (loadRec) { loadRec.meta.scenario = scenario; loadRec.meta.noRender = true; loadRec.meta.title = track.title; }\n          await waitFor(function () { return loadRec && loadRec.finished; }, 30000, 'load ' + scenario);\n          await waitFor(function () { return audio.readyState >= 2; }, 10000, 'readyState ' + scenario);\n          if (mode.cue && isFinite(audio.duration) && audio.duration > 10) {\n            deck.latSeek = null;\n            audio.currentTime = Math.min(30, audio.duration * 0.25);\n            await waitFor(function () { return deck.latSeek && deck.latSeek.finished; }, 8000, 'cue seek ' + scenario);\n            await new Promise(function (r) { setTimeout(r, 60); });\n          }\n          var playRec = startPlay(deck, 'benchmark');\n          playRec.meta.scenario = scenario;\n          playRec.meta.noRender = true;\n          playRec.meta.title = track.title;\n          playRec.meta.cue = !!mode.cue;\n          deck.wantPlay = true;\n          audio.preload = 'auto';\n          try {\n            await audio.play();\n          } catch (err) {\n            finish(playRec, 'play_error', { error: String(err && err.name || err) });\n            throw err;\n          }\n          await waitFor(function () { return playRec.finished; }, 20000, 'signal ' + scenario);\n          if (mode.seek && isFinite(audio.duration) && audio.duration > 10) {\n            deck.latSeek = null;\n            audio.currentTime = Math.min(30, audio.duration * 0.25);\n            await waitFor(function () { return deck.latSeek && deck.latSeek.finished; }, 8000, 'seek ' + scenario);\n          }\n          try { audio.pause(); } catch (e) {}\n          deck.wantPlay = false;\n          await new Promise(function (r) { setTimeout(r, 80); });\n          return { loadRec: loadRec, playRec: playRec };\n        }\n        status('Benchmark: ' + coldRuns + ' COLD + ' + warmRuns + ' WARM + ' + cueRuns + ' CUED em \"' + track.title + '\"…');\n        for (var c = 0; c < coldRuns; c++) {\n          deleteCached(track.id);\n          status('Benchmark COLD ' + (c + 1) + '/' + coldRuns + ' — \"' + track.title + '\"…');\n          await oneRun('bench_cold', {});\n        }\n        deleteCached(track.id);\n        await resolveUrl(track);\n        for (var w = 0; w < warmRuns; w++) {\n          status('Benchmark WARM ' + (w + 1) + '/' + warmRuns + ' — \"' + track.title + '\"…');\n          await oneRun('bench_warm', { seek: true });\n        }\n        for (var q = 0; q < cueRuns; q++) {\n          status('Benchmark CUED ' + (q + 1) + '/' + cueRuns + ' — \"' + track.title + '\"…');\n          await oneRun('bench_cue', { cue: true });\n        }\n        // restore saved mixer state\n        state.mixer.master = saved.master;\n        state.mixer.faders[deckId] = saved.fader;\n        state.mixer.cross = saved.cross;\n        applyVolumes();\n        status('Benchmark concluído: ' + coldRuns + ' cold + ' + warmRuns + ' warm + ' + cueRuns + ' cued (veja a tabela).');\n        render();\n        return report();\n      } catch (err) {\n        status('Benchmark interrompido: ' + (err && err.message ? err.message : err));\n        render();\n        throw err;\n      } finally {\n        state.mixer.master = saved.master;\n        state.mixer.faders[deckId] = saved.fader;\n        state.mixer.cross = saved.cross;\n        applyVolumes();\n        try { if (!audio.paused) audio.pause(); } catch (e) {}\n        deck.wantPlay = false;\n        benchRunning = false;\n        deck.benchScenario = '';\n      }\n    }\n    return {\n      begin: begin, mark: mark, finish: finish, resourcesFor: resourcesFor,\n      startPlay: startPlay, watchSignal: watchSignal, report: report, render: render,\n      clear: clear, benchmark: benchmark, fmtMs: fmtMs,\n      get active() { return active; },\n      get records() { return records; },\n      isBenchRunning: function () { return benchRunning; }\n    };\n  })();\n\n  function setStatus(msg) { $('status').textContent = msg; }\n\n  /* ---------------- URL cache + resolve ---------------- */\n  function loadCache() {\n    try {\n      var raw = localStorage.getItem(CACHE_KEY);\n      if (!raw) { state.cache = {}; return; }\n      var data = JSON.parse(raw);\n      var now = Date.now();\n      var out = {};\n      var keys = Object.keys(data);\n      for (var i = 0; i < keys.length; i++) {\n        var k = keys[i];\n        var e = data[k];\n        if (e && typeof e.url === 'string' && now - e.ts < CACHE_TTL) out[k] = e;\n      }\n      state.cache = out;\n      saveCache();\n    } catch (e) { state.cache = {}; }\n  }\n  function saveCache() {\n    try {\n      var keys = Object.keys(state.cache);\n      if (keys.length > 60) {\n        keys.sort(function (a, b) { return state.cache[a].ts - state.cache[b].ts; });\n        for (var i = 0; i < keys.length - 60; i++) delete state.cache[keys[i]];\n      }\n      localStorage.setItem(CACHE_KEY, JSON.stringify(state.cache));\n    } catch (e) {}\n  }\n  function deleteCached(id) {\n    delete state.urls[id];\n    delete state.cache[id];\n    saveCache();\n    updateCachePill();\n  }\n  function cachedUrl(id) {\n    if (state.urls[id]) return state.urls[id];\n    var e = state.cache[id];\n    if (e && Date.now() - e.ts < CACHE_TTL) {\n      state.urls[id] = e.url;\n      return e.url;\n    }\n    return '';\n  }\n  function updateCachePill() {\n    $('cache-pill').textContent = 'cache ' + Object.keys(state.cache).length;\n    var items = document.querySelectorAll('#results .result');\n    for (var i = 0; i < items.length; i++) {\n      var id = items[i].getAttribute('data-id');\n      var kind = items[i].getAttribute('data-kind') || 'song';\n      if (kind === 'song' && id && cachedUrl(id)) items[i].classList.add('ready');\n      else items[i].classList.remove('ready');\n    }\n  }\n  function resolveUrl(track, latRec) {\n    var id = track.id;\n    var have = cachedUrl(id);\n    if (have) {\n      if (latRec) { latRec.meta.cached = true; latRec.meta.resolve_ms = 0; lat.mark(latRec, 'cache_hit'); }\n      return Promise.resolve(have);\n    }\n    if (latRec) latRec.meta.cached = false;\n    if (state.inflight[id]) {\n      if (latRec) { latRec.meta.inflight = true; lat.mark(latRec, 'inflight_wait'); }\n      return state.inflight[id].then(function (u) {\n        if (latRec) lat.mark(latRec, 'url_ready');\n        return u;\n      });\n    }\n    var resolveStart = performance.now();\n    if (latRec) lat.mark(latRec, 'resolve_start');\n    var streamUrl = '/api/stream/' + encodeURIComponent(id);\n    if (state.visitor) streamUrl += '?v=' + encodeURIComponent(state.visitor);\n    var p = fetch(streamUrl).then(function (res) {\n      if (latRec) {\n        latRec.meta.resolve_http_status = res.status;\n        var st = res.headers && res.headers.get ? res.headers.get('server-timing') : '';\n        if (st) latRec.meta.resolve_server_timing = st;\n      }\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (data) {\n      if (!data || !data.url) throw new Error('URL de áudio ausente');\n      if (typeof data.visitor === 'string' && data.visitor) {\n        state.visitor = data.visitor;\n        try { localStorage.setItem(VISITOR_KEY, data.visitor); } catch (e) {}\n      }\n      state.urls[id] = data.url;\n      state.cache[id] = { url: data.url, ts: Date.now() };\n      saveCache();\n      updateCachePill();\n      if (latRec) {\n        latRec.meta.cached = false;\n        latRec.meta.resolve_ms = Math.round((performance.now() - resolveStart) * 1000) / 1000;\n        if (data.source) latRec.meta.resolve_source = data.source;\n        lat.mark(latRec, 'url_ready');\n      }\n      return data.url;\n    });\n    state.inflight[id] = p;\n    p.catch(function () {}).then(function () { delete state.inflight[id]; });\n    return p;\n  }\n  function prefetchResults(tracks) {\n    var token = ++state.prefetchToken;\n    var queue = tracks.slice(0, PREFETCH_LIMIT);\n    var i = 0;\n    function nextOne() {\n      if (token !== state.prefetchToken || i >= queue.length) return;\n      var t = queue[i++];\n      if (cachedUrl(t.id)) { nextOne(); return; }\n      resolveUrl(t).catch(function () {}).then(function () {\n        if (token !== state.prefetchToken) return;\n        nextOne();\n      });\n    }\n    nextOne();\n  }\n\n  /* ---------------- decks ---------------- */\n  var decks = {};\n\n  function makeDeck(id) {\n    var audio = $('audio-' + id);\n    var cueAudio = new Audio();\n    cueAudio.preload = 'metadata';\n    cueAudio.volume = 1;\n    cueAudio.hidden = true;\n    document.body.appendChild(cueAudio);\n    var deck = {\n      id: id,\n      audio: audio,\n      cueAudio: cueAudio,\n      pfl: false,\n      title: '',\n      track: null,\n      loading: false,\n      reqId: 0,\n      retried: 0,\n      wantPlay: false,\n      bank: 'cue',\n      cues: [null, null, null, null, null, null, null, null],\n      cuePoint: 0,\n      loop: null,\n      seeking: false,\n      seed: 1,\n      lastWave: 0\n    };\n    decks[id] = deck;\n\n    audio.volume = 0;\n    audio.addEventListener('play', function () {\n      deck.loading = false;\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('playing', function () {\n      if (deck.latLoad) lat.mark(deck.latLoad, 'playing');\n      if (deck.latPlay && !deck.latPlay.finished) {\n        lat.mark(deck.latPlay, 'playing');\n        lat.watchSignal(deck, deck.latPlay);\n      }\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('pause', function () {\n      if (deck.loading === false) audio.preload = 'none';\n      if (deck.latPlay && !deck.latPlay.finished) {\n        lat.mark(deck.latPlay, 'paused');\n        lat.finish(deck.latPlay, 'paused');\n      }\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('ended', function () {\n      if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'ended');\n      deck.loop = null;\n      deck.wantPlay = false;\n      renderPads(deck);\n      updateDeckUI(deck);\n    });\n    audio.addEventListener('loadstart', function () {\n      if (deck.latLoad) lat.mark(deck.latLoad, 'loadstart');\n    });\n    audio.addEventListener('loadedmetadata', function () {\n      if (deck.latLoad) lat.mark(deck.latLoad, 'loadedmetadata');\n      $('duration-' + id).textContent = fmt(audio.duration);\n      renderWave(deck);\n    });\n    audio.addEventListener('canplay', function () {\n      if (deck.latLoad) {\n        lat.mark(deck.latLoad, 'canplay');\n        if (!deck.latLoad.finished) lat.finish(deck.latLoad, 'ready');\n      }\n    });\n    audio.addEventListener('seeking', function () {\n      if (deck.latSeek && !deck.latSeek.finished) lat.finish(deck.latSeek, 'superseded');\n      deck.latSeek = lat.begin('seek', {\n        deck: id, trackId: deck.track ? deck.track.id : '',\n        title: deck.track ? deck.track.title : '', scenario: deck.benchScenario || '', noRender: true\n      });\n    });\n    audio.addEventListener('seeked', function () {\n      if (deck.latSeek && !deck.latSeek.finished) {\n        lat.mark(deck.latSeek, 'seeked');\n        lat.finish(deck.latSeek, 'seeked');\n      }\n    });\n    audio.addEventListener('waiting', function () {\n      if (deck.latPlay) lat.mark(deck.latPlay, 'waiting');\n    });\n    audio.addEventListener('error', function () {\n      if (!audio.src) return;\n      var t = deck.track;\n      if (t && deck.retried < 1) {\n        deck.retried += 1;\n        if (deck.latLoad) lat.mark(deck.latLoad, 'retry');\n        deleteCached(t.id);\n        loadTrack(id, t, true, deck.wantPlay);\n        return;\n      }\n      if (deck.latLoad && !deck.latLoad.finished) lat.finish(deck.latLoad, 'error', { error: 'audio_error' });\n      if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'error', { error: 'audio_error' });\n      deck.loading = false;\n      setDeckState(deck, 'error', 'erro');\n      setStatus('Erro ao carregar \"' + (deck.title || 'faixa') + '\".');\n    });\n    audio.addEventListener('play', function () {\n      if (deck.pfl) startCue(deck);\n    });\n    audio.addEventListener('pause', function () {\n      pauseCue(deck);\n    });\n    audio.addEventListener('ended', function () {\n      pauseCue(deck);\n    });\n    audio.addEventListener('seeked', function () {\n      if (deck.pfl) syncCuePosition(deck);\n    });\n    audio.addEventListener('ratechange', function () {\n      if (deck.cueAudio) deck.cueAudio.playbackRate = audio.playbackRate || 1;\n    });\n    $('play-' + id).addEventListener('click', function () { togglePlay(deck); });\n    $('cue-' + id).addEventListener('click', function (ev) { cueAction(deck, ev); });\n    $('pfl-' + id).addEventListener('click', function () { setPfl(deck, !deck.pfl); });\n    $('tempo-' + id).addEventListener('input', function () {\n      var v = parseFloat($('tempo-' + id).value);\n      audio.playbackRate = v;\n      $('tempo-val-' + id).textContent = ((v - 1) * 100).toFixed(1) + '%';\n    });\n    $('tempo-' + id).addEventListener('dblclick', function () {\n      $('tempo-' + id).value = '1';\n      audio.playbackRate = 1;\n      $('tempo-val-' + id).textContent = '0.0%';\n    });\n    $('seek-' + id).addEventListener('input', function () {\n      if (!isFinite(audio.duration) || audio.duration <= 0) return;\n      audio.currentTime = (parseInt($('seek-' + id).value, 10) / 1000) * audio.duration;\n      renderWave(deck, true);\n    });\n    $('seek-' + id).addEventListener('pointerdown', function () { deck.seeking = true; });\n    window.addEventListener('pointerup', function () { deck.seeking = false; });\n    $('wave-' + id).addEventListener('click', function (ev) {\n      if (!isFinite(audio.duration) || audio.duration <= 0) return;\n      var rect = this.getBoundingClientRect();\n      audio.currentTime = clamp((ev.clientX - rect.left) / rect.width, 0, 1) * audio.duration;\n      renderWave(deck, true);\n    });\n    $('deck-' + id).addEventListener('pointerdown', function () { setActiveDeck(id); });\n    var tabs = document.querySelectorAll('.pads-tabs[data-deck=\"' + id + '\"] .tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].addEventListener('click', function (ev) {\n        deck.bank = ev.currentTarget.getAttribute('data-bank');\n        var all = document.querySelectorAll('.pads-tabs[data-deck=\"' + id + '\"] .tab');\n        for (var j = 0; j < all.length; j++) all[j].classList.toggle('active', all[j] === ev.currentTarget);\n        $('pads-hint-' + id).textContent = deck.bank === 'cue'\n          ? 'Vazio: marca · clique: pula · dir.: limpa'\n          : 'Clique: ativa loop · clique de novo: desliga';\n        renderPads(deck);\n      });\n    }\n    renderPads(deck);\n    return deck;\n  }\n\n  function setActiveDeck(id) {\n    state.activeDeck = id;\n    $('deck-A').classList.toggle('active', id === 'A');\n    $('deck-B').classList.toggle('active', id === 'B');\n  }\n\n  function setDeckState(deck, cls, text) {\n    var el = $('state-' + deck.id);\n    if (el) el.textContent = text;\n    var root = $('deck-' + deck.id);\n    root.classList.remove('loading', 'playing', 'error');\n    if (cls) root.classList.add(cls);\n  }\n  function updateDeckUI(deck) {\n    var a = deck.audio;\n    var title = $('title-' + deck.id);\n    var artist = $('artist-' + deck.id);\n    if (deck.track) {\n      title.textContent = deck.track.title;\n      artist.textContent = deck.track.artist || deck.track.subtitle || '';\n    } else {\n      title.textContent = 'Nenhuma faixa';\n      artist.textContent = 'Carregue uma música da biblioteca';\n    }\n    var btn = $('play-' + deck.id);\n    btn.textContent = deck.loading ? '…' : (a.paused ? '▶' : '⏸');\n    btn.classList.toggle('waiting', deck.loading);\n    var cls = deck.loading ? 'loading' : (a.paused ? '' : 'playing');\n    var text = deck.loading ? 'resolvendo' : (a.paused ? (deck.track ? 'pronta' : 'idle') : 'tocando');\n    if ($('deck-' + deck.id).classList.contains('error')) { cls = 'error'; text = 'erro'; }\n    setDeckState(deck, cls, text);\n  }\n\n  function hashSeed(s) {\n    var h = 2166136261;\n    for (var i = 0; i < s.length; i++) {\n      h ^= s.charCodeAt(i);\n      h = Math.imul(h, 16777619);\n    }\n    return h >>> 0;\n  }\n\n  function renderWave(deck, force) {\n    var canvas = $('wave-' + deck.id);\n    if (!canvas) return;\n    var now = Date.now();\n    if (!force && now - deck.lastWave < 50) return;\n    deck.lastWave = now;\n    var rect = canvas.getBoundingClientRect();\n    if (rect.width < 10 || rect.height < 10) return;\n    var dpr = window.devicePixelRatio || 1;\n    if (canvas.width !== Math.round(rect.width * dpr) || canvas.height !== Math.round(rect.height * dpr)) {\n      canvas.width = Math.round(rect.width * dpr);\n      canvas.height = Math.round(rect.height * dpr);\n    }\n    var ctx = canvas.getContext('2d');\n    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);\n    ctx.clearRect(0, 0, rect.width, rect.height);\n\n    var a = deck.audio;\n    var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n    var prog = dur > 0 ? clamp(a.currentTime / dur, 0, 1) : 0;\n    var isB = deck.id === 'B';\n    var accent = isB ? '34, 211, 238' : '255, 45, 85';\n    var accent2 = isB ? '103, 232, 249' : '255, 107, 129';\n\n    var bars = Math.max(36, Math.floor(rect.width / 5));\n    var seed = deck.seed;\n    var rnd = function () {\n      seed ^= seed << 13; seed >>>= 0;\n      seed ^= seed >>> 17;\n      seed ^= seed << 5; seed >>>= 0;\n      return (seed >>> 0) / 4294967296;\n    };\n    var bw = rect.width / bars;\n    var mid = rect.height / 2;\n    var maxH = rect.height * 0.40;\n    for (var i = 0; i < bars; i++) {\n      var r = rnd();\n      var shape = 0.35 + 0.65 * Math.abs(Math.sin((i / bars) * Math.PI * 2 * 1.7 + (deck.seed % 10)));\n      var h = Math.max(2, (0.18 + 0.82 * r) * shape * maxH);\n      var x = i * bw;\n      var played = dur > 0 && (i / bars) < prog;\n      var grad = ctx.createLinearGradient(0, mid - h, 0, mid + h);\n      if (played) {\n        grad.addColorStop(0, 'rgba(' + accent2 + ',0.95)');\n        grad.addColorStop(0.5, 'rgba(' + accent + ',0.95)');\n        grad.addColorStop(1, 'rgba(' + accent2 + ',0.7)');\n      } else {\n        grad.addColorStop(0, 'rgba(125, 135, 165, 0.45)');\n        grad.addColorStop(0.5, 'rgba(90, 98, 128, 0.35)');\n        grad.addColorStop(1, 'rgba(125, 135, 165, 0.25)');\n      }\n      ctx.fillStyle = grad;\n      ctx.beginPath();\n      var pad = Math.max(0.6, bw * 0.22);\n      ctx.roundRect ? ctx.roundRect(x + pad, mid - h, Math.max(1, bw - pad * 2), h * 2, 2) : ctx.rect(x + pad, mid - h, Math.max(1, bw - pad * 2), h * 2);\n      ctx.fill();\n    }\n    // center line\n    ctx.fillStyle = 'rgba(255,255,255,0.07)';\n    ctx.fillRect(0, mid - 0.5, rect.width, 1);\n    // cue point marker\n    if (dur > 0 && deck.cuePoint > 0) {\n      var cx = (deck.cuePoint / dur) * rect.width;\n      ctx.fillStyle = 'rgba(245, 197, 66, 0.9)';\n      ctx.fillRect(cx, 0, 1.5, 8);\n    }\n    // hot cue markers\n    for (var c = 0; c < deck.cues.length; c++) {\n      if (deck.cues[c] == null || dur <= 0) continue;\n      var mx = (deck.cues[c] / dur) * rect.width;\n      ctx.fillStyle = 'rgba(' + accent2 + ',0.85)';\n      ctx.fillRect(mx, rect.height - 8, 2, 8);\n    }\n    // playhead\n    if (dur > 0) {\n      var px = prog * rect.width;\n      ctx.fillStyle = 'rgba(255,255,255,0.9)';\n      ctx.fillRect(px - 1, 0, 2, rect.height);\n    }\n  }\n\n  function renderPads(deck) {\n    var host = $('pads-' + deck.id);\n    if (!host) return;\n    host.innerHTML = '';\n    for (var i = 0; i < 8; i++) {\n      var btn = document.createElement('button');\n      btn.type = 'button';\n      btn.className = 'pad';\n      btn.setAttribute('data-pad', String(i));\n      var label = document.createElement('span');\n      label.className = 'p-label';\n      var sub = document.createElement('span');\n      sub.className = 'p-sub';\n      if (deck.bank === 'cue') {\n        label.textContent = 'C' + (i + 1);\n        var c = deck.cues[i];\n        if (c != null) { btn.classList.add('set'); sub.textContent = fmt(c); }\n        else sub.textContent = '—';\n      } else {\n        var dur = LOOP_LENGTHS[i];\n        label.textContent = dur < 1 ? (dur === 0.5 ? '½s' : dur + 's') : dur + 's';\n        var active = deck.loop && Math.abs(deck.loop.duration - dur) < 0.001;\n        if (active) btn.classList.add('active');\n        sub.textContent = active ? 'ON' : 'loop';\n      }\n      btn.appendChild(label);\n      btn.appendChild(sub);\n      (function (idx) {\n        btn.addEventListener('click', function (ev) {\n          if (deck.bank === 'cue') triggerCue(deck, idx, ev.shiftKey);\n          else toggleLoop(deck, LOOP_LENGTHS[idx]);\n        });\n        btn.addEventListener('contextmenu', function (ev) {\n          ev.preventDefault();\n          if (deck.bank === 'cue') {\n            deck.cues[idx] = null;\n            renderPads(deck);\n            renderWave(deck, true);\n            setStatus('Hot cue C' + (idx + 1) + ' apagado (deck ' + deck.id + ').');\n          } else {\n            deck.loop = null;\n            renderPads(deck);\n            setStatus('Loop desligado (deck ' + deck.id + ').');\n          }\n        });\n      })(i);\n      host.appendChild(btn);\n    }\n  }\n\n  function triggerCue(deck, idx, clear) {\n    if (!deck.audio.src) return;\n    if (clear) {\n      deck.cues[idx] = null;\n      renderPads(deck);\n      renderWave(deck, true);\n      return;\n    }\n    if (deck.cues[idx] == null) {\n      deck.cues[idx] = deck.audio.currentTime;\n      renderPads(deck);\n      renderWave(deck, true);\n      setStatus('Hot cue C' + (idx + 1) + ' marcado em ' + fmt(deck.cues[idx]) + ' (deck ' + deck.id + ').');\n    } else {\n      deck.audio.currentTime = deck.cues[idx];\n      if (deck.audio.paused) {\n        deck.wantPlay = true;\n        lat.startPlay(deck, 'hotcue');\n        deck.audio.preload = 'auto';\n        deck.audio.play().catch(function () {\n          deck.wantPlay = false;\n          if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'play_error', { error: 'hotcue_play_failed' });\n        });\n      }\n      renderWave(deck, true);\n    }\n  }\n\n  function toggleLoop(deck, dur) {\n    if (!deck.audio.src) return;\n    if (deck.loop && Math.abs(deck.loop.duration - dur) < 0.001) {\n      deck.loop = null;\n      setStatus('Loop desligado (deck ' + deck.id + ').');\n    } else {\n      var start = deck.audio.currentTime;\n      deck.loop = { start: start, end: start + dur, duration: dur };\n      setStatus('Loop de ' + dur + 's ativo (deck ' + deck.id + ').');\n    }\n    renderPads(deck);\n    renderWave(deck, true);\n  }\n\n  function loadTrack(id, track, isRetry, autoPlay) {\n    resumeAudio();\n    var deck = decks[id];\n    var audio = deck.audio;\n    var req = ++deck.reqId;\n    if (!isRetry) {\n      deck.retried = 0;\n      deck.wantPlay = !!autoPlay;\n      if (deck.latLoad && !deck.latLoad.finished) lat.finish(deck.latLoad, 'superseded');\n      deck.latLoad = lat.begin('load', {\n        deck: id, trackId: track ? track.id : '', title: track ? track.title : '',\n        cached: !!(track && cachedUrl(track.id)), noRender: true\n      });\n    }\n    track = normalizeTrack(track);\n    var latLoad = deck.latLoad || (deck.latLoad = lat.begin('load', {\n      deck: id, trackId: track.id, title: track.title, cached: !!cachedUrl(track.id), noRender: true\n    }));\n    latLoad.meta.trackId = track.id;\n    latLoad.meta.title = track.title;\n    if (cachedUrl(track.id)) latLoad.meta.cached = true;\n    deck.track = track;\n    deck.title = track.title;\n    if (!isRetry) addToHistory(track);\n    updateDeckFav(id);\n    deck.loading = true;\n    deck.cues = [null, null, null, null, null, null, null, null];\n    deck.cuePoint = 0;\n    deck.loop = null;\n    deck.seed = hashSeed(track.id) || 1;\n    audio.pause();\n    audio.removeAttribute('src');\n    audio.load();\n    if (deck.cueAudio) {\n      try { deck.cueAudio.pause(); } catch (e) {}\n      deck.cueAudio.removeAttribute('src');\n      deck.cueAudio.load();\n      deck.cueAudio.volume = cueGraph ? 1 : clamp(state.output.cueLevel, 0, 1);\n    }\n    $('elapsed-' + id).textContent = '0:00';\n    $('duration-' + id).textContent = '0:00';\n    $('seek-' + id).value = '0';\n    var cover = $('cover-' + id);\n    cover.classList.remove('empty');\n    cover.src = thumbSrc(track.thumb) || fallbackThumb(track.id);\n    cover.onerror = function () {\n      if (cover.src.indexOf('i.ytimg.com') < 0) {\n        cover.src = fallbackThumb(track.id);\n      } else {\n        cover.onerror = null;\n        cover.classList.add('empty');\n      }\n    };\n    setActiveDeck(id);\n    updateDeckUI(deck);\n    setDeckState(deck, 'loading', 'resolvendo');\n    renderPads(deck);\n    renderWave(deck, true);\n    setStatus('Carregando \"' + track.title + '\" no deck ' + id + '…');\n    resolveUrl(track, latLoad).then(function (url) {\n      if (req !== deck.reqId) return;\n      lat.mark(latLoad, 'url_ready');\n      audio.preload = 'metadata';\n      audio.src = proxySrc(track.id, url);\n      lat.mark(latLoad, 'src_set');\n      audio.playbackRate = parseFloat($('tempo-' + id).value);\n      if (deck.cueAudio) {\n        deck.cueAudio.src = audio.src;\n        deck.cueAudio.preload = deck.pfl ? 'auto' : 'metadata';\n        deck.cueAudio.playbackRate = audio.playbackRate || 1;\n        deck.cueAudio.volume = cueGraph ? 1 : clamp(state.output.cueLevel, 0, 1);\n        deck.cueAudio.load();\n      }\n      applyVolumes();\n      audio.load();\n      if (!deck.wantPlay) {\n        deck.loading = false;\n        updateDeckUI(deck);\n        renderWave(deck, true);\n        setStatus('Deck ' + id + ' carregado com \"' + track.title + '\" — pressione ▶ ou CUE para tocar.');\n        return;\n      }\n      var autoPlayRec = lat.startPlay(deck, 'autoplay');\n      autoPlayRec.meta.trackId = track.id;\n      autoPlayRec.meta.title = track.title;\n      audio.preload = 'auto';\n      return audio.play().then(function () {\n        if (req !== deck.reqId) return;\n        deck.loading = false;\n        updateDeckUI(deck);\n        renderWave(deck, true);\n        setStatus('Deck ' + id + ' tocando \"' + track.title + '\".');\n      }).catch(function (err) {\n        if (req !== deck.reqId) return;\n        if (err && err.name === 'AbortError') return;\n        if (autoPlayRec && !autoPlayRec.finished) lat.finish(autoPlayRec, 'play_error', { error: String(err && err.name || err) });\n        deck.loading = false;\n        deck.wantPlay = false;\n        updateDeckUI(deck);\n        if (err && err.name === 'NotAllowedError') {\n          setStatus('Deck ' + id + ' pronto — clique em ▶ para tocar.');\n        } else {\n          setStatus('Não foi possível tocar \"' + track.title + '\": ' + (err && err.message ? err.message : 'erro de áudio'));\n        }\n      });\n    }).catch(function (err) {\n      if (req !== deck.reqId) return;\n      lat.finish(latLoad, 'error', { error: String(err && err.message || err) });\n      deck.loading = false;\n      setDeckState(deck, 'error', 'erro');\n      $('play-' + id).textContent = '▶';\n      setStatus('Não foi possível carregar \"' + track.title + '\": ' + (err && err.message ? err.message : 'falha na resolução'));\n    });\n  }\n\n  function togglePlay(deck) {\n    resumeAudio();\n    var audio = deck.audio;\n    if (!audio.src || deck.loading) return;\n    if (audio.paused) {\n      deck.wantPlay = true;\n      lat.startPlay(deck, 'button');\n      audio.preload = 'auto';\n      audio.play().then(function () { updateDeckUI(deck); }).catch(function (err) {\n        deck.wantPlay = false;\n        if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'play_error', { error: String(err && err.name || err) });\n        setStatus('Play bloqueado: ' + err.message);\n      });\n    } else {\n      deck.wantPlay = false;\n      audio.pause();\n    }\n  }\n\n  function cueAction(deck, ev) {\n    var audio = deck.audio;\n    if (!audio.src) return;\n    if (ev && ev.shiftKey) {\n      deck.cuePoint = audio.currentTime;\n      renderWave(deck, true);\n      setStatus('Cue point do deck ' + deck.id + ' em ' + fmt(deck.cuePoint) + '.');\n      return;\n    }\n    if (!audio.paused) {\n      deck.wantPlay = false;\n      audio.pause();\n      audio.currentTime = deck.cuePoint;\n    } else {\n      deck.wantPlay = true;\n      audio.currentTime = deck.cuePoint;\n      lat.startPlay(deck, 'cue');\n      audio.preload = 'auto';\n      audio.play().catch(function () {\n        deck.wantPlay = false;\n        if (deck.latPlay && !deck.latPlay.finished) lat.finish(deck.latPlay, 'play_error', { error: 'cue_play_failed' });\n      });\n    }\n    renderWave(deck, true);\n  }\n\n  /* ---------------- multi-output: master + cue/phones ---------------- */\n  function loadOutputPrefs() {\n    try {\n      var raw = localStorage.getItem(OUTPUT_KEY);\n      if (!raw) return;\n      var data = JSON.parse(raw);\n      if (data && typeof data === 'object') {\n        if (typeof data.masterSink === 'string' && data.masterSink) state.output.masterSink = data.masterSink;\n        if (typeof data.cueSink === 'string' && data.cueSink) state.output.cueSink = data.cueSink;\n        var lvl = parseFloat(data.cueLevel);\n        if (isFinite(lvl)) state.output.cueLevel = clamp(lvl, 0, 1);\n        var dly = parseFloat(data.cueDelayMs);\n        if (isFinite(dly)) state.output.cueDelayMs = clamp(dly, -150, 150);\n        if (typeof data.split === 'boolean') state.output.split = data.split;\n      }\n    } catch (e) {}\n  }\n  function saveOutputPrefs() {\n    try {\n      localStorage.setItem(OUTPUT_KEY, JSON.stringify({\n        masterSink: state.output.masterSink,\n        cueSink: state.output.cueSink,\n        cueLevel: state.output.cueLevel,\n        cueDelayMs: state.output.cueDelayMs,\n        split: !!state.output.split\n      }));\n    } catch (e) {}\n  }\n  function isDefaultSink(id) { return !id || id === 'default'; }\n  function sinkExists(id) {\n    if (isDefaultSink(id)) return true;\n    for (var i = 0; i < state.output.devices.length; i++) {\n      if (state.output.devices[i].deviceId === id) return true;\n    }\n    return false;\n  }\n  function sinkLabel(id) {\n    if (isDefaultSink(id)) return 'Padrão do sistema';\n    for (var i = 0; i < state.output.devices.length; i++) {\n      if (state.output.devices[i].deviceId === id) return state.output.devices[i].label || ('Saída ' + (i + 1));\n    }\n    return 'Saída salva';\n  }\n  function outputSummary() {\n    var m = sinkLabel(state.output.masterSink);\n    if (state.output.split) return 'SPLIT M→L · F→R · saída: ' + m;\n    var c = sinkLabel(state.output.cueSink);\n    var same = state.output.masterSink === state.output.cueSink;\n    return 'M: ' + m + ' · F: ' + c + (same ? ' (mesma saída)' : '');\n  }\n  function updateCueLevelUI() {\n    var range = $('cue-level');\n    if (range) range.value = String(state.output.cueLevel);\n    var val = $('cue-level-val');\n    if (val) val.textContent = String(Math.round(state.output.cueLevel * 100));\n    var delay = $('cue-delay');\n    if (delay) delay.value = String(state.output.cueDelayMs || 0);\n    var dval = $('cue-delay-val');\n    if (dval) {\n      var d = Math.round(state.output.cueDelayMs || 0);\n      dval.textContent = (d > 0 ? '+' : '') + d + ' ms';\n    }\n    var split = $('split-cue');\n    if (split) {\n      split.classList.toggle('active', !!state.output.split);\n      split.setAttribute('aria-pressed', state.output.split ? 'true' : 'false');\n      split.textContent = state.output.split ? 'SPLIT ON' : 'SPLIT';\n    }\n    var cueSel = $('sink-cue');\n    if (cueSel) cueSel.disabled = !!state.output.split;\n  }\n  function applyCueLevel() {\n    var lvl = clamp(state.output.cueLevel, 0, 1);\n    ['A', 'B'].forEach(function (id) {\n      var d = decks[id];\n      if (d && d.cueAudio) d.cueAudio.volume = cueGraph ? 1 : lvl;\n    });\n    if (cueGraph && cueGraph.gain) {\n      cueGraph.gain.gain.setTargetAtTime(lvl, cueGraph.ctx.currentTime, 0.015);\n    }\n    if (audioGraph && audioGraph.cueBus) {\n      audioGraph.cueBus.gain.setTargetAtTime(lvl, audioGraph.ctx.currentTime, 0.015);\n    }\n  }\n  function applyCueDelay() {\n    var ms = clamp(state.output.cueDelayMs || 0, -150, 150);\n    var cueSec = Math.max(0, ms) / 1000;\n    var masterSec = Math.max(0, -ms) / 1000;\n    if (cueGraph && cueGraph.delay) {\n      cueGraph.delay.delayTime.setTargetAtTime(cueSec, cueGraph.ctx.currentTime, 0.015);\n    }\n    if (audioGraph) {\n      var now = audioGraph.ctx.currentTime;\n      if (audioGraph.masterOutDelay) audioGraph.masterOutDelay.delayTime.setTargetAtTime(masterSec, now, 0.015);\n      if (audioGraph.masterSplitDelay) audioGraph.masterSplitDelay.delayTime.setTargetAtTime(masterSec, now, 0.015);\n      if (audioGraph.splitCueDelay) audioGraph.splitCueDelay.delayTime.setTargetAtTime(cueSec, now, 0.015);\n    }\n  }\n  function setAutoInfo(message, cls) {\n    var el = $('cue-auto-info');\n    if (!el) return;\n    el.textContent = message || '';\n    el.className = 'out-status' + (cls ? ' ' + cls : '');\n  }\n  function measureContextLatency(ctx) {\n    if (!ctx) return Promise.resolve(null);\n    var ready = ctx.state === 'suspended' ? ctx.resume().catch(function () {}) : Promise.resolve();\n    return ready.then(function () {\n      var base = isFinite(ctx.baseLatency) ? ctx.baseLatency : 0;\n      var out = isFinite(ctx.outputLatency) ? ctx.outputLatency : 0;\n      var prop = (base + out) * 1000;\n      var tsVal = null;\n      var nowPerf = performance.now();\n      if (typeof ctx.getOutputTimestamp === 'function') {\n        try {\n          var ts = ctx.getOutputTimestamp();\n          if (ts && isFinite(ts.contextTime) && ts.contextTime > 0 &&\n              isFinite(ts.performanceTime) && isFinite(ctx.currentTime) &&\n              Math.abs(nowPerf - ts.performanceTime) < 500) {\n            var d = (ctx.currentTime - ts.contextTime) * 1000;\n            if (d >= 0 && d < 500) tsVal = d;\n          }\n        } catch (e) {}\n      }\n      return { ts: tsVal, prop: prop };\n    });\n  }\n  function autoCalibratePfl() {\n    resumeAudio();\n    var btn = $('cue-auto');\n    if (btn) btn.disabled = true;\n    function finish() { if (btn) btn.disabled = false; }\n    if (state.output.split) {\n      state.output.cueDelayMs = 0;\n      updateCueLevelUI();\n      applyCueDelay();\n      saveOutputPrefs();\n      var smsg = 'AUTO 0 ms · split cue usa a mesma saída';\n      setAutoInfo(smsg, '');\n      setStatus('AUTO PFL DLY: ' + smsg);\n      finish();\n      return Promise.resolve(0);\n    }\n    if (!audioGraph || !cueGraph) {\n      setAutoInfo('AUTO indisponível (AudioContext ausente).', 'err');\n      finish();\n      return Promise.resolve(null);\n    }\n    setAutoInfo('Medindo latência dos AudioContexts…', 'warn');\n    return Promise.all([\n      measureContextLatency(audioGraph.ctx),\n      measureContextLatency(cueGraph.ctx)\n    ]).then(function (res) {\n      var m = res[0], c = res[1];\n      if (!m || !c) {\n        setAutoInfo('AUTO falhou: sem métricas dos AudioContexts.', 'err');\n        finish();\n        return null;\n      }\n      var sameDevice = state.output.masterSink === state.output.cueSink;\n      var useTs = m.ts != null && c.ts != null;\n      var mMs = useTs ? m.ts : m.prop;\n      var cMs = useTs ? c.ts : c.prop;\n      var diff = sameDevice ? 0 : Math.round(mMs - cMs);\n      diff = clamp(diff, -150, 150);\n      state.output.cueDelayMs = diff;\n      updateCueLevelUI();\n      applyCueDelay();\n      saveOutputPrefs();\n      var msg = 'AUTO ' + (diff > 0 ? '+' : '') + diff + ' ms · M ' + mMs.toFixed(1) + ' · F ' + cMs.toFixed(1) + ' ms' +\n        (useTs ? '' : ' (base+output)') + (sameDevice ? ' (mesma saída)' : '');\n      setAutoInfo(msg, '');\n      setStatus('AUTO PFL DLY: ' + msg);\n      finish();\n      return diff;\n    }).catch(function (err) {\n      setAutoInfo('AUTO falhou: ' + (err && err.message ? err.message : err), 'err');\n      finish();\n      return null;\n    });\n  }\n  function scheduleTestPing(ctx, dest, when) {\n    if (!ctx || !dest) return;\n    try {\n      var osc = ctx.createOscillator();\n      var g = ctx.createGain();\n      osc.type = 'sine';\n      osc.frequency.value = 1000;\n      var dur = 0.09;\n      g.gain.setValueAtTime(0, when);\n      g.gain.linearRampToValueAtTime(0.16, when + 0.006);\n      g.gain.setValueAtTime(0.16, when + dur - 0.012);\n      g.gain.linearRampToValueAtTime(0, when + dur);\n      osc.connect(g);\n      g.connect(dest);\n      osc.start(when);\n      osc.stop(when + dur + 0.03);\n    } catch (e) {}\n  }\n  function contextTimeForPerf(ctx, perfTargetMs) {\n    if (!ctx) return null;\n    var nowPerf = performance.now();\n    return ctx.currentTime + Math.max(0.02, (perfTargetMs - nowPerf) / 1000);\n  }\n  function playCueTest() {\n    resumeAudio();\n    if (!audioGraph || !audioGraph.masterGain) {\n      setStatus('Tom de teste indisponível: grafo de áudio não inicializado.');\n      return;\n    }\n    var targetPerf = performance.now() + 250;\n    var tm = contextTimeForPerf(audioGraph.ctx, targetPerf);\n    scheduleTestPing(audioGraph.ctx, audioGraph.masterGain, tm);\n    if (state.output.split) {\n      scheduleTestPing(audioGraph.ctx, audioGraph.cueBus, tm);\n    } else if (cueGraph && cueGraph.delay) {\n      var tc = contextTimeForPerf(cueGraph.ctx, targetPerf);\n      scheduleTestPing(cueGraph.ctx, cueGraph.delay, tc);\n    }\n    setStatus('Tom de teste no MASTER e no FONE (L/R no split) — se ouvir dois cliques, ajuste PFL DLY.');\n    var targetEpochMs = performance.timeOrigin + targetPerf;\n    var pageNowEpochMs = performance.timeOrigin + performance.now();\n    return {\n      targetPerf: targetPerf,\n      targetEpochMs: targetEpochMs,\n      pageNowEpochMs: pageNowEpochMs,\n      delayMs: targetEpochMs - pageNowEpochMs\n    };\n  }\n  function applySplitRouting() {\n    var split = !!state.output.split;\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      if (!deck) return;\n      var gd = audioGraph && audioGraph.decks[id];\n      if (gd && gd.cueSend) gd.cueSend.gain.setTargetAtTime((split && deck.pfl) ? 1 : 0, audioGraph.ctx.currentTime, 0.01);\n      if (split) {\n        pauseCue(deck);\n      } else if (deck.pfl && cueDirectAllowed() && deck.audio && !deck.audio.paused) {\n        startCue(deck);\n      } else {\n        pauseCue(deck);\n      }\n    });\n    if (audioGraph) {\n      var now = audioGraph.ctx.currentTime;\n      if (audioGraph.normalOut) audioGraph.normalOut.gain.setTargetAtTime(split ? 0 : 1, now, 0.01);\n      if (audioGraph.splitOut) audioGraph.splitOut.gain.setTargetAtTime(split ? 1 : 0, now, 0.01);\n    }\n    applyCueLevel();\n    applyCueDelay();\n  }\n  function setSplitCue(on) {\n    resumeAudio();\n    state.output.split = !!on;\n    setAutoInfo('');\n    saveOutputPrefs();\n    updateCueLevelUI();\n    applySplitRouting();\n    applyOutputRouting();\n    setStatus(state.output.split ? 'Split cue ligado: MASTER no L · FONE no R (saída MASTER).' : 'Split cue desligado.');\n  }\n  function announceRouting() {\n    if (state.output.split) {\n      setStatus('Split cue: L=MASTER · R=FONE (saída ' + sinkLabel(state.output.masterSink) + ').');\n    } else if (state.output.masterSink === state.output.cueSink) {\n      setStatus('MASTER e FONE na mesma saída: PFL fica silencioso; ative SPLIT ou escolha outra saída em FONE.');\n    } else {\n      setStatus('Roteamento: MASTER→' + sinkLabel(state.output.masterSink) + ' · FONE→' + sinkLabel(state.output.cueSink) + '.');\n    }\n  }\n  function setOutputStatus(message, cls) {\n    var el = $('sink-status');\n    if (!el) return;\n    el.textContent = message || '';\n    el.className = 'out-status' + (cls ? ' ' + cls : '');\n    updateRoutingHint();\n  }\n  function updateRoutingHint() {\n    var el = $('routing-hint');\n    if (!el) return;\n    var hasDevices = state.output.devices.some(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n    var cls = 'out-status out-hint';\n    var text = '';\n    if (!hasDevices) {\n      text = 'HABILITAR libera a lista de saídas (o Chrome pede mic só para listar).';\n    } else if (state.output.split) {\n      text = 'SPLIT CUE: L=MASTER (' + sinkLabel(state.output.masterSink) + ') · R=FONE (PFL). No fone estéreo: esquerda=master, direita=cue; na caixa use só o canal L.';\n      cls += ' warn';\n    } else if (state.output.masterSink === state.output.cueSink) {\n      text = 'Mesma saída: PFL não separa (caixa e fone ouvem o mesmo mix, então o PFL fica silencioso). Ligue SPLIT (L=MASTER / R=FONE) ou escolha outra saída em FONE.';\n      cls += ' warn';\n    } else {\n      text = 'Separado: MASTER→' + sinkLabel(state.output.masterSink) + ' · FONE→' + sinkLabel(state.output.cueSink) + '. Ligue PFL no deck B e dê play em B.';\n      cls += ' ok';\n    }\n    el.textContent = text;\n    el.className = cls;\n  }\n  function renderRoutingHelp() {\n    var host = $('routing-help-body');\n    if (!host) return;\n    host.innerHTML = '';\n    function el(tag, cls, text) {\n      var n = document.createElement(tag);\n      if (cls) n.className = cls;\n      if (text != null) n.textContent = text;\n      return n;\n    }\n    var devs = state.output.devices.filter(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n\n    var s1 = el('div');\n    s1.appendChild(el('h4', '', 'O que cada barramento faz'));\n    var ul1 = el('ul');\n    [\n      'MASTER → caixa/PA: mix normal com faders, crossfader, master e EQs.',\n      'FONE → fones: só os decks com PFL ligado, pré-fader e pré-EQ.',\n      'Para ouvir o deck B antes de soltar: ligue PFL no deck B, dê play em B e deixe o deck A tocando no MASTER.'\n    ].forEach(function (t) { ul1.appendChild(el('li', '', t)); });\n    s1.appendChild(ul1);\n    host.appendChild(s1);\n\n    var s2 = el('div');\n    s2.appendChild(el('h4', '', 'Saídas que o Chrome está vendo agora'));\n    if (devs.length) {\n      var chips = el('div', 'routing-devices');\n      devs.forEach(function (d) { chips.appendChild(el('span', '', d.label || 'Saída')); });\n      s2.appendChild(chips);\n    } else {\n      s2.appendChild(el('p', '', 'Clique em HABILITAR no painel SAÍDAS para liberar a lista (o Chrome pede permissão de microfone só para enumerar os dispositivos; nada é gravado).'));\n    }\n    host.appendChild(s2);\n\n    var s3 = el('div');\n    s3.appendChild(el('h4', '', 'Como separar a caixa do fone'));\n    var ul3 = el('ul');\n    if (devs.length >= 2) {\n      ul3.appendChild(el('li', '', 'Modo recomendado: escolha MASTER = saída ligada à caixa/PA e FONE = saída dos fones (ou outra saída estéreo). Clique TESTE e ajuste PFL DLY/AUTO se ouvir dois cliques.'));\n    }\n    ul3.appendChild(el('li', '', 'Com a Behringer UMC 202HD sozinha o Windows expõe uma única saída estéreo (OUT 1-2): o jack de fone e as saídas principais compartilham o mesmo stream. Se caixa e fone estiverem os dois nela, os dois ouvem a mesma coisa.'));\n    ul3.appendChild(el('li', '', 'Nessa situação de saída única, use SPLIT CUE (botão SPLIT): L=MASTER, R=FONE. Num fone estéreo você ouve deck A em um ouvido e deck B no outro. Se a caixa também estiver no mesmo par estéreo, ela recebe os dois canais (o R com PFL).'));\n    ul3.appendChild(el('li', '', 'Para separação de verdade: mova o fone ou a caixa para outra saída do PC e selecione-a em MASTER ou FONE. Saídas ativas neste PC podem incluir o monitor LG (HDMI/DP, NVIDIA) ou uma saída USB/interface extra.'));\n    ul3.appendChild(el('li', '', 'P3 da placa-mãe: o Chrome só lista se o Windows expuser a saída analógica (Realtek/High Definition Audio com driver/BIOS ativos). Neste PC só aparece Digital Audio (S/PDIF), que é saída digital (não é o P3 analógico). Para usar o P3, ative o codec/driver de áudio da placa-mãe no Windows/BIOS.'));\n    ul3.appendChild(el('li', 'warn-line', 'Evite S/PDIF para o fone quando possível: é digital e teve ~45,6 ms de buffer extra no nosso loopback; prefira analógica/USB/monitor.'));\n    s3.appendChild(ul3);\n    if (state.output.masterSink === state.output.cueSink && !state.output.split) {\n      s3.appendChild(el('p', 'warn-line', 'Agora MASTER e FONE estão na mesma saída. PFL soma ao mesmo mix; escolha outra saída em FONE ou ative SPLIT.'));\n    }\n    host.appendChild(s3);\n  }\n  function bindRoutingHelp() {\n    var modal = $('routing-modal');\n    if (!modal) return;\n    function open() {\n      renderRoutingHelp();\n      modal.classList.remove('hidden');\n    }\n    function close() {\n      modal.classList.add('hidden');\n    }\n    var btn = $('out-help');\n    if (btn) btn.addEventListener('click', open);\n    var closeBtn = $('routing-close');\n    if (closeBtn) closeBtn.addEventListener('click', close);\n    modal.addEventListener('click', function (ev) { if (ev.target === modal) close(); });\n    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') close(); });\n  }\n  function syncCuePosition(deck) {\n    var cue = deck.cueAudio;\n    var master = deck.audio;\n    if (!cue || !cue.src) return;\n    try {\n      if (isFinite(master.currentTime)) cue.currentTime = master.currentTime;\n    } catch (e) {}\n    cue.playbackRate = master.playbackRate || 1;\n  }\n  function cueDirectAllowed() {\n    return !state.output.split && state.output.masterSink !== state.output.cueSink;\n  }\n  function startCue(deck) {\n    var cue = deck.cueAudio;\n    var master = deck.audio;\n    if (!cue || !deck.pfl || !master.src) return;\n    if (!cueDirectAllowed()) return;\n    if (cueGraph && cueGraph.ctx.state === 'suspended') cueGraph.ctx.resume().catch(function () {});\n    if (cue.src !== master.src) {\n      cue.src = master.src;\n      cue.preload = 'auto';\n      cue.load();\n    }\n    cue.volume = 1;\n    cue.playbackRate = master.playbackRate || 1;\n    try { cue.currentTime = master.currentTime; } catch (e) {}\n    cue.preload = 'auto';\n    var p;\n    try { p = cue.play(); } catch (e) { p = null; }\n    if (p && p.catch) p.catch(function () {});\n  }\n  function pauseCue(deck) {\n    if (!deck || !deck.cueAudio) return;\n    try { deck.cueAudio.pause(); } catch (e) {}\n  }\n  function setPfl(deck, on) {\n    if (!deck) return;\n    deck.pfl = !!on;\n    var btn = $('pfl-' + deck.id);\n    if (btn) {\n      btn.classList.toggle('active', deck.pfl);\n      btn.setAttribute('aria-pressed', deck.pfl ? 'true' : 'false');\n    }\n    var cue = deck.cueAudio;\n    if (!cue) return;\n    if (deck.pfl) {\n      if (deck.audio.src && cue.src !== deck.audio.src) {\n        cue.src = deck.audio.src;\n        cue.load();\n      }\n      cue.preload = cueDirectAllowed() ? 'auto' : 'metadata';\n      syncCuePosition(deck);\n    } else {\n      pauseCue(deck);\n    }\n    applySplitRouting();\n    if (deck.pfl) {\n      if (!state.output.split && state.output.masterSink === state.output.cueSink) {\n        setStatus('Deck ' + deck.id + ' PFL — MASTER e FONE na mesma saída. Ative SPLIT (L=MASTER / R=FONE) ou escolha outra saída em FONE.');\n      } else {\n        setStatus('Deck ' + deck.id + ' no fone' + (state.output.split ? ' (split cue).' : ' (PFL).'));\n      }\n    } else {\n      setStatus('Deck ' + deck.id + ' fora do fone.');\n    }\n  }\n  var outputApplySeq = 0;\n  function applyOutputRouting(note, noteCls) {\n    var seq = ++outputApplySeq;\n    var errors = [];\n    var haveDevices = state.output.devices.some(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n    if (!haveDevices) {\n      if (state.output.split) {\n        setOutputStatus(note ? (note + ' · ' + outputSummary()) : outputSummary(), noteCls || 'warn');\n      } else if (note) {\n        setOutputStatus(note, noteCls || '');\n      } else {\n        setOutputStatus('Saídas não liberadas — HABILITAR (Chrome pede mic só para listar).', '');\n      }\n      return Promise.resolve();\n    }\n    var jobs = [];\n    var masterSink = state.output.masterSink || 'default';\n    if (audioGraph && audioGraph.ctx) {\n      if (!sinkExists(masterSink)) {\n        errors.push('MASTER: saída indisponível');\n      } else if (typeof audioGraph.ctx.setSinkId === 'function') {\n        try {\n          jobs.push(Promise.resolve(audioGraph.ctx.setSinkId(isDefaultSink(masterSink) ? 'default' : masterSink)).then(function () {\n            return wakeAudioContext(audioGraph.ctx);\n          }).catch(function (err) {\n            errors.push('MASTER: ' + (err && err.name ? err.name : 'falha'));\n          }));\n        } catch (e) {\n          errors.push('MASTER: ' + (e && e.name ? e.name : 'falha'));\n        }\n      } else {\n        errors.push('MASTER: troca de saída não suportada');\n      }\n    }\n    var cueSink = state.output.cueSink || 'default';\n    if (!state.output.split) {\n      if (cueGraph && cueGraph.ctx) {\n        if (!sinkExists(cueSink)) {\n          errors.push('FONE: saída indisponível');\n        } else if (typeof cueGraph.ctx.setSinkId === 'function') {\n          try {\n            jobs.push(Promise.resolve(cueGraph.ctx.setSinkId(isDefaultSink(cueSink) ? 'default' : cueSink)).then(function () {\n              return wakeAudioContext(cueGraph.ctx);\n            }).catch(function (err) {\n              var msg = 'FONE: ' + (err && err.name ? err.name : 'falha');\n              if (errors.indexOf(msg) < 0) errors.push(msg);\n            }));\n          } catch (e) {\n            var emsg = 'FONE: ' + (e && e.name ? e.name : 'falha');\n            if (errors.indexOf(emsg) < 0) errors.push(emsg);\n          }\n        } else {\n          errors.push('FONE: troca de saída não suportada');\n        }\n      } else {\n        ['A', 'B'].forEach(function (id) {\n          var d = decks[id];\n          var cue = d && d.cueAudio;\n          if (!cue) return;\n          cue.volume = clamp(state.output.cueLevel, 0, 1);\n          if (!sinkExists(cueSink)) {\n            if (errors.indexOf('FONE: saída indisponível') < 0) errors.push('FONE: saída indisponível');\n            return;\n          }\n          if (typeof cue.setSinkId !== 'function') {\n            if (errors.indexOf('FONE: troca de saída não suportada') < 0) errors.push('FONE: troca de saída não suportada');\n            return;\n          }\n          try {\n            jobs.push(Promise.resolve(cue.setSinkId(isDefaultSink(cueSink) ? 'default' : cueSink)).catch(function (err) {\n              var msg = 'FONE: ' + (err && err.name ? err.name : 'falha');\n              if (errors.indexOf(msg) < 0) errors.push(msg);\n            }));\n          } catch (e) {\n            var emsg = 'FONE: ' + (e && e.name ? e.name : 'falha');\n            if (errors.indexOf(emsg) < 0) errors.push(emsg);\n          }\n        });\n      }\n    }\n    return Promise.all(jobs).then(function () {\n      if (seq !== outputApplySeq) return;\n      applySplitRouting();\n      var msg = outputSummary();\n      var cls = (!state.output.split && state.output.masterSink === state.output.cueSink) ? 'warn' : '';\n      if (errors.length) {\n        msg = msg + ' · ' + errors.join(' · ');\n        cls = 'err';\n      }\n      if (note) {\n        msg = note + ' · ' + msg;\n        if (noteCls) cls = noteCls;\n      }\n      setOutputStatus(msg, cls);\n    });\n  }\n  function populateOutputSelects() {\n    var opts = [{ id: 'default', label: 'Padrão do sistema' }];\n    var seen = { default: true };\n    state.output.devices.forEach(function (d, idx) {\n      if (!d.deviceId || d.deviceId === 'default' || seen[d.deviceId]) return;\n      seen[d.deviceId] = true;\n      opts.push({ id: d.deviceId, label: d.label || ('Saída ' + (idx + 1)) });\n    });\n    [state.output.masterSink, state.output.cueSink].forEach(function (id) {\n      if (id && !seen[id]) {\n        seen[id] = true;\n        opts.push({ id: id, label: 'Saída salva (habilitar)' });\n      }\n    });\n    [['sink-master', state.output.masterSink], ['sink-cue', state.output.cueSink]].forEach(function (pair) {\n      var sel = $(pair[0]);\n      if (!sel) return;\n      var cur = pair[1] || 'default';\n      sel.innerHTML = '';\n      opts.forEach(function (o) {\n        var op = document.createElement('option');\n        op.value = o.id;\n        op.textContent = o.label;\n        if (o.id === cur) op.selected = true;\n        sel.appendChild(op);\n      });\n    });\n    var hasDevices = state.output.devices.some(function (d) { return d.deviceId && d.deviceId !== 'default'; });\n    var btn = $('sink-enable');\n    if (btn) btn.classList.toggle('hidden', hasDevices);\n    return hasDevices;\n  }\n  function enumerateOutputDevices() {\n    if (!navigator.mediaDevices || !navigator.mediaDevices.enumerateDevices) return Promise.resolve([]);\n    return navigator.mediaDevices.enumerateDevices().then(function (list) {\n      return list.filter(function (d) { return d.kind === 'audiooutput'; }).map(function (d, idx) {\n        return { deviceId: d.deviceId || '', label: d.label || ('Saída ' + (idx + 1)) };\n      });\n    }).catch(function () { return []; });\n  }\n  function refreshOutputDevices(askPermission) {\n    if (!navigator.mediaDevices || !navigator.mediaDevices.enumerateDevices) {\n      populateOutputSelects();\n      setOutputStatus('Multi-saída indisponível neste navegador.', 'warn');\n      return Promise.resolve();\n    }\n    var denied = '';\n    var p = Promise.resolve();\n    if (askPermission && navigator.mediaDevices.getUserMedia) {\n      setOutputStatus('Solicitando permissão para listar saídas…', 'warn');\n      p = navigator.mediaDevices.getUserMedia({ audio: true }).then(function (stream) {\n        stream.getTracks().forEach(function (t) { try { t.stop(); } catch (e) {} });\n      }).catch(function (err) {\n        denied = 'Permissão de mídia negada (' + (err && err.name ? err.name : 'erro') + ') — usando padrão.';\n      });\n    }\n    return p.then(enumerateOutputDevices).then(function (devs) {\n      state.output.devices = devs || [];\n      var has = populateOutputSelects();\n      state.output.ready = has;\n      if (denied) return applyOutputRouting(denied, 'err');\n      if (askPermission && !has) return applyOutputRouting('Nenhuma saída listada. Mantendo a padrão.', 'warn');\n      if (askPermission && has) return applyOutputRouting('Saídas liberadas.', '');\n      return applyOutputRouting();\n    });\n  }\n  function bindOutput() {\n    var btn = $('sink-enable');\n    if (btn) btn.addEventListener('click', function () {\n      refreshOutputDevices(true);\n    });\n    var m = $('sink-master');\n    if (m) m.addEventListener('change', function () {\n      state.output.masterSink = this.value || 'default';\n      setAutoInfo('');\n      saveOutputPrefs();\n      announceRouting();\n      applyOutputRouting();\n    });\n    var c = $('sink-cue');\n    if (c) c.addEventListener('change', function () {\n      state.output.cueSink = this.value || 'default';\n      setAutoInfo('');\n      saveOutputPrefs();\n      announceRouting();\n      applyOutputRouting();\n    });\n    var lvl = $('cue-level');\n    if (lvl) lvl.addEventListener('input', function () {\n      state.output.cueLevel = clamp(parseFloat(this.value), 0, 1);\n      $('cue-level-val').textContent = String(Math.round(state.output.cueLevel * 100));\n      applyCueLevel();\n      saveOutputPrefs();\n    });\n    var delay = $('cue-delay');\n    if (delay) delay.addEventListener('input', function () {\n      state.output.cueDelayMs = clamp(parseFloat(this.value) || 0, -150, 150);\n      updateCueLevelUI();\n      applyCueDelay();\n      saveOutputPrefs();\n      setAutoInfo('');\n    });\n    var autoBtn = $('cue-auto');\n    if (autoBtn) autoBtn.addEventListener('click', function () {\n      autoCalibratePfl();\n    });\n    var testBtn = $('cue-test');\n    if (testBtn) testBtn.addEventListener('click', function () {\n      playCueTest();\n    });\n    var splitBtn = $('split-cue');\n    if (splitBtn) splitBtn.addEventListener('click', function () {\n      setSplitCue(!state.output.split);\n    });\n    if (navigator.mediaDevices && navigator.mediaDevices.addEventListener) {\n      navigator.mediaDevices.addEventListener('devicechange', function () { refreshOutputDevices(false); });\n    }\n    updateCueLevelUI();\n  }\n\n  /* ---------------- equalizer + audio graph ---------------- */\n  function proxySrc(id, cdnUrl) {\n    return '/api/audio/' + encodeURIComponent(id) + '?u=' + encodeURIComponent(cdnUrl);\n  }\n  function fmtDb(v) { return (v > 0 ? '+' : '') + v; }\n  function loadEq() {\n    try {\n      var raw = localStorage.getItem(EQ_KEY);\n      if (!raw) return;\n      var data = JSON.parse(raw);\n      ['A', 'B'].forEach(function (id) {\n        if (!data || !data[id]) return;\n        EQ_DECK_BANDS.forEach(function (b) {\n          var v = parseFloat(data[id][b.key]);\n          if (isFinite(v)) state.eq[id][b.key] = clamp(v, -12, 12);\n        });\n      });\n      if (data && data.master) {\n        EQ_MASTER_BANDS.forEach(function (b) {\n          var v = parseFloat(data.master[b.key]);\n          if (isFinite(v)) state.eq.master[b.key] = clamp(v, -12, 12);\n        });\n      }\n    } catch (e) {}\n  }\n  function saveEq() {\n    try {\n      localStorage.setItem(EQ_KEY, JSON.stringify({ A: state.eq.A, B: state.eq.B, master: state.eq.master }));\n    } catch (e) {}\n  }\n  function ensureAudioGraph() {\n    if (audioGraph) return audioGraph;\n    var Ctx = window.AudioContext || window.webkitAudioContext;\n    if (!Ctx) return null;\n    try {\n      var ctx = new Ctx();\n      var masterBands = {};\n      var firstMaster = null;\n      var lastMaster = null;\n      for (var i = 0; i < EQ_MASTER_BANDS.length; i++) {\n        var def = EQ_MASTER_BANDS[i];\n        var node = ctx.createBiquadFilter();\n        node.type = def.type;\n        node.frequency.value = def.freq;\n        if (def.q) node.Q.value = def.q;\n        node.gain.value = state.eq.master[def.key] || 0;\n        if (lastMaster) lastMaster.connect(node);\n        else firstMaster = node;\n        lastMaster = node;\n        masterBands[def.key] = node;\n      }\n      var masterGain = ctx.createGain();\n      masterGain.gain.value = state.mixer.master;\n      var masterAnalyser = ctx.createAnalyser();\n      masterAnalyser.fftSize = 256;\n      lastMaster.connect(masterGain);\n      masterGain.connect(masterAnalyser);\n\n      var normalOut = ctx.createGain();\n      normalOut.gain.value = state.output.split ? 0 : 1;\n      var masterOutDelay = ctx.createDelay(0.5);\n      masterOutDelay.delayTime.value = Math.max(0, -(state.output.cueDelayMs || 0)) / 1000;\n      masterAnalyser.connect(normalOut);\n      normalOut.connect(masterOutDelay);\n      masterOutDelay.connect(ctx.destination);\n\n      var splitMerger = ctx.createChannelMerger(2);\n      var masterSplitDelay = ctx.createDelay(0.5);\n      masterSplitDelay.delayTime.value = Math.max(0, -(state.output.cueDelayMs || 0)) / 1000;\n      var splitCueDelay = ctx.createDelay(0.5);\n      splitCueDelay.delayTime.value = Math.max(0, (state.output.cueDelayMs || 0)) / 1000;\n      var cueBus = ctx.createGain();\n      cueBus.gain.value = clamp(state.output.cueLevel, 0, 1);\n      masterAnalyser.connect(masterSplitDelay);\n      masterSplitDelay.connect(splitMerger, 0, 0);\n      cueBus.connect(splitCueDelay);\n      splitCueDelay.connect(splitMerger, 0, 1);\n      var splitOut = ctx.createGain();\n      splitOut.gain.value = state.output.split ? 1 : 0;\n      splitMerger.connect(splitOut);\n      splitOut.connect(ctx.destination);\n\n      var graph = {\n        ctx: ctx, masterIn: firstMaster, masterBands: masterBands,\n        masterGain: masterGain, masterAnalyser: masterAnalyser,\n        masterBuf: new Uint8Array(masterAnalyser.fftSize),\n        normalOut: normalOut, masterOutDelay: masterOutDelay,\n        splitMerger: splitMerger, masterSplitDelay: masterSplitDelay,\n        splitCueDelay: splitCueDelay, splitOut: splitOut, cueBus: cueBus,\n        decks: {}\n      };\n      ['A', 'B'].forEach(function (id) {\n        var deck = decks[id];\n        if (!deck) return;\n        var audio = deck.audio;\n        var source = ctx.createMediaElementSource(audio);\n        var bands = {};\n        var first = null;\n        var last = null;\n        for (var j = 0; j < EQ_DECK_BANDS.length; j++) {\n          var d = EQ_DECK_BANDS[j];\n          var n = ctx.createBiquadFilter();\n          n.type = d.type;\n          n.frequency.value = d.freq;\n          if (d.q) n.Q.value = d.q;\n          n.gain.value = state.eq[id][d.key] || 0;\n          if (last) last.connect(n);\n          else first = n;\n          last = n;\n          bands[d.key] = n;\n        }\n        var gain = ctx.createGain();\n        gain.gain.value = state.mixer.faders[id] * crossGains()[id];\n        var an = ctx.createAnalyser();\n        an.fftSize = 256;\n        var cueSend = ctx.createGain();\n        cueSend.gain.value = (state.output.split && deck.pfl) ? 1 : 0;\n        source.connect(first);\n        source.connect(cueSend);\n        cueSend.connect(cueBus);\n        last.connect(gain);\n        gain.connect(an);\n        an.connect(firstMaster);\n        graph.decks[id] = {\n          source: source, bands: bands, gain: gain, analyser: an,\n          buf: new Uint8Array(an.fftSize), cueSend: cueSend\n        };\n      });\n      try {\n        var cueCtx = new Ctx();\n        var cueDelay = cueCtx.createDelay(0.5);\n        cueDelay.delayTime.value = Math.max(0, state.output.cueDelayMs || 0) / 1000;\n        var cueGain = cueCtx.createGain();\n        cueGain.gain.value = clamp(state.output.cueLevel, 0, 1);\n        cueDelay.connect(cueGain);\n        cueGain.connect(cueCtx.destination);\n        var cg = { ctx: cueCtx, delay: cueDelay, gain: cueGain, decks: {} };\n        ['A', 'B'].forEach(function (id) {\n          var deck = decks[id];\n          if (!deck || !deck.cueAudio) return;\n          try {\n            var csrc = cueCtx.createMediaElementSource(deck.cueAudio);\n            csrc.connect(cueDelay);\n            cg.decks[id] = { source: csrc };\n            deck.cueAudio.volume = 1;\n          } catch (e) {}\n        });\n        cueGraph = cg;\n      } catch (e) {\n        cueGraph = null;\n      }\n      audioGraph = graph;\n      applyEq();\n      applyVolumes();\n      return graph;\n    } catch (e) {\n      audioGraph = null;\n      return null;\n    }\n  }\n  function wakeAudioContext(ctx) {\n    if (!ctx || ctx.state !== 'running') return Promise.resolve();\n    return ctx.suspend().then(function () {\n      return ctx.resume();\n    }).catch(function () {});\n  }\n  function resumeAudio() {\n    var g = ensureAudioGraph();\n    if (g && g.ctx.state === 'suspended') {\n      g.ctx.resume().catch(function () {});\n    }\n    if (cueGraph && cueGraph.ctx.state === 'suspended') {\n      cueGraph.ctx.resume().catch(function () {});\n    }\n  }\n  function applyEq() {\n    if (!audioGraph) return;\n    var now = audioGraph.ctx.currentTime;\n    ['A', 'B'].forEach(function (id) {\n      var gd = audioGraph.decks[id];\n      if (!gd) return;\n      EQ_DECK_BANDS.forEach(function (b) {\n        var n = gd.bands[b.key];\n        if (n) n.gain.setTargetAtTime(state.eq[id][b.key] || 0, now, 0.015);\n      });\n    });\n    EQ_MASTER_BANDS.forEach(function (b) {\n      var n = audioGraph.masterBands[b.key];\n      if (n) n.gain.setTargetAtTime(state.eq.master[b.key] || 0, now, 0.015);\n    });\n  }\n  function buildEqUI() {\n    var groups = [\n      { id: 'A', bands: EQ_DECK_BANDS },\n      { id: 'master', bands: EQ_MASTER_BANDS },\n      { id: 'B', bands: EQ_DECK_BANDS }\n    ];\n    groups.forEach(function (grp) {\n      var host = $('eq-bands-' + grp.id);\n      if (!host) return;\n      host.innerHTML = '';\n      grp.bands.forEach(function (b) {\n        var wrap = document.createElement('div');\n        wrap.className = 'eq-band';\n        var freq = document.createElement('span');\n        freq.className = 'eq-freq';\n        freq.textContent = b.label;\n        var trackWrap = document.createElement('div');\n        trackWrap.className = 'eq-slider-wrap';\n        var slider = document.createElement('input');\n        slider.type = 'range';\n        slider.className = 'eq-slider';\n        slider.min = '-12'; slider.max = '12'; slider.step = '1';\n        slider.value = String(state.eq[grp.id][b.key] || 0);\n        slider.setAttribute('aria-label', (grp.id === 'master' ? 'Master ' : ('Deck ' + grp.id + ' ')) + b.label + ' dB');\n        slider.setAttribute('data-eq-group', grp.id);\n        slider.setAttribute('data-eq-band', b.key);\n        var val = document.createElement('span');\n        val.className = 'eq-val';\n        val.id = 'eq-val-' + grp.id + '-' + b.key;\n        val.textContent = fmtDb(state.eq[grp.id][b.key] || 0);\n        slider.addEventListener('input', function () {\n          state.eq[grp.id][b.key] = parseFloat(this.value);\n          val.textContent = fmtDb(state.eq[grp.id][b.key]);\n          applyEq();\n          saveEq();\n        });\n        slider.addEventListener('dblclick', function () {\n          this.value = '0';\n          state.eq[grp.id][b.key] = 0;\n          val.textContent = '0';\n          applyEq();\n          saveEq();\n        });\n        trackWrap.appendChild(slider);\n        wrap.appendChild(freq);\n        wrap.appendChild(trackWrap);\n        wrap.appendChild(val);\n        host.appendChild(wrap);\n      });\n    });\n  }\n  function bindEq() {\n    var btns = document.querySelectorAll('.eq-reset');\n    for (var i = 0; i < btns.length; i++) {\n      btns[i].addEventListener('click', function (ev) {\n        var group = ev.currentTarget.getAttribute('data-eq-reset');\n        var defs = group === 'master' ? EQ_MASTER_BANDS : EQ_DECK_BANDS;\n        defs.forEach(function (b) { state.eq[group][b.key] = 0; });\n        var sliders = document.querySelectorAll('.eq-slider[data-eq-group=\"' + group + '\"]');\n        for (var j = 0; j < sliders.length; j++) {\n          sliders[j].value = '0';\n          var v = $('eq-val-' + group + '-' + sliders[j].getAttribute('data-eq-band'));\n          if (v) v.textContent = '0';\n        }\n        applyEq();\n        saveEq();\n        setStatus('EQ ' + (group === 'master' ? 'MASTER' : 'deck ' + group) + ' zerado (flat).');\n      });\n    }\n  }\n  function analyserLevel(an, buf) {\n    if (!an || !buf) return 0;\n    an.getByteTimeDomainData(buf);\n    var sum = 0;\n    for (var i = 0; i < buf.length; i++) {\n      var v = (buf[i] - 128) / 128;\n      sum += v * v;\n    }\n    var rms = Math.sqrt(sum / buf.length);\n    if (rms < 0.003) return 0;\n    return Math.min(1, Math.sqrt(rms) * 2.0);\n  }\n\n  /* ---------------- mixer ---------------- */\n  function crossGains() {\n    var x = state.mixer.cross; // -1 = A, +1 = B, equal-power curve\n    var theta = (x + 1) * Math.PI / 4;\n    return { A: Math.cos(theta), B: Math.sin(theta) };\n  }\n  function effectiveVolume(id) {\n    var g = crossGains();\n    return clamp(state.mixer.master * state.mixer.faders[id] * g[id], 0, 1);\n  }\n  function applyVolumes() {\n    var g = crossGains();\n    ['A', 'B'].forEach(function (id) {\n      var audio = decks[id] && decks[id].audio;\n      if (!audio) return;\n      if (audioGraph && audioGraph.decks[id]) {\n        audio.volume = 1;\n        audioGraph.decks[id].gain.gain.setTargetAtTime(state.mixer.faders[id] * g[id], audioGraph.ctx.currentTime, 0.015);\n      } else {\n        audio.volume = clamp(state.mixer.master * state.mixer.faders[id] * g[id], 0, 1);\n      }\n    });\n    if (audioGraph && audioGraph.masterGain) {\n      audioGraph.masterGain.gain.setTargetAtTime(state.mixer.master, audioGraph.ctx.currentTime, 0.015);\n    }\n    updateMeters();\n  }\n  function updateMeters() {\n    if (audioGraph) {\n      ['A', 'B'].forEach(function (id) {\n        var gd = audioGraph.decks[id];\n        var playing = decks[id] && decks[id].audio && !decks[id].audio.paused;\n        var lvl = playing && gd ? analyserLevel(gd.analyser, gd.buf) : 0;\n        $('level-' + id).style.height = Math.round(lvl * 100) + '%';\n      });\n      var anyPlaying = ['A', 'B'].some(function (id) { return decks[id] && !decks[id].audio.paused; });\n      var m = anyPlaying ? analyserLevel(audioGraph.masterAnalyser, audioGraph.masterBuf) : 0;\n      $('level-M').style.height = Math.round(m * 100) + '%';\n      return;\n    }\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      var v = effectiveVolume(id);\n      var playing = deck && deck.audio && !deck.audio.paused;\n      $('level-' + id).style.height = Math.round((playing ? v : 0) * 100) + '%';\n    });\n    var maxV = Math.max(effectiveVolume('A'), effectiveVolume('B'));\n    var anyPlaying = ['A', 'B'].some(function (id) { return decks[id] && !decks[id].audio.paused; });\n    $('level-M').style.height = Math.round(state.mixer.master * (anyPlaying ? Math.max(0.25, maxV / Math.max(0.001, state.mixer.master)) : 0) * 100) + '%';\n  }\n  function bindMixer() {\n    $('master').addEventListener('input', function () {\n      state.mixer.master = parseFloat(this.value);\n      $('master-val').textContent = Math.round(state.mixer.master * 100);\n      applyVolumes();\n    });\n    ['A', 'B'].forEach(function (id) {\n      $('fader-' + id).addEventListener('input', function () {\n        state.mixer.faders[id] = parseFloat(this.value);\n        $('fader-val-' + id).textContent = Math.round(state.mixer.faders[id] * 100);\n        applyVolumes();\n      });\n    });\n    $('xfader').addEventListener('input', function () {\n      state.mixer.cross = parseFloat(this.value);\n      applyVolumes();\n    });\n    $('xfader').addEventListener('dblclick', function () {\n      this.value = '0';\n      state.mixer.cross = 0;\n      applyVolumes();\n    });\n  }\n\n  /* ---------------- animation loop ---------------- */\n  var lastMeter = 0;\n  function tick() {\n    var now = performance.now();\n    ['A', 'B'].forEach(function (id) {\n      var deck = decks[id];\n      if (!deck) return;\n      var a = deck.audio;\n      if (!a.src) return;\n      var dur = isFinite(a.duration) && a.duration > 0 ? a.duration : 0;\n      $('elapsed-' + id).textContent = fmt(a.currentTime);\n      if (dur > 0) {\n        $('duration-' + id).textContent = fmt(dur);\n        if (!deck.seeking) $('seek-' + id).value = String(Math.round((a.currentTime / dur) * 1000));\n      }\n      if (deck.loop && !a.paused && dur > 0 && a.currentTime >= deck.loop.end - 0.02) {\n        a.currentTime = deck.loop.start;\n        if (deck.pfl && deck.cueAudio) {\n          try { deck.cueAudio.currentTime = deck.loop.start; } catch (e) {}\n        }\n      }\n      if (deck.cueAudio && deck.cueAudio.src) {\n        var cue = deck.cueAudio;\n        var cueRate = a.playbackRate || 1;\n        if (Math.abs((cue.playbackRate || 1) - cueRate) > 0.001) cue.playbackRate = cueRate;\n        if (!cueDirectAllowed()) {\n          if (!cue.paused) { try { cue.pause(); } catch (e) {} }\n        } else if (deck.pfl) {\n          if (!a.paused) {\n            if (cue.paused) {\n              if (now - (deck.lastCuePlay || 0) > 500) {\n                deck.lastCuePlay = now;\n                try { cue.currentTime = a.currentTime; } catch (e) {}\n                var pr = null;\n                try { pr = cue.play(); } catch (e) { pr = null; }\n                if (pr && pr.catch) pr.catch(function () {});\n              }\n            } else if (Math.abs(cue.currentTime - a.currentTime) > 0.12) {\n              try { cue.currentTime = a.currentTime; } catch (e) {}\n            }\n          } else if (!cue.paused) {\n            try { cue.pause(); } catch (e) {}\n          }\n        } else if (!cue.paused) {\n          try { cue.pause(); } catch (e) {}\n        }\n      }\n      renderWave(deck);\n    });\n    if (now - lastMeter > 80) {\n      lastMeter = now;\n      updateMeters();\n    }\n    requestAnimationFrame(tick);\n  }\n\n  /* ---------------- library / search ---------------- */\n  function loadList(key, maxLen) {\n    try {\n      var raw = localStorage.getItem(key);\n      if (!raw) return [];\n      var arr = JSON.parse(raw);\n      if (!Array.isArray(arr)) return [];\n      return arr.filter(function (x) { return x && typeof x.id === 'string' && x.id; }).slice(0, maxLen || 50);\n    } catch (e) { return []; }\n  }\n  function saveList(key, arr) {\n    try { localStorage.setItem(key, JSON.stringify(arr)); } catch (e) {}\n  }\n  function fallbackThumb(id) {\n    return 'https://i.ytimg.com/vi/' + encodeURIComponent(id) + '/mqdefault.jpg';\n  }\n  function thumbSrc(url) {\n    if (!url) return '';\n    if (url.indexOf('yt3.googleusercontent.com') >= 0 || url.indexOf('yt3.ggpht.com') >= 0 || url.indexOf('lh3.googleusercontent.com') >= 0) {\n      return '/api/thumb?u=' + encodeURIComponent(url);\n    }\n    return url;\n  }\n  function normalizeTrack(t) {\n    if (!t) return null;\n    var artist = t.artist || '';\n    var album = t.album || '';\n    var duration = t.duration || '';\n    var sub = t.subtitle || '';\n    if (t.kind === 'song') {\n      artist = t.subtitle || '';\n      album = t.detail || '';\n      duration = t.duration || '';\n    } else if (sub) {\n      if (/^\\d+:\\d{2}$/.test(sub)) {\n        if (!duration) duration = sub;\n      } else if (!album) {\n        album = sub;\n      }\n    }\n    return {\n      id: t.id,\n      title: t.title || '',\n      artist: artist,\n      album: album,\n      duration: duration,\n      thumb: t.thumb || fallbackThumb(t.id)\n    };\n  }\n  function itemToTrack(item) {\n    return normalizeTrack({\n      kind: 'song', id: item.id, title: item.title, subtitle: item.subtitle,\n      detail: item.detail, duration: item.duration, thumb: item.thumb\n    });\n  }\n  function trackMeta(t) {\n    var parts = [];\n    if (t.artist) parts.push(t.artist);\n    if (t.album) parts.push(t.album);\n    if (t.duration) parts.push(t.duration);\n    return parts.join(' • ');\n  }\n  function relativeTime(ts) {\n    if (!ts) return '';\n    var diff = Date.now() - ts;\n    var m = Math.floor(diff / 60000);\n    if (m < 1) return 'agora';\n    if (m < 60) return 'há ' + m + ' min';\n    var h = Math.floor(m / 60);\n    if (h < 24) return 'há ' + h + ' h';\n    var d = Math.floor(h / 24);\n    if (d === 1) return 'ontem';\n    if (d < 7) return 'há ' + d + ' dias';\n    try { return new Date(ts).toLocaleDateString('pt-BR', { day: '2-digit', month: 'short' }); }\n    catch (e) { return ''; }\n  }\n  function isFavorite(id) {\n    for (var i = 0; i < state.favorites.length; i++) {\n      if (state.favorites[i].id === id) return true;\n    }\n    return false;\n  }\n  function addToHistory(track) {\n    var t = normalizeTrack(track);\n    if (!t) return;\n    var entry = Object.assign({}, t, { playedAt: Date.now() });\n    state.recent = state.recent.filter(function (x) { return x.id !== t.id; });\n    state.recent.unshift(entry);\n    if (state.recent.length > 50) state.recent.length = 50;\n    saveList(HISTORY_KEY, state.recent);\n    if (state.libraryTab === 'recent' && !state.browse && !state.query) renderLocal();\n  }\n  function syncFavoriteUI(id) {\n    var on = isFavorite(id);\n    var btns = document.querySelectorAll('.fav-btn');\n    for (var i = 0; i < btns.length; i++) {\n      if (btns[i].getAttribute('data-id') === id) {\n        btns[i].textContent = on ? '★' : '☆';\n        btns[i].classList.toggle('on', on);\n      }\n    }\n  }\n  function toggleFavorite(rawTrack) {\n    var t = normalizeTrack(rawTrack);\n    if (!t) return;\n    var on = !isFavorite(t.id);\n    if (on) {\n      state.favorites = state.favorites.filter(function (x) { return x.id !== t.id; });\n      state.favorites.unshift(Object.assign({}, t, { favAt: Date.now() }));\n    } else {\n      state.favorites = state.favorites.filter(function (x) { return x.id !== t.id; });\n    }\n    saveList(FAV_KEY, state.favorites);\n    syncFavoriteUI(t.id);\n    updateDeckFav('A');\n    updateDeckFav('B');\n    if (state.libraryTab === 'favorites' && !state.browse) renderLocal();\n    setStatus(on ? 'Favoritado: \"' + t.title + '\".' : 'Removido dos favoritos: \"' + t.title + '\".');\n  }\n  function updateDeckFav(id) {\n    var deck = decks[id];\n    var el = $('fav-' + id);\n    if (!deck || !el) return;\n    var has = !!(deck.track && isFavorite(deck.track.id));\n    el.textContent = has ? '★' : '☆';\n    el.classList.toggle('on', has);\n    el.disabled = !deck.track;\n  }\n  function bindDeckFavs() {\n    ['A', 'B'].forEach(function (id) {\n      $('fav-' + id).addEventListener('click', function () {\n        if (decks[id] && decks[id].track) toggleFavorite(decks[id].track);\n      });\n    });\n    updateDeckFav('A');\n    updateDeckFav('B');\n  }\n  function isLocalTab() {\n    return state.libraryTab === 'recent' || state.libraryTab === 'favorites';\n  }\n  function showEmpty(msg) {\n    var host = $('results');\n    host.className = '';\n    host.innerHTML = '';\n    var li = document.createElement('li');\n    li.className = 'lib-empty';\n    li.textContent = msg;\n    host.appendChild(li);\n  }\n  function hideBrowseHead() {\n    var h = $('browse-head');\n    h.className = 'browse-head hidden';\n    h.innerHTML = '';\n  }\n  function makeFavButton(track) {\n    var t = normalizeTrack(track);\n    var on = isFavorite(t.id);\n    var b = document.createElement('button');\n    b.type = 'button';\n    b.className = 'fav-btn' + (on ? ' on' : '');\n    b.textContent = on ? '★' : '☆';\n    b.title = on ? 'Remover dos favoritos' : 'Favoritar';\n    b.setAttribute('data-id', t.id);\n    b.addEventListener('click', function (ev) {\n      ev.stopPropagation();\n      toggleFavorite(t);\n    });\n    return b;\n  }\n  function makeLoadButtons(track) {\n    var load = document.createElement('div');\n    load.className = 'r-load';\n    load.appendChild(makeFavButton(track));\n    ['A', 'B'].forEach(function (deckId) {\n      var b = document.createElement('button');\n      b.type = 'button';\n      b.className = 'load-btn ' + deckId.toLowerCase();\n      b.textContent = deckId;\n      b.title = 'Carregar no deck ' + deckId + ' (sem tocar)';\n      b.addEventListener('click', function (ev) {\n        ev.stopPropagation();\n        loadTrack(deckId, normalizeTrack(track), false, false);\n      });\n      load.appendChild(b);\n    });\n    return load;\n  }\n  function songRow(rawTrack, opts) {\n    opts = opts || {};\n    var t = normalizeTrack(rawTrack);\n    var li = document.createElement('li');\n    li.className = 'result kind-song' + (opts.index ? ' has-index' : '');\n    li.setAttribute('data-id', t.id);\n    li.setAttribute('data-kind', 'song');\n    li.title = 'Duplo clique: carregar no deck ativo';\n    if (opts.index) {\n      var idx = document.createElement('span');\n      idx.className = 'r-index';\n      idx.textContent = String(opts.index);\n      li.appendChild(idx);\n    }\n\n    var img = document.createElement('img');\n    img.src = thumbSrc(t.thumb) || fallbackThumb(t.id);\n    img.alt = '';\n    img.loading = 'lazy';\n    img.onerror = function () {\n      if (img.src.indexOf('i.ytimg.com') < 0) { img.src = fallbackThumb(t.id); return; }\n      img.onerror = function () { img.src = PLACEHOLDER_IMG; };\n      img.src = PLACEHOLDER_IMG;\n    };\n\n    var meta = document.createElement('div');\n    meta.className = 'meta';\n    var title = document.createElement('div');\n    title.className = 'r-title';\n    title.textContent = t.title;\n    var sub = document.createElement('div');\n    sub.className = 'r-sub';\n    var subText = trackMeta(t);\n    if (opts.playedAt) {\n      subText = relativeTime(opts.playedAt) + (subText ? ' • ' + subText : '');\n    }\n    sub.textContent = subText;\n    meta.appendChild(title);\n    meta.appendChild(sub);\n\n    li.appendChild(img);\n    li.appendChild(meta);\n    li.appendChild(makeLoadButtons(t));\n    li.addEventListener('dblclick', function () { loadTrack(state.activeDeck, t, false, false); });\n    return li;\n  }\n  function badgeLabel(item) {\n    if (item.kind === 'artist') return 'ARTISTA';\n    if (item.kind === 'playlist') return 'PLAYLIST';\n    return (item.subtype || 'ÁLBUM').toUpperCase();\n  }\n  function collectionCard(item) {\n    var li = document.createElement('li');\n    li.className = 'result card clickable kind-' + item.kind;\n    li.setAttribute('data-id', item.id);\n    li.setAttribute('data-kind', item.kind);\n    li.title = item.kind === 'artist' ? 'Abrir artista' : (item.kind === 'album' ? 'Abrir álbum' : 'Abrir playlist');\n\n    var img = document.createElement('img');\n    img.src = thumbSrc(item.thumb) || fallbackThumb(item.id);\n    img.alt = '';\n    img.loading = 'lazy';\n    img.onerror = function () {\n      if (img.src.indexOf('i.ytimg.com') < 0) {\n        img.onerror = function () { this.onerror = null; this.src = PLACEHOLDER_IMG; };\n        img.src = 'https://i.ytimg.com/vi/' + encodeURIComponent(item.id) + '/mqdefault.jpg';\n      } else {\n        this.onerror = null;\n        this.src = PLACEHOLDER_IMG;\n      }\n    };\n\n    var body = document.createElement('div');\n    body.className = 'card-body';\n    var title = document.createElement('div');\n    title.className = 'r-title';\n    title.textContent = item.title;\n    var sub = document.createElement('div');\n    sub.className = 'r-sub';\n    sub.textContent = item.subtitle || '';\n    var badge = document.createElement('span');\n    badge.className = 'r-badge ' + (item.subtype || '').toLowerCase();\n    badge.textContent = badgeLabel(item);\n    body.appendChild(title);\n    body.appendChild(sub);\n    body.appendChild(badge);\n\n    li.appendChild(img);\n    li.appendChild(body);\n    li.addEventListener('click', function () { openBrowse(item); });\n    return li;\n  }\n  function renderSearchItems(items) {\n    state.results = items;\n    var list = $('results');\n    list.innerHTML = '';\n    list.scrollTop = 0;\n    if (!items.length) {\n      showEmpty('Nenhum resultado encontrado.');\n      $('result-count').textContent = '0 itens';\n      updateCachePill();\n      return;\n    }\n    var songTracks = [];\n    var collectionCount = 0;\n    items.forEach(function (item) {\n      if (item.kind === 'song') {\n        var t = itemToTrack(item);\n        songTracks.push(t);\n      } else {\n        collectionCount += 1;\n      }\n    });\n    var isCollection = collectionCount > 0 && songTracks.length === 0;\n    list.className = isCollection ? 'grid' : '';\n    items.forEach(function (item) {\n      if (item.kind === 'song') {\n        list.appendChild(songRow(itemToTrack(item)));\n      } else {\n        list.appendChild(collectionCard(item));\n      }\n    });\n    $('result-count').textContent = items.length + (items.length === 1 ? ' item' : ' itens');\n    updateCachePill();\n    if (songTracks.length) prefetchResults(songTracks);\n  }\n  function applyItemsForTab(tab, items) {\n    var out = items;\n    if (tab === 'eps') {\n      out = items.filter(function (it) {\n        return (it.subtype || '').toLowerCase() === 'ep';\n      });\n    }\n    renderSearchItems(out);\n  }\n  function fetchTabSearch(tab, q) {\n    var filter = TAB_FILTER[tab];\n    var apiQ = tab === 'eps' && !/\\bep$/i.test(q) ? q + ' ep' : q;\n    var key = (tab === 'eps' ? 'eps' : filter) + '|' + q.toLowerCase();\n    if (state.searchCache[key]) {\n      applyItemsForTab(tab, state.searchCache[key]);\n      return;\n    }\n    $('results').className = '';\n    $('results').innerHTML = '';\n    $('result-count').textContent = 'buscando…';\n    setStatus('Buscando ' + TAB_PLACEHOLDER[tab].replace('Buscar ', '').replace('…', '') + ' para \"' + q + '\"…');\n    fetch('/api/library/' + filter + '/' + encodeURIComponent(apiQ)).then(function (res) {\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (items) {\n      if (!Array.isArray(items)) items = [];\n      state.searchCache[key] = items;\n      if (state.libraryTab !== tab || state.query !== q) return;\n      applyItemsForTab(tab, items);\n      var count = document.querySelectorAll('#results .result').length;\n      var noun = tab === 'songs' ? ' — escolha A ou B para carregar.' : ' — clique para abrir.';\n      setStatus(count ? count + ' itens em ' + TAB_PLACEHOLDER[tab].replace('Buscar ', '').replace('…', '') + noun : 'Nenhum resultado para \"' + q + '\".');\n    }).catch(function (err) {\n      if (state.libraryTab !== tab || state.query !== q) return;\n      $('result-count').textContent = '0 itens';\n      showEmpty('Falha na busca: ' + err.message);\n      setStatus('Falha na busca: ' + err.message);\n    });\n  }\n  var KIND_LABEL = { artist: 'ARTISTA', album: 'ÁLBUM', playlist: 'PLAYLIST' };\n  function showBrowseHeader(item, page) {\n    var h = $('browse-head');\n    var kind = page ? page.kind : item.kind;\n    h.className = 'browse-head kind-' + kind;\n    h.innerHTML = '';\n    var thumb = page ? page.thumb : (item.thumb || '');\n    if (thumb) {\n      var bg = document.createElement('img');\n      bg.className = 'browse-bg-img';\n      bg.src = thumbSrc(thumb);\n      bg.alt = '';\n      bg.onerror = function () { this.style.display = 'none'; };\n      h.appendChild(bg);\n    }\n    var top = document.createElement('div');\n    top.className = 'browse-top';\n    var back = document.createElement('button');\n    back.type = 'button';\n    back.className = 'back-btn';\n    back.textContent = '←';\n    back.title = 'Voltar';\n    back.addEventListener('click', closeBrowse);\n    var kindPill = document.createElement('span');\n    kindPill.className = 'browse-kind';\n    kindPill.textContent = KIND_LABEL[kind] || String(kind || '').toUpperCase();\n    top.appendChild(back);\n    top.appendChild(kindPill);\n    h.appendChild(top);\n\n    var main = document.createElement('div');\n    main.className = 'browse-main';\n    var img = document.createElement('img');\n    img.src = thumbSrc(thumb) || PLACEHOLDER_IMG;\n    img.alt = '';\n    img.onerror = function () { this.onerror = null; this.src = PLACEHOLDER_IMG; };\n    var meta = document.createElement('div');\n    meta.className = 'browse-meta';\n    var title = document.createElement('div');\n    title.className = 'browse-title';\n    title.textContent = page ? (page.title || item.title || '') : (item.title || '');\n    meta.appendChild(title);\n    var subText = page ? (page.subtitle || '') : (item.subtitle || '');\n    if (subText) {\n      var sub = document.createElement('div');\n      sub.className = 'browse-sub';\n      sub.textContent = subText;\n      meta.appendChild(sub);\n    }\n    if (page) {\n      var chips = [];\n      var sections = regionSafeSections(page);\n      if (sections.length) {\n        sections.slice(0, 4).forEach(function (sec) {\n          var n = (sec.items || []).length;\n          if (n > 0) chips.push((sec.title || 'Faixas') + ' · ' + n);\n        });\n      } else if ((page.tracks || []).length) {\n        var tn = page.tracks.length;\n        chips.push(tn + (tn === 1 ? ' faixa' : ' faixas'));\n      }\n      if (chips.length) {\n        var chipWrap = document.createElement('div');\n        chipWrap.className = 'browse-chips';\n        chips.forEach(function (txt) {\n          var c = document.createElement('span');\n          c.className = 'browse-chip';\n          c.textContent = txt;\n          chipWrap.appendChild(c);\n        });\n        meta.appendChild(chipWrap);\n      }\n    }\n    main.appendChild(img);\n    main.appendChild(meta);\n    h.appendChild(main);\n\n    if (page && page.description) {\n      var desc = document.createElement('div');\n      desc.className = 'browse-desc clamped';\n      desc.textContent = page.description;\n      h.appendChild(desc);\n      if (page.description.length > 220) {\n        var tg = document.createElement('button');\n        tg.type = 'button';\n        tg.className = 'browse-desc-toggle';\n        tg.textContent = 'ler mais';\n        tg.addEventListener('click', function () {\n          var clamped = desc.classList.toggle('clamped');\n          tg.textContent = clamped ? 'ler mais' : 'ler menos';\n        });\n        h.appendChild(tg);\n      }\n    }\n  }\n  function regionSafeSections(page) {\n    var out = [];\n    ((page && page.sections) || []).forEach(function (sec) {\n      if (sec && sec.items && sec.items.length) out.push(sec);\n    });\n    return out;\n  }\n  function buildBrowseSection(sec, si) {\n    var items = sec.items || [];\n    var limit = sec.kind === 'songs' ? 10 : 12;\n    var expanded = !!state.sectionExpanded[si];\n    var shown = expanded ? items.length : Math.min(limit, items.length);\n    var li = document.createElement('li');\n    li.className = 'browse-section';\n    var head = document.createElement('div');\n    head.className = 'sec-head';\n    var tw = document.createElement('div');\n    tw.className = 'sec-title-wrap';\n    var title = document.createElement('span');\n    title.className = 'sec-title';\n    title.textContent = sec.title || 'Faixas';\n    var count = document.createElement('span');\n    count.className = 'sec-count';\n    count.textContent = String(items.length);\n    tw.appendChild(title);\n    tw.appendChild(count);\n    head.appendChild(tw);\n    if (items.length > limit) {\n      var toggle = document.createElement('button');\n      toggle.type = 'button';\n      toggle.className = 'sec-toggle';\n      toggle.textContent = expanded ? 'Ver menos' : 'Ver todas (' + items.length + ')';\n      toggle.addEventListener('click', function () {\n        state.sectionExpanded[si] = !expanded;\n        var fresh = buildBrowseSection(sec, si);\n        if (li.parentNode) li.parentNode.replaceChild(fresh, li);\n      });\n      head.appendChild(toggle);\n    }\n    li.appendChild(head);\n    if (sec.kind === 'songs') {\n      var ul = document.createElement('ul');\n      ul.className = 'section-list';\n      for (var i = 0; i < shown; i++) {\n        var t = normalizeTrack(items[i]);\n        ul.appendChild(songRow(t, { index: i + 1 }));\n      }\n      li.appendChild(ul);\n    } else {\n      var grid = document.createElement('div');\n      grid.className = 'section-grid';\n      for (var j = 0; j < shown; j++) {\n        grid.appendChild(collectionCard(items[j]));\n      }\n      li.appendChild(grid);\n    }\n    return li;\n  }\n  function renderBrowse(page) {\n    showBrowseHeader({ kind: page.kind, title: page.title, subtitle: page.subtitle, thumb: page.thumb }, page);\n    var list = $('results');\n    list.innerHTML = '';\n    list.className = '';\n    list.scrollTop = 0;\n    state.sectionExpanded = {};\n    var sections = regionSafeSections(page);\n    if (sections.length) {\n      var prefetchTracks = [];\n      var totalItems = 0;\n      sections.forEach(function (sec, si) {\n        totalItems += (sec.items || []).length;\n        if (si === 0 && sec.kind === 'songs') {\n          var n = Math.min(PREFETCH_LIMIT, (sec.items || []).length);\n          for (var p = 0; p < n; p++) prefetchTracks.push(normalizeTrack(sec.items[p]));\n        }\n        list.appendChild(buildBrowseSection(sec, si));\n      });\n      $('result-count').textContent = sections.length + (sections.length === 1 ? ' seção' : ' seções');\n      updateCachePill();\n      if (prefetchTracks.length) prefetchResults(prefetchTracks);\n      setStatus((page.title || '') + ' — ' + sections.length + ' seções, ' + totalItems + ' itens.');\n      return;\n    }\n    var tracks = page.tracks || [];\n    if (!tracks.length) {\n      showEmpty('Nenhuma faixa encontrada.');\n      $('result-count').textContent = '0 faixas';\n      updateCachePill();\n      return;\n    }\n    var normalized = [];\n    tracks.forEach(function (t, idx) {\n      var nt = normalizeTrack(t);\n      normalized.push(nt);\n      list.appendChild(songRow(nt, { index: idx + 1 }));\n    });\n    $('result-count').textContent = tracks.length + (tracks.length === 1 ? ' faixa' : ' faixas');\n    updateCachePill();\n    prefetchResults(normalized.slice(0, PREFETCH_LIMIT));\n    setStatus(page.title + ' — ' + tracks.length + ' faixas.');\n  }\n  function openBrowse(item, opts) {\n    opts = opts || {};\n    if (state.browse && state.browse.page) state.browseStack.push(state.browse);\n    state.sectionExpanded = {};\n    state.browse = { loading: true, kind: item.kind, id: item.id, item: item };\n    showBrowseHeader(item, null);\n    showEmpty(item.kind === 'artist' ? 'Abrindo artista…' : (item.kind === 'album' ? 'Abrindo álbum…' : 'Abrindo playlist…'));\n    $('result-count').textContent = '…';\n    setStatus('Abrindo \"' + item.title + '\"…');\n    fetch('/api/browse/' + item.kind + '/' + encodeURIComponent(item.id)).then(function (res) {\n      if (!res.ok) throw new Error('HTTP ' + res.status);\n      return res.json();\n    }).then(function (page) {\n      if (!state.browse || state.browse.id !== item.id || state.browse.kind !== item.kind) return;\n      state.browse = { loading: false, kind: page.kind, id: page.id, item: item, page: page };\n      renderBrowse(page);\n    }).catch(function (err) {\n      if (!state.browse || state.browse.id !== item.id || state.browse.kind !== item.kind) return;\n      $('result-count').textContent = '0 faixas';\n      showEmpty('Falha ao abrir: ' + err.message);\n      setStatus('Falha ao abrir \"' + item.title + '\": ' + err.message);\n    });\n  }\n  function closeBrowse() {\n    if (state.browseStack.length) {\n      var prev = state.browseStack.pop();\n      if (prev && prev.page) {\n        state.browse = prev;\n        state.sectionExpanded = {};\n        renderBrowse(prev.page);\n        return;\n      }\n    }\n    state.browse = null;\n    state.browseStack = [];\n    state.sectionExpanded = {};\n    hideBrowseHead();\n    if (isLocalTab()) { renderLocal(); return; }\n    if (state.query) { fetchTabSearch(state.libraryTab, state.query); return; }\n    $('results').innerHTML = '';\n    $('result-count').textContent = '0 faixas';\n    showEmpty('Digite uma busca para encontrar ' + TAB_PLACEHOLDER[state.libraryTab].replace('Buscar ', '').replace('…', '') + '.');\n  }\n  function renderLocal() {\n    hideBrowseHead();\n    $('results').className = '';\n    var tab = state.libraryTab;\n    var list = tab === 'recent' ? state.recent : state.favorites;\n    var q = (state.query || '').trim().toLowerCase();\n    if (q) {\n      list = list.filter(function (t) {\n        return ((t.title || '') + ' ' + (t.artist || '') + ' ' + (t.album || '')).toLowerCase().indexOf(q) >= 0;\n      });\n    }\n    state.results = list;\n    var host = $('results');\n    host.innerHTML = '';\n    host.scrollTop = 0;\n    if (!list.length) {\n      $('result-count').textContent = '0 faixas';\n      showEmpty(tab === 'recent'\n        ? (q ? 'Nada encontrado nos recentes.' : 'Nenhuma música tocada ainda. Carregue uma faixa em A ou B.')\n        : (q ? 'Nada encontrado nos favoritos.' : 'Nenhum favorito ainda. Toque na estrela de uma faixa ou de uma música no deck.'));\n      updateCachePill();\n      return;\n    }\n    list.forEach(function (t) {\n      host.appendChild(songRow(t, tab === 'recent' ? { playedAt: t.playedAt } : {}));\n    });\n    $('result-count').textContent = list.length + (list.length === 1 ? ' faixa' : ' faixas');\n    updateCachePill();\n    prefetchResults(list.slice(0, PREFETCH_LIMIT));\n  }\n  function setTab(tab) {\n    var wasLocal = isLocalTab();\n    state.libraryTab = tab;\n    state.browse = null;\n    state.browseStack = [];\n    state.sectionExpanded = {};\n    hideBrowseHead();\n    if (!wasLocal && (tab === 'recent' || tab === 'favorites')) {\n      $('q').value = '';\n    }\n    var tabs = document.querySelectorAll('.lib-tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].classList.toggle('active', tabs[i].getAttribute('data-tab') === tab);\n    }\n    $('q').placeholder = TAB_PLACEHOLDER[tab];\n    var hint = $('library-hint');\n    if (tab === 'recent') hint.innerHTML = 'Ordenadas pela última vez que carregaram no gUn. Duplo clique carrega no deck ativo sem tocar.';\n    else if (tab === 'favorites') hint.innerHTML = 'Estrelas salvas neste navegador. Clique na estrela para remover.';\n    else hint.innerHTML = 'Clique em <b>A</b> ou <b>B</b> para carregar a faixa no deck (o play não inicia sozinho). O ponto verde marca faixas já resolvidas no cache.';\n    var q = $('q').value.trim();\n    if (tab === 'recent' || tab === 'favorites') {\n      state.query = q;\n      renderLocal();\n      return;\n    }\n    state.query = q;\n    if (q) {\n      fetchTabSearch(tab, q);\n    } else {\n      $('results').innerHTML = '';\n      $('result-count').textContent = '0 faixas';\n      showEmpty('Digite uma busca para encontrar ' + TAB_PLACEHOLDER[tab].replace('Buscar ', '').replace('…', '') + '.');\n      updateCachePill();\n    }\n  }\n  function doSearch(q) {\n    q = (q || '').trim();\n    if (!q) {\n      state.query = '';\n      if (isLocalTab()) renderLocal();\n      else {\n        $('results').innerHTML = '';\n        $('result-count').textContent = '0 faixas';\n        showEmpty('Digite uma busca para encontrar ' + TAB_PLACEHOLDER[state.libraryTab].replace('Buscar ', '').replace('…', '') + '.');\n      }\n      return;\n    }\n    state.query = q;\n    state.browse = null;\n    state.browseStack = [];\n    state.sectionExpanded = {};\n    hideBrowseHead();\n    if (isLocalTab()) { renderLocal(); return; }\n    fetchTabSearch(state.libraryTab, q);\n  }\n  function bindLibrary() {\n    var tabs = document.querySelectorAll('.lib-tab');\n    for (var i = 0; i < tabs.length; i++) {\n      tabs[i].addEventListener('click', function (ev) {\n        setTab(ev.currentTarget.getAttribute('data-tab'));\n      });\n    }\n    $('search-form').addEventListener('submit', function (ev) {\n      ev.preventDefault();\n      doSearch($('q').value);\n    });\n    $('q').addEventListener('input', function () {\n      if (isLocalTab()) {\n        state.query = this.value;\n        renderLocal();\n      }\n    });\n  }\n\n  function bindLatency() {\n    var modal = $('latency-modal');\n    if (!modal) return;\n    function openModal() { modal.classList.remove('hidden'); lat.render(); }\n    function closeModal() { modal.classList.add('hidden'); }\n    $('latency-btn').addEventListener('click', openModal);\n    $('lat-close').addEventListener('click', closeModal);\n    modal.addEventListener('click', function (ev) { if (ev.target === modal) closeModal(); });\n    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') closeModal(); });\n    $('lat-export').addEventListener('click', function () {\n      var json = JSON.stringify(lat.report(), null, 2);\n      var blob = new Blob([json], { type: 'application/json' });\n      var url = URL.createObjectURL(blob);\n      var a = document.createElement('a');\n      a.href = url;\n      a.download = 'gun-latency-' + new Date().toISOString().replace(/[:.]/g, '-') + '.json';\n      document.body.appendChild(a);\n      a.click();\n      setTimeout(function () { URL.revokeObjectURL(url); a.remove(); }, 1000);\n      $('lat-status').textContent = 'Relatório JSON exportado (' + json.length + ' bytes).';\n    });\n    $('lat-clear').addEventListener('click', function () {\n      lat.clear();\n      $('lat-status').textContent = 'Registros de latência limpos.';\n    });\n    $('lat-bench').addEventListener('click', function () {\n      var btn = this;\n      if (lat.isBenchRunning()) return;\n      btn.disabled = true;\n      $('lat-status').textContent = 'Iniciando benchmark…';\n      lat.benchmark().catch(function (err) {\n        $('lat-status').textContent = 'Benchmark falhou: ' + (err && err.message ? err.message : err);\n      }).then(function () { btn.disabled = false; });\n    });\n  }\n\n  /* ---------------- boot ---------------- */\n  loadCache();\n  try { state.visitor = localStorage.getItem(VISITOR_KEY) || ''; } catch (e) { state.visitor = ''; }\n  loadEq();\n  loadOutputPrefs();\n  state.recent = loadList(HISTORY_KEY, 50);\n  state.favorites = loadList(FAV_KEY, 100);\n  makeDeck('A');\n  makeDeck('B');\n  ensureAudioGraph();\n  buildEqUI();\n  bindEq();\n  bindMixer();\n  bindOutput();\n  updateCueLevelUI();\n  applySplitRouting();\n  refreshOutputDevices(false);\n  bindDeckFavs();\n  bindLibrary();\n  bindLatency();\n  bindRoutingHelp();\n  applyVolumes();\n  updateCachePill();\n  setTab('songs');\n\n  document.addEventListener('keydown', function (ev) {\n    var tag = ev.target && ev.target.tagName;\n    if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return;\n    if (ev.code === 'Space') {\n      ev.preventDefault();\n      togglePlay(decks[state.activeDeck]);\n      return;\n    }\n    var k = ev.key.toLowerCase();\n    if (k === 'a') { setActiveDeck('A'); return; }\n    if (k === 'b') { setActiveDeck('B'); return; }\n    if (k === 'c') { cueAction(decks[state.activeDeck], ev); return; }\n    if (k === 'p') {\n      var pdeck = decks[state.activeDeck];\n      if (pdeck) setPfl(pdeck, !pdeck.pfl);\n      return;\n    }\n    if (/^[1-8]$/.test(k)) {\n      var deck = decks[state.activeDeck];\n      var idx = parseInt(k, 10) - 1;\n      if (deck.bank === 'cue') triggerCue(deck, idx, ev.shiftKey);\n      else toggleLoop(deck, LOOP_LENGTHS[idx]);\n    }\n  });\n\n  document.addEventListener('pointerdown', resumeAudio, true);\n  document.addEventListener('keydown', resumeAudio, true);\n  window.addEventListener('resize', function () {\n    renderWave(decks.A, true);\n    renderWave(decks.B, true);\n  });\n\n  window.gunState = state;\n  window.gunDecks = decks;\n  window.gunAudio = {\n    graph: function () { return audioGraph; },\n    cueGraph: function () { return cueGraph; },\n    resume: resumeAudio,\n    applyOutputRouting: applyOutputRouting,\n    refreshOutputDevices: refreshOutputDevices,\n    autoCalibratePfl: autoCalibratePfl,\n    playCueTest: playCueTest\n  };\n  window.gunLatency = {\n    report: function () { return lat.report(); },\n    benchmark: function (opts) { return lat.benchmark(opts); },\n    clear: function () { lat.clear(); },\n    render: function () { lat.render(); },\n    records: function () { return lat.records; },\n    fmtMs: lat.fmtMs,\n    resourcesFor: lat.resourcesFor\n  };\n  requestAnimationFrame(tick);\n})();\n</script>\n</body>\n</html>\n"))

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
        (let out
          (Std.Process.output (Std.Process.command "printenv" (~args [name]))))
        (if (Std.Process.is_success (.status out))
          (Std.String.trim (Std.Bytes.to_utf8_lossy (.stdout out)))
          "")))

    (fn cookies_path
      (doc "Path to the optional Netscape cookies file: GUN_COOKIES env var or ~/.config/gun/cookies.txt.")
      () (returns String)
      (do
        (let home (env_value "HOME"))
        (let configured (env_value "GUN_COOKIES"))
        (let default_path
          (if (== home "") "" (++ home "/.config/gun/cookies.txt")))
        (let candidate (if (!= configured "") configured default_path))
        (if (&& (!= candidate "") (Std.Files.Read.Service.exists candidate))
          candidate
          "")))

    (fn cookies_from_browser
      (doc "Optional yt-dlp browser cookie source, e.g. GUN_COOKIES_FROM_BROWSER=chrome:Default.")
      () (returns String)
      (env_value "GUN_COOKIES_FROM_BROWSER"))

    (fn cookie_header
      (doc "Netscape cookies file converted into an HTTP Cookie header for youtube.com and google.com.")
      () (returns String)
      (do
        (let path (cookies_path))
        (if (== path "") ""
          (do
            (let read
              (Std.Process.output (Std.Process.command "cat" (~args [path]))))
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
                          (if (&& (!= name "")
                                (|| (Std.String.ends_with domain (~suffix "youtube.com"))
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
        (if done (Resolved .url url .visitor visitor .source source .cookies has_cookies) (error (:audio last_err)))))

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
        (let (mut args)
          ["-f" "bestaudio/best" "-g" "--no-playlist" "--no-warnings" (watch_url id)])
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
                  (Std.Process.output
                    (Std.Process.command "cp" (~args [cookie_path temp_path]))))
                ())
              ())
            (let out
              (Std.Process.output
                (Std.Process.command
                  "yt-dlp"
                  (~args args))))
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
