import Foundation
import Testing
import TirCore

@Test func legalAndPouringCollocationsUseLocalContext() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    けいほう	0	0	300	警報
    けいほう	0	0	500	刑法
    の	0	0	300	の
    かいせつしょ	0	0	300	解説書
    こうぎ	0	0	300	講義
    こうぎょう	0	0	300	工業
    じゅぎょう	0	0	300	授業
    きょうかしょ	0	0	300	教科書
    つなみ	0	0	300	津波
    きしょう	0	0	300	気象
    おちゃ	0	0	300	お茶
    さけ	0	0	300	酒
    びーる	0	0	300	ビール
    あと	0	0	300	後
    あと	0	0	500	跡
    ことば	0	0	300	言葉
    を	0	0	300	を
    つぐ	0	0	300	次ぐ
    つぐ	0	0	500	継ぐ
    つぐ	0	0	700	注ぐ
    つい	0	0	300	つい
    つい	0	0	700	注い
    つぎ	0	0	300	次
    つぎ	0	0	700	注ぎ
    だ	0	0	300	だ
    だした	0	0	300	出した
    で	0	0	300	で
    でんわ	0	0	300	電話
    かった	0	0	300	買った
    ください	0	0	300	ください
    のんだ	0	0	300	飲んだ
    ひ	0	0	300	日
    に	0	0	300	に
    ます	0	0	300	ます
    そっと	0	0	300	そっと
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, context, expected) in [
        ("けいほうのかいせつしょ", "", "刑法の解説書"),
        ("keihounokougi", "", "刑法の講義"),
        ("keihounojugyou", "", "刑法の授業"),
        ("keihounokyoukasho", "", "刑法の教科書"),
        ("けいほうのこうぎょう", "", "警報の工業"),
        ("tsunamikeihou", "", "津波警報"),
        ("kishoukeihounokaisetsusho", "", "気象警報の解説書"),
        ("tsunaminokeihounokaisetsusho", "", "津波の警報の解説書"),
        ("けいほうのかいせつしょ", "津波の", "警報の解説書"),
        ("ochawotsugu", "", "お茶を注ぐ"),
        ("bi-ruwotsuida", "", "ビールを注いだ"),
        ("おちゃをついでください", "", "お茶を注いでください"),
        ("さけをそっとつぎます", "", "酒をそっと注ぎます"),
        ("tsugu", "お茶を", "注ぐ"),
        ("tsugimasu", "酒をそっと", "注ぎます"),
        ("atowotsugu", "", "跡を継ぐ"),
        ("ことばをつぐ", "", "言葉を継ぐ"),
        ("sakewotsuinonda", "", "酒をつい飲んだ"),
        ("さけをついだした", "", "酒をつい出した"),
        ("さけをついでんわでかった", "", "酒をつい電話で買った"),
        ("さけをつぎのひにのんだ", "", "酒を次の日に飲んだ"),
    ] {
        let candidate = engine.candidates(input, context: context).first
        #expect(candidate?.text == expected, "\(context)\(input)")
        #expect(candidate?.segments.map(\.raw).joined() == input)
    }

    let user = root.appending(path: "user.tsv")
    try "けいほう\t警報\nつぐ\t継ぐ\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("けいほうのかいせつしょ").first?.text == "警報の解説書")
    #expect(customized.candidates("ochawotsugu").first?.text == "お茶を継ぐ")
}

@Test func risingWakingAndCoolingCollocationsUseLocalContext() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    つき	0	0	300	付き
    つき	0	0	500	月
    つき	0	0	700	ツキ
    が	0	0	300	が
    も	0	0	300	も
    に	0	0	300	に
    のぼる	0	0	300	登る
    のぼる	0	0	500	昇る
    めぐまれた	0	0	300	恵まれた
    あさ	0	0	300	朝
    はやく	0	0	300	早く
    め	0	0	300	目
    あさめ	0	0	300	浅め
    あめ	0	0	300	飴
    おちゃ	0	0	300	お茶
    ごはん	0	0	300	ご飯
    さめる	0	0	500	冷める
    さめる	0	0	300	覚める
    さめ	0	0	300	冷め
    さめ	0	0	500	覚め
    ました	0	0	300	ました
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, expected) in [
        ("tsukiganoboru", "月が昇る"),
        ("tsukimonoboru", "月も昇る"),
        ("tsukinimegumareta", "ツキに恵まれた"),
        ("asamegasamemashita", "朝目が覚めました"),
        ("asahayakumegasamemashita", "朝早く目が覚めました"),
        ("amegasamemashita", "飴が冷めました"),
        ("ochagasameru", "お茶が冷める"),
        ("gohangasameru", "ご飯が冷める"),
    ] {
        let candidate = engine.candidates(input).first
        #expect(candidate?.text == expected, "\(input)")
        #expect(candidate?.segments.map(\.raw).joined() == input)
    }

    let user = root.appending(path: "user.tsv")
    try "つき\t付き\nさめる\t覚める\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("tsukiganoboru").first?.text == "付きが昇る")
    #expect(customized.candidates("ochagasameru").first?.text == "お茶が覚める")
}

@Test func everydayCollocationsKeepCompetingReadings() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    あく	0	0	300	開く
    あく	0	0	500	空く
    のぼる	0	0	300	登る
    のぼる	0	0	500	上る
    おり	0	0	300	降り
    おり	0	0	500	下り
    や	0	0	300	や
    おや	0	0	300	親
    やおや	0	0	900	八百屋
    に	0	0	300	に
    よる	0	0	300	よる
    よっ	0	0	300	寄っ
    はんきゅう	0	0	300	阪急
    はんきゅう	0	0	500	半球
    はんきゅう	0	0	700	半休
    ゆうやけ	0	0	300	夕焼け
    すまほ	0	0	300	スマホ
    で	0	0	300	で
    はり	0	0	300	針
    ゆび	0	0	300	指
    あさひ	0	0	300	朝日
    が	0	0	300	が
    まど	0	0	300	窓
    から	0	0	300	から
    さす	0	0	300	指す
    さす	0	0	500	刺す
    さし	0	0	300	指し
    さし	0	0	500	差し
    でんしゃ	0	0	300	電車
    たいせき	0	0	300	体積
    の	0	0	300	の
    を	0	0	300	を
    とっ	0	0	300	取っ
    とっ	0	0	500	撮っ
    とり	0	0	300	撮り
    いく	0	0	300	行く
    た	0	0	300	た
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, context, expected) in [
        ("aku", "駐車場が", "空く"),
        ("aku", "駐車場の門が", "開く"),
        ("noboru", "石段をゆっくり", "上る"),
        ("noboru", "山を", "登る"),
        ("おりた", "石段を", "下りた"),
        ("おりた", "バスを", "降りた"),
        ("yaoyaniyotta", "", "八百屋に寄った"),
        ("やおやによる", "教師", "や親による"),
        ("hankyuuwototta", "", "半休を取った"),
        ("はんきゅうのたいせき", "", "半球の体積"),
        ("hankyuudensha", "", "阪急電車"),
        ("hankyuuwotoriniiku", "", "阪急を撮りに行く"),
        ("sumahodetotta", "夕焼けを", "スマホで撮った"),
        ("すまほでとった", "夕焼けを", "スマホで撮った"),
        ("sumahodetotta", "部品を", "スマホで取った"),
        ("yubiwosasu", "針で", "指を刺す"),
        ("ゆびをさす", "針で", "指を刺す"),
        ("yubiwosasu", "先生が", "指を指す"),
        ("madokarasashita", "朝日が", "窓から差した"),
        ("まどからさした", "朝日が", "窓から差した"),
        ("yuuyakewosumahodetotta", "", "夕焼けをスマホで撮った"),
        ("harideyubiwosasu", "", "針で指を刺す"),
        ("asahigamadokarasashita", "", "朝日が窓から差した"),
    ] {
        let candidate = engine.candidates(input, context: context).first
        #expect(candidate?.text == expected, "\(context)\(input)")
        #expect(candidate?.segments.map(\.raw).joined() == input)
    }

    var live = Composition(engine: engine, live: true)
    for key in "hankyuuwototta" { #expect(live.handle(.text(String(key))) == "") }
    #expect(live.marked == "半休を取った")
    #expect(live.handle(.space) == "")
    #expect(live.choices.contains("半球を取った"))
    #expect(live.handle(.enter) == "半休を取った")

    let user = root.appending(path: "user.tsv")
    try "はんきゅう\t半球\nとっ\t取っ\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("hankyuuwototta").first?.text == "半球を取った")
    #expect(customized.candidates("sumahodetotta", context: "夕焼けを").first?.text == "スマホで取った")
}

@Test func liveDirectCollocationCanCompleteAcrossProvisionalWords() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    しゅう\t0\t0\t300\t週
    しゅうか\t0\t0\t300\t集荷
    しゅうかん\t0\t0\t300\t週間
    しゅうかん\t0\t0\t500\t週刊
    ざ\t0\t0\t300\t座
    ざっ\t0\t0\t300\tザッ
    ざっし\t0\t0\t300\t雑誌
    ざっそう\t0\t0\t300\t雑草
    じ\t0\t0\t300\t時
    じし\t0\t0\t300\t自死
    じしん\t0\t0\t300\t自身
    じしん\t0\t0\t500\t地震
    そく\t0\t0\t300\t速
    ほ\t0\t0\t300\t穂
    そくほう\t0\t0\t300\t速報
    そくほが\t0\t0\t300\t速歩が
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    let cases: [(String, String, Replay.Preferences)] = [
        ("shuukanzasshi", "週刊雑誌", [:]),
        ("shuukanzassou", "週間雑草", [:]),
        ("jishinsokuhou", "地震速報", [:]),
        ("jishinsokuhoga", "自身速歩が", [:]),
        ("shuukanzasshi", "週間雑誌", ["shuukanzasshi": ["週間雑誌": 800]]),
        ("shuukanzasshi", "週間雑誌", ["shuukan": ["週間": 200]]),
    ]
    for (input, expected, preferences) in cases {
        if preferences.isEmpty { #expect(engine.candidates(input).first?.text == expected) }
        for idle in [false, true] {
            var session = Composition(engine: engine, live: true)
            session.preferences = preferences
            for key in input {
                #expect(session.handle(.text(String(key))) == "")
                if idle { session.offer(engine.candidates(session.raw), generation: session.generation) }
            }
            #expect(session.raw == input)
            #expect(session.marked == expected, "\(input), idle: \(idle)")
            #expect(session.handle(.enter) == expected, "\(input), idle: \(idle)")
        }
    }
}
