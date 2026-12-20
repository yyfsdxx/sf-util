/**
 * Juj_OuboshaMeiboShutsuryokuController のテストクラス
 */
@IsTest
private class Juj_OuboshaMeiboShutsuryokuTest {

    @TestSetup
    static void setup() {
        // 税理士会（本会）：支部の所属税理士会・従事場所マスタの税理士会（従事場所マスタの入力規則で一致が必要）
        // Name は従事場所マスタの税理士会（検索用）（制限付き選択リスト）にトリガで設定されるため、実在の税理士会名とする
        Account kai = new Account(Name = '近畿税理士会', Jims_Sibu_Code__c = '000', Jims_Sibu_Name__c = 'テスト税理士会', Jims_sibu_kubun__c = '0');
        insert kai;
        Account shibu1 = new Account(Name = 'テスト東支部', Jims_Sibu_Code__c = '001', Jims_Sibu_Name__c = '東支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        Account shibu2 = new Account(Name = 'テスト西支部', Jims_Sibu_Code__c = '002', Jims_Sibu_Name__c = '西支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        insert new List<Account>{ shibu1, shibu2 };

        // 従事場所：桁数どおりの番号 2 件と、桁数が短い番号（101）0 埋めの確認用）
        Juji_Basyo_Master__c bs1 = newBasyo('0000000001', '001', kai.Id);
        Juji_Basyo_Master__c bs2 = newBasyo('0000000002', '002', kai.Id);
        Juji_Basyo_Master__c bs3 = newBasyo('101', '001', kai.Id);
        insert new List<Juji_Basyo_Master__c>{ bs1, bs2, bs3 };

        // 従事事業：J3 は桁数が短い番号（99）、J4 は別の年度
        Juji_Jigyo__c j1 = newJigyo('0000001', '2026', '事業1', shibu1.Id, bs1.Id);
        Juji_Jigyo__c j2 = newJigyo('0000002', '2026', '事業2', shibu2.Id, bs2.Id);
        Juji_Jigyo__c j3 = newJigyo('99', '2026', '事業3', shibu1.Id, bs3.Id);
        Juji_Jigyo__c j4 = newJigyo('0000001', '2025', '事業4', shibu1.Id, bs1.Id);
        insert new List<Juji_Jigyo__c>{ j1, j2, j3, j4 };

        // 会員：所属事務所・法人（AccountId）の所属税理士会＝テストの税理士会
        Contact m1 = new Contact(Kaii_Toroku_No__c = '1000001', LastName = '山田', FirstName = '太郎', AccountId = shibu1.Id, Kaii_Sibu__c = shibu1.Id,
            Kaii_Jimusyo_Tel_No__c = '03-0000-0001');
        insert m1;
        Soudanin_Master__c s1 = new Soudanin_Master__c(SouM_Sodanin_No__c = '9000001', SouM_Sodanin_Name__c = '山田 一郎');
        insert s1;

        Juji_Jigyo_Oubo__c o1 = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = j1.Id, Oubo_Kaiin__c = m1.Id, Oubo_Uketuke_No__c = 1);
        Juji_Jigyo_Oubo__c o2 = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = j1.Id, Oubo_Soudanin_Master__c = s1.Id, Oubo_Uketuke_No__c = 2);
        Juji_Jigyo_Oubo__c o3 = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = j2.Id, Oubo_Kaiin__c = m1.Id, Oubo_Uketuke_No__c = 1);
        Juji_Jigyo_Oubo__c o4 = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = j3.Id, Oubo_Kaiin__c = m1.Id, Oubo_Uketuke_No__c = 1);
        Juji_Jigyo_Oubo__c o5 = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = j4.Id, Oubo_Kaiin__c = m1.Id, Oubo_Uketuke_No__c = 1);
        insert new List<Juji_Jigyo_Oubo__c>{ o1, o2, o3, o4, o5 };

        // 応募明細：o1 は同じ日に 2 時間帯（明細 2 件）
        insert new List<Juji_Jigyo_Oubo_Meisai__c>{
            newMeisai(o1, j1.Id, Date.newInstance(2026, 11, 3), 9, 12),
            newMeisai(o1, j1.Id, Date.newInstance(2026, 11, 3), 13, 15),
            newMeisai(o3, j2.Id, Date.newInstance(2026, 11, 10), 10, 11)
        };
    }

    // ==================== ヘルパー ====================
    private static Juji_Basyo_Master__c newBasyo(String no, String sibuCode, Id kaiId) {
        return new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = no, JujM_Juji_Basyo_Name__c = '場所' + no,
            JujM_Sibu_Code__c = sibuCode, JujM_Zeirishikai__c = kaiId);
    }

    // 従事事業（入力規則を満たす値。従事場所の支部コードは事務所・法人と同じ）
    private static Juji_Jigyo__c newJigyo(String no, String nendo, String name, Id shibuId, Id basyoId) {
        return new Juji_Jigyo__c(
            Juji_Juji_Jigyo_No__c = no,
            Juji_Jisi_Nendo__c = nendo,
            Juji_Juji_Jigyo_Name__c = name,
            Juji_Jimusyo_Hojin__c = shibuId,
            Juji_Juji_Basyo_Master__c = basyoId,
            Juji_Syakin_Siharai_Hoho__c = '0', // 謝金無
            Juji_Kotuhi_Siharai_Hoho__c = '0', // 交通費無
            Juji_Internet_Bosyu_Kubun__c = '1', // 募集する
            Juji_Internet_Bosyu_Kikan_From__c = Date.today().addDays(-30),
            Juji_Internet_Bosyu_Kikan_To__c = Date.today().addDays(60),
            Juji_Internet_Bosyu_Taisyo__c = '0' // 限定無し
        );
    }

    private static Juji_Jigyo_Oubo_Meisai__c newMeisai(Juji_Jigyo_Oubo__c oubo, Id jigyoId, Date kanoDate, Integer startHour, Integer endHour) {
        return new Juji_Jigyo_Oubo_Meisai__c(
            Oubo_Meisa_Juji_Jigyo_Oubo__c = oubo.Id,
            Oubo_Meisa_Juji_Jigyo__c = jigyoId,
            Oubo_Meisa_Juji_Kano_Nengapi__c = kanoDate,
            Oubo_Meisai_Kaisi_Jikoku__c = Time.newInstance(startHour, 0, 0, 0),
            Oubo_Meisai_Syuryo_Jikoku__c = Time.newInstance(endHour, 0, 0, 0)
        );
    }

    // 抽出条件（実施年度のみ。その他は空）
    private static Map<String, String> params(String nendoStart, String nendoEnd) {
        return new Map<String, String>{
            'nendoStart' => nendoStart, 'nendoEnd' => nendoEnd,
            'jigyoStart' => '', 'jigyoEnd' => '',
            'bashoStart' => '', 'bashoEnd' => '',
            'shibuStart' => '', 'shibuEnd' => ''
        };
    }

    // 取得した応募の従事事業名（重複なし・昇順）
    private static List<String> jigyoNames(List<Juji_Jigyo_Oubo__c> rows) {
        Set<String> names = new Set<String>();
        for (Juji_Jigyo_Oubo__c r : rows) {
            names.add(r.Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_Name__c);
        }
        List<String> sorted = new List<String>(names);
        sorted.sort();
        return sorted;
    }

    // ==================== CSV出力 ====================
    // 実施年度のみ：その年度の応募すべて
    @IsTest
    static void getCsvDataChunk_nendoOnly() {
        List<Juji_Jigyo_Oubo__c> rows = Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2026', '2026'), null);
        Assert.areEqual(4, rows.size());
        Assert.areEqual(new List<String>{ '事業1', '事業2', '事業3' }, jigyoNames(rows));
        Assert.areEqual(5, Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2025', '2026'), null).size());
    }

    // 従事事業No.：0 埋めして比較する（2〜0000099 は 0000002・0000099）
    @IsTest
    static void getCsvDataChunk_jigyoRangePadded() {
        Map<String, String> p = params('2026', '2026');
        p.put('jigyoStart', '2');
        p.put('jigyoEnd', '0000099');
        Assert.areEqual(new List<String>{ '事業2', '事業3' }, jigyoNames(Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(p, null)));
    }

    // 従事場所No.：0 埋めして比較する
    // 2〜101 は 0000000002〜0000000101 → bs2（0000000002）・bs3（101→0000000101）。0 埋めしないと '101' ＜ '2' で bs3 が外れる
    // 1〜1 は bs1（0000000001）のみ
    @IsTest
    static void getCsvDataChunk_bashoRangePadded() {
        Map<String, String> p = params('2026', '2026');
        p.put('bashoStart', '2');
        p.put('bashoEnd', '101');
        Assert.areEqual(new List<String>{ '事業2', '事業3' }, jigyoNames(Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(p, null)));
        p.put('bashoStart', '1');
        p.put('bashoEnd', '1');
        Assert.areEqual(new List<String>{ '事業1' }, jigyoNames(Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(p, null)));
    }

    // 支部コード：事業の支部で判定。From のみ・To のみも可
    @IsTest
    static void getCsvDataChunk_shibuRange() {
        Map<String, String> p = params('2026', '2026');
        p.put('shibuStart', '2');
        Assert.areEqual(new List<String>{ '事業2' }, jigyoNames(Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(p, null)));
        p = params('2026', '2026');
        p.put('shibuEnd', '001');
        Assert.areEqual(new List<String>{ '事業1', '事業3' }, jigyoNames(Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(p, null)));
    }

    // 2 回目以降の取得：前回の最後の Id より後
    @IsTest
    static void getCsvDataChunk_afterLastRecordId() {
        List<Juji_Jigyo_Oubo__c> all = Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2026', '2026'), null);
        List<Juji_Jigyo_Oubo__c> rest = Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2026', '2026'), all[0].Id);
        Assert.areEqual(all.size() - 1, rest.size());
        Assert.areEqual(0, Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2026', '2026'), all[all.size() - 1].Id).size());
    }

    // 該当なし・実施年度が空は 0 件
    @IsTest
    static void getCsvDataChunk_noData() {
        Assert.areEqual(0, Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2030', '2030'), null).size());
        Assert.areEqual(0, Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('', '2026'), null).size());
    }

    // ==================== 会員（共有を無視して取得）====================
    // 所属税理士会があるユーザ：同じ税理士会の会員の情報を取得する（CSV出力・CSV出力（従事可能日））
    @IsTest
    static void members_sameKai() {
        Juj_OuboshaMeiboShutsuryokuController.kaiIdForTest = [SELECT Id FROM Account WHERE Name = '近畿税理士会'].Id;
        for (Juji_Jigyo_Oubo__c r : Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2026', '2026'), null)) {
            if (r.Oubo_Kaiin__c != null) {
                Assert.areEqual('山田', r.Oubo_Kaiin__r.LastName);
                Assert.areEqual('03-0000-0001', r.Oubo_Kaiin__r.Kaii_Jimusyo_Tel_No__c);
                Assert.areEqual('001', r.Oubo_Kaiin__r.Kaii_Sibu_Code__c);
            } else {
                Assert.areEqual('山田 一郎', r.Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c);
            }
        }
        for (Juji_Jigyo_Oubo_Meisai__c r : Juj_OuboshaMeiboShutsuryokuController.getCsvKanoNichiChunk(params('2026', '2026'), null)) {
            Assert.areEqual('太郎', r.Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.FirstName);
        }
    }

    // 別の税理士会のユーザ：共有を無視した取得は行わない（共有に従って取得した値のまま）
    @IsTest
    static void members_otherKai() {
        Account otherKai = new Account(Name = '東京税理士会', Jims_Sibu_Code__c = '000', Jims_Sibu_Name__c = '別の税理士会', Jims_sibu_kubun__c = '0');
        insert otherKai;
        Juj_OuboshaMeiboShutsuryokuController.kaiIdForTest = otherKai.Id;
        List<Juji_Jigyo_Oubo__c> rows = Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk(params('2026', '2026'), null);
        Assert.areEqual(4, rows.size());
    }

    // ==================== CSV出力（従事可能日）====================
    // 明細ごとに取得（同じ日のまとめは LWC）。応募の Id を返す
    @IsTest
    static void getCsvKanoNichiChunk_meisai() {
        List<Juji_Jigyo_Oubo_Meisai__c> rows = Juj_OuboshaMeiboShutsuryokuController.getCsvKanoNichiChunk(params('2026', '2026'), null);
        Assert.areEqual(3, rows.size());
        for (Juji_Jigyo_Oubo_Meisai__c r : rows) {
            Assert.isNotNull(r.Oubo_Meisa_Juji_Jigyo_Oubo__c);
        }
        Map<String, String> p = params('2026', '2026');
        p.put('shibuStart', '002');
        p.put('shibuEnd', '002');
        rows = Juj_OuboshaMeiboShutsuryokuController.getCsvKanoNichiChunk(p, null);
        Assert.areEqual(1, rows.size());
        Assert.areEqual(Date.newInstance(2026, 11, 10), rows[0].Oubo_Meisa_Juji_Kano_Nengapi__c);
        Assert.areEqual(0, Juj_OuboshaMeiboShutsuryokuController.getCsvKanoNichiChunk(p, rows[0].Id).size());
        Assert.areEqual(0, Juj_OuboshaMeiboShutsuryokuController.getCsvKanoNichiChunk(params('2030', '2030'), null).size());
    }

    // ==================== データ存在チェック ====================
    @IsTest
    static void existsCsvData() {
        Assert.isTrue(Juj_OuboshaMeiboShutsuryokuController.existsCsvData(params('2026', '2026'), false));
        Assert.isTrue(Juj_OuboshaMeiboShutsuryokuController.existsCsvData(params('2026', '2026'), true));
        // 2025 年度は応募あり・応募明細なし
        Assert.isTrue(Juj_OuboshaMeiboShutsuryokuController.existsCsvData(params('2025', '2025'), false));
        Assert.isFalse(Juj_OuboshaMeiboShutsuryokuController.existsCsvData(params('2025', '2025'), true));
        // 該当する従事事業なし
        Assert.isFalse(Juj_OuboshaMeiboShutsuryokuController.existsCsvData(params('2030', '2030'), false));
    }

    // ==================== 0 埋め・範囲判定 ====================
    @IsTest
    static void padAndInRange() {
        Assert.areEqual('0000099', Juj_OuboshaMeiboShutsuryokuController.pad('99', 7));
        Assert.areEqual('0000099', Juj_OuboshaMeiboShutsuryokuController.pad(' 99 ', 7));
        Assert.areEqual('', Juj_OuboshaMeiboShutsuryokuController.pad(null, 7));
        Assert.isTrue(Juj_OuboshaMeiboShutsuryokuController.inRange('99', '2', '0000099', 7));
        Assert.isFalse(Juj_OuboshaMeiboShutsuryokuController.inRange('99', '100', '', 7));
        Assert.isFalse(Juj_OuboshaMeiboShutsuryokuController.inRange('99', '', '98', 7));
        Assert.isTrue(Juj_OuboshaMeiboShutsuryokuController.inRange('99', '', '', 7));
        Assert.isFalse(Juj_OuboshaMeiboShutsuryokuController.inRange(null, '1', '', 7), '値が空で条件ありは対象外');
    }
}
