// =====================================================================
// 従事事業CSV登録 結合テスト（e2e）用の既存データ 登録スクリプト
// 実行：sf apex run --file scripts/juj-csv/apex/e2e/juj_csv_e2e_insert.apex --target-org <alias>
// CSV：scripts/juj-csv/tools/make_e2e.py（scripts/juj-csv/data/e2e_ok・e2e_ng、期待結果は data/expected_e2e.md）
// 削除：juj_csv_e2e_delete.apex（すべて）、juj_csv_e2e_delete_registered.apex（CSV で登録したデータのみ）
// ※ キーは下の範囲の値に完全一致するものだけを登録・削除する（前方一致・LIKE は使わない）
// ※ キーが一致するデータが既にある場合はエラーで中断する。エラーの場合はすべて取り消される
// ※ 所有者は下の OWNER_ID（空＝実行ユーザ）
// =====================================================================

// ---------- 所有者 ----------
// 登録するデータ（所有者のあるオブジェクト：事務所・法人・会員・各マスタ・従事事業・応募 等）の所有者のユーザ ID。空＝実行ユーザ
String OWNER_ID = '';

// ---------- 税理士会 ----------
// 支部の所属税理士会・従事場所マスタの税理士会（従事場所マスタのトリガで 税理士会＋支部コード の支部が必要。12/14）
// KAI_ID が空の場合は KAI_NAME（支部区分＝本会）の Account を使う。応募のテストデータと同じ会
String KAI_NAME = '近畿税理士会';
String KAI_ID = '';

// ---------- キーの範囲（make_e2e.py・delete 系と同じ）----------
String NENDO = '2026';
// 従事事業No.：9980001～9980099（9980001～9980005：本スクリプト、9980011～：CSV）
List<String> JIGYO_NOS = new List<String>();
for (Integer i = 9980001; i <= 9980099; i++) JIGYO_NOS.add(String.valueOf(i));
// 登録番号：会員 8810001～8810099、相談員 9881001～9881099（相談員は 9 で始まる 7 桁。12/01）
List<String> KAIIN_NOS = new List<String>();
List<String> SODANIN_NOS = new List<String>();
for (Integer i = 8810001; i <= 8810099; i++) KAIIN_NOS.add(String.valueOf(i));
for (Integer i = 9881001; i <= 9881099; i++) SODANIN_NOS.add(String.valueOf(i));
// 従事場所No.：C000000001～C000000009
List<String> BASYO_NOS = new List<String>();
for (Integer i = 1; i <= 9; i++) BASYO_NOS.add('C00000000' + i);
// 支部コード：971～973（973 は有効期間切れの支部：No.21 用。従事場所マスタのトリガのため支部は作る）
List<String> SIBU_CODES = new List<String>{ '971', '972', '973' };
// 法人番号：990001～990009、銀行コード：9901～9909
List<String> HOJIN_NOS = new List<String>();
List<String> GINKO_CODES = new List<String>();
for (Integer i = 1; i <= 9; i++) { HOJIN_NOS.add('99000' + i); GINKO_CODES.add('990' + i); }

// ---------- 既存データの確認 ----------
List<String> existing = new List<String>();
for (Juji_Jigyo__c r : [SELECT Juji_Juji_Jigyo_No__c FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO]) existing.add('従事事業 ' + r.Juji_Juji_Jigyo_No__c);
for (Contact r : [SELECT Kaii_Toroku_No__c FROM Contact WHERE Kaii_Toroku_No__c IN :KAIIN_NOS]) existing.add('会員 ' + r.Kaii_Toroku_No__c);
for (Soudanin_Master__c r : [SELECT SouM_Sodanin_No__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :SODANIN_NOS]) existing.add('相談員 ' + r.SouM_Sodanin_No__c);
for (Juji_Basyo_Master__c r : [SELECT JujM_Juji_Basyo_No__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :BASYO_NOS]) existing.add('従事場所 ' + r.JujM_Juji_Basyo_No__c);
// 事務所・法人は名前とコードで判定（支部コードは会ごとのため、他の会・他のテストデータに同じ支部コードがあるのは正常）
Set<String> TEST_ACCOUNT_NAMES = new Set<String>{ 'CSVテスト支部971', 'CSVテスト支部972', 'CSVテスト支部973', 'CSVテスト法人' };
for (Account r : [SELECT Name FROM Account WHERE Name IN :TEST_ACCOUNT_NAMES AND (Jims_Sibu_Code__c IN :SIBU_CODES OR Jims_Hojin_No__c IN :HOJIN_NOS)]) existing.add('事務所・法人 ' + r.Name);
for (Ginko_Master__c r : [SELECT GinM_Ginko_Code__c FROM Ginko_Master__c WHERE GinM_Ginko_Code__c IN :GINKO_CODES]) existing.add('銀行 ' + r.GinM_Ginko_Code__c);
// 同じ支部コード・法人番号の他のデータ（中断はしない）。システム管理者は全件参照できるため、No.21（支部の存在）・No.89（法人）・
// 登録の 事務所・法人 がそちらに当たることがある → 該当がある場合は 3 スクリプト・make_e2e.py のコードを変更する
for (Account r : [SELECT Name, Jims_Sibu_Code__c, Jims_Hojin_No__c FROM Account
                  WHERE (Jims_Sibu_Code__c IN :SIBU_CODES OR Jims_Hojin_No__c IN :HOJIN_NOS) AND Name NOT IN :TEST_ACCOUNT_NAMES]) {
    System.debug('#WARN# 同じコードの他の 事務所・法人：' + r.Name + '（支部コード ' + r.Jims_Sibu_Code__c + '・法人番号 ' + r.Jims_Hojin_No__c + '）');
}
if (!existing.isEmpty()) {
    throw new IllegalArgumentException('キーが一致するデータが既にあります：' + String.join(existing, '、')
        + '。テストデータの場合は juj_csv_e2e_delete.apex で削除してから実行してください。他のデータの場合は 3 スクリプト・make_e2e.py のキーの範囲を変更してください。');
}

Id kaiId;
if (String.isNotBlank(KAI_ID)) {
    kaiId = KAI_ID;
} else {
    List<Account> kais = [SELECT Id FROM Account WHERE Name = :KAI_NAME AND Jims_sibu_kubun__c = '0'];
    if (kais.size() != 1) {
        throw new IllegalArgumentException('税理士会（' + KAI_NAME + '、支部区分＝本会）が ' + kais.size() + ' 件です。KAI_ID を指定してください');
    }
    kaiId = kais[0].Id;
}

Time t0900 = Time.newInstance(9, 0, 0, 0);
Time t1200 = Time.newInstance(12, 0, 0, 0);
Time t1300 = Time.newInstance(13, 0, 0, 0);
Time t1700 = Time.newInstance(17, 0, 0, 0);

// ---------- 1. 事務所・法人（支部 971・972・973（有効期間切れ）、法人 990001-001）----------
Account sibu1 = new Account(Name = 'CSVテスト支部971', Jims_Sibu_Code__c = '971', Jims_Sibu_Name__c = 'CSVテスト支部A', Jims_sibu_kubun__c = '2',
    Jims_Shozoku_Zerisikai__c = kaiId);
Account sibu2 = new Account(Name = 'CSVテスト支部972', Jims_Sibu_Code__c = '972', Jims_Sibu_Name__c = 'CSVテスト支部B', Jims_sibu_kubun__c = '2',
    Jims_Shozoku_Zerisikai__c = kaiId);
// 973：有効期間切れ（No.21 の「有効な支部がない」用。従事場所マスタ C4 のトリガは有効期間を見ないため登録できる）
Account sibu3 = new Account(Name = 'CSVテスト支部973', Jims_Sibu_Code__c = '973', Jims_Sibu_Name__c = 'CSVテスト支部C（期間切れ）', Jims_sibu_kubun__c = '2',
    Jims_Shozoku_Zerisikai__c = kaiId, Jims_Yuko_Kikan_From__c = Date.newInstance(2020, 1, 1), Jims_Yuko_Kikan_To__c = Date.newInstance(2020, 12, 31));
// 法人：従事事業の会に絞って検索するため 所属税理士会 が必要（No.89。12/23）
Account hojin = new Account(Name = 'CSVテスト法人', Jims_Hojin_No__c = '990001', Jims_Hojin_No_Edaban__c = '001', Jims_Shozoku_Zerisikai__c = kaiId);
insert new List<Account>{ sibu1, sibu2, sibu3, hojin };

// ---------- 2. 従事場所マスタ ----------
// C1：支部 971・9:00～17:00、C2：支部 971・時間なし（No.40）、C3：支部 972（No.23）、C4：支部 973（期間切れ。No.21）。税理士会＝kaiId
Juji_Basyo_Master__c c1 = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = 'C000000001', JujM_Juji_Basyo_Name__c = 'CSVテスト会場1', JujM_Sibu_Code__c = '971', JujM_Kaisi_Jikan__c = '0900', JujM_Syuryo_Jikan__c = '1700', JujM_Zeirishikai__c = kaiId);
Juji_Basyo_Master__c c2 = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = 'C000000002', JujM_Juji_Basyo_Name__c = 'CSVテスト会場2（時間なし）', JujM_Sibu_Code__c = '971', JujM_Zeirishikai__c = kaiId);
Juji_Basyo_Master__c c3 = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = 'C000000003', JujM_Juji_Basyo_Name__c = 'CSVテスト会場3', JujM_Sibu_Code__c = '972', JujM_Kaisi_Jikan__c = '0900', JujM_Syuryo_Jikan__c = '1700', JujM_Zeirishikai__c = kaiId);
Juji_Basyo_Master__c c4 = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = 'C000000004', JujM_Juji_Basyo_Name__c = 'CSVテスト会場4', JujM_Sibu_Code__c = '973', JujM_Kaisi_Jikan__c = '0900', JujM_Syuryo_Jikan__c = '1700', JujM_Zeirishikai__c = kaiId);
insert new List<Juji_Basyo_Master__c>{ c1, c2, c3, c4 };

// ---------- 3. 会員 8810001～8810008、相談員 9881001（個人）・9881002（法人）----------
Map<String, Contact> kaiin = new Map<String, Contact>();
for (Integer i = 1; i <= 8; i++) {
    String no = '881000' + i;
    kaiin.put(no, new Contact(Kaii_Toroku_No__c = no, LastName = 'CSVテスト 会員' + i, AccountId = sibu1.Id, Kaii_Sibu__c = sibu1.Id));
}
Database.DMLOptions allowDup = new Database.DMLOptions();
allowDup.DuplicateRuleHeader.allowSave = true; // 重複ルールの警告を無視して登録する
allowDup.OptAllOrNone = true;
Database.insert(kaiin.values(), allowDup);
Database.insert(new List<Soudanin_Master__c>{
    new Soudanin_Master__c(SouM_Sodanin_No__c = '9881001', SouM_Sodanin_Name__c = 'CSVテスト 相談員個人', SouM_Kojin_Hojin_Kubun__c = '個人'),
    new Soudanin_Master__c(SouM_Sodanin_No__c = '9881002', SouM_Sodanin_Name__c = 'CSVテスト 相談員法人', SouM_Kojin_Hojin_Kubun__c = '法人')
}, allowDup);

// ---------- 4. 懲戒処分等履歴（8810005：業務停止 2026/01/01～2027/12/31。No.67）----------
insert new Tyokai_Syobun_Rireki__c(
    Chok_Kaiin__c = kaiin.get('8810005').Id, Chok_Toroku_No__c = '8810005', Chok_Tyokai_Kubun__c = '業務停止',
    Chok_Tyokai_Syobun_Nengapi_Kaisi__c = Date.newInstance(2026, 1, 1), Chok_Tyokai_Syobun_Nengapi_Syuryo__c = Date.newInstance(2027, 12, 31));

// ---------- 5. 銀行 9901・支店 991（No.90）----------
Ginko_Master__c ginko = new Ginko_Master__c(Name = 'CSVテスト銀行', GinM_Ginko_Code__c = '9901', GinM_Ginko_Name__c = 'CSVテスト銀行');
insert ginko;
insert new Ginko_Siten_Master__c(Name = 'CSVテスト支店', GiSM_Ginko_Code__c = '9901', GiSM_Siten_Code__c = '991', GiSM_Siten_Name__c = 'CSVテスト支店', GiSM_Ginko_Master__c = ginko.Id);

// ---------- 6. 従事事業 9980001～9980005（従事場所 C1・支部 971）----------
// 9980001：基本（明細・応募・割当・実績あり）、9980002：他の事業（同じ日の重複用）、9980003：一括割当中、
// 9980004：曜日・希望日数・スキル 必須、9980005：従事可能日 必須・スキル等 禁止
Map<String, Juji_Jigyo__c> jigyo = new Map<String, Juji_Jigyo__c>();
for (Integer i = 1; i <= 5; i++) {
    String no = '998000' + i;
    jigyo.put(no, new Juji_Jigyo__c(
        Juji_Juji_Jigyo_No__c = no, Juji_Jisi_Nendo__c = NENDO, Juji_Juji_Jigyo_Name__c = 'CSVテスト既存事業' + i,
        Juji_Jimusyo_Hojin__c = sibu1.Id, Juji_Juji_Basyo_Master__c = c1.Id,
        Juji_Syakin_Siharai_Hoho__c = '0', Juji_Kotuhi_Siharai_Hoho__c = '0',
        Juji_Internet_Bosyu_Kubun__c = '1', Juji_Internet_Bosyu_Taisyo__c = '0',
        Juji_Internet_Bosyu_Kikan_From__c = Date.newInstance(2026, 10, 1), Juji_Internet_Bosyu_Kikan_To__c = Date.newInstance(2026, 12, 31),
        Juji_Sakusei_Sibu_Code__c = '000', Juji_Sibu_User_Sosa__c = '1',
        // 応募時任意入力項目フラグ：許可（空は禁止として扱うため設定する。9980004・9980005 は下で変更）
        Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '1', Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '1', Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '1',
        // スキルの対象税目フラグ（「42」）：すべて対象（9980004 は 贈与税 を対象外にする）
        Juji_Skill_Syotoku_Zei__c = true, Juji_Skill_Hojin_Zei__c = true, Juji_Skill_Sisan_Zei__c = true, Juji_Skill_Syohi_Zei__c = true,
        Juji_Skill_Kaisyaho__c = true, Juji_Skill_Zaimu_Kaikei__c = true, Juji_Skill_Joto_Sanrin__c = true, Juji_Skill_Zoyo_Zei__c = true));
}
jigyo.get('9980003').Juji_Batch_Processing_Status__c = true;
Juji_Jigyo__c x4 = jigyo.get('9980004');
x4.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = '1';
x4.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c = '1';
x4.Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = '1';
x4.Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '0';
x4.Juji_Skill_Zoyo_Zei__c = false; // No.96 用
Juji_Jigyo__c x5 = jigyo.get('9980005');
x5.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c = '1';
x5.Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '0';
x5.Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '0';
x5.Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '0';
x5.Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '0';
insert jigyo.values();
Id x1Id = jigyo.get('9980001').Id;
Id x2Id = jigyo.get('9980002').Id;

// ---------- 7. 従事事業明細 ----------
String all1 = '[{"startTime":"09:00","endTime":"17:00","count":1}]';
String all5 = '[{"startTime":"09:00","endTime":"17:00","count":5}]';
String all10 = '[{"startTime":"09:00","endTime":"17:00","count":10}]';
insert new List<Juji_Jigyo_Meisai__c>{
    // 9980001：11/04 募集 1（割当 1 件で満員）、11/05 午前 1・午後 1、11/06・11/07 募集 10、11/08 募集 1（No.38）
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x1Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 4), Juji_Meisai_Bosyu_Ninzu__c = 1, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = all1),
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x1Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 5), Juji_Meisai_Bosyu_Ninzu__c = 2, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700,
        Juji_Meisai_JisshiJikantai_Meisai__c = '[{"startTime":"09:00","endTime":"12:00","count":1},{"startTime":"13:00","endTime":"17:00","count":1}]'),
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x1Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 6), Juji_Meisai_Bosyu_Ninzu__c = 10, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = all10),
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x1Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 7), Juji_Meisai_Bosyu_Ninzu__c = 10, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = all10),
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x1Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 8), Juji_Meisai_Bosyu_Ninzu__c = 1, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = all1),
    // 9980002：11/06 募集 5
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x2Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 6), Juji_Meisai_Bosyu_Ninzu__c = 5, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = all5),
    // 9980005：11/14 募集 2
    new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = x5.Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 14), Juji_Meisai_Bosyu_Ninzu__c = 2, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = '[{"startTime":"09:00","endTime":"17:00","count":2}]')
};

// ---------- 8. 従事事業応募・応募明細（9980001：8810001・受付番号 1、応募明細 11/05 9:00～12:00）----------
Juji_Jigyo_Oubo__c oubo = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = x1Id,
    Oubo_Kaiin__c = kaiin.get('8810001').Id, Oubo_Uketuke_No__c = 1, Oubo_Juji_Keiken__c = '1');
for (String day : new List<String>{ 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }) oubo.put('Oubo_Juji_Kano_Yobi_Flag_' + day + '__c', '1');
insert oubo;
insert new Juji_Jigyo_Oubo_Meisai__c(Oubo_Meisa_Juji_Jigyo_Oubo__c = oubo.Id, Oubo_Meisa_Juji_Jigyo__c = x1Id,
    Oubo_Meisa_Juji_Kano_Nengapi__c = Date.newInstance(2026, 11, 5), Oubo_Meisai_Kaisi_Jikoku__c = t0900, Oubo_Meisai_Syuryo_Jikoku__c = t1200);

// ---------- 9. 従事事業割当 ----------
insert new List<Juji_Jigyo_Wariate__c>{
    // 9980001：8810001 11/04 仮割当・従事フラグ 0（e2e_ok の実績で 1 に更新される）、8810002 11/07 確定（No.68）
    new Juji_Jigyo_Wariate__c(Wari_Juji_Jigyo__c = x1Id, Wari_Kaiin__c = kaiin.get('8810001').Id, Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 4),
        Wari_Kaisi_Jikoku__c = t0900, Wari_Syuryo_Jikoku__c = t1700, Wari_Wriate_Flag__c = '1', Wari_Kakutei_Flag__c = '0', Wari_Juji_Flag__c = '0'),
    new Juji_Jigyo_Wariate__c(Wari_Juji_Jigyo__c = x1Id, Wari_Kaiin__c = kaiin.get('8810002').Id, Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 7),
        Wari_Kaisi_Jikoku__c = t0900, Wari_Syuryo_Jikoku__c = t1700, Wari_Wriate_Flag__c = '0', Wari_Kakutei_Flag__c = '1', Wari_Juji_Flag__c = '0'),
    // 9980002：8810006 11/06 確定（No.70・94）
    new Juji_Jigyo_Wariate__c(Wari_Juji_Jigyo__c = x2Id, Wari_Kaiin__c = kaiin.get('8810006').Id, Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 6),
        Wari_Kaisi_Jikoku__c = t0900, Wari_Syuryo_Jikoku__c = t1700, Wari_Wriate_Flag__c = '0', Wari_Kakutei_Flag__c = '1', Wari_Juji_Flag__c = '0')
};

// ---------- 10. 従事事業実績 ----------
insert new List<Juji_Jigyo_Jisseki__c>{
    // 9980001：8810002 11/05 13:00～17:00（No.74・91）
    new Juji_Jigyo_Jisseki__c(Jiss_Juji_Jigyo__c = x1Id, Jiss_Kaiin__c = kaiin.get('8810002').Id, Jiss_Juji_Nengapi__c = Date.newInstance(2026, 11, 5),
        Jiss_Kaisi_Jikoku__c = t1300, Jiss_Syuryo_Jikoku__c = t1700, Jiss_Juji_Jiseki__c = 1, Jiss_Zeirisi_Kubun__c = '1'),
    // 9980002：8810007 11/06（No.71・93）
    new Juji_Jigyo_Jisseki__c(Jiss_Juji_Jigyo__c = x2Id, Jiss_Kaiin__c = kaiin.get('8810007').Id, Jiss_Juji_Nengapi__c = Date.newInstance(2026, 11, 6),
        Jiss_Kaisi_Jikoku__c = t0900, Jiss_Syuryo_Jikoku__c = t1700, Jiss_Juji_Jiseki__c = 1, Jiss_Zeirisi_Kubun__c = '1')
};

// ---------- 11. 所有者（OWNER_ID を指定した場合のみ。所有者のないオブジェクト（主従の子）は親に従う）----------
if (String.isNotBlank(OWNER_ID)) {
    List<SObject> owned = new List<SObject>();
    owned.addAll(new List<Account>{ sibu1, sibu2, sibu3, hojin });
    owned.addAll(new List<Juji_Basyo_Master__c>{ c1, c2, c3, c4 });
    owned.addAll(kaiin.values());
    owned.addAll([SELECT Id FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN ('9881001', '9881002')]);
    owned.addAll([SELECT Id FROM Tyokai_Syobun_Rireki__c WHERE Chok_Kaiin__c = :kaiin.get('8810005').Id]);
    owned.add(ginko);
    owned.addAll([SELECT Id FROM Ginko_Siten_Master__c WHERE GiSM_Ginko_Master__c = :ginko.Id]);
    owned.addAll(jigyo.values());
    owned.add(oubo);
    List<SObject> targets = new List<SObject>();
    for (SObject r : owned) {
        if (r.getSObjectType().getDescribe().fields.getMap().containsKey('ownerid')) {
            SObject t = r.getSObjectType().newSObject(r.Id);
            t.put('OwnerId', OWNER_ID);
            targets.add(t);
        }
    }
    Database.DMLOptions ownerDup = new Database.DMLOptions();
    ownerDup.DuplicateRuleHeader.allowSave = true;
    ownerDup.OptAllOrNone = true;
    Database.update(targets, ownerDup);
    System.debug('所有者を変更しました：' + targets.size() + ' 件 → ' + OWNER_ID);
}

System.debug('登録しました：事務所・法人 3、従事場所 4、会員 8、相談員 2、懲戒 1、銀行 1・支店 1、従事事業 5、明細 7、応募 1、応募明細 1、割当 3、実績 2');
