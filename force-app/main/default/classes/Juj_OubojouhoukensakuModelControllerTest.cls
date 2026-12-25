/**
 * Juj_OubojouhoukensakuModelController のテストクラス
 */
@IsTest
private class Juj_OubojouhoukensakuModelControllerTest {

    private static final String JIGYO_NO = '0000001';
    private static final String BASYO_NO = '0000000001';
    private static final String NENDO = '2026';

    @TestSetup
    static void setup() {
        // 税理士会（本会）：支部の所属税理士会・従事場所マスタの税理士会（従事場所マスタの入力規則で一致が必要。2026/12/08）
        // Name は従事場所マスタの税理士会（検索用）（制限付き選択リスト）にトリガで設定されるため、実在の税理士会名とする
        Account kai = new Account(Name = '近畿税理士会', Jims_Sibu_Code__c = '000', Jims_Sibu_Name__c = 'テスト税理士会', Jims_sibu_kubun__c = '0');
        insert kai;
        // 別の税理士会（支部コードは税理士会ごとに一意のため、別の会には同じ支部コードがある）
        Account otherKai = new Account(Name = '別の税理士会', Jims_Sibu_Code__c = '900', Jims_Sibu_Name__c = '別の税理士会', Jims_sibu_kubun__c = '0');
        insert otherKai;
        Account shibu1 = new Account(Name = 'テスト東支部', Jims_Sibu_Code__c = '001', Jims_Sibu_Name__c = '東支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        Account shibu2 = new Account(Name = 'テスト西支部', Jims_Sibu_Code__c = '002', Jims_Sibu_Name__c = '西支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        // 別の会の同じ支部コード（001）の支部、同じ会の事務所（支部区分なし。支部名は空）
        Account otherShibu = new Account(Name = '別の会の支部', Jims_Sibu_Code__c = '001', Jims_Sibu_Name__c = '別の会の東支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = otherKai.Id);
        Account office = new Account(Name = 'テスト事務所', Jims_Sibu_Code__c = '002', Jims_Shozoku_Zerisikai__c = kai.Id);
        insert new List<Account>{ shibu1, shibu2, otherShibu, office };

        Juji_Basyo_Master__c basyo = new Juji_Basyo_Master__c(
            JujM_Juji_Basyo_No__c = BASYO_NO,
            JujM_Juji_Basyo_Name__c = 'テスト場所',
            // 従事事業の入力規則：従事事業の事務所・法人と同じ支部コード
            JujM_Sibu_Code__c = '001',
            JujM_Zeirishikai__c = kai.Id
        );
        insert basyo;
        Juji_Jigyo__c jigyo = new Juji_Jigyo__c(
            Juji_Juji_Jigyo_No__c = JIGYO_NO,
            Juji_Juji_Basyo_Master__c = basyo.Id,
            Juji_Jisi_Nendo__c = NENDO,
            Juji_Juji_Jigyo_Name__c = 'テスト事業',
            // 従事事業の入力規則を満たす値
            Juji_Syakin_Siharai_Hoho__c = '0', // 謝金無（選択リストの API 参照名はコード）
            Juji_Kotuhi_Siharai_Hoho__c = '0', // 交通費無
            Juji_Internet_Bosyu_Kubun__c = '1', // 募集する
            Juji_Internet_Bosyu_Kikan_From__c = Date.today().addDays(-30),
            Juji_Internet_Bosyu_Kikan_To__c = Date.today().addDays(60),
            Juji_Internet_Bosyu_Taisyo__c = '0', // 限定無し
            Juji_Jimusyo_Hojin__c = shibu1.Id
        );
        insert jigyo;

        // 支部は Kaii_Sibu__c で判定する（AccountId は支部と逆にして、AccountId を見ていないことを確認する）
        Contact m1 = new Contact(Kaii_Toroku_No__c = '1000001', LastName = '山田 太郎', AccountId = shibu2.Id, Kaii_Sibu__c = shibu1.Id);
        Contact m2 = new Contact(Kaii_Toroku_No__c = '1000002', LastName = '佐藤 花子', AccountId = shibu1.Id, Kaii_Sibu__c = shibu2.Id);
        insert new List<Contact>{ m1, m2 };
        Soudanin_Master__c s1 = new Soudanin_Master__c(SouM_Sodanin_No__c = '9000001', SouM_Sodanin_Name__c = '山田 一郎');
        insert s1;

        insert new List<Juji_Jigyo_Oubo__c>{
            new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyo.Id, Oubo_Kaiin__c = m1.Id, Oubo_Uketuke_No__c = 2),
            new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyo.Id, Oubo_Kaiin__c = m2.Id, Oubo_Uketuke_No__c = 1),
            new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyo.Id, Oubo_Soudanin_Master__c = s1.Id, Oubo_Uketuke_No__c = 3)
        };
    }

    // ==================== ヘルパー ====================
    private static Juj_OubojouhoukensakuModelController.SearchCondition cond() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = new Juj_OubojouhoukensakuModelController.SearchCondition();
        c.jujiJigyoNo = JIGYO_NO;
        c.jujiBasyoNo = BASYO_NO;
        c.jisiNendo = NENDO;
        return c;
    }

    // 画面と同じく JSON 文字列で検索処理を呼び出す
    private static List<Map<String, Object>> search(Juj_OubojouhoukensakuModelController.SearchCondition c) {
        return Juj_OubojouhoukensakuModelController.search(JSON.serialize(c));
    }

    // 各行の登録番号（相談員の場合は相談員番号）
    private static List<String> jujishaNos(List<Map<String, Object>> rows) {
        List<String> nos = new List<String>();
        for (Map<String, Object> row : rows) {
            String torokuNo = (String) row.get('torokuNo');
            nos.add(torokuNo != null ? torokuNo : (String) row.get('sodaninNo'));
        }
        return nos;
    }

    // ==================== 検索対象判定 ====================
    // 条件なしは会員と相談員の両方を受付番号順
    @IsTest
    static void search_noCondition_bothSortedByUketukeNo() {
        List<Map<String, Object>> rows = search(cond());
        Assert.areEqual(new List<String>{ '1000002', '1000001', '9000001' }, jujishaNos(rows));
        Assert.areEqual('佐藤 花子', rows[0].get('name'));
        Assert.isNull(rows[0].get('sodaninNo'), '会員の場合、相談員番号は空白');
        Assert.isNull(rows[2].get('torokuNo'), '相談員の場合、登録番号は空白');
        Assert.areEqual('山田 一郎', rows[2].get('name'));
        Assert.isNotNull(rows[0].get('applicationId'));
        Assert.isNotNull(rows[0].get('createdDate'));
    }

    // 未採番（未設定・0）は先頭（受付番号の昇順）
    @IsTest
    static void search_unnumberedFirst() {
        Soudanin_Master__c s2 = new Soudanin_Master__c(SouM_Sodanin_No__c = '9000002', SouM_Sodanin_Name__c = '鈴木 次郎');
        Soudanin_Master__c s3 = new Soudanin_Master__c(SouM_Sodanin_No__c = '9000003', SouM_Sodanin_Name__c = '鈴木 三郎');
        insert new List<Soudanin_Master__c>{ s2, s3 };
        // マイページからの応募（未採番）：受付番号 未設定・0
        Id jigyoId = [SELECT Id FROM Juji_Jigyo__c LIMIT 1].Id;
        insert new List<Juji_Jigyo_Oubo__c>{
            new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyoId, Oubo_Soudanin_Master__c = s3.Id, Oubo_Uketuke_No__c = 0),
            new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyoId, Oubo_Soudanin_Master__c = s2.Id)
        };
        Assert.areEqual(new List<String>{ '9000002', '9000003', '1000002', '1000001', '9000001' }, jujishaNos(search(cond())));
    }

    // 会員側のみ入力は会員のみ
    @IsTest
    static void search_memberSideOnly_membersOnly() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.torokuNoFrom = '1000001';
        Assert.areEqual(new List<String>{ '1000002', '1000001' }, jujishaNos(search(c)));
    }

    // 支部コードは会員のみ
    @IsTest
    static void search_shibuCode_membersOnly() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.shibuCodeFrom = '002';
        c.shibuCodeTo = '002';
        Assert.areEqual(new List<String>{ '1000002' }, jujishaNos(search(c)));
    }

    // 相談員側のみ入力は相談員のみ
    @IsTest
    static void search_sodaninSideOnly_sodaninsOnly() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.sodaninNoTo = '9999999';
        Assert.areEqual(new List<String>{ '9000001' }, jujishaNos(search(c)));
    }

    // 両側入力はそれぞれの条件のOR
    @IsTest
    static void search_bothSides_or() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.torokuNoFrom = '1000002';
        c.sodaninNoFrom = '9000001';
        Assert.areEqual(new List<String>{ '1000002', '9000001' }, jujishaNos(search(c)));
    }

    // ==================== 受付番号・氏名 ====================
    // 受付番号範囲
    @IsTest
    static void search_uketukeNoRange() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.uketukeNoFrom = 2;
        c.uketukeNoTo = 3;
        Assert.areEqual(new List<String>{ '1000001', '9000001' }, jujishaNos(search(c)));
    }

    // 氏名部分一致は相談員側
    @IsTest
    static void search_namePartialMatch_sodanin() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.name = '一郎';
        Assert.areEqual(new List<String>{ '9000001' }, jujishaNos(search(c)));
    }

    // 氏名部分一致は会員側
    @IsTest
    static void search_namePartialMatch_member() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.name = '太郎';
        Assert.areEqual(new List<String>{ '1000001' }, jujishaNos(search(c)));
    }

    // 氏名部分一致は会員・相談員の両方
    @IsTest
    static void search_namePartialMatch_both() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.name = '山田';
        Assert.areEqual(new List<String>{ '1000001', '9000001' }, jujishaNos(search(c)));
    }

    // 特殊文字
    @IsTest
    static void escapeLike_specialChars() {
        Assert.areEqual('a\\%b\\_c\\\\d', Juj_OubojouhoukensakuModelController.escapeLike('a%b_c\\d'));
    }

    // ==================== getJigyo・getName ====================
    // 事業と場所名を取得
    @IsTest
    static void getJigyo_jigyoAndBasyoName() {
        Map<String, Object> r = Juj_OubojouhoukensakuModelController.getJigyo(JIGYO_NO, BASYO_NO, NENDO);
        Assert.areEqual('テスト場所', r.get('basyoName'));
        Map<String, Object> jigyo = (Map<String, Object>) r.get('jigyo');
        Assert.areEqual('テスト事業', jigyo.get('jigyoName'));
        Assert.areEqual('001', jigyo.get('shibuCode'));
        Assert.areEqual('東支部', jigyo.get('shibuName'), '支部名は Jims_Sibu_Name__c（Name ではない）');
    }

    // キー不足は場所名のみ
    @IsTest
    static void getJigyo_incompleteKey_basyoNameOnly() {
        Map<String, Object> r = Juj_OubojouhoukensakuModelController.getJigyo(null, BASYO_NO, NENDO);
        Assert.areEqual('テスト場所', r.get('basyoName'));
        Assert.isNull(r.get('jigyo'));
    }

    // 名称の取得（画面と同じく従事事業キーを渡す）
    private static String name(String nameType, String code) {
        return Juj_OubojouhoukensakuModelController.getName(nameType, code, JIGYO_NO, BASYO_NO, NENDO);
    }

    // 論理削除された会員：氏名を取得せず、その会員の応募は検索結果に含めない（2026/12/25）
    @IsTest
    static void logicallyDeletedMember_excluded() {
        Integer beforeCount = search(cond()).size();
        Contact m = [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c = '1000001'];
        m.Kaii_Ronri_Sakujyo_Flag__c = true;
        update m;
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_TOROKU, '1000001'), '氏名は取得しないこと');
        Assert.areEqual(beforeCount - 1, search(cond()).size(), 'その会員の応募（1件）のみ除かれること');
    }

    // 登録番号：従事事業の税理士会以外の会員は氏名を取得しない（会員は税理士会の会員に限り共有に関係なく取得。2026/12/22）
    @IsTest
    static void getName_toroku_otherKaiMember_null() {
        Account otherKai = new Account(Name = '別の税理士会', Jims_Sibu_Code__c = '900', Jims_Sibu_Name__c = '別の税理士会',
            Jims_sibu_kubun__c = '0');
        insert otherKai;
        Account otherSibu = new Account(Name = '別の会の支部', Jims_Sibu_Code__c = '901', Jims_Sibu_Name__c = '別の会の支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = otherKai.Id);
        insert otherSibu;
        insert new Contact(Kaii_Toroku_No__c = '1000009', LastName = '別会 三郎', AccountId = otherSibu.Id);
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_TOROKU, '1000009'), '他の税理士会の会員は取得しないこと');
    }

    // 各種名称
    @IsTest
    static void getName_eachType() {
        Assert.areEqual('山田 太郎', name(Juj_OubojouhoukensakuModelController.NAME_TOROKU, '1000001'));
        Assert.areEqual('西支部', name(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '002'), '事務所（支部区分なし・支部名なし）ではなく支部');
        Assert.areEqual('東支部', name(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '001'), '別の会の同じ支部コードではなく、従事事業の税理士会の支部');
        Assert.areEqual('テスト税理士会', name(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '000'), '税理士会自身');
        Assert.areEqual('山田 一郎', name(Juj_OubojouhoukensakuModelController.NAME_SODANIN, '9000001'));
    }

    // 未入力・該当なしはnull
    @IsTest
    static void getName_blankOrNotFound_null() {
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_TOROKU, ''));
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_TOROKU, '9999999'));
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '999'));
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '900'), '別の会の支部コード');
        Assert.isNull(name(Juj_OubojouhoukensakuModelController.NAME_SODANIN, '9999999'));
        Assert.isNull(name('UNKNOWN', '1000001'));
    }

    // 支部名：従事事業が取得できず、ログインユーザの税理士会もない（内部ユーザ）場合は null
    @IsTest
    static void getName_shibuWithoutJigyo_null() {
        Assert.isNull(Juj_OubojouhoukensakuModelController.getName(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '001', null, BASYO_NO, NENDO));
    }

    // 支部名：従事事業が取得できない場合は、ログインユーザ（外部ユーザ）の税理士会の支部から取得（防御用）
    @IsTest
    static void getName_shibuWithoutJigyo_loginUserKai() {
        // ログインユーザの所属税理士会は共通部品（Juj_CommonController.getLoginUserInfo().kaiId）で判定する
        Juj_OubojouhoukensakuModelController.kaiIdForTest = [SELECT Id FROM Account WHERE Name = '近畿税理士会'].Id;
        Assert.areEqual('東支部', Juj_OubojouhoukensakuModelController.getName(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '001', null, null, null));
        Juj_OubojouhoukensakuModelController.kaiIdForTest = [SELECT Id FROM Account WHERE Name = '別の税理士会'].Id;
        Assert.areEqual('別の会の東支部', Juj_OubojouhoukensakuModelController.getName(Juj_OubojouhoukensakuModelController.NAME_SHIBU, '001', null, null, null));
    }

    // 支部コード条件：別の会の同じ支部コードの会員は対象外
    @IsTest
    static void search_shibuCode_otherKaiExcluded() {
        Account otherShibu = [SELECT Id FROM Account WHERE Name = '別の会の支部'];
        Contact m3 = new Contact(Kaii_Toroku_No__c = '1000003', LastName = '別会 次郎', Kaii_Sibu__c = otherShibu.Id);
        insert m3;
        Juji_Jigyo__c jigyo = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :JIGYO_NO];
        insert new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyo.Id, Oubo_Kaiin__c = m3.Id, Oubo_Uketuke_No__c = 4);
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.shibuCodeFrom = '001';
        c.shibuCodeTo = '001';
        Assert.areEqual(new List<String>{ '1000001' }, jujishaNos(search(c)), '同じ会の東支部（001）の会員のみ');
    }

    // ==================== 0件・エラー ====================
    // 事業なしは0件
    @IsTest
    static void search_jigyoNotFound_zeroRows() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.jujiJigyoNo = '9999999';
        Assert.areEqual(0, search(c).size());
    }

    // 事業キー未入力は0件
    @IsTest
    static void search_incompleteKey_zeroRows() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.jisiNendo = null;
        Assert.areEqual(0, search(c).size());
    }

    // 検索結果が最大表示件数を超える場合はエラー（テストデータは3件。最大表示件数を2件にする）
    @IsTest
    static void search_overMaxRows_error() {
        Juj_OubojouhoukensakuModelController.maxRows = 2;
        try {
            search(cond());
            Assert.fail('例外が発生すること');
        } catch (AuraHandledException e) {
            Assert.areEqual(Juj_OubojouhoukensakuModelController.E_TOO_MANY[1], e.getMessage());
        }
    }

    // 検索結果が最大表示件数と同じ場合はエラーにならない
    @IsTest
    static void search_equalMaxRows_ok() {
        Juj_OubojouhoukensakuModelController.maxRows = 3;
        Assert.areEqual(3, search(cond()).size(), '最大表示件数ちょうどは表示すること');
    }

    // 受付番号の範囲逆転はエラー
    @IsTest
    static void search_uketukeNoRangeReversed_error() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.uketukeNoFrom = 3;
        c.uketukeNoTo = 1;
        try {
            search(c);
            Assert.fail('例外が発生すること');
        } catch (AuraHandledException e) {
            Assert.areEqual('受付番号(From)は受付番号(To)以下の値を入力してください。', e.getMessage());
        }
    }

    // 文字列の範囲逆転はエラー
    @IsTest
    static void search_textRangeReversed_error() {
        Juj_OubojouhoukensakuModelController.SearchCondition c = cond();
        c.torokuNoFrom = '2000000';
        c.torokuNoTo = '1000000';
        try {
            search(c);
            Assert.fail('例外が発生すること');
        } catch (AuraHandledException e) {
            Assert.areEqual('登録番号(From)は登録番号(To)以下の値を入力してください。', e.getMessage());
        }
        c = cond();
        c.shibuCodeFrom = '002';
        c.shibuCodeTo = '001';
        try {
            search(c);
            Assert.fail('例外が発生すること');
        } catch (AuraHandledException e) {
            Assert.areEqual('支部コード(From)は支部コード(To)以下の値を入力してください。', e.getMessage());
        }
        c = cond();
        c.sodaninNoFrom = '9000002';
        c.sodaninNoTo = '9000001';
        try {
            search(c);
            Assert.fail('例外が発生すること');
        } catch (AuraHandledException e) {
            Assert.areEqual('相談員番号(From)は相談員番号(To)以下の値を入力してください。', e.getMessage());
        }
    }
}
