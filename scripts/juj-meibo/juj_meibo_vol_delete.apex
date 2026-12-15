// =====================================================================
// 応募者名簿CSV出力 大量データ 削除スクリプト（繰り返し実行）
// 内容：juj_meibo_vol.apex で登録した応募・応募明細・相談員を CHUNK 件ずつ削除する。すべて消えたら従事事業 9810099/2099 も削除する
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_vol_delete.apex --target-org <alias>
//       ログの REMAINING=0 になるまで繰り返す
// ※ 相談員は、大量データの応募から参照されているものだけを削除する（LIKE は使わない）
// =====================================================================

Integer CHUNK = 2000;
String VOL_JIGYO_NO = '9810099';
String VOL_NENDO = '2099';

List<Juji_Jigyo__c> jvs = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :VOL_JIGYO_NO AND Juji_Jisi_Nendo__c = :VOL_NENDO];
if (jvs.isEmpty()) {
    System.debug(LoggingLevel.ERROR, '大量データの従事事業はありません。REMAINING=0');
} else {
    Juji_Jigyo__c jv = jvs[0];
    List<Juji_Jigyo_Oubo__c> oubos = [
        SELECT Id, Oubo_Soudanin_Master__c FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :jv.Id LIMIT :CHUNK
    ];
    Set<Id> sodaninIds = new Set<Id>();
    for (Juji_Jigyo_Oubo__c o : oubos) {
        if (o.Oubo_Soudanin_Master__c != null) {
            sodaninIds.add(o.Oubo_Soudanin_Master__c);
        }
    }
    List<Juji_Jigyo_Oubo_Meisai__c> meisais = [SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c IN :oubos];
    delete meisais;
    delete oubos;
    delete [SELECT Id FROM Soudanin_Master__c WHERE Id IN :sodaninIds];

    Integer remaining = [SELECT COUNT() FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :jv.Id];
    if (remaining == 0) {
        delete jv;
    }
    System.debug(LoggingLevel.ERROR, '削除：応募 ' + oubos.size() + ' 件、応募明細 ' + meisais.size() + ' 件、相談員 ' + sodaninIds.size()
        + ' 件' + (remaining == 0 ? '、従事事業 1 件' : '') + '。REMAINING=' + remaining);
}
