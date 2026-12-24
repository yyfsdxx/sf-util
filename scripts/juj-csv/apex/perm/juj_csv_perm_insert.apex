// =====================================================================
// 従事事業CSV登録 権限テスト（「48」8 章）用の既存データ 登録スクリプト
// 実行：sf apex run --file scripts/juj-csv/apex/perm/juj_csv_perm_insert.apex --target-org <alias>
// 前提：apex/e2e/juj_csv_e2e_insert.apex を実行済み（他支部として 支部 972（または 971）・従事場所 C000000003（または C000000001）、会員 8810001～ を使う）
// CSV：data/perm（tools/make_perm.py。期待結果は data/expected_perm.md）
// 削除：juj_csv_perm_delete.apex（本スクリプトと CSV で登録したもの）。e2e_delete より先に実行する
// ※ 取込ユーザ：下の USER_SIBU_ID の支部の支部ユーザ（共通部品 getLoginUserInfo がユーザー区分 2・その支部コードを返すユーザ）
// ※ キーが一致するデータが既にある場合はエラーで中断する。エラーの場合はすべて取り消される
// =====================================================================

// ---------- 取込ユーザ（支部ユーザ）の支部 ----------
// 支部（支部区分＝2）の Account の ID。支部コード（S）と 所属税理士会 はこの Account から取得する
// S が e2e の 972 の場合は 他支部 を 971 にする。CSV（perm_1・perm_2 の 01）は make_perm.py --sibu S で作る
String USER_SIBU_ID = '001BE00000UrZ1tYAF';

// ---------- 所有者 ----------
// 空＝実行ユーザ。支部ユーザに 従事場所 C000000005 が見えない場合は 支部ユーザの ID を指定する
String OWNER_ID = '';

// ---------- 取込ユーザの支部・税理士会 ----------
Account userSibu = [
    SELECT Id, Name, Jims_Sibu_Code__c, Jims_sibu_kubun__c, Jims_Shozoku_Zerisikai__c, Jims_Shozoku_Zerisikai__r.Name, Jims_Shozoku_Zerisikai__r.Jims_Sibu_Code__c
    FROM Account WHERE Id = :USER_SIBU_ID
];
if (userSibu.Jims_sibu_kubun__c != '2' || String.isBlank(userSibu.Jims_Sibu_Code__c) || userSibu.Jims_Shozoku_Zerisikai__c == null) {
    throw new IllegalArgumentException(userSibu.Name + '：支部区分＝' + userSibu.Jims_sibu_kubun__c + '、支部コード＝' + userSibu.Jims_Sibu_Code__c
        + '、所属税理士会＝' + userSibu.Jims_Shozoku_Zerisikai__r.Name + '。支部区分＝2・支部コード・所属税理士会 が必要です（従事場所マスタのトリガ）');
}
String USER_SIBU_CODE = userSibu.Jims_Sibu_Code__c;
Id kaiId = userSibu.Jims_Shozoku_Zerisikai__c;
// 本会の支部コード（作成支部コード）：所属税理士会の Account の支部コード（空の場合 000。CSV 登録の判定と同じ）
String HONKAI = String.isBlank(userSibu.Jims_Shozoku_Zerisikai__r.Jims_Sibu_Code__c) ? '000' : userSibu.Jims_Shozoku_Zerisikai__r.Jims_Sibu_Code__c;

// ---------- キー ----------
String NENDO = '2026';
// 既存の事業 9980061～9980065（取込ユーザから見た ア～オ）。CSV で新規登録する事業 9980071～
// S＝取込ユーザの支部コード、O＝他支部（972。S が 972 の場合は 971）
// ア 9980061：作成＝S（自支部）            従事場所 C000000005（S。本スクリプトで作成）
// イ 9980062：作成＝本会・可能・支部 S      従事場所 C000000005
// ウ 9980063：作成＝本会・可能・支部 O      従事場所 C000000003（O＝971 の場合は C000000001）
// エ 9980064：作成＝本会・不可・支部 S      従事場所 C000000005
// オ 9980065：作成＝O（他支部）・支部 S     従事場所 C000000005
List<String> JIGYO_NOS = new List<String>{ '9980061', '9980062', '9980063', '9980064', '9980065' };
String OTHER_KAIIN_NO = '8810061'; // 他支部（O）の会員（8-6）
String USER_BASYO_NO = 'C000000005';
String USER_BASYO_NAME = 'CSV権限テスト会場';
String OTHER_SIBU_CODE = USER_SIBU_CODE == '972' ? '971' : '972';
String OTHER_BASYO_NO = OTHER_SIBU_CODE == '972' ? 'C000000003' : 'C000000001';
String OTHER_BASYO_NAME = OTHER_SIBU_CODE == '972' ? 'CSVテスト会場3' : 'CSVテスト会場1';

// ---------- 前提（e2e）の確認 ----------
List<Account> others = [SELECT Id, Jims_Shozoku_Zerisikai__c FROM Account WHERE Name = :('CSVテスト支部' + OTHER_SIBU_CODE) AND Jims_Sibu_Code__c = :OTHER_SIBU_CODE];
List<Juji_Basyo_Master__c> otherBasyos = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = :OTHER_BASYO_NO AND JujM_Juji_Basyo_Name__c = :OTHER_BASYO_NAME];
Map<String, Contact> kaiin = new Map<String, Contact>();
for (Contact k : [SELECT Id, Kaii_Toroku_No__c FROM Contact WHERE Kaii_Toroku_No__c IN ('8810004')]) {
    kaiin.put(k.Kaii_Toroku_No__c, k);
}
if (others.size() != 1 || otherBasyos.size() != 1 || !kaiin.containsKey('8810004')) {
    throw new IllegalArgumentException('e2e のデータがありません。先に apex/e2e/juj_csv_e2e_insert.apex を実行してください');
}
Account otherSibu = others[0];
Id otherBasyoId = otherBasyos[0].Id;
if (otherSibu.Jims_Shozoku_Zerisikai__c != kaiId) {
    throw new IllegalArgumentException('e2e の支部 ' + OTHER_SIBU_CODE + ' の所属税理士会が 取込ユーザの支部（' + userSibu.Jims_Shozoku_Zerisikai__r.Name
        + '）と違います。e2e_insert の KAI_NAME を ' + userSibu.Jims_Shozoku_Zerisikai__r.Name + ' にして作り直してください');
}

List<String> existing = new List<String>();
for (Juji_Jigyo__c r : [SELECT Juji_Juji_Jigyo_No__c FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO]) existing.add('従事事業 ' + r.Juji_Juji_Jigyo_No__c);
for (Contact r : [SELECT Kaii_Toroku_No__c FROM Contact WHERE Kaii_Toroku_No__c = :OTHER_KAIIN_NO]) existing.add('会員 ' + r.Kaii_Toroku_No__c);
for (Juji_Basyo_Master__c r : [SELECT JujM_Juji_Basyo_No__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = :USER_BASYO_NO]) existing.add('従事場所 ' + r.JujM_Juji_Basyo_No__c);
if (!existing.isEmpty()) {
    throw new IllegalArgumentException('キーが一致するデータが既にあります：' + String.join(existing, '、') + '。juj_csv_perm_delete.apex で削除してから実行してください');
}

Time t0900 = Time.newInstance(9, 0, 0, 0);
Time t1700 = Time.newInstance(17, 0, 0, 0);
String all10 = '[{"startTime":"09:00","endTime":"17:00","count":10}]';

// ---------- 1. 取込ユーザの支部の従事場所 C000000005（従事場所マスタのトリガ：税理士会＋支部コード の支部が必要）----------
Juji_Basyo_Master__c userBasyo = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = USER_BASYO_NO, JujM_Juji_Basyo_Name__c = USER_BASYO_NAME,
    JujM_Sibu_Code__c = USER_SIBU_CODE, JujM_Kaisi_Jikan__c = '0900', JujM_Syuryo_Jikan__c = '1700', JujM_Zeirishikai__c = kaiId);
insert userBasyo;

// ---------- 2. 他支部（O）の会員 8810061（8-6）----------
Contact other = new Contact(Kaii_Toroku_No__c = OTHER_KAIIN_NO, LastName = 'CSVテスト 会員（他支部）', AccountId = otherSibu.Id, Kaii_Sibu__c = otherSibu.Id);
Database.DMLOptions allowDup = new Database.DMLOptions();
allowDup.DuplicateRuleHeader.allowSave = true;
allowDup.OptAllOrNone = true;
Database.insert(other, allowDup);

// ---------- 3. 従事事業 ア～オ ----------
// { 従事事業No, 作成支部コード, 支部ユーザ操作（1：可能、2：不可）, 支部・従事場所（U：取込ユーザの支部、O：他支部）}
List<List<String>> defs = new List<List<String>>{
    new List<String>{ '9980061', USER_SIBU_CODE, '2', 'U' },
    new List<String>{ '9980062', HONKAI, '1', 'U' },
    new List<String>{ '9980063', HONKAI, '1', 'O' },
    new List<String>{ '9980064', HONKAI, '2', 'U' },
    new List<String>{ '9980065', OTHER_SIBU_CODE, '2', 'U' }
};
Map<String, Juji_Jigyo__c> jigyo = new Map<String, Juji_Jigyo__c>();
for (List<String> d : defs) {
    jigyo.put(d[0], new Juji_Jigyo__c(
        Juji_Juji_Jigyo_No__c = d[0], Juji_Jisi_Nendo__c = NENDO, Juji_Juji_Jigyo_Name__c = 'CSV権限テスト事業' + d[0].right(2),
        Juji_Jimusyo_Hojin__c = d[3] == 'U' ? userSibu.Id : otherSibu.Id, Juji_Juji_Basyo_Master__c = d[3] == 'U' ? userBasyo.Id : otherBasyoId,
        Juji_Syakin_Siharai_Hoho__c = '0', Juji_Kotuhi_Siharai_Hoho__c = '0',
        Juji_Internet_Bosyu_Kubun__c = '1', Juji_Internet_Bosyu_Taisyo__c = '0',
        Juji_Internet_Bosyu_Kikan_From__c = Date.newInstance(2026, 10, 1), Juji_Internet_Bosyu_Kikan_To__c = Date.newInstance(2026, 12, 31),
        Juji_Sakusei_Sibu_Code__c = d[1], Juji_Sibu_User_Sosa__c = d[2],
        Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '1', Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '1', Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '1',
        Juji_Skill_Syotoku_Zei__c = true, Juji_Skill_Hojin_Zei__c = true, Juji_Skill_Sisan_Zei__c = true, Juji_Skill_Syohi_Zei__c = true,
        Juji_Skill_Kaisyaho__c = true, Juji_Skill_Zaimu_Kaikei__c = true, Juji_Skill_Joto_Sanrin__c = true, Juji_Skill_Zoyo_Zei__c = true));
}
insert jigyo.values();

// ---------- 4. 従事事業明細（募集 10・9:00～17:00）----------
// 事業ごとに日を分ける（他の事業との重複 No.70・71 にならないように）：61＝11/20、62＝11/21、63＝11/22、64＝11/23、65＝11/24
// 11/25：61・63（8-7 の 他事業の割当 No.70 用）
Map<String, List<Integer>> days = new Map<String, List<Integer>>{
    '9980061' => new List<Integer>{ 20, 25 }, '9980062' => new List<Integer>{ 21 }, '9980063' => new List<Integer>{ 22, 25 },
    '9980064' => new List<Integer>{ 23 }, '9980065' => new List<Integer>{ 24 }
};
List<Juji_Jigyo_Meisai__c> meisais = new List<Juji_Jigyo_Meisai__c>();
for (String no : days.keySet()) {
    for (Integer d : days.get(no)) {
        meisais.add(new Juji_Jigyo_Meisai__c(Juji_Meisai_Juji_Jigyo__c = jigyo.get(no).Id, Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, d),
            Juji_Meisai_Bosyu_Ninzu__c = 10, Juji_Meisai_Kaisi_Jikoku__c = t0900, Juji_Meisai_Syuryo_Jikoku__c = t1700, Juji_Meisai_JisshiJikantai_Meisai__c = all10));
    }
}
insert meisais;

// ---------- 5. 従事事業割当：ウ 9980063・8810004・11/25 確定（8-7：ア 9980061 の同じ日の割当が No.70）----------
insert new Juji_Jigyo_Wariate__c(Wari_Juji_Jigyo__c = jigyo.get('9980063').Id, Wari_Kaiin__c = kaiin.get('8810004').Id, Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 25),
    Wari_Kaisi_Jikoku__c = t0900, Wari_Syuryo_Jikoku__c = t1700, Wari_Wriate_Flag__c = '0', Wari_Kakutei_Flag__c = '1', Wari_Juji_Flag__c = '0');

// ---------- 6. 所有者（OWNER_ID を指定した場合のみ）----------
if (String.isNotBlank(OWNER_ID)) {
    List<SObject> targets = new List<SObject>{ new Contact(Id = other.Id, OwnerId = OWNER_ID), new Juji_Basyo_Master__c(Id = userBasyo.Id, OwnerId = OWNER_ID) };
    for (Juji_Jigyo__c j : jigyo.values()) {
        targets.add(new Juji_Jigyo__c(Id = j.Id, OwnerId = OWNER_ID));
    }
    Database.update(targets, allowDup);
}

System.debug(LoggingLevel.ERROR, '登録しました：従事場所 1（' + USER_BASYO_NO + '・支部 ' + USER_SIBU_CODE + '（' + userSibu.Name + '））、会員 1（8810061・支部 ' + OTHER_SIBU_CODE
    + '）、従事事業 5（9980061～65）、明細 7、割当 1。本会の支部コード＝' + HONKAI + '、他支部＝' + OTHER_SIBU_CODE
    + '。CSV は make_perm.py --sibu ' + USER_SIBU_CODE + ' で作成したものを使う');
