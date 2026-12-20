// =====================================================================
// 従事事業CSV登録 権限テスト用データ 削除スクリプト
// 実行：sf apex run --file scripts/juj-csv/apex/perm/juj_csv_perm_delete.apex --target-org <alias>
// 対象：juj_csv_perm_insert.apex で登録したデータ ＋ data/perm の CSV で登録したデータ（e2e のデータは残す）
//   従事事業 9980061～9980065（既存）・9980071～9980075（CSV で新規登録）とその 明細・応募・応募明細・割当・実績、会員 8810061、従事場所 C000000005
// ※ キー（完全一致）＋ テスト用の従事場所（C000000001・C000000003・C000000005）・e2e の支部（971・972）に属するものに限る
// ※ e2e_delete より先に実行する（e2e_delete は C000000005 の事業・従事場所を削除しない）
// =====================================================================

String NENDO = '2026';
List<String> JIGYO_NOS = new List<String>{ '9980061', '9980062', '9980063', '9980064', '9980065', '9980071', '9980072', '9980073', '9980074', '9980075' };

List<Juji_Basyo_Master__c> basyos = [
    SELECT Id FROM Juji_Basyo_Master__c
    WHERE (JujM_Juji_Basyo_No__c = 'C000000001' AND JujM_Juji_Basyo_Name__c = 'CSVテスト会場1')
        OR (JujM_Juji_Basyo_No__c = 'C000000003' AND JujM_Juji_Basyo_Name__c = 'CSVテスト会場3')
        OR (JujM_Juji_Basyo_No__c = 'C000000005' AND JujM_Juji_Basyo_Name__c = 'CSV権限テスト会場')
];
List<Juji_Basyo_Master__c> permBasyos = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = 'C000000005' AND JujM_Juji_Basyo_Name__c = 'CSV権限テスト会場'];
List<Juji_Jigyo__c> jigyos = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO AND Juji_Juji_Basyo_Master__c IN :basyos];
List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Contact> members = [
    SELECT Id FROM Contact
    WHERE Kaii_Toroku_No__c = '8810061' AND LastName = 'CSVテスト 会員（他支部）' AND Account.Name IN ('CSVテスト支部971', 'CSVテスト支部972')
];

// 応募（応募明細は主従で連動削除）→ 従事事業（明細・応募明細・割当・実績は主従で連動削除）→ 会員 → 従事場所
delete oubos;
delete jigyos;
delete members;
delete permBasyos;
System.debug(LoggingLevel.ERROR, '削除しました：従事事業 ' + jigyos.size() + '、応募 ' + oubos.size() + '、会員 ' + members.size() + '、従事場所 ' + permBasyos.size());
