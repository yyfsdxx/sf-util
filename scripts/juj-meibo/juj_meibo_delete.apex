// =====================================================================
// 応募者名簿CSV出力 単体テスト用データ 削除スクリプト
// 内容：juj_meibo_insert.apex で登録したデータを削除する（応募明細 → 応募 → 従事事業 → 従事場所マスタ → 会員 → 相談員 → 支部）
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_delete.apex --target-org <alias>
// ※ 大量データ（従事事業 9810099/2099）に応募が残っている場合はエラー（先に juj_meibo_vol_delete.apex を実行する）
// ※ キーに完全一致するデータだけを削除する（LIKE は使わない）
// =====================================================================

// ---------- テストデータのキー（insert と同じ値）----------
List<String> SIBU_CODES = new List<String>{ '981', '982', '983' };
List<String> SIBU_ACCOUNT_NAMES = new List<String>{ 'テスト名簿東支部Acc', 'テスト名簿西支部Acc', 'テスト名簿南支部Acc' };
List<String> BASYO_NOS = new List<String>{ '9810000001', '9810000002', '9810000003', '98101' };
List<String> KAIIN_NOS = new List<String>{ '8981001', '8981002', '8981003', '8981004', '8981005' };
List<String> SODANIN_NOS = new List<String>{ '9981001', '9981002' };
// 従事事業（従事事業No./実施年度）。最後の 9810099/2099 は大量データの事業
List<String> JIGYO_KEYS = new List<String>{
    '9810001/2026', '9810002/2026', '9810003/2026', '9810004/2026', '9810001/2025', '9810001/2027', '98199/2026', '9810008/2026',
    '9810099/2099'
};
String VOL_KEY = '9810099/2099';

Set<String> jigyoNos = new Set<String>();
Set<String> nendos = new Set<String>();
for (String k : JIGYO_KEYS) {
    jigyoNos.add(k.substringBefore('/'));
    nendos.add(k.substringAfter('/'));
}
Set<String> keySet = new Set<String>(JIGYO_KEYS);
List<Juji_Jigyo__c> jigyos = new List<Juji_Jigyo__c>();
Id volJigyoId;
for (Juji_Jigyo__c r : [
    SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Jisi_Nendo__c FROM Juji_Jigyo__c
    WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c IN :nendos
]) {
    String key = r.Juji_Juji_Jigyo_No__c + '/' + r.Juji_Jisi_Nendo__c;
    if (!keySet.contains(key)) {
        continue;
    }
    if (key == VOL_KEY) {
        volJigyoId = r.Id;
    }
    jigyos.add(r);
}
if (volJigyoId != null) {
    Integer volCount = [SELECT COUNT() FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :volJigyoId];
    if (volCount > 0) {
        throw new IllegalArgumentException('大量データの応募が ' + volCount + ' 件残っています。先に juj_meibo_vol_delete.apex を REMAINING=0 まで実行してください。');
    }
}

List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Juji_Jigyo_Oubo_Meisai__c> meisais = [SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c IN :oubos];
List<Juji_Basyo_Master__c> basyos = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :BASYO_NOS];
List<Contact> members = [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c IN :KAIIN_NOS];
List<Soudanin_Master__c> sodanins = [SELECT Id FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :SODANIN_NOS];
List<Account> sibus = [SELECT Id FROM Account WHERE Name IN :SIBU_ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :SIBU_CODES];

delete meisais;
delete oubos;
delete jigyos;
delete basyos;
delete members;
delete sodanins;
delete sibus;

System.debug(LoggingLevel.ERROR, '削除完了：応募明細 ' + meisais.size() + '、応募 ' + oubos.size() + '、従事事業 ' + jigyos.size()
    + '、従事場所マスタ ' + basyos.size() + '、会員 ' + members.size() + '、相談員 ' + sodanins.size() + '、支部 ' + sibus.size());
