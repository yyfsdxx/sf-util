/**
 * Juj_JigyoCsvCheckController のテストクラス
 * ※ エラーは「ファイル:行番号:チェック No.」の集合で検証する。
 */
@IsTest
private class Juj_JigyoCsvCheckControllerTest {
    private static final String JIGYO_NO = '0000001';
    private static final String OTHER_JIGYO_NO = '0000002';
    private static final String NEW_JIGYO_NO = '0000009';
    private static final String BASYO_NO = '0000000001';
    private static final String WRONG_BASYO_NO = '9999999999';
    private static final String NENDO = '2026';
    private static final String SIBU_CODE = '001';
    private static final String MEMBER_NO = '1234567';
    private static final String SODANIN_NO = '9654321'; // 9 で始まる 7 桁＝相談員（D-16）
    private static final String WRONG_NO = '1999999'; // 存在しない会員番号（9 で始まる 7 桁は相談員番号のため使わない）
    private static final String DAY1 = '20261101';
    private static final String DAY2 = '20261102';
    private static final String DAY3 = '20261103';
    private static final String USER_JIMUKYOKU = 'JIMUKYOKU';
    private static final String USER_SIBU = 'SIBU';
    // 時間帯（D-55）：既存データ・取込データとも 09:00～17:00（従事場所マスタも同じ）
    private static final Time START_TIME = Time.newInstance(9, 0, 0, 0);
    private static final Time END_TIME = Time.newInstance(17, 0, 0, 0);
    private static final Set<String> TIMED_FILES = new Set<String>{ 'ouboMeisai', 'wariate', 'jisseki' };

    @TestSetup
    static void setup() {
        // 税理士会（本会）：支部の所属税理士会・従事場所マスタの税理士会（従事場所マスタのトリガで一致が必要。12/13）
        // Name は従事場所マスタの税理士会（検索用）（制限付き選択リスト）にトリガで設定されるため、実在の税理士会名とする
        // 支部コードは設定しない（querySibus_kai の件数に影響するため）
        Account kai = new Account(Name = '近畿税理士会', Jims_Sibu_Name__c = 'テスト税理士会', Jims_sibu_kubun__c = '0');
        insert kai;
        Account shibu = new Account(Name = 'テスト支部', Jims_Sibu_Code__c = SIBU_CODE, Jims_Sibu_Name__c = 'テスト支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        insert shibu;
        Juji_Basyo_Master__c basyo = new Juji_Basyo_Master__c(
            JujM_Juji_Basyo_No__c = BASYO_NO,
            JujM_Juji_Basyo_Name__c = 'テスト場所',
            JujM_Sibu_Code__c = SIBU_CODE,
            JujM_Zeirishikai__c = kai.Id,
            JujM_Kaisi_Jikan__c = '0900', // 明細の時間帯を省略した場合の時間帯（D-55）
            JujM_Syuryo_Jikan__c = '1700'
        );
        insert basyo;
        insert new List<Juji_Jigyo__c>{ newJigyo(JIGYO_NO, basyo.Id, shibu.Id), newJigyo(OTHER_JIGYO_NO, basyo.Id, shibu.Id) };
        insert new Contact(Kaii_Toroku_No__c = MEMBER_NO, LastName = 'テスト 太郎', AccountId = shibu.Id);
        insert new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NO, SouM_Sodanin_Name__c = '相談 花子', SouM_Kojin_Hojin_Kubun__c = '個人');

        Id jigyoId = jigyo(JIGYO_NO).Id;
        // 既存の明細：DAY1（募集人数 1）
        insert new Juji_Jigyo_Meisai__c(
            Juji_Meisai_Juji_Jigyo__c = jigyoId,
            Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 1),
            Juji_Meisai_Bosyu_Ninzu__c = 1,
            Juji_Meisai_Kaisi_Jikoku__c = START_TIME,
            Juji_Meisai_Syuryo_Jikoku__c = END_TIME
        );
        // 既存の応募・応募明細：会員、DAY1
        Juji_Jigyo_Oubo__c oubo = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyoId, Oubo_Kaiin__c = member().Id, Oubo_Uketuke_No__c = 1);
        insert oubo;
        insert new Juji_Jigyo_Oubo_Meisai__c(
            Oubo_Meisa_Juji_Jigyo_Oubo__c = oubo.Id,
            Oubo_Meisa_Juji_Jigyo__c = jigyoId,
            Oubo_Meisa_Juji_Kano_Nengapi__c = Date.newInstance(2026, 11, 1),
            Oubo_Meisai_Kaisi_Jikoku__c = START_TIME,
            Oubo_Meisai_Syuryo_Jikoku__c = END_TIME
        );
        // 既存の割当：会員、DAY1、仮割当（この事業）／会員、DAY2（他の事業）
        insert new List<Juji_Jigyo_Wariate__c>{
            new Juji_Jigyo_Wariate__c(
                Wari_Juji_Jigyo__c = jigyoId,
                Wari_Kaiin__c = member().Id,
                Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 1),
                Wari_Wriate_Flag__c = '1',
                Wari_Kaisi_Jikoku__c = START_TIME,
                Wari_Syuryo_Jikoku__c = END_TIME
            ),
            new Juji_Jigyo_Wariate__c(
                Wari_Juji_Jigyo__c = jigyo(OTHER_JIGYO_NO).Id,
                Wari_Kaiin__c = member().Id,
                Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 2),
                Wari_Kaisi_Jikoku__c = START_TIME,
                Wari_Syuryo_Jikoku__c = END_TIME
            )
        };
    }

    private static Juji_Jigyo__c newJigyo(String jigyoNo, Id basyoId, Id shibuId) {
        return new Juji_Jigyo__c(
            Juji_Juji_Jigyo_No__c = jigyoNo,
            Juji_Juji_Basyo_Master__c = basyoId,
            Juji_Jisi_Nendo__c = NENDO,
            Juji_Juji_Jigyo_Name__c = 'テスト事業',
            Juji_Syakin_Siharai_Hoho__c = '0',
            Juji_Kotuhi_Siharai_Hoho__c = '0',
            // 従事事業の入力規則を満たす値（応募のテストと同じ）
            Juji_Internet_Bosyu_Kubun__c = '1',
            Juji_Internet_Bosyu_Kikan_From__c = Date.today().addDays(-30),
            Juji_Internet_Bosyu_Kikan_To__c = Date.today().addDays(60),
            Juji_Internet_Bosyu_Taisyo__c = '0',
            Juji_Jimusyo_Hojin__c = shibuId,
            Juji_Sakusei_Sibu_Code__c = '000',
            Juji_Sibu_User_Sosa__c = '2',
            Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = '1'
        );
    }

    // ==================== ヘルパー ====================

    private static Juji_Jigyo__c jigyo(String jigyoNo) {
        return [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :jigyoNo LIMIT 1];
    }

    private static Contact member() {
        return [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c = :MEMBER_NO LIMIT 1];
    }

    /** 1 行（事業キーは jigyoNo・BASYO_NO・NENDO） */
    private static Juj_JigyoCsvCheckController.RowData row(String fileKey, Integer lineNo, String jigyoNo, Map<String, String> data) {
        Juj_JigyoCsvCheckController.RowData r = new Juj_JigyoCsvCheckController.RowData();
        r.fileKey = fileKey;
        r.lineNo = lineNo;
        r.data = data.clone();
        r.data.put('jigyoNo', jigyoNo);
        if (!r.data.containsKey('basyoNo')) {
            r.data.put('basyoNo', BASYO_NO);
        }
        r.data.put('nendo', NENDO);
        if (TIMED_FILES.contains(fileKey) && !r.data.containsKey('kaisiJikoku')) {
            r.data.put('kaisiJikoku', '0900');
            r.data.put('syuryoJikoku', '1700');
        }
        return r;
    }

    /**
     * 1 事業分の取込データ。LWC（toCategory2Jigyo）と同じく、同じ事業の取込データとの関連を全行から求めて
     * 事業の hasCsv～・行の csv～ に設定する
     */
    private static Juj_JigyoCsvCheckController.JigyoData jigyoData(String jigyoNo, List<Juj_JigyoCsvCheckController.RowData> rows) {
        Map<String, String> meisaiJikantai = new Map<String, String>(); // 実施年月日 → 時間帯（LWC の toJikantaiText と同じ）
        Map<String, Map<String, Integer>> flaggedCount = new Map<String, Map<String, Integer>>(); // 従事年月日 → 時間帯 → 件数
        Set<String> ouboNos = new Set<String>();
        Set<String> ouboMeisaiNos = new Set<String>();
        Set<String> jissekiKeys = new Set<String>();
        Map<String, String> csvJigyo = null;
        for (Juj_JigyoCsvCheckController.RowData r : rows) {
            Map<String, String> d = r.data;
            if (r.fileKey == 'jigyo') {
                csvJigyo = d.clone();
            } else if (r.fileKey == 'meisai') {
                meisaiJikantai.put(d.get('jisiNengapi'), jikantaiText(d));
            } else if (r.fileKey == 'oubo') {
                ouboNos.add(d.get('torokuNo'));
            } else if (r.fileKey == 'ouboMeisai') {
                ouboMeisaiNos.add(d.get('torokuNo'));
            } else if (r.fileKey == 'wariate' && (d.get('wariFlag') == '1' || d.get('kakuteiFlag') == '1')) {
                String day = d.get('jujiNengapi');
                if (!flaggedCount.containsKey(day)) {
                    flaggedCount.put(day, new Map<String, Integer>());
                }
                Map<String, Integer> bySlot = flaggedCount.get(day);
                String slot = slotOf(d);
                bySlot.put(slot, (bySlot.containsKey(slot) ? bySlot.get(slot) : 0) + 1);
            } else if (r.fileKey == 'jisseki') {
                jissekiKeys.add(d.get('torokuNo') + '|' + d.get('jujiNengapi') + '|' + slotOf(d));
            }
        }
        for (Juj_JigyoCsvCheckController.RowData r : rows) {
            Map<String, String> d = r.data;
            if (r.fileKey == 'meisai') {
                List<String> parts = new List<String>();
                Map<String, Integer> bySlot = flaggedCount.get(d.get('jisiNengapi'));
                if (bySlot != null) {
                    for (String slot : bySlot.keySet()) {
                        parts.add(slot + ':' + bySlot.get(slot));
                    }
                }
                r.csvFlaggedBySlot = String.join(parts, ';');
            } else if (r.fileKey == 'oubo') {
                r.csvHasOuboMeisai = ouboMeisaiNos.contains(d.get('torokuNo'));
            } else if (r.fileKey == 'ouboMeisai') {
                r.csvHasOubo = ouboNos.contains(d.get('torokuNo'));
                r.csvHasMeisai = meisaiJikantai.containsKey(d.get('jujiKanoBi'));
                r.csvMeisaiJikantai = meisaiJikantai.get(d.get('jujiKanoBi'));
            } else if (r.fileKey == 'wariate') {
                String day = d.get('jujiNengapi');
                r.csvHasMeisai = meisaiJikantai.containsKey(day);
                r.csvMeisaiJikantai = meisaiJikantai.get(day);
                Map<String, Integer> bySlot = flaggedCount.get(day);
                r.csvFlaggedCount = bySlot != null && bySlot.containsKey(slotOf(d)) ? bySlot.get(slotOf(d)) : 0;
                r.csvHasJisseki = jissekiKeys.contains(d.get('torokuNo') + '|' + day + '|' + slotOf(d));
            } else if (r.fileKey == 'jisseki') {
                r.csvHasMeisai = meisaiJikantai.containsKey(d.get('jujiNengapi'));
                r.csvMeisaiJikantai = meisaiJikantai.get(d.get('jujiNengapi'));
            }
        }
        Juj_JigyoCsvCheckController.JigyoData j = new Juj_JigyoCsvCheckController.JigyoData();
        j.jigyoNo = jigyoNo;
        j.basyoNo = rows[0].data.get('basyoNo');
        j.nendo = NENDO;
        j.rows = rows;
        j.hasCsvJigyo = csvJigyo != null;
        j.hasCsvMeisai = !meisaiJikantai.isEmpty();
        j.csvJigyoFlags = csvJigyo;
        return j;
    }

    private static String slotOf(Map<String, String> d) {
        return d.get('kaisiJikoku') + '-' + d.get('syuryoJikoku');
    }

    /** 明細の時間帯（LWC の toJikantaiText と同じ）：実施時間帯 → 開始・終了時間 → DEFAULT:募集人数 */
    private static String jikantaiText(Map<String, String> d) {
        if (String.isNotBlank(d.get('jisiJikantai'))) {
            return d.get('jisiJikantai');
        }
        if (String.isNotBlank(d.get('kaisiJikoku')) && String.isNotBlank(d.get('syuryoJikoku'))) {
            return d.get('kaisiJikoku') + '-' + d.get('syuryoJikoku') + ':' + d.get('bosyuNinzu');
        }
        return 'DEFAULT:' + d.get('bosyuNinzu');
    }

    /** 事業の一部の行だけを持つリクエスト（hasCsv～・csv～ は全行から求めた値のまま） */
    private static Juj_JigyoCsvCheckController.JigyoData part(Juj_JigyoCsvCheckController.JigyoData whole, Set<String> fileKeys) {
        Juj_JigyoCsvCheckController.JigyoData j = new Juj_JigyoCsvCheckController.JigyoData();
        j.jigyoNo = whole.jigyoNo;
        j.basyoNo = whole.basyoNo;
        j.nendo = whole.nendo;
        j.hasCsvJigyo = whole.hasCsvJigyo;
        j.hasCsvMeisai = whole.hasCsvMeisai;
        j.csvJigyoFlags = whole.csvJigyoFlags;
        j.rows = new List<Juj_JigyoCsvCheckController.RowData>();
        for (Juj_JigyoCsvCheckController.RowData r : whole.rows) {
            if (fileKeys.contains(r.fileKey)) {
                j.rows.add(r);
            }
        }
        return j;
    }

    /** 1 事業分をチェックし、「ファイル:行番号:チェック No.」の集合を返す */
    private static Set<String> check(String jigyoNo, List<Juj_JigyoCsvCheckController.RowData> rows, String userType) {
        Test.startTest();
        List<Juj_JigyoCsvCheckController.CheckError> errors = Juj_JigyoCsvCheckController.check(
            new List<Juj_JigyoCsvCheckController.JigyoData>{ jigyoData(jigyoNo, rows) },
            userType,
            '002'
        );
        Test.stopTest();
        Set<String> result = new Set<String>();
        for (Juj_JigyoCsvCheckController.CheckError e : errors) {
            result.add(e.fileKey + ':' + e.lineNo + ':' + e.checkNo);
        }
        return result;
    }

    // ==================== テスト ====================

    // 事業なし・空リストはエラーなし
    @IsTest
    static void check_empty_noError() {
        Assert.areEqual(0, Juj_JigyoCsvCheckController.check(null, USER_JIMUKYOKU, '000').size(), 'null');
        Assert.areEqual(
            0,
            Juj_JigyoCsvCheckController.check(new List<Juj_JigyoCsvCheckController.JigyoData>(), USER_JIMUKYOKU, '000').size(),
            '空'
        );
    }

    // 従事事業：支部コード・従事場所No がマスタにない（No.21・22）、子は従事場所No がない（No.28）・登録番号がない（No.45・58・66・86）
    @IsTest
    static void check_mastersNotFound() {
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'basyoNo' => WRONG_BASYO_NO, 'sibuCode' => '999' }),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'basyoNo' => WRONG_BASYO_NO, 'jisiNengapi' => DAY1, 'bosyuNinzu' => '1' }),
                row('oubo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'basyoNo' => WRONG_BASYO_NO, 'torokuNo' => WRONG_NO, 'kaiinKubun' => '1' }),
                row('ouboMeisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'basyoNo' => WRONG_BASYO_NO, 'torokuNo' => WRONG_NO, 'jujiKanoBi' => DAY1 }),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'basyoNo' => WRONG_BASYO_NO, 'torokuNo' => WRONG_NO, 'jujiNengapi' => DAY1 }),
                row('jisseki', 2, NEW_JIGYO_NO, new Map<String, String>{ 'basyoNo' => WRONG_BASYO_NO, 'torokuNo' => WRONG_NO, 'jujiNengapi' => DAY1, 'oyaNo' => WRONG_NO })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('jigyo:2:21'), '支部コード');
        Assert.isTrue(result.contains('jigyo:2:22'), '従事場所No');
        Assert.isTrue(result.contains('meisai:2:28'), '明細 従事場所No');
        Assert.isFalse(result.contains('meisai:2:40'), '従事場所マスタが取得できないため No.40（時間帯）は判定しない（1 つの原因で 1 件）');
        Assert.isFalse(result.contains('ouboMeisai:2:60'), '明細の時間帯が求められないため 時間帯の No.60 は判定しない');
        Assert.isFalse(result.contains('wariate:2:69'), '同上 No.69');
        Assert.isFalse(result.contains('jisseki:2:92'), '同上 No.92');
        Assert.isTrue(result.contains('oubo:2:45'), '応募 登録番号');
        Assert.isTrue(result.contains('ouboMeisai:2:58'), '応募明細 登録番号');
        Assert.isTrue(result.contains('wariate:2:66'), '割当 登録番号');
        Assert.isTrue(result.contains('jisseki:2:86'), '実績 登録番号');
        Assert.isTrue(result.contains('jisseki:2:88'), '親税理士番号');
        Assert.isFalse(result.contains('meisai:2:29'), '取込データに従事事業があるため親あり');
    }

    // No.21：支部区分のない Account（事務所・法人）・有効期間外の支部は 支部として扱わない（D-41・D-52）
    @IsTest
    static void check_sibuKubunAndYukoKikan() {
        insert new List<Account>{
            new Account(Name = 'テスト事務所', Jims_Sibu_Code__c = '201'), // 支部区分なし
            new Account(Name = '廃止支部', Jims_Sibu_Code__c = '202', Jims_sibu_kubun__c = '2', Jims_Yuko_Kikan_To__c = Date.today().addDays(-1)),
            new Account(Name = '未来の支部', Jims_Sibu_Code__c = '203', Jims_sibu_kubun__c = '2', Jims_Yuko_Kikan_From__c = Date.today().addDays(1)),
            new Account(Name = '有効な支部', Jims_Sibu_Code__c = '204', Jims_sibu_kubun__c = '2', Jims_Yuko_Kikan_From__c = Date.today(), Jims_Yuko_Kikan_To__c = Date.today())
        };
        // 行番号 2～5 ＝ 支部コード 201～204
        List<Juj_JigyoCsvCheckController.JigyoData> jigyoList = new List<Juj_JigyoCsvCheckController.JigyoData>();
        Integer lineNo = 2;
        for (String code : new List<String>{ '201', '202', '203', '204' }) {
            String jigyoNo = '0000' + code;
            jigyoList.add(jigyoData(jigyoNo, new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', lineNo++, jigyoNo, new Map<String, String>{ 'sibuCode' => code })
            }));
        }
        Test.startTest();
        Set<String> result = toKeys(Juj_JigyoCsvCheckController.check(jigyoList, USER_JIMUKYOKU, '000'));
        Test.stopTest();
        Assert.isTrue(result.contains('jigyo:2:21'), '支部区分なし（事務所・法人）');
        Assert.isTrue(result.contains('jigyo:3:21'), '有効期間TO が過去');
        Assert.isTrue(result.contains('jigyo:4:21'), '有効期間FROM が未来');
        Assert.isFalse(result.contains('jigyo:5:21'), '有効期間内（当日を含む）');
    }

    // 取込ユーザの会：支部は 所属税理士会、本会は自身、Account なしは null
    @IsTest
    static void resolveKaiId() {
        Account kai = new Account(Name = 'A税理士会', Jims_sibu_kubun__c = '0');
        insert kai;
        Account shibu = new Account(Name = 'A支部', Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        insert shibu;
        Assert.areEqual(kai.Id, Juj_JigyoCsvCheckController.resolveKaiId(shibu.Id), '支部ユーザ');
        Assert.areEqual(kai.Id, Juj_JigyoCsvCheckController.resolveKaiId(kai.Id), '本会ユーザ');
        Assert.isNull(Juj_JigyoCsvCheckController.resolveKaiId(null), 'Account なし');
    }

    // 支部コードで 事務所・法人 を検索するとき、取込ユーザの会（本会自身・所属税理士会がその会）に絞る（支部コードは会ごとの番号）
    @IsTest
    static void querySibus_kai() {
        Account kaiA = new Account(Name = 'A税理士会', Jims_Sibu_Code__c = '000', Jims_sibu_kubun__c = '0');
        Account kaiB = new Account(Name = 'B税理士会', Jims_Sibu_Code__c = '000', Jims_sibu_kubun__c = '0');
        insert new List<Account>{ kaiA, kaiB };
        Account sibuA = new Account(Name = 'A支部', Jims_Sibu_Code__c = '301', Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kaiA.Id);
        Account sibuB = new Account(Name = 'B支部', Jims_Sibu_Code__c = '301', Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kaiB.Id);
        insert new List<Account>{ sibuA, sibuB };
        Set<String> codes = new Set<String>{ '000', '301' };

        Set<Id> ids = new Map<Id, Account>(Juj_JigyoCsvCheckController.querySibus(codes, kaiA.Id)).keySet();
        Assert.areEqual(new Set<Id>{ kaiA.Id, sibuA.Id }, ids, 'A の会：本会自身と A の支部のみ');
        Assert.areEqual(4, Juj_JigyoCsvCheckController.querySibus(codes, null).size(), '会が分からない場合は絞らない');
    }

    // 会員の会（B-31）：転会すると会ごとに同じ登録番号の Contact がある。従事事業の会（従事場所マスタの税理士会）の Contact を使う
    @IsTest
    static void queryMembers_kai() {
        Account kaiA = new Account(Name = 'A税理士会', Jims_sibu_kubun__c = '0');
        Account kaiB = new Account(Name = 'B税理士会', Jims_sibu_kubun__c = '0');
        insert new List<Account>{ kaiA, kaiB };
        Account sibuA = new Account(Name = 'A支部', Jims_Sibu_Code__c = '301', Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kaiA.Id);
        Account sibuB = new Account(Name = 'B支部', Jims_Sibu_Code__c = '301', Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kaiB.Id);
        insert new List<Account>{ sibuA, sibuB };
        Contact oldA = new Contact(Kaii_Toroku_No__c = '7770001', LastName = '転会 太郎', AccountId = sibuA.Id); // 転会元（退会）
        Contact newB = new Contact(Kaii_Toroku_No__c = '7770001', LastName = '転会 太郎', AccountId = sibuB.Id); // 転会先
        Contact deletedB = new Contact(Kaii_Toroku_No__c = '7770001', LastName = '転会 太郎', AccountId = sibuB.Id, Kaii_Ronri_Sakujyo_Flag__c = true); // 論理削除
        Database.DMLOptions allowDup = new Database.DMLOptions();
        allowDup.DuplicateRuleHeader.allowSave = true; // 重複ルール（同じ登録番号）でも登録する
        allowDup.OptAllOrNone = true;
        Database.insert(new List<Contact>{ deletedB, oldA, newB }, allowDup);
        Set<String> nos = new Set<String>{ '7770001' };

        List<Juji_Basyo_Master__c> basyosB = new List<Juji_Basyo_Master__c>{ new Juji_Basyo_Master__c(JujM_Zeirishikai__c = kaiB.Id) };
        Set<Id> kaiIds = Juj_JigyoCsvCheckController.jigyoKaiIds(basyosB, kaiA.Id);
        Assert.areEqual(new Set<Id>{ kaiB.Id }, kaiIds, '従事場所の税理士会を優先する');
        List<Contact> found = Juj_JigyoCsvCheckController.queryMembers(nos, kaiIds);
        Assert.areEqual(1, found.size(), '論理削除された会員は除く');
        Assert.areEqual(newB.Id, found[0].Id, 'B の会の事業：転会先（B）の Contact');

        Set<Id> kaiIdsA = Juj_JigyoCsvCheckController.jigyoKaiIds(new List<Juji_Basyo_Master__c>{ new Juji_Basyo_Master__c() }, kaiA.Id);
        Assert.areEqual(new Set<Id>{ kaiA.Id }, kaiIdsA, '従事場所に税理士会がない場合は取込ユーザの会');
        Assert.areEqual(oldA.Id, Juj_JigyoCsvCheckController.queryMembers(nos, kaiIdsA)[0].Id, 'A の会の事業：転会元（A）の Contact');
        Assert.areEqual(2, Juj_JigyoCsvCheckController.queryMembers(nos, new Set<Id>()).size(), '会が分からない場合は会で絞らない');
    }

    private static Set<String> toKeys(List<Juj_JigyoCsvCheckController.CheckError> errors) {
        Set<String> result = new Set<String>();
        for (Juj_JigyoCsvCheckController.CheckError e : errors) {
            result.add(e.fileKey + ':' + e.lineNo + ':' + e.checkNo);
        }
        return result;
    }

    // 親の従事事業がない（No.29）
    @IsTest
    static void check_parentNotFound() {
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY1, 'bosyuNinzu' => '1' })
            },
            USER_JIMUKYOKU
        );
        Assert.areEqual(new Set<String>{ 'meisai:2:29' }, result, '従事事業なし');
    }

    // 既存データとの重複（No.24・38・47・61・68）、割当・実績の登録済み（No.62）、募集人数超過（No.39・72）
    @IsTest
    static void check_existingDuplicates() {
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                row('meisai', 2, JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY1, 'bosyuNinzu' => '1' }),
                row('oubo', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'uketukeNo' => '1', 'kaiinKubun' => '1', 'yobiMon' => '1' }),
                row('oubo', 3, JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'uketukeNo' => '1', 'kaiinKubun' => '2', 'yobiMon' => '1' }),
                row('ouboMeisai', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY1 }),
                row('wariate', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'wariFlag' => '1' })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('jigyo:2:24'), '従事事業 重複');
        Assert.isFalse(result.contains('jigyo:2:21'), '支部コードあり');
        Assert.isFalse(result.contains('jigyo:2:23'), '支部コード一致');
        Assert.isTrue(result.contains('meisai:2:38'), '明細 重複');
        Assert.isTrue(result.contains('meisai:2:39'), '明細 募集人数超過（既存 1 件＋取込 1 件 ＞ 1）');
        Assert.isTrue(result.contains('oubo:2:47'), '応募 重複');
        Assert.isFalse(result.contains('oubo:2:49'), '曜日フラグあり');
        Assert.isFalse(result.contains('oubo:2:48'), '受付番号：同じ従事者の応募は No.48 ではない（No.47）');
        Assert.isTrue(result.contains('oubo:3:48'), '受付番号：他の従事者の応募と重複');
        Assert.isFalse(result.contains('oubo:3:45'), '相談員（9 で始まる 7 桁）は相談員マスタで見つかる');
        Assert.isTrue(result.contains('ouboMeisai:2:61'), '応募明細 重複');
        Assert.isTrue(result.contains('ouboMeisai:2:62'), '割当登録済み');
        Assert.isTrue(result.contains('wariate:2:68'), '割当 重複');
        Assert.isTrue(result.contains('wariate:2:72'), '割当 募集人数超過');
    }

    // 会員区分の組み合わせ（No.46）、応募時入力項目フラグ（No.49～54、取込データの従事事業）
    @IsTest
    static void check_ouboFlags() {
        Map<String, String> jigyoRow = new Map<String, String>{
            'sibuCode' => SIBU_CODE,
            'hisuYobi' => '1',
            'hisuKanoHi' => '1',
            'hisuKiboNisu' => '1',
            'hisuSkill' => '0',
            'niniSkill' => '0'
            // スキル特記事項・主な著書、論文・相談科目の任意入力項目フラグは空 → 禁止
        };
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, jigyoRow),
                row('oubo', 2, NEW_JIGYO_NO, new Map<String, String>{
                    'torokuNo' => SODANIN_NO,
                    'kaiinKubun' => '1',
                    'skillSyotoku' => '3',
                    'skillToki' => '特記',
                    'sodanKamoku' => '所得税'
                }),
                row('oubo', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'kaiinKubun' => '2', 'yobiSun' => '1' })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('oubo:2:46'), '会員なのに相談員番号');
        Assert.isTrue(result.contains('oubo:3:46'), '非会員なのに会員の登録番号');
        Assert.isTrue(result.contains('oubo:2:49'), '曜日フラグなし');
        Assert.isFalse(result.contains('oubo:3:49'), '曜日フラグあり');
        Assert.isTrue(result.contains('oubo:2:50'), '応募明細なし');
        Assert.isTrue(result.contains('oubo:2:51'), '希望従事日数なし');
        Assert.isFalse(result.contains('oubo:2:52'), 'スキル必須でない');
        Assert.isTrue(result.contains('oubo:2:53'), 'スキル禁止');
        Assert.isTrue(result.contains('oubo:2:54'), 'スキル特記事項・相談科目 禁止');
    }

    // スキル必須（No.52）・対象外の科目（No.96）：対象税目フラグ（所得税・法人税が対象）
    @IsTest
    static void check_skillRequired() {
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{
                    'sibuCode' => SIBU_CODE,
                    'hisuSkill' => '1',
                    'taisyoSyotoku' => '1',
                    'taisyoHojin' => '1'
                }),
                // 対象の法人税が空、対象外の資産税に値あり
                row('oubo', 2, NEW_JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO,
                    'kaiinKubun' => '1',
                    'skillSyotoku' => '3',
                    'skillSisan' => '2'
                }),
                // 対象の 2 科目のみ入力（対象外は空）
                row('oubo', 3, NEW_JIGYO_NO, new Map<String, String>{
                    'torokuNo' => SODANIN_NO,
                    'kaiinKubun' => '2',
                    'skillSyotoku' => '3',
                    'skillHojin' => '4'
                })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('oubo:2:52'), '対象の科目に未入力あり');
        Assert.isFalse(result.contains('oubo:2:53'), 'スキル必須のため入力可');
        Assert.isTrue(result.contains('oubo:2:96'), '対象外の科目に値あり');
        Assert.isFalse(result.contains('oubo:3:52'), '対象の科目はすべて入力');
        Assert.isFalse(result.contains('oubo:3:96'), '対象外の科目は空');
    }

    // スキル任意（対象外の科目 No.96）：既存の従事事業の対象税目フラグ
    @IsTest
    static void check_skillOptionalExisting() {
        Juji_Jigyo__c existing = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :JIGYO_NO LIMIT 1];
        existing.Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = '0';
        existing.Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = '1';
        existing.Juji_Skill_Syohi_Zei__c = true;
        update existing;
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('oubo', 2, JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO,
                    'kaiinKubun' => '1',
                    'skillSyohi' => '5',
                    'skillZoyo' => '1'
                })
            },
            USER_JIMUKYOKU
        );
        Assert.isFalse(result.contains('oubo:2:52'), '任意のため必須チェックなし');
        Assert.isFalse(result.contains('oubo:2:53'), '任意のため入力可');
        Assert.isTrue(result.contains('oubo:2:96'), '対象外の贈与税に値あり');
    }

    // 既存の従事事業の 応募時任意入力項目フラグ が空：禁止 とする（No.53・54。登録時の省略値と同じ）
    @IsTest
    static void check_niniFlagBlank() {
        Juji_Jigyo__c existing = [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :JIGYO_NO LIMIT 1];
        existing.Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = null;
        existing.Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = null;
        existing.Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = '1';
        existing.Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = '1';
        existing.Juji_Skill_Syotoku_Zei__c = true;
        update existing;
        Map<String, String> input = new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'kaiinKubun' => '1' };
        Map<String, String> allowed = input.clone();
        allowed.putAll(new Map<String, String>{ 'tyosyoRonbun' => '著書', 'sodanKamoku' => '相談' });
        Map<String, String> blankFlag = input.clone();
        blankFlag.putAll(new Map<String, String>{ 'skillSyotoku' => '3', 'skillToki' => '特記' });
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{ row('oubo', 2, JIGYO_NO, blankFlag), row('oubo', 3, JIGYO_NO, allowed) },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('oubo:2:53'), 'スキル：空は禁止');
        Assert.isTrue(result.contains('oubo:2:54'), 'スキル特記事項：空は禁止');
        Assert.isFalse(result.contains('oubo:3:53'), 'スキルの入力なし');
        Assert.isFalse(result.contains('oubo:3:54'), '主な著書、論文・相談科目：許可');
    }

    // 応募・明細の存在（No.59・60・69・92）、他の事業の割当（No.70・94）、従事フラグ（No.73）
    @IsTest
    static void check_relations() {
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY1, 'bosyuNinzu' => '5' }),
                row('ouboMeisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY3 }),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY2, 'jujiFlag' => '1' }),
                row('jisseki', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY3 }),
                row('jisseki', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY2, 'oyaNo' => MEMBER_NO })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('ouboMeisai:2:59'), '応募なし');
        Assert.isTrue(result.contains('ouboMeisai:2:60'), '同じ日の明細なし');
        Assert.isTrue(result.contains('wariate:2:69'), '割当 同じ日の明細なし');
        Assert.isTrue(result.contains('wariate:2:70'), '他の事業の割当あり');
        Assert.isFalse(result.contains('wariate:2:73'), '同じ日の実績が取込データにある');
        Assert.isTrue(result.contains('jisseki:2:92'), '実績 同じ日の明細なし');
        Assert.isTrue(result.contains('jisseki:3:94'), '実績 他の事業の割当あり');
        Assert.isFalse(result.contains('jisseki:3:88'), '親税理士番号あり');
    }

    // 事業の行が複数のリクエストに分かれる場合：他のリクエストの行との関連（No.29・39・50・59・60・69・72）は LWC が求めた値で判定する
    @IsTest
    static void check_splitRequest() {
        Juj_JigyoCsvCheckController.JigyoData whole = jigyoData(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE, 'hisuKanoHi' => '1' }),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY2, 'bosyuNinzu' => '1' }),
                row('oubo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'kaiinKubun' => '1' }),
                row('ouboMeisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY2 }),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY2, 'wariFlag' => '1' }),
                row('wariate', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY2, 'kakuteiFlag' => '1' })
            }
        );
        Test.startTest();
        List<Juj_JigyoCsvCheckController.CheckError> errors = new List<Juj_JigyoCsvCheckController.CheckError>();
        errors.addAll(Juj_JigyoCsvCheckController.check(
            new List<Juj_JigyoCsvCheckController.JigyoData>{ part(whole, new Set<String>{ 'jigyo', 'ouboMeisai', 'wariate' }) }, USER_JIMUKYOKU, '000'
        ));
        errors.addAll(Juj_JigyoCsvCheckController.check(
            new List<Juj_JigyoCsvCheckController.JigyoData>{ part(whole, new Set<String>{ 'meisai', 'oubo' }) }, USER_JIMUKYOKU, '000'
        ));
        Test.stopTest();
        Set<String> result = new Set<String>();
        for (Juj_JigyoCsvCheckController.CheckError e : errors) {
            result.add(e.fileKey + ':' + e.lineNo + ':' + e.checkNo);
        }
        Assert.isFalse(result.contains('meisai:2:29'), '従事事業の行は他のリクエスト');
        Assert.isTrue(result.contains('meisai:2:39'), '募集人数超過（割当 2 件は他のリクエスト）');
        Assert.isFalse(result.contains('oubo:2:50'), '従事可能日 必須・応募明細は他のリクエスト');
        Assert.isFalse(result.contains('ouboMeisai:2:59'), '応募は他のリクエスト');
        Assert.isFalse(result.contains('ouboMeisai:2:60'), '同じ日の明細は他のリクエスト');
        Assert.isFalse(result.contains('wariate:2:69'), '同じ日の明細は他のリクエスト');
        Assert.isTrue(result.contains('wariate:2:72'), '募集人数（明細は他のリクエスト）超過');
        Assert.isTrue(result.contains('wariate:3:72'), '確定フラグも件数に含む');
    }

    // 法人（No.89）、銀行・支店（No.90）
    @IsTest
    static void check_hojinAndBank() {
        Id kaiId = [SELECT Id FROM Account WHERE Name = '近畿税理士会' AND Jims_sibu_kubun__c = '0' LIMIT 1].Id; // 従事事業の会（従事場所マスタの税理士会）
        Account otherKai = new Account(Name = 'B税理士会', Jims_sibu_kubun__c = '0');
        insert otherKai;
        insert new List<Account>{
            new Account(Name = 'テスト法人', Jims_Hojin_No__c = '000123', Jims_Hojin_No_Edaban__c = '001', Jims_Shozoku_Zerisikai__c = kaiId),
            new Account(Name = 'テスト法人（枝番 1 桁）', Jims_Hojin_No__c = '000123', Jims_Hojin_No_Edaban__c = '3', Jims_Shozoku_Zerisikai__c = kaiId),
            new Account(Name = 'テスト法人（他会）', Jims_Hojin_No__c = '000456', Jims_Hojin_No_Edaban__c = '001', Jims_Shozoku_Zerisikai__c = otherKai.Id)
        };
        Ginko_Master__c ginko = new Ginko_Master__c(GinM_Ginko_Code__c = '0001', GinM_Ginko_Name__c = 'テスト銀行');
        insert ginko;
        insert new Ginko_Siten_Master__c(GiSM_Ginko_Code__c = '0001', GiSM_Siten_Code__c = '001', GiSM_Ginko_Master__c = ginko.Id);
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jisseki', 2, JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'hojinNo' => '000123', 'hojinEdaban' => '001', 'ginkoCode' => '0001', 'sitenCode' => '001'
                }),
                row('jisseki', 3, JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'hojinNo' => '000123', 'hojinEdaban' => '002', 'ginkoCode' => '0001', 'sitenCode' => '999'
                }),
                row('jisseki', 4, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'ginkoCode' => '9999', 'sitenCode' => '001' }),
                row('jisseki', 5, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'sitenCode' => '001' }),
                row('jisseki', 6, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'ginkoCode' => '0001' }),
                row('jisseki', 7, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'hojinNo' => '000123', 'hojinEdaban' => '1' }),
                row('jisseki', 8, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'hojinNo' => '000123', 'hojinEdaban' => '003' }),
                row('jisseki', 9, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'hojinNo' => '000456', 'hojinEdaban' => '001' })
            },
            USER_JIMUKYOKU
        );
        Assert.isFalse(result.contains('jisseki:2:89'), '法人あり');
        Assert.isFalse(result.contains('jisseki:2:90'), '銀行・支店あり');
        Assert.isTrue(result.contains('jisseki:3:89'), '法人番号枝番が違う');
        Assert.isTrue(result.contains('jisseki:3:90'), '支店なし');
        Assert.isFalse(result.contains('jisseki:4:89'), '法人番号なしはチェックしない');
        Assert.isTrue(result.contains('jisseki:4:90'), '銀行なし');
        Assert.isTrue(result.contains('jisseki:5:90'), '銀行コードが空で支店コードのみ');
        Assert.isFalse(result.contains('jisseki:6:90'), '銀行コードのみ（支店コードが空）はチェックしない');
        Assert.isFalse(result.contains('jisseki:7:89'), 'CSV の枝番 1 → 001 として比較する');
        Assert.isFalse(result.contains('jisseki:8:89'), '事務所・法人の枝番 3 → 003 として比較する');
        Assert.isTrue(result.contains('jisseki:9:89'), '他の会の法人は対象外');
    }

    // 実績の登録時に従事フラグを更新する既存の割当の件数（No.5-4。判定は LWC）
    @IsTest
    static void wariUpdateCounts() {
        List<Juj_JigyoCsvCheckController.JigyoData> jigyoList = new List<Juj_JigyoCsvCheckController.JigyoData>{
            jigyoData(JIGYO_NO, new List<Juj_JigyoCsvCheckController.RowData>{
                row('jisseki', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1 }), // 既存の割当（従事フラグ なし）
                row('jisseki', 3, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200' }), // 時間帯が違う
                row('jisseki', 4, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY2 }) // 既存の割当は他の事業
            })
        };
        String key = Juj_JigyoCsvCheckController.jigyoKey(JIGYO_NO, BASYO_NO, NENDO);

        Id jigyoId = jigyo(JIGYO_NO).Id;

        Test.startTest();
        Juj_JigyoCsvCheckController flagOff = Juj_JigyoCsvCheckController.run(jigyoList, USER_JIMUKYOKU, '000', null);
        Juji_Jigyo_Wariate__c w = [SELECT Id FROM Juji_Jigyo_Wariate__c WHERE Wari_Juji_Jigyo__c = :jigyoId LIMIT 1];
        w.Wari_Juji_Flag__c = '1';
        update w;
        Juj_JigyoCsvCheckController flagOn = Juj_JigyoCsvCheckController.run(jigyoList, USER_JIMUKYOKU, '000', null);
        Test.stopTest();

        Assert.areEqual(new Map<String, Integer>{ key => 1 }, flagOff.wariUpdateCounts, '従事フラグ≠1 の既存の割当のみ数える');
        Assert.isTrue(flagOn.wariUpdateCounts.isEmpty(), '従事フラグ＝1 の割当は更新しないため数えない');
    }

    // 一括割当実行中（No.25・30）：従事事業.バッチ処理ステータス＝true、開始日時は従事事業の最終更新日時
    @IsTest
    static void check_ikkatsu() {
        Juji_Jigyo__c running = jigyo(JIGYO_NO);
        running.Juji_Batch_Processing_Status__c = true;
        update running;
        Datetime lastModified = [SELECT LastModifiedDate FROM Juji_Jigyo__c WHERE Id = :running.Id].LastModifiedDate;

        Test.startTest();
        List<Juj_JigyoCsvCheckController.CheckError> errors = Juj_JigyoCsvCheckController.check(
            new List<Juj_JigyoCsvCheckController.JigyoData>{
                jigyoData(JIGYO_NO, new List<Juj_JigyoCsvCheckController.RowData>{
                    row('jigyo', 2, JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                    row('meisai', 2, JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY2, 'bosyuNinzu' => '1' })
                }),
                jigyoData(OTHER_JIGYO_NO, new List<Juj_JigyoCsvCheckController.RowData>{
                    row('meisai', 3, OTHER_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY2, 'bosyuNinzu' => '1' })
                })
            },
            USER_JIMUKYOKU,
            '000'
        );
        Test.stopTest();

        String start = lastModified.format('yyyy年M月d日 HH:mm', 'Asia/Tokyo');
        Map<String, Juj_JigyoCsvCheckController.CheckError> byKey = new Map<String, Juj_JigyoCsvCheckController.CheckError>();
        for (Juj_JigyoCsvCheckController.CheckError e : errors) {
            byKey.put(e.fileKey + ':' + e.lineNo + ':' + e.checkNo, e);
        }
        Assert.isTrue(byKey.containsKey('jigyo:2:25'), '従事事業 一括割当実行中');
        Assert.areEqual('WLP029-0024', byKey.get('jigyo:2:25').messageId, 'メッセージ');
        Assert.areEqual(start, byKey.get('jigyo:2:25').x, '開始日時');
        Assert.isTrue(byKey.containsKey('meisai:2:30'), '明細 一括割当実行中');
        Assert.areEqual(start, byKey.get('meisai:2:30').x, '開始日時');
        Integer count30 = 0;
        for (Juj_JigyoCsvCheckController.CheckError e : errors) {
            if (e.checkNo == 30) {
                count30++;
            }
        }
        Assert.areEqual(1, count30, '実行中でない事業はエラーなし');
    }

    // 懲戒処分（No.67）：業務停止・業務禁止の期間中（従事年月日）。他の懲戒区分・相談員は対象外
    @IsTest
    static void check_tyokai_jujiNengapi() {
        insert new List<Tyokai_Syobun_Rireki__c>{
            new Tyokai_Syobun_Rireki__c(
                Chok_Kaiin__c = member().Id,
                Chok_Tyokai_Kubun__c = '業務停止',
                Chok_Tyokai_Syobun_Nengapi_Kaisi__c = Date.newInstance(2026, 11, 1),
                Chok_Tyokai_Syobun_Nengapi_Syuryo__c = Date.newInstance(2026, 11, 1)
            ),
            new Tyokai_Syobun_Rireki__c(
                Chok_Kaiin__c = member().Id,
                Chok_Tyokai_Kubun__c = '戒告',
                Chok_Tyokai_Syobun_Nengapi_Kaisi__c = Date.newInstance(2026, 11, 3),
                Chok_Tyokai_Syobun_Nengapi_Syuryo__c = Date.newInstance(2026, 11, 3)
            )
        };
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1 }),
                row('wariate', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY3 }),
                row('wariate', 4, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY1 })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('wariate:2:67'), '業務停止の期間中');
        Assert.isFalse(result.contains('wariate:3:67'), '戒告は対象外');
        Assert.isFalse(result.contains('wariate:4:67'), '相談員は対象外');
    }

    // 懲戒処分（No.67）：システム日付が期間中（終了が空＝無期限）
    @IsTest
    static void check_tyokai_today() {
        insert new Tyokai_Syobun_Rireki__c(
            Chok_Kaiin__c = member().Id,
            Chok_Tyokai_Kubun__c = '業務禁止',
            Chok_Tyokai_Syobun_Nengapi_Kaisi__c = Date.today().addDays(-1)
        );
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY3 })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('wariate:2:67'), 'システム日付が業務禁止の期間中');
    }

    // 支部ユーザ：自支部（No.26）、登録権限（No.27）
    @IsTest
    static void check_sibuUser() {
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('meisai', 2, JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY2, 'bosyuNinzu' => '1' }),
                row('wariate', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY1 })
            },
            USER_SIBU
        );
        Assert.isTrue(result.contains('meisai:2:26'), '従事場所の支部コードが自支部でない');
        Assert.isTrue(result.contains('meisai:2:27'), '他の支部が作成した事業');
        Assert.isTrue(result.contains('wariate:2:27'), '本会作成・支部ユーザ操作不可');
    }

    // No.27：本会作成の判定は 取込ユーザの会の本会の支部コード で行う（000 固定ではない。D-31）
    @IsTest
    static void check_honkaiSibuCode() {
        Juji_Jigyo__c j = jigyo(JIGYO_NO);
        j.Juji_Sibu_User_Sosa__c = '1';
        update j;
        List<Juj_JigyoCsvCheckController.JigyoData> jigyoList = new List<Juj_JigyoCsvCheckController.JigyoData>{
            jigyoData(
                JIGYO_NO,
                new List<Juj_JigyoCsvCheckController.RowData>{
                    row('wariate', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY3 })
                }
            )
        };
        Test.startTest();
        // 作成支部コード 000 の事業：本会の支部コードが 000 なら本会作成（登録可）、100 なら本会作成ではない（登録不可）
        Set<String> honkai000 = toKeys(Juj_JigyoCsvCheckController.check(jigyoList, USER_SIBU, SIBU_CODE, '000'));
        Set<String> honkai100 = toKeys(Juj_JigyoCsvCheckController.check(jigyoList, USER_SIBU, SIBU_CODE, '100'));
        Test.stopTest();
        Assert.isFalse(honkai000.contains('wariate:2:27'), '本会作成・支部ユーザ操作可能・自支部の事業');
        Assert.isTrue(honkai100.contains('wariate:2:27'), '本会作成ではない（他の会の 000）');
    }

    // コントローラ経由（JSON）
    @IsTest
    static void checkCategory2_viaController() {
        String requestJson = JSON.serialize(new Map<String, Object>{
            'jigyoList' => new List<Object>{
                new Map<String, Object>{
                    'jigyoNo' => NEW_JIGYO_NO,
                    'basyoNo' => BASYO_NO,
                    'nendo' => NENDO,
                    'rows' => new List<Object>{
                        new Map<String, Object>{
                            'fileKey' => 'meisai',
                            'lineNo' => 2,
                            'data' => new Map<String, String>{ 'jigyoNo' => NEW_JIGYO_NO, 'basyoNo' => BASYO_NO, 'nendo' => NENDO, 'jisiNengapi' => DAY1 }
                        }
                    }
                }
            }
        });
        Test.startTest();
        Map<String, Object> result = Juj_JigyoCsvCheckController.checkCategory2(requestJson);
        Test.stopTest();
        List<Juj_JigyoCsvCheckController.CheckError> errors = (List<Juj_JigyoCsvCheckController.CheckError>) result.get('errors');
        Assert.areEqual(1, errors.size(), '従事事業なしのみ');
        Assert.areEqual(29, errors[0].checkNo, 'No.29');
        Assert.areEqual('SYSTEM-7002', errors[0].messageId, 'メッセージ');
        Assert.areEqual('従事事業', errors[0].x, '置換値');
    }

    // 日付の変換
    // 相談員の税理士区分 7・8 と 相談員マスタ.個人法人区分 の一致（No.87）
    @IsTest
    static void check_soudaninKojinHojin() {
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jisseki', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'zeirisiKubun' => '7', 'jujiNengapi' => DAY1 }),
                row('jisseki', 3, JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'zeirisiKubun' => '8', 'jujiNengapi' => DAY2 })
            },
            USER_JIMUKYOKU
        );
        Assert.isFalse(result.contains('jisseki:2:87'), '個人 → 7 は一致');
        Assert.isTrue(result.contains('jisseki:3:87'), '個人 → 8 は不一致');
    }

    // 時間帯（D-55）：明細の時間帯との一致（No.60・69・92）、時間帯ごとの募集人数超過（No.39・72）、同じ時間帯の実績（No.73）
    @IsTest
    static void check_timeSlots() {
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY1, 'bosyuNinzu' => '2', 'jisiJikantai' => '0900-1200:1;1300-1500:1' }),
                row('ouboMeisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY1, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200' }),
                row('ouboMeisai', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY1, 'kaisiJikoku' => '1000', 'syuryoJikoku' => '1100' }),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200', 'kakuteiFlag' => '1', 'jujiFlag' => '1' }),
                row('wariate', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY1, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200', 'kakuteiFlag' => '1' }),
                row('jisseki', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'kaisiJikoku' => '1300', 'syuryoJikoku' => '1500' })
            },
            USER_JIMUKYOKU
        );
        Assert.isFalse(result.contains('ouboMeisai:2:60'), '明細の時間帯と一致');
        Assert.isTrue(result.contains('ouboMeisai:3:60'), '明細の時間帯にない');
        Assert.isTrue(result.contains('meisai:2:39'), '時間帯 0900-1200 の割当 2 件 ＞ 1');
        Assert.isTrue(result.contains('wariate:2:72'), '時間帯の募集人数超過');
        Assert.isTrue(result.contains('wariate:2:73'), '同じ時間帯の実績がない（実績は 1300-1500）');
        Assert.isFalse(result.contains('jisseki:2:92'), '実績の時間帯は明細の時間帯と一致');
    }

    // 時間帯（D-55）：明細の時間帯を省略し、従事場所マスタの時間もない（No.40）
    @IsTest
    static void check_noJikantai() {
        Juji_Basyo_Master__c basyo = [SELECT Id FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = :BASYO_NO];
        basyo.JujM_Kaisi_Jikan__c = null;
        basyo.JujM_Syuryo_Jikan__c = null;
        update basyo;
        Set<String> result = check(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('jigyo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'sibuCode' => SIBU_CODE }),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY1, 'bosyuNinzu' => '1' }),
                row('meisai', 3, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY2, 'bosyuNinzu' => '1', 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1700' })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('meisai:2:40'), '時間帯を決められない');
        Assert.isFalse(result.contains('meisai:3:40'), '開始時間・終了時間 から時間帯を決める');
    }

    // 会員区分の組み合わせ（No.46）は、登録番号の存在（No.45）・既存の応募との重複（No.47）と独立して判定する
    @IsTest
    static void check_kaiinKubunIndependent() {
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('oubo', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => '9999998', 'uketukeNo' => '98', 'kaiinKubun' => '1', 'yobiMon' => '1' }),
                row('oubo', 3, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'uketukeNo' => '99', 'kaiinKubun' => '2', 'yobiMon' => '1' })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('oubo:2:45'), '相談員マスタにない番号');
        Assert.isTrue(result.contains('oubo:2:46'), '会員なのに相談員の番号（No.45 と両方）');
        Assert.isTrue(result.contains('oubo:3:46'), '非会員なのに会員の登録番号');
        Assert.isTrue(result.contains('oubo:3:47'), '既存の応募と重複（No.46 と両方）');
    }

    // 従事者が取得できない場合（No.45）は、受付番号の重複（No.48）を判定しない
    @IsTest
    static void check_noPerson_noUketukeError() {
        Set<String> result = check(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('oubo', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => WRONG_NO, 'uketukeNo' => '1', 'kaiinKubun' => '1', 'yobiMon' => '1' })
            },
            USER_JIMUKYOKU
        );
        Assert.isTrue(result.contains('oubo:2:45'), '登録番号なし');
        Assert.isFalse(result.contains('oubo:2:48'), '従事者が取得できないため No.48 は判定しない（既存の応募の受付番号は 1）');
    }

    // 既存の明細の時間帯：実施時間帯明細（JSON）、ない場合は 開始時間・終了時間
    @IsTest
    static void existingSlots() {
        Map<String, Integer> fromJson = Juj_JigyoCsvCheckController.existingSlots(
            new Juji_Jigyo_Meisai__c(Juji_Meisai_JisshiJikantai_Meisai__c = '[{"startTime":"09:00","endTime":"12:00","count":2},{"startTime":"13:00","endTime":"15:00","count":1}]')
        );
        Assert.areEqual(new Map<String, Integer>{ '0900-1200' => 2, '1300-1500' => 1 }, fromJson, 'JSON');
        Map<String, Integer> fromTime = Juj_JigyoCsvCheckController.existingSlots(
            new Juji_Jigyo_Meisai__c(Juji_Meisai_Kaisi_Jikoku__c = START_TIME, Juji_Meisai_Syuryo_Jikoku__c = END_TIME, Juji_Meisai_Bosyu_Ninzu__c = 3)
        );
        Assert.areEqual(new Map<String, Integer>{ '0900-1700' => 3 }, fromTime, '開始時間・終了時間');
    }

    // 登録番号が 9 で始まる 7 桁なら相談員（12/01。D-16）
    @IsTest
    static void isSoudaninNo() {
        Assert.isTrue(Juj_JigyoCsvCheckController.isSoudaninNo('9654321'), '9 で始まる 7 桁');
        Assert.isFalse(Juj_JigyoCsvCheckController.isSoudaninNo('1234567'), '9 以外で始まる');
        Assert.isFalse(Juj_JigyoCsvCheckController.isSoudaninNo('1234569'), '7 桁目が 9（旧ルール）は会員');
        Assert.isFalse(Juj_JigyoCsvCheckController.isSoudaninNo('96543'), '7 桁未満');
        Assert.isFalse(Juj_JigyoCsvCheckController.isSoudaninNo(null), 'null');
    }

    @IsTest
    static void toDate_formats() {
        Assert.areEqual(Date.newInstance(2026, 11, 1), Juj_JigyoCsvCheckController.toDate(DAY1), 'YYYYMMDD');
        Assert.isNull(Juj_JigyoCsvCheckController.toDate(''), '空');
        Assert.isNull(Juj_JigyoCsvCheckController.toDate('2026'), '桁不足');
    }

    // ---------- 取込ユーザ・呼出し（旧 Juj_JigyoCsvUploaderControllerTest）----------

    private static Juj_CommonController.UserInitInfo info(Boolean isSystemAdmin, String userType, String shibuCode) {
        Juj_CommonController.UserInitInfo i = new Juj_CommonController.UserInitInfo();
        i.isSystemAdmin = isSystemAdmin;
        i.isShibuUser = userType == '2';
        i.userType = userType;
        i.shibuCode = shibuCode;
        return i;
    }

    @IsTest
    static void getLoginUserInfo_returnsUserTypeAndSibuCode() {
        Test.startTest();
        Map<String, Object> result = Juj_JigyoCsvCheckController.getLoginUserInfo();
        Test.stopTest();

        Assert.isNotNull(result.get('userType'), 'ユーザ種別');
        Assert.isTrue(result.containsKey('sibuCode'), '支部コード');
    }

    @IsTest
    static void toLoginUser_mapsCommonUserType() {
        Map<String, Object> admin = Juj_JigyoCsvCheckController.toLoginUser(info(true, '0', '000'));
        Assert.areEqual(Juj_JigyoCsvCheckController.USER_TYPE_SUPER, admin.get('userType'), 'システム管理者');
        Assert.areEqual(Juj_JigyoCsvCheckController.HONKAI_SIBU_CODE, admin.get('sibuCode'), '事務局は本会');

        Map<String, Object> jimukyoku = Juj_JigyoCsvCheckController.toLoginUser(info(false, '0', '999'));
        Assert.areEqual(Juj_JigyoCsvCheckController.USER_TYPE_JIMUKYOKU, jimukyoku.get('userType'), '本会・事務局');
        Assert.areEqual(Juj_JigyoCsvCheckController.HONKAI_SIBU_CODE, jimukyoku.get('sibuCode'), '事務局は本会');

        Map<String, Object> noAccount = Juj_JigyoCsvCheckController.toLoginUser(info(false, '', null));
        Assert.areEqual(Juj_JigyoCsvCheckController.USER_TYPE_JIMUKYOKU, noAccount.get('userType'), '支部区分なし');

        Map<String, Object> siburen = Juj_JigyoCsvCheckController.toLoginUser(info(false, '1', '100'));
        Assert.areEqual(Juj_JigyoCsvCheckController.USER_TYPE_SIBUREN, siburen.get('userType'), '支部連');
        Assert.areEqual('100', siburen.get('sibuCode'), '支部連の支部コード');

        Map<String, Object> sibu = Juj_JigyoCsvCheckController.toLoginUser(info(false, '2', '101'));
        Assert.areEqual(Juj_JigyoCsvCheckController.USER_TYPE_SIBU, sibu.get('userType'), '支部');
        Assert.areEqual('101', sibu.get('sibuCode'), '支部の支部コード');

        Map<String, Object> nullInfo = Juj_JigyoCsvCheckController.toLoginUser(null);
        Assert.areEqual(Juj_JigyoCsvCheckController.USER_TYPE_JIMUKYOKU, nullInfo.get('userType'), '情報なし');
    }

    @IsTest
    static void checkCategory2_noJigyo_returnsNoError() {
        Map<String, Object> result = Juj_JigyoCsvCheckController.checkCategory2('{}');
        Assert.areEqual(0, ((List<Juj_JigyoCsvCheckController.CheckError>) result.get('errors')).size(), 'エラーなし');
    }
}
