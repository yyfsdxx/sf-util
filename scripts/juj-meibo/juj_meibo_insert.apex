// =====================================================================
// 応募者名簿CSV出力 単体テスト用データ 登録スクリプト
// 内容：luz `53-2 単体テスト データ・期待結果` 1〜7 章
//       支部 3、従事場所マスタ 4、従事事業 9、会員 5、相談員 2、応募 13、応募明細 13
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_insert.apex --target-org <alias>
// ※ キーが一致するデータが既にある場合はエラーで中断する（作り直す場合は juj_meibo_delete.apex を実行してから再実行する）
// ※ エラーの場合はすべて取り消される（エラーメッセージに対象の項目・入力規則が表示される）
// =====================================================================

// ---------- テストデータのキー（固定値。delete・vol・vol_delete と同じ値にすること）----------
// ※ 前方一致（LIKE）は使わず、以下の値に完全一致するデータだけを登録・削除する
List<String> SIBU_CODES = new List<String>{ '981', '982', '983' };
List<String> SIBU_ACCOUNT_NAMES = new List<String>{ 'テスト名簿東支部Acc', 'テスト名簿西支部Acc', 'テスト名簿南支部Acc' };
List<String> SIBU_NAMES = new List<String>{ 'テスト名簿東支部', 'テスト名簿西支部', 'テスト名簿南支部' }; // Name と変えて CSV の支部名の取得元を確認する
List<String> BASYO_NOS = new List<String>{ '9810000001', '9810000002', '9810000003', '98101' }; // BS1〜BS4
List<String> BASYO_NAMES = new List<String>{ 'テスト名簿会場東', 'テスト名簿会場西', 'テスト名簿会場南', 'テスト名簿会場（短番号）' };
List<Integer> BASYO_SIBU = new List<Integer>{ 0, 1, 2, 0 }; // 従事場所の支部（SIBU_CODES の添字）
List<String> KAIIN_NOS = new List<String>{ '8981001', '8981002', '8981003', '8981004', '8981005' }; // M1〜M5
List<String> SODANIN_NOS = new List<String>{ '9981001', '9981002' }; // S1・S2
// 従事事業（記号, 従事事業No., 実施年度, 従事事業名, 支部の添字, 従事場所の添字）
List<List<String>> JIGYO_DEFS = new List<List<String>>{
    new List<String>{ 'J1', '9810001', '2026', 'テスト名簿事業A', '0', '0' },
    new List<String>{ 'J2', '9810002', '2026', 'テスト名簿事業B', '0', '0' },
    new List<String>{ 'J3', '9810003', '2026', 'テスト名簿事業C', '1', '1' },
    new List<String>{ 'J4', '9810004', '2026', 'テスト名簿事業D', '2', '2' },
    new List<String>{ 'J5', '9810001', '2025', 'テスト名簿事業A2025', '0', '0' },
    new List<String>{ 'J6', '9810001', '2027', 'テスト名簿事業A2027', '0', '0' },
    new List<String>{ 'J7', '98199', '2026', 'テスト名簿事業E短番号', '0', '3' },
    new List<String>{ 'J8', '9810008', '2026', 'テスト名簿事業F応募なし', '0', '0' },
    new List<String>{ 'J9', '9810002', '2026', 'テスト名簿事業B短場所', '0', '3' }
};
// 桁数が短い番号（BS4・J7・J9）を登録する場合は true。入力規則で登録できない場合は false（応募 OB8・OB13 とその明細も登録しない）
Boolean USE_SHORT_NO = true;
// 税理士会（支部の所属税理士会・従事場所マスタの税理士会。入力規則で同じにする）：dev1 の近畿税理士会。org が異なる場合は変更する
Id ZEIRISIKAI_ID = '001BE00000UrghOYAR';
// 登録するレコードの所有者（User Id）。null の場合は実行ユーザー。共有が所有者で決まる場合に、テストするユーザーを指定する
// 所有者項目がないオブジェクト（主従関係の子）には設定しない
Id OWNER_ID = null;

// ---------- 所有者の確認 ----------
if (OWNER_ID != null && [SELECT COUNT() FROM User WHERE Id = :OWNER_ID AND IsActive = true] == 0) {
    throw new IllegalArgumentException('OWNER_ID（' + OWNER_ID + '）は有効なユーザーではありません。');
}

// ---------- 既存データの確認（キーが一致するデータがある場合は登録しない）----------
Set<String> jigyoNos = new Set<String>();
Set<String> nendos = new Set<String>();
Set<String> jigyoKeys = new Set<String>();
for (List<String> d : JIGYO_DEFS) {
    jigyoNos.add(d[1]);
    nendos.add(d[2]);
    jigyoKeys.add(d[1] + '/' + d[2]);
}
List<String> existing = new List<String>();
for (Juji_Jigyo__c r : [
    SELECT Juji_Juji_Jigyo_No__c, Juji_Jisi_Nendo__c, Juji_Juji_Jigyo_Name__c FROM Juji_Jigyo__c
    WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c IN :nendos
]) {
    if (jigyoKeys.contains(r.Juji_Juji_Jigyo_No__c + '/' + r.Juji_Jisi_Nendo__c)) {
        existing.add('従事事業 ' + r.Juji_Juji_Jigyo_No__c + '/' + r.Juji_Jisi_Nendo__c + '（' + r.Juji_Juji_Jigyo_Name__c + '）');
    }
}
for (Contact r : [SELECT Kaii_Toroku_No__c, Name FROM Contact WHERE Kaii_Toroku_No__c IN :KAIIN_NOS]) {
    existing.add('会員 ' + r.Kaii_Toroku_No__c + '（' + r.Name + '）');
}
for (Soudanin_Master__c r : [SELECT SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :SODANIN_NOS]) {
    existing.add('相談員 ' + r.SouM_Sodanin_No__c + '（' + r.SouM_Sodanin_Name__c + '）');
}
for (Juji_Basyo_Master__c r : [SELECT JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :BASYO_NOS]) {
    existing.add('従事場所 ' + r.JujM_Juji_Basyo_No__c + '（' + r.JujM_Juji_Basyo_Name__c + '）');
}
for (Account r : [SELECT Name FROM Account WHERE Name IN :SIBU_ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :SIBU_CODES]) {
    existing.add('支部 ' + r.Name);
}
if (!existing.isEmpty()) {
    throw new IllegalArgumentException('キーが一致するデータが既にあります：' + String.join(existing, '、')
        + '。テストデータの場合は juj_meibo_delete.apex で削除してから実行してください。他のデータと重複している場合は各スクリプトのキーを変更してください。');
}

Database.DMLOptions allowDup = new Database.DMLOptions();
allowDup.DuplicateRuleHeader.allowSave = true; // 重複ルールの警告を無視して登録する
allowDup.OptAllOrNone = true;

// ---------- 1. 支部（Account。支部区分＝2:支部）----------
List<Account> sibus = new List<Account>();
for (Integer i = 0; i < SIBU_CODES.size(); i++) {
    sibus.add(new Account(Name = SIBU_ACCOUNT_NAMES[i], Jims_Sibu_Code__c = SIBU_CODES[i], Jims_Sibu_Name__c = SIBU_NAMES[i],
        Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = ZEIRISIKAI_ID));
}
setOwners(sibus, OWNER_ID);
insert sibus;

// ---------- 2. 従事場所マスタ（支部コードは従事事業の支部と同じにする：入力規則）----------
List<Juji_Basyo_Master__c> basyos = new List<Juji_Basyo_Master__c>();
for (Integer i = 0; i < BASYO_NOS.size(); i++) {
    if (i == 3 && !USE_SHORT_NO) {
        basyos.add(null);
        continue;
    }
    basyos.add(new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = BASYO_NOS[i], JujM_Juji_Basyo_Name__c = BASYO_NAMES[i],
        JujM_Sibu_Code__c = SIBU_CODES[BASYO_SIBU[i]], JujM_Zeirishikai__c = ZEIRISIKAI_ID));
}
List<Juji_Basyo_Master__c> basyoInserts = new List<Juji_Basyo_Master__c>();
for (Juji_Basyo_Master__c b : basyos) {
    if (b != null) basyoInserts.add(b);
}
setOwners(basyoInserts, OWNER_ID);
insert basyoInserts;

// ---------- 3. 従事事業 ----------
// 入力規則を満たす値（応募画面の juj_testdata_insert.apex と同じ）。選択リストは API 参照名（コード）
List<String> SKILL_TARGET_FIELDS = new List<String>{
    'Juji_Skill_Syotoku_Zei__c', 'Juji_Skill_Hojin_Zei__c', 'Juji_Skill_Sisan_Zei__c', 'Juji_Skill_Syohi_Zei__c',
    'Juji_Skill_Kaisyaho__c', 'Juji_Skill_Zaimu_Kaikei__c', 'Juji_Skill_Joto_Sanrin__c', 'Juji_Skill_Zoyo_Zei__c'
};
Map<String, Juji_Jigyo__c> jigyo = new Map<String, Juji_Jigyo__c>();
for (List<String> d : JIGYO_DEFS) {
    Integer basyoIdx = Integer.valueOf(d[5]);
    if (basyos[basyoIdx] == null) {
        continue; // USE_SHORT_NO = false の場合は J7・J9 を登録しない
    }
    Juji_Jigyo__c j = new Juji_Jigyo__c(
        Juji_Juji_Jigyo_No__c = d[1],
        Juji_Jisi_Nendo__c = d[2],
        Juji_Juji_Jigyo_Name__c = d[3],
        Juji_Jimusyo_Hojin__c = sibus[Integer.valueOf(d[4])].Id,
        Juji_Juji_Basyo_Master__c = basyos[basyoIdx].Id,
        Juji_Syakin_Siharai_Hoho__c = '0', // 謝金無
        Juji_Kotuhi_Siharai_Hoho__c = '0', // 交通費無
        Juji_Internet_Bosyu_Kubun__c = '1', // 募集する
        Juji_Internet_Bosyu_Kikan_From__c = Date.newInstance(2026, 10, 1),
        Juji_Internet_Bosyu_Kikan_To__c = Date.newInstance(2026, 12, 31),
        Juji_Internet_Bosyu_Taisyo__c = '0', // 限定無し
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = '0', // 省略可
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = '0',
        Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '1', // 許可
        Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '1'
    );
    for (String field : SKILL_TARGET_FIELDS) {
        j.put(field, true); // 対象税目＝8 科目すべて
    }
    jigyo.put(d[0], j);
}
setOwners(jigyo.values(), OWNER_ID);
insert jigyo.values();

// ---------- 4. 会員（Contact。個人会員）----------
// AccountId は所属支部と同じ Account（M5 は支部(参照)なしのため SB1）
Contact m1 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[0], LastName = '名簿', FirstName = '一郎', AccountId = sibus[0].Id, Kaii_Sibu__c = sibus[0].Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'メイボ', Kaii_Kaiin_Name_Furigana_Mei__c = 'イチロウ',
    Kaii_Jimusyo_Yubin_No__c = '100-0001', Kaii_Jimusyo_Syozaiti__c = '東京都千代田区名簿1-1-1', Kaii_Jimusyo_Name__c = '名簿一郎税理士事務所',
    Kaii_Jimusyo_Tel_No__c = '03-1000-0001', Kaii_Jimusyo_Fax_No__c = '03-1000-1001', Kaii_Zeirisi_Kubun__c = pl(Contact.Kaii_Zeirisi_Kubun__c, '開業税理士（ハ）'));
// 法人社員・他支部（会員の支部 982。事業の支部と異なる）
Contact m2 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[1], LastName = '名簿', FirstName = '二郎', AccountId = sibus[1].Id, Kaii_Sibu__c = sibus[1].Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'メイボ', Kaii_Kaiin_Name_Furigana_Mei__c = 'ジロウ',
    Kaii_Jimusyo_Yubin_No__c = '600-0002', Kaii_Jimusyo_Syozaiti__c = '京都府京都市名簿2-2-2', Kaii_Jimusyo_Name__c = '税理士法人テスト名簿',
    Kaii_Jimusyo_Tel_No__c = '075-200-0002', Kaii_Jimusyo_Fax_No__c = '075-200-1002', Kaii_Zeirisi_Kubun__c = pl(Contact.Kaii_Zeirisi_Kubun__c, '本店社員（イ）'),
    Kaii_Hojin_No__c = '981001', Kaii_Hojin_No_Edaban__c = '001');
// 退会者（退会理由（数式）は退会理由コードから計算される想定。値はレコード詳細で確認する）
Contact m3 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[2], LastName = '名簿', FirstName = '三郎', AccountId = sibus[0].Id, Kaii_Sibu__c = sibus[0].Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'メイボ', Kaii_Kaiin_Name_Furigana_Mei__c = 'サブロウ',
    Kaii_Jimusyo_Yubin_No__c = '100-0003', Kaii_Jimusyo_Syozaiti__c = '東京都千代田区名簿3-3-3', Kaii_Jimusyo_Name__c = '名簿三郎税理士事務所',
    Kaii_Jimusyo_Tel_No__c = '03-3000-0003', Kaii_Jimusyo_Fax_No__c = '03-3000-1003', Kaii_Zeirisi_Kubun__c = pl(Contact.Kaii_Zeirisi_Kubun__c, '開業税理士（ハ）'),
    Kaii_Taikai_Nengapi__c = Date.newInstance(2026, 11, 30), Kaii_Taikai_Riyu_Code__c = pl(Contact.Kaii_Taikai_Riyu_Code__c, '1'));
// 所属税理士（親税理士あり）。事務所名にカンマ・引用符。FAX なし
Contact m4 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[3], LastName = '名簿', FirstName = '四郎', AccountId = sibus[0].Id, Kaii_Sibu__c = sibus[0].Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'メイボ', Kaii_Kaiin_Name_Furigana_Mei__c = 'シロウ',
    Kaii_Jimusyo_Yubin_No__c = '100-0004', Kaii_Jimusyo_Syozaiti__c = '東京都千代田区名簿4-4-4', Kaii_Jimusyo_Name__c = '名簿,"四郎"事務所',
    Kaii_Jimusyo_Tel_No__c = '03-4000-0004', Kaii_Zeirisi_Kubun__c = pl(Contact.Kaii_Zeirisi_Kubun__c, '所属開業（ロ）'), Kaii_Oya_Zeirisi_Toroku_No__c = KAIIN_NOS[0]);
// 名なし・支部(参照)なし・その他空
Contact m5 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[4], LastName = '名簿五郎', AccountId = sibus[0].Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'メイボゴロウ');
List<Contact> newMembers = new List<Contact>{ m1, m2, m3, m4, m5 };
setOwners(newMembers, OWNER_ID);
Database.insert(newMembers, allowDup);

// ---------- 5. 相談員マスタ ----------
Soudanin_Master__c s1 = new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NOS[0], SouM_Sodanin_Name__c = '名簿 花子',
    SouM_Sodanin_Name_Furigana__c = 'メイボ ハナコ', SouM_Jimusyo_Yubin_No__c = '141-0001', SouM_Jimusyo_Jusyo__c = '京都府京都市相談1-1',
    SouM_Jimusyo_Tel_No__c = '075-300-0011', SouM_Jimusyo_Fax_No__c = '075-300-1011', SouM_Kojin_Hojin_Kubun__c = pl(Soudanin_Master__c.SouM_Kojin_Hojin_Kubun__c, '個人'));
Soudanin_Master__c s2 = new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NOS[1], SouM_Sodanin_Name__c = '名簿法人相談',
    SouM_Sodanin_Name_Furigana__c = 'メイボホウジンソウダン', SouM_Jimusyo_Yubin_No__c = '100-0001', SouM_Jimusyo_Jusyo__c = '京都府京都市相談2-2',
    SouM_Jimusyo_Tel_No__c = '075-300-0012', SouM_Kojin_Hojin_Kubun__c = pl(Soudanin_Master__c.SouM_Kojin_Hojin_Kubun__c, '法人'));
List<Soudanin_Master__c> newSodanins = new List<Soudanin_Master__c>{ s1, s2 };
setOwners(newSodanins, OWNER_ID);
Database.insert(newSodanins, allowDup);

// ---------- 6. 従事事業応募 ----------
// 登録順（Id の順）：J1 は OB1（M3）→ OB3（S1）→ OB4（M5）→ OB2（M1）→ OB5（S2）。登録番号の順と変えて並べ替えを確認する
Juji_Jigyo_Oubo__c ob1 = newOubo(jigyo.get('J1').Id, m3.Id, null, 1, 'Mon,Wed', 3, '1');
setSkills(ob1, new List<String>{ '5', '4', '3', '2', '1', '5', '4', '3' });
ob1.Oubo_Renrakusaki_Kotei_No__c = '03-5000-0001';
ob1.Oubo_Renrakusaki_Tel_No__c = '090-5000-0001';
ob1.Oubo_Renrakusaki_Fax_No__c = '03-5000-1001';
ob1.Oubo_Renrakusaki_Mail__c = 'meibo1@example.com';
ob1.Oubo_Biko__c = '備考三郎';
Juji_Jigyo_Oubo__c ob3 = newOubo(jigyo.get('J1').Id, null, s1.Id, 3, '', 1, '1'); // すべて不可
ob3.Oubo_Renrakusaki_Mail__c = 'soudan1@example.com';
Juji_Jigyo_Oubo__c ob4 = newOubo(jigyo.get('J1').Id, m5.Id, null, 0, null, null, null); // 未採番・曜日フラグ未設定
Juji_Jigyo_Oubo__c ob2 = newOubo(jigyo.get('J1').Id, m1.Id, null, 2, 'Sun,Mon,Tue,Wed,Thu,Fri,Sat', 10, '2');
setSkills(ob2, new List<String>{ '3', '3', '3', '3', '3', '3', '3', '3' });
ob2.Oubo_Renrakusaki_Kotei_No__c = '03-5000-0002';
ob2.Oubo_Biko__c = 'カンマ,と"引用符"を含む備考';
Juji_Jigyo_Oubo__c ob5 = newOubo(jigyo.get('J1').Id, null, s2.Id, 4, 'Sun,Sat', 2, '2');
setSkills(ob5, new List<String>{ '1', null, null, null, null, null, null, null });
Juji_Jigyo_Oubo__c ob6 = newOubo(jigyo.get('J2').Id, m1.Id, null, 1, 'Tue', null, '1');
Juji_Jigyo_Oubo__c ob7 = newOubo(jigyo.get('J2').Id, m2.Id, null, 2, 'Fri', 5, '1');
setSkills(ob7, new List<String>{ '2', '2', '2', '2', '2', '2', '2', '2' });
Juji_Jigyo_Oubo__c ob9 = newOubo(jigyo.get('J3').Id, m2.Id, null, 1, 'Thu', null, '1');
Juji_Jigyo_Oubo__c ob10 = newOubo(jigyo.get('J4').Id, m1.Id, null, 1, 'Sat', null, '1');
Juji_Jigyo_Oubo__c ob11 = newOubo(jigyo.get('J5').Id, m1.Id, null, 1, 'Mon', null, '1');
Juji_Jigyo_Oubo__c ob12 = newOubo(jigyo.get('J6').Id, m1.Id, null, 1, 'Mon', null, '1');
List<Juji_Jigyo_Oubo__c> oubos = new List<Juji_Jigyo_Oubo__c>{ ob1, ob3, ob4, ob2, ob5, ob6, ob7 };
Juji_Jigyo_Oubo__c ob8;
Juji_Jigyo_Oubo__c ob13;
if (USE_SHORT_NO) {
    ob8 = newOubo(jigyo.get('J9').Id, m1.Id, null, 1, 'Mon', null, '1');
    oubos.add(ob8);
}
oubos.addAll(new List<Juji_Jigyo_Oubo__c>{ ob9, ob10, ob11, ob12 });
if (USE_SHORT_NO) {
    ob13 = newOubo(jigyo.get('J7').Id, m4.Id, null, 1, 'Wed', null, '1');
    oubos.add(ob13);
}
setOwners(oubos, OWNER_ID);
insert oubos;

// ---------- 7. 従事事業応募明細（1 件＝1 時間帯）----------
// OB1 は日付の逆順に登録し、並べ替えを確認する。11/03 は 2 時間帯（1 日 1 行の確認）
List<Juji_Jigyo_Oubo_Meisai__c> meisais = new List<Juji_Jigyo_Oubo_Meisai__c>{
    newMeisai(ob1, '2026-11-10', '10:00', '11:00'), // OM1
    newMeisai(ob1, '2026-11-03', '13:00', '15:00'), // OM2
    newMeisai(ob1, '2026-11-03', '09:00', '12:00'), // OM3
    newMeisai(ob2, '2026-11-10', '10:00', '11:00'), // OM4
    newMeisai(ob3, '2026-11-03', '09:00', '12:00'), // OM5
    newMeisai(ob6, '2026-12-01', '10:00', '11:00'), // OM6
    newMeisai(ob9, '2026-11-10', '10:00', '11:00'), // OM7
    newMeisai(ob10, '2026-11-10', '10:00', '11:00'), // OM8
    newMeisai(ob11, '2025-11-03', '10:00', '11:00'), // OM9
    newMeisai(ob12, '2027-11-03', '10:00', '11:00'), // OM10
    newMeisai(ob7, '2026-11-17', '10:00', '11:00'), // OM12
    newMeisai(ob7, '2026-11-16', '10:00', '11:00') // OM13（同じ応募で日付の逆順）
};
if (USE_SHORT_NO) {
    meisais.add(newMeisai(ob13, '2026-11-03', '10:00', '11:00')); // OM11
}
setOwners(meisais, OWNER_ID);
insert meisais;

System.debug(LoggingLevel.ERROR, '所有者：' + (OWNER_ID == null ? '実行ユーザー' : String.valueOf(OWNER_ID)));
System.debug(LoggingLevel.ERROR, '登録完了：支部 ' + sibus.size() + '、従事場所マスタ ' + basyoInserts.size() + '、従事事業 ' + jigyo.size()
    + '、会員 5、相談員 2、応募 ' + oubos.size() + '、応募明細 ' + meisais.size()
    + '。M3 の退会理由（数式）：' + [SELECT Kaii_Taikai_Riyu__c FROM Contact WHERE Id = :m3.Id].Kaii_Taikai_Riyu__c
    + '。税理士区分（CSV に出る API 値）：M1＝' + m1.Kaii_Zeirisi_Kubun__c + '、M2＝' + m2.Kaii_Zeirisi_Kubun__c
    + '、M3＝' + m3.Kaii_Zeirisi_Kubun__c + '、M4＝' + m4.Kaii_Zeirisi_Kubun__c
    + '。個人法人区分：S1＝' + s1.SouM_Kojin_Hojin_Kubun__c + '、S2＝' + s2.SouM_Kojin_Hojin_Kubun__c);

// ==================== ヘルパー ====================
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

// 選択リストの API 値を返す。value が API 値ならそのまま、表示ラベルなら対応する API 値（org の定義から取得する）。
// ラベルの比較は括弧の全角・半角と空白の違いを無視する。見つからない場合は選択できる値の一覧を出して中断する
String pl(Schema.SObjectField field, String value) {
    Schema.DescribeFieldResult d = field.getDescribe();
    if (d.getType() != Schema.DisplayType.PICKLIST && d.getType() != Schema.DisplayType.MULTIPICKLIST) {
        return value; // 選択リストでない項目はそのまま
    }
    List<Schema.PicklistEntry> entries = d.getPicklistValues();
    for (Schema.PicklistEntry e : entries) {
        if (e.isActive() && e.getValue() == value) return e.getValue();
    }
    for (Schema.PicklistEntry e : entries) {
        if (e.isActive() && e.getLabel() == value) return e.getValue();
    }
    for (Schema.PicklistEntry e : entries) {
        if (e.isActive() && normLabel(e.getLabel()) == normLabel(value)) return e.getValue();
    }
    List<String> options = new List<String>();
    for (Schema.PicklistEntry e : entries) {
        if (e.isActive()) options.add(e.getValue() + '＝' + e.getLabel());
    }
    throw new IllegalArgumentException(field + ' に「' + value + '」がありません。選択できる値（API＝ラベル）：' + String.join(options, '、'));
}

String normLabel(String s) {
    return s == null ? '' : s.replace('（', '(').replace('）', ')').replace('　', '').replace(' ', '');
}

// 'HH:mm' → Time
Time toTime(String hhmm) {
    List<String> parts = hhmm.split(':');
    return Time.newInstance(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]), 0, 0);
}

// 従事事業応募。yobi は「可」（API 1）の曜日（Sun,Mon,… をカンマ区切り）、それ以外の曜日は「不可」（API 0）。
// yobi が null の場合は曜日フラグを設定しない。keiken は従事経験（1＝有、2＝無、null＝未設定）
Juji_Jigyo_Oubo__c newOubo(Id jigyoId, Id kaiinId, Id sodaninId, Integer uketukeNo, String yobi, Integer kibo, String keiken) {
    Juji_Jigyo_Oubo__c o = new Juji_Jigyo_Oubo__c(
        Oubo_Juji_Jigyo__c = jigyoId,
        Oubo_Kaiin__c = kaiinId,
        Oubo_Soudanin_Master__c = sodaninId,
        Oubo_Uketuke_No__c = uketukeNo,
        Oubo_Kibo_Juji_Nisu__c = kibo,
        Oubo_Juji_Keiken__c = keiken
    );
    if (yobi != null) {
        Set<String> kano = new Set<String>(String.isBlank(yobi) ? new List<String>() : yobi.split(','));
        for (String day : new List<String>{ 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }) {
            o.put('Oubo_Juji_Kano_Yobi_Flag_' + day + '__c', kano.contains(day) ? '1' : '0');
        }
    }
    return o;
}

// スキル（所得税・法人税・資産税・消費税・会社法・財務会計・譲渡山林・贈与税 の順。null は未設定）
void setSkills(Juji_Jigyo_Oubo__c o, List<String> values) {
    List<String> fields = new List<String>{
        'Oubo_Skill_Syotoku_Zei__c', 'Oubo_Skill_Hojin_Zei__c', 'Oubo_Skill_Sisan_Zei__c', 'Oubo_Skill_Syohi_Zei__c',
        'Oubo_Skill_Kaisyaho__c', 'Oubo_Skill_Zaimu_Kaikei__c', 'Oubo_Skill_Joto_Sanrin__c', 'Oubo_Skill_Zoyo_Zei__c'
    };
    for (Integer i = 0; i < fields.size(); i++) {
        o.put(fields[i], values[i]);
    }
}

// 従事事業応募明細（従事事業は応募と同じ）
Juji_Jigyo_Oubo_Meisai__c newMeisai(Juji_Jigyo_Oubo__c oubo, String kanoDate, String startTime, String endTime) {
    return new Juji_Jigyo_Oubo_Meisai__c(
        Oubo_Meisa_Juji_Jigyo_Oubo__c = oubo.Id,
        Oubo_Meisa_Juji_Jigyo__c = oubo.Oubo_Juji_Jigyo__c,
        Oubo_Meisa_Juji_Kano_Nengapi__c = Date.valueOf(kanoDate),
        Oubo_Meisai_Kaisi_Jikoku__c = toTime(startTime),
        Oubo_Meisai_Syuryo_Jikoku__c = toTime(endTime)
    );
}
