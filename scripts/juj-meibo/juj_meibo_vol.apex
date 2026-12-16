// =====================================================================
// 応募者名簿CSV出力 大量データ 登録スクリプト（繰り返し実行）
// 内容：luz `53-2` 10 章。従事事業 9810099（実施年度 2099）に、応募（相談員）と応募明細を 1 件ずつ TARGET 件まで登録する
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_vol.apex --target-org <alias>
//       1 回に CHUNK 件ずつ登録する。ログの REMAINING=0 になるまで繰り返す（既定の 10,001 件なら 6 回）
// 前提：juj_meibo_insert.apex を実行済み（支部 SB1・従事場所 BS1 を使う）
// 境界値のテスト：TARGET = 10000 で登録 → 53 の 6-1 → TARGET = 10001 に変えて 1 回実行 → 6-2
// 削除は juj_meibo_vol_delete.apex
// =====================================================================

Integer TARGET = 10001; // 応募の件数（応募明細も同じ件数）
Integer CHUNK = 2000; // 1 回の登録件数（相談員・応募・明細で 3 倍の DML 行。上限 10,000 行に収める）

// 登録するレコードの所有者（User Id）。null の場合は実行ユーザー。共有が所有者で決まる場合に、テストするユーザーを指定する
// 所有者項目がないオブジェクト（主従関係の子）には設定しない
Id OWNER_ID = null;

// ---------- キー（vol_delete と同じ値）----------
String VOL_JIGYO_NO = '9810099';
String VOL_NENDO = '2099';
String SODANIN_PREFIX = '96'; // 相談員番号：96＋5 桁の連番（9600001〜）
String SIBU_ACCOUNT_NAME = 'テスト名簿東支部Acc'; // insert の SB1
String SIBU_CODE = '981';
String BASYO_NO = '9810000001'; // insert の BS1

if (OWNER_ID != null && [SELECT COUNT() FROM User WHERE Id = :OWNER_ID AND IsActive = true] == 0) {
    throw new IllegalArgumentException('OWNER_ID（' + OWNER_ID + '）は有効なユーザーではありません。');
}

List<Account> sibus = [SELECT Id FROM Account WHERE Name = :SIBU_ACCOUNT_NAME AND Jims_Sibu_Code__c = :SIBU_CODE];
List<Juji_Basyo_Master__c> basyos = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = :BASYO_NO];
if (sibus.isEmpty() || basyos.isEmpty()) {
    throw new IllegalArgumentException('支部 SB1 または従事場所 BS1 がありません。先に juj_meibo_insert.apex を実行してください。');
}

// ---------- 大量データの従事事業（なければ作成）----------
List<Juji_Jigyo__c> jvs = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :VOL_JIGYO_NO AND Juji_Jisi_Nendo__c = :VOL_NENDO];
Juji_Jigyo__c jv;
if (jvs.isEmpty()) {
    jv = new Juji_Jigyo__c(
        Juji_Juji_Jigyo_No__c = VOL_JIGYO_NO,
        Juji_Jisi_Nendo__c = VOL_NENDO,
        Juji_Juji_Jigyo_Name__c = 'テスト名簿大量データ',
        Juji_Jimusyo_Hojin__c = sibus[0].Id,
        Juji_Juji_Basyo_Master__c = basyos[0].Id,
        Juji_Syakin_Siharai_Hoho__c = '0',
        Juji_Kotuhi_Siharai_Hoho__c = '0',
        Juji_Internet_Bosyu_Kubun__c = '1',
        Juji_Internet_Bosyu_Kikan_From__c = Date.newInstance(2026, 10, 1),
        Juji_Internet_Bosyu_Kikan_To__c = Date.newInstance(2026, 12, 31),
        Juji_Internet_Bosyu_Taisyo__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = '0',
        Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '1'
    );
    for (String field : new List<String>{
        'Juji_Skill_Syotoku_Zei__c', 'Juji_Skill_Hojin_Zei__c', 'Juji_Skill_Sisan_Zei__c', 'Juji_Skill_Syohi_Zei__c',
        'Juji_Skill_Kaisyaho__c', 'Juji_Skill_Zaimu_Kaikei__c', 'Juji_Skill_Joto_Sanrin__c', 'Juji_Skill_Zoyo_Zei__c'
    }) {
        jv.put(field, true);
    }
    setOwners(new List<SObject>{ jv }, OWNER_ID);
    insert jv;
} else {
    jv = jvs[0];
}

Integer current = [SELECT COUNT() FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :jv.Id];
if (current > TARGET) {
    throw new IllegalArgumentException('応募が既に ' + current + ' 件あり、TARGET（' + TARGET + '）を超えています。juj_meibo_vol_delete.apex で削除してから実行してください。');
}
Integer n = Math.min(CHUNK, TARGET - current);

// ---------- 相談員・応募・応募明細 ----------
List<Soudanin_Master__c> sodanins = new List<Soudanin_Master__c>();
for (Integer i = 1; i <= n; i++) {
    String no = SODANIN_PREFIX + String.valueOf(current + i).leftPad(5, '0');
    sodanins.add(new Soudanin_Master__c(SouM_Sodanin_No__c = no, SouM_Sodanin_Name__c = '名簿大量' + no,
        SouM_Sodanin_Name_Furigana__c = 'メイボタイリョウ', SouM_Jimusyo_Jusyo__c = '京都府京都市大量' + no,
        SouM_Jimusyo_Tel_No__c = '075-900-0000', SouM_Kojin_Hojin_Kubun__c = '個人'));
}
Database.DMLOptions allowDup = new Database.DMLOptions();
allowDup.DuplicateRuleHeader.allowSave = true;
allowDup.OptAllOrNone = true;
setOwners(sodanins, OWNER_ID);
Database.insert(sodanins, allowDup);

List<Juji_Jigyo_Oubo__c> oubos = new List<Juji_Jigyo_Oubo__c>();
for (Integer i = 0; i < n; i++) {
    Juji_Jigyo_Oubo__c o = new Juji_Jigyo_Oubo__c(
        Oubo_Juji_Jigyo__c = jv.Id,
        Oubo_Soudanin_Master__c = sodanins[i].Id,
        Oubo_Uketuke_No__c = current + i + 1,
        Oubo_Kibo_Juji_Nisu__c = 1,
        Oubo_Juji_Keiken__c = '1',
        Oubo_Renrakusaki_Mail__c = 'meibo-vol@example.com',
        Oubo_Biko__c = '大量データの備考'
    );
    for (String day : new List<String>{ 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }) {
        o.put('Oubo_Juji_Kano_Yobi_Flag_' + day + '__c', day == 'Mon' ? '1' : '0');
    }
    for (String field : new List<String>{
        'Oubo_Skill_Syotoku_Zei__c', 'Oubo_Skill_Hojin_Zei__c', 'Oubo_Skill_Sisan_Zei__c', 'Oubo_Skill_Syohi_Zei__c',
        'Oubo_Skill_Kaisyaho__c', 'Oubo_Skill_Zaimu_Kaikei__c', 'Oubo_Skill_Joto_Sanrin__c', 'Oubo_Skill_Zoyo_Zei__c'
    }) {
        o.put(field, '3');
    }
    oubos.add(o);
}
setOwners(oubos, OWNER_ID);
insert oubos;

List<Juji_Jigyo_Oubo_Meisai__c> meisais = new List<Juji_Jigyo_Oubo_Meisai__c>();
Date baseDate = Date.newInstance(2099, 4, 1);
for (Integer i = 0; i < n; i++) {
    meisais.add(new Juji_Jigyo_Oubo_Meisai__c(
        Oubo_Meisa_Juji_Jigyo_Oubo__c = oubos[i].Id,
        Oubo_Meisa_Juji_Jigyo__c = jv.Id,
        Oubo_Meisa_Juji_Kano_Nengapi__c = baseDate.addDays(Math.mod(current + i, 365)),
        Oubo_Meisai_Kaisi_Jikoku__c = Time.newInstance(10, 0, 0, 0),
        Oubo_Meisai_Syuryo_Jikoku__c = Time.newInstance(11, 0, 0, 0)
    ));
}
setOwners(meisais, OWNER_ID);
insert meisais;

Integer remaining = TARGET - current - n;
System.debug(LoggingLevel.ERROR, '登録：応募 ' + n + ' 件（合計 ' + (current + n) + ' / ' + TARGET + '）REMAINING=' + remaining);

// 所有者を設定する（userId が null の場合は何もしない＝実行ユーザー。所有者項目がないオブジェクト（主従の子）も何もしない）
void setOwners(List<SObject> recs, Id userId) {
    if (userId == null || recs == null || recs.isEmpty()) {
        return;
    }
    Schema.SObjectField f = recs[0].getSObjectType().getDescribe().fields.getMap().get('OwnerId');
    if (f == null || !f.getDescribe().isCreateable()) {
        return;
    }
    for (SObject r : recs) {
        if (r != null) r.put('OwnerId', userId);
    }
}
