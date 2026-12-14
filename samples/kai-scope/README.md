# サンプル：公開のマスタの検索を ログインユーザの税理士会（会）に絞る

`Juj_KaiScopeSample.cls`（配備用ではない。必要な部分を各 Controller にコピーして使う）

## なぜ絞るか

- 事務所・法人（Account）・相談員マスタ・従事場所マスタ 等は **全件参照（公開）** のため、共有では会を区別できない。
- 支部コード・従事場所No. 等は **会ごとの番号** で、会で絞らないと他の会のレコードを取得してしまう。
- 各オブジェクトには **会（本会の Account）への参照項目** がある。これを検索条件に追加する。

## 会の参照項目

| オブジェクト | 条件に使う項目のパス | 備考 |
|---|---|---|
| 相談員マスタ | `SouM_Zeirishikai__c` | |
| 従事場所マスタ | `JujM_Zeirishikai__c` | |
| 汎用マスタ | `HanM_Zeirishikai__c` | |
| 会員（Contact）| `Account.Jims_Shozoku_Zerisikai__c` | 所属事務所・法人の 所属税理士会 |
| 支部（Account）| `Id` または `Jims_Shozoku_Zerisikai__c` | 本会自身 OR 所属税理士会（`sibuCondition()`）|

会員と相談員マスタは **項目のパスが違うだけで、絞り方は同じ**。

## 使い方（3 ステップ）

```apex
// ① ログインユーザの会（本会の Account Id）。内部ユーザは null ＝ 会で絞らない
Juj_KaiScopeSample.KaiScope scope = new Juj_KaiScopeSample.KaiScope(Juj_KaiScopeSample.loginUserKaiId());

// ② 元の条件の後ろに 会の条件を追加
String soql = 'SELECT Id, SouM_Sodanin_Name__c FROM Soudanin_Master__c'
    + ' WHERE SouM_Sodanin_No__c = :no'
    + scope.condition('SouM_Zeirishikai__c')        // → ' AND SouM_Zeirishikai__c = :kaiId'
    + ' LIMIT 1';

// ③ binds に kaiId を追加して実行
List<Soudanin_Master__c> recs = Database.queryWithBinds(
    soql, scope.binds(new Map<String, Object>{ 'no' => no }), AccessLevel.USER_MODE);
```

会員の場合は ② の項目のパスを `'Account.Jims_Shozoku_Zerisikai__c'` にするだけ。

## ログインユーザの会の求め方（`loginUserKaiId`）

1. ユーザの所属事務局 `User.AccountId` を取得（内部ユーザは null → 会で絞らない）
2. その Account の支部区分（`Jims_sibu_kubun__c`。API 参照名）が `'0'`（本会）なら その Account 自身
3. それ以外（`'1'` 支部連・`'2'` 支部）なら その Account の 所属税理士会（`Jims_Shozoku_Zerisikai__c`）

※ 共通部品 `Juj_CommonController.getLoginUserInfo()` の `shibuId` から求めてもよい（CSV 登録 `Juj_JigyoCsvCheckController.resolveKai` はこの方法）。

## 注意

- **会の基準**：画面に「従事事業」がある場合は、ログインユーザではなく **従事事業の会**（事務所・法人（支部）の 所属税理士会）で絞る方が正確（日税連職員等の内部ユーザでも動く）。例：JUJ082 の支部名（`Juj_OubojouhoukensakuModelController.getName`）は従事事業の会 → 取れない場合のみログインユーザの会。
- **内部ユーザ（kaiId＝null）**：サンプルでは「絞らない（全件）」。画面によっては 0 件にする等、要件に合わせて変える。
- **会員（Contact）は公開ではない**：支部ユーザは支部をまたぐ会員を参照できない（取引先リレーションの共有のみ）。共有で見えない会員も取得する場合は **without sharing の内部クラス**（例3 `CrossQuery`）で検索し、会で絞る。with sharing のクラスで `AccessLevel.SYSTEM_MODE` を指定しても共有は無視されない。
- **登録番号は全国で一意**：会員を登録番号で取得する場合、会で絞らなくても他の会の会員を誤って取得することはない。会で絞るのは「他の会の会員を対象にしない」業務上の制限が必要な場合のみ（要否は要確認）。
- **支部区分の値**：2026/12/10 に API 参照名がコード（`'0'`・`'1'`・`'2'`）に変更された。`'0:本会'` 等のラベルで比較しない。
- **所属税理士会（自己参照）**：Apex で `a.Jims_Shozoku_Zerisikai__r` を使うと親ではなく子のリストになる。親の項目が必要な場合は Id で取得し直す。
- テストクラスでは、本会の Account（`Jims_sibu_kubun__c = '0'`）・支部の Account（`'2'`、所属税理士会＝本会）・各マスタの税理士会を設定する。従事場所マスタの税理士会（検索用）は制限付き選択リストでトリガが Account 名を設定するため、本会の Account 名は実在の税理士会名（例：近畿税理士会）にする。
