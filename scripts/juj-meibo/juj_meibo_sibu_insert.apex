// =====================================================================
// 応募者名簿CSV出力 支部ユーザー用テストデータ 登録スクリプト（luz `53` 7 章・`53-2` 11 章）
// 内容：支部ユーザーが所属する実際の支部（SIBU_ACCOUNT_ID）に、テスト用の従事場所・従事事業・会員・応募・応募明細を登録する
//       他支部の会員の応募（`52` Q-30）は、juj_meibo_insert.apex の M2（支部 982）・相談員 S1 を使う
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_sibu_insert.apex --target-org <alias>
// 前提：juj_meibo_insert.apex を実行済み（SB2・M2・S1 を使う）
// 削除：juj_meibo_sibu_delete.apex（juj_meibo_delete.apex より先に実行する）
//
// ※ 実際の支部（SIBU_ACCOUNT_ID）は参照するだけで、変更・削除しない
// ※ 支部の支部区分が 2（支部）でない、所属税理士会が近畿でない場合は中断する
// ※ キーが一致するデータが既にある場合は中断する。エラーの場合はすべて取り消される
// =====================================================================

// ---------- 設定 ----------
Id SIBU_ACCOUNT_ID = '001BE00000db7DmYAI'; // 支部ユーザーが所属する支部（事務所・法人）
Id ZEIRISIKAI_ID = '001BE00000UrghOYAR'; // 近畿税理士会（支部の所属税理士会と一致すること）
// 登録するレコードの所有者（User Id）。null の場合は実行ユーザー。共有が所有者で決まる場合に、支部ユーザーの User Id を指定する
// 所有者項目がないオブジェクト（主従関係の子）と会員（MX1）には設定しない
Id OWNER_ID = null;

// ---------- テストデータのキー（juj_meibo_sibu_delete.apex と同じ値にすること）----------
String BASYO_NO = '9820000001';
String BASYO_NAME = 'テスト名簿支部ユーザ会場';
// 従事事業（記号, 従事事業No., 実施年度, 従事事業名）
List<List<String>> JIGYO_DEFS = new List<List<String>>{
    new List<String>{ 'JX1', '9820001', '2026', 'テスト名簿支部ユーザ事業A' },
    new List<String>{ 'JX2', '9820002', '2026', 'テスト名簿支部ユーザ事業B' }
};
// 自支部の会員（MX1）
String KAIIN_NO = '8982001';
String KAIIN_LAST = '名簿';
String KAIIN_FIRST = '自支部';
// juj_meibo_insert.apex のデータ（参照のみ）
String OTHER_KAIIN_NO = '8981002'; // M2（支部 982）
String OTHER_SIBU_NAME = 'テスト名簿西支部Acc'; // SB2
String SODANIN_NO = '9981001'; // S1

// ---------- 所有者の確認 ----------
if (OWNER_ID != null && [SELECT COUNT() FROM User WHERE Id = :OWNER_ID AND IsActive = true] == 0) {
    throw new IllegalArgumentException('OWNER_ID（' + OWNER_ID + '）は有効なユーザーではありません。');
}

// ---------- 支部の確認 ----------
Account sibu = [
    SELECT Id, Name, Jims_Sibu_Code__c, Jims_Sibu_Name__c, Jims_sibu_kubun__c, Jims_Shozoku_Zerisikai__c
    FROM Account WHERE Id = :SIBU_ACCOUNT_ID
];
if (sibu.Jims_sibu_kubun__c != '2') {
    throw new IllegalArgumentException('支部区分が 2（支部）ではありません：' + sibu.Name + '（' + sibu.Jims_sibu_kubun__c + '）');
}
if (sibu.Jims_Shozoku_Zerisikai__c != ZEIRISIKAI_ID) {
    throw new IllegalArgumentException('支部の所属税理士会が近畿税理士会ではありません：' + sibu.Name + '（' + sibu.Jims_Shozoku_Zerisikai__c + '）');
}
if (String.isBlank(sibu.Jims_Sibu_Code__c)) {
    throw new IllegalArgumentException('支部コードが空です：' + sibu.Name);
}

// ---------- juj_meibo_insert.apex のデータ ----------
List<Contact> others = [
    SELECT Id FROM Contact WHERE Kaii_Toroku_No__c = :OTHER_KAIIN_NO AND LastName = '名簿' AND FirstName = '二郎' AND Account.Name = :OTHER_SIBU_NAME
];
List<Soudanin_Master__c> sodanins = [SELECT Id FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c = :SODANIN_NO AND SouM_Sodanin_Name__c = '名簿 花子'];
if (others.size() != 1 || sodanins.size() != 1) {
    throw new IllegalArgumentException('会員 M2（8981002）または相談員 S1（9981001）がありません。先に juj_meibo_insert.apex を実行してください。');
}

// ---------- 既存データの確認 ----------
List<String> existing = new List<String>();
for (Juji_Basyo_Master__c r : [SELECT JujM_Juji_Basyo_No__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = :BASYO_NO]) {
    existing.add('従事場所 ' + r.JujM_Juji_Basyo_No__c);
}
for (List<String> d : JIGYO_DEFS) {
    for (Juji_Jigyo__c r : [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :d[1] AND Juji_Jisi_Nendo__c = :d[2]]) {
        existing.add('従事事業 ' + d[1] + '/' + d[2]);
    }
}
for (Contact r : [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c = :KAIIN_NO]) {
    existing.add('会員 ' + KAIIN_NO);
}
if (!existing.isEmpty()) {
    throw new IllegalArgumentException('キーが一致するデータが既にあります：' + String.join(existing, '、')
        + '。テストデータの場合は juj_meibo_sibu_delete.apex で削除してから実行してください。');
}

Database.DMLOptions allowDup = new Database.DMLOptions();
allowDup.DuplicateRuleHeader.allowSave = true;
allowDup.OptAllOrNone = true;

// ---------- 従事場所マスタ（支部コードは支部と同じ：入力規則）----------
Juji_Basyo_Master__c basyo = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = BASYO_NO, JujM_Juji_Basyo_Name__c = BASYO_NAME,
    JujM_Sibu_Code__c = sibu.Jims_Sibu_Code__c, JujM_Zeirishikai__c = ZEIRISIKAI_ID);
setOwners(new List<SObject>{ basyo }, OWNER_ID);
insert basyo;

// ---------- 従事事業 ----------
Map<String, Juji_Jigyo__c> jigyo = new Map<String, Juji_Jigyo__c>();
for (List<String> d : JIGYO_DEFS) {
    Juji_Jigyo__c j = new Juji_Jigyo__c(
        Juji_Juji_Jigyo_No__c = d[1],
        Juji_Jisi_Nendo__c = d[2],
        Juji_Juji_Jigyo_Name__c = d[3],
        Juji_Jimusyo_Hojin__c = sibu.Id,
        Juji_Juji_Basyo_Master__c = basyo.Id,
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
        j.put(field, true);
    }
    jigyo.put(d[0], j);
}
setOwners(jigyo.values(), OWNER_ID);
insert jigyo.values();

// ---------- 自支部の会員 MX1 ----------
Contact mx1 = new Contact(Kaii_Toroku_No__c = KAIIN_NO, LastName = KAIIN_LAST, FirstName = KAIIN_FIRST, AccountId = sibu.Id, Kaii_Sibu__c = sibu.Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'メイボ', Kaii_Kaiin_Name_Furigana_Mei__c = 'ジシブ',
    Kaii_Jimusyo_Yubin_No__c = '530-0001', Kaii_Jimusyo_Syozaiti__c = '大阪府大阪市名簿自支部1-1', Kaii_Jimusyo_Name__c = '名簿自支部税理士事務所',
    Kaii_Jimusyo_Tel_No__c = '06-1000-0001');
// 会員は所有者を設定しない（外部ユーザーが関連付いた実際の支部に所属するため、所有者を変更できない）
Database.insert(new List<Contact>{ mx1 }, allowDup);

// ---------- 応募 ----------
// OX1：JX1 ← MX1（自支部の会員）
// OX2：JX1 ← M2（他支部 982 の会員。`52` Q-30）
// OX3：JX1 ← S1（相談員）
// OX4：JX2 ← M2
Juji_Jigyo_Oubo__c ox1 = newOubo(jigyo.get('JX1').Id, mx1.Id, null, 1);
Juji_Jigyo_Oubo__c ox2 = newOubo(jigyo.get('JX1').Id, others[0].Id, null, 2);
Juji_Jigyo_Oubo__c ox3 = newOubo(jigyo.get('JX1').Id, null, sodanins[0].Id, 3);
Juji_Jigyo_Oubo__c ox4 = newOubo(jigyo.get('JX2').Id, others[0].Id, null, 1);
List<Juji_Jigyo_Oubo__c> oubos = new List<Juji_Jigyo_Oubo__c>{ ox1, ox2, ox3, ox4 };
setOwners(oubos, OWNER_ID);
insert oubos;

// ---------- 応募明細（OX3 はなし）----------
List<Juji_Jigyo_Oubo_Meisai__c> meisais = new List<Juji_Jigyo_Oubo_Meisai__c>{
    newMeisai(ox1, Date.newInstance(2026, 11, 3)),
    newMeisai(ox2, Date.newInstance(2026, 11, 10)),
    newMeisai(ox2, Date.newInstance(2026, 11, 3)),
    newMeisai(ox4, Date.newInstance(2026, 11, 17))
};
setOwners(meisais, OWNER_ID);
insert meisais;

System.debug(LoggingLevel.ERROR, '登録完了：支部 ' + sibu.Name + '（支部コード ' + sibu.Jims_Sibu_Code__c + '、支部名 ' + sibu.Jims_Sibu_Name__c
    + '）、従事場所 1、従事事業 2、会員 1、応募 4、応募明細 4。所有者：' + (OWNER_ID == null ? '実行ユーザー' : String.valueOf(OWNER_ID)));

// ==================== ヘルパー ====================
Juji_Jigyo_Oubo__c newOubo(Id jigyoId, Id kaiinId, Id sodaninId, Integer uketukeNo) {
    Juji_Jigyo_Oubo__c o = new Juji_Jigyo_Oubo__c(
        Oubo_Juji_Jigyo__c = jigyoId,
        Oubo_Kaiin__c = kaiinId,
        Oubo_Soudanin_Master__c = sodaninId,
        Oubo_Uketuke_No__c = uketukeNo,
        Oubo_Kibo_Juji_Nisu__c = 1,
        Oubo_Juji_Keiken__c = '1'
    );
    for (String day : new List<String>{ 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }) {
        o.put('Oubo_Juji_Kano_Yobi_Flag_' + day + '__c', day == 'Tue' ? '1' : '0');
    }
    return o;
}

Juji_Jigyo_Oubo_Meisai__c newMeisai(Juji_Jigyo_Oubo__c oubo, Date d) {
    return new Juji_Jigyo_Oubo_Meisai__c(
        Oubo_Meisa_Juji_Jigyo_Oubo__c = oubo.Id,
        Oubo_Meisa_Juji_Jigyo__c = oubo.Oubo_Juji_Jigyo__c,
        Oubo_Meisa_Juji_Kano_Nengapi__c = d,
        Oubo_Meisai_Kaisi_Jikoku__c = Time.newInstance(10, 0, 0, 0),
        Oubo_Meisai_Syuryo_Jikoku__c = Time.newInstance(11, 0, 0, 0)
    );
}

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
