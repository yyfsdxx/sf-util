// 登録済みのテスト用 従事事業（9980001～9980099）の 応募時任意入力項目フラグ が空の場合に 1（許可）を設定する
// 用途：12/23 より前に juj_csv_e2e_insert.apex・juj_csv_perm_insert.apex で登録したデータを、登録し直さずに使う場合に 1 回だけ実行する
//       （空のフラグは 12/23 から 禁止 として扱うため、設定しないと 応募 のスキル等が No.53・54 のエラーになる）
// 値があるフラグ（9980004・9980005 の 0）は変更しない

final List<String> FLAGS = new List<String>{
    'Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c', 'Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c',
    'Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c', 'Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c'
};
List<String> jigyoNos = new List<String>();
for (Integer i = 9980001; i <= 9980099; i++) jigyoNos.add(String.valueOf(i));

List<Juji_Jigyo__c> targets = new List<Juji_Jigyo__c>();
for (Juji_Jigyo__c j : Database.query('SELECT Id, ' + String.join(FLAGS, ', ') + ' FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos')) {
    Boolean changed = false;
    for (String f : FLAGS) {
        if (j.get(f) == null) {
            j.put(f, '1');
            changed = true;
        }
    }
    if (changed) targets.add(j);
}
update targets;
System.debug(LoggingLevel.ERROR, '更新しました：従事事業 ' + targets.size() + ' 件');
