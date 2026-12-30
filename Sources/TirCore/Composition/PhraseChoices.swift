extension Composition {
    private static let phrases = [
        ("ohayougozaimasu", "おはようございます"),
        ("arigatougozaimasu", "ありがとうございます"),
        ("arigatougozaimashita", "ありがとうございました"),
        ("yoroshikuonegaishimasu", "よろしくお願いします"),
        ("yoroshikuonegaiitashimasu", "よろしくお願いいたします"),
        ("otsukaresamadesu", "お疲れ様です"),
        ("otsukaresamadeshita", "お疲れ様でした"),
        ("osewaninatteorimasu", "お世話になっております"),
        ("kakuninshimashita", "確認しました"),
        ("shouchishimashita", "承知しました"),
        ("ryoukaishimashita", "了解しました"),
        ("kashikomarimashita", "かしこまりました"),
        ("moushiwakearimasen", "申し訳ありません"),
    ]

    static func phraseChoice(_ raw: String) -> String? {
        for (keys, text) in phrases where abs(raw.utf8.count - keys.utf8.count) <= 1 {
            var typed = raw[...], expected = keys[...]
            while let key = typed.first, key == expected.first {
                typed.removeFirst()
                expected.removeFirst()
            }
            if let key = typed.first, let intended = expected.first,
               typed.dropFirst() == expected.dropFirst(), Engine.adjacentKeys(key, intended) {
                return text
            }
            if let missing = expected.first, "aiueo".contains(missing), typed == expected.dropFirst() {
                return text
            }
            if let extra = typed.first, "aiueo".contains(extra), raw[..<typed.startIndex].last == extra,
               typed.dropFirst() == expected {
                return text
            }
            if !typed.isEmpty, typed.prefix(2).elementsEqual(expected.prefix(2).reversed()),
               typed.dropFirst(2) == expected.dropFirst(2) {
                return text
            }
        }
        return nil
    }
}
