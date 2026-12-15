// =====================================================================
// 従事場所マスタ 登録の確認（トリガ MasterMaintenanceTriggerHandler の前提を調べ、試しに登録してロールバックする）
// 実行：sf apex run --file scripts/juj-csv/apex/check/juj_csv_basyo_demo.apex --target-org <alias>
// 結果：デバッグログの「#DEMO#」の行（sf apex run の出力を | grep '#DEMO#'）
// ※ 登録はセーブポイントでロールバックするため、org にデータは残らない
// =====================================================================

// ---------- 入力（画面で登録したい値）----------
String KAI_NAME = '近畿税理士会'; // 従事場所マスタ.税理士会 にする 本会（支部区分＝0）の Account 名
String SIBU_CODE = '971';         // 従事場所マスタ.支部コード
String BASYO_NO = 'C999999999';   // 試しに登録する従事場所No（既存と重ならない値）

// ---------- 1. 税理士会（本会）----------
List<Account> kais = [SELECT Id, Name, Jims_sibu_kubun__c FROM Account WHERE Name = :KAI_NAME];
System.debug('#DEMO# 1. 税理士会「' + KAI_NAME + '」：' + kais.size() + ' 件');
Id kaiId;
for (Account a : kais) {
    System.debug('#DEMO#    ' + a.Id + ' 支部区分=' + a.Jims_sibu_kubun__c + (a.Jims_sibu_kubun__c == '0' ? '（本会。これを使う）' : ''));
    if (a.Jims_sibu_kubun__c == '0') {
        kaiId = a.Id;
    }
}

// ---------- 2. 支部コードが同じ 事務所・法人 ----------
List<Account> sibus = [
    SELECT Id, Name, Jims_sibu_kubun__c, Jims_Shozoku_Zerisikai__c, Jims_Shozoku_Zerisikai__r.Name,
        Jims_Yuko_Kikan_From__c, Jims_Yuko_Kikan_To__c
    FROM Account WHERE Jims_Sibu_Code__c = :SIBU_CODE
];
System.debug('#DEMO# 2. 支部コード ' + SIBU_CODE + ' の 事務所・法人：' + sibus.size() + ' 件');
Integer okCount = 0;
for (Account a : sibus) {
    Boolean ok = a.Jims_sibu_kubun__c == '2' && kaiId != null && a.Jims_Shozoku_Zerisikai__c == kaiId;
    if (ok) {
        okCount++;
    }
    System.debug('#DEMO#    ' + a.Name + ' 支部区分=' + a.Jims_sibu_kubun__c + ' 所属税理士会=' + a.Jims_Shozoku_Zerisikai__r.Name
        + ' 有効期間=' + a.Jims_Yuko_Kikan_From__c + '～' + a.Jims_Yuko_Kikan_To__c + (ok ? ' ← 条件に合う' : ''));
}
System.debug('#DEMO#    条件（支部区分=2、所属税理士会=' + KAI_NAME + '）に合う支部：' + okCount + ' 件');

// ---------- 3. 試しに登録（ロールバック）----------
Savepoint sp = Database.setSavepoint();
try {
    Juji_Basyo_Master__c b = new Juji_Basyo_Master__c(
        JujM_Juji_Basyo_No__c = BASYO_NO, JujM_Juji_Basyo_Name__c = '登録確認用', JujM_Sibu_Code__c = SIBU_CODE, JujM_Zeirishikai__c = kaiId);
    insert b;
    b = [SELECT JujM_Zeirishikai_Search__c FROM Juji_Basyo_Master__c WHERE Id = :b.Id];
    System.debug('#DEMO# 3. 登録 OK（税理士会（検索用）=' + b.JujM_Zeirishikai_Search__c + '）');
} catch (Exception e) {
    System.debug('#DEMO# 3. 登録 NG：' + e.getMessage());
} finally {
    Database.rollback(sp);
}
