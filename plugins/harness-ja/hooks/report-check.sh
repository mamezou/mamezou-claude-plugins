#!/bin/bash
# 依頼者に見せる報告の投稿を、投稿の前に機械で検査する hook (PreToolUse, matcher=mcp__.*)
#
# 報告の投稿のツール (既定は Claude のプロジェクトのスレッドの post_message・edit_message) の本文に、
# 次のどれかがあれば止める。「」の中の引用は見ない。
#   1. 完了の報告と判断の問いが1通にある (完了と判断は別の投稿にする)
#   2. 分析とレビューの資料を、依頼者の見る場所にしたリンク (reportCheck.blockedLinkPatterns)
#   3. doc-review や第三者の確認を「通した」「反映した」と書いた文 (確認の経緯は問われたときに答える)
#   4. 問いの投稿が URL を除いて reportCheck.maxQuestionChars 字を超える。引用の行 (>) かコードの区画で
#      全文を載せる投稿は除く (文面の承認を頼むとき)
#
# 設定 (.claude/harness.json。既定は無効):
#   reportCheck.enabled               true で有効
#   reportCheck.tools                 対象のツール名の正規表現 (jq の test())。既定は __post_message$ と __edit_message$
#   reportCheck.textField             本文のフィールド名。既定は text
#   reportCheck.maxQuestionChars      問いの投稿の字数の上限。既定は 600。0 で検査しない
#   reportCheck.blockedLinkPatterns[] 見る場所にしてはいけないリンク先の正規表現。既定は空
#   reportCheck.checks.mixed / blockedLinks / reviewNarrative / questionLength   個別の検査を false で止める
#   設定ファイルが無ければ何もしない。設定ファイルが JSON として読めなければ止める
#
# 文の組み立て (主語と述語の不対応など) の判定は、別の hook report-judge.py が行う (reportCheck.judge)。

set -euo pipefail
export LC_ALL=C.UTF-8
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/config.sh"
input=$(cat)
harness_load_config "$input"
[[ -n "$HARNESS_CONFIG_PATH" ]] || exit 0
harness_config_guard pre
cfg_enabled_optin '.reportCheck' || exit 0

tool=$(printf '%s' "$input" | jq -r '.tool_name // empty')
tools=$(cfg '.reportCheck.tools' '__(post_message|edit_message)$')
printf '%s' "$tool" | jq -Rre --arg re "$tools" 'test($re)' >/dev/null 2>&1 || exit 0
field=$(cfg '.reportCheck.textField' 'text')
text=$(printf '%s' "$input" | jq -r --arg f "$field" '.tool_input[$f] // empty')
[[ -n "$text" ]] || exit 0

mix=$(printf '%s' "$text" | sed -E 's/「[^」]*」//g')
askre='(てよいでしょうか|てよいですか|てもよいでしょうか|よろしいでしょうか|しますか[？?]|てよいか)'
asks=0; printf '%s' "$mix" | grep -qE "$askre" && asks=1

if cfg_flag '.reportCheck.checks.mixed' true && [[ $asks -eq 1 ]] \
   && printf '%s' "$mix" | grep -qE '(push ?しました|プッシュ済み|完了しました|反映しました|削除しました|移動しました|登録しました|終えました|修正しました|取り込みました|書き替えました|書き換えました)'; then
  printf '[報告: 完了と問いの混在] 完了の報告と判断の問いが1通にあります。完了の報告と判断は別の投稿にしてください。\n' >&2
  exit 2
fi
if cfg_flag '.reportCheck.checks.blockedLinks' true; then
  while IFS= read -r pat; do
    [[ -n "$pat" ]] || continue
    if printf '%s' "$text" | grep -qE "\\]\\([^)]*${pat}"; then
      printf '[報告: 見る場所] 依頼者に読むことを求めない資料 (%s) を見る場所にしています。見る場所は依頼者が読む資料にし、判断に要る中身は本文に書いてください。\n' "$pat" >&2
      exit 2
    fi
  done < <(cfg_list '.reportCheck.blockedLinkPatterns[]?')
fi
if cfg_flag '.reportCheck.checks.reviewNarrative' true \
   && printf '%s' "$mix" | grep -qE '(doc-review|第三者)[^。]*(を通し|を通った|反映した|反映しました)'; then
  printf '[報告: 確認の経緯] doc-review や第三者の確認を通したことを本文に書いています。確認の経緯は報告に並べず、問われたときに答えてください。\n' >&2
  exit 2
fi
max=$(cfg '.reportCheck.maxQuestionChars' '600')
if cfg_flag '.reportCheck.checks.questionLength' true && [[ "$max" -gt 0 && $asks -eq 1 ]] \
   && ! printf '%s\n' "$text" | grep -qE '^(>|```)'; then
  plain=$(printf '%s' "$text" | sed -E 's#https?://[^) ]+##g')
  if [[ "${#plain}" -gt "$max" ]]; then
    printf '[報告: 長い問い] 問いの投稿が %s 字です (URL を除く)。問い・推奨・理由の1文、何の件かと要点、見る場所に絞り、%s 字以内にしてください。\n' "${#plain}" "$max" >&2
    exit 2
  fi
fi
exit 0
