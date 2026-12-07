// =====================================================================
// 従事事業応募（JUJ080／081／082）単体テスト用データ 件数確認スクリプト
// 実行：sf apex run --file scripts/apex/juj_testdata_check.apex --target-org <alias>
// 期待値：時間帯1件版 49件（事務所・法人 2（常駐）・支部 2・職員 1・応募明細 6・割当 4）＋取引先リレーション 2
// =====================================================================

// ---------- テストデータのキー（固定値）----------
// ※ 前方一致（LIKE）は使わず、以下の値に完全一致するデータだけを登録・削除・確認する
// ※ org の既存データと重複する場合はここを変更する。insert・reset・delete・check の4本とも同じ値にすること
String NENDO = '2026';
List<String> JIGYO_NOS = new List<String>{ '9990001', '9990002', '9990003', '9990004', '9990005', '9990006', '9990007', '9990008' }; // 事業 A〜H
List<String> KAIIN_NOS = new List<String>{ '8999901', '8999902', '8999903', '8999904', '8999905' }; // 会員の登録番号（7桁の数字。9 始まりは相談員のため 8 始まり。2026/12/02 変更）
List<String> SODANIN_NOS = new List<String>{ '9999901', '9999902', '9999903' }; // 相談員番号（9 始まりの7桁の数字。2026/12/01 変更）
List<String> BASYO_NOS = new List<String>{ '9990000001', '9990000002' }; // 従事場所No.（10桁の数字。2026/12/04 変更）
List<String> SIBU_CODES = new List<String>{ '991', '992' }; // 事務所・法人の支部コード（ACC1・ACC2。3桁の数字）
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

List<Juji_Jigyo__c> jigyos = [
    SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Juji_Jigyo_Name__c FROM Juji_Jigyo__c
    WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO
];
List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Contact> members = [SELECT Id, Kaii_Toroku_No__c, Name FROM Contact WHERE Kaii_Toroku_No__c IN :KAIIN_NOS];
List<Soudanin_Master__c> sodanins = [SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :SODANIN_NOS];
List<Juji_Basyo_Master__c> basyos = [SELECT Id, JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :BASYO_NOS];
List<Account> accounts = [SELECT Id, Name FROM Account WHERE Name IN :ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :SIBU_CODES AND Id != :STAFF_ACCOUNT_ID];
List<Account> sibuAccounts = [SELECT Id, Name FROM Account WHERE Name IN :SIBU_ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :SIBU_CODES AND Id != :STAFF_ACCOUNT_ID];
// 職員：借用の Account の、氏名が一致し登録番号が空の Contact
List<Contact> staffs = [
    SELECT Id, Name FROM Contact
    WHERE AccountId = :STAFF_ACCOUNT_ID AND LastName = :STAFF_LAST_NAME AND FirstName = :STAFF_FIRST_NAME AND Kaii_Toroku_No__c = null
];
Integer relations = [SELECT COUNT() FROM AccountRelationship WHERE AccountFromId = :STAFF_ACCOUNT_ID AND AccountToId IN :accounts AND Type = '管理元'];
Integer customerAccounts = [SELECT COUNT() FROM Account WHERE Id IN :accounts AND IsCustomerPortal = true];
Integer meisai = [SELECT COUNT() FROM Juji_Jigyo_Meisai__c WHERE Juji_Meisai_Juji_Jigyo__c IN :jigyos];
Integer ouboMeisai = [SELECT COUNT() FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :jigyos];
Integer wariate = [SELECT COUNT() FROM Juji_Jigyo_Wariate__c WHERE Wari_Juji_Jigyo__c IN :jigyos];

System.debug(LoggingLevel.ERROR, '件数：Account ' + accounts.size() + '（2。カスタマー ' + customerAccounts + '）、支部 ' + sibuAccounts.size() + '（2）、取引先リレーション（近畿税理士会 → ACC）' + relations + '（2）、従事場所マスタ ' + basyos.size() + '（2）、従事事業 ' + jigyos.size()
    + '（8）、従事事業明細 ' + meisai + '（9）、会員 ' + members.size() + '（5）、職員 ' + staffs.size() + '（1。ユーザあり ' + [SELECT COUNT() FROM User WHERE ContactId IN :staffs] + '）、相談員 ' + sodanins.size() + '（3）、応募 ' + oubos.size()
    + '（7）、応募明細 ' + ouboMeisai + '（6）、割当 ' + wariate + '（4）');

// 081 の割当人数の確認用（事業A の割当の一覧）
String jigyoNoA = JIGYO_NOS[0];
for (Juji_Jigyo_Wariate__c w : [
    SELECT Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c, Wari_Wriate_Flag__c, Wari_Kakutei_Flag__c, Wari_Kaiin__c, Wari_Kaiin__r.Kaii_Toroku_No__c,
        Wari_Soudanin_Master__r.SouM_Sodanin_No__c
    FROM Juji_Jigyo_Wariate__c
    WHERE Wari_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c = :jigyoNoA AND Wari_Juji_Jigyo__r.Juji_Jisi_Nendo__c = :NENDO
    ORDER BY Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c
]) {
    System.debug(LoggingLevel.ERROR, '割当：' + w.Wari_Juji_Nengapi__c + ' ' + w.Wari_Kaisi_Jikoku__c + '-' + w.Wari_Syuryo_Jikoku__c + ' 割当=' + w.Wari_Wriate_Flag__c + ' 確定=' + w.Wari_Kakutei_Flag__c
        + ' 従事者=' + (w.Wari_Kaiin__c != null ? w.Wari_Kaiin__r.Kaii_Toroku_No__c : w.Wari_Soudanin_Master__r.SouM_Sodanin_No__c));
}
