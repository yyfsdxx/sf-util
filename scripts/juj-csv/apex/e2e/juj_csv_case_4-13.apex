// 単体テスト「48」4-13（法人の会・枝番の 0 埋め。No.89）の前提データ
// 前提：juj_csv_e2e_insert.apex を実行済み
// ① 法人 990001-001 の 所属税理士会 がない場合（12/23 より前の e2e_insert で登録）は、支部 971 と同じ会を設定する
// ② 他の会の法人 990002-001 を登録する
// 取込データ：scripts/juj-csv/data/cases/4-13/06_従事事業実績.csv
// 削除：juj_csv_e2e_delete.apex（法人は 名前＋法人番号 990001～990009 で削除するため、② も削除される）

// 他の会（本会の Account）の ID。空の場合は e2e の会以外の本会から 1 件を使う
String OTHER_KAI_ID = '';

Id kaiId = [SELECT Jims_Shozoku_Zerisikai__c FROM Account WHERE Name = 'CSVテスト支部971' AND Jims_Sibu_Code__c = '971' LIMIT 1].Jims_Shozoku_Zerisikai__c;

List<Account> hojins = [SELECT Id FROM Account WHERE Name = 'CSVテスト法人' AND Jims_Hojin_No__c = '990001' AND Jims_Shozoku_Zerisikai__c = null];
for (Account a : hojins) {
    a.Jims_Shozoku_Zerisikai__c = kaiId;
}
update hojins;

if (String.isBlank(OTHER_KAI_ID)) {
    List<Account> others = [SELECT Id FROM Account WHERE Jims_sibu_kubun__c = '0' AND Id != :kaiId ORDER BY CreatedDate LIMIT 1];
    if (others.isEmpty()) {
        throw new IllegalArgumentException('他の会（支部区分＝本会）の Account がありません。登録して OTHER_KAI_ID を指定してください');
    }
    OTHER_KAI_ID = others[0].Id;
}
if ([SELECT COUNT() FROM Account WHERE Name = 'CSVテスト法人' AND Jims_Hojin_No__c = '990002'] == 0) {
    insert new Account(Name = 'CSVテスト法人', Jims_Hojin_No__c = '990002', Jims_Hojin_No_Edaban__c = '001', Jims_Shozoku_Zerisikai__c = OTHER_KAI_ID);
}
for (Account a : [SELECT Jims_Hojin_No__c, Jims_Hojin_No_Edaban__c, Jims_Shozoku_Zerisikai__r.Name FROM Account
                  WHERE Name = 'CSVテスト法人' AND Jims_Hojin_No__c IN ('990001', '990002') ORDER BY Jims_Hojin_No__c]) {
    System.debug(LoggingLevel.ERROR, '法人 ' + a.Jims_Hojin_No__c + '-' + a.Jims_Hojin_No_Edaban__c + '：' + a.Jims_Shozoku_Zerisikai__r.Name);
}
