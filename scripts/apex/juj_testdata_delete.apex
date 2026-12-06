// =====================================================================
// 従事事業応募（JUJ080／081／082）単体テスト用データ 削除スクリプト
// 実行：sf apex run --file scripts/apex/juj_testdata_delete.apex --target-org <alias>
// 対象：下記のキーに完全一致するデータ、およびそのテスト用従事事業の応募（テストで登録した応募を含む）
// =====================================================================

// ---------- テストデータのキー（固定値）----------
// ※ 前方一致（LIKE）は使わず、以下の値に完全一致するデータだけを登録・削除・確認する
// ※ org の既存データと重複する場合はここを変更する。insert・reset・delete・check の4本とも同じ値にすること
String NENDO = '2026';
List<String> JIGYO_NOS = new List<String>{ '9990001', '9990002', '9990003', '9990004', '9990005', '9990006', '9990007', '9990008' }; // 事業 A〜H
List<String> KAIIN_NOS = new List<String>{ '8999901', '8999902', '8999903', '8999904', '8999905' }; // 会員の登録番号（7桁の数字。9 始まりは相談員のため 8 始まり。2026/12/02 変更）
// 削除は旧キー（T100001〜T100005。2026/12/02 より前のテストデータ）も対象とする
List<String> DELETE_KAIIN_NOS = new List<String>(KAIIN_NOS);
DELETE_KAIIN_NOS.addAll(new List<String>{ 'T100001', 'T100002', 'T100003', 'T100004', 'T100005' });
List<String> SODANIN_NOS = new List<String>{ '9999901', '9999902', '9999903' }; // 相談員番号（9 始まりの7桁の数字。2026/12/01 変更）
// 削除は旧キー（T900001〜T900003。2026/12/01 より前のテストデータ）も対象とする
List<String> DELETE_SODANIN_NOS = new List<String>(SODANIN_NOS);
DELETE_SODANIN_NOS.addAll(new List<String>{ 'T900001', 'T900002', 'T900003' });
List<String> BASYO_NOS = new List<String>{ '9990000001', '9990000002' }; // 従事場所No.（10桁の数字。2026/12/04 変更）
// 削除は旧キー（T000000001・T000000002。2026/12/04 より前のテストデータ）も対象とする
List<String> DELETE_BASYO_NOS = new List<String>(BASYO_NOS);
DELETE_BASYO_NOS.addAll(new List<String>{ 'T000000001', 'T000000002' });
List<String> SIBU_CODES = new List<String>{ '991', '992' }; // 事務所・法人の支部コード（3桁の数字。2026/12/04 変更）
// 削除は旧キー（T01・T02。2026/12/04 より前のテストデータ）も対象とする
List<String> DELETE_SIBU_CODES = new List<String>(SIBU_CODES);
DELETE_SIBU_CODES.addAll(new List<String>{ 'T01', 'T02' });
List<String> ACCOUNT_NAMES = new List<String>{ 'テスト東事務所', 'テスト西事務所' }; // 事務所・法人名
// 職員（事務局ユーザの Contact。登録番号なし）：借用の Account（近畿税理士会・支部区分＝0:本会・支部コード 003）に登録する
// ※ 借用の Account は登録・削除しない。職員の Contact はユーザがある場合は削除しない（ユーザ付きの Contact は削除できないため）
Id STAFF_ACCOUNT_ID = '001BE00000UrghOYAR'; // 近畿税理士会（dev1）
String STAFF_LAST_NAME = 'テスト';
String STAFF_FIRST_NAME = '近畿会事務局';
// 削除は旧キー（テスト東支部：2026/12/03 の支部事務局。所属の職員の Contact も）も対象とする
List<String> DELETE_ACCOUNT_NAMES = new List<String>(ACCOUNT_NAMES);
DELETE_ACCOUNT_NAMES.add('テスト東支部');

List<Juji_Jigyo__c> jigyos = [
    SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Juji_Jigyo_Name__c FROM Juji_Jigyo__c
    WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO
];
List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Contact> members = [SELECT Id, Kaii_Toroku_No__c, Name FROM Contact WHERE Kaii_Toroku_No__c IN :DELETE_KAIIN_NOS];
List<Soudanin_Master__c> sodanins = [SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :DELETE_SODANIN_NOS];
List<Juji_Basyo_Master__c> basyos = [SELECT Id, JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :DELETE_BASYO_NOS];
List<Account> accounts = [SELECT Id, Name FROM Account WHERE Name IN :DELETE_ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :DELETE_SIBU_CODES AND Id != :STAFF_ACCOUNT_ID];
// 職員：借用の Account の、氏名が一致し登録番号が空の Contact
List<Contact> staffs = [
    SELECT Id, Name FROM Contact
    WHERE AccountId = :STAFF_ACCOUNT_ID AND LastName = :STAFF_LAST_NAME AND FirstName = :STAFF_FIRST_NAME AND Kaii_Toroku_No__c = null
];
// 職員のうちユーザがあるものは削除しない。旧キーの Account の、登録番号が空の Contact（旧 職員 ST1）は削除する
Set<Id> staffWithUser = new Set<Id>();
for (User u : [SELECT ContactId FROM User WHERE ContactId IN :staffs]) {
    staffWithUser.add(u.ContactId);
}
List<Contact> deleteStaffs = new List<Contact>();
for (Contact c : staffs) {
    if (!staffWithUser.contains(c.Id)) {
        deleteStaffs.add(c);
    }
}
deleteStaffs.addAll([SELECT Id, Name FROM Contact WHERE AccountId IN :accounts AND Kaii_Toroku_No__c = null]);
// 取引先リレーション（テスト用 Account と借用の Account の関連付け）
List<AccountRelationship> accRelations = [SELECT Id FROM AccountRelationship WHERE AccountFromId IN :accounts OR AccountToId IN :accounts];

// 応募（応募明細は主従で連動削除）→ 従事事業（明細・割当・応募明細は主従で連動削除）→ 会員・職員・相談員 → 従事場所マスタ → 事務所・法人
// ※ 借用の Account（STAFF_ACCOUNT_ID）は削除しない。職員の Contact はユーザがない場合のみ削除する
delete oubos;
delete jigyos;
delete members;
delete deleteStaffs;
delete sodanins;
delete basyos;
delete accRelations;
// カスタマー事務所・法人を解除してから削除する
for (Account a : accounts) {
    a.IsCustomerPortal = false;
}
update accounts;
delete accounts;

System.debug(LoggingLevel.ERROR, '削除完了：応募 ' + oubos.size() + '、従事事業 ' + jigyos.size() + '、会員 ' + members.size() + '、職員 ' + deleteStaffs.size() + '（ユーザありで残した職員 ' + staffWithUser.size() + '）'
    + '、相談員 ' + sodanins.size() + '、従事場所マスタ ' + basyos.size() + '、事務所・法人 ' + accounts.size() + '、取引先リレーション ' + accRelations.size());
