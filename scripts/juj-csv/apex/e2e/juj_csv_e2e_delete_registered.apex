// =====================================================================
// 従事事業CSV登録 結合テスト（e2e）用データ 削除スクリプト（CSV で登録したデータのみ）
// 実行：sf apex run --file scripts/juj-csv/apex/e2e/juj_csv_e2e_delete_registered.apex --target-org <alias>
// 既存データ（juj_csv_e2e_insert.apex）は残し、取込前の状態に戻す。e2e_ok を繰り返し取り込むときに使う
//   ・従事事業No. 9980011～9980099：事業ごと削除（明細・応募・応募明細・割当・実績を含む）
//   ・従事事業No. 9980001～9980005：insert で登録していない明細・応募・応募明細・割当・実績を削除
//   ・9980001 の割当（8810001・2026/11/04）の従事フラグを 0 に戻す（e2e_ok の実績で 1 になる）
// ※ キーは下の値に完全一致するものだけを削除する（前方一致・LIKE は使わない）。従事事業はテスト用の従事場所（キー＋名前が一致）のものに限る
// =====================================================================

String NENDO = '2026';
List<String> SETUP_JIGYO_NOS = new List<String>();
for (Integer i = 9980001; i <= 9980005; i++) SETUP_JIGYO_NOS.add(String.valueOf(i));
List<String> CSV_JIGYO_NOS = new List<String>();
for (Integer i = 9980011; i <= 9980099; i++) CSV_JIGYO_NOS.add(String.valueOf(i));

// insert で登録した子レコードのキー（従事事業No.|登録番号|日付|開始時刻。明細は登録番号なし、応募は日付・時刻なし）
Set<String> SETUP_MEISAI = new Set<String>{
    '9980001||2026-11-04|', '9980001||2026-11-05|', '9980001||2026-11-06|', '9980001||2026-11-07|', '9980001||2026-11-08|',
    '9980002||2026-11-06|', '9980005||2026-11-14|'
};
Set<String> SETUP_OUBO = new Set<String>{ '9980001|8810001||' };
Set<String> SETUP_OUBO_MEISAI = new Set<String>{ '9980001|8810001|2026-11-05|0900' };
Set<String> SETUP_WARIATE = new Set<String>{ '9980001|8810001|2026-11-04|0900', '9980001|8810002|2026-11-07|0900', '9980002|8810006|2026-11-06|0900' };
Set<String> SETUP_JISSEKI = new Set<String>{ '9980001|8810002|2026-11-05|1300', '9980002|8810007|2026-11-06|0900' };

// ---------- 1. CSV で作った従事事業（9980011～9980099）----------
List<Juji_Basyo_Master__c> testBasyos = [
    SELECT Id FROM Juji_Basyo_Master__c
    WHERE JujM_Juji_Basyo_No__c IN ('C000000001', 'C000000002', 'C000000003', 'C000000004')
        AND JujM_Juji_Basyo_Name__c IN ('CSVテスト会場1', 'CSVテスト会場2（時間なし）', 'CSVテスト会場3', 'CSVテスト会場4')
];
List<Juji_Jigyo__c> csvJigyos = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :CSV_JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO AND Juji_Juji_Basyo_Master__c IN :testBasyos];
List<Juji_Jigyo_Oubo__c> csvOubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :csvJigyos];

// ---------- 2. 既存の従事事業（9980001～9980005）に CSV で追加した子レコード ----------
List<Juji_Jigyo__c> setupJigyos = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :SETUP_JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO AND Juji_Juji_Basyo_Master__c IN :testBasyos];
List<SObject> addedJisseki = new List<SObject>();
for (Juji_Jigyo_Jisseki__c r : [SELECT Id, Jiss_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, Jiss_Kaiin__r.Kaii_Toroku_No__c, Jiss_Soudanin_Master__r.SouM_Sodanin_No__c,
        Jiss_Juji_Nengapi__c, Jiss_Kaisi_Jikoku__c FROM Juji_Jigyo_Jisseki__c WHERE Jiss_Juji_Jigyo__c IN :setupJigyos]) {
    String no = personNo(r.Jiss_Kaiin__r, r.Jiss_Soudanin_Master__r);
    if (!SETUP_JISSEKI.contains(key(r.Jiss_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, no, r.Jiss_Juji_Nengapi__c, r.Jiss_Kaisi_Jikoku__c))) addedJisseki.add(r);
}
List<SObject> addedWariate = new List<SObject>();
Juji_Jigyo_Wariate__c resetWariate;
for (Juji_Jigyo_Wariate__c r : [SELECT Id, Wari_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, Wari_Kaiin__r.Kaii_Toroku_No__c, Wari_Soudanin_Master__r.SouM_Sodanin_No__c,
        Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Juji_Flag__c FROM Juji_Jigyo_Wariate__c WHERE Wari_Juji_Jigyo__c IN :setupJigyos]) {
    String no = personNo(r.Wari_Kaiin__r, r.Wari_Soudanin_Master__r);
    String k = key(r.Wari_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, no, r.Wari_Juji_Nengapi__c, r.Wari_Kaisi_Jikoku__c);
    if (!SETUP_WARIATE.contains(k)) addedWariate.add(r);
    else if (k == '9980001|8810001|2026-11-04|0900' && r.Wari_Juji_Flag__c != '0') resetWariate = new Juji_Jigyo_Wariate__c(Id = r.Id, Wari_Juji_Flag__c = '0');
}
List<SObject> addedOuboMeisai = new List<SObject>();
for (Juji_Jigyo_Oubo_Meisai__c r : [SELECT Id, Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c,
        Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Toroku_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Sodanin_No__c,
        Oubo_Meisa_Juji_Kano_Nengapi__c, Oubo_Meisai_Kaisi_Jikoku__c FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :setupJigyos]) {
    Juji_Jigyo_Oubo__c o = r.Oubo_Meisa_Juji_Jigyo_Oubo__r;
    String no = personNo(o.Oubo_Kaiin__r, o.Oubo_Soudanin_Master__r);
    if (!SETUP_OUBO_MEISAI.contains(key(r.Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, no, r.Oubo_Meisa_Juji_Kano_Nengapi__c, r.Oubo_Meisai_Kaisi_Jikoku__c))) addedOuboMeisai.add(r);
}
List<SObject> addedOubo = new List<SObject>();
for (Juji_Jigyo_Oubo__c r : [SELECT Id, Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, Oubo_Kaiin__r.Kaii_Toroku_No__c, Oubo_Soudanin_Master__r.SouM_Sodanin_No__c
        FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :setupJigyos]) {
    String no = personNo(r.Oubo_Kaiin__r, r.Oubo_Soudanin_Master__r);
    if (!SETUP_OUBO.contains(key(r.Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, no, null, null))) addedOubo.add(r);
}
List<SObject> addedMeisai = new List<SObject>();
for (Juji_Jigyo_Meisai__c r : [SELECT Id, Juji_Meisai_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, Juji_Meisai_Jisi_Nengapi__c
        FROM Juji_Jigyo_Meisai__c WHERE Juji_Meisai_Juji_Jigyo__c IN :setupJigyos]) {
    if (!SETUP_MEISAI.contains(key(r.Juji_Meisai_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, null, r.Juji_Meisai_Jisi_Nengapi__c, null))) addedMeisai.add(r);
}

// 実績 → 割当 → 応募明細 → 応募 → 明細 → CSV の従事事業、最後に従事フラグを戻す
delete addedJisseki;
delete addedWariate;
delete addedOuboMeisai;
delete addedOubo;
delete addedMeisai;
delete csvOubos;
delete csvJigyos;
if (resetWariate != null) update resetWariate;

System.debug(LoggingLevel.ERROR, '削除しました：CSV の従事事業 ' + csvJigyos.size() + '（応募 ' + csvOubos.size() + '）、既存の事業への追加分 明細 ' + addedMeisai.size()
    + '・応募 ' + addedOubo.size() + '・応募明細 ' + addedOuboMeisai.size() + '・割当 ' + addedWariate.size() + '・実績 ' + addedJisseki.size()
    + '、従事フラグを戻した割当 ' + (resetWariate == null ? 0 : 1));

String key(String jigyoNo, String personNo, Date d, Time t) {
    return jigyoNo + '|' + (personNo == null ? '' : personNo) + '|' + (d == null ? '' : String.valueOf(d)) + '|'
        + (t == null ? '' : String.valueOf(t.hour()).leftPad(2, '0') + String.valueOf(t.minute()).leftPad(2, '0'));
}

// 登録番号（会員）または相談員番号
String personNo(Contact kaiin, Soudanin_Master__c sodanin) {
    return kaiin != null ? kaiin.Kaii_Toroku_No__c : (sodanin != null ? sodanin.SouM_Sodanin_No__c : null);
}
