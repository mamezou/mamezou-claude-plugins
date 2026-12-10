#!/usr/bin/env bash
# report-check.sh と report-judge.py の合成入力テスト。使い方: bash tests/report-check.test.sh
# report-judge.py は claude を呼ばず、HARNESS_REPORT_JUDGE_CMD の仮の判定を使う。
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rc="$here/hooks/report-check.sh"; rj="$here/hooks/report-judge.py"
ng=0; tmp=$(mktemp -d); p="$tmp/p"; mkdir -p "$p/.claude"
cat > "$p/.claude/harness.json" <<'JSON'
{"reportCheck":{"enabled":true,"blockedLinkPatterns":["docs/drafts/analysis/"],"judge":{"enabled":true}}}
JSON
export CLAUDE_PROJECT_DIR="$p" HARNESS_REPORT_JUDGE_DIR="$tmp/state"; unset HARNESS_CONFIG HARNESS_REPORT_JUDGE
post() { jq -cn --arg s "$1" --arg t "${2:-mcp__hearthbot__post_message}" '{session_id:"s1",tool_name:$t,tool_input:{text:$s}}'; }
run() { # 名前 期待 入力
  local got; printf '%s' "$3" | bash "$rc" >/dev/null 2>&1; got=$?
  if [ "$got" = "$2" ]; then echo "OK $1"; else echo "NG $1 期待 $2 実際 $got"; ng=$((ng+1)); fi
}
long=$(printf '要点の文です。%.0s' $(seq 1 90))
run mix           2 "$(post '構成図の列名を修正しました。PNG の出力を行ってよいでしょうか。')"
run mix_push      2 "$(post 'main に push しました。節を削除してよいでしょうか。')"
run done_only     0 "$(post '列名を修正し、main に push しました。')"
run ask_only      0 "$(post 'この手順で進めてよいでしょうか。')"
run review_req    0 "$(post '手順書を書き替えました。レビューをお願いいたします。')"
run mix_quote     0 "$(post '「削除してよいですか」への答え: 削除しました。')"
run link_analysis 2 "$(post '見る場所: [分析](https://example.com/x/docs/drafts/analysis/59.md)')"
run link_runbook  0 "$(post '見る場所: [手順書](https://example.com/x/docs/reference/50.md)')"
run review_done   2 "$(post '推奨は doc-review の照らし合わせを通しました。')"
run review_fact   0 "$(post 'doc-review は実行していません。')"
run long_ask      2 "$(post "この手順で進めてよいでしょうか。${long}")"
run long_done     0 "$(post "手順書を作成しました。${long}")"
run long_quote    0 "$(post "この文面で下書きを作成してよいでしょうか。
> ${long}")"
run other_tool    0 "$(post "この手順で進めてよいでしょうか。${long}" mcp__x__other)"
echo '{"reportCheck":{"enabled":false}}' > "$tmp/off.json"
HARNESS_CONFIG="$tmp/off.json" run disabled 0 "$(post "この手順で進めてよいでしょうか。${long}")"
echo '{broken' > "$tmp/bad.json"
HARNESS_CONFIG="$tmp/bad.json" run broken 2 "$(post 'こんにちは。')"
# report-judge.py
body=$(printf '通知のルールは、要求を4つに振り分けます。通知するのは、誤検知の候補と人が判定の2つです。%.0s' 1 2 3)
NGCMD="echo '{\"ok\": false, \"issues\": [{\"text\": \"人が判定の2つ\", \"type\": 2}]}' #"
OKCMD="echo '{\"ok\": true, \"issues\": []}' #"
runj() { # 名前 期待 判定のコマンド 入力
  local got; printf '%s' "$4" | HARNESS_REPORT_JUDGE_CMD="$3" python3 "$rj" >/dev/null 2>&1; got=$?
  if [ "$got" = "$2" ]; then echo "OK $1"; else echo "NG $1 期待 $2 実際 $got"; ng=$((ng+1)); fi
}
runj j_ng_first   2 "$NGCMD" "$(post "$body")"
runj j_ng_second  2 "$NGCMD" "$(post "$body")"
runj j_resubmit   0 "$NGCMD" "$(post "$body")"
BRACECMD="echo '前置き {無関係} {\"ok\": false, \"issues\": [{\"text\": \"波括弧混在\", \"type\": 1}]}' #"
runj j_extra_brace 2 "$BRACECMD" "$(post "${body}テスト")"
runj j_ok         0 "$OKCMD" "$(post "${body}。")"
runj j_short      0 "$NGCMD" "$(post '承知しました。')"
runj j_bad_json   0 "echo not-json #" "$(post "${body}!")"
runj j_cmd_fail   0 "exit 1 #" "$(post "${body}?")"
runj j_other_tool 0 "$NGCMD" "$(post "${body}、" mcp__x__other)"
HARNESS_REPORT_JUDGE=1 runj j_recursion 0 "$NGCMD" "$(post "${body}…")"
echo '{"reportCheck":{"enabled":true}}' > "$tmp/nojudge.json"
HARNESS_CONFIG="$tmp/nojudge.json" runj j_disabled 0 "$NGCMD" "$(post "${body}・")"
grep -q NG "$p/.claude/harness-report-judge.log" && echo "OK j_log" || { echo "NG j_log"; ng=$((ng+1)); }
rm -rf "$tmp"; echo "NG の数: $ng"; exit $ng
