// =====================================================================
// 従事事業CSV登録 件数（性能）測定用 CSV で登録したデータの削除（従事事業No. 9970001～9979999）
// 実行：繰り返し実行する（1 回に CHUNK 件ずつ削除。「REMAINING=0」が出るまで）
//   bash scripts/juj-csv/tools/vol_loop.sh <alias> scripts/juj-csv/apex/vol/juj_csv_vol_delete_registered.apex
// マスタ・会員は残す（同じデータをもう一度取り込める）。キーは完全一致（LIKE は使わない）
// 誤削除の防止：テスト用の従事場所（C000000081＋setup で設定した名前）の従事事業に限る
// =====================================================================

Integer CHUNK = 5000; // 1 回に削除する行数（CPU 時間の制限に当たる場合は小さくする）

List<String> jigyoNos = new List<String>();
for (Integer i = 9970001; i <= 9979999; i++) jigyoNos.add(String.valueOf(i));
// テスト用の従事場所（キー＋setup で設定した名前が一致するもの）の従事事業に限る
Set<Id> basyoIds = new Map<Id, Juji_Basyo_Master__c>([SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = 'C000000081' AND JujM_Juji_Basyo_Name__c = 'CSV件数測定会場']).keySet();
Set<Id> jigyoIds = new Map<Id, Juji_Jigyo__c>([SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c = '2026' AND Juji_Juji_Basyo_Master__c IN :basyoIds]).keySet();

// 実績 → 割当 → 応募明細 → 応募 → 明細 → 従事事業 の順に、合計 CHUNK 件まで削除する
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

// 上限まで削除した場合は残りがある可能性がある（次の実行で 0 件なら REMAINING=0）
System.debug(LoggingLevel.ERROR, '削除 ' + deleted + ' REMAINING=' + (budget == 0 ? 'あり' : '0'));
