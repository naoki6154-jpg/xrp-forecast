# 毎時の取得を Google Cloud Scheduler から起動する

GitHub Actions の定時起動（cron）は、2026-12-08 から毎時のワークフロー（fetch-hourly・refflow）が1日1〜6回しか起動しなくなった（実行されれば毎回成功。起動そのものが間引かれている）。
そこで Google Cloud Scheduler（東京、プロジェクト xrp-forecast）から、GitHub の「手動実行（workflow_dispatch）」を毎時呼ぶ。2027-01-02 利用者の了承。

- 予定：xrp-fetch-hourly（毎時5分 → fetch-hourly.yml）、xrp-refflow（毎時35分 → refflow.yml）。タイムゾーン Asia/Tokyo。
- GitHub 側の cron は残す（両方から起動されても重なるだけ）。Cloud Scheduler が止まったときの予備になる。
- 鍵：GitHub の細かい権限の鍵（fine-grained token）。対象は naoki6154-jpg/xrp-forecast だけ、権限は Actions の Read and write だけ（中身の書き換え・Secrets の閲覧はできない）。鍵は Cloud Scheduler の予定の設定（ヘッダー）の中にだけ置く。一覧は docs/keys.md。
- 費用：Cloud Scheduler は請求先アカウントごとに月3件まで無料。この2件で無料の範囲。
- 設定・鍵の差し替え：Cloud Shell で `cd ~/xrp-forecast && git pull -q && bash cloud/scheduler/setup.sh`。鍵は、先に Secret Manager に名前 github-dispatch で保存しておけばそれを読む（スマホ向け。コンソールの入力欄に貼るだけで済む）。無ければ実行中に貼り付け（画面に表示しない）。差し替えは Secret Manager に新しいバージョンを足してから再実行。
- 止めるとき：`gcloud scheduler jobs pause xrp-fetch-hourly --location asia-northeast1`（削除は `delete`）。GitHub で鍵を削除しても止まる。
- 定時更新の手順1b（engine/wake_hourly.sh）も予想の直前に毎時取得を起こすので、こちらが止まっても予想は最新のデータで出る。
