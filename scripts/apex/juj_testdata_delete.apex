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
List<String> SIBU_CODES = new List<String>{ '991', '992' }; // 事務所・法人の支部コード（ACC1・ACC2。3桁の数字）
// 削除は旧キー（T01・T02。2026/12/04 より前のテストデータ）も対象とする
List<String> DELETE_SIBU_CODES = new List<String>(SIBU_CODES);
DELETE_SIBU_CODES.addAll(new List<String>{ 'T01', 'T02' });
List<String> ACCOUNT_NAMES = new List<String>{ 'テスト東事務所', 'テスト西事務所' }; // 事務所・法人名（ACC1・ACC2。常駐）
// 支部（事務局）の Account（2026/12/07）：従事事業の事務所・法人（支部コード・支部名の取得元）と会員の支部（参照）に設定する。
// 従事事業の事務所・法人は支部（支部区分＝本会・支部連・支部）の Account（CSV 登録 32-1 No.21 と同じ）。毎回 削除・作成する
List<String> SIBU_ACCOUNT_NAMES = new List<String>{ 'テスト東支部', 'テスト西支部' }; // 支部コード 991・992、支部区分＝2:支部
// 職員（事務局ユーザの Contact。登録番号なし）：借用の Account（近畿税理士会・支部区分＝0:本会・支部コード 003）に登録する
// ※ 借用の Account は登録・削除しない。職員の Contact はユーザがある場合は削除しない（ユーザ付きの Contact は削除できないため）
Id STAFF_ACCOUNT_ID = '001BE00000UrghOYAR'; // 近畿税理士会（dev1）
String STAFF_LAST_NAME = 'テスト';
String STAFF_FIRST_NAME = '近畿会事務局';
// テスト用 Account（ACC1・ACC2）は常駐（2026/12/07）：配下の Contact に外部ユーザ（CC ユーザ）を紐づけてカスタマー事務所・法人にし、
// 近畿税理士会 → ACC の取引先リレーション（管理元）を作成する（事務局の職員 ST1 はこの共有で会員を参照する）。
// スクリプトは ACC を削除せず、ない場合のみ作成する（配下の Contact も会員 M1〜M5 以外は操作しない）。
// 取引先リレーションはカスタマーの ACC にのみ作成する（Name＝RELATION_PREFIX＋Account 名）
String RELATION_PREFIX = 'テスト用：近畿税理士会→';
// 旧キー：借用の事務所・法人（マイページ_テスト用）との取引先リレーション（2026/12/07 の一時版。削除のみ）
String OLD_RELATION_NAME = 'テスト用：近畿税理士会→借用事務所';
// 削除する Account は 支部の Account（旧 テスト東支部：2026/12/03 の支部事務局 T01 を含む）。ACC1・ACC2 は削除しない
List<String> DELETE_ACCOUNT_NAMES = new List<String>(SIBU_ACCOUNT_NAMES);

List<Juji_Jigyo__c> jigyos = [
    SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Juji_Jigyo_Name__c FROM Juji_Jigyo__c
    WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO
];
List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Juji_Jigyo_Oubo_Meisai__c> ouboMeisais = [SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :jigyos];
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
// 取引先リレーション：スクリプトで作成したもの（名前が一致）だけを削除する
List<String> relationNames = new List<String>{ RELATION_PREFIX + ACCOUNT_NAMES[0], RELATION_PREFIX + ACCOUNT_NAMES[1], OLD_RELATION_NAME };
List<AccountRelationship> accRelations = [SELECT Id FROM AccountRelationship WHERE Name IN :relationNames AND AccountFromId = :STAFF_ACCOUNT_ID];

// 応募明細（応募とは参照関係のため先に削除。2026/12/22）→ 応募 → 従事事業（明細・割当・応募明細は主従で連動削除）→ 会員・職員・相談員 → 従事場所マスタ → 事務所・法人
// ※ 借用の Account（STAFF_ACCOUNT_ID）・ACC1・ACC2 は削除しない。職員の Contact はユーザがない場合のみ削除する
delete ouboMeisais;
delete oubos;
delete jigyos;
delete members;
delete deleteStaffs;
delete sodanins;
delete basyos;
delete accRelations;
delete accounts;

System.debug(LoggingLevel.ERROR, '削除完了：応募 ' + oubos.size() + '、従事事業 ' + jigyos.size() + '、会員 ' + members.size() + '、職員 ' + deleteStaffs.size() + '（ユーザありで残した職員 ' + staffWithUser.size() + '）'
    + '、相談員 ' + sodanins.size() + '、従事場所マスタ ' + basyos.size() + '、事務所・法人 ' + accounts.size() + '、取引先リレーション ' + accRelations.size());
