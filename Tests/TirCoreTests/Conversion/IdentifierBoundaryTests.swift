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
func distinguishesJapaneseAfterPeriodFromFileSuffix(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    ほん\t0\t0\t100\t本
    を\t0\t0\t100\tを
    よんだ\t0\t0\t100\t読んだ
    ごはん\t0\t0\t100\tご飯
    たべる\t0\t0\t100\t食べる
    """)
    let raw = "honwoyonda.gohanwotaberu"
    let expected = "本を読んだ。ご飯を食べる"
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
    for (raw, expected) in [("rebase.swift", "rebase.swift"), ("rebase.swiftwoyomu", "rebase.swiftを読む")] {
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
    だ\t0\t0\t100\tだ
    """)
    #expect(engine.candidates("honwoyonda.gohattoda.").first?.text == "本を読んだ。ご法度だ。")
    let literal = [
        "rebase.swift,", "rebase.swift.", "rebase.swift。", "rebase.swift、",
        "src/rebase.swift.", "src/rebase.swift、", "rebase.swift.json.", ".env,", ".env.local.",
    ]
    for (raw, expected) in literal.map({ ($0, $0) }) + [
        ("main.swiftwoyomu.", "main.swiftを読む。"),
        ("lib/app.rbwoyomu.", "lib/app.rbを読む。"),
        ("lib/app.gowoyomu.", "lib/app.goを読む。"),
        ("main.goをyomu.", "main.goを読む。"),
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
