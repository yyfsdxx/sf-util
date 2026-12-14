// =====================================================================
// 従事事業CSV登録 件数（性能）測定用のマスタ・会員 登録スクリプト
// 実行：繰り返し実行する（1 回に CHUNK 件ずつ会員を登録。「REMAINING=0」が出るまで）
//   bash scripts/juj-csv/tools/vol_loop.sh <alias> scripts/juj-csv/apex/vol/juj_csv_vol_setup.apex
//   PowerShell：scripts/juj-csv/tools/vol_loop.ps1 -Org <alias> -File scripts/juj-csv/apex/vol/juj_csv_vol_setup.apex
// CSV：scripts/juj-csv/tools/make_volume.py（scripts/juj-csv/data/vol_S・M・L.zip。必要な会員数は summary.md）
// 削除：juj_csv_vol_delete_registered.apex（CSV で登録したデータのみ）、juj_csv_vol_delete_all.apex（すべて）
// キー（完全一致。LIKE は使わない）：登録番号 8830000～8849999（末尾 9 を除く）、支部コード 981（税理士会＝KAI_NAME）、
//   従事場所No. C000000081、銀行コード 9801・支店コード 981。キーが一致する他のデータがある場合は中断する
// =====================================================================

Integer MEMBERS = 500; // 登録する会員数（vol_S：500、vol_3J6000：1,620、vol_M：2,500、vol_L：7,750）
// 規模を上げるときは MEMBERS を変えて再実行する（登録済みの会員は飛ばし、不足分だけ追加する）
Integer CHUNK = 1000; // 1 回に登録する会員数（CPU 時間の制限に当たる場合は小さくする）

// 支部の所属税理士会・従事場所マスタの税理士会（従事場所マスタのトリガで 税理士会＋支部コード の支部が必要。12/14）
// KAI_ID が空の場合は KAI_NAME（支部区分＝本会）の Account を使う
String KAI_NAME = '近畿税理士会';
String KAI_ID = '';

// 登録するデータ（支部・従事場所マスタ・銀行・会員）の所有者のユーザ ID。空＝実行ユーザ（12/14）
// 登録済みのデータの所有者は変更しない（変更する場合は juj_csv_vol_delete_all.apex で削除してから登録し直す）
String OWNER_ID = '';

String SIBU_NAME = 'CSV件数測定支部981';
String BASYO_NAME = 'CSV件数測定会場';
String GINKO_NAME = 'CSV件数測定銀行';

Id ownerId = String.isBlank(OWNER_ID) ? UserInfo.getUserId() : (Id) OWNER_ID;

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

// ---------- マスタ（なければ作る）----------
// 支部は名前＋コードで判定（支部コードは会ごとのため、他の会に 981 があるのは正常）
List<Account> sibus = [SELECT Id, Jims_Shozoku_Zerisikai__c FROM Account WHERE Jims_Sibu_Code__c = '981' AND Name = :SIBU_NAME];
Account sibu;
if (sibus.isEmpty()) {
    sibu = new Account(Name = SIBU_NAME, Jims_Sibu_Code__c = '981', Jims_Sibu_Name__c = SIBU_NAME, Jims_sibu_kubun__c = '2',
        Jims_Shozoku_Zerisikai__c = kaiId, OwnerId = ownerId);
    insert sibu;
} else {
    sibu = sibus[0];
    if (sibu.Jims_Shozoku_Zerisikai__c != kaiId) { // 12/14 より前に作った支部（所属税理士会なし）
        sibu.Jims_Shozoku_Zerisikai__c = kaiId;
        update sibu;
    }
}
// 従事場所マスタ：トリガで 税理士会（JujM_Zeirishikai__c）＋支部コード の支部（上の 981。所属税理士会＝kaiId）が必要。支部の後に登録する
List<Juji_Basyo_Master__c> basyos = [SELECT Id, JujM_Juji_Basyo_Name__c, JujM_Zeirishikai__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = 'C000000081'];
if (basyos.isEmpty()) {
    Juji_Basyo_Master__c b = new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = 'C000000081', JujM_Juji_Basyo_Name__c = BASYO_NAME, JujM_Sibu_Code__c = '981',
        JujM_Kaisi_Jikan__c = '0900', JujM_Syuryo_Jikan__c = '1700', JujM_Zeirishikai__c = kaiId);
    if (Schema.SObjectType.Juji_Basyo_Master__c.fields.getMap().containsKey('ownerid')) b.put('OwnerId', ownerId);
    insert b;
} else if (basyos.size() != 1 || basyos[0].JujM_Juji_Basyo_Name__c != BASYO_NAME) {
    throw new IllegalArgumentException('従事場所No. C000000081 が既にあります（テスト用ではない）。キーを変更してください');
} else if (basyos[0].JujM_Zeirishikai__c != kaiId) { // 12/14 より前に作った従事場所（税理士会なし）
    basyos[0].JujM_Zeirishikai__c = kaiId;
    update basyos[0];
}
List<Ginko_Master__c> ginkos = [SELECT Id, Name FROM Ginko_Master__c WHERE GinM_Ginko_Code__c = '9801'];
if (ginkos.isEmpty()) {
    Ginko_Master__c g = new Ginko_Master__c(Name = GINKO_NAME, GinM_Ginko_Code__c = '9801', GinM_Ginko_Name__c = GINKO_NAME);
    if (Schema.SObjectType.Ginko_Master__c.fields.getMap().containsKey('ownerid')) g.put('OwnerId', ownerId);
    insert g;
    Ginko_Siten_Master__c st = new Ginko_Siten_Master__c(Name = GINKO_NAME, GiSM_Ginko_Code__c = '9801', GiSM_Siten_Code__c = '981', GiSM_Siten_Name__c = GINKO_NAME, GiSM_Ginko_Master__c = g.Id);
    if (Schema.SObjectType.Ginko_Siten_Master__c.fields.getMap().containsKey('ownerid')) st.put('OwnerId', ownerId); // 主従の子は所有者なし
    insert st;
} else if (ginkos.size() != 1 || ginkos[0].Name != GINKO_NAME) {
    throw new IllegalArgumentException('銀行コード 9801 が既にあります（テスト用ではない）。キーを変更してください');
}

// ---------- 会員（8830000 から末尾 9 を除いて MEMBERS 件。末尾 9 を除くのは 相談員番号の旧ルールの名残。登録済みの会員と番号を合わせるため維持）----------
List<String> nos = new List<String>();
for (Integer n = 8830000; n < 8850000 && nos.size() < MEMBERS; n++) {
    if (Math.mod(n, 10) != 9) nos.add(String.valueOf(n));
}
Set<String> existing = new Set<String>();
for (Contact c : [SELECT Kaii_Toroku_No__c, LastName FROM Contact WHERE Kaii_Toroku_No__c IN :nos]) {
    if (!c.LastName.startsWith('CSV件数測定')) {
        throw new IllegalArgumentException('登録番号 ' + c.Kaii_Toroku_No__c + ' の会員が既にあります（テスト用ではない）。キーを変更してください');
    }
    existing.add(c.Kaii_Toroku_No__c);
}
List<Contact> adds = new List<Contact>();
for (String no : nos) {
    if (!existing.contains(no) && adds.size() < CHUNK) {
        adds.add(new Contact(Kaii_Toroku_No__c = no, LastName = 'CSV件数測定 ' + no, AccountId = sibu.Id, Kaii_Sibu__c = sibu.Id, OwnerId = ownerId));
    }
}
Database.DMLOptions opt = new Database.DMLOptions();
opt.DuplicateRuleHeader.allowSave = true; // 重複ルールの警告を無視する
opt.OptAllOrNone = true;
if (!adds.isEmpty()) Database.insert(adds, opt);

Integer remaining = nos.size() - existing.size() - adds.size();
System.debug(LoggingLevel.ERROR, '会員 登録 ' + adds.size() + ' 件（登録済み ' + (existing.size() + adds.size()) + ' / ' + MEMBERS + '）REMAINING=' + remaining);
