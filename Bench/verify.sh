#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dev=.build/release/tir-dev
app=build/tir.app
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

codesign --verify --strict --deep "$app"
test "$("$dev" type nihongo)" = "にほんご
日本語"
test "$("$dev" type kinyuu)" = "きにゅう
記入"
test "$("$dev" type kinnyuu)" = "きんゆう
金融"
test "$("$dev" type 3.14desu)" = "3.14です
3.14です"
test "$("$dev" type --live z.)" = "…
…"
test "$("$dev" convert ZK | head -1)" = "ZK"
test "$("$dev" type --live zlibwoyomu)" = "zlibを読む
zlibを読む"
test "$("$dev" convert 1234567 | sed -n '2p')" = "1,234,567"
test "$("$dev" convert 2026-12-30 | sed -n '2p')" = "2026年12月30日"
test "$("$dev" convert yajirushi | sed -n '2p')" = "→"
test "$("$dev" convert arigatougoziamasu | sed -n '2p')" = "ありがとうございます"
test "$("$dev" convert ohayougozaimasy | sed -n '2p')" = "おはようございます"
if test -f Data/dictionary.bin; then
    test "$("$dev" type --live machijikan)" = "待ち時間
待ち時間"
    test "$("$dev" type --live kazewosugunaosu)" = "風邪をすぐ治す
風邪をすぐ治す"
    test "$("$dev" type --live shougakkou)" = "小学校
小学校"
    test "$("$dev" type --live shuukanzasshi)" = "週刊雑誌
週刊雑誌"
    test "$("$dev" type rennai)" = "れんない
恋愛"
    test "$("$dev" convert gennin | head -2)" = "原因
現任"
    test "$("$dev" convert genninsha | head -1)" = "現任者"
    test "$("$dev" type --live genninshakenshuu)" = "現任者研修
現任者研修"
    "$dev" convert kanni | grep -Fxq '簡易'
    "$dev" convert tenninsandesu | grep -Fxq '店員さんです'
    test "$("$dev" type --live honwoz.)" = "本を…
本を…"
    "$dev" convert gohenshinarigatougozaimasu | grep -Fxq 'ご返信ありがとうございます'
    "$dev" convert gokakuninyoroshikuonegaishimasu | grep -Fxq 'ご確認よろしくお願いします'
    "$dev" type --live kyouhaasakaratenkigayokattanodechikakunokouenmadeittekoushounitsuitehanashita \
        '新しい校章を決めた。次の' | tail -n 1 | grep -q '交渉について話した$'
fi
for keys in kyou raishuunokinyoubi; do
    "$dev" convert "$keys" | sed -n '2p' | grep -Eq '^[0-9]{4}年[0-9]{1,2}月[0-9]{1,2}日$'
done
"$dev" convert ima | sed -n '2p' | grep -Eq '^[0-9]{2}:[0-9]{2}$'
test "$("$dev" type kyouhagithubnipushshita)" = "きょうはGitHubにpushした
今日はGitHubにpushした"
keys=githubnigithubnigithubni
text=GitHubにGitHubにGitHubに
test "$("$dev" type --live "$keys$keys$keys")" = "$text$text$text
$text$text$text"
"$dev" dump-lattice kyou | jq -e '.reading == "きょう" and .candidates[0].segments[0].text == "今日"' >/dev/null
"$dev" learn rebuild Bench/examples.jsonl "$tmp/preferences.json"
jq -e '.hashi["箸"] > 0 and .hashi["端"] == null' "$tmp/preferences.json" >/dev/null
"$dev" replay Bench/examples.jsonl
"$dev" replay Bench/examples.jsonl --learn

# The helper must return dictionary results even when the local model is unavailable.
printf '%s\n' '{"search":{"raw":"kyou","context":"","bias":0}}' |
    "$app/Contents/MacOS/tir-assist" > "$tmp/result"
head -1 "$tmp/result" | jq -es '.[0].candidates[0].segments[0].text == "今日"' >/dev/null
echo "tir smoke tests passed"
