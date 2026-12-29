#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dev=.build/release/tir-dev
unset TIR_USER_DICTIONARY TIR_DICTIONARY
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

shasum -a 256 -c Bench/goal.sha256
Bench/verify.sh
check_conversion() {
    expected=$1
    shift
    result=$("$dev" type "$@")
    actual=$(printf '%s\n' "$result" | tail -n 1)
    if [ "$actual" != "$expected" ]; then
        printf '%s expected [%s] got [%s]\n' "$*" "$expected" "$actual" >&2
        exit 1
    fi
}
check_conversion 12月29日 juunigatsunijuukunichi
check_conversion 2024年2月29日 nisennijuuyonnennigatsunijuukunichi
check_conversion 9月26日に会う kugatsunijuurokunichiniau
check_conversion 4月1日にしよう shigatsutsuitachinishiyou
check_conversion 一分間 ippunkan
check_conversion 教えて oshiete
check_conversion sedを読む sedwoyomu
check_conversion lib/SwiftModule.swiftmoduleを読む lib/SwiftModule.swiftmodulewoyomu
check_conversion updateCacheについて updateCachenitsuite
check_conversion 交渉 koushou
check_conversion 幼児が住んでいる youjigasundeiru
check_conversion 予約をスマホで取った yoyakuwosumahodetotta
check_conversion 今更公開できない imasarakoukaidekinai
check_conversion 記事を今更公開している kijiwoimasarakoukaishiteiru
check_conversion 自分の行動を今になって後悔している jibunnokoudouwoimaninattekoukaishiteiru
check_conversion 深く後悔しているようだ fukakukoukaishiteiruyouda
check_conversion 今更後悔していると思う imasarakoukaishiteirutoomou
check_conversion 今更公開している動画 imasarakoukaishiteirudouga
check_conversion 牡蠣を生で食べる kakiwonamadetaberu
check_conversion 校章 koushou '新しい校章を決めた。次の'
check_conversion 写真を載せた shashinwonoseta
check_conversion 客を乗せる kyakuwonoseru
check_conversion 距離を測る kyoriwohakaru
check_conversion 血圧を測る ketsuatsuwohakaru
check_conversion 記事を丁寧に載せる kijiwoteineininoseru
check_conversion 客を丁寧に乗せる kyakuwoteineininoseru
check_conversion 締める shimeru 'ネジをきちんと'
check_conversion 改善を図る kaizenwohakaru
check_conversion 高さを指す takasawosasu
check_conversion 傘を差した kasawosashita
check_conversion ありがとう arigato
check_conversion 特定健診を受ける tokuteikenshinwoukeru
check_conversion 乳幼児健診 nyuuyoujikenshin
check_conversion がん検診 gankenshin
check_conversion 熱いスープを飲む atsuisu-puwonomu
check_conversion 厚い本を読む atsuihonwoyomu
check_conversion 暑い夏 atsuinatsu
check_conversion 風が吹く kazegafuku
check_conversion 鼻が張る hanagaharu
check_conversion 鼻が張る。 hanagaharu.
check_conversion 花が春に咲く hanagaharunisaku
check_conversion 暖かい日 atatakaihi
check_conversion 温かい人 atatakaihito
check_conversion 事故の原因 jikonogennin
check_conversion 現任研修 genninkenshuu
check_conversion 金曜日 kinyoubi
check_conversion 記入 kinyuu
check_conversion しんにょう shinnyou
check_conversion 本屋 honnya
check_conversion こんにゃく konnyaku
check_conversion 新入社員 shinnyuushain
check_conversion Pythonのコード pythonnokoudo
check_conversion SQLのコード sqlnokoudo
check_conversion TypeScriptの型 typescriptnokata
check_conversion Rubyの高度な機能 rubynokoudonakinou
check_conversion 飛行機の高度 hikoukinokoudo
check_conversion Swiftの形 swiftnokatachi
check_conversion 一時間 ichijikan
check_conversion 二時間 nijikan
check_conversion 五時間 gojikan
check_conversion 十時間 juujikan
check_conversion 仕事に時間がかかる shigotonijikangakakaru
check_conversion 自分自身がある jibunjishingaaru
check_conversion 大きな地震があります ookinajishingaarimasu
check_conversion 昨日地震がありました kinoujishingaarimashita
check_conversion 泳ぎには自信があった oyoginihajishingaatta
check_conversion 絵を買いました ewokaimashita
check_conversion 絵を描いた ewokaita
check_conversion 地震があった jishingaatta
check_conversion 地震が起きた jishingaokita
check_conversion 工場での作業 koujoudenosagyou
check_conversion 明日は学校に行ってから友達と一緒に図書館で勉強します \
    ashitahagakkouniittekaratomodachitoisshonitoshokandebenkyoushimasu

check_typing() {
    "$dev" typing "Bench/$1/regression.jsonl" > "$tmp/typing"
    echo "$1"
    cat "$tmp/typing"
    jq -e --argjson count "$2" '
        .count == $count and .correct == .count and .corrections == 0 and .unhandled == 0 and .misses == 0
    ' "$tmp/typing" >/dev/null
}
check_typing Readings 32
check_typing Split 50
check_typing Phrases 40
check_typing Contrast 160
check_typing Conversation 100

"$dev" typing Bench/Mixed/regression.jsonl > "$tmp/mixed"
head -n 50 Bench/Everyday/regression.jsonl > "$tmp/daily.jsonl"
tail -n 50 Bench/Everyday/regression.jsonl > "$tmp/technical.jsonl"
"$dev" typing "$tmp/daily.jsonl" > "$tmp/daily"
"$dev" typing "$tmp/technical.jsonl" > "$tmp/technical"
for group in mixed daily technical; do echo "$group"; cat "$tmp/$group"; done
jq -es '
    (map(.corrections) | add) as $keys |
    (map(.characters) | add) as $chars |
    {estimatedCorrections: $keys, per1000: ($keys * 1000 / $chars),
     passed: (all(.[]; .count == 50 and .correct == .count and .unhandled == 0 and .misses == 0)
              and $chars == 1445 and $keys == 0)}
' "$tmp/mixed" "$tmp/daily" "$tmp/technical" > "$tmp/report"
cat "$tmp/report"
"$dev" typing Bench/Context/regression.jsonl > "$tmp/repeat"
"$dev" typing Bench/Context/controls.jsonl > "$tmp/controls"
jq -c '.context_text = ""' Bench/Context/regression.jsonl > "$tmp/masked.jsonl"
"$dev" typing "$tmp/masked.jsonl" > "$tmp/masked"
jq -es '
    .[0] as $repeat | .[1] as $controls | .[2] as $masked |
    {repeat: $repeat, controls: $controls, withoutContext: $masked,
     passed: ($repeat.count == 60 and $repeat.correct == 60 and $repeat.corrections == 0 and
              $controls.count == 20 and $controls.correct == 20 and
              $masked.count == 60 and $masked.correct == 30 and $masked.corrections <= 30 and
              all(.[]; .unhandled == 0))}
' "$tmp/repeat" "$tmp/controls" "$tmp/masked" > "$tmp/context"
cat "$tmp/context"
echo "live"
"$dev" typing --live Bench/Mixed/regression.jsonl Bench/Everyday/regression.jsonl \
    Bench/Context/regression.jsonl Bench/Context/controls.jsonl Bench/Readings/regression.jsonl \
    Bench/Split/regression.jsonl Bench/Phrases/regression.jsonl Bench/Contrast/regression.jsonl \
    Bench/Conversation/regression.jsonl > "$tmp/live"
cat "$tmp/live"
jq -e '.count > 0 and .correct == .count and .corrections == 0 and .unhandled == 0 and .misses == 0' "$tmp/live" >/dev/null
"$dev" bench > "$tmp/bench"
"$dev" bench Bench/Mixed >> "$tmp/bench"
"$dev" bench Bench/Usage >> "$tmp/bench"
"$dev" bench Bench/Written >> "$tmp/bench"
"$dev" bench Bench/Homophones >> "$tmp/bench"
cat "$tmp/bench"
jq -e '.passed' "$tmp/report" >/dev/null
jq -e '.passed' "$tmp/context" >/dev/null
awk -F '[ /]' '
    $1=="regression" && $3==6 && $2==6 { small=1 }
    $1=="regression" && $3==50 && $2==50 { mixed=1 }
    $1=="regression" && $3==140 && $2==140 { usage=1 }
    $1=="regression" && $3==91 && $2==91 { written=1 }
    $1=="regression" && $3==100 && $2==100 { homophones=1 }
    $1=="AJIMEE-Bench" && $3==200 && $2>=184 { publicSet=1 }
    /missing [1-9]/ { errors=1 }
    END { exit !(small && mixed && usage && written && homophones && publicSet && !errors) }
' "$tmp/bench"
check_latency() {
    count=$1
    budget=$2
    shift 2
    for run in 1 2 3 4 5; do "$dev" latency "$@"; done > "$tmp/times"
    cat "$tmp/times"
    awk -v n="n=$count" '$2==n && $9=="p99" && $10 ~ /^[0-9]+[.][0-9]+$/ &&
        $12=="cpu/key" && $13 ~ /^[0-9]+[.][0-9]+$/ && $13>0 {print $10}' "$tmp/times" |
        sort -n | awk -v budget="$budget" 'NR==3 {print "median p99", $1, "ms"; ok=($1<=budget)} END {exit !(NR==5 && ok)}'
}
check_latency 460 2
check_latency 480 2 koushounitsuitehanashita '来月の行事は学校で開く予定です。卒業生の代表が先ほど古い校章の写真を持ってきました。次は'
check_latency 1320 8 ashitahagakkouniittekaratomodachitoisshonitoshokandebenkyoushimasu
check_latency 1300 8 kinouhakaisyanokaigideatarashiipurojekutonitsuitehanashiaimashita
check_latency 1420 8 kyouhaasakaratenkigayokattanodechikakunokouenmadeinutosanponiikimashita
echo "tir goal passed"
