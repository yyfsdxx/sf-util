# 従事事業CSV登録 テスト用スクリプト（scripts/juj-csv）

> 2026/12/13 時点。ブランチ `feature/juji-oubo-slot`。パスは `scripts/juj-csv/` からの相対パス。
> フォルダ構成
> ```
> scripts/juj-csv/
>   apex/e2e/    整合性チェック・登録の前提データ（e2e）
>   apex/perm/   権限テスト（48 の 8 章）の前提データ（e2e に追加）
>   apex/vol/    大量データの前提データ（繰り返し実行）
>   apex/check/  オブジェクト・マスタの確認（読み取りのみ）
>   data/        取り込むファイル（ok・ng・file_ng・e2e_ok・e2e_ng・cases・vol_*.zip、期待結果）
>   tools/       ファイルの作成ツール・vol_loop
>   sql/         現行 DB の確認用 SQL
> ```
> Apex スクリプトの実行：`sf apex run --file scripts/juj-csv/apex/<フォルダ>/<ファイル> --target-org <alias>`、または開発者コンソールの Execute Anonymous に貼り付け。
> 「繰り返し」のスクリプトは 1 回に一定件数ずつ処理する。`REMAINING=0` が出るまで `vol_loop.ps1`（PowerShell）／`vol_loop.sh`（bash）で実行する。
> 従事事業応募（JUJ080～082）のスクリプトは `scripts/apex/juj_testdata_*`（本書の対象外）。
> すべてのスクリプトは、決まったキー（完全一致。LIKE は使わない）のテストデータだけを登録・削除する。

## 1. 単体テスト・結合テスト（「48」「48-2」）

### (1) org のデータ（Apex）

| スクリプト | 種類 | 内容 |
|---|---|---|
| `apex/e2e/juj_csv_e2e_insert.apex` | 登録 | 整合性チェック・登録の前提データ：マスタ（従事場所 C000000001・支部 971・銀行 9901 等）、会員 8810001～8810008、相談員 9881001（個人）・9881002（法人）、懲戒処分、既存の従事事業 9980001～9980005（明細・応募・割当・実績）。キーが一致するデータがあるとエラーで中断（事務所・法人は名前＋コードで判定）。所有者は先頭の `OWNER_ID`（空＝実行ユーザ）。支部・従事場所マスタは税理士会 `KAI_NAME`（既定：近畿税理士会）に属する（従事場所マスタのトリガ。`KAI_ID` で指定も可）|
| `apex/e2e/juj_csv_e2e_delete_registered.apex` | 削除 | CSV で登録したデータのみ削除し、insert 直後の状態に戻す（e2e_ok 等を繰り返し取り込むとき）|
| `apex/e2e/juj_csv_e2e_delete.apex` | 削除 | e2e のデータをすべて削除（insert のやり直しの前。旧相談員 8810009・8810019 も対象）|
| `apex/e2e/juj_csv_case_4-11.apex` | 変更 | 48 の 4-11 用：8810005 の懲戒処分の期間を 2026/11/01～11/06 に変更（戻す：e2e_delete → e2e_insert）|
| `apex/e2e/juj_csv_case_4-13.apex` | 登録 | 48 の 4-13 用：他の会の法人 990002-001 を登録。12/23 より前に登録した 法人 990001-001 に 所属税理士会 がない場合は設定する（e2e_delete で削除される）|
| `apex/e2e/juj_csv_nini_flag_update.apex` | 変更 | 12/23 より前に e2e_insert・perm_insert で登録した従事事業（9980001～9980099）を、登録し直さずに使う場合に 1 回だけ実行：空の 応募時任意入力項目フラグ に 1（許可）を設定する |
| `apex/perm/juj_csv_perm_insert.apex` | 登録 | 権限テストの前提（e2e_insert の後に実行）。先頭の `USER_SIBU_ID` に取込ユーザ（支部ユーザ）の支部の Account ID を指定する（支部コード S・所属税理士会はこの Account から取得）。S の従事場所 C000000005、S の支部ユーザから見た既存の事業 ア～オ（9980061～9980065：ア 作成＝S、イ 本会・可能・支部 S、ウ 本会・可能・他支部、エ 本会・不可、オ 作成＝他支部）と明細、他支部の会員 8810061、ウ の割当（8-7）。他支部は e2e の 972（S が 972 の場合は 971）。作成支部コードの本会は 所属税理士会の Account の支部コード |
| `apex/perm/juj_csv_perm_delete.apex` | 削除 | 権限テストのデータ（perm_insert・data/perm で登録した 9980061～9980075、会員 8810061、従事場所 C000000005）のみ削除。e2e のデータは残す。e2e_delete より先に実行する |
| `apex/vol/juj_csv_vol_setup.apex` | 登録（繰り返し）| 大量データの前提：マスタ（従事場所 C000000081・支部 981・銀行 9801）、会員 883xxxx。税理士会は `KAI_NAME`（e2e と同じ）、所有者は `OWNER_ID`（空＝実行ユーザ）。会員数は先頭の `MEMBERS`（各 zip の summary.md の「必要な会員数」以上）|
| `apex/vol/juj_csv_vol_delete_registered.apex` | 削除（繰り返し）| 大量データで CSV 登録した従事事業 9970001～ のみ削除（会員・マスタは残す）|
| `apex/vol/juj_csv_vol_delete_all.apex` | 削除（繰り返し）| 大量データをすべて削除（会員・マスタを含む）|
| `apex/check/juj_csv_object_check.apex`・`object_check2.apex`・`master_check.apex` | 確認（読み取りのみ）| オブジェクト定義・選択リスト・マスタ項目の確認（設計時の調査用。ログを `#CHK#`・`#CHK2#` で絞り込む）|
| `apex/check/juj_csv_basyo_demo.apex` | 確認（登録はロールバック）| 従事場所マスタのトリガの前提（税理士会・同じ支部コードの支部）を表示し、試しに登録して結果を出す（ログを `#DEMO#` で絞り込む）|

### (2) 取り込むファイル（`data/`）

| フォルダ・ファイル | 内容 | org の前提 |
|---|---|---|
| `ok` | 正常（ファイル内チェックのエラーなし）| 不要 |
| `ng` | ファイル内チェックのエラー 89 件（`expected_ng.md`）| 不要 |
| `file_ng` | ファイル単位のエラー（見出しのみ・UTF-8・拡張子・空行のみ）| 不要 |
| `e2e_ng` | 整合性チェックのエラー 53 件（`expected_e2e.md`）| e2e_insert |
| `e2e_ok` | 登録まで成功（新規 9980011・既存 9980001）| e2e_insert |
| `perm/perm_1～4` | 権限テスト（USER_SIBU_ID の支部の支部ユーザで取り込む。`expected_perm.md`。コミット済みは S＝971。S が違う場合は `make_perm.py --sibu S` で作り直す（支部コードが入るのは perm_1・2 の 01 のみ））：1 新規の事業の自支部（No.20）、2 支部ユーザ操作・作成支部コード（登録）、3 ア～オ への登録権限（No.26・27）と他事業の割当（No.70）、4 ア・イ への登録と他支部の会員（登録）| e2e_insert → perm_insert |
| `cases/<ケース>`・`cases/<ケース>.zip` | 48 のケース別（ok・e2e_ok・大量データを変更したもの。`cases/README.md`）| ケースによる（「48-2」）|
| `vol_*.zip` | 件数測定・大量データ（S・M・L・1J3000・1J6000・300J10・3J6000・10J6000・20J6000。10J6000 以上は共用の開発 sandbox では容量不足）| vol_setup |

### (3) ファイルの作成ツール（`tools/`。手順の詳細は `tools/README.md`）

ファイルは作成済み（`data/` にコミット済み）。データを変更する場合のみ使う。出力先は既定で `data/`。

| ツール | 作成するもの |
|---|---|
| `make_testdata.py`／`make_testdata.html` | ok・ng・file_ng・expected_ng.md（html は Python なしでブラウザで作成。内容は同じ）|
| `make_e2e.py` | e2e_ok・e2e_ng・expected_e2e.md |
| `make_perm.py` | perm・expected_perm.md（権限テスト）|
| `make_volume.py`／`make_e2e_volume.html` | vol_*.zip（プリセット、または事業数・日数・人数・時間帯数を指定）。html は e2e のファイルも作成 |
| `make_cases.py` | cases（48 のケース別）|
| `vol_loop.ps1`／`vol_loop.sh` | 「繰り返し」の Apex スクリプトを `REMAINING=0` まで実行（`tools/vol_loop.ps1 -Org <alias> -File scripts/juj-csv/apex/vol/<ファイル>`）|

## 2. その他

| スクリプト | 内容 |
|---|---|
| `sql/juj_csv_genko_db_check.sql` | 現行 DB の確認用 SQL（参照のみ。件数・値の分布。「27」「35」の確認事項）|
