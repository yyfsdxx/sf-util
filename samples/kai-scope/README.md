# サンプル：検索をログインユーザの所属税理士会（会）に絞る

| ファイル | 内容 |
|---|---|
| `common/Juj_CommonController.cls` | 共通部品（`UserInitInfo.kaiId` を追加） |
| `common/Juj_CommonControllerKaiTest.cls` | kaiId のテスト |
| `Juj_KaiScopeSample.cls` | 使用例（相談員マスタ・会員） |

## kaiId（ログインユーザの会）

`Juj_CommonController.getLoginUserInfo().kaiId`

| ログインユーザの所属事務局（支部区分） | kaiId |
|---|---|
| 本会（`'0'`） | 所属事務局自身 |
| 支部連（`'1'`）・支部（`'2'`） | 所属事務局の 所属税理士会 |
| なし（内部ユーザ・事務所に所属するユーザ） | null（条件を追加しない） |

## 使い方

検索条件に「会の参照項目 = kaiId」を追加する（kaiId が null の場合は追加しない）。

```apex
String kaiId = Juj_CommonController.getLoginUserInfo().kaiId;
if (kaiId != null) {
    soql += ' AND SouM_Zeirishikai__c = :kaiId';
    binds.put('kaiId', kaiId);
}
```

会員（Contact）は公開ではなく、支部ユーザは他の支部の会員を参照できない。会員は **without sharing の内部クラス** で検索し、会の条件で他の会の会員を除く（kaiId が null の場合は共有に従って検索する）。サンプル例2（内部クラス MemberQuery）参照。

## 会の参照項目

| オブジェクト | 項目 |
|---|---|
| 相談員マスタ | `SouM_Zeirishikai__c` |
| 従事場所マスタ | `JujM_Zeirishikai__c` |
| 汎用マスタ | `HanM_Zeirishikai__c` |
| 会員（Contact） | `Account.Jims_Shozoku_Zerisikai__c` |
