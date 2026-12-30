import Testing
import TirCore

@Test func convertsJapaneseAroundIdentifiers() {
    let engine = Engine()
    for (raw, expected) in [
        ("ashitahaHTTPwoyomu", "明日はHTTPを読む"),
        ("SwiftUIdekaku", "SwiftUIで書く"),
        ("README.mdwoyomu", "README.mdを読む"),
        ("TASK_IDwoyomu", "TASK_IDを読む"),
        ("main.swiftwoyomu", "main.swiftを読む"),
        ("main.swiftwo", "main.swiftを"),
        ("main.swiftwoyomu,", "main.swiftを読む、"),
        ("main.gohakaku", "main.goは書く"),
        ("src/main.gohakaku", "src/main.goは書く"),
        ("lib/app.rbwoyomu", "lib/app.rbを読む"),
        ("lib/SwiftModule.swiftmodulewoyomu", "lib/SwiftModule.swiftmoduleを読む"),
        ("lib/SwiftModule.swiftdocwoyomu", "lib/SwiftModule.swiftdocを読む"),
        ("lib/SwiftModule.swiftinterfacewoyomu", "lib/SwiftModule.swiftinterfaceを読む"),
        ("main.jsonnetでkaku", "main.jsonnetで書く"),
        ("main.jsonlをyomu", "main.jsonlを読む"),
        ("main.tsxwoyomu", "main.tsxを読む"),
        ("main.jsxwoyomu", "main.jsxを読む"),
        ("Gemfile.lockwoyomu", "Gemfile.lockを読む"),
        ("bin/setup.shwoyomu", "bin/setup.shを読む"),
        ("db/schema.sqlwoyomu", "db/schema.sqlを読む"),
        ("settings.xmlwoyomu", "settings.xmlを読む"),
        ("Cargo.tomlwoyomu", "Cargo.tomlを読む"),
        ("data.tsvwoyomu", "data.tsvを読む"),
        ("app.configwoyomu", "app.configを読む"),
        ("./src/main.swiftdekaku", "./src/main.swiftで書く"),
        ("task_idwoyomu", "task_idを読む"),
        ("my_frameworkwoyomu", "my_frameworkを読む"),
        ("ashitahako-dowoyomu", "明日はコードを読む"),
        ("ashitaha,ko-dowoyomu.", "明日は、コードを読む。"),
    ] {
        let candidates = engine.candidates(raw, limit: 128)
        #expect(candidates.first?.text == expected)
        #expect(candidates.contains { $0.text == raw })
        #expect(candidates.allSatisfy { $0.segments.map(\.raw).joined() == raw })
    }
}

@Test func keepsStandaloneIdentifiersLiteral() {
    let engine = Engine()
    for raw in [
        "myTaskID", "TASK_ID", "README.md", "main.swift", "lib/app.rb", "task_id", "net_worker",
        "https://example.com/main.swiftwoyomu", "www.example.com/main.swiftwoyomu",
        "lib/foo.swiftmodule", "lib/SwiftModule.swiftmodule", "main.swiftmodule", "main.jsonnet",
        "user@example.com.swiftwoyomu", "~/GitHub/README.md",
        "Gemfile.lock", "bin/setup.sh", "data.tsv", "https://example.com/app.configwoyomu",
        "www.example.com/Gemfile.lockwoyomu", "user@example.com.xmlwoyomu",
    ] {
        #expect(engine.candidates(raw).first?.text == raw)
    }
}

@Test(arguments: [false, true], [false, true])
func keepsFunctionCallsLiteral(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    つかう\t0\t0\t100\t使う
    """, userWords: "githubactions\t登録語\nmy_term\t登録語\nUser-ID\t登録語\nREADME.md\t登録語\n")
    #expect(engine.candidates("githubactions").first?.text == "登録語")
    for raw in ["hello()", "hello(key)", "app.status(key)", "AWSwotsukau.yomu()", "githubactionswotsukau()",
                "my_termwoyomu()", "User-IDwoyomu(x)", "README.mdwoyomu(x)",
                "User-ID(x)", "read-me(a)", "user_id(123)", "get2(key)", "next.js()", "fetchData(key)",
                #"print("hello")"#, #"print(")x(")"#, #"print("a\"b")"#, "source.get(2).toString()", "x.map(f).join()"] {
        let candidates = engine.candidates(raw)
        #expect(candidates.first?.text == raw, Comment(rawValue: raw))
        #expect(candidates.first?.segments.map(\.raw) == [raw], Comment(rawValue: raw))
        for live in [false, true] {
            var session = Composition(engine: engine, live: live, autoCommit: true, eagerPreviewCandidates: eager)
            var committed = ""
            for key in raw {
                committed += session.handle(.text(String(key))) ?? ""
                if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
            }
            #expect(committed + session.marked == raw, Comment(rawValue: raw))
            var entered = session
            #expect(committed + (entered.handle(.enter) ?? "") == raw, Comment(rawValue: raw))
            #expect(committed + (session.handle(.space) ?? "") == raw + " ", Comment(rawValue: raw))
        }
    }
}

@Test func convertsJapaneseAroundParentheses() throws {
    let engine = try previewEngine("""
    かお\t0\t0\t100\t顔
    かっこ\t0\t0\t100\tカッコ
    こんにちは\t0\t0\t100\tこんにちは
    ほん\t0\t0\t100\t本
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    よんだ\t0\t0\t100\t読んだ
    あした\t0\t0\t100\t明日
    わたし\t0\t0\t100\t私
    は\t0\t0\t100\tは
    といった\t0\t0\t100\tといった
    """, userWords: "my_term\t登録語\nUser-ID\t登録語\nREADME.md\t登録語\n")
    for (raw, expected) in [("kao(kakko)", "顔(カッコ)"), ("konnichiha(hello)", "こんにちは(Hello)"),
                            (#"konnichiha("hello")"#, #"こんにちは("Hello")"#),
                            (#"kao("(kakko)")"#, #"顔("(カッコ)")"#),
                            ("kao((ashita))", "顔((明日))"),
                            (#"watashiha("hello")toitta"#, #"私は("Hello")といった"#),
                            (#"honwoyonda("hello")"#, #"本を読んだ("Hello")"#),
                            ("my_termwoyomu(ashita)", "登録語を読む(明日)"),
                            ("User-IDwoyomu(ashita)", "登録語を読む(明日)"),
                            ("README.mdwoyomu(ashita)", "登録語を読む(明日)"),
                            ("konnichiha(こんにちは)", "こんにちは(こんにちは)"),
                            ("honwoyonda.(ashita)", "本を読んだ。(明日)"),
                            ("hello()woyonda", "hello()を読んだ"), ("app.status(key)をyonda", "app.status(key)を読んだ")] {
        #expect(engine.candidates(raw).first?.text == expected, Comment(rawValue: raw))
        var session = Composition(engine: engine, live: true, autoCommit: true)
        let committed = raw.reduce(into: "") { $0 += session.handle(.text(String($1))) ?? "" }
        #expect(committed + session.marked == expected, Comment(rawValue: raw))
        #expect(committed + (session.handle(.enter) ?? "") == expected, Comment(rawValue: raw))
    }
}

@Test(arguments: [false, true], [false, true])
func keepsIndexedAndDottedArgumentsLiteral(eager: Bool, idleSearch: Bool) throws {
    let dictionaryEngine = try previewEngine("""
    かいぎ\t0\t0\t100\t会議
    きょう\t0\t0\t100\t今日
    なおす\t0\t0\t100\t直す
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    """)
    for engine in [Engine(), dictionaryEngine] {
        for call in [#"kaigi(x["key"])"#, "kaigi(x.y.z)", "naosu(key[0])", #"kaigi(x[map["]"]])"#] {
            let raw = call + "woyomu"
            let expected = call + "を読む"
            #expect(engine.candidates(call).first?.text == call, Comment(rawValue: call))
            #expect(engine.reading(raw) == call + "をよむ", Comment(rawValue: raw))
            let best = engine.candidates(raw).first
            #expect(best?.text == expected, Comment(rawValue: raw))
            #expect(best?.segments.first?.raw == call, Comment(rawValue: raw))
            for live in [false, true] {
                var session = Composition(engine: engine, live: live, autoCommit: true, eagerPreviewCandidates: eager)
                var committed = ""
                for key in raw {
                    committed += session.handle(.text(String(key))) ?? ""
                    if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
                }
                if live {
                    #expect(committed + session.marked == expected, Comment(rawValue: raw))
                    var entered = session
                    #expect(committed + (entered.handle(.enter) ?? "") == expected, Comment(rawValue: raw))
                }
                committed += session.handle(.space) ?? ""
                #expect(committed + (session.handle(.enter) ?? "") == expected, Comment(rawValue: raw))
            }
        }
        #expect(engine.candidates("kaigi(kyou)").first?.text == "会議(今日)")
        #expect(engine.reading(#"kaigi("x.y[0]")"#) == #"かいぎ("x。y「0」")"#)
        #expect(engine.reading("kaigi(1.0)") == "かいぎ(1.0)")
        #expect(engine.reading("kaigi([kyou])") == "かいぎ(「きょう」)")
    }
}

@Test(arguments: [false, true])
func convertsFollowingParticlesAfterQuotedAndChainedCalls(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    るん\t0\t0\t100\tルン
    まいん\t0\t0\t100\tマイン
    """)
    for call in [#"print("(")"#, #"print(")")"#, #"print("a(c)b")"#, #"print("a\")(b")"#,
                 "print('(')", #"print("日本語")"#, #"app.read("hello").value()"#,
                 #"load(config.get(")")).read()"#, "print(1).toString()",
                 #"main("hello")"#, #"main("a\")b")"#, "print(hello)", "foo(bar())", "foo(1).bar(2)",
                 "foo(x, y)", "run(command)"] {
        let raw = call + "woyomu"
        let expected = call + "を読む"
        #expect(engine.reading(raw) == call + "をよむ", Comment(rawValue: raw))
        let best = engine.candidates(raw).first
        #expect(best?.segments.first?.raw == call, Comment(rawValue: raw))
        #expect(best?.text == expected, Comment(rawValue: raw))
        var session = Composition(engine: engine, live: true)
        var committed = ""
        for key in raw {
            committed += session.handle(.text(String(key))) ?? ""
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(committed + session.marked == expected, Comment(rawValue: raw))
        #expect(committed + (session.handle(.enter) ?? "") == expected, Comment(rawValue: raw))
    }
}

@Test(arguments: [false, true], [false, true])
func distinguishesJapaneseAfterPeriodFromFileSuffix(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    ほん\t0\t0\t100\t本
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    よんだ\t0\t0\t100\t読んだ
    ごはん\t0\t0\t100\tご飯
    たべる\t0\t0\t100\t食べる
    さくら\t0\t0\t100\t桜
    ちぇ\t0\t0\t100\tチェ
    はは\t0\t0\t100\t母
    いお\t0\t0\t100\tイオ
    ねっと\t0\t0\t100\tネット
    じゃゔぁ\t0\t0\t100\tジャヴァ
    わかった\t0\t0\t100\tわかった
    そのまま\t0\t0\t100\tそのまま
    そのひ\t0\t0\t100\tその日
    いそ\t0\t0\t100\t磯
    いそがしい\t0\t0\t100\t忙しい
    いん\t0\t0\t100\t印
    いんとろ\t0\t0\t100\tイントロ
    つかう\t0\t0\t100\t使う
    """)
    for (raw, expected) in [
        ("honwoyonda.gohanwotaberu", "本を読んだ。ご飯を食べる"),
        ("sakura.che", "桜。チェ"),
        ("sakura.hhaha", "桜。っ母"),
        ("sakura.io", "桜。イオ"),
        ("sakura.iowoyomu", "桜。イオを読む"),
        ("sakura.nettowoyomu", "桜。ネットを読む"),
        ("sakura.javawoyomu", "桜。ジャヴァを読む"),
        ("wakatta.sonomama", "わかった。そのまま"),
        ("wakatta.isogashii", "わかった。忙しい"),
        ("wakatta.intoro", "わかった。イントロ"),
        ("GitHubActionswotsukau.sonohi", "GitHub Actionsを使う。その日"),
        ("main.gowoyomu", "main.goを読む"),
        ("lib/test.sowoyomu", "lib/test.soを読む"),
        ("MyLibrary.sowoyomu", "MyLibrary.soを読む"),
        ("disk.iso", "disk.iso"),
        ("config.inをyomu", "config.inを読む"),
    ] {
        #expect(engine.candidates(raw).first?.text == expected)
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        var committed = ""
        for key in raw {
            committed += session.handle(.text(String(key))) ?? ""
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(committed + session.marked == expected)
        #expect(committed + (session.handle(.enter) ?? "") == expected)
    }
}

@Test(arguments: [false, true], [false, true])
func offersAmbiguousFileBeforeFinalPeriod(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    さくら\t0\t0\t100\t桜
    ご\t0\t0\t100\t語
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    """)
    let raw = "sakura.gowoyomu."
    let sentence = "桜。語を読む。"
    let file = "sakura.goを読む。"
    #expect(engine.candidates(raw).first?.text == sentence)
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
    session.sessionLearning = true
    for key in raw {
        #expect(session.handle(.text(String(key))) == "")
        if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
    }
    #expect(session.marked == sentence)
    var entered = session
    #expect(entered.handle(.enter) == sentence)
    #expect(session.handle(.space) == "")
    #expect(session.choices.first == sentence)
    let index = try #require(session.choices.prefix(Composition.pageSize).firstIndex(of: file))
    #expect(session.choices.filter { $0 == file }.count == 1)
    #expect(session.candidates[index].segments.map(\.raw).joined() == raw)
    var literal = session
    for _ in 0..<index { literal.handle(.down) }
    #expect(literal.marked == file)
    literal.handle(.function(10))
    #expect(literal.handle(.enter) == raw)
    #expect(session.handle(.text(String(index + 1))) == file)

    let offered = [sentence, file].map { Candidate(segments: [Segment(raw: raw, text: $0)], cost: 0) }
    session.handle(.text(raw))
    session.offer(offered, generation: session.generation)
    session.handle(.space)
    #expect(session.candidates == offered)
    #expect(session.handle(.text("2")) == file)
    session.handle(.text(raw))
    session.offer(offered, generation: session.generation)
    session.handle(.space)
    #expect(session.choices == [file, sentence])
}

@Test(arguments: [false, true], [("iso", "磯"), ("java", "ジャヴァ"), ("io", "イオ")])
func offersAmbiguousFileWhenExtensionIsAJapaneseWord(live: Bool, word: (String, String)) throws {
    let engine = try previewEngine("""
    さくら\t0\t0\t100\t桜
    いそ\t0\t0\t100\t磯
    じゃゔぁ\t0\t0\t100\tジャヴァ
    いお\t0\t0\t100\tイオ
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    """)
    let (suffix, text) = word
    for ending in ["", "."] {
        let raw = "sakura.\(suffix)woyomu" + ending
        let punctuation = ending.isEmpty ? "" : "。"
        let sentence = "桜。\(text)を読む" + punctuation
        let file = "sakura.\(suffix)を読む" + punctuation
        var session = Composition(engine: engine, live: live)
        for key in raw { session.handle(.text(String(key))) }
        if live {
            #expect(session.marked == sentence)
            var entered = session
            #expect(entered.handle(.enter) == sentence)
        }
        #expect(session.handle(.space) == "")
        #expect(session.choices.first == sentence)
        let index = try #require(session.choices.prefix(Composition.pageSize).firstIndex(of: file))
        #expect(session.choices.filter { $0 == file }.count == 1)
        #expect(session.handle(.text(String(index + 1))) == file)
    }
}

@Test(arguments: [false, true], [("java", "ジャヴァ"), ("io", "イオ")])
func offersStandaloneAmbiguousFile(live: Bool, word: (String, String)) throws {
    let engine = try previewEngine("""
    さくら\t0\t0\t100\t桜
    じゃゔぁ\t0\t0\t100\tジャヴァ
    いお\t0\t0\t100\tイオ
    """)
    let (ext, text) = word
    for (ending, punctuation) in [("", ""), (".", "。"), (",", "、")] {
        let raw = "sakura.\(ext)" + ending
        let sentence = "桜。\(text)" + punctuation
        let file = "sakura.\(ext)" + punctuation
        var session = Composition(engine: engine, live: live)
        for key in raw { session.handle(.text(String(key))) }
        if live {
            #expect(session.marked == sentence)
            var entered = session
            #expect(entered.handle(.enter) == sentence)
        }
        #expect(session.handle(.space) == "")
        #expect(session.choices.first == sentence)
        let index = try #require(session.choices.prefix(Composition.pageSize).firstIndex(of: file), Comment(rawValue: raw))
        #expect(session.choices.filter { $0 == file }.count == 1)
        var unconverted = session
        for _ in 0..<index { unconverted.handle(.down) }
        unconverted.handle(.function(10))
        #expect(unconverted.handle(.enter) == raw)
        #expect(session.handle(.text(String(index + 1))) == file)
    }
}

@Test func convertsTheSuffixOfAnAmbiguousFileWithTheBuiltinDictionary() {
    var session = Composition(engine: Engine())
    session.restore("main.gohanaosu.")
    #expect(session.choices.prefix(Composition.pageSize).contains("main.goは直す。"))
    #expect(!session.choices.contains("main.gohanaosu。"))
}

@Test func convertsJapaneseAroundPaths() {
    let engine = Engine()
    for (raw, expected) in [
        ("/tmpniiku", "/tmpに行く"),
        ("/usr/local/binwomiru", "/usr/local/binをみる"),
        ("/var/lognimadeiku", "/var/logにまで行く"),
        ("~/Downloadsniiku", "~/Downloadsに行く"),
        ("~/Downloadsni", "~/Downloadsに"),
        ("/tmp/sandboxniashitayomu", "/tmp/sandboxに明日読む"),
        ("./src/runをyomu", "./src/runを読む"),
        (".envwoyomu", ".envを読む"),
        (".env.localwoyomu", ".env.localを読む"),
        ("config/.gitignorewoyomu", "config/.gitignoreを読む"),
        ("ashitahalog/test.logniiku", "明日はlog/test.logに行く"),
        ("ashitawolog/test.logwoyomu", "明日をlog/test.logを読む"),
        ("homework/error.logwoyomu", "homework/error.logを読む"),
    ] {
        let candidates = engine.candidates(raw, limit: 128)
        #expect(candidates.first?.text == expected)
        #expect(candidates.contains { $0.text == raw })
        #expect(candidates.allSatisfy { $0.segments.map(\.raw).joined() == raw })
    }
}

@Test func keepsStandalonePathsLiteral() {
    let engine = Engine()
    for raw in [
        ".env", ".env.local", ".env.example", ".gitignore", "test.log", "project/logs/test.log",
        "/tmpwork", "/var/notify", "/tmp/tomodachi", "/tmp/blacktomato", "/tmpni3", "lib/app.logwo2", "kekkawolog/test.log",
        "https://example.com/test.logwoyomu", "www.example.com/test.logwoyomu", "user@example.com.logwoyomu",
        "2026/12/29",
        "/usr/local/bin", "/usr/local/binary",
    ] {
        #expect(engine.candidates(raw).first?.text == raw)
    }
}

@Test(arguments: [false, true], [false, true])
func liveConversionRestoresCompletedFileNames(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    れ\t0\t0\t100\tれ
    ば\t0\t0\t100\tば
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    """)
    let literal = [
        "rebase.swift", "main.c", "main.h", "kakunin.c", "test.php", "app.java",
        "main.css", "main.html", "example.com", "hello.org", "github.com",
        "example.net", "example.co.jp", "example.io", "example.dev", "example.jp",
    ]
    for (raw, expected) in literal.map({ ($0, $0) }) + [
        ("rebase.swiftwoyomu", "rebase.swiftを読む"),
        ("main.cwoyomu", "main.cを読む"),
        ("main.hwoyomu", "main.hを読む"),
        ("test.phpwoyomu", "test.phpを読む"),
        ("app.javawoyomu", "app.javaを読む"),
        ("main.csswoyomu", "main.cssを読む"),
        ("main.htmlwoyomu", "main.htmlを読む"),
        ("example.comwoyomu", "example.comを読む"),
        ("github.orgwoyomu.", "github.orgを読む。"),
        ("docs.example.devをyomu", "docs.example.devを読む"),
        ("example.ioでyomu", "example.ioで読む"),
        ("github-pages.co.jpwoyomu,", "github-pages.co.jpを読む、"),
        ("sakura.netwoyomu", "sakura.netを読む"),
    ] {
        #expect(engine.candidates(raw).first?.text == expected)
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        for key in raw {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == expected)
        var entered = session
        #expect(entered.handle(.enter) == expected)
        let space = session.handle(.space)
        if raw == expected { #expect(space == expected + " ") }
        else {
            #expect(space == "")
            #expect(session.handle(.enter) == expected)
        }
    }
}

@Test(arguments: [false, true])
func keepsTheObjectParticleAfterHeaderFiles(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    ご\t0\t0\t100\t語
    さくら\t0\t0\t100\t桜
    ふぉるだ\t0\t0\t100\tフォルダ
    よむ\t0\t0\t100\t読む
    を\t0\t0\t100\tを
    """, romaji: ".\t。\nma\tま\ni\tい\nn\tん\nhwo\tふぉ\nwo\tを\nyo\tよ\nmu\tむ\n"
        + "go\tご\nsa\tさ\nku\tく\nra\tら\nru\tる\nda\tだ\n")
    #expect(engine.reading("hwo") == "ふぉ")
    let cases: [(String, String, String?)] = [
        ("main.hwoyomu", "main.hを読む", nil),
        ("sakura.hwo", "桜。ふぉ", "sakura.hを"),
        ("sakura.hwoyomu", "桜。ふぉ読む", "sakura.hを読む"),
        ("sakura.hworudawoyomu", "桜。フォルダを読む", nil),
        ("go.hworudawoyomu", "語。フォルダを読む", nil),
        ("main.hworudawoyomu", "main。フォルダを読む", nil),
    ]
    for (raw, expected, alternative) in cases {
        #expect(engine.candidates(raw).first?.text == expected)
        var session = Composition(engine: engine, live: true)
        var committed = ""
        for key in raw {
            committed += session.handle(.text(String(key))) ?? ""
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(committed + session.marked == expected)
        var entered = session
        #expect(committed + (entered.handle(.enter) ?? "") == expected)
        #expect(session.handle(.space) == "")
        #expect(session.choices.first == expected)
        if let alternative {
            let index = try #require(session.choices.prefix(Composition.pageSize).firstIndex(of: alternative))
            #expect(session.handle(.text(String(index + 1))) == alternative)
        } else if raw == "sakura.hworudawoyomu" {
            #expect(!session.choices.contains { $0.hasPrefix("sakura.hを") })
        }
    }
}

@Test(arguments: [false, true], [false, true])
func keepsTrailingPunctuationAfterFiles(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    れ\t0\t0\t100\tれ
    ば\t0\t0\t100\tば
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    ほん\t0\t0\t100\t本
    よんだ\t0\t0\t100\t読んだ
    ごはっと\t0\t0\t100\tご法度
    はっと\t0\t0\t100\tハット
    だ\t0\t0\t100\tだ
    """)
    let literal = [
        "rebase.swift,", "rebase.swift.", "rebase.swift。", "rebase.swift、",
        "src/rebase.swift.", "src/rebase.swift、", "rebase.swift.json.", ".env,", ".env.local.",
    ]
    for (raw, expected) in literal.map({ ($0, $0) }) + [
        ("main.swiftwoyomu.", "main.swiftを読む。"),
        ("lib/app.rbwoyomu.", "lib/app.rbを読む。"),
        ("lib/app.gowoyomu.", "lib/app.goを読む。"),
        ("main.goをyomu.", "main.goを読む。"),
        ("honwoyonda.gohattoda", "本を読んだ。ご法度だ"),
        ("honwoyonda.gohattoda.", "本を読んだ。ご法度だ。"),
    ] {
        #expect(engine.candidates(raw).first?.text == expected)
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        for key in raw {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == expected)
        var entered = session
        #expect(entered.handle(.enter) == expected)
        if expected.utf8.allSatisfy({ $0 < 128 }) {
            #expect(session.handle(.space) == expected + " ")
        } else {
            #expect(session.handle(.space) == "")
            #expect(session.handle(.enter) == expected)
        }
    }
}

@Test(arguments: [false, true], [
    "ZH", "ZK", "ZJ", "ZL", "Z-", "Z[", "Z]", "Zh", "zH", "zlib", "zlib.h", "zh-TW", "zh-CN", "z-test", "zlib2",
])
func shortcutPrefixesKeepIdentifiersLiteral(live: Bool, raw: String) {
    let engine = Engine()
    #expect(engine.reading(raw) == raw)
    #expect(engine.candidates(raw).first?.text == raw)
    var composition = Composition(engine: engine, live: live)
    for key in raw { composition.handle(.text(String(key))) }
    #expect(composition.marked == raw)
    var entered = composition
    #expect(entered.handle(.enter) == raw)
    #expect(composition.handle(.space) == raw + " ")
}

@Test func convertsJapaneseAfterShortcutPrefixesInIdentifiers() {
    let engine = Engine()
    for (raw, expected) in [("zlibwoyomu", "zlibを読む"), ("zlib.hをyomu", "zlib.hを読む")] {
        #expect(engine.candidates(raw).first?.text == expected, Comment(rawValue: raw))
    }
}

@Test(arguments: [false, true], [false, true])
func convertsJapaneseAfterUppercaseShortcuts(eager: Bool, idleSearch: Bool) {
    let engine = Engine()
    for (raw, reading, expected) in [
        ("ZKwoyomu", "ZKをよむ", "ZKを読む"),
        ("ZHdekaku", "ZHでかく", "ZHで書く"),
        ("ZJをyomu", "ZJをよむ", "ZJを読む"),
        ("ZLwoyomu.", "ZLをよむ。", "ZLを読む。"),
        ("zkwoyomu", "↑をよむ", "↑を読む"),
        ("Zhwoyomu", "Zhwoyomu", "Zhwoyomu"),
        ("zHwoyomu", "zHwoyomu", "zHwoyomu"),
        ("ZK_parser", "ZK_parser", "ZK_parser"),
        ("ZKwo", "ZKwo", "ZKwo"),
        ("ZKwoyomu()", "ZKwoyomu()", "ZKwoyomu()"),
        ("ZKwoyomu.go", "ZKwoyomu.go", "ZKwoyomu.go"),
        ("ZKwoyomu.swift", "ZKwoyomu.swift", "ZKwoyomu.swift"),
    ] {
        #expect(engine.reading(raw) == reading)
        let candidates = engine.candidates(raw, limit: 128)
        #expect(candidates.first?.text == expected)
        #expect(candidates.contains { $0.text == raw }, Comment(rawValue: raw))
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        var committed = ""
        for key in raw {
            committed += session.handle(.text(String(key))) ?? ""
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(committed + session.marked == expected)
        #expect(committed + (session.handle(.enter) ?? "") == expected)
    }
}

@Test func convertsJapaneseAfterRegisteredUppercaseShortcuts() throws {
    let engine = try previewEngine("""
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    かく\t0\t0\t100\t書く
    """, userWords: "zk\t登録略語\nzkwokaku\t登録文\n")
    #expect(engine.candidates("ZK").first?.text == "登録略語")
    #expect(engine.candidates("ZKwoyomu").first?.text == "登録略語を読む")
    #expect(engine.candidates("ZKをyomu").first?.text == "登録略語を読む")
    #expect(engine.candidates("ZKwokaku").first?.text == "登録文")
    #expect(engine.candidates("ZKwoyomu()").first?.text == "ZKwoyomu()")
    #expect(engine.candidates("ZKwoyomu.go").first?.text == "ZKwoyomu.go")
}
