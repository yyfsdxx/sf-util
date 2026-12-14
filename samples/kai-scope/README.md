# サンプル：公開のマスタの検索を ログインユーザの税理士会（会）に絞る

| ファイル | 内容 |
|---|---|
| `common/Juj_CommonController.cls` | **共通部品の変更案**（共通担当への提案。★1〜★3 の箇所のみ変更、既存メソッドは省略）|
| `common/Juj_CommonControllerKaiTest.cls` | 変更案のテスト（外部ユーザで kaiId を確認。既存テストクラスへの追加でも可）|
| `Juj_KaiScopeSample.cls` | 共通部品を呼び出す使用例（配備用ではない。必要な部分を各 Controller にコピーして使う）|

## なぜ絞るか

- 事務所・法人（Account）・相談員マスタ・従事場所マスタ 等は **全件参照（公開）** のため、共有では会を区別できない。
- 支部コード・従事場所No. 等は **会ごとの番号** で、会で絞らないと他の会のレコードを取得してしまう。
- 各オブジェクトには **会（本会の Account）への参照項目** がある。これを検索条件に追加する。

## 共通部品の変更案（Juj_CommonController）

| No. | 変更 | 内容 |
|---|---|---|
| ★1 | `UserInitInfo.kaiId` 追加 | ログインユーザの会（本会の Account Id）。内部ユーザは null |
| ★2 | `getLoginUserInfo()` | 既存の User の SOQL に `Account.Jims_Shozoku_Zerisikai__c`・`Contact.Account.Jims_Shozoku_Zerisikai__c` を追加し、kaiId を設定 |
| ★3 | 定数・メソッド追加 | 支部区分 `SIBU_KUBUN_HONKAI`（'0'）等、`addKaiScope(パス, kaiId, binds)`、`addSibuKaiScope(kaiId, binds)` |

**kaiId の求め方**：所属事務局の支部区分が `'0'`（本会）なら 所属事務局自身、`'1'`（支部連）・`'2'`（支部）なら 所属事務局の 所属税理士会。

**既存の呼出し元への影響：なし**
- 項目・メソッドの追加のみ（既存の項目・戻り値・例外は変更しない）。
- SOQL の回数は変わらない（既存の User の SOQL に項目を追加するだけ）。
- 会を求められない場合は null。例外は発生させない（Id 項目を読むだけで、会の Account 自体は参照しない）。
- `@AuraEnabled` の項目が1つ増えるだけ。LWC は読まなければ影響なし。
- テスト：kaiId を設定する行は支部区分ありの分岐内のため、外部ユーザのテストが必要（`Juj_CommonControllerKaiTest`）。

**置き換えられる既存処理（共通部品の反映後に各担当で判断）**
- JUJ082 `Juj_OubojouhoukensakuModelController.loginUserKaiId()` → `getLoginUserInfo().kaiId`
- CSV 登録 `Juj_JigyoCsvCheckController.resolveKai` → `getLoginUserInfo().kaiId`

## 会の参照項目

| オブジェクト | 条件に使う項目のパス | メソッド |
|---|---|---|
| 相談員マスタ | `SouM_Zeirishikai__c` | `addKaiScope` |
| 従事場所マスタ | `JujM_Zeirishikai__c` | `addKaiScope` |
| 汎用マスタ | `HanM_Zeirishikai__c` | `addKaiScope` |
| 会員（Contact）| `Account.Jims_Shozoku_Zerisikai__c`（所属事務所・法人の 所属税理士会）| `addKaiScope` |
| 支部（Account）| `Id` または `Jims_Shozoku_Zerisikai__c`（本会自身 OR 所属税理士会）| `addSibuKaiScope` |

会員と相談員マスタは **項目のパスが違うだけで、絞り方は同じ**。

## 使い方（3 ステップ）

```apex
// ① ログインユーザの会（本会の Account Id）。内部ユーザは null ＝ 会で絞らない
//    ※ 画面の入口（@AuraEnabled）で1回だけ取得し、各検索に渡す
String kaiId = Juj_CommonController.getLoginUserInfo().kaiId;

// ② 元の条件の後ろに 会の条件を追加（binds に :kaiScopeId も設定される）
Map<String, Object> binds = new Map<String, Object>{ 'no' => no };
String soql = 'SELECT Id, SouM_Sodanin_Name__c FROM Soudanin_Master__c'
    + ' WHERE SouM_Sodanin_No__c = :no'
    + Juj_CommonController.addKaiScope('SouM_Zeirishikai__c', kaiId, binds) // → ' AND SouM_Zeirishikai__c = :kaiScopeId'
    + ' LIMIT 1';

// ③ 実行
List<Soudanin_Master__c> recs = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
```

会員の場合は ② の項目のパスを `'Account.Jims_Shozoku_Zerisikai__c'` にするだけ。支部は `addSibuKaiScope(kaiId, binds)`。

## 注意

- **項目のパスは固定値のみ**：`addKaiScope` の第1引数は SOQL にそのまま連結する。画面の入力値は渡さない（SOQL インジェクション防止）。
- **バインド変数名**：`:kaiScopeId`（`Juj_CommonController.KAI_SCOPE_BIND`）を使う。呼出し元で同じ名前を使わない。
- **会の基準**：画面に「従事事業」がある場合は、ログインユーザではなく **従事事業の会**（事務所・法人（支部）の 所属税理士会）で絞る方が正確（日税連職員等の内部ユーザでも動く）。例：JUJ082 の支部名（`getName`）は従事事業の会 → 取れない場合のみログインユーザの会。`addKaiScope` の kaiId には従事事業の会を渡してもよい。
- **内部ユーザ（kaiId＝null）**：`addKaiScope` は「絞らない（全件）」。0 件にする画面は呼出し前に kaiId を判定する（サンプル例5）。
- **共有を無視する検索は共通にしない**：会員（Contact）は公開ではなく、支部ユーザは支部をまたぐ会員を参照できない。共有で見えない会員も取得する場合は、画面ごとに **without sharing の内部クラス**（サンプル例3 `CrossQuery`）で、用途を限定して検索し、会で絞る。with sharing のクラスで `AccessLevel.SYSTEM_MODE` を指定しても共有は無視されない。
- **登録番号は全国で一意**：会員を登録番号で取得する場合、会で絞らなくても他の会の会員を誤って取得することはない。会で絞るのは「他の会の会員を対象にしない」業務上の制限が必要な場合のみ（要否は要確認）。
- **支部区分の値**：2026/12/10 に API 参照名がコード（`'0'`・`'1'`・`'2'`）に変更された。`'0:本会'` 等のラベルで比較しない（共通部品の定数を使う）。
- **所属税理士会（自己参照）**：Apex で `a.Jims_Shozoku_Zerisikai__r` を使うと親ではなく子のリストになる。親の項目が必要な場合は Id で取得し直す。
- **テストクラス**：本会の Account（`Jims_sibu_kubun__c = '0'`）・支部の Account（`'2'`、所属税理士会＝本会）・各マスタの税理士会を設定する。従事場所マスタの税理士会（検索用）は制限付き選択リストでトリガが Account 名を設定するため、本会の Account 名は実在の税理士会名（例：近畿税理士会）にする。外部ユーザを作る場合は、取引先の所有者にロールが必要（`Juj_CommonControllerKaiTest` の @TestSetup 参照）。
