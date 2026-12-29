import Testing
import TirCore

@Test func fallbackRomajiReadings() {
    let engine = Engine()
    for (keys, expected) in [
        ("thathithuthetho", "てゃてぃてゅてぇてょ"), ("dhadhidhudhedho", "でゃでぃでゅでぇでょ"),
        ("vyavyivyuvyevyo", "ゔゃゔぃゔゅゔぇゔょ"), ("fyafyufyo", "ふゃふゅふょ"),
        ("tsatsitsutsetso", "つぁつぃつつぇつぉ"), ("whawhiwhuwhewho", "うぁうぃううぇうぉ"),
        ("twatwitwutwetwo", "とぁとぃとぅとぇとぉ"), ("dwadwidwudwedwo", "どぁどぃどぅどぇどぉ"),
        ("kwagwa", "くぁぐぁ"), ("swizwi", "すぃずぃ"),
        ("xwaxkaxke", "ゎヵヶ"), ("lwalkalke", "ゎヵヶ"),
        ("shichitsufuji", "しちつふじ"), ("fafifufefo", "ふぁふぃふふぇふぉ"),
        ("vavivuvevo", "ゔぁゔぃゔゔぇゔぉ"),
    ] {
        #expect(engine.reading(keys) == expected, Comment(rawValue: keys))
    }
}

@Test func fallbackRomajiKeepsParticlesAfterEnglishWords() {
    let engine = Engine()
    #expect(engine.candidates("fixkara").first?.text == "fixから")
    #expect(engine.candidates("uxkara").first?.text == "UXから")
    #expect(engine.candidates("sedwoyomu").first?.text == "sedを読む")
    #expect(engine.candidates("sedhayomu").first?.text == "sedは読む")
    #expect(engine.candidates("logwoyomu").first?.text == "logを読む")
}

@Test func fallbackRomajiLoanwords() {
    var composition = Composition(engine: Engine())
    for (keys, reading, katakana) in [
        ("pa-thi-", "ぱーてぃー", "パーティー"), ("dhisuku", "でぃすく", "ディスク"),
        ("vyu-a-", "ゔゅーあー", "ヴューアー"), ("twu-ru", "とぅーる", "トゥール"),
        ("pittsa", "ぴっつぁ", "ピッツァ"),
    ] {
        for key in keys { _ = composition.handle(.text(String(key))) }
        #expect(composition.marked == reading)
        _ = composition.handle(.function(7))
        #expect(composition.handle(.enter) == katakana)
    }
}
