#!/bin/bash
# 定時更新の手順1b：毎時取得（fetch-hourly）を手動で起動し、終わるまで待って最新を取り込む。
# GitHub の定時起動は間引かれることがあるため（2026-12-08 から1日数回しか起動しない日が続いた）。
# 失敗しても止めない（保存済みのデータで予想を続け、手順4の点検で新しさを数える）。
# 使い方： bash engine/wake_hourly.sh   （リポジトリの一番上で実行）
REPO=naoki6154-jpg/xrp-forecast
WF=fetch-hourly.yml
T0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
if ! gh api -X POST "repos/$REPO/actions/workflows/$WF/dispatches" -f ref=main >/dev/null 2>&1; then
  echo "WAKE=起動できず（保存済みのデータで続ける）"; exit 0
fi
for i in $(seq 1 30); do
  sleep 10
  S=$(gh api "repos/$REPO/actions/workflows/$WF/runs?event=workflow_dispatch&per_page=5" \
      --jq "[.workflow_runs[] | select(.created_at >= \"$T0\")] | last | if . == null then \"\" else .status + \" \" + (.conclusion // \"\") end" 2>/dev/null)
  case "$S" in
    "completed success") git pull -q --rebase; echo "WAKE=成功（$(( i * 10 ))秒）"; exit 0 ;;
    completed*) git pull -q --rebase; echo "WAKE=実行は終わったが結果は ${S#completed }（保存済みのデータで続ける）"; exit 0 ;;
  esac
done
git pull -q --rebase
echo "WAKE=5分待っても終わらず（保存済みのデータで続ける）"
exit 0
