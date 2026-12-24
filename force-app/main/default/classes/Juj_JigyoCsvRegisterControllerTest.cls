/**
 * Juj_JigyoCsvRegisterController のテストクラス（設計書「32-2」）
 * ※ 行の api（コード項目の選択リストの値）は LWC がコード変換表で設定する値をテストで直接設定する。
 */
@IsTest
private class Juj_JigyoCsvRegisterControllerTest {
    private static final String JIGYO_NO = '0000001'; // 既存の事業
    private static final String OTHER_JIGYO_NO = '0000002'; // 既存の他の事業
    private static final String NEW_JIGYO_NO = '0000009';
    private static final String NEW_JIGYO_NO2 = '0000008';
    private static final String BASYO_NO = '0000000001';
    private static final String NENDO = '2026';
    private static final String SIBU_CODE = '001';
    private static final String MEMBER_NO = '1234567';
    private static final String SODANIN_NO = '9654321'; // 9 で始まる 7 桁＝相談員（D-16）
    private static final String HOJIN_NO = '123456';
    private static final String HOJIN_EDABAN = '001';
    private static final String DAY1 = '20261101';
    private static final String DAY2 = '20261102';
    private static final String DAY3 = '20261103';
    private static final String DAY4 = '20261104';
    private static final String USER_JIMUKYOKU = 'JIMUKYOKU';
    private static final String USER_SIBU = 'SIBU';
    private static final Time T0900 = Time.newInstance(9, 0, 0, 0);
    private static final Time T1200 = Time.newInstance(12, 0, 0, 0);
    private static final Time T1300 = Time.newInstance(13, 0, 0, 0);
    private static final Time T1700 = Time.newInstance(17, 0, 0, 0);

    @TestSetup
    static void setup() {
        // 税理士会（本会）：支部の所属税理士会・従事場所マスタの税理士会（従事場所マスタのトリガで一致が必要。12/13）
        // Name は従事場所マスタの税理士会（検索用）（制限付き選択リスト）にトリガで設定されるため、実在の税理士会名とする
        Account kai = new Account(Name = '近畿税理士会', Jims_Sibu_Name__c = 'テスト税理士会', Jims_sibu_kubun__c = '0');
        insert kai;
        Account shibu = new Account(Name = 'テスト支部', Jims_Sibu_Code__c = SIBU_CODE, Jims_Sibu_Name__c = 'テスト支部',
            Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
        insert shibu;
        insert new Account(Name = 'テスト法人', Jims_Hojin_No__c = HOJIN_NO, Jims_Hojin_No_Edaban__c = HOJIN_EDABAN, Jims_Shozoku_Zerisikai__c = kai.Id);
        Juji_Basyo_Master__c basyo = new Juji_Basyo_Master__c(
            JujM_Juji_Basyo_No__c = BASYO_NO,
            JujM_Juji_Basyo_Name__c = 'テスト場所',
            JujM_Sibu_Code__c = SIBU_CODE,
            JujM_Zeirishikai__c = kai.Id,
            JujM_Kaisi_Jikan__c = '0900',
            JujM_Syuryo_Jikan__c = '1700'
        );
        insert basyo;
        insert new List<Juji_Jigyo__c>{ newJigyo(JIGYO_NO, basyo.Id, shibu.Id), newJigyo(OTHER_JIGYO_NO, basyo.Id, shibu.Id) };
        Contact member = new Contact(Kaii_Toroku_No__c = MEMBER_NO, LastName = 'テスト 太郎', AccountId = shibu.Id);
        insert member;
        insert new Soudanin_Master__c(SouM_Sodanin_No__c = SODANIN_NO, SouM_Sodanin_Name__c = '相談 花子', SouM_Kojin_Hojin_Kubun__c = '個人');

        Id jigyoId = jigyo(JIGYO_NO).Id;
        // 既存の明細：DAY1 09:00～17:00（募集人数 1）
        insert new Juji_Jigyo_Meisai__c(
            Juji_Meisai_Juji_Jigyo__c = jigyoId,
            Juji_Meisai_Jisi_Nengapi__c = Date.newInstance(2026, 11, 1),
            Juji_Meisai_Bosyu_Ninzu__c = 1,
            Juji_Meisai_Kaisi_Jikoku__c = T0900,
            Juji_Meisai_Syuryo_Jikoku__c = T1700
        );
        // 既存の応募
        insert new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyoId, Oubo_Kaiin__c = member.Id, Oubo_Uketuke_No__c = 1);
        // 既存の割当：DAY1 09:00～17:00、仮割当、従事未登録（この事業）／DAY2（他の事業）
        insert new List<Juji_Jigyo_Wariate__c>{
            new Juji_Jigyo_Wariate__c(
                Wari_Juji_Jigyo__c = jigyoId,
                Wari_Kaiin__c = member.Id,
                Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 1),
                Wari_Wriate_Flag__c = '1',
                Wari_Juji_Flag__c = '0',
                Wari_Kaisi_Jikoku__c = T0900,
                Wari_Syuryo_Jikoku__c = T1700
            ),
            new Juji_Jigyo_Wariate__c(
                Wari_Juji_Jigyo__c = jigyo(OTHER_JIGYO_NO).Id,
                Wari_Kaiin__c = member.Id,
                Wari_Juji_Nengapi__c = Date.newInstance(2026, 11, 2),
                Wari_Kaisi_Jikoku__c = T0900,
                Wari_Syuryo_Jikoku__c = T1700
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
            Juji_Internet_Bosyu_Kubun__c = '1',
            Juji_Internet_Bosyu_Kikan_From__c = Date.today().addDays(-30),
            Juji_Internet_Bosyu_Kikan_To__c = Date.today().addDays(60),
            Juji_Internet_Bosyu_Taisyo__c = '0',
            Juji_Jimusyo_Hojin__c = shibuId,
            Juji_Sakusei_Sibu_Code__c = '000',
            Juji_Sibu_User_Sosa__c = '2'
        );
    }

    // ==================== ヘルパー ====================

    private static Juji_Jigyo__c jigyo(String jigyoNo) {
        return [SELECT Id FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :jigyoNo LIMIT 1];
    }

    /** 1 行（事業キーは jigyoNo・BASYO_NO・NENDO）。api はコード項目の選択リストの値（LWC が設定する値） */
    private static Juj_JigyoCsvCheckController.RowData row(
        String fileKey,
        Integer lineNo,
        String jigyoNo,
        Map<String, String> data,
        Map<String, String> api
    ) {
        Juj_JigyoCsvCheckController.RowData r = new Juj_JigyoCsvCheckController.RowData();
        r.fileKey = fileKey;
        r.lineNo = lineNo;
        r.data = data.clone();
        r.data.put('jigyoNo', jigyoNo);
        r.data.put('basyoNo', BASYO_NO);
        r.data.put('nendo', NENDO);
        r.api = api == null ? new Map<String, String>() : api;
        return r;
    }

    /** 新しい事業の 従事事業 の行（入力規則を満たす値） */
    private static Juj_JigyoCsvCheckController.RowData jigyoRow(Integer lineNo, String jigyoNo) {
        return row(
            'jigyo',
            lineNo,
            jigyoNo,
            new Map<String, String>{ 'jigyoName' => '新しい事業', 'sibuCode' => SIBU_CODE, 'jigyoKubun' => '001', 'syakinHoho' => '0', 'kotuhiHoho' => '0' },
            // 従事事業の選択リストはコード（D-53）。対象税目フラグはチェックボックス（true／false。「42」）
            new Map<String, String>{ 'jigyoKubun' => '001', 'syakinHoho' => '0', 'kotuhiHoho' => '0', 'sibuUserSosa' => '2', 'taisyoSyotoku' => 'true', 'taisyoHojin' => 'false' }
        );
    }

    /**
     * 1 事業分の取込データ（LWC の toCategory2Jigyo と同じ関連を設定する。このテストで使う範囲のみ）
     */
    private static Juj_JigyoCsvCheckController.JigyoData jigyoData(String jigyoNo, List<Juj_JigyoCsvCheckController.RowData> rows) {
        Map<String, String> meisaiJikantai = new Map<String, String>();
        Set<String> ouboNos = new Set<String>();
        Set<String> ouboMeisaiNos = new Set<String>();
        Set<String> jissekiKeys = new Set<String>();
        Boolean hasJigyo = false;
        for (Juj_JigyoCsvCheckController.RowData r : rows) {
            Map<String, String> d = r.data;
            if (r.fileKey == 'jigyo') {
                hasJigyo = true;
            } else if (r.fileKey == 'meisai') {
                meisaiJikantai.put(
                    d.get('jisiNengapi'),
                    String.isNotBlank(d.get('jisiJikantai')) ? d.get('jisiJikantai') : 'DEFAULT:' + d.get('bosyuNinzu')
                );
            } else if (r.fileKey == 'oubo') {
                ouboNos.add(d.get('torokuNo'));
            } else if (r.fileKey == 'ouboMeisai') {
                ouboMeisaiNos.add(d.get('torokuNo'));
            } else if (r.fileKey == 'jisseki') {
                jissekiKeys.add(d.get('torokuNo') + '|' + d.get('jujiNengapi') + '|' + d.get('kaisiJikoku') + '-' + d.get('syuryoJikoku'));
            }
        }
        for (Juj_JigyoCsvCheckController.RowData r : rows) {
            Map<String, String> d = r.data;
            String day = r.fileKey == 'ouboMeisai' ? d.get('jujiKanoBi') : d.get('jujiNengapi');
            if (r.fileKey == 'oubo') {
                r.csvHasOuboMeisai = ouboMeisaiNos.contains(d.get('torokuNo'));
            } else if (r.fileKey == 'ouboMeisai' || r.fileKey == 'wariate' || r.fileKey == 'jisseki') {
                r.csvHasOubo = ouboNos.contains(d.get('torokuNo'));
                r.csvHasMeisai = meisaiJikantai.containsKey(day);
                r.csvMeisaiJikantai = meisaiJikantai.get(day);
                if (r.fileKey == 'wariate') {
                    r.csvFlaggedCount = d.get('wariFlag') == '1' ? 1 : 0;
                    r.csvHasJisseki = jissekiKeys.contains(d.get('torokuNo') + '|' + day + '|' + d.get('kaisiJikoku') + '-' + d.get('syuryoJikoku'));
                }
            }
        }
        Juj_JigyoCsvCheckController.JigyoData j = new Juj_JigyoCsvCheckController.JigyoData();
        j.key = jigyoNo + '|' + BASYO_NO + '|' + NENDO;
        j.jigyoNo = jigyoNo;
        j.basyoNo = BASYO_NO;
        j.nendo = NENDO;
        j.rows = rows;
        j.hasCsvJigyo = hasJigyo;
        j.hasCsvMeisai = !meisaiJikantai.isEmpty();
        j.csvJigyoFlags = hasJigyo ? new Map<String, String>() : null;
        return j;
    }

    private static List<Juj_JigyoCsvRegisterController.RegisterResult> register(List<Juj_JigyoCsvCheckController.JigyoData> jigyoList, String userType) {
        Test.startTest();
        List<Juj_JigyoCsvRegisterController.RegisterResult> results = Juj_JigyoCsvRegisterController.register(jigyoList, userType, '002');
        Test.stopTest();
        return results;
    }

    private static String errorKeys(Juj_JigyoCsvRegisterController.RegisterResult result) {
        List<String> keys = new List<String>();
        for (Juj_JigyoCsvCheckController.CheckError e : result.errors) {
            keys.add(e.fileKey + ':' + e.lineNo + ':' + e.checkNo + ':' + e.messageId + ':' + e.x);
        }
        return String.join(keys, ', ');
    }

    // ==================== テスト ====================

    // 新しい事業：6 ファイルを登録し、時間帯・省略値・参照・従事フラグを設定する
    @IsTest
    static void register_newJigyo() {
        Juj_JigyoCsvCheckController.JigyoData data = jigyoData(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                jigyoRow(2, NEW_JIGYO_NO),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY3, 'bosyuNinzu' => '2', 'jisiJikantai' => '1300-1700:1;0900-1200:1' }, null),
                row('meisai', 3, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY4, 'bosyuNinzu' => '3' }, null), // 時間帯なし → 従事場所マスタ
                row('oubo', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'uketukeNo' => '1', 'kaiinKubun' => '1' }, new Map<String, String>{ 'yobiMon' => '1' }),
                row('oubo', 3, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => SODANIN_NO, 'uketukeNo' => '2', 'kaiinKubun' => '2' }, null),
                row('ouboMeisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY3, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200' }, null),
                row('wariate', 2, NEW_JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY3, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200', 'wariFlag' => '1' }, new Map<String, String>{ 'wariFlag' => '1' }),
                row('jisseki', 2, NEW_JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY3, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1200', 'zeirisiKubun' => '1',
                    'jujiJiseki' => '1', 'syakingaku' => '10000', 'syakinGensen' => '1021', 'kotuhigaku' => '500', 'hojinNo' => HOJIN_NO, 'hojinEdaban' => '1', // 枝番は 001 に 0 埋めして検索する
                    // 口座指定時は 銀行コード・支店コード・種別・口座番号・口座名義 が必須（実績の入力規則。12/14）
                    'ginkoCode' => '0001', 'sitenCode' => '001', 'kozaNo' => '1234567', 'kozaMeigi' => 'ﾃｽﾄ ﾀﾛｳ'
                }, new Map<String, String>{ 'zeirisiKubun' => '1', 'kozaSitei' => 'true', 'furikomiSyubetu' => '1' }),
                row('jisseki', 3, NEW_JIGYO_NO, new Map<String, String>{
                    'torokuNo' => SODANIN_NO, 'jujiNengapi' => DAY3, 'kaisiJikoku' => '1300', 'syuryoJikoku' => '1700', 'zeirisiKubun' => '7', 'jujiJiseki' => '1'
                }, new Map<String, String>{ 'zeirisiKubun' => '7' }) // 税理士区分 7（相談員）も登録する（11/24）
            }
        );
        List<Juj_JigyoCsvRegisterController.RegisterResult> results = register(new List<Juj_JigyoCsvCheckController.JigyoData>{ data }, USER_JIMUKYOKU);

        Assert.isTrue(results[0].registered, errorKeys(results[0]));
        Juji_Jigyo__c j = [
            SELECT Id, Juji_Sakusei_Sibu_Code__c, Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c, Juji_Syakingaku_Utizei_Sotozei__c, Juji_Kotuhigaku_Utizei_Sotozei__c,
                Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c, Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c, Juji_Internet_Bosyu_Kubun__c, Juji_Sibu_User_Sosa__c,
                Juji_Skill_Syotoku_Zei__c, Juji_Skill_Hojin_Zei__c, Juji_Skill_Zoyo_Zei__c
            FROM Juji_Jigyo__c
            WHERE Juji_Juji_Jigyo_No__c = :NEW_JIGYO_NO
        ];
        Assert.areEqual('002', j.Juji_Sakusei_Sibu_Code__c, '作成支部コード＝取込ユーザの支部コード');
        Assert.areEqual(SIBU_CODE, j.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c, '事務所・法人＝支部');
        Assert.areEqual('1', j.Juji_Syakingaku_Utizei_Sotozei__c, '省略時 内税');
        Assert.areEqual('1', j.Juji_Kotuhigaku_Utizei_Sotozei__c, '省略時 内税');
        Assert.areEqual('0', j.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c, '省略時 省略可');
        Assert.areEqual('0', j.Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c, '省略時 禁止');
        Assert.areEqual('0', j.Juji_Internet_Bosyu_Kubun__c, '省略時 募集しない');
        Assert.areEqual('2', j.Juji_Sibu_User_Sosa__c, '事務局ユーザ：CSV の値');
        Assert.isTrue(j.Juji_Skill_Syotoku_Zei__c, '対象税目 1：オン');
        Assert.isFalse(j.Juji_Skill_Hojin_Zei__c, '対象税目 0：オフ');
        Assert.isFalse(j.Juji_Skill_Zoyo_Zei__c, '対象税目 省略：オフ');

        Map<Date, Juji_Jigyo_Meisai__c> meisai = new Map<Date, Juji_Jigyo_Meisai__c>();
        for (Juji_Jigyo_Meisai__c m : [
            SELECT Juji_Meisai_Jisi_Nengapi__c, Juji_Meisai_Kaisi_Jikoku__c, Juji_Meisai_Syuryo_Jikoku__c, Juji_Meisai_JisshiJikantai_Meisai__c
            FROM Juji_Jigyo_Meisai__c
            WHERE Juji_Meisai_Juji_Jigyo__c = :j.Id
        ]) {
            meisai.put(m.Juji_Meisai_Jisi_Nengapi__c, m);
        }
        Juji_Jigyo_Meisai__c day1 = meisai.get(Date.newInstance(2026, 11, 3));
        Assert.areEqual(
            '[{"startTime":"09:00","endTime":"12:00","count":1},{"startTime":"13:00","endTime":"17:00","count":1}]',
            day1.Juji_Meisai_JisshiJikantai_Meisai__c,
            '実施時間帯明細（開始時間の順）'
        );
        Assert.areEqual(T0900, day1.Juji_Meisai_Kaisi_Jikoku__c, '開始時間＝最初の時間帯の開始');
        Assert.areEqual(T1700, day1.Juji_Meisai_Syuryo_Jikoku__c, '終了時間＝最後の時間帯の終了');
        Juji_Jigyo_Meisai__c day3 = meisai.get(Date.newInstance(2026, 11, 4));
        Assert.areEqual('[{"startTime":"09:00","endTime":"17:00","count":3}]', day3.Juji_Meisai_JisshiJikantai_Meisai__c, '従事場所マスタの時間・募集人数');

        Map<String, Juji_Jigyo_Oubo__c> oubo = new Map<String, Juji_Jigyo_Oubo__c>();
        for (Juji_Jigyo_Oubo__c o : [
            SELECT Id, Oubo_Kaiin__c, Oubo_Soudanin_Master__c, Oubo_Juji_Kano_Yobi_Flag_Mon__c, Oubo_Juji_Kano_Yobi_Flag_Sun__c
            FROM Juji_Jigyo_Oubo__c
            WHERE Oubo_Juji_Jigyo__c = :j.Id
        ]) {
            oubo.put(o.Oubo_Kaiin__c != null ? 'kaiin' : 'soudanin', o);
        }
        Assert.areEqual('1', oubo.get('kaiin').Oubo_Juji_Kano_Yobi_Flag_Mon__c, '曜日フラグ');
        Assert.areEqual('0', oubo.get('kaiin').Oubo_Juji_Kano_Yobi_Flag_Sun__c, '曜日フラグ 省略時 0');
        Assert.isNotNull(oubo.get('soudanin').Oubo_Soudanin_Master__c, '9 で始まる 7 桁は相談員マスタ');

        Juji_Jigyo_Oubo_Meisai__c om = [
            SELECT Oubo_Meisa_Juji_Jigyo_Oubo__c, Oubo_Meisai_Kaisi_Jikoku__c, Oubo_Meisai_Syuryo_Jikoku__c
            FROM Juji_Jigyo_Oubo_Meisai__c
            WHERE Oubo_Meisa_Juji_Jigyo__c = :j.Id
        ];
        Assert.areEqual(oubo.get('kaiin').Id, om.Oubo_Meisa_Juji_Jigyo_Oubo__c, '応募明細の親');
        Assert.areEqual(T1200, om.Oubo_Meisai_Syuryo_Jikoku__c, '終了時間');

        Juji_Jigyo_Wariate__c w = [SELECT Id, Wari_Juji_Flag__c, Wari_Wriate_Flag__c, Wari_Tuika_Flag__c FROM Juji_Jigyo_Wariate__c WHERE Wari_Juji_Jigyo__c = :j.Id];
        Assert.areEqual('1', w.Wari_Juji_Flag__c, '同じ時間帯の実績あり → 従事登録済');
        Assert.areEqual('0', w.Wari_Tuika_Flag__c, '省略時 0');

        Map<String, Juji_Jigyo_Jisseki__c> jisseki = new Map<String, Juji_Jigyo_Jisseki__c>();
        for (Juji_Jigyo_Jisseki__c js : [
            SELECT Jiss_Kaiin__c, Jiss_Juji_Jigyo_Wariate__c, Jiss_Jimusyo_Hojin__c, Jiss_Zeirisi_Kubun__c, Jiss_Furikomigaku__c,
                Jiss_Tyosei_Kingaku__c, Jiss_Koza_Sitei__c
            FROM Juji_Jigyo_Jisseki__c
            WHERE Jiss_Juji_Jigyo__c = :j.Id
        ]) {
            jisseki.put(js.Jiss_Kaiin__c != null ? 'kaiin' : 'soudanin', js);
        }
        Assert.areEqual(w.Id, jisseki.get('kaiin').Jiss_Juji_Jigyo_Wariate__c, '同じ時間帯の割当');
        Assert.isNotNull(jisseki.get('kaiin').Jiss_Jimusyo_Hojin__c, '法人番号・枝番の事務所・法人');
        Assert.isTrue(jisseki.get('kaiin').Jiss_Furikomigaku__c == 9479, '振込額 省略時は計算（10000 － 1021 ＋ 500）');
        Assert.isTrue(jisseki.get('kaiin').Jiss_Tyosei_Kingaku__c == 0, '調整金額 省略時 0');
        Assert.isTrue(jisseki.get('kaiin').Jiss_Koza_Sitei__c, '口座指定');
        Assert.areEqual('7', jisseki.get('soudanin').Jiss_Zeirisi_Kubun__c, '税理士区分 7（相談員）');
        Assert.isNull(jisseki.get('soudanin').Jiss_Juji_Jigyo_Wariate__c, '割当なし');
    }

    // 既存の事業に追加：既存の応募を親にし、既存の割当の従事フラグを更新する
    @IsTest
    static void register_existingJigyo() {
        Juj_JigyoCsvCheckController.JigyoData data = jigyoData(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('meisai', 2, JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY3, 'bosyuNinzu' => '1' }, null),
                row('ouboMeisai', 2, JIGYO_NO, new Map<String, String>{ 'torokuNo' => MEMBER_NO, 'jujiKanoBi' => DAY3, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1700' }, null),
                row('jisseki', 2, JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY1, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1700', 'zeirisiKubun' => '1', 'jujiJiseki' => '1'
                }, new Map<String, String>{ 'zeirisiKubun' => '1' })
            }
        );
        List<Juj_JigyoCsvRegisterController.RegisterResult> results = register(new List<Juj_JigyoCsvCheckController.JigyoData>{ data }, USER_JIMUKYOKU);

        Assert.isTrue(results[0].registered, errorKeys(results[0]));
        Id jigyoId = jigyo(JIGYO_NO).Id;
        Juji_Jigyo_Oubo__c oubo = [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :jigyoId];
        Assert.areEqual(oubo.Id, [SELECT Oubo_Meisa_Juji_Jigyo_Oubo__c FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c = :jigyoId].Oubo_Meisa_Juji_Jigyo_Oubo__c, '既存の応募が親');
        Juji_Jigyo_Wariate__c w = [SELECT Id, Wari_Juji_Flag__c FROM Juji_Jigyo_Wariate__c WHERE Wari_Juji_Jigyo__c = :jigyoId];
        Assert.areEqual('1', w.Wari_Juji_Flag__c, '既存の割当の従事フラグを更新');
        Assert.areEqual(w.Id, [SELECT Jiss_Juji_Jigyo_Wariate__c FROM Juji_Jigyo_Jisseki__c WHERE Jiss_Juji_Jigyo__c = :jigyoId].Jiss_Juji_Jigyo_Wariate__c, '既存の割当');
    }

    // 一括割当の実行中（No.30）：登録の開始時に実行中、整合性チェック・登録の開始後に開始（ロックして取得し直す）
    @IsTest
    static void register_ikkatsuRunning() {
        Juj_JigyoCsvCheckController.JigyoData data = jigyoData(
            JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                row('meisai', 2, JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY3, 'bosyuNinzu' => '1' }, null)
            }
        );
        Juji_Jigyo__c running = jigyo(JIGYO_NO);
        Integer meisaiCount = [SELECT COUNT() FROM Juji_Jigyo_Meisai__c WHERE Juji_Meisai_Juji_Jigyo__c = :running.Id];

        // 登録の開始後（既存データの取得後）に 一括割当 が開始された場合
        Juj_JigyoCsvRegisterController service = new Juj_JigyoCsvRegisterController(USER_JIMUKYOKU, '000');
        service.load(new List<Juj_JigyoCsvCheckController.JigyoData>{ data });
        update new Juji_Jigyo__c(Id = running.Id, Juji_Batch_Processing_Status__c = true);
        Juj_JigyoCsvRegisterController.RegisterResult started = new Juj_JigyoCsvRegisterController.RegisterResult('key');
        service.registerOne(data, started);

        // 登録の開始時に実行中の場合
        Juj_JigyoCsvRegisterController.RegisterResult already = register(new List<Juj_JigyoCsvCheckController.JigyoData>{ data }, USER_JIMUKYOKU)[0];

        for (Juj_JigyoCsvRegisterController.RegisterResult r : new List<Juj_JigyoCsvRegisterController.RegisterResult>{ started, already }) {
            Assert.isFalse(r.registered, '登録しない');
            Assert.areEqual(1, r.errors.size(), errorKeys(r));
            Assert.areEqual(30, r.errors[0].checkNo);
            Assert.areEqual('WLP029-0024', r.errors[0].messageId);
            Assert.isTrue(String.isNotBlank(r.errors[0].x), '一括割当の開始日時');
        }
        Assert.areEqual(meisaiCount, [SELECT COUNT() FROM Juji_Jigyo_Meisai__c WHERE Juji_Meisai_Juji_Jigyo__c = :running.Id], '明細は登録されない');
    }

    // 支部ユーザ：支部ユーザ操作は 不可（CSV の値を使わない。D-32）
    @IsTest
    static void register_sibuUser() {
        Juj_JigyoCsvCheckController.RowData r = jigyoRow(2, NEW_JIGYO_NO);
        r.api.put('sibuUserSosa', '1');
        Test.startTest();
        List<Juj_JigyoCsvRegisterController.RegisterResult> results = Juj_JigyoCsvRegisterController.register(
            new List<Juj_JigyoCsvCheckController.JigyoData>{ jigyoData(NEW_JIGYO_NO, new List<Juj_JigyoCsvCheckController.RowData>{ r }) },
            USER_SIBU,
            SIBU_CODE
        );
        Test.stopTest();
        Assert.isTrue(results[0].registered, errorKeys(results[0]));
        Juji_Jigyo__c j = [SELECT Juji_Sibu_User_Sosa__c, Juji_Sakusei_Sibu_Code__c FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :NEW_JIGYO_NO];
        Assert.areEqual('2', j.Juji_Sibu_User_Sosa__c, '支部ユーザ：不可');
        Assert.areEqual(SIBU_CODE, j.Juji_Sakusei_Sibu_Code__c, '作成支部コード＝支部ユーザの支部コード');
    }

    // 登録エラー（DML）：その事業で登録したデータをすべて取り消し、エラーを行に付ける。他の事業は登録する
    @IsTest
    static void register_dmlError_rollback() {
        Juj_JigyoCsvCheckController.JigyoData bad = jigyoData(
            NEW_JIGYO_NO,
            new List<Juj_JigyoCsvCheckController.RowData>{
                jigyoRow(2, NEW_JIGYO_NO),
                row('meisai', 2, NEW_JIGYO_NO, new Map<String, String>{ 'jisiNengapi' => DAY3, 'bosyuNinzu' => '1' }, null),
                row('jisseki', 2, NEW_JIGYO_NO, new Map<String, String>{
                    'torokuNo' => MEMBER_NO, 'jujiNengapi' => DAY3, 'kaisiJikoku' => '0900', 'syuryoJikoku' => '1700', 'zeirisiKubun' => '1', 'jujiJiseki' => '1',
                    'kozaMeigi' => 'ア'.repeat(31) // 30 桁を超える（ファイル内チェックを通らない値で DML エラーを起こす）
                }, new Map<String, String>{ 'zeirisiKubun' => '1' })
            }
        );
        Juj_JigyoCsvCheckController.JigyoData good = jigyoData(NEW_JIGYO_NO2, new List<Juj_JigyoCsvCheckController.RowData>{ jigyoRow(3, NEW_JIGYO_NO2) });
        List<Juj_JigyoCsvRegisterController.RegisterResult> results = register(new List<Juj_JigyoCsvCheckController.JigyoData>{ bad, good }, USER_JIMUKYOKU);

        Assert.isFalse(results[0].registered, '登録エラー');
        Assert.areEqual(1, results[0].errors.size(), errorKeys(results[0]));
        Assert.areEqual('jisseki', results[0].errors[0].fileKey, 'エラーの行（ファイル）');
        Assert.areEqual(2, results[0].errors[0].lineNo, 'エラーの行（行番号）');
        Assert.areEqual(Juj_JigyoCsvRegisterController.MSG_REGISTER, results[0].errors[0].messageId, 'メッセージ');
        Assert.isNull(results[0].errors[0].checkNo, 'チェック No. なし');
        Assert.isFalse(results[0].errors[0].x.substringAfterLast('［').contains('__c'), '［］内の項目は API 名でなくラベル：' + results[0].errors[0].x);
        Assert.areEqual(0, [SELECT COUNT() FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :NEW_JIGYO_NO], '事業・明細を取り消し');
        Assert.isTrue(results[1].registered, errorKeys(results[1]));
    }

    // コントローラ経由（JSON）
    @IsTest
    static void registerJigyo_viaController() {
        String requestJson = JSON.serialize(new Map<String, Object>{
            'jigyoList' => new List<Object>{
                new Map<String, Object>{
                    'key' => NEW_JIGYO_NO + '|' + BASYO_NO + '|' + NENDO,
                    'jigyoNo' => NEW_JIGYO_NO,
                    'basyoNo' => BASYO_NO,
                    'nendo' => NENDO,
                    'hasCsvJigyo' => true,
                    'csvJigyoFlags' => new Map<String, String>(),
                    'rows' => new List<Object>{
                        new Map<String, Object>{
                            'fileKey' => 'jigyo',
                            'lineNo' => 2,
                            'data' => jigyoRow(2, NEW_JIGYO_NO).data,
                            'api' => jigyoRow(2, NEW_JIGYO_NO).api
                        }
                    }
                }
            }
        });
        Test.startTest();
        Map<String, Object> result = Juj_JigyoCsvRegisterController.registerJigyo(requestJson);
        Test.stopTest();
        List<Juj_JigyoCsvRegisterController.RegisterResult> results = (List<Juj_JigyoCsvRegisterController.RegisterResult>) result.get('results');
        Assert.areEqual(1, results.size(), '事業 1 件');
        Assert.isTrue(results[0].registered, errorKeys(results[0]));
        Assert.areEqual(NEW_JIGYO_NO + '|' + BASYO_NO + '|' + NENDO, results[0].key, '事業キー');
    }

    // 部品：項目ラベル
    @IsTest
    static void fieldLabel() {
        Map<String, Schema.SObjectField> fieldMap = Schema.SObjectType.Juji_Jigyo_Jisseki__c.fields.getMap();
        Assert.areEqual(
            Schema.SObjectType.Juji_Jigyo_Jisseki__c.fields.Jiss_Biko__c.getLabel(),
            Juj_JigyoCsvRegisterController.fieldLabel(fieldMap, 'Jiss_Biko__c'),
            'ラベル'
        );
        Assert.areEqual('Unknown__c', Juj_JigyoCsvRegisterController.fieldLabel(fieldMap, 'Unknown__c'), '取得できない場合は API 名');
    }

    // 部品：時間・実施時間帯明細
    @IsTest
    static void helpers() {
        Assert.areEqual(Time.newInstance(13, 5, 0, 0), Juj_JigyoCsvRegisterController.toTime('1305'), 'HHmm');
        Assert.isNull(Juj_JigyoCsvRegisterController.toTime(''), '空');
        Assert.isNull(Juj_JigyoCsvRegisterController.toJikantaiJson(new List<String>(), new Map<String, Integer>()), '時間帯なし');
        Assert.areEqual(
            '[{"startTime":"09:00","endTime":"10:00","count":2}]',
            Juj_JigyoCsvRegisterController.toJikantaiJson(new List<String>{ '0900-1000' }, new Map<String, Integer>{ '0900-1000' => 2 }),
            'JSON'
        );
    }
}
