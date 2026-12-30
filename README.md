# tir

tirはmacOS用の日本語入力メソッド（IME）です。日本語の文に英単語や変数名が出てきても、入力モードを切り替えずに書き続けられます。

たとえば、`kyouhagithubnipushshita` と続けて打ってSpaceを押すと「今日はGitHubにpushした」に変換できます。Enterで確定します。

かな漢字変換、日英翻訳、英文校正はMac内で行います。打ったキーや確定した文章をファイルに記録しません。

[Macにインストールする](#macの入力ソースに追加する) · [キー操作](#キー操作) · [設定](#設定を変える)

## インストールせずに試す

Appleシリコン搭載のMac、macOS 26、Xcode、Swift 6.2以降が必要です。

ターミナルで次のコマンドを実行します。Macの入力ソースは変わりません。

```sh
git clone https://github.com/ydah/tir.git
cd tir
swift run -c release tir-dev type kyouhagithubnipushshita
```

`type` は1文字ずつ入力してからSpaceとEnterを押します。1行目が変換前、2行目が確定した文字です。

```text
きょうはGitHubにpushした
今日はGitHubにpushした
```

ライブ変換を試すには `type` の後に `--live` を付けます。1行目に入力中の表示、2行目にSpaceとEnterで確定した結果が出ます。

```sh
swift run -c release tir-dev type --live kyouhagithubnipushshita
```

### 公開辞書を使う

上の例は小さな内蔵辞書だけで試せます。もっと多くの言葉を変換するには、[Mozcの公開辞書](https://github.com/google/mozc/tree/83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb/src/data/dictionary_oss)をダウンロードして、tir用の辞書を作ります。

```sh
Data/fetch.sh
swift run -c release tir-dev dict build
swift run -c release tir-dev type lib/app.rbwoyomu
```

以前作った辞書も使えます。複合語を分けて変換したり、読みを間違えたときに正しい表記を選んだりするには、上の `Data/fetch.sh` と `swift run -c release tir-dev dict build` をもう一度実行してください。Macの入力ソースとして使っている場合は、続けて [tirを再インストール](#macの入力ソースに追加する)します。

## どんな変換ができるか

### 英単語やコードに助詞を続ける

ファイル名やドメイン名、関数呼び出しの後に、空白を入れずに助詞を続けられます。

| 打つキー | 変換結果 |
| --- | --- |
| `lib/app.rbwoyomu` | lib/app.rbを読む |
| `Gemfile.lockwoyomu` | Gemfile.lockを読む |
| `/usr/local/binwomiru` | /usr/local/binを見る |
| `localhostdeugoku` | localhostで動く |
| `example.orgwohiraku` | example.orgを開く |
| `githubactionswotsukau` | GitHub Actionsを使う |
| `ReactNativewotsukau` | React Nativeを使う |
| `gitlabwotsukau` | GitLabを使う |
| `dockercomposewotsukau` | Docker Composeを使う |
| `rubyonrailswotsukau` | Ruby on Railsを使う |
| `nodejswotsukau` | Node.jsを使う |
| `created_atdenaraberu` | created_atで並べる |
| `fetchDatawoyobidasu` | fetchDataを呼び出す |
| `print("hello")woyobidasu` | print("hello")を呼び出す |
| `.envwoyomikomu` | .envを読み込む |
| `gitdecommit` | gitでcommit |
| `SwiftUIdekaku` | SwiftUIで書く |
| `swiftnokata` | Swiftの型 |
| `rubynokoudo` | Rubyのコード |
| `rubocopdejissou` | RuboCopで実装 |
| `kekkawolog/test.lognihakidasu` | 結果をlog/test.logに吐き出す |

ファイル名やドメイン名のピリオドが句点に変わったら、Spaceで候補を開いてください。公開辞書で `main.gowoyomu.` と打つと、「main。語を読む。」と「main.goを読む。」の両方を選べます。`sakura.io` や `sakura.java` だけを打ったときも、最初のページで英字の表記を選べます。

製品名は空白やピリオドを省いて打てます。助詞を続けるときは、大文字を交ぜて `GitHubActionswotsukau` と打っても「GitHub Actionsを使う」になります。

途中まで打ってTabで補完することもできます。たとえば `githubcop` に続けてTabを押すと「GitHub Copilot」が確定します。

隣り合う2文字を逆に打ったときも、Tabで直せます。たとえば `dokcercompose` と打ってTabを押すと「Docker Compose」が確定します。対象は英小文字4〜32文字で、通常の補完候補がなく、訂正先が1つに決まるときです。

`hanami` と `Hanami` のように英単語とローマ字のつづりが重なるときは、先頭を大文字にすると英語を優先します。打った英字をそのまま確定するには、F10を押してからEnterを押します。

ライブ変換で `yamada+tag@example.com` と打つと、途中で「山田」と表示されても、`@` を打った時点で `yamada+tag@` に戻ります。`@` をBackspaceで消すと、直前の表示に戻ります。

URLやメールアドレスの後ろに日本語を続けるときは、区切りたいところでF10を押します。たとえば `https://example.com`、F10、`wohiraku`、Space、Enterの順に打つと「https://example.comを開く」になります。

### 前後の言葉に合わせて漢字を選ぶ

| 打つキー | 変換結果 |
| --- | --- |
| `ginkounitsutomeru` | 銀行に勤める |
| `shikaiwotsutomeru` | 司会を務める |
| `madowosottoshimeru` | 窓をそっと閉める |
| `obiwoshikkarishimeru` | 帯をしっかり締める |
| `yukawofuku` | 床を拭く |
| `fuewofuku` | 笛を吹く |
| `kaminichizuwokaita` | 紙に地図を描いた |
| `kaminichikau` | 神に誓う |
| `kamiwosukoshikiru` | 髪を少し切る |
| `kazewosugunaosu` | 風邪をすぐ治す |
| `kanjihenkannoseido` | 漢字変換の精度 |

「銀行に」を先に確定してから `tsutomeru` と打っても「勤める」を優先します。

公開辞書では、「交通」を確定した後の `kikan` は「機関」に、「海外」を確定した後の `koujoudatta` は「工場だった」に変換できます。

同じ `kaku` でも「手紙を」や「Swiftで」の後は「書く」、「地図を」の後は「描く」が第一候補になります。「Swiftの」の後の `kata` は「型」、「Rubyの」の後の `koudo` は「コード」です。

直前の文に出てきた漢字2文字以上の言葉は、次の文の冒頭でも優先します。たとえば `koushou` の第一候補は通常「交渉」ですが、「新しい校章を決めた。次の」に続けて打つと「校章」になります。改行したときや、入力がユーザー辞書に一致するときは、この優先処理を行いません。

### 「ん」の後に「や行」や母音を続ける

「記入」は `n` を1回、「金融」は `n` を2回打ちます。

| 打つキー | 変換前 | Spaceで変換 |
| --- | --- | --- |
| `kinyuu` | きにゅう | 記入 |
| `kinnyuu` | きんゆう | 金融 |

`kinyuu` と打った後でも、変換候補から「金融」を選べます。

公開辞書を使うと、「ん」の後に母音を続けるときも `n` を2回打つだけで変換できます。

| 打つキー | 変換前 | Spaceで変換 |
| --- | --- | --- |
| `rennai` | れんない | 恋愛 |
| `unnei` | うんねい | 運営 |

同じキーで2通りの読みを選べることもあります。たとえば `gennin` は「原因」が第一候補で、「現任」が第2候補です。`genninshakenshuu` と続けると「現任者研修」になります。

単語の切れ目も推測します。たとえば `gohenshinarigatougozaimasu` で「ご返信ありがとうございます」、`gokakuninyoroshikuonegaishimasu` で「ご確認よろしくお願いします」を候補から選べます。

### あいさつの打ち間違いを候補から直す

`arigatougoziamasu` のように `a` と `i` の順番を間違えたときは、Spaceを押してから `2` で「ありがとうございます」を選べます。

隣のキーを押したときも、`ohayougozaimasy` と打ってSpace、`2` の順に押すと「おはようございます」を選べます。

「よろしくお願いします」「お疲れ様です」などの定型句だけを英小文字で打ったときに、打ち間違いを1か所まで補います。対象は隣り合う2文字の入れ替わり、QWERTY配列で隣の英字キーを押した場合、母音の抜け・重複です。第1候補は変わりません。

### 読みを間違えたときに表記を選ぶ

公開辞書を使うと、たとえば「体育」を `taiku` と打っても、Space、`2` の順に押して「体育」を選べます。第一候補は「体躯」のままです。

同じように、`shijutsu` なら「施術」の次に「手術」、`kaishaku` なら「解釈」の次に「会釈」が出ます。[Mozcの読み補正表](https://github.com/google/mozc/blob/83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb/src/data/dictionary_oss/reading_correction.tsv)にある語を、助詞などを付けずに単独で変換したときに候補を追加します。

### 記号や絵文字を入力する

`yajirushi` と打ってSpaceを押すと「矢印」に続いて矢印の記号が出ます。`2` で「→」、`3` で「←」を選べます。

| 読み | 選べる記号・絵文字 |
| --- | --- |
| やじるし | → ← ↑ ↓ ⇒ ⇔ |
| ほし | ☆ ★ |
| こめじるし | ※ |
| ちぇっく | ✓ ☑ |
| はーと | ♡ ♥ |
| まる | ○ ● ◎ |
| さんかく | △ ▲ ▽ ▼ |
| えもじ | 😊 👍 🎉 🙇 👏 |

絵文字は「えがお」で😊、「いいね」で👍、「おじぎ」で🙇、「はくしゅ」で👏を直接選べます。

記号だけをすぐに打ちたいときは、`z.` で「…」、`z,` で「‥」、`z/` で「・」を入力してEnterで確定できます。`haiz.` と続けて打つと「はい…」になります。

小文字の `zh` `zj` `zk` `zl` は順に「←」「↓」「↑」「→」です。`ZK` や `zlib`、`zh-TW` は英字のまま入力できます。意図せず記号に変わったときは、F10を押すと元のキーに戻ります。

### 日付や時刻を入力する

`kyou` と打ってSpaceを押すと、「今日」に続いてMacの日付が候補に出ます。たとえば2026年12月30日なら、`2` で「2026年12月30日」、`3` で「2026-12-30」、`4` で「12月30日（水）」を選べます。

「おととい」「きのう」「あした」「あす」「あさって」も同じように日付に変換できます。

「先週」「今週」「来週」「再来週」に曜日を続けると、その日の日付を選べます。週の始まりは月曜日です。たとえば2026年12月30日に `raishuunokinyoubi` と打ってSpaceを押すと、「来週の金曜日」に続いて「2027年1月8日」「2027-01-08」「1月8日（金）」が出ます。「来週金曜」のように「の」や「日」を省いても使えます。

`ima` と打つと、現在時刻を「08:03」「8時03分」の形式で選べます。日付と時刻は候補を開いたときに決まります。

時刻の読みを入力してSpaceを押すと、`gogosanjihan` なら「午後3時半」「15:30」、`gozenichiji` なら「午前1時」「01:00」を選べます。`gogosanjini` のように助詞を続けても「午後3時に」「15:00に」が候補に出ます。

「ごろ」「前」「過ぎ」も続けて打てます。たとえば `gogosanjigoroni` なら「午後3時ごろに」「15:00ごろに」、`8:05mae` なら「8:05前」、`8:05sugi` なら「8:05過ぎ」を選べます。

「にじ」のように「半」や「分」を付けない場合は、先頭に「午前」か「午後」を付けます。「午前12時」「午後12時」は24時間表記に変換しません。数字で `8:05` と打つと「8時5分」も選べます。`12:30kara` と続けて打つと「12:30から」になります。

入力の先頭から日付を打つと、`juunigatsunijuukunichi` は「12月29日」、`kugatsunijuurokunichiniau` は「9月26日に会う」になります。年を付ける場合は1900年から2099年までに対応しています。

### 数字を入力する

`3.14` や `1,234.50`、`090-1234-5678` の区切りはそのまま残ります。`2026-12-30` と打ってSpaceを押すと、「2026年12月30日」も選べます。

数字だけを打ってSpaceを押すと、元の表記に続いて桁区切り、漢数字、全角の候補が出ます。

| 打つキー | 2 | 3 | 4 |
| --- | --- | --- | --- |
| `1234567` | 1,234,567 | 百二十三万四千五百六十七 | １２３４５６７ |
| `-1234.50` | -1,234.50 | マイナス千二百三十四点五〇 | －１２３４．５０ |

整数部と小数部はそれぞれ18桁までです。整数部が3桁以下なら桁区切りを省きます。`00123` のように先頭にゼロを付けた番号には、数字の変換候補を追加しません。

## Macの入力ソースに追加する

> [!NOTE]
> 入力ソースとしての動作とアプリごとの互換性は、実機ではまだ確認していません。macOS標準の日本語入力を予備に残しておいてください。

[公開辞書を使う](#公開辞書を使う)の手順で辞書を作ってから、`tir` ディレクトリで次のコマンドを実行します。

```sh
make install
```

1. Macからログアウトし、ログインし直します。
2. **システム設定** → **キーボード** で、入力ソースの **編集** を開きます。
3. **＋** を押し、**日本語** から **tir** を追加します。
4. テキストエディットで入力メニューから **tir ひらがな** を選びます。
5. `nihongo` と打ち、Space、Enterの順に押して「日本語」と入力できることを確認します。

インストール先は `~/Library/Input Methods/tir.app` です。更新するときは別の入力ソースに切り替えてから、もう一度 `make install` を実行します。

## キー操作

| やりたいこと | キー |
| --- | --- |
| 変換候補を開く | Space |
| 次の候補に移る | Space、↓、Ctrl + N |
| 前の候補に移る | Shift + Space、↑、Ctrl + P |
| 表示中の候補を番号で確定する | 1〜9 |
| 前後のページの先頭に移る | Page Up、Page Down（1ページ9件） |
| 確定する | Enter |
| 候補の選択を取り消す | EscまたはBackspace |
| 入力中の文字を消す | Backspaceで1文字削除、Escで入力全体を取り消す |
| 打ち間違えた箇所に戻る | Ctrl + Aで先頭、Ctrl + Bで末尾の1文字手前から編集 |
| 文節を移動する | ←、→ |
| 文節を縮める、伸ばす | Shift + ←、Shift + → |
| ひらがな、カタカナ、半角カナに変える | F6、F7、F8 |
| 全角英字、半角英字に変える | F9、F10 |
| 英単語を補完する | Tab |

英単語だけを打った後にSpaceを押すと、空白が入ります。「gitでcommit」のように日本語を含むときは変換候補が開きます。

Shift + Space、Ctrl + N、Ctrl + Pで候補を移動できるのは、候補一覧が開いている間だけです。`keys` で同じキーに別の操作を割り当てた場合は、その設定を優先します。

候補が10件以上あると、候補欄の下に `1 / 2` のように現在のページと総ページ数が出ます。Page Downで2ページ目に移り、`1` を押すと10件目の候補を確定できます。

JISキーボードでは「英数」「かな」キーで入力モードを切り替えられます。US、JISのどちらでも入力メニューを使えます。

### 文の途中の打ち間違いを直す

たとえば `kzouhagithubnipushshita` と打ってしまったら、後ろを消さずに `z` だけを直せます。

1. 変換前にCtrl + Aを押すと、打ったキーがそのまま表示され、カーソルが先頭に移ります。
2. →で `k` の後ろに移り、Ctrl + Dで `z` を消して `y` を打ちます。
3. Spaceで「今日はGitHubにpushした」に変換し、Enterで確定します。

編集中は←と→（Ctrl + BとCtrl + F）で1文字ずつ、Ctrl + AとCtrl + Eで先頭と末尾に移動できます。Escを押すと、修正を残したまま通常の入力に戻ります。

### 翻訳・校正と確定の取り消し

| キー | 操作 | 必要なもの |
| --- | --- | --- |
| Ctrl + T | 確定前の日本語を英語に翻訳する | 一部のあいさつを除き、Macにインストールした日本語と英語の翻訳データ |
| Ctrl + Backspace | 直前に確定した文字を選び直す | `reconversionApps` での許可 |
| Ctrl + Shift + R | 直前の英文を校正する | `reconversionApps` での許可。文法の校正にはApple Intelligenceも必要 |

「おはようございます。」と打ってCtrl + Tを押すと「Good morning.」が候補に出ます。「こんにちは」「ありがとうございます」などのあいさつだけを訳すときは、Macの翻訳データがなくても使えます。文末の「。」や「！」も英語に合わせて変わります。

変換候補を選んでからCtrl + Tを押した場合は、EscかBackspaceで英訳を取り消すと、元の候補一覧と選択位置に戻ります。

英文の校正では、校正案と原文を並べて、違う箇所に下線を引きます。`1` で校正案、`2` で原文を選べます。EscかBackspaceでも原文に戻せます。候補を表示したままアプリや入力モードを切り替えると、元の文を残します。

Apple Intelligenceが使えないときも、`I saw teh report.` の `teh` を `the` に直すなど、よくある15種類のつづり間違いに対応します。対象は英単語が2語以上の文です。URL、ファイル名、数字などが含まれる文は、この簡易校正の対象外です。

処理が時間切れになると、Macからの候補は追加されません。Ctrl + Backspaceは直前の確定時、英文校正は校正を始めた時点と比べて、カーソル位置や直前の文字が変わっていると置き換えを中止します。

## 設定を変える

設定ファイルがなくても使えます。`~/Library/Application Support/tir/` に必要なファイルを置き、tirを再起動します。

| ファイル | 用途 |
| --- | --- |
| `settings.json` | 変換方法、キー操作、アプリごとの動作を設定する |
| `user.tsv` | [よく使う単語を登録する](#よく使う単語を登録する) |
| `dictionary.bin` | アプリに同梱した辞書の代わりに使う |
| `preferences.json` | [手元の例文から作った学習結果](#例文で変換をテストする)を候補の順位に反映する |

差し替えた `dictionary.bin` を読み込めないときは、アプリに同梱した辞書を使います。同梱辞書も使えないときは、内蔵の小さな辞書で変換します。

### よく使う単語を登録する

`user.tsv` に読みと表記をタブで区切って、1行に1語ずつ書きます。たとえば、次のように登録すると `user_idwoyomu` で「利用者番号を読む」と変換できます。

```text
かいはつぶ	開発部
user_id	利用者番号
```

読みにはひらがな、カタカナ、英字が使えます。英字の大文字と小文字は区別しません。英字を含む32文字以内の読みには数字と `_` `-` `.` も使えます。登録した表記に変えずに元のキーを確定するには、F10を押してからEnterを押します。

`user.tsv` はどの辞書でも使えます。UTF-8またはBOM付きのUTF-16で保存してください。3列目以降の品詞やメモと、`#` で始まる行は読み飛ばします。ファイルを読み込めないときは、登録語を使わずに起動します。元のファイルは書き換えません。

### 選び直した候補を一時的に覚える

同じ言葉を何度も選び直すときは、`settings.json` に次の設定を書きます。

```json
{
  "sessionLearning": true
}
```

通常の変換で第2候補以降を選んで確定すると、次に同じキー列を打ったときにその表記を優先します。日付や時刻、数字の書式、記号や絵文字、定型句の補正で追加した候補は覚えません。候補にない表記は追加しません。Ctrl + Backspaceで確定を取り消すと、候補の順位も元に戻ります。続けてEscを押すと、取り消す前の確定と順位に戻ります。

この機能は初期設定ではオフです。有効にすると、選び直したキー列と表記を直近32件までメモリに保持します。どちらかがUTF-8で256バイトを超える場合は覚えません。

### プライベートモード

入力メニューで **プライベートモード** をオンにすると、確定済みの文章や学習結果を変換に使わず、補助プロセスにも入力を送りません。`excludedApps` に指定したアプリでも同じ動作になります。

入力の途中でオンにすると、打ったキーを残して変換をやり直します。候補一覧で選んでいる表記や、F10などで指定した表記はそのままです。

入力の途中でオフにしても、その入力を確定するか取り消すまでは保護が続きます。その後は、通常入力に戻ってからtirで確定した範囲だけを文脈の取得や英文校正に使います。

一時的に覚えた候補は、入力セッションの終了時、プライベートモードの切り替え時、除外アプリやセキュア入力の検出時に消去します。

<details>
<summary>ライブ変換、アプリごとの設定、キーの割り当て</summary>

次は `settings.json` の設定例です。使いたい項目だけを指定できます。

```json
{
  "live": false,
  "autoCommit": true,
  "neural": false,
  "idleSearch": false,
  "sessionLearning": false,
  "excludedApps": ["com.example.passwords"],
  "reconversionApps": [],
  "englishBias": {"com.apple.Terminal": 1500},
  "keys": {"ctrl+j": "kana", "ctrl+k": "eisu"}
}
```

| 項目 | 動作 |
| --- | --- |
| `live` | 入力中に変換結果を表示する。Enterで表示どおりに確定し、Spaceで未確定の文全体を変換し直す |
| `autoCommit` | ライブ変換で未確定の入力が64打以上になると、文頭から変換の固まった部分を順に確定する |
| `neural` | macOSの日本語モデルを使い、前後の文脈に近い候補を優先する |
| `idleSearch` | 打鍵が120ミリ秒止まったときや、Spaceで9件以上の候補を開いたときに、別のプロセスで辞書の候補を最大72件まで探す |
| `excludedApps` | プライベートモードと同じ動作にするアプリのバンドルIDを指定する |
| `reconversionApps` | 確定した文字の置き換えを許可するアプリのバンドルIDを指定する。動作を確認したアプリだけを登録する |
| `englishBias` | アプリごとに英語の優先度を変える。上の例ではターミナルで英語を優先する |
| `keys` | [既定のキー](Sources/tir/Bindings.swift)の操作を別のキーに割り当てる。上の例ではCtrl + Jでかな、Ctrl + Kで英数に切り替える |

初期設定ではライブ変換、モデルによる候補の並べ替え、待機中の再検索、確定した文字の置き換えはオフです。`idleSearch` は利用できる場合にFoundation Modelsで候補を並べ替えます。モデルが使えない場合も辞書で変換できます。

ライブ変換と `idleSearch` を両方オンにすると、手を止めたときに、少し前に打った語のひらがなと漢字が入れ替わることがあります。辞書の候補に大きな点差があり、文節の区切りが同じ場合に、1語だけ見直します。直前の文章、ユーザー辞書の登録、学習結果があるときは、この見直しは行いません。

ライブ変換の表示と文全体を変換した結果が文頭で異なるときは、自動確定を保留します。未確定の入力が変換上限の256打に達すると、表示中の文頭が確定することがあります。長い文章をまとめて見直したい場合は、`autoCommit` を `false` にして、256打以内を目安にSpaceで変換してください。

</details>

## 開発と動作確認

### アプリをインストールせずに検証する

```sh
swift test
make build
Bench/verify.sh
```

`make build` は `Data/dictionary.bin` があればアプリに同梱し、なければ内蔵の小さな辞書を使います。署名は既定でアドホックです。開発用証明書でインストールする場合は `make install SIGN_ID="Apple Development"` を実行します。

`Bench/verify.sh` には `jq` が必要です。アプリの署名、変換例、辞書の再検索、例文からの学習を確認します。

### 例文で変換をテストする

```sh
swift run -c release tir-dev replay Bench/examples.jsonl
swift run -c release tir-dev replay Bench/examples.jsonl --learn
mkdir -p build
swift run -c release tir-dev learn rebuild Bench/examples.jsonl build/preferences.json
```

[例文ファイル](Bench/examples.jsonl)はJSON Lines形式です。各行に打鍵列を `raw`、正解の表記を `text` として書きます。`first`、`context`、`segments` は任意です。`undone` が `true` の例は除外します。

`--learn` を付けると、1件ずつ採点した後にその例から学習します。修正に必要な打鍵数は、上位9件からの選び直しを1打、候補にない場合は削除して打ち直す打数として見積もります。

学習した表記が上位9件にないときは、同じキー列の候補を最大72件まで探してから順位を計算します。辞書にない表記を追加するにはユーザー辞書を使ってください。

2番目以降の文節では、学習の影響を弱めます。たとえば公開辞書を使うと、`kaeru` で「帰る」を一度覚えても、`kamigatawokaeru` は「髪型を変える」と変換できます。

`learn rebuild` は読みと表記を含む学習結果を平文で出力します。既存のファイルには上書きしません。

公開辞書を作ったら、`typing` で例文を1文字ずつ入力して正答数を、`latency` で1打ごとの処理時間を確認できます。`--live` を外すと通常入力と比較できます。

```sh
swift run -c release tir-dev typing --live Bench/Mixed/regression.jsonl
swift run -c release tir-dev latency --live kyouhagithubnipushshita
```

### 公開ベンチマークで変換を比べる

公開辞書を作った後、次のコマンドで[AJIMEE-Bench](https://github.com/azooKey/AJIMEE-Bench)と[MCK-Bench](https://huggingface.co/datasets/xoughn/mck-bench)の例文を取得し、第一候補の正答率を測れます。取得には `jq` が必要です。

```sh
Bench/fetch.sh
swift run -c release tir-dev bench
```

MCK-Benchの `groups` は、同じ読みを異なる文脈で使った例文の組ごとの正答率です。組の中のすべての例文を正しく変換できたときだけ、その組を正解と数えます。
