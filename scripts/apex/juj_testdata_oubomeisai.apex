// =====================================================================
// 従事事業応募 単体テスト用 応募明細の操作スクリプト（時間帯1件版のみ）
// 内容：OB1（T100002・事業A）の応募明細を追加・削除・更新し、他ユーザ（マイページ等）の変更を再現する
// 実行：sf apex run --file scripts/apex/juj_testdata_oubomeisai.apex --target-org <alias>
// 使うテスト（19-2）：080 No.10-14（重複）、No.11-9〜11-11（応募明細の排他）
//   No.10-14 ：OB1 を画面で開く前に「追加」を実行する
//   No.11-9〜11：OB1 を画面で「応募情報表示」した後、「登録」の前に実行する
// ※ OPERATION を変更してから実行する。テスト後は juj_testdata_reset.apex で元に戻す
// =====================================================================

// 'ADD'＝追加（11/03 13:00-15:00。OM1 と同じ時間帯）、'DELETE'＝1件削除、'UPDATE'＝1件更新（値は変えない）
String OPERATION = 'ADD';

Juji_Jigyo_Oubo__c ob = [
    SELECT Id, Oubo_Juji_Jigyo__c FROM Juji_Jigyo_Oubo__c
    WHERE Oubo_Kaiin__r.Kaii_Toroku_No__c = 'T100002' AND Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c = '9990001'
    AND Oubo_Juji_Jigyo__r.Juji_Jisi_Nendo__c = '2026'
    LIMIT 1
];
List<Juji_Jigyo_Oubo_Meisai__c> ms = [
    SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c = :ob.Id
    ORDER BY Oubo_Meisa_Juji_Kano_Nengapi__c, Oubo_Meisai_Kaisi_Jikoku__c
];

if (OPERATION == 'ADD') {
    insert new Juji_Jigyo_Oubo_Meisai__c(
        Oubo_Meisa_Juji_Jigyo_Oubo__c = ob.Id,
        Oubo_Meisa_Juji_Jigyo__c = ob.Oubo_Juji_Jigyo__c,
        Oubo_Meisa_Juji_Kano_Nengapi__c = Date.newInstance(2026, 11, 3),
        Oubo_Meisai_Kaisi_Jikoku__c = Time.newInstance(13, 0, 0, 0),
        Oubo_Meisai_Syuryo_Jikoku__c = Time.newInstance(15, 0, 0, 0)
    );
} else if (ms.isEmpty()) {
    throw new IllegalArgumentException('OB1 の応募明細がありません。');
} else if (OPERATION == 'DELETE') {
    delete ms[0];
} else if (OPERATION == 'UPDATE') {
    update ms[0]; // 値を変えずに更新してもシステム更新日時が変わる
} else {
    throw new IllegalArgumentException('OPERATION は ADD・DELETE・UPDATE のいずれかを指定してください。');
}

System.debug(LoggingLevel.ERROR, OPERATION + ' 完了：OB1 の応募明細 ' + [
    SELECT COUNT() FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c = :ob.Id
] + '件');
