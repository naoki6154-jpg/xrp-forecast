#!/bin/bash
# Google Cloud Shell で1回だけ実行する設定スクリプト。
# GitHub Actions の毎時の取得（fetch-hourly：毎時5分、refflow：毎時35分）を、
# Google Cloud Scheduler（東京）から毎時起動する。GitHub 側の定時起動は間引かれることがあるため（2026-12-08〜）。
# GitHub 側の定時起動（cron）はそのまま残すので、両方から起動されても、同じ時間のデータが重なるだけで害はない。
#
# 必要なもの：GitHub の細かい権限の鍵（fine-grained token）。対象は xrp-forecast だけ、権限は Actions の Read and write だけ。
# 鍵は Secret Manager の github-dispatch から読むか、実行中に貼り付けてもらう。画面やファイルには出さない。
# 使い方： cd ~/xrp-forecast && git pull -q && bash cloud/scheduler/setup.sh
set -euo pipefail
PROJECT=xrp-forecast
REGION=asia-northeast1   # 東京
REPO=naoki6154-jpg/xrp-forecast
API=https://api.github.com/repos/$REPO/actions/workflows

echo "=== 1/4 プロジェクトを選択し、Cloud Scheduler を有効化（1分ほど） ==="
gcloud config set project "$PROJECT" --quiet
gcloud services enable cloudscheduler.googleapis.com secretmanager.googleapis.com --quiet

echo "=== 2/4 GitHub の鍵を確認 ==="
# スマホでは端末への貼り付けがうまくいかないことがあるため、先に Secret Manager（名前 github-dispatch）に
# 画面の入力欄から鍵を保存しておけば、ここではそれを読む。無ければ貼り付けてもらう。
SECRET=github-dispatch
if gcloud secrets describe "$SECRET" >/dev/null 2>&1; then
  GH_TOKEN=$(gcloud secrets versions access latest --secret="$SECRET" | tr -d '[:space:]')
  echo "Secret Manager の $SECRET に保存された鍵を使います。"
else
  echo "GitHub で作った鍵（github_pat_ で始まる文字列）を貼り付けて Enter を押してください。画面には表示されません。"
  read -rs GH_TOKEN; echo
  GH_TOKEN=$(printf '%s' "$GH_TOKEN" | tr -d '[:space:]')
fi
case "$GH_TOKEN" in github_pat_*) ;; *) echo "github_pat_ で始まる鍵ではないので中止しました。"; exit 1 ;; esac
code=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $GH_TOKEN" \
  -H "Accept: application/vnd.github+json" "$API/fetch-hourly.yml")
if [ "$code" != "200" ]; then
  echo "鍵で xrp-forecast を読めませんでした（応答 $code）。対象のリポジトリと権限を確かめてください。"; exit 1
fi
echo "鍵は使えます。"

echo "=== 3/4 毎時の起動を登録 ==="
HEADERS="Authorization=Bearer $GH_TOKEN,Accept=application/vnd.github+json,User-Agent=xrp-forecast-scheduler,Content-Type=application/json"
make_job() {
  local name=$1 wf=$2 sched=$3 desc=$4
  local common=(--location "$REGION" --schedule "$sched" --time-zone "Asia/Tokyo"
    --uri "$API/$wf/dispatches" --http-method post --message-body '{"ref":"main"}'
    --attempt-deadline 30s --max-retry-attempts 2 --description "$desc" --quiet)
  if gcloud scheduler jobs describe "$name" --location "$REGION" >/dev/null 2>&1; then
    gcloud scheduler jobs update http "$name" "${common[@]}" --update-headers "$HEADERS" >/dev/null
    echo "更新：$name（$sched）"
  else
    gcloud scheduler jobs create http "$name" "${common[@]}" --headers "$HEADERS" >/dev/null
    echo "登録：$name（$sched）"
  fi
}
make_job xrp-fetch-hourly fetch-hourly.yml "5 * * * *"  "XRP予想：毎時取得（fetch-hourly）を毎時5分に起動"
make_job xrp-refflow      refflow.yml      "35 * * * *" "XRP予想：テイカー売買比率（refflow）を毎時35分に起動"
unset GH_TOKEN HEADERS

echo "=== 4/4 動作確認（毎時取得を1回だけ今すぐ起動） ==="
T0=$(date -u +%Y-%m-%dT%H:%M:%SZ)
gcloud scheduler jobs run xrp-fetch-hourly --location "$REGION" --quiet
sleep 20
found=$(curl -s "$API/fetch-hourly.yml/runs?event=workflow_dispatch&per_page=5" | python3 -c '
import json,sys
t0=sys.argv[1]
runs=[r for r in json.load(sys.stdin).get("workflow_runs",[]) if r["created_at"]>=t0]
print("OK" if runs else "NG")' "$T0")
if [ "$found" = "OK" ]; then
  echo "OK：GitHub で毎時取得が起動しました。"
else
  echo "まだ起動が見えません。1〜2分後に GitHub の Actions 画面で fetch-hourly に新しい実行があるか確かめてください。"
fi
echo
echo "登録されている予定の一覧："
gcloud scheduler jobs list --location "$REGION" --format="table(name.basename(),schedule,timeZone,state)"
echo
echo "終わりました。鍵の値はチャットに貼らないでください。"
echo "鍵の期限が近づいたら、GitHub で作り直して、このスクリプトをもう一度実行すれば差し替わります。"
