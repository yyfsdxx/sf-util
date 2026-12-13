// =====================================================================
// 従事事業CSV登録 結合テスト（e2e）用データ 削除スクリプト（すべて）
// 実行：sf apex run --file scripts/juj-csv/apex/e2e/juj_csv_e2e_delete.apex --target-org <alias>
// 対象：juj_csv_e2e_insert.apex で登録した既存データ ＋ CSV で登録したデータ
// ※ キーは下の範囲の値に完全一致するものだけを削除する（前方一致・LIKE は使わない）
// ※ 誤削除の防止：キーに加えて、insert で設定した名前（完全一致）・テスト用の支部・従事場所に属するものに限る
// =====================================================================

// ---------- キーの範囲（insert と同じ）----------
String NENDO = '2026';
List<String> JIGYO_NOS = new List<String>();
for (Integer i = 9980001; i <= 9980099; i++) JIGYO_NOS.add(String.valueOf(i));
List<String> KAIIN_NOS = new List<String>();
List<String> SODANIN_NOS = new List<String>();
for (Integer i = 8810001; i <= 8810099; i++) KAIIN_NOS.add(String.valueOf(i));
for (Integer i = 9881001; i <= 9881099; i++) SODANIN_NOS.add(String.valueOf(i));
SODANIN_NOS.addAll(new List<String>{ '8810009', '8810019' }); // 旧ルール（7 桁目が 9）で作成した相談員の削除
List<String> BASYO_NOS = new List<String>();
for (Integer i = 1; i <= 9; i++) BASYO_NOS.add('C00000000' + i);
List<String> SIBU_CODES = new List<String>{ '971', '972', '973' };
List<String> HOJIN_NOS = new List<String>();
List<String> GINKO_CODES = new List<String>();
for (Integer i = 1; i <= 9; i++) { HOJIN_NOS.add('99000' + i); GINKO_CODES.add('990' + i); }
// insert で設定した名前
Set<String> TEST_SIBU_NAMES = new Set<String>{ 'CSVテスト支部971', 'CSVテスト支部972', 'CSVテスト支部973' };
String TEST_HOJIN_NAME = 'CSVテスト法人';
Set<String> TEST_BASYO_NAMES = new Set<String>{ 'CSVテスト会場1', 'CSVテスト会場2（時間なし）', 'CSVテスト会場3', 'CSVテスト会場4' };
Set<String> TEST_SODANIN_NAMES = new Set<String>{ 'CSVテスト 相談員個人', 'CSVテスト 相談員法人' };
String TEST_GINKO_NAME = 'CSVテスト銀行';
String TEST_SITEN_NAME = 'CSVテスト支店';

// テスト用のマスタ（キー＋insert で設定した名前が一致するもの）
List<Account> sibus = [SELECT Id FROM Account WHERE Jims_Sibu_Code__c IN :SIBU_CODES AND Name IN :TEST_SIBU_NAMES];
List<Account> hojins = [SELECT Id FROM Account WHERE Jims_Hojin_No__c IN :HOJIN_NOS AND Name = :TEST_HOJIN_NAME];
List<Juji_Basyo_Master__c> basyos = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c IN :BASYO_NOS AND JujM_Juji_Basyo_Name__c IN :TEST_BASYO_NAMES];
List<Soudanin_Master__c> sodanins = [SELECT Id FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :SODANIN_NOS AND SouM_Sodanin_Name__c IN :TEST_SODANIN_NAMES];
List<Ginko_Siten_Master__c> sitens = [SELECT Id FROM Ginko_Siten_Master__c WHERE GiSM_Ginko_Code__c IN :GINKO_CODES AND Name = :TEST_SITEN_NAME];
List<Ginko_Master__c> ginkos = [SELECT Id FROM Ginko_Master__c WHERE GinM_Ginko_Code__c IN :GINKO_CODES AND Name = :TEST_GINKO_NAME];
// テスト用の支部の会員、テスト用の従事場所の従事事業
List<Contact> members = [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c IN :KAIIN_NOS AND AccountId IN :sibus];
List<Tyokai_Syobun_Rireki__c> tyokais = [SELECT Id FROM Tyokai_Syobun_Rireki__c WHERE Chok_Kaiin__c IN :members];
List<Juji_Jigyo__c> jigyos = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :JIGYO_NOS AND Juji_Jisi_Nendo__c = :NENDO AND Juji_Juji_Basyo_Master__c IN :basyos];
List<Juji_Jigyo_Oubo__c> oubos = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos];
List<Account> accounts = new List<Account>(sibus);
accounts.addAll(hojins);

// 応募（応募明細は主従で連動削除）→ 従事事業（明細・応募明細・割当・実績は主従で連動削除）
// → 懲戒処分等履歴 → 会員・相談員 → 従事場所 → 銀行支店・銀行 → 事務所・法人
delete oubos;
delete jigyos;
delete tyokais;
delete members;
delete sodanins;
delete basyos;
delete sitens;
delete ginkos;
delete accounts;

System.debug(LoggingLevel.ERROR, '削除しました：従事事業 ' + jigyos.size() + '、応募 ' + oubos.size() + '、懲戒 ' + tyokais.size()
    + '、会員 ' + members.size() + '、相談員 ' + sodanins.size() + '、従事場所 ' + basyos.size()
    + '、銀行支店 ' + sitens.size() + '、銀行 ' + ginkos.size() + '、事務所・法人 ' + accounts.size());
