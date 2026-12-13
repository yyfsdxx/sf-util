// =====================================================================
// 従事事業CSV登録 件数（性能）測定用データの削除（すべて：CSV で登録したデータ・会員・マスタ）
// 実行：繰り返し実行する（1 回に CHUNK 件ずつ削除。「REMAINING=0」が出るまで）
//   bash scripts/juj-csv/tools/vol_loop.sh <alias> scripts/juj-csv/apex/vol/juj_csv_vol_delete_all.apex
// 誤削除の防止：キー（完全一致。LIKE は使わない）に加えて setup で設定した名前が一致するもの、テスト用の支部・従事場所に属するものに限る
// キー：従事事業No. 9970001～9979999、登録番号 8830000～8849999（末尾 9 を除く）、
//   支部コード 981、従事場所No. C000000081、銀行コード 9801
// =====================================================================

Integer CHUNK = 5000;

List<String> jigyoNos = new List<String>();
for (Integer i = 9970001; i <= 9979999; i++) jigyoNos.add(String.valueOf(i));
// テスト用の従事場所（キー＋setup で設定した名前が一致するもの）の従事事業に限る
Set<Id> basyoIds = new Map<Id, Juji_Basyo_Master__c>([SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = 'C000000081' AND JujM_Juji_Basyo_Name__c = 'CSV件数測定会場']).keySet();
Set<Id> jigyoIds = new Map<Id, Juji_Jigyo__c>([SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c = '2026' AND Juji_Juji_Basyo_Master__c IN :basyoIds]).keySet();
List<String> memberNos = new List<String>();
for (Integer n = 8830000; n < 8850000; n++) {
    if (Math.mod(n, 10) != 9) memberNos.add(String.valueOf(n));
}

// CSV で登録したデータ → 会員 → マスタ の順に、合計 CHUNK 件まで削除する
Integer budget = CHUNK;
Map<String, Integer> deleted = new Map<String, Integer>();
List<SObject> rows;
rows = [SELECT Id FROM Juji_Jigyo_Jisseki__c WHERE Jiss_Juji_Jigyo__c IN :jigyoIds LIMIT :budget];
delete rows; deleted.put('実績', rows.size()); budget -= rows.size();
if (budget > 0) { rows = [SELECT Id FROM Juji_Jigyo_Wariate__c WHERE Wari_Juji_Jigyo__c IN :jigyoIds LIMIT :budget]; delete rows; deleted.put('割当', rows.size()); budget -= rows.size(); }
if (budget > 0) { rows = [SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :jigyoIds LIMIT :budget]; delete rows; deleted.put('応募明細', rows.size()); budget -= rows.size(); }
if (budget > 0) { rows = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyoIds LIMIT :budget]; delete rows; deleted.put('応募', rows.size()); budget -= rows.size(); }
if (budget > 0) { rows = [SELECT Id FROM Juji_Jigyo_Meisai__c WHERE Juji_Meisai_Juji_Jigyo__c IN :jigyoIds LIMIT :budget]; delete rows; deleted.put('明細', rows.size()); budget -= rows.size(); }
if (budget > 0) { rows = [SELECT Id FROM Juji_Jigyo__c WHERE Id IN :jigyoIds LIMIT :budget]; delete rows; deleted.put('従事事業', rows.size()); budget -= rows.size(); }
if (budget > 0) {
    // テスト用の支部（支部コード 981＋setup で設定した名前）の会員に限る
    List<Account> testSibus = [SELECT Id FROM Account WHERE Jims_Sibu_Code__c = '981' AND Name = 'CSV件数測定支部981'];
    rows = [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c IN :memberNos AND AccountId IN :testSibus LIMIT :budget];
    delete rows; deleted.put('会員', rows.size()); budget -= rows.size();
}
if (budget > 0) {
    // マスタ（会員がすべて消えてから）
    List<Ginko_Siten_Master__c> sitens = [SELECT Id FROM Ginko_Siten_Master__c WHERE GiSM_Ginko_Code__c = '9801' AND Name = 'CSV件数測定銀行'];
    List<Ginko_Master__c> ginkos = [SELECT Id FROM Ginko_Master__c WHERE GinM_Ginko_Code__c = '9801' AND Name = 'CSV件数測定銀行'];
    List<Juji_Basyo_Master__c> basyos = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = 'C000000081' AND JujM_Juji_Basyo_Name__c = 'CSV件数測定会場'];
    List<Account> sibus = [SELECT Id FROM Account WHERE Jims_Sibu_Code__c = '981' AND Name = 'CSV件数測定支部981'];
    delete sitens; delete ginkos; delete basyos; delete sibus;
    deleted.put('マスタ', sitens.size() + ginkos.size() + basyos.size() + sibus.size());
}

System.debug(LoggingLevel.ERROR, '削除 ' + deleted + ' REMAINING=' + (budget == 0 ? 'あり' : '0'));
