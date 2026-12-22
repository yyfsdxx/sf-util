// =====================================================================
// 従事事業応募（JUJ080／081／082）単体テスト用データ 初期化スクリプト（削除して再登録）
// 内容：`20 単体テスト データ（作業用）` の 49件（時間帯1件版。事務所・法人 2 は常駐）＋取引先リレーション 2
// 実行：sf apex run --file scripts/apex/juj_testdata_reset.apex --target-org <alias>
// ※ テストで変更・削除したデータを、本スクリプトの最新の状態に戻す（キーが一致するデータを削除してから登録する。何度実行しても同じ状態になる）
// ※ 登録内容は juj_testdata_insert.apex と同じ。登録内容を変更する場合は両方を修正すること
// ※ エラーの場合はすべて取り消される（エラーメッセージに対象の項目・入力規則が表示される）
// =====================================================================

// 時間帯1件版（応募明細・割当を1件＝1時間帯で登録）の場合は true
Boolean SLOT_VERSION = true;

// ---------- テストデータのキー（固定値）----------
// ※ 前方一致（LIKE）は使わず、以下の値に完全一致するデータだけを登録・削除・確認する
// ※ org の既存データと重複する場合はここを変更する。insert・reset・delete・check の4本とも同じ値にすること
String NENDO = '2026';
List<String> JIGYO_NOS = new List<String>{ '9990001', '9990002', '9990003', '9990004', '9990005', '9990006', '9990007', '9990008' }; // 事業 A〜H
List<String> KAIIN_NOS = new List<String>{ '8999901', '8999902', '8999903', '8999904', '8999905' }; // 会員の登録番号（7桁の数字。9 始まりは相談員のため 8 始まり。2026/12/02 変更）
// 削除は旧キー（T100001〜T100005。2026/12/02 より前のテストデータ）も対象とする
List<String> DELETE_KAIIN_NOS = new List<String>(KAIIN_NOS);
DELETE_KAIIN_NOS.addAll(new List<String>{ 'T100001', 'T100002', 'T100003', 'T100004', 'T100005' });
List<String> SODANIN_NOS = new List<String>{ '9999901', '9999902', '9999903' }; // 相談員番号（9 始まりの7桁の数字。2026/12/01 変更）
// 削除は旧キー（T900001〜T900003。2026/12/01 より前のテストデータ）も対象とする
List<String> DELETE_SODANIN_NOS = new List<String>(SODANIN_NOS);
DELETE_SODANIN_NOS.addAll(new List<String>{ 'T900001', 'T900002', 'T900003' });
List<String> BASYO_NOS = new List<String>{ '9990000001', '9990000002' }; // 従事場所No.（10桁の数字。2026/12/04 変更）
// 削除は旧キー（T000000001・T000000002。2026/12/04 より前のテストデータ）も対象とする
List<String> DELETE_BASYO_NOS = new List<String>(BASYO_NOS);
DELETE_BASYO_NOS.addAll(new List<String>{ 'T000000001', 'T000000002' });
List<String> SIBU_CODES = new List<String>{ '991', '992' }; // 事務所・法人の支部コード（ACC1・ACC2。3桁の数字）
// 削除は旧キー（T01・T02。2026/12/04 より前のテストデータ）も対象とする
List<String> DELETE_SIBU_CODES = new List<String>(SIBU_CODES);
DELETE_SIBU_CODES.addAll(new List<String>{ 'T01', 'T02' });
List<String> ACCOUNT_NAMES = new List<String>{ 'テスト東事務所', 'テスト西事務所' }; // 事務所・法人名（ACC1・ACC2。常駐）
// 支部（事務局）の Account（2026/12/07）：従事事業の事務所・法人（支部コード・支部名の取得元）と会員の支部（参照）に設定する。
// 従事事業の事務所・法人は支部（支部区分＝本会・支部連・支部）の Account（CSV 登録 32-1 No.21 と同じ）。毎回 削除・作成する
List<String> SIBU_ACCOUNT_NAMES = new List<String>{ 'テスト東支部', 'テスト西支部' }; // 支部コード 991・992、支部区分＝2（2:支部）
// 職員（事務局ユーザの Contact。登録番号なし）：借用の Account（近畿税理士会・支部区分＝0:本会・支部コード 003）に登録する
// ※ 借用の Account は登録・削除しない。職員の Contact はユーザがある場合は削除しない（ユーザ付きの Contact は削除できないため）
Id STAFF_ACCOUNT_ID = '001BE00000UrghOYAR'; // 近畿税理士会（dev1）
String STAFF_LAST_NAME = 'テスト';
String STAFF_FIRST_NAME = '近畿会事務局';
// テスト用 Account（ACC1・ACC2）は常駐（2026/12/07）：配下の Contact に外部ユーザ（CC ユーザ）を紐づけてカスタマー事務所・法人にし、
// 近畿税理士会 → ACC の取引先リレーション（管理元）を作成する（事務局の職員 ST1 はこの共有で会員を参照する）。
// スクリプトは ACC を削除せず、ない場合のみ作成する（配下の Contact も会員 M1〜M5 以外は操作しない）。
// 取引先リレーションはカスタマーの ACC にのみ作成する（Name＝RELATION_PREFIX＋Account 名）
String RELATION_PREFIX = 'テスト用：近畿税理士会→';
// 従事事業の所有者（2026/12/07）：空白＝実行ユーザ。ユーザの Id（005…）を設定すると、従事事業（8件）の所有者をそのユーザにする
// ※ 従事事業明細・割当は主従のため所有者は従事事業に従う。応募・会員等は実行ユーザのまま
String JIGYO_OWNER_ID = '';
// 旧キー：借用の事務所・法人（マイページ_テスト用）との取引先リレーション（2026/12/07 の一時版。削除のみ）
String OLD_RELATION_NAME = 'テスト用：近畿税理士会→借用事務所';
// 削除する Account は 支部の Account（旧 テスト東支部：2026/12/03 の支部事務局 T01 を含む）。ACC1・ACC2 は削除しない
List<String> DELETE_ACCOUNT_NAMES = new List<String>(SIBU_ACCOUNT_NAMES);

// ---------- 既存のテストデータの削除（juj_testdata_delete.apex と同じ条件）----------
List<Juji_Jigyo__c> jigyos = [
    SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Juji_Jigyo_Name__c FROM Juji_Jigyo__c
    WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO
];
List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Juji_Jigyo_Oubo_Meisai__c> ouboMeisais = [SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :jigyos];
List<Contact> members = [SELECT Id, Kaii_Toroku_No__c, Name FROM Contact WHERE Kaii_Toroku_No__c IN :DELETE_KAIIN_NOS];
List<Soudanin_Master__c> sodanins = [SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :DELETE_SODANIN_NOS];
List<Juji_Basyo_Master__c> basyos = [SELECT Id, JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :DELETE_BASYO_NOS];
List<Account> accounts = [SELECT Id, Name FROM Account WHERE Name IN :DELETE_ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :DELETE_SIBU_CODES AND Id != :STAFF_ACCOUNT_ID];
// 職員：借用の Account の、氏名が一致し登録番号が空の Contact
List<Contact> staffs = [
    SELECT Id, Name FROM Contact
    WHERE AccountId = :STAFF_ACCOUNT_ID AND LastName = :STAFF_LAST_NAME AND FirstName = :STAFF_FIRST_NAME AND Kaii_Toroku_No__c = null
];
// 職員のうちユーザがあるものは削除しない。旧キーの Account の、登録番号が空の Contact（旧 職員 ST1）は削除する
Set<Id> staffWithUser = new Set<Id>();
for (User u : [SELECT ContactId FROM User WHERE ContactId IN :staffs]) {
    staffWithUser.add(u.ContactId);
}
List<Contact> deleteStaffs = new List<Contact>();
for (Contact c : staffs) {
    if (!staffWithUser.contains(c.Id)) {
        deleteStaffs.add(c);
    }
}
deleteStaffs.addAll([SELECT Id, Name FROM Contact WHERE AccountId IN :accounts AND Kaii_Toroku_No__c = null]);
// 取引先リレーション：スクリプトで作成したもの（名前が一致）だけを削除する（reset は旧キーのみ。ACC1 との関係は残す）
List<AccountRelationship> accRelations = [SELECT Id FROM AccountRelationship WHERE Name = :OLD_RELATION_NAME AND AccountFromId = :STAFF_ACCOUNT_ID];
// 応募明細（応募とは参照関係のため先に削除。2026/12/22）→ 応募 → 従事事業（明細・割当・応募明細は主従で連動削除）→ 会員・職員・相談員 → 従事場所マスタ → 事務所・法人
// ※ 借用の Account（STAFF_ACCOUNT_ID）・ACC1・ACC2 は削除しない。職員の Contact はユーザがない場合のみ削除する
delete ouboMeisais;
delete oubos;
delete jigyos;
delete members;
delete deleteStaffs;
delete sodanins;
delete basyos;
delete accRelations;
delete accounts;

// ---------- 1. Account（事務所・法人。常駐）----------
// 既にある場合はそのまま使う（配下に CC ユーザがあると削除できない）。ない場合のみ作成する
Map<String, Account> accByName = new Map<String, Account>();
for (Account a : [
    SELECT Id, Name, IsCustomerPortal FROM Account
    WHERE Name IN :ACCOUNT_NAMES AND Jims_Sibu_Code__c IN :SIBU_CODES AND Id != :STAFF_ACCOUNT_ID
]) {
    accByName.put(a.Name, a);
}
List<Account> newAccounts = new List<Account>();
if (!accByName.containsKey(ACCOUNT_NAMES[0])) {
    newAccounts.add(new Account(Name = ACCOUNT_NAMES[0], Jims_Sibu_Code__c = SIBU_CODES[0], Jims_Sibu_Name__c = 'テスト東支部',
        Jims_Shozoku_Zerisikai__c = STAFF_ACCOUNT_ID));
}
if (!accByName.containsKey(ACCOUNT_NAMES[1])) {
    newAccounts.add(new Account(Name = ACCOUNT_NAMES[1], Jims_Sibu_Code__c = SIBU_CODES[1], Jims_Sibu_Name__c = 'テスト西支部',
        Jims_Shozoku_Zerisikai__c = STAFF_ACCOUNT_ID));
}
insert newAccounts;
for (Account a : newAccounts) {
    accByName.put(a.Name, a); // 新規作成はカスタマーでない（IsCustomerPortal＝false）
}
Account acc1 = accByName.get(ACCOUNT_NAMES[0]);
Account acc2 = accByName.get(ACCOUNT_NAMES[1]);

// ---------- 1-3. 支部（事務局）の Account（毎回作成）----------
// 所属税理士会（Jims_Shozoku_Zerisikai__c）＝近畿税理士会（STAFF_ACCOUNT_ID）。従事場所マスタの税理士会と同じにする（従事場所マスタの入力規則。2026/12/08）
Account sb1 = new Account(Name = SIBU_ACCOUNT_NAMES[0], Jims_Sibu_Code__c = SIBU_CODES[0], Jims_Sibu_Name__c = 'テスト東支部', Jims_sibu_kubun__c = '2',
    Jims_Shozoku_Zerisikai__c = STAFF_ACCOUNT_ID); // 所属税理士会＝近畿税理士会
Account sb2 = new Account(Name = SIBU_ACCOUNT_NAMES[1], Jims_Sibu_Code__c = SIBU_CODES[1], Jims_Sibu_Name__c = 'テスト西支部', Jims_sibu_kubun__c = '2',
    Jims_Shozoku_Zerisikai__c = STAFF_ACCOUNT_ID); // 所属税理士会＝近畿税理士会
insert new List<Account>{ sb1, sb2 };

// ---------- 1-2. 取引先リレーション（近畿税理士会 → ACC1・ACC2、管理元）----------
// 共有ルール COM_TaxAccountantDataSharing（税理士データ共有CC）：Type＝管理元、Contact.AccountId＝AccountTo の会員を AccountFrom のユーザに共有。
// 宛先（AccountTo）はカスタマー事務所・法人（配下に外部ユーザがある Account）に限られる。カスタマーでない ACC には作成せず、ログに出力する
Set<Id> relatedAccIds = new Set<Id>();
for (AccountRelationship r : [
    SELECT AccountToId FROM AccountRelationship
    WHERE AccountFromId = :STAFF_ACCOUNT_ID AND AccountToId IN :accByName.values() AND Type = '管理元'
]) {
    relatedAccIds.add(r.AccountToId);
}
List<AccountRelationship> newRelations = new List<AccountRelationship>();
List<String> relationLogs = new List<String>();
for (Account a : new List<Account>{ acc1, acc2 }) {
    if (relatedAccIds.contains(a.Id)) {
        relationLogs.add(a.Name + '：既存のものを使用');
    } else if (a.IsCustomerPortal == true) {
        newRelations.add(new AccountRelationship(Name = RELATION_PREFIX + a.Name, AccountFromId = STAFF_ACCOUNT_ID, AccountToId = a.Id, Type = '管理元'));
        relationLogs.add(a.Name + '：作成した');
    } else {
        relationLogs.add(a.Name + '：作成できない（カスタマー事務所・法人でない。配下の Contact に外部ユーザを紐づけてから再実行する）');
    }
}
insert newRelations;
System.debug(LoggingLevel.ERROR, '取引先リレーション（近畿税理士会 →）' + String.join(relationLogs, '、'));

// ---------- 2. 従事場所マスタ（支部コードは従事事業の事務所・法人と同じにする：入力規則）----------
Juji_Basyo_Master__c bs1 = new Juji_Basyo_Master__c(
    JujM_Juji_Basyo_No__c = BASYO_NOS[0], JujM_Juji_Basyo_Name__c = 'テスト会場', JujM_Sibu_Code__c = SIBU_CODES[0],
    JujM_Zeirishikai__c = STAFF_ACCOUNT_ID); // 税理士会＝近畿税理士会（支部の所属税理士会と同じ：入力規則）
Juji_Basyo_Master__c bs2 = new Juji_Basyo_Master__c(
    JujM_Juji_Basyo_No__c = BASYO_NOS[1], JujM_Juji_Basyo_Name__c = 'テスト西会場', JujM_Sibu_Code__c = SIBU_CODES[1],
    JujM_Zeirishikai__c = STAFF_ACCOUNT_ID); // 税理士会＝近畿税理士会（支部の所属税理士会と同じ：入力規則）
insert new List<Juji_Basyo_Master__c>{ bs1, bs2 };

// ---------- 3. 従事事業 ----------
// 入力規則（11 の従事事業 入力規則一覧、38 の追加規則）。選択リストは API 参照名（コード）で設定する：
// 謝金支払方法・交通費支払方法・インターネット募集区分は必須
//   謝金無以外：謝金額・謝金単位区分・謝金額内税外税・支払調書区分（謝金）も必須
//   交通費無：交通費の条件付き必須（交通費額・課税区分・内税外税・支払調書区分）は対象外
//   インターネット募集期間（From≦To）・募集対象は、募集区分の値によらず入力規則を満たす値を設定する
Map<String, Juji_Jigyo__c> jigyo = new Map<String, Juji_Jigyo__c>();
List<List<String>> jigyoDefs = new List<List<String>>{
    // 記号, 従事事業No., 従事事業名, 謝金支払方法（0＝謝金無、3＝現金）
    new List<String>{ 'A', JIGYO_NOS[0], 'テスト事業A（基本）', '0' },
    new List<String>{ 'B', JIGYO_NOS[1], 'テスト事業B（実施日なし）', '0' },
    new List<String>{ 'C', JIGYO_NOS[2], 'テスト事業C（必須多）', '0' },
    new List<String>{ 'D', JIGYO_NOS[3], 'テスト事業D（可能日必須）', '0' },
    new List<String>{ 'E', JIGYO_NOS[4], 'テスト事業E（スキル不可）', '0' },
    new List<String>{ 'F', JIGYO_NOS[5], 'テスト事業F（他支部）', '0' },
    new List<String>{ 'G', JIGYO_NOS[6], 'テスト事業G（未採番のみ）', '3' },
    new List<String>{ 'H', JIGYO_NOS[7], 'テスト事業H（全削除用）', '3' }
};
for (List<String> d : jigyoDefs) {
    Boolean isF = d[0] == 'F'; // 事業F（他支部）：ACC2・BS2、それ以外：ACC1・BS1
    Juji_Jigyo__c j = new Juji_Jigyo__c(
        Juji_Juji_Jigyo_No__c = d[1],
        Juji_Jisi_Nendo__c = NENDO,
        Juji_Juji_Jigyo_Name__c = d[2],
        Juji_Jimusyo_Hojin__c = isF ? sb2.Id : sb1.Id, // 支部の Account
        Juji_Juji_Basyo_Master__c = isF ? bs2.Id : bs1.Id,
        Juji_Syakin_Siharai_Hoho__c = d[3],
        Juji_Kotuhi_Siharai_Hoho__c = '0', // 交通費無
        Juji_Internet_Bosyu_Kubun__c = '1', // 募集する
        Juji_Internet_Bosyu_Kikan_From__c = Date.newInstance(2026, 10, 1),
        Juji_Internet_Bosyu_Kikan_To__c = Date.newInstance(2026, 12, 31),
        Juji_Internet_Bosyu_Taisyo__c = '0', // 限定無し
        // 入力フラグ：基本情報登録・CSV 登録では必ず値が入るため、既定値を設定する（必須入力＝0:省略可、任意入力＝1:許可。2026/12/06）
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c = '0',
        Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = '0',
        Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '1',
        Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '1'
    );
    if (d[3] != '0') { // 謝金無 以外
        j.Juji_Syakingaku__c = 10000;
        j.Juji_Syakin_Tani_Kubun__c = '0'; // 日数単位
        j.Juji_Syakingaku_Utizei_Sotozei__c = '0'; // 外税
        j.Juji_Siharai_Tyosyo_Kubun_Syakin__c = '24'; // 相談謝金
    }
    jigyo.put(d[0], j);
}
// 入力フラグ（既定値以外：事業C・D・E）
jigyo.get('C').Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = '1'; // 必須
jigyo.get('C').Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c = '1'; // 必須
jigyo.get('C').Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = '1'; // 必須
jigyo.get('C').Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '0'; // 禁止（必須入力＝必須 と 任意入力＝許可 の組み合わせは事業の入力規則でエラー。2026/12/07）
jigyo.get('C').Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = '0'; // 禁止
jigyo.get('C').Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '0'; // 禁止
jigyo.get('C').Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '0'; // 禁止
jigyo.get('D').Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c = '1'; // 必須
jigyo.get('E').Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '0'; // 禁止
// スキルの対象税目（8科目）：事業C は 所得税・法人税・消費税 のみ、事業E（スキル入力不可）はなし、その他は8科目すべて
List<String> SKILL_TARGET_FIELDS = new List<String>{
    'Juji_Skill_Syotoku_Zei__c', 'Juji_Skill_Hojin_Zei__c', 'Juji_Skill_Sisan_Zei__c', 'Juji_Skill_Syohi_Zei__c',
    'Juji_Skill_Kaisyaho__c', 'Juji_Skill_Zaimu_Kaikei__c', 'Juji_Skill_Joto_Sanrin__c', 'Juji_Skill_Zoyo_Zei__c'
};
for (String key : jigyo.keySet()) {
    for (String field : SKILL_TARGET_FIELDS) {
        jigyo.get(key).put(field, key != 'C' && key != 'E');
    }
}
jigyo.get('C').Juji_Skill_Syotoku_Zei__c = true; // 所得税
jigyo.get('C').Juji_Skill_Hojin_Zei__c = true; // 法人税
jigyo.get('C').Juji_Skill_Syohi_Zei__c = true; // 消費税
// 事業D（スキル任意）は 贈与税 を対象外とする（任意入力で対象外の科目が非活性になることの確認用）
jigyo.get('D').Juji_Skill_Zoyo_Zei__c = false;
if (String.isNotBlank(JIGYO_OWNER_ID)) {
    for (Juji_Jigyo__c j : jigyo.values()) {
        j.OwnerId = JIGYO_OWNER_ID;
    }
}
insert jigyo.values();

// ---------- 4. 従事事業明細（実施日）----------
// 記号, 事業, 実施日, 募集人数, 開始, 終了, 備考, 実施時間帯明細（JSON）
List<List<String>> meisaiDefs = new List<List<String>>{
    // JM1・JM2：1日に2時間帯。081 の時間帯行の並び（開始時間の昇順）確認のため、JSON は開始時間の順にしない
    new List<String>{ 'JM1', 'A', '2026-11-03', '5', '09:00', '15:00', '午前・午後',
        '[{"startTime":"13:00","endTime":"15:00","count":2},{"startTime":"09:00","endTime":"12:00","count":3}]' },
    new List<String>{ 'JM2', 'A', '2026-11-10', '2', '10:00', '15:00', '',
        '[{"startTime":"14:00","endTime":"15:00","count":1},{"startTime":"10:00","endTime":"11:00","count":1}]' },
    new List<String>{ 'JM3', 'A', '2026-12-01', '2', '10:00', '11:00', '', '[{"startTime":"10:00","endTime":"11:00","count":2}]' },
    new List<String>{ 'JM4', 'C', '2026-11-03', '2', '09:00', '12:00', '', '[{"startTime":"09:00","endTime":"12:00","count":2}]' },
    new List<String>{ 'JM5', 'D', '2026-11-03', '2', '09:00', '12:00', '', '[{"startTime":"09:00","endTime":"12:00","count":2}]' },
    // 事業E〜H：081 を開けるように1日ずつ登録する（事業B は実施日なしのまま）
    new List<String>{ 'JM6', 'E', '2027-01-15', '1', '10:00', '11:00', '', '[{"startTime":"10:00","endTime":"11:00","count":1}]' }, // 未来（081 No.1-2）
    new List<String>{ 'JM7', 'F', '2026-11-10', '1', '10:00', '11:00', '', '[{"startTime":"10:00","endTime":"11:00","count":1}]' },
    new List<String>{ 'JM8', 'G', '2026-10-01', '1', '10:00', '11:00', '', '[{"startTime":"10:00","endTime":"11:00","count":1}]' }, // 過去（081 No.1-4）
    new List<String>{ 'JM9', 'H', '2026-11-10', '1', '10:00', '11:00', '', '[{"startTime":"10:00","endTime":"11:00","count":1}]' }
};
List<Juji_Jigyo_Meisai__c> meisais = new List<Juji_Jigyo_Meisai__c>();
for (List<String> d : meisaiDefs) {
    meisais.add(new Juji_Jigyo_Meisai__c(
        Juji_Meisai_Juji_Jigyo__c = jigyo.get(d[1]).Id,
        Juji_Meisai_Jisi_Nengapi__c = Date.valueOf(d[2]),
        Juji_Meisai_Bosyu_Ninzu__c = Integer.valueOf(d[3]),
        Juji_Meisai_Kaisi_Jikoku__c = toTime(d[4]),
        Juji_Meisai_Syuryo_Jikoku__c = toTime(d[5]),
        Juji_Meisai_Biko__c = String.isBlank(d[6]) ? null : d[6],
        Juji_Meisai_JisshiJikantai_Meisai__c = d[7]
    ));
}
insert meisais;

// ---------- 5. 会員（Contact）※ レコードタイプがある場合は会員用を設定すること ----------
Contact m1 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[0], LastName = 'テスト 一郎', AccountId = acc1.Id, Kaii_Sibu__c = sb1.Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'テスト', Kaii_Kaiin_Name_Furigana_Mei__c = 'イチロウ',
    Kaii_Jimusyo_Syozaiti__c = '東京都千代田区1-1-1', Kaii_Jimusyo_Tel_No__c = '03-0000-0001', Kaii_Jimusyo_Fax_No__c = '03-0000-1001');
Contact m2 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[1], LastName = 'テスト 二郎', AccountId = acc2.Id, Kaii_Sibu__c = sb2.Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'テスト', Kaii_Kaiin_Name_Furigana_Mei__c = 'ジロウ',
    Kaii_Jimusyo_Syozaiti__c = '東京都港区2-2-2', Kaii_Jimusyo_Tel_No__c = '03-0000-0002', Kaii_Jimusyo_Fax_No__c = '03-0000-1002');
Contact m3 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[2], LastName = 'テスト 三郎', AccountId = acc1.Id, Kaii_Sibu__c = sb1.Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'テスト', Kaii_Kaiin_Name_Furigana_Mei__c = 'サブロウ',
    Kaii_Jimusyo_Syozaiti__c = '東京都新宿区3-3-3', Kaii_Jimusyo_Tel_No__c = '03-0000-0003', Kaii_Jimusyo_Fax_No__c = '03-0000-1003');
// 氏名33文字以上（応募.氏名の32文字切捨て確認用）
Contact m4 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[3], LastName = 'テスト長氏名'.repeat(6), AccountId = acc1.Id, Kaii_Sibu__c = sb1.Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'テスト', Kaii_Kaiin_Name_Furigana_Mei__c = 'シロウ');
Database.DMLOptions allowDup = new Database.DMLOptions();
allowDup.DuplicateRuleHeader.allowSave = true; // 重複ルールの警告を無視して登録する
allowDup.OptAllOrNone = true;
// 退会者（退会年月日 2026/11/05。080 退会チェック確認用：事業A の 11/03 は可、11/10 はエラー）
Contact m5 = new Contact(Kaii_Toroku_No__c = KAIIN_NOS[4], LastName = 'テスト 退会', AccountId = acc1.Id, Kaii_Sibu__c = sb1.Id,
    Kaii_Kaiin_Name_Furigana_Sei__c = 'テスト', Kaii_Kaiin_Name_Furigana_Mei__c = 'タイカイ', Kaii_Taikai_Nengapi__c = Date.newInstance(2026, 11, 10)); // 事業A の実施日 11/03（前）・11/10（同日）・12/01（後）で確認
Database.insert(new List<Contact>{ m1, m2, m3, m4, m5 }, allowDup);

// ---------- 5-2. 職員（Contact）----------
// 会員（Contact）には職員も含まれる（13 B-29）。事務局ユーザの Contact：AccountId＝借用の Account（近畿税理士会・本会）、登録番号なし
// 項目は dev1 の既存の職員（従事事業 近畿会税理士会）に合わせる。既にある場合（ユーザがあり削除しなかった場合 等）は登録しない
List<Contact> keptStaffs = [
    SELECT Id FROM Contact
    WHERE AccountId = :STAFF_ACCOUNT_ID AND LastName = :STAFF_LAST_NAME AND FirstName = :STAFF_FIRST_NAME AND Kaii_Toroku_No__c = null
];
if (keptStaffs.isEmpty()) {
    Contact st1 = new Contact(LastName = STAFF_LAST_NAME, FirstName = STAFF_FIRST_NAME, AccountId = STAFF_ACCOUNT_ID,
        Kaii_Branch__c = '近畿税理士会', Kaii_Nyukai_Nengapi__c = Date.newInstance(2026, 10, 9), Kaii_Toroku_Nengapi__c = Date.newInstance(2026, 10, 9));
    Database.insert(new List<Contact>{ st1 }, allowDup);
} else {
    System.debug(LoggingLevel.ERROR, '職員の Contact は既にあるため登録しない：' + keptStaffs[0].Id);
}

// ---------- 6. 相談員マスタ ----------
Soudanin_Master__c s1 = new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NOS[0], SouM_Sodanin_Name__c = 'テスト 花子',
    SouM_Sodanin_Name_Furigana__c = 'テスト ハナコ', SouM_Jimusyo_Jusyo__c = '京都府京都市1-1-1', SouM_Jimusyo_Tel_No__c = '075-000-0001');
Soudanin_Master__c s2 = new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NOS[1], SouM_Sodanin_Name__c = 'テスト 一郎相談',
    SouM_Sodanin_Name_Furigana__c = 'テスト イチロウソウダン', SouM_Jimusyo_Jusyo__c = '京都府京都市2-2-2',
    SouM_Jimusyo_Tel_No__c = '075-000-0002', SouM_Jimusyo_Fax_No__c = '075-000-1002');
// 退任者（退任年月日 2026/11/05。会員の退会者と同じ確認用）
Soudanin_Master__c s3 = new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NOS[2], SouM_Sodanin_Name__c = 'テスト 退任',
    SouM_Sodanin_Name_Furigana__c = 'テスト タイニン', SouM_Tainin_Nengapi__c = Date.newInstance(2026, 11, 5));
Database.insert(new List<Soudanin_Master__c>{ s1, s2, s3 }, allowDup);

// ---------- 7. 従事事業応募 ----------
Juji_Jigyo_Oubo__c ob1 = newOubo(jigyo.get('A').Id, m2.Id, null, 1, 'Mon,Wed');
ob1.Oubo_Renrakusaki_Mail__c = 'test@example.com';
ob1.Oubo_Biko__c = '備考テスト';
ob1.Oubo_Skill_Syotoku_Zei__c = '5';
Juji_Jigyo_Oubo__c ob2 = newOubo(jigyo.get('A').Id, m3.Id, null, 2, 'Tue');
Juji_Jigyo_Oubo__c ob3 = newOubo(jigyo.get('A').Id, null, s2.Id, 3, '');
Juji_Jigyo_Oubo__c ob4 = newOubo(jigyo.get('A').Id, null, s1.Id, 0, ''); // マイページからの応募（未採番＝受付番号 0。入力規則は 0 以上。12/02）
Juji_Jigyo_Oubo__c ob5 = newOubo(jigyo.get('G').Id, m1.Id, null, null, ''); // 未採番（受付番号 空）
Juji_Jigyo_Oubo__c ob6 = newOubo(jigyo.get('H').Id, m1.Id, null, 1, '');
Juji_Jigyo_Oubo__c ob7 = newOubo(jigyo.get('H').Id, m3.Id, null, 2, '');
insert new List<Juji_Jigyo_Oubo__c>{ ob1, ob2, ob3, ob4, ob5, ob6, ob7 };

// ---------- 8. 従事事業応募明細 ----------
List<Juji_Jigyo_Oubo_Meisai__c> obMeisais = new List<Juji_Jigyo_Oubo_Meisai__c>();
if (SLOT_VERSION) {
    // 時間帯1件版：OM1（OB1：11/03 13:00-15:00）、OM2・OM3（OB2：11/03 の2時間帯。1日に複数時間帯の応募）
    // 割当がある従事者の応募は、割当の日時を応募明細に含める（登録時の割当チェック。OM4：OB2 の WR1、OM5・OM6：OB3 の WR2）
    obMeisais.add(newOuboMeisai(ob1.Id, jigyo.get('A').Id, '2026-11-03', '13:00', '15:00', null));
    obMeisais.add(newOuboMeisai(ob2.Id, jigyo.get('A').Id, '2026-11-03', '09:00', '12:00', null)); // OM2
    obMeisais.add(newOuboMeisai(ob2.Id, jigyo.get('A').Id, '2026-11-03', '13:00', '15:00', null)); // OM3
    obMeisais.add(newOuboMeisai(ob2.Id, jigyo.get('A').Id, '2026-11-10', '10:00', '11:00', null)); // OM4
    obMeisais.add(newOuboMeisai(ob3.Id, jigyo.get('A').Id, '2026-11-03', '09:00', '12:00', null)); // OM5
    obMeisais.add(newOuboMeisai(ob3.Id, jigyo.get('A').Id, '2026-11-03', '13:00', '15:00', null)); // OM6
} else {
    obMeisais.add(newOuboMeisai(ob1.Id, jigyo.get('A').Id, '2026-11-03', null, null, '[{"startTime":"13:00","endTime":"15:00"}]'));
    obMeisais.add(newOuboMeisai(ob6.Id, jigyo.get('H').Id, '2026-11-10', null, null, null)); // 時間帯なしの日付
}
insert obMeisais;

// ---------- 9. 従事事業割当（割当フラグ・確定フラグの値は 0／1）----------
List<Juji_Jigyo_Wariate__c> wariates = new List<Juji_Jigyo_Wariate__c>();
if (SLOT_VERSION) {
    wariates.add(newWariate(jigyo.get('A').Id, m3.Id, null, '2026-11-10', '1', '0', '10:00', '11:00', null)); // WR1 仮割当（11/10 の2時間帯のうち1つ）
    wariates.add(newWariate(jigyo.get('A').Id, null, s2.Id, '2026-11-03', '0', '1', '09:00', '12:00', null)); // WR2 確定
    wariates.add(newWariate(jigyo.get('A').Id, null, s2.Id, '2026-11-03', '0', '1', '13:00', '15:00', null)); // WR2 確定
    wariates.add(newWariate(jigyo.get('A').Id, m4.Id, null, '2026-11-03', '0', '1', '09:00', '12:00', null)); // WR3 確定（11/03 09:00-12:00 は S2 と2人）
} else {
    wariates.add(newWariate(jigyo.get('A').Id, m3.Id, null, '2026-11-10', '1', '0', null, null,
        '[{"startTime":"10:00","endTime":"11:00"}]'));
    wariates.add(newWariate(jigyo.get('A').Id, null, s2.Id, '2026-11-03', '0', '1', null, null,
        '[{"startTime":"09:00","endTime":"12:00"},{"startTime":"13:00","endTime":"15:00"}]'));
}
insert wariates;

System.debug(LoggingLevel.ERROR, '登録完了（' + (SLOT_VERSION ? '時間帯1件版' : 'JSON 版') + '）：Account 2（常駐）、支部 2、従事場所マスタ 2、従事事業 ' + jigyo.size()
    + '、従事事業明細 ' + meisais.size() + '、会員 5、職員 1、相談員 3、応募 7、応募明細 ' + obMeisais.size() + '、割当 ' + wariates.size());

// ==================== ヘルパー ====================
// 'HH:mm' → Time
Time toTime(String hhmm) {
    if (String.isBlank(hhmm)) {
        return null;
    }
    List<String> parts = hhmm.split(':');
    return Time.newInstance(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]), 0, 0);
}

// 従事事業応募。yobi は「可」（API 参照名 1）とする曜日（Sun,Mon,…をカンマ区切り）。それ以外の曜日は「不可」（0）。従事経験は「有」（1）
Juji_Jigyo_Oubo__c newOubo(Id jigyoId, Id kaiinId, Id sodaninId, Integer uketukeNo, String yobi) {
    Set<String> kano = new Set<String>(String.isBlank(yobi) ? new List<String>() : yobi.split(','));
    Juji_Jigyo_Oubo__c o = new Juji_Jigyo_Oubo__c(
        Oubo_Juji_Jigyo__c = jigyoId,
        Oubo_Kaiin__c = kaiinId,
        Oubo_Soudanin_Master__c = sodaninId,
        Oubo_Uketuke_No__c = uketukeNo,
        Oubo_Juji_Keiken__c = '1'
    );
    for (String day : new List<String>{ 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }) {
        o.put('Oubo_Juji_Kano_Yobi_Flag_' + day + '__c', kano.contains(day) ? '1' : '0');
    }
    return o;
}

// 従事事業応募明細。版により異なる項目は put で設定する（存在しない項目を参照してコンパイルエラーにならないように）
Juji_Jigyo_Oubo_Meisai__c newOuboMeisai(Id ouboId, Id jigyoId, String kanoDate, String startTime, String endTime, String jsonText) {
    Juji_Jigyo_Oubo_Meisai__c m = new Juji_Jigyo_Oubo_Meisai__c();
    m.put('Oubo_Meisa_Juji_Jigyo_Oubo__c', ouboId);
    m.put('Oubo_Meisa_Juji_Jigyo__c', jigyoId);
    m.put('Oubo_Meisa_Juji_Kano_Nengapi__c', Date.valueOf(kanoDate));
    if (startTime != null) {
        m.put('Oubo_Meisai_Kaisi_Jikoku__c', toTime(startTime));
        m.put('Oubo_Meisai_Syuryo_Jikoku__c', toTime(endTime));
    }
    if (jsonText != null) {
        m.put('Oubo_Meisa_JisshiJikantai_Meisai__c', jsonText);
    }
    return m;
}

// 従事事業割当
Juji_Jigyo_Wariate__c newWariate(Id jigyoId, Id kaiinId, Id sodaninId, String jujiDate, String wariateFlag,
    String kakuteiFlag, String startTime, String endTime, String jsonText) {
    Juji_Jigyo_Wariate__c w = new Juji_Jigyo_Wariate__c(
        Wari_Juji_Jigyo__c = jigyoId,
        Wari_Kaiin__c = kaiinId,
        Wari_Soudanin_Master__c = sodaninId,
        Wari_Juji_Nengapi__c = Date.valueOf(jujiDate),
        Wari_Wriate_Flag__c = wariateFlag,
        Wari_Kakutei_Flag__c = kakuteiFlag
    );
    if (startTime != null) {
        w.put('Wari_Kaisi_Jikoku__c', toTime(startTime));
        w.put('Wari_Syuryo_Jikoku__c', toTime(endTime));
    }
    if (jsonText != null) {
        w.put('Wari_JisshiJikantai_Meisai__c', jsonText);
    }
    return w;
}
