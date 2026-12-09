# harness-ja

クラウド変更コマンドの停止と、設定・規則ファイルの保護を中心に、応答の文体検査を任意で
加える Claude Code プラグインです。hook が実行前・応答終了時に検査し、条件を満たさない
操作と応答を止めます。日本語で応答するプロジェクト向けで、プロジェクト固有の設定は利用側の
`.claude/harness.json` に置きます。

主な機能は次の3つです。

1. az / aws / cdk の変更系コマンドの停止。手順書の Read と、利用者の承認の文字列の両方が必要
2. `.claude/` 配下(設定・hook・rules・skills)の書き換えの停止。利用者の承認の文字列が必要
3. 応答の文体検査。既定は4種類のみで、設定で増やせる

送付文面の検査、必読資料の先読みの強制、ツールの結果の検査、インライン PowerShell の検査(任意)、
依頼者が中身を決めていない下書きの停止(任意)も行います。
条件は「hook の一覧」を参照してください。

`.claude/harness.json` が無い間、hook は何もしません。まず `/harness-ja:harness-init` を
実行してください。

## 収録物

| 種別 | 内容 |
|---|---|
| hooks(10本) | クラウド変更コマンドの停止、設定・規則ファイルの保護、応答の文体検査、送付文面の事前検査、必読資料の先読みの強制、ツールの結果の検査、人に届く送信のツールの停止、インライン PowerShell の禁止、クラウドのセッションでのプロジェクトの hook の中継(任意) |
| Output Style | `Concise JA`。簡潔な日本語応答と、返信文体の規則 |
| rules テンプレート(3本) | 着手と承認、文章の書き方、サブエージェントへの委任 |
| Skills(3本) | `/harness-ja:harness-init`(初期設定)、`/harness-ja:harness-review`(検知ログのレビュー)、`/harness-ja:project-rules`(働き方の決まりを claude.ai のプロジェクトへ入れる) |
| tests | hook 10本の合成入力テスト。`bash tests/run.sh` |

## 用語

| 語 | 意味 |
|---|---|
| 差し戻し | hook が終了コード2を返し、Claude に応答を作り直させること |
| Stop | 返信の終了時に走る検査 |
| PreToolUse | ツールの実行直前に走る検査。終了コード2でツールを実行させない |
| 承認の文字列 | 利用者が書くと操作が通る文字列(`[change-go: <案件>]`、`[harness-go]`)。それだけの行に書いたときだけ有効 |
| バイパスの文字列 | 利用者が書くと検査を飛ばす文字列(`[hook-bypass: <検査名>]`)。それだけの行に書いたときだけ有効 |
| `principal` | 通知文で使う利用者の呼称(既定「依頼者」)。権限を識別する設定ではない |
| `cwdMatch` | 案件を選ぶためのパスの一部。パス区切り単位で cwd かコマンド中のパスと照合する(`/work/project-a-old` は `project-a` に一致しない) |
| `runbookPattern` | 手順書のパスに当てる `grep -E` 形式の正規表現 |

承認の文字列とバイパスの文字列は、利用者が自分のメッセージに書く運用です。引用・質問の中に
書いた場合(「`[harness-go]` とは何ですか」)は無効です。
0.4.18 から、hook は利用者が送ったメッセージの中だけを探します。サブエージェントの完了通知や、
ほかの Claude セッションから届いたメッセージに承認の文字列があっても通しません。承認の後に
完了通知が届いても、次に利用者がメッセージを送るまで承認は有効です。承認の書き方は変わりません。
リモートから送るときも、承認の文字列だけの行を書けば通ります。

## 動作環境

- Linux(bash、GNU coreutils、`jq`)。macOS は未検証

## インストール

次の2行は Claude Code 内で実行します。

```
/plugin marketplace add mamezou/mamezou-claude-plugins
/plugin install harness-ja@mamezou-claude-plugins
```

利用側プロジェクトで初期設定を行います。

```
/harness-ja:harness-init
```

`.claude/harness.json` の作成、rules テンプレートの複製、`.gitignore` の追記を行います。
作成された `harness.json` をプロジェクト固有の設定に書き換えてください。Output Style は
`/config` で「Concise JA」を選んでください。

## hook の一覧

| hook | イベント | 止める条件 | バイパス |
|---|---|---|---|
| `cloud-change-check.sh` | PreToolUse(Bash) | az / aws / cdk の変更系コマンドで、手順書の Read と `[change-go: <案件>]` のいずれかが無い。変更系を検知したのに設定のどの案件にも一致しないときも止める。サブエージェントの中では、手順書の Read をサブエージェント自身の記録で探す | `[hook-bypass: cloud-change]` |
| `harness-change-check.sh` | PreToolUse(Bash / Write / Edit / MultiEdit) | `.claude/` 配下(hooks / rules / skills / settings 等)の書き換えで、`[harness-go]` が無い。例外として、プラグイン配下からの `cp`、`mkdir`、`.claude/harness.json` の新規作成は初期設定のため通す | なし(承認の文字列がバイパスを兼ねる) |
| `response-quality.sh` | Stop | 応答本文に文体違反(既定は4種類。下の表を参照) | `[hook-bypass: response-quality]` |
| `draft-precheck.sh` | PreToolUse(Write / Edit / MultiEdit / MCP のツール) | 送付文面に内部パス・ローカル拡張子・組版記号・外部 AI 言及・禁止語・長い識別子の繰り返し。話し言葉の語と本文の日付は、設定で有効にしたプロジェクトでだけ見る。MCP のツールは `draftPrecheck.toolRules[]` に書いたものだけ、`subject` と `body` などの文字列を検査する | `[hook-bypass: draft-precheck]` |
| `draft-bash-write-check.sh` | PreToolUse(Bash) | 送付文面・原稿のフォルダー(`draftPrecheck.bashWriteDirs[]`)のファイルを、`sed -i`、リダイレクト、スクリプト、`cp` / `mv` で書き換える(既定は無効。`draftPrecheck.checks.bashWrites` を `true` にしたプロジェクトでだけ動く)。読み取りと git の操作は止めない | `[hook-bypass: draft-precheck]` |
| `require-reading.sh` | PreToolUse(Write / Edit / MultiEdit / MCP のツール) | 必読資料を直近で Read せずに対象ファイルを編集(サブエージェントの中では、Read をサブエージェント自身の記録で探す)。対応する読み取りのツールを呼ばずに、外部へ書き込むツールを呼び出し | `[hook-bypass: resource-reading]` |
| `tool-result-check.sh` | PostToolUse(MCP のツール) | 止めない。ツールの結果に成立の印が無いとき、作成・更新が成立していないことを Claude へ知らせる | なし |
| `send-gate.sh` | PreToolUse(MCP のツール) | チャットの送信・予約送信、メールの送信・返信・転送のツールを呼び出した。`sendGate.mode` が `"allow"` のプロジェクトでは止めない。設定に `sendGate` を書いていないプロジェクトでは止める | なし(送ってよいプロジェクトは、設定の `sendGate.mode` を `"allow"` にする) |
| `no-inline-powershell.sh` | Stop | 5行以上の PowerShell をファイル化せずにコードブロックで提示(既定は無効)。`pasteRun` を有効にすると、貼り付けて実行する形に合わないスクリプトと、`-File` での実行を書いた文書・応答も止める | なし |
| `report-check.sh` | PreToolUse(MCP のツール) | 依頼者への報告の投稿(既定はプロジェクトのスレッドの post_message・edit_message)に、完了と問いの混在、見る場所にしてはいけない資料のリンク、doc-review を通したという確認の経緯、上限の字数を超える問いがある(既定は無効。`reportCheck.enabled` を `true` にしたプロジェクトでだけ動く) | なし |
| `report-judge.py` | PreToolUse(MCP のツール) | 同じ投稿の文の組み立てを別の Claude(`claude -p`)が判定し、読み手が意味を取れない句がある。同じ本文の出し直しと、判定の失敗・時間切れは通す(既定は無効。`reportCheck.judge.enabled` も `true` にしたときだけ動く) | 同じ本文の出し直し |
| `decision-gate.py` | PreToolUse(MCP のツール) | 下書きを作る・書き換えるツールと、依頼者あてのカードを選択肢つきで代わりに閉じるツールを呼んだとき、文面や選択が相手に伝える答えの中身(受ける・断る、日時、金額、担当、段取り)を、依頼者本人の発言が決めていないと、別の Claude(`claude -p`)が判定した。判定の失敗・時間切れも止める(既定は無効。`decisionGate.enabled` を `true` にしたプロジェクトでだけ動く) | `[hook-bypass: decision-gate]` |
| `project-hooks-relay.sh` | PreToolUse・PostToolUse・UserPromptSubmit・Stop(すべてのツール) | 止める条件は持たない。クラウドのセッション(`CLAUDE_CODE_REMOTE` あり)に限り、cwd とその1つ下の階層にあるプロジェクトの `.claude/settings.json` の hook を、呼ばれた時点で流す。中継した hook の終了コード2はそのまま返す。`projectHooksRelay.enabled` が `true` のときだけ動く(既定は無効) | なし |

0.5.1 から、サブエージェントの中で発火した `cloud-change-check.sh` と `require-reading.sh` は、
ファイルの Read を、サブエージェント自身の記録(`<本体の記録から .jsonl を除いた名前>/subagents/agent-<agent_id>.jsonl`)
で探します。本体が読んだだけでは、サブエージェントの編集とコマンドを通しません。サブエージェント自身の
記録が見つからないときは、本体の記録で探します。承認の文字列、バイパスの文字列、外部へ書き込むツールの
前の読み取り(`requireReading.toolRules[]`)は、今までどおり本体の記録で探します。

設定ファイルが見つからない場合、13本とも何もしません。設定ファイルはあるが JSON として
読めない場合、PreToolUse の7本(`report-judge.py` と `decision-gate.py` を除く)は「設定ファイルが読めません: <パス>」を出してツールを止めます。
Stop の2本と PostToolUse の1本は同じ文を出しますが、応答とツールは止めません。

## 話し言葉の語・日付・Bash での書き換えの検査(0.8.0)

送付文面の事前検査に、既定は無効の検査を3つ追加しました。`draftPrecheck.checks` に `true` と
書いたプロジェクトでだけ動きます。3つのキーを書いていないプロジェクトの hook の動作は、0.7.0 と同じです。
Output Style「Concise JA」の「語の選び方」の表には、97行を追加しました(44行から141行。下の「語の表」)。

```json
"draftPrecheck": {
  "checks": { "colloquialTerms": true, "dates": true, "bashWrites": true },
  "colloquial": { "excludeTerms": [], "extraTerms": [] },
  "dates": { "targets": ["*/docs/notion/*.md"], "strictTargets": [] },
  "bashWriteDirs": ["docs/notion/"]
}
```

3つの検査の対象は、次のとおりです。

| 検査 | 対象 |
|---|---|
| `colloquialTerms` | `draftPrecheck.targets[]` に一致するファイルと、`draftPrecheck.toolRules[]` に一致する MCP のツールの本文 |
| `dates` | `draftPrecheck.targets[]` に一致し、`dates.targets[]` か `dates.strictTargets[]` にも一致するファイル。MCP のツールの本文は見ない |
| `bashWrites` | `bashWriteDirs[]` の文字列がある Bash のコマンド。`draftPrecheck.targets[]` と `toolRules[]` は見ない |

`dates.targets[]` や `extraTerms[].targets` に書いたパスが `draftPrecheck.targets[]` に無いときは、
そのパスでは何も検査しません。`bashWriteDirs[]` のフォルダーが `draftPrecheck.targets[]` に無いと、
Bash での書き換えを止めた後の Write と Edit が検査を通らないため、両方に書いてください。

3つの検査の設定(`colloquial`、`dates`、`bashWriteDirs`)の型か正規表現が誤っているときは、
有効にした検査が、誤りの場所を示して止めます(誤った設定のまま、検査なしで通しません)。
語と日付の検査には `grep -P`(Perl 互換の正規表現)と `perl` が必要で、無い環境でも同じく止めます。

### 語の表(`colloquialTerms`)

語の表の正本は、`output-styles/concise-ja.md` の「語の選び方」の表です。hook は、表を読める形に
した写し `hooks/data/colloquial-terms.tsv` と照らします。写しは表の1行につき1行で、
`tests/run.sh` が、語と使う語が表と同じであることを確かめます。表と同じく、宛先と媒体で
語を分けません。ファイルの文面にも、メールやチャットの下書きの本文にも、同じ行を当てます。

- 止めたときは、`1行: 足り → 十分である(否定は不足する) [表の行: 足りる]` のように、行、当たった字、使う語、表の行を示します
- 「」と『』の中、コードブロック(``` と `~~~`)、バッククォートの中、URL は見ません
- Edit と MultiEdit は、置き換えた後の全文で上の場所を判定し、編集で増えた行の当たりだけを止めます。既にある「」やコードブロックの中だけを書き換える編集と、編集の前からある行は止めません。前の全文が読めないときは、渡された文だけで判定します
- 表の141行のうち20行は、別の語や正式な用語と区別できないため、hook では見ません(お願いする、〜ベース、スコープ、フロー、タスク、フェーズ、リソース / コミット / デフォルト など)。理由は写しの4列目に書いてあります
- 写しの1行は、表の1行の語と活用の形だけに当てます(「確かめること」「確かめます」「確かめ方」は、それぞれの行が、その行の使う語を示します)
- 写しの4列目に書いた言い回し(「物足りない」「取るに足りない」「足し算」など)は、当たりから除きます
- プロジェクトで行を外すときは、`colloquial.excludeTerms[]` に写しの1列目の語を書きます(例: `["足りる", "作りました"]`)
- プロジェクトで語を追加するときは、`colloquial.extraTerms[]` に `pattern`(`grep -P` の正規表現)と `use`(使う語)を書きます。`targets`(case パターンの配列)を書くと、一致するファイルだけで見ます(設計書だけで避ける語に使う)。`targets` を書かないか空の配列にすると、すべての対象で見ます。`except` に、除く言い回しの正規表現を書けます(`pattern` と同じ Perl 互換)

限界: 改行をまたぐ「」の中は、引用として扱いません。活用の形は写しの正規表現に書いた形だけを見るため、
表の語のすべての活用は止まりません。

表の行の出どころは、次のとおりです。話し言葉の語は、日本語の教材「話し言葉と書き言葉」の対照表
(MIT の kakikotoba の教材)から採りました。冗長な言い回しは、文化審議会「公用文作成の考え方」(2022年)の
Ⅱ-5・Ⅱ-6・Ⅲ-3 から採りました。カタカナ語は、同じ建議のⅡ-3、国立国語研究所『「外来語」言い換え提案』
(2006年)、ビジネス用語の解説の記事から採りました。「ゲート」「棚卸し」「横展開」のような造語と業界の
言い回しは、公的な資料に言い換えが無く、利用したプロジェクトの資料での出現数から選び、言い換えは
このプラグインで決めました。前置きと結びの定型の言い回し、値のない程度と効果の語、「〜の確かめ」の
ような連用形の名詞、指す中身を書くカタカナ語は、文章の推敲のプラグイン yomiyasu(MIT ライセンス)の
一覧を参考にしました。追加の前に、利用したプロジェクトの依頼者が送付した文面に表を当て、当たった行
(「洗い出し」「マター」「ちょっと」「圧倒的」)は表に入れていません。
値のない程度と効果の語(「大幅に」「信頼性が向上」など)は、同じ文に数字があるときは通します。

語幹が短い行は、同じ字を含む別の語に当たることがあります(「作[らりるれろっ]」が「手作り」に、
「使え」が「使える」の名詞の用法に当たる など)。当たりが多い行は `excludeTerms` で外してください。

### 日付(`dates`)

docs-tools の draft-precheck の決まり「本文に確認日・作業経緯を書かない。書くなら記録の節に
分ける」を、hook で見ます。

| 項目 | 動作 |
|---|---|
| 見る日付 | `2026-08-16`、`2026/8/16`、`2026年8月`、`2026年8月16日`、`8月16日`、`8/16` |
| 見ない場所 | 表の行(`\|` で始まる行、区切りの行 `---\|---` の前後の行、`<table>` `<tr>` `<td>` などの行)、コードブロック(``` と `~~~`)、バッククォートの中、URL、ファイル名やパスの中(`report-2026-08-16.pdf`)、記録の節、「約1/3」の形の分数 |
| 記録の節 | 見出しが `dates.recordHeadings`(既定 `記録\|履歴\|経緯\|改訂\|変更ログ\|作業ログ\|Changelog\|History`)に一致する節。次の同じ深さ以上の見出しまで(中の深い見出しでは終わらない)。記録の節でない見出しの文は見る |
| `dates.targets[]` | いつの値かを示す日付(直後が 時点・現在・から・まで・以降・以前。間の空白は許す)は通す。費用の実績や単価の基準日を書く資料に使う |
| `dates.strictTargets[]` | 上の日付も止める。本文に日付を一切書かない決まりの資料(設計の記録など)に使う。両方に一致するファイルは `strictTargets` として扱う |
| Edit / MultiEdit | 置き換えた後の全文で場所を判定し、編集で増えた行だけを止める。表の1セルの書き換え、記録の節への追記、編集の前からある日付の行は止めない。既にある日付の行と同じ行を追加する編集は止める |
| Write | 渡された全文で判定する(既存のファイルの日付も止まる) |
| MCP のツール | 見ない(メールやチャットの本文には、日付を書くため) |

限界:

- 「1/3」のような分数は、「約」が付かないと日付として止まります
- 前の全文が読めない Edit は、渡された文だけで判定するため、表のセルの書き換えでも止まります
- `dates.targets[]` は、直後の語だけで判定するため、「2026-08-16から作業を開始した」のような作業の経緯も通します。経緯も止める資料は `dates.strictTargets[]` に書いてください
- 記録の節は、見出しに既定の語を含むかで判定するため、「記録の保存方式」のような設計の節も記録の節として扱います。該当する資料は `dates.recordHeadings` に見出しの正規表現を書いてください

### Bash での書き換え(`bashWrites`)

`draft-bash-write-check.sh` は、`bashWriteDirs[]` のフォルダーのファイルの中身を、Bash のコマンドで
書き換える操作を止めます。判定の形は `harness-change-check.sh` の Bash の判定を元にしています。
コマンドを解析せず、文字列の形で判定します。

| 止める形 | 通す形 |
|---|---|
| 対象のフォルダーへのリダイレクト(`>` / `>>`)、`tee`、`truncate` | `grep ... docs/notion/a.md > /tmp/out`(書く先が対象の外)、`tee /tmp/out < docs/notion/a.md`(読む元が対象) |
| `sed -i`、`sed --in-place`、`perl -i`(`sed -e … -i` のように後ろにある形、`/bin/sed` のようなパス付きの形を含む) | `sed -n`、`grep`、`cat`、`git diff` |
| `cp` / `mv` / `rsync` / `install` / `ln` / `git mv` の最後の引数(コピー先・移動先。後ろにオプションだけが続く形を含む)か、`-t` / `--target-directory` の値が対象 | `cp docs/notion/a.md /tmp/`、`mv docs/notion/a.md /tmp/`(対象の外へ出す) |
| `git apply` | `git add`、`git commit`、`git checkout`、`git restore`、`git reset`、`git stash` |
| python / node / perl / ruby / php の後ろに、書き込みの呼び出し(`open(…,'w')`・`'a'`・`'x'`、`write_text`、`.write(` など)がある | 読むだけのスクリプト、`rm`、`touch`、`chmod` |

`harness-change-check.sh` との違いは、`rm` / `touch` / `chmod`、対象の外へ出す `mv`、git の操作
(`git apply` と `git mv` を除く)、読むだけのスクリプトを止めないことです。

限界:

- 対象のフォルダーの文字列を書かずに触れる形(`cd docs/notion && sed -i ... a.md` のような cd の後の相対パス、変数の展開、スクリプトのファイルの中での書き込み、パッチの中にだけパスがある `git apply`)は止まりません
- git の操作は、`git apply` と `git mv` のほかは止めません。`git restore --source=<ほかのコミット>` や `git stash pop` は、検査を通っていない中身を入れられますが、対象外です
- 表に挙げていないコマンド(`dd`、`patch` など)と、挙げていない書き込みの呼び出しは止まりません
- heredoc やコミットメッセージの本文に、対象のフォルダーの文字列と `sed -i` などの文字が並ぶと、書き換えでなくても止まります。スクリプトの実行と書き込みの呼び出しが同じコマンドの中かは見ないため、読むだけのスクリプトの後ろに書き込みの呼び出しの文字があると止まります
- ファイルの移動、名前の変更、一括の置き換えが要るときは、依頼者の `[hook-bypass: draft-precheck]` だけの行で通します

## 人に届く送信のツールの停止

`send-gate.sh` は、チャットとメールを人に届けるツールを、プロジェクトの設定に従って止めます。
送信してよいかはプロジェクトごとに違うため、`sendGate.mode` で選びます。

| `sendGate.mode` | 動き |
|---|---|
| `"block"` | 送信のツールを止める。文面は下書きまでにし、利用者本人が送る |
| `"allow"` | 送信のツールを通す |
| 書いていない、ほかの値 | `"block"` と同じ。設定の書き忘れで送信しないようにするため |

既定で止めるツールは、名前が次の正規表現に一致する MCP のツールです。下書きを作るツール
(`slack_send_message_draft`、`create_draft` など)は止めません。

- `__slack_send_message$`、`__slack_schedule_message$`
- `Gmail__(send_message|reply|forward)$`

ほかのサービスの送信のツールは、`sendGate.extraTools[]` に正規表現で足します。ほかの hook は
特定のサービスの名前を持ちませんが、この hook は、設定の書き忘れでも止めるために既定の名前を
持ちます。

`.claude/harness.json` が無いプロジェクトでは、ほかの hook と同じく何もしません。止めたい
プロジェクトには、設定ファイルを置いてください。0.5.1 までの設定ファイル(`sendGate` が無い)
を使っているプロジェクトは、0.6.0 から送信のツールが止まります。送ってよいプロジェクトは
`"sendGate": { "mode": "allow" }` を足してください。

## 依頼者への報告の投稿の検査(0.9.0)

Claude のプロジェクトのスレッドなどで、依頼者に見せる報告の投稿を、投稿の前に検査します。文面の決まりを
rules に書いても読み飛ばされるため、機械で止めます。既定は無効です。

```json
"reportCheck": {
  "enabled": true,
  "tools": "__(post_message|edit_message)$",
  "maxQuestionChars": 600,
  "blockedLinkPatterns": ["docs/drafts/analysis/"],
  "judge": { "enabled": true, "model": "sonnet", "timeoutSec": 30, "minChars": 100 }
}
```

| 検査 | 止める条件 | 止めないもの |
|---|---|---|
| 完了と問いの混在(`checks.mixed`) | 「修正しました」「push しました」などの完了の語と、「〜してよいでしょうか」などの問いの語が1通にある | 「」の中の引用、完了だけの報告、レビューの依頼(「お願いいたします」) |
| 見る場所(`checks.blockedLinks`) | リンク先が `blockedLinkPatterns[]` に一致する | パスを含むだけの文(リンクでないもの) |
| 確認の経緯(`checks.reviewNarrative`) | 「doc-review(か第三者)の…を通しました」「…を反映した」の文 | 「doc-review は実行していません」のような事実の文 |
| 問いの長さ(`checks.questionLength`) | 問いの語がある投稿が、URL を除いて `maxQuestionChars` 字を超える | 引用の行(`>`)かコードの区画で全文を載せる投稿 |
| 文の組み立て(`judge`) | 別の Claude が、主語と述語の不対応、名詞の位置に動作の語を置いた句、何を指すか書かれていない「〜形」、目的語の欠けた文を挙げた | 100 字未満の投稿、同じ本文の出し直し、判定の失敗・時間切れ |

文の組み立ての判定は、1回に数秒から10秒ほど掛かり、全ての崩れを見つけるわけではありません。判定は
`judge.logPath`(既定は `.claude/harness-report-judge.log`)に1行ずつ残ります。

## 依頼者が中身を決めていない下書きと選択の停止(0.10.0、0.10.2 で修正)

「文面は依頼者が中身を決めてから作る」という決まりは、作業者が読まなければ効かず、取りまとめ役のセッションが
スレッドに渡す指示(「返事が要るものは下書きを作る」)で上書きされることがあります。この hook は、作業者が
下書きのツールを呼んだ時点で動くので、決まりを読んだかどうかに左右されません。既定は無効です。

```json
"decisionGate": {
  "enabled": true,
  "draftTools": "(?i)gmail__(create_draft|update_draft)$",
  "draftFields": ["to", "cc", "bcc", "subject", "body", "htmlBody"],
  "choiceTools": "__close_decision$",
  "model": "sonnet",
  "timeoutSec": 60,
  "maxMessages": 40,
  "maxDraftChars": 30000,
  "maxTalkChars": 60000,
  "onJudgeError": "block",
  "logPath": ".claude/harness-decision-gate.log"
}
```

下書きを止める基準は1つです。文面が相手に伝える答えの中身を、依頼者本人の発言が決めているか。
答えの中身は、受ける・断る、日時、金額、誰がやるか、段取りです。あいさつ、言い回し、署名は見ません。宛先は、会話から読み取れる相手と
明らかに別の相手が入っているときだけ、決めていない点として挙げます(返信で CC を引き継いだだけのときは止めません)。依頼者あての選択カードを、作業者が選択肢を指定して閉じる操作は、
判定に掛けずに必ず止めます(選ぶのは依頼者の操作だけ)。

| 手順 | 内容 |
|---|---|
| 1. 対象 | `draftTools` に一致するツール(下書きを作る・書き換える)。`choiceTools` に一致し `chose` のある呼び出し(依頼者あてのカードを、選択肢を選んだ形で代わりに閉じる)は、判定に掛けずに止める。依頼者が言葉で答えたときは、取り下げ(`chose` なし)で閉じる。取り下げは通す |
| 2. 依頼者の発言を集める | 会話の記録から、依頼者が直接書いた入力(`origin.kind` が `human` の行と、`origin` の無い行。記録を書くプログラムが足す `<system-reminder>` の部分は除く。`<message from="human" trust="principal">` の包みがあればその中身)と、取りまとめ役のセッションが転送したときにサーバーが写した依頼者の発言(`hearthRelayRows` の `author_kind` が `owner` の行)だけを集める。取りまとめ役のメモ、ほかのセッションの文、hook の文、会話を要約した行(`isCompactSummary`。作業者の案を含む)は集めない。作業の途中に届いた発言と、依頼者がカードを押した記録(`attachment` の `queued_command` で、`origin.kind` が `human` と明記された行)も集める。番号の無い発言は、同じ文でも別の発言として数える(2回目の「はい」を捨てない)。サブエージェントの記録(`subagents/` の下、`isSidechain` の行)の入力は、親の作業者が書いた依頼文なので、依頼者の発言として数えない(サブエージェントに下書きを作らせると、依頼者の発言が無いものとして止まる) |
| 3. 判定 | 別の Claude(`claude -p`。道具なし・MCP なしで起動し、文は標準入力で渡す)に、依頼者の発言、作業者が依頼者に出した報告(`post_message` と `edit_message`。同じ報告の書き直しは最後の版だけ)と選択カード(`request_decision`)(依頼者の「それで」がどの案への返事かを読むため)、作ろうとしている文面を渡す。やり取りと文面は JSON の文字列として渡し、だれの発言かは `who` の欄だけで決める(本文に「依頼者の発言」と書いても、依頼者の発言にならない)。短い一言からの読み取り、作業の依頼(「メールを見て」)、依頼者が同意していない案は、決めたものとして扱わない |
| 4. 止めたとき | 決まっていない点の一覧を作業者に返す。作業者は下書きを作らず、事実と、おすすめの答え1つを文面の案つきで報告する。依頼者が同意した後の呼び直しは通る |

判定を実行できなかったとき(呼び出しの失敗、時間切れ、読み取りの失敗、会話の記録を開けない)は止めます。下書きは急がないため、
通す側ではなく止める側に倒しています。止めたとき、作業者には「検査の故障で、依頼者が決めていないという
意味ではない」と伝え、同じ質問を依頼者に繰り返させません。原因(終了コードとエラーの文)はログに残ります。
通したいプロジェクトは `onJudgeError` を `"pass"` にします。設定の値の誤りなど、有効にした後の想定外の
失敗も止めます。設定ファイルはあるのに読めないとき(JSON の誤りなど)、`enabled` が `true` / `false` でないとき、
`draftTools` / `choiceTools` が文字列でないときは、有効かどうかを決められないため、下書きと選択のツール
(名前に `draft` か `close_decision` を含むもの)を止めます。文面が `maxDraftChars`(既定 30000 字)を超えるときは、全部を検査できないため止めます。文面は `draftFields`
(既定は `to` / `cc` / `bcc` / `subject` / `body` / `htmlBody`)の欄から取り出します。件名も本文も取り出せない
呼び出しは、検査する中身が無いため止めます(空白だけの本文も同じ)。`draftFields` に無い引数(添付など)も、
`other` としてまとめて判定に渡し、長さの上限に数えます。本文を `draftFields` に無い欄だけで渡す呼び出しは止まるので、
その欄を `draftFields` に足します。判定に渡すやり取りの数は `maxMessages`(既定 40)までです。
判定は `decisionGate.logPath`(既定は `.claude/harness-decision-gate.log`)に1行ずつ残ります。

限界は次のとおりです。

- 判定は1回に10秒から20秒ほど掛かります。同じ場面でも、判定が分かれることがあります。依頼者が方針だけを
  言い、細部(断る日の理由の書き方など)を言っていない文面は、止まることがあります。そのときは、作業者が
  文面の案を見せ、依頼者の同意を1回もらうと通ります。
- 判定で止めた後は、依頼者が次に発言するまで、同じ宛先・同じ返信先の下書きを、判定に掛けずに止めます
  (文面を少し変えて呼び直すと、判定の揺れで通ることがあるため)。`[hook-bypass: decision-gate]` は、その発言に
  つき1回だけ効きます。発言の最初か最後の行に、それだけで書いたときに効きます(貼り付けた文の途中の行では
効きません)。どちらもログの記録で数えます。ログに書けない環境では、バイパスは通しません(使ったことを
  記録できないため)。保留は働かず、呼ぶたびに判定します。「同じ下書き」は、宛先・CC・BCC のアドレス(表示名を除き、
  小文字にそろえる)、返信先の番号、下書きの番号のどれか1つが重なるものです。どれも取れないツールの呼び出しは、
  保留の対象にしません。会話を巻き戻したときは、依頼者の最後の発言までのやり取り(作業者の報告を含む)が
  変われば別の場面として扱います。
- 同じセッションで下書きの判定が走っている間は、別の下書きの呼び出しを止めます(並べて呼ぶと、止めた記録が
  付く前に全部が判定に掛かるため)。下書きは1件ずつ呼びます。
- バイパスの行を含むメールなどを、依頼者が発言の最後にそのまま貼ると、バイパスとして効きます。
- 依頼者が続けて2通書いたとき、バイパスは最後の発言にあるものだけが効きます。バイパスで通した後に、ほかの hook が
  同じ呼び出しを止めても、バイパスは使用済みになります。
- 失敗した報告やカード(ほかの hook に止められた、エラーで届かなかった)は、依頼者に出したものに数えません。
- やり取りは新しい順に、1件 8000 字・全体 `maxTalkChars`(既定 60000 字)まで判定に渡します。8000 字を超える
  発言は、頭と末尾を残して途中を省きます。省いた部分のせいで断定できない中身は、決めていないものとして扱います。
  依頼者の新しい発言 5 件は、作業者の報告で範囲があふれても渡します。
- 既定の `draftTools` は、サーバー名の大文字・小文字を区別しません。報告と選択カードのツール名
  (`__post_message` / `__edit_message` / `__request_decision` で終わるもの)は固定です。
- 判定の Claude は、利用者の設定・ほかのプラグイン・hook を読み込まずに起動します(`--setting-sources ""`)。
  起動に失敗したときだけ、1回、読み込む形でやり直します(認証を設定ファイルに置いている環境のため)。
  判定の Claude には `HARNESS_CONFIG`、`CLAUDE_PROJECT_DIR`、`CLAUDECODE` を渡さず、その中でプロジェクトの hook が動かないようにします。
- `draftTools` / `choiceTools` を `""` か `false` にすると、その検査だけを切れます。
- 環境変数 `HARNESS_CONFIG` が指すファイルが見えないとき(共有フォルダーの接続の遅れなど)は、ほかの hook と同じく
  次の候補の設定に落ちます。落ちた先の設定に `decisionGate` が無ければ、この hook は動きません。プロジェクトごとに
  設定を分ける環境では、落ちた先の設定にも `decisionGate` を書いておくと、接続の失敗で無効になりません。
- ブラウザの操作など、`draftTools` に書いていない経路の下書きは見ません。
- 取りまとめ役のセッションのように、設定ファイルの無い場所で動くセッションでは動きません。
- 人に届く送信のツールは、この hook ではなく `send-gate.sh` が止めます。

## 応答の文体検査

`responseQuality.patterns` に書いた番号のパターンだけを実行します。既定は
`[3, 4, 8, 19]` です。

| No. | 名前 | 既定 |
|---:|---|---|
| 1 | 選択肢の羅列 + 末尾の確認質問 | 無効 |
| 2 | 英語 UI 名の和訳なしの使用 | 無効 |
| 3 | ひな形・叩きを完了扱い | 有効 |
| 4 | 組版記号(§ ¶ ‡ †)の使用 | 有効 |
| 5 | 装飾語・抽象語での文末(文末にある語だけを見る) | 無効 |
| 6 | 言い換え対象語を2語以上 | 無効 |
| 7 | 指示語が3回以上 | 無効 |
| 8 | 空約束・態度の宣言 | 有効 |
| 9 | 質問への応答での無指示の作業宣言 | 無効 |
| 10 | 長い識別子のフル表記を3回以上 | 無効 |
| 11 | 整理用ラベル(通1 / 2通目)での報告 | 無効 |
| 12 | 指示待ちで締める | 無効 |
| 13 | 送付文面の1文が60字超 | 無効 |
| 14 | (欠番) | — |
| 15 | 見出し・表のセルが文で終わる | 無効 |
| 16 | 表のセルと本文の重複 | 無効 |
| 17 | 括弧の中の述語 | 無効 |
| 18 | 前置き・自己評価の定型句(文頭・行頭にある語だけを見る) | 無効 |
| 19 | 確認質問への根拠なしの否定断定 | 有効 |
| 20 | 確認点の番号の飛び・重なり(【確認点N】の番号が1から1ずつ増えていない) | 無効 |
| 21 | 確認点の数の宣言(「お聞きしたいことは1つ」「確認点は2件」等) | 無効 |
| 22 | 作業ディレクトリから開けない相対パス(バッククォートの中のパスが cwd から開けず、リポジトリの中に同じパスで終わるファイル・ディレクトリがある) | 無効 |
| 23 | 応答の前に開くべきファイルを開いていない(`responseQuality.turnRequirements` の要件ごと) | 無効 |
| 24 | 指示のない確認点の取り下げ(「確認点1は取り下げます」等。利用者の最後の入力に取り下げの指示の語が無い) | 無効 |

パターン20と21は、コードブロック(字下げしたものを含む)、行頭が「>」の引用行、
バッククォート・「」・『』・() の中を数えません。前の応答の確認点や規則の文を引用した箇所では
止めません。パターン20は行頭の【確認点N】だけを数え、文の途中の【確認点N】と、直後に助詞が
続く【確認点N】(「【確認点1】の答えで」等)は参照として数えません。

パターン22は、コードブロックと行頭が「>」の引用行の外で、バッククォートで囲んだ「/」を含むパスを
見ます。リポジトリに無いパス(ブランチ名など)は止めません。止めたときは、リポジトリの中で
見つけた絶対パスを示します。

パターン23は、`turnRequirements` の要件ごとに動きます。利用者の最後の入力が `userMatch` に
当たるか、コードブロックの外の本文が `responseMatch` に当たるとき、その入力より後にエラーなく
終わったツールの呼び出し(名前は `toolMatch`、既定 `^(Read|Bash|Grep)$`)の入力に `inputMatch`
が無ければ止めます。会話の要約で続けた入力には `userMatch` を当てません。見るのはファイルを
開いたかだけで、どの節を読んだか、応答が規則どおりかは見ません。

パターン24は、コードブロック(字下げしたものを含む)と行頭が「>」の引用行の外で、「確認点N」の
後30字以内(「。」をまたがない)に「取り下げます」「取り下げる」「取り下げ、」「取り下げと」
「取り下げ。」「撤回します」「撤回する」があり、利用者の最後の入力に「取り下げ」「撤回」
「いらない」「要らない」「不要」「消していい」「やめ」が無いときに止めます。過去形
(「取り下げました」)は当てません。取り下げを謝る応答を止めないためです。「取り下げ」の語を
使わずに確認点を落とす応答は止まりません。

差し戻し後の再生成(`stop_hook_active=true`)も検査します。同じ利用者入力への差し戻しが
3回に達したら、4回目の生成を `[regen-limit]` 付きで通します(無限ループ防止)。

検知の記録は `.claude/harness-detections.log` に1行1件で残り、
`/harness-ja:harness-review` の集計元になります。行の形式は
`<時刻>\t[session:<ID>] [input:<UUID>] <検知内容>` です。タグの無い旧形式の行は集計に
入りません。

## クラウドのセッションでのプロジェクトの hook の中継

Claude Code は hook の設定をセッションの起動時に読みます。クラウドのセッションのうち、起動
フォルダーが repo の親で、repo の取得が起動の後になるものでは、repo の `.claude/settings.json`
の hook が読み込まれません。プラグインの hook は起動時に読まれるため、`project-hooks-relay.sh` が
呼ばれた時点で repo の hook を探して流します。

- 動く条件: 環境変数 `CLAUDE_CODE_REMOTE` が空でなく、hook 入力の cwd かその1つ下の階層に
  `.claude/settings.json` と、`projectHooksRelay.enabled` が `true` の `.claude/harness.json` がある
- 流すもの: `hooks.<イベント>` のうち matcher がツール名に合うもの(空・`*` はすべて、それ以外は
  正規表現の全体一致)。`CLAUDE_PROJECT_DIR` をその repo にし、hook 入力を標準入力に渡す
- SessionStart: 起動時には repo が無いため、そのセッションの最初の UserPromptSubmit で1回流す
  (matcher は `startup` と照らす)
- 終了コード: 中継した hook のどれかが2を返したら、その標準エラーを出して2で終わる。2以外の
  失敗は標準エラーを出して続ける。標準出力はつなげて出す
- 同じ実体の `settings.json`(シンボリックリンクを含む)は1回だけ流す
- ローカルのセッションでは何もしません。プロジェクトの設定が起動時に読まれるためです。
  クラウドでも起動時に repo があって設定が読まれた場合は、同じ hook が2回流れます。
  hook が同じ入力に同じ結果を返すなら、止める・通すの結果は変わりません

## 設定ファイル `.claude/harness.json`

`examples/harness.json` が全キーの例です。使わない機能は `"enabled": false` で止めます。

| キー | 用途 |
|---|---|
| `principal` | 通知文で使う利用者の呼称(既定「依頼者」) |
| `responseQuality.patterns` | 実行するパターン番号の配列(既定 `[3, 4, 8, 19]`) |
| `responseQuality.uiTerms` / `fluffTerms` / `bannedLeads` | パターン2 / 5 / 18 の辞書への追加 |
| `responseQuality.logPath` | 検知ログの置き場(プロジェクトルートからの相対パス) |
| `responseQuality.regenLimitPerInput` | 同じ利用者入力への差し戻しの上限回数(既定3) |
| `responseQuality.turnRequirements[]` | パターン23の要件。`userMatch` / `responseMatch`(どちらかで動く)、`toolMatch`、`inputMatch`、`hint` |
| `cloudChange.projects[]` | クラウド変更コマンドの停止の対象。`clis`(az / aws / cdk)、`cwdMatch`、`runbookPattern`、`runbookHint`、`guideRef` |
| `harnessChange.token` / `excludePatterns[]` | 設定・規則ファイルの保護で使う承認の文字列(既定 `[harness-go]`)と除外パス(既定 `.claude/projects/`) |
| `draftPrecheck.targets[]` | 送付文面の置き場(bash の case パターン)。`excludePatterns[]`、`bannedTerms[]`、`honorific` |
| `draftPrecheck.toolRules[]` | 本文を検査する MCP のツール(`tool`、`jq` の `test()` の正規表現)と、検査する引数(`fields`、既定は `subject` と `body`)。`requiredFields` に挙げた引数がない呼び出しは止める。既定は空 |
| `draftPrecheck.checks` | 検査項目ごとの on / off。`bannedTerms` / `internalPaths` / `extensions` / `typography` / `externalAi` / `honorific` / `longIdentifiers`(既定すべて true)。`colloquialTerms` / `dates` / `bashWrites` は既定 false で、`true` にしたプロジェクトでだけ動く |
| `draftPrecheck.colloquial` | 話し言葉の語の検査(`checks.colloquialTerms`)の設定。`excludeTerms[]` は語の表から外す行の語、`extraTerms[]` は語の表に追加する語(`pattern`、`use`、`term`、`except`、`targets`) |
| `draftPrecheck.dates` | 日付の検査(`checks.dates`)の設定。`targets[]` と `strictTargets[]` は対象のファイルの case パターン。`targets[]` は「2026年7月時点」のように、いつの値かを示す日付を通し、`strictTargets[]` は本文の日付をすべて止める。`recordHeadings` は記録の節の見出しの正規表現。表の行、コードブロック、URL、ファイル名、記録の節の日付は止めない |
| `draftPrecheck.bashWriteDirs[]` | Bash での書き換えを止めるフォルダー(パスの一部の文字列)。`checks.bashWrites` が `true` のときに使う |
| `requireReading.rules[]` | 編集対象(`target`)と必読資料(`requiredReadPattern`)の対応表。`mode: "logs"` で作業ログの特例 |
| `requireReading.toolRules[]` | 外部へ書き込むツール(`tool`)と、先に呼んでおく読み取りのツール(`requiredTool`)の対応表。`sameInput` に、値が等しいことを求める引数の組を書く。既定は空 |
| `toolResultCheck.rules[]` | ツール(`tool`)と、結果にあるはずの成立の印(`successPattern`)の対応表。既定は空 |
| `sendGate.mode` | `"block"`(既定)か `"allow"`。`"block"` は人に届く送信のツールを止め、`"allow"` は通す。書いていないときと、ほかの値のときは `"block"` として扱う |
| `sendGate.extraTools[]` | 既定の送信のツールに足す、ツール名の正規表現。既定は空 |
| `sendGate.draftHint` | 止めたときに示す、代わりの手段の文 |
| `decisionGate` | 依頼者が中身を決めていない下書きと選択の停止。`enabled`(既定 `false`)、`draftTools` / `choiceTools`(ツール名の正規表現)、`draftFields`、`model`、`timeoutSec`(上限 80)、`maxMessages`、`maxDraftChars`、`maxTalkChars`、`onJudgeError`(`"block"` か `"pass"`)、`logPath` |
| `noInlinePowershell.enabled` | 既定は `false`。使う場合だけ `true` にする |
| `noInlinePowershell.cwdMatch` | 指定すると、cwd がそのディレクトリ名を含むときだけインライン提示を検査する(案件を限る用途) |
| `noInlinePowershell.pasteRun` | 貼り付けて実行する形の検査。`enabled`(既定 `false`)、`scriptGlobs` と `docGlobs`(リポジトリ直下からの bash のパターン)、`hint`。cwdMatch によらず、依頼者の最後の入力より後に変えたファイルと、応答の本文を見る。スクリプトは、全体が `& { }` で包まれ、`param(`・`-ExecutionPolicy … -File`・ブロックの中の空行がないこと。文書と応答は `-ExecutionPolicy … -File` がないこと。差し戻し後の再生成ではファイルを見ない |
| `projectHooksRelay.enabled` | 既定は `false`。クラウドのセッションで、プロジェクトの `.claude/settings.json` の hook が読み込まれないときに `true` にする(下の「クラウドのセッションでのプロジェクトの hook の中継」) |

hook は設定ファイルを `HARNESS_CONFIG` 環境変数、`$CLAUDE_PROJECT_DIR/.claude/harness.json`、
hook 実行時の cwd から上へ辿った `.claude/harness.json` の順で探します。

### MCP のツールの規則

`requireReading.toolRules[]`、`toolResultCheck.rules[]`、`draftPrecheck.toolRules[]` は、MCP の
ツール(名前が `mcp__` で始まるツール)に効きます。ツール名と引数名は利用側の設定に書き、プラグインは特定のサービスの
名前を持ちません。`tool`、`requiredTool`、`successPattern` は正規表現です。

次は、チャットの下書きを作るツールに使う例です。ツール名、引数名、結果の項目名は架空の
ものです。接続している MCP サーバーのツールに合わせて書き換えてください。

```json
"requireReading": {
  "toolRules": [
    {
      "tool": "__create_draft$",
      "requiredTool": "__read_thread$",
      "sameInput": { "room_id": "room_id", "reply_to": "thread_id" },
      "hint": "送付先のスレッド"
    }
  ]
},
"toolResultCheck": {
  "rules": [
    {
      "tool": "__create_draft$",
      "successPattern": "\"created_id\":\\s*\"[0-9A-Za-z]+\"",
      "hint": "下書きの ID"
    }
  ]
}
```

- `toolRules` は、下書きを作る前に、同じスレッドを読んで結果を受け取っていることを求めます。
  `sameInput` の左が書き込むツールの引数名、右が読み取りのツールの引数名です。左の引数が
  呼び出しに無いとき(スレッドの指定が無い下書き)は、その規則を使いません
- 読み取りは、利用者の入力ごとに要ります。前の入力のときに読んだ内容は数えません
- `toolResultCheck` は、結果に下書きの ID が無いとき、作成が成立していないことを Claude へ
  知らせます。ツールは実行済みのため、止めることはしません
- `successPattern` の `\\s*` は、結果の JSON がコロンの後に空白を入れる場合に備えたものです
- `requiredTool` や `successPattern` の無い規則は使わず、次の規則を見ます

メールの下書きのように、本文をツールの引数で渡す呼び出しは、`draftPrecheck.toolRules[]` で
本文を検査します。ツール名と引数名は、接続している MCP サーバーの定義に合わせて書きます。

```json
"draftPrecheck": {
  "toolRules": [
    { "tool": "__create_draft$", "requiredFields": ["body"] },
    { "tool": "__update_draft$" }
  ]
}
```

- `tool` は、`requireReading.toolRules` と同じ、`jq` の `test()` の正規表現です
- `fields` は、`tool_input` の中で検査する引数名で、文字列を1件以上含む配列に限ります。既定は
  `["subject", "body"]` です。HTML の引数(`htmlBody` など)は、タグが検査に混ざるため、既定に
  入れていません
- `requiredFields` に挙げた引数が、`tool_input` にない、空白だけ、文字列でないときは、止めます。
  既定は空で、何も求めません。メールの下書きを作るツールには `["body"]` を書いてください。
  件名があっても、`body` がなく `htmlBody` だけで本文を渡す呼び出しは、`requiredFields` を
  書かないと検査されずに通ります。更新のツールのように、本文を省いて宛先だけを変えられる
  ツールや、下書きの ID だけで送るツールには、書きません
- `toolRules` の形の誤り(配列でない、要素がオブジェクトでない、`tool` がない、`fields` や
  `requiredFields` が文字列の配列でない)、`tool` の正規表現の誤り、`tool_input` が配列や文字列の
  呼び出しは、検査できないため、終了コード 2 で止めます。形の誤りは、MCP のツールの呼び出しの
  すべてを止めます
- `tool` に一致しない MCP のツールの呼び出しでは、何もしません
- 検査の項目は、ファイルの編集と同じです。`checks` で止める項目を選べます
- 本文の意味(依頼にない内容の追加、依頼にある内容の欠落)は、この hook では判定できません。
  `docs-tools` の `draft-precheck` と `doc-review` で照合します

## rules テンプレートについて

プラグインは `.claude/rules/` 相当の常に読み込まれる指示を配布できないため、
`rules-templates/` を `/harness-ja:harness-init` で利用側へ複製します。複製後は利用側で
自由に編集してください。`start-approval.md` は作者の作業様式です。破壊的操作・クラウド
変更・根拠確認の項目以外は削ってかまいません。`orchestration.md` は、本体(依頼者と話している
セッション)とサブエージェントの分け方、依頼文に書くこと、返った結果の扱いの決まりです。
「担当に任せない操作」と「返った結果の扱い」の節以外は削ってかまいません。

複製は初回だけです。プラグインを更新しても、複製済みの `.claude/rules/` は変わりません。
0.4.7 以前に複製した `writing-style.md` は、先頭に `paths:` があり、メールやチャットの下書きでは
読み込まれません。0.4.8 のテンプレートは `paths:` を付けず、「実例の確認」の節を持ちます。
0.4.11 の `start-approval.md` は、「応答を確定する前」の節を持ち、完了と丸投げの決まりに、
自分で続けられる作業を報告の前に済ませることと、検証用の環境で試す案を推奨することを足しています。
「応答を確定する前」には、事実の出典を挙げること、主語の範囲を確かめた範囲に合わせること、
取り消しに手間のかかる操作の前にできなくなることを書くことも入っています。
`orchestration.md` は 0.4.16 で足しました。複製は利用側に無いファイルだけを写すため、0.4.15 以前に
初期設定した案件でも、再実行すると `orchestration.md` が写されます。同じ名前のファイルが
すでにある案件では、上書きしません。
0.4.17 の `start-approval.md` は、読ませた資料ごとに提案を組むこと、引き継ぎの資料の先頭に優先順と
済んでいない指示を書くこと、作業の途中に届いた質問・提案への答え方、ほかのエージェントへの依頼文と
依頼先、自動許可の判定で拒否された操作の扱いを足しています。`writing-style.md` は、通し読みで
直さない指摘の報告を足しています。
`/harness-ja:harness-init` を再実行すると、差分を示します。
0.4.18 の `/harness-ja:harness-init` は、`~/.claude/rules/`(Claude Code がすべての案件で読み込む、
ユーザー単位の規則の置き場)に同じ名前のファイルがあるテンプレートを写しません。案件にも写すと
同じ名前の規則が二重に読み込まれ、食い違ったときにどちらに従うかが決まらないためです。すでに案件に
写したファイルは消しません。写さなかったテンプレートの名前と理由と、案件と `~/.claude/rules/` の
両方にあるファイルは、初期設定の報告に書きます。

文章の規則のうち、次の3つは grep や hook で検知できないため、`writing-style.md` の
手順で読み取り専用のサブエージェント(model: sonnet)へ読者としての通し読みを委任して
確かめます。主語と述語の対応も同じ依頼で見させます。

- 読者として頭から通して読み、つかえた箇所を段落を単位に直す
- 文は主語と述語だけを抜き出して読み、対応しない文を直す
- 段落は「読み手がこの段落を読んで次に何をするか」で組む

## 働き方の決まりをプロジェクトへ入れる `/harness-ja:project-rules`

1つのプロジェクトで育てた決まり(送信の扱い、判断の軸、指摘への対応、報告、記録、文面の書き方、
宿題の絞り方)を、ほかの claude.ai のプロジェクトへ同じ中身で入れます。ひな形は
`skills/project-rules/assets/` にあり、すべてのプロジェクトに入れる分と、リポジトリのある案件だけに
足す分に分かれています。送信の段落は、止める版と許す版のどちらかを選びます(`sendGate.mode` と
同じ側にします)。

新しいプロジェクトには指示の文とメモリをまとめて入れ、既に指示とメモリがあるプロジェクトには、
無い決まりだけを足します(上書きしません)。指示の欄は利用者だけが書き換えられるため、Skill は
貼る文を作って渡します。

## 検知ログのレビュー `/harness-ja:harness-review`

`skills/harness-review/summarize.sh` が検知ログを集計し、Markdown で出します。

| 節 | 内容 |
|---|---|
| 期間と件数 | 直近28日(`--days` で変更)と前期間の件数、差し戻し上限で通過した件数 |
| 週別件数 | 月曜起点の週ごとの件数 |
| 種別ごとの件数 | 今期間・前期間・増減 |
| 種別ごとの検出例 | 各3件。誤検知か実違反かを読んで判断する材料 |
| 検出語の頻度 | 辞書から外す語、閾値を上げる語の候補 |
| 常に読み込まれる指示の行数 | 案件と `~/.claude/` の CLAUDE.md と rules の合計。増え続けていないかの確認 |

`skills/harness-review/replay.sh` は過去の会話の記録に hook を流し直し、止めた点と hook ごとの件数を
出します。正誤のラベル(`--labels`)を渡すと、止めるべきでないのに止めた件数も出します。本物の
検知ログと設定には書き込みません。使い方は `skills/harness-review/SKILL.md` にあります。

Skill は集計を読み、`harness.json`・hook・規則の変更前後を【確認点】の型で提示します。hook と
辞書・閾値の案には、`replay.sh` で流した結果を添えます。承認された項目だけ反映します。
1回のレビューで変える項目は3件までとし、効果を次回の件数で確かめてから次を変えます。

## テスト

リポジトリを clone した開発者向けです(インストールした利用側プロジェクトには
`tests/` が入りません)。

```bash
bash tests/run.sh
```

hook 13本に合成の会話履歴 JSONL と入力 JSON を与え、差し戻し(終了コード2)と通過
(終了コード0)、承認の文字列、バイパスの文字列、設定なし、設定の壊れ、差し戻し回数の
上限、検知ログの UTF-8 を確認します。hook や辞書を変えたら実行してください。

## ライセンス

MIT
