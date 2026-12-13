// 単体テスト「48」4-11（懲戒処分の期間）の前提データ
// 前提：juj_csv_e2e_insert.apex を実行済み
// 8810005 の懲戒処分（業務停止。insert では 2026/01/01～2027/12/31）を 2026/11/01～2026/11/06 に変更する（システム日付を含まない期間）
// 取込データ：scripts/csv-testdata/out/cases/4-11/05_従事事業割当.csv（9980001 の 11/06・11/07）
// 元に戻す：juj_csv_e2e_delete.apex → juj_csv_e2e_insert.apex
List<Tyokai_Syobun_Rireki__c> rirekis = [
    SELECT Id FROM Tyokai_Syobun_Rireki__c WHERE Chok_Toroku_No__c = '8810005' AND Chok_Tyokai_Kubun__c = '業務停止'
];
for (Tyokai_Syobun_Rireki__c r : rirekis) {
    r.Chok_Tyokai_Syobun_Nengapi_Kaisi__c = Date.newInstance(2026, 11, 1);
    r.Chok_Tyokai_Syobun_Nengapi_Syuryo__c = Date.newInstance(2026, 11, 6);
}
update rirekis;
System.debug('更新：' + rirekis.size() + ' 件（1 件であること）');
