# 従事事業CSV登録 テストデータ

- 作り直し：make_testdata.html をブラウザ（Chrome・Edge）で開き「フォルダに作成」→ 選んだフォルダの下に testdata/ok・ng・file_ng を作成（1 ファイルずつのダウンロードも可。ネット接続・Python 不要）
  - Python がある場合は `python3 make_testdata.py`（out/ に出力。内容は html と同じ）
- ok：全件 OK（2 事業）。ファイル内チェックはエラーなし → 事業単位の整理のログ（事業数 2）まで進む
- ng：ファイル内チェックのエラー 81 ケース（1 行＝1 ケース）。期待結果は expected_ng.md
- file_ng：ファイル単位のエラー（画面に表示）
- ケースの追加：html（または py）の NG_CASES に 1 行追加する。列の並びは LWC（juj_JigyoCsvUploader.js）のファイルレイアウト と同じにすること
- 整合性チェック（Apex）まで通す場合の前提データ（org）：従事場所マスタ B001・B002 に 開始時間・終了時間（例：0900・1700）を設定する（時間帯を省略した明細は 従事場所マスタ の時間を使う。D-55）。会員 1234567・2345678・3456788、相談員 7654329（登録番号の 7 桁目が 9＝相談員）

## 結合テスト（e2e：org で整合性チェック・登録まで）

- キーの範囲（すべて完全一致で登録・削除。LIKE は使わない）：従事事業No. 9980001～9980099（9980001～9980005：既存、9980011～：CSV）、登録番号 8810001～8810099（末尾 9：相談員）、従事場所No. C000000001～C000000009、支部コード 991～993、法人番号 990001～990009、銀行コード 9901～9909
- 手順
  1. 既存データを登録：`sf apex run --file scripts/apex/juj_csv_e2e_insert.apex --target-org <alias>`（キーが一致するデータがあれば中断）
  2. CSV を作成：make_e2e_volume.html をブラウザで開き「結合テスト（e2e）」の「フォルダに作成」（Python がある場合は `python3 make_e2e.py`。作成済みのものもコミット済み）
  3. システム管理者で画面から取込：e2e_ng → エラー 52 件・何も登録されない。e2e_ok → 登録まで成功。期待結果は out/expected_e2e.md
  4. e2e_ok をもう一度取り込む場合：`juj_csv_e2e_delete_registered.apex`（CSV で登録したデータだけ削除し、既存の割当の従事フラグを 0 に戻す）
  5. 後片付け：`juj_csv_e2e_delete.apex`（既存データ・登録データ・マスタをすべて削除）
- 対象外：支部ユーザのチェック（No.26・27）は支部ユーザでの取込が必要。登録時の DML エラー（事業単位のロールバック）は CSV では起こしにくいため Apex テスト（Juj_JigyoCsvRegisterControllerTest）で確認

## 件数（性能）測定

- データ：make_e2e_volume.html をブラウザで開き「件数（性能）測定」でプリセット（S・M・L）または件数を指定して「フォルダに作成」（Python がある場合は `python3 make_volume.py --preset ALL`） → out/vol_S.zip（事業 20・約 6 千行）、vol_M.zip（事業 100・約 3 万行）、vol_L.zip（事業 310・約 9 万行。最大の会程度）。1 事業の行数上限の確認用に vol_1J3000.zip（1 事業 2,974 行）・vol_1J6000.zip（1 事業 6,026 行。会員 550 人）・vol_300J10.zip（小さい事業が多い取込。事業 300 × 10 行。会員 300 人）・vol_20J6000.zip（大きい事業が多い取込。事業 20 × 6,026 行＝12 万行。約 5 分。会員 11,000 人：setup の MEMBERS を 11000 にして繰り返し実行）（html のプリセット、または `--preset 1J3000` 等）。zip はコミット済み（展開して取込）。係数は「34 取込データ量の見積り」と同じ。すべて新しい事業で、整合性チェックのエラーなし → 登録まで成功する
- 削除は キーの完全一致（LIKE は使わない）に加えて、setup・insert で設定した名前が一致するテスト用の支部・従事場所・銀行に属するものに限る（同じキーの他のデータは消さない）
- キー（完全一致。LIKE は使わない）：従事事業No. 9970001～9979999、登録番号 8830000～8849999（末尾 9 を除く）、支部コード 981、従事場所No. C000000081、銀行コード 9801・支店コード 981
- 手順（Apex は 1 回に CHUNK 件ずつ処理するため「REMAINING=0」まで繰り返す。`vol_loop.sh`／`vol_loop.ps1` で自動）
  1. マスタ・会員：`bash scripts/csv-testdata/vol_loop.sh <alias> scripts/apex/juj_csv_vol_setup.apex`（MEMBERS は既定 500＝vol_S 分。M は 2,500、L は 7,750 に変えて再実行すると不足分だけ追加される）
  2. 画面から vol_S → vol_M → vol_L の順に取込み、時間（ファイル選択～完了メッセージ）を計る
  3. 次の取込の前に：`vol_loop.sh <alias> scripts/apex/juj_csv_vol_delete_registered.apex`（登録したデータのみ削除。会員・マスタは残す）
  4. 後片付け：`vol_loop.sh <alias> scripts/apex/juj_csv_vol_delete_all.apex`
