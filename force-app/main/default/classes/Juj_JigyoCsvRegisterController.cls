/**
 * 従事事業CSV登録（ファイル一括登録）事業単位の登録（設計書「32-2」）
 * ・LWC がチェック（ファイル内チェック・整合性チェック（Juj_JigyoCsvCheckController））でエラーがないことを確認した後、事業ごとに呼び出す。
 *   1 回の呼出しで登録する事業数は LWC の定数（REGISTER_JIGYO_PER_CALL）。ガバナ制限は呼出し単位で共有する。
 * ・事業ごとに Savepoint を設定する（1 事業＝1 トランザクション相当）。事業の中でエラーがあれば、その事業で登録・更新したデータをすべて取り消し、次の事業を続ける（F-2・F-3）。
 * ・登録の直前の再チェックは 一括割当の実行中（lockJigyo）のみ行う（12/23）。他は行わない（11/16 本人。チェックから登録までの間に他のユーザが同じ事業を更新する可能性は低く、時間がかかるため。F-10）。
 * ・コード項目は LWC が作った登録する値（RowData.api。選択リストはコード、口座指定は true／false、登録しない値は除く）を設定する。変換表は LWC の 1 か所のみ（D-54）。
 * ・受け渡しの形（JigyoData・RowData・CheckError）は Juj_JigyoCsvCheckController と共通。
 * ・共有：クラスは with sharing。登録・更新（JigyoRegistration）と取込ユーザに見えないレコードの検索（CrossQuery）は without sharing の内部クラスで行う。
 */
public with sharing class Juj_JigyoCsvRegisterController {
    // ファイル（LWC の FILE_KEY）
    private static final String F_JIGYO = 'jigyo';
    private static final String F_MEISAI = 'meisai';
    private static final String F_OUBO = 'oubo';
    private static final String F_OUBO_MEISAI = 'ouboMeisai';
    private static final String F_WARIATE = 'wariate';
    private static final String F_JISSEKI = 'jisseki';
    private static final List<String> FILE_KEYS = new List<String>{ F_JIGYO, F_MEISAI, F_OUBO, F_OUBO_MEISAI, F_WARIATE, F_JISSEKI };

    // 省略時の値（選択リストの API 参照名）
    private static final String ZEI_DEFAULT = '1'; // 謝金額・交通費額 内税・外税「内税」（D-37。入力規則 9・13。従事事業の選択リストはコード。D-53）
    private static final String HISU_DEFAULT = '0'; // 応募時必須入力項目フラグ「省略可」
    private static final String NINI_DEFAULT = '0'; // 応募時任意入力項目フラグ「禁止」
    private static final String NET_KUBUN_DEFAULT = '0'; // インターネット募集区分「募集しない」
    private static final String SOSA_SIBU_USER = '2'; // 「不可」。支部ユーザが取り込んだ事業の 支部ユーザ操作【要確認 D-32】
    private static final String FLAG_OFF = '0'; // 従事可能曜日・割当の各フラグ
    private static final String FLAG_ON = '1';

    @TestVisible
    private static final String MSG_REGISTER = 'WLP029-0031'; // 登録できませんでした。（xxxxx）【要確認 C-8】
    private static final String X_JIGYO = '従事事業';
    private static final Set<String> SIBU_USER_TYPES = new Set<String>{ 'SIBU', 'SIBUREN' };

    private final String userType;
    private final String userSibuCode; // 作成支部コード（事務局ユーザは本会の支部コード。D-31）

    // 登録に使うマスタ・既存データ（1 回の呼出しの事業分をまとめて取得する）
    private Map<String, Juji_Basyo_Master__c> basyoByNo = new Map<String, Juji_Basyo_Master__c>(); // 従事場所No → 従事場所マスタ
    private Map<String, Id> sibuIdByCode = new Map<String, Id>(); // 支部コード → 事務所・法人（支部）
    @TestVisible
    private static Id kaiIdForQuery; // 支部コードで 事務所・法人 を検索するときの会（整合性チェックと同じ。null は絞らない）
    private Map<String, Juji_Jigyo__c> jigyoByKey = new Map<String, Juji_Jigyo__c>(); // 従事事業No|従事場所マスタ ID|実施年度 → 既存の従事事業
    private Map<String, Id> contactByNo = new Map<String, Id>(); // 登録番号 → 会員
    private Map<String, Id> soudaninByNo = new Map<String, Id>(); // 相談員番号 → 相談員マスタ
    private Map<String, Id> hojinIdByKey = new Map<String, Id>(); // 法人番号|法人番号枝番 → 事務所・法人【要確認 D-23】
    private Map<String, Juji_Jigyo_Oubo__c> ouboByJigyoPerson = new Map<String, Juji_Jigyo_Oubo__c>(); // 従事事業|従事者 → 既存の従事事業応募
    private Map<String, Juji_Jigyo_Wariate__c> wariByKey = new Map<String, Juji_Jigyo_Wariate__c>(); // 従事事業|従事者|従事年月日|時間帯 → 既存の従事事業割当

    @TestVisible
    private Juj_JigyoCsvRegisterController(String userType, String userSibuCode) {
        this.userType = userType;
        this.userSibuCode = userSibuCode;
    }

    /**
     * 事業単位の登録（LWC。設計書「32-2」）
     * LWC が事業ごと（1 回の事業数は LWC の定数）に順番に呼び出す。事業ごとに Savepoint を設定し、エラーの事業はその事業だけ取り消す。
     * @param requestJson CheckRequest の JSON（事業の全行。行の api にコード項目の登録する値）
     * @return results：List<RegisterResult>（事業ごと。registered＝true は登録済み、false は errors にエラー）
     */
    @AuraEnabled
    public static Map<String, Object> registerJigyo(String requestJson) {
        Juj_JigyoCsvCheckController.CheckRequest request = (Juj_JigyoCsvCheckController.CheckRequest) JSON.deserialize(
            requestJson,
            Juj_JigyoCsvCheckController.CheckRequest.class
        );
        Map<String, Object> user = Juj_JigyoCsvCheckController.resolveLoginUser();
        kaiIdForQuery = (Id) user.get('kaiId');
        List<RegisterResult> results = register(request.jigyoList, (String) user.get('userType'), (String) user.get('sibuCode'));
        return new Map<String, Object>{ 'results' => results };
    }

    /**
     * 事業単位で登録する
     * @param jigyoList     事業ごとの取込データ（事業の全行。整合性チェックと同じ形）
     * @param userType      取込ユーザのユーザ種別（SUPER／JIMUKYOKU／SIBUREN／SIBU）
     * @param userSibuCode  取込ユーザの支部コード（事務局ユーザは本会の支部コード）
     * @return 事業ごとの結果（jigyoList の順）
     */
    public static List<RegisterResult> register(
        List<Juj_JigyoCsvCheckController.JigyoData> jigyoList,
        String userType,
        String userSibuCode
    ) {
        List<RegisterResult> results = new List<RegisterResult>();
        if (jigyoList == null || jigyoList.isEmpty()) {
            return results;
        }
        Juj_JigyoCsvRegisterController service = new Juj_JigyoCsvRegisterController(userType, userSibuCode);

        // ① 登録に使うマスタ・既存データの取得
        service.load(jigyoList);

        // ② 事業ごとの登録
        for (Juj_JigyoCsvCheckController.JigyoData jigyo : jigyoList) {
            RegisterResult result = new RegisterResult(keyOf(jigyo));
            results.add(result);
            service.registerOne(jigyo, result);
        }
        return results;
    }

    // ============================================================
    // マスタ・既存データの取得
    // ============================================================

    @TestVisible
    private void load(List<Juj_JigyoCsvCheckController.JigyoData> jigyoList) {
        Set<String> basyoNos = new Set<String>();
        Set<String> sibuCodes = new Set<String>();
        Set<String> jigyoNos = new Set<String>();
        Set<String> nendos = new Set<String>();
        Set<String> kaiinNos = new Set<String>();
        Set<String> soudaninNos = new Set<String>();
        Set<String> hojinNos = new Set<String>();
        Set<Date> dates = new Set<Date>();
        for (Juj_JigyoCsvCheckController.JigyoData jigyo : jigyoList) {
            basyoNos.add(jigyo.basyoNo);
            jigyoNos.add(jigyo.jigyoNo);
            nendos.add(jigyo.nendo);
            for (Juj_JigyoCsvCheckController.RowData r : rowsOf(jigyo)) {
                if (r.fileKey == F_JIGYO) {
                    addIfNotBlank(sibuCodes, val(r, 'sibuCode'));
                }
                String torokuNo = val(r, 'torokuNo');
                if (String.isNotBlank(torokuNo)) {
                    (Juj_JigyoCsvCheckController.isSoudaninNo(torokuNo) ? soudaninNos : kaiinNos).add(torokuNo);
                }
                addIfNotBlank(hojinNos, val(r, 'hojinNo'));
                if (r.fileKey == F_JISSEKI) {
                    addIfNotNull(dates, Juj_JigyoCsvCheckController.toDate(val(r, 'jujiNengapi')));
                }
            }
        }

        CrossQuery cross = new CrossQuery();
        for (Juji_Basyo_Master__c b : queryBasyos(basyoNos)) {
            basyoByNo.put(b.JujM_Juji_Basyo_No__c, b);
        }
        if (!sibuCodes.isEmpty()) {
            for (Account a : Juj_JigyoCsvCheckController.querySibus(sibuCodes, kaiIdForQuery)) {
                if (!sibuIdByCode.containsKey(a.Jims_Sibu_Code__c)) {
                    sibuIdByCode.put(a.Jims_Sibu_Code__c, a.Id); // 取込ユーザの会で絞る。会が分からない場合に同じ支部コードが複数あれば先の 1 件
                }
            }
        }
        if (!hojinNos.isEmpty()) {
            // 整合性チェックと同じ条件（従事事業の会の法人。枝番は 3 桁に 0 埋め）
            for (Account a : Juj_JigyoCsvCheckController.queryHojins(hojinNos, Juj_JigyoCsvCheckController.jigyoKaiIds(basyoByNo.values(), kaiIdForQuery))) {
                String k = Juj_JigyoCsvCheckController.hojinKey(a.Jims_Hojin_No__c, a.Jims_Hojin_No_Edaban__c);
                if (!hojinIdByKey.containsKey(k)) {
                    hojinIdByKey.put(k, a.Id);
                }
            }
        }

        Set<Id> basyoIds = new Map<Id, Juji_Basyo_Master__c>(basyoByNo.values()).keySet();
        for (Juji_Jigyo__c j : cross.jigyos(jigyoNos, nendos, basyoIds)) {
            jigyoByKey.put(existingJigyoKey(j.Juji_Juji_Jigyo_No__c, j.Juji_Juji_Basyo_Master__c, j.Juji_Jisi_Nendo__c), j);
        }

        Set<Id> personIds = new Set<Id>();
        if (!kaiinNos.isEmpty()) {
            // 整合性チェックと同じ条件（従事事業の会の Contact。B-31）
            for (Contact k : Juj_JigyoCsvCheckController.queryMembers(kaiinNos, Juj_JigyoCsvCheckController.jigyoKaiIds(basyoByNo.values(), kaiIdForQuery))) {
                if (!contactByNo.containsKey(k.Kaii_Toroku_No__c)) {
                    contactByNo.put(k.Kaii_Toroku_No__c, k.Id);
                }
                personIds.add(k.Id);
            }
        }
        if (!soudaninNos.isEmpty()) {
            for (Soudanin_Master__c s : querySoudanins(soudaninNos)) {
                soudaninByNo.put(s.SouM_Sodanin_No__c, s.Id);
                personIds.add(s.Id);
            }
        }

        Set<Id> jigyoIds = new Map<Id, Juji_Jigyo__c>(jigyoByKey.values()).keySet();
        if (jigyoIds.isEmpty() || personIds.isEmpty()) {
            return;
        }
        // 既存の従事事業応募（応募明細の親）
        for (Juji_Jigyo_Oubo__c o : cross.oubos(jigyoIds, personIds)) {
            ouboByJigyoPerson.put(o.Oubo_Juji_Jigyo__c + '|' + personOf(o.Oubo_Kaiin__c, o.Oubo_Soudanin_Master__c), o);
        }
        // 既存の従事事業割当（実績の 従事事業割当、従事フラグの更新）
        if (!dates.isEmpty()) {
            for (Juji_Jigyo_Wariate__c w : cross.wariates(jigyoIds, dates, personIds)) {
                wariByKey.put(
                    w.Wari_Juji_Jigyo__c + '|' + personDateSlotKey(
                        personOf(w.Wari_Kaiin__c, w.Wari_Soudanin_Master__c),
                        w.Wari_Juji_Nengapi__c,
                        slotKey(w.Wari_Kaisi_Jikoku__c, w.Wari_Syuryo_Jikoku__c)
                    ),
                    w
                );
            }
        }
    }

    // ============================================================
    // 事業ごとの登録
    // ============================================================

    /** 1 事業を登録する。エラーの場合は Savepoint まで戻す */
    @TestVisible
    private void registerOne(Juj_JigyoCsvCheckController.JigyoData jigyo, RegisterResult result) {
        Savepoint sp = Database.setSavepoint();
        try {
            if (new JigyoRegistration(this, jigyo, result).run()) {
                result.registered = true;
            } else {
                Database.rollback(sp);
            }
        } catch (Exception e) {
            Database.rollback(sp);
            result.errors.add(jigyoError(jigyo, null, MSG_REGISTER, e.getMessage()));
        }
    }

    /** 1 事業分の登録処理（登録・更新は without sharing：支部ユーザは本会作成の事業を参照のみの場合がある。対象の事業は整合性チェック No.26・27 で判定済み） */
    private without sharing class JigyoRegistration {
        private final Juj_JigyoCsvRegisterController s;
        private final Juj_JigyoCsvCheckController.JigyoData jigyo;
        private final RegisterResult result;
        private final Map<String, List<Juj_JigyoCsvCheckController.RowData>> rowsByFile = new Map<String, List<Juj_JigyoCsvCheckController.RowData>>();
        private final Juji_Basyo_Master__c basyo;
        private Id jigyoId;
        private final Map<Id, Id> ouboIdByPerson = new Map<Id, Id>(); // 従事者 → 従事事業応募（既存＋登録）
        private final Map<String, Id> wariIdByKey = new Map<String, Id>(); // 従事者|従事年月日|時間帯 → 従事事業割当（既存＋登録）

        JigyoRegistration(
            Juj_JigyoCsvRegisterController s,
            Juj_JigyoCsvCheckController.JigyoData jigyo,
            RegisterResult result
        ) {
            this.s = s;
            this.jigyo = jigyo;
            this.result = result;
            for (String fileKey : FILE_KEYS) {
                rowsByFile.put(fileKey, new List<Juj_JigyoCsvCheckController.RowData>());
            }
            for (Juj_JigyoCsvCheckController.RowData r : rowsOf(jigyo)) {
                if (rowsByFile.containsKey(r.fileKey)) {
                    rowsByFile.get(r.fileKey).add(r);
                }
            }
            this.basyo = s.basyoByNo.get(jigyo.basyoNo);
        }

        List<Juj_JigyoCsvCheckController.RowData> rows(String fileKey) {
            return rowsByFile.get(fileKey);
        }

        /** @return すべて登録できた場合 true */
        Boolean run() {
            return insertJigyo() && insertMeisai() && insertOubo() && insertOuboMeisai() && insertWariate() && insertJisseki();
        }

        /**
         * 既存の従事事業をロックし、一括割当の実行中でないことを確認する（整合性チェック No.30 の後に開始された場合。12/23）
         * ロックはトランザクションの終了まで続くため、登録中に一括割当は開始できない（開始時に従事事業のバッチ処理ステータスを更新するため）
         * @return 登録してよい場合 true
         */
        private Boolean lockJigyo(Juji_Jigyo__c existing) {
            Juji_Jigyo__c current = existing;
            if (existing.Juji_Batch_Processing_Status__c != true) { // 実行中と分かっている場合はロックを待たない
                List<Juji_Jigyo__c> locked = [
                    SELECT Id, Juji_Batch_Processing_Status__c, LastModifiedDate
                    FROM Juji_Jigyo__c
                    WHERE Id = :existing.Id
                    FOR UPDATE
                ];
                if (locked.isEmpty()) {
                    result.errors.add(jigyoError(jigyo, 29, 'SYSTEM-7002', X_JIGYO));
                    return false;
                }
                current = locked[0];
            }
            if (current.Juji_Batch_Processing_Status__c == true) {
                result.errors.add(jigyoError(jigyo, 30, 'WLP029-0024', Juj_JigyoCsvCheckController.ikkatsuStart(current.LastModifiedDate)));
                return false;
            }
            return true;
        }

        // ---------- ④-1 従事事業 ----------
        Boolean insertJigyo() {
            Juji_Jigyo__c existing = basyo == null ? null : s.jigyoByKey.get(existingJigyoKey(jigyo.jigyoNo, basyo.Id, jigyo.nendo));
            if (rows(F_JIGYO).isEmpty()) {
                jigyoId = existing?.Id;
                if (jigyoId == null) {
                    // 整合性チェック No.29 で判定済み（チェックの後に削除された場合のみ）
                    result.errors.add(jigyoError(jigyo, 29, 'SYSTEM-7002', X_JIGYO));
                    return false;
                }
                if (!lockJigyo(existing)) {
                    return false;
                }
                // 既存の事業に追加する場合：既存の応募・割当を親・参照に使う
                for (Juji_Jigyo_Oubo__c o : s.ouboByJigyoPerson.values()) {
                    if (o.Oubo_Juji_Jigyo__c == jigyoId) {
                        ouboIdByPerson.put(personOf(o.Oubo_Kaiin__c, o.Oubo_Soudanin_Master__c), o.Id);
                    }
                }
                for (String k : s.wariByKey.keySet()) {
                    if (k.startsWith(jigyoId + '|')) {
                        wariIdByKey.put(k.substringAfter('|'), s.wariByKey.get(k).Id);
                    }
                }
                return true;
            }
            Juj_JigyoCsvCheckController.RowData r = rows(F_JIGYO)[0];
            Boolean sibuUser = SIBU_USER_TYPES.contains(s.userType);
            Juji_Jigyo__c j = new Juji_Jigyo__c(
                Juji_Juji_Jigyo_No__c = jigyo.jigyoNo,
                Juji_Jisi_Nendo__c = jigyo.nendo,
                Juji_Juji_Jigyo_Name__c = text(r, 'jigyoName'),
                Juji_Jimusyo_Hojin__c = s.sibuIdByCode.get(val(r, 'sibuCode')),
                Juji_Juji_Basyo_Master__c = basyo?.Id,
                Juji_Sakusei_Sibu_Code__c = s.userSibuCode, // 【要確認 D-31】
                Juji_Jigyo_Kubun__c = api(r, 'jigyoKubun'),
                Juji_Syakin_Siharai_Hoho__c = api(r, 'syakinHoho'),
                Juji_Syakin_Tani_Kubun__c = api(r, 'syakinTani'),
                Juji_Syakingaku__c = dec(r, 'syakingaku'),
                Juji_Syakingaku_Utizei_Sotozei__c = apiOr(r, 'syakinZei', ZEI_DEFAULT),
                Juji_Kotuhi_Siharai_Hoho__c = api(r, 'kotuhiHoho'),
                Juji_Kotuhi_Kazei_Kubun__c = api(r, 'kotuhiKazei'),
                Juji_Kotuhigaku__c = dec(r, 'kotuhigaku'),
                Juji_Kotuhigaku_Utizei_Sotozei__c = apiOr(r, 'kotuhiZei', ZEI_DEFAULT),
                Juji_Siharai_Tyosyo_Kubun_Syakin__c = api(r, 'tyosyoSyakin'),
                Juji_Siharai_Tyosyo_Kubun_Name_Syakin__c = text(r, 'tyosyoSyakinName'),
                Juji_Siharai_Tyosyo_Kubun_Kotuhi__c = api(r, 'tyosyoKotuhi'),
                Juji_Siharai_Tyosyo_Kubun_Name_Kotuhi__c = text(r, 'tyosyoKotuhiName'),
                Juji_Biko__c = text(r, 'biko'),
                Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c = apiOr(r, 'hisuYobi', HISU_DEFAULT),
                Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c = apiOr(r, 'hisuKanoHi', HISU_DEFAULT),
                Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c = apiOr(r, 'hisuKiboNisu', HISU_DEFAULT),
                Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c = apiOr(r, 'hisuSkill', HISU_DEFAULT),
                Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c = apiOr(r, 'niniSkill', NINI_DEFAULT),
                // スキルの対象税目フラグ（チェックボックス。1：オン、0・空：オフ。「42」）
                Juji_Skill_Syotoku_Zei__c = api(r, 'taisyoSyotoku') == 'true',
                Juji_Skill_Hojin_Zei__c = api(r, 'taisyoHojin') == 'true',
                Juji_Skill_Sisan_Zei__c = api(r, 'taisyoSisan') == 'true',
                Juji_Skill_Syohi_Zei__c = api(r, 'taisyoSyohi') == 'true',
                Juji_Skill_Kaisyaho__c = api(r, 'taisyoKaisyaho') == 'true',
                Juji_Skill_Zaimu_Kaikei__c = api(r, 'taisyoZaimu') == 'true',
                Juji_Skill_Joto_Sanrin__c = api(r, 'taisyoJoto') == 'true',
                Juji_Skill_Zoyo_Zei__c = api(r, 'taisyoZoyo') == 'true',
                Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c = apiOr(r, 'niniSkillToki', NINI_DEFAULT),
                Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c = apiOr(r, 'niniTyosyo', NINI_DEFAULT),
                Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c = apiOr(r, 'niniSodan', NINI_DEFAULT),
                Juji_Internet_Bosyu_Kubun__c = apiOr(r, 'netKubun', NET_KUBUN_DEFAULT),
                Juji_Internet_Bosyu_Taisyo__c = api(r, 'netTaisyo'),
                Juji_Internet_Bosyu_Kikan_From__c = Juj_JigyoCsvCheckController.toDate(val(r, 'netKikanFrom')), // 【要確認 D-34】
                Juji_Internet_Bosyu_Kikan_To__c = Juj_JigyoCsvCheckController.toDate(val(r, 'netKikanTo')),
                Juji_Sibu_User_Sosa__c = sibuUser ? SOSA_SIBU_USER : api(r, 'sibuUserSosa') // 【要確認 D-32】
            );
            if (!save(new List<SObject>{ j }, new List<Juj_JigyoCsvCheckController.RowData>{ r }, true)) {
                return false;
            }
            jigyoId = j.Id;
            return true;
        }

        // ---------- ④-2 従事事業明細 ----------
        Boolean insertMeisai() {
            List<SObject> records = new List<SObject>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_MEISAI)) {
                // 時間帯：実施時間帯 → 開始時間・終了時間 → 従事場所マスタ の順（D-55）。チェック（No.35～37・40・56）と同じ部品で求める
                Map<String, Integer> counts = Juj_JigyoCsvCheckController.csvMeisaiSlotsOf(r, basyo);
                List<String> slots = new List<String>(counts.keySet());
                slots.sort(); // HHmm-HHmm の文字列順＝開始時間の順
                Time kaisi = toTime(val(r, 'kaisiJikoku'));
                Time syuryo = toTime(val(r, 'syuryoJikoku'));
                if (kaisi == null && !slots.isEmpty()) {
                    kaisi = toTime(slots[0].substringBefore('-')); // 最初の時間帯の開始
                }
                if (syuryo == null && !slots.isEmpty()) {
                    syuryo = toTime(latestEnd(slots)); // 最後に終わる時間帯の終了
                }
                records.add(
                    new Juji_Jigyo_Meisai__c(
                        Juji_Meisai_Juji_Jigyo__c = jigyoId,
                        Juji_Meisai_Jisi_Nengapi__c = Juj_JigyoCsvCheckController.toDate(val(r, 'jisiNengapi')),
                        Juji_Meisai_Bosyu_Ninzu__c = dec(r, 'bosyuNinzu'),
                        Juji_Meisai_Kaisi_Jikoku__c = kaisi,
                        Juji_Meisai_Syuryo_Jikoku__c = syuryo,
                        Juji_Meisai_JisshiJikantai_Meisai__c = toJikantaiJson(slots, counts),
                        Juji_Meisai_Biko__c = text(r, 'biko')
                    )
                );
            }
            return save(records, rows(F_MEISAI), true);
        }

        // ---------- ④-3 従事事業応募 ----------
        Boolean insertOubo() {
            // 従事可能日入力状況 は登録しない（11/16 本人。D-11）
            List<SObject> records = new List<SObject>();
            List<Id> persons = new List<Id>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_OUBO)) {
                String torokuNo = val(r, 'torokuNo');
                Boolean soudanin = Juj_JigyoCsvCheckController.isSoudaninNo(torokuNo);
                Id person = s.personOfNo(torokuNo);
                persons.add(person);
                records.add(
                    new Juji_Jigyo_Oubo__c(
                        Oubo_Juji_Jigyo__c = jigyoId,
                        Oubo_Kaiin__c = soudanin ? null : person, // 登録番号が 9 で始まる 7 桁か で判定（D-16）。会員区分は登録しない
                        Oubo_Soudanin_Master__c = soudanin ? person : null,
                        Oubo_Uketuke_No__c = dec(r, 'uketukeNo'), // 最終受付番号は登録しない（D-12）
                        Oubo_Juji_Kano_Yobi_Flag_Sun__c = apiOr(r, 'yobiSun', FLAG_OFF),
                        Oubo_Juji_Kano_Yobi_Flag_Mon__c = apiOr(r, 'yobiMon', FLAG_OFF),
                        Oubo_Juji_Kano_Yobi_Flag_Tue__c = apiOr(r, 'yobiTue', FLAG_OFF),
                        Oubo_Juji_Kano_Yobi_Flag_Wed__c = apiOr(r, 'yobiWed', FLAG_OFF),
                        Oubo_Juji_Kano_Yobi_Flag_Thu__c = apiOr(r, 'yobiThu', FLAG_OFF),
                        Oubo_Juji_Kano_Yobi_Flag_Fri__c = apiOr(r, 'yobiFri', FLAG_OFF),
                        Oubo_Juji_Kano_Yobi_Flag_Sat__c = apiOr(r, 'yobiSat', FLAG_OFF),
                        Oubo_Kibo_Juji_Nisu__c = dec(r, 'kiboNisu'),
                        Oubo_Juji_Keiken__c = api(r, 'jujiKeiken'),
                        Oubo_Skill_Syotoku_Zei__c = api(r, 'skillSyotoku'),
                        Oubo_Skill_Hojin_Zei__c = api(r, 'skillHojin'),
                        Oubo_Skill_Sisan_Zei__c = api(r, 'skillSisan'),
                        Oubo_Skill_Syohi_Zei__c = api(r, 'skillSyohi'),
                        Oubo_Skill_Kaisyaho__c = api(r, 'skillKaisyaho'),
                        Oubo_Skill_Zaimu_Kaikei__c = api(r, 'skillZaimu'),
                        Oubo_Skill_Joto_Sanrin__c = api(r, 'skillJoto'),
                        Oubo_Skill_Zoyo_Zei__c = api(r, 'skillZoyo'),
                        Oubo_Skill_Toki_Jiko__c = text(r, 'skillToki'),
                        Oubo_Tyosyo_Ronbun__c = text(r, 'tyosyoRonbun'),
                        Oubo_Sodan_Kamoku__c = text(r, 'sodanKamoku'),
                        Oubo_Biko__c = text(r, 'biko'),
                        Oubo_Renrakusaki_Kotei_No__c = text(r, 'kotei'),
                        Oubo_Renrakusaki_Tel_No__c = text(r, 'keitai'),
                        Oubo_Renrakusaki_Fax_No__c = text(r, 'fax'),
                        Oubo_Renrakusaki_Mail__c = text(r, 'mail')
                    )
                );
            }
            if (!save(records, rows(F_OUBO), true)) {
                return false;
            }
            for (Integer i = 0; i < records.size(); i++) {
                ouboIdByPerson.put(persons[i], records[i].Id);
            }
            return true;
        }

        // ---------- ④-4 従事事業応募明細 ----------
        Boolean insertOuboMeisai() {
            List<SObject> records = new List<SObject>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_OUBO_MEISAI)) {
                records.add(
                    new Juji_Jigyo_Oubo_Meisai__c(
                        Oubo_Meisa_Juji_Jigyo_Oubo__c = ouboIdByPerson.get(s.personOfNo(val(r, 'torokuNo'))), // 整合性チェック No.59 で存在を確認済み
                        Oubo_Meisa_Juji_Jigyo__c = jigyoId,
                        Oubo_Meisa_Juji_Kano_Nengapi__c = Juj_JigyoCsvCheckController.toDate(val(r, 'jujiKanoBi')),
                        Oubo_Meisai_Kaisi_Jikoku__c = toTime(val(r, 'kaisiJikoku')), // D-55
                        Oubo_Meisai_Syuryo_Jikoku__c = toTime(val(r, 'syuryoJikoku'))
                    )
                );
            }
            return save(records, rows(F_OUBO_MEISAI), true);
        }

        // ---------- ④-5 従事事業割当 ----------
        Boolean insertWariate() {
            // 実績がある 従事者・従事年月日・時間帯（従事フラグ。現行 ⑤ の更新を登録時に設定する。D-25）
            Set<String> jissekiKeys = new Set<String>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_JISSEKI)) {
                jissekiKeys.add(ownKey(r, 'jujiNengapi'));
            }
            List<SObject> records = new List<SObject>();
            List<String> keys = new List<String>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_WARIATE)) {
                String torokuNo = val(r, 'torokuNo');
                Boolean soudanin = Juj_JigyoCsvCheckController.isSoudaninNo(torokuNo);
                Id person = s.personOfNo(torokuNo);
                String k = ownKey(r, 'jujiNengapi');
                keys.add(k);
                records.add(
                    new Juji_Jigyo_Wariate__c(
                        Wari_Juji_Jigyo__c = jigyoId,
                        Wari_Juji_Jigyo_No__c = jigyo.jigyoNo,
                        Wari_Jisi_Nendo__c = jigyo.nendo,
                        Wari_Juji_Nengapi__c = Juj_JigyoCsvCheckController.toDate(val(r, 'jujiNengapi')),
                        Wari_Kaisi_Jikoku__c = toTime(val(r, 'kaisiJikoku')), // D-55
                        Wari_Syuryo_Jikoku__c = toTime(val(r, 'syuryoJikoku')),
                        Wari_Kaiin__c = soudanin ? null : person,
                        Wari_Soudanin_Master__c = soudanin ? person : null,
                        Wari_Tuika_Flag__c = apiOr(r, 'tuikaFlag', FLAG_OFF),
                        Wari_Wriate_Flag__c = apiOr(r, 'wariFlag', FLAG_OFF),
                        Wari_Kakutei_Flag__c = apiOr(r, 'kakuteiFlag', FLAG_OFF),
                        Wari_Juji_Flag__c = jissekiKeys.contains(k) ? FLAG_ON : apiOr(r, 'jujiFlag', FLAG_OFF),
                        Wari_Biko__c = text(r, 'biko')
                    )
                );
            }
            if (!save(records, rows(F_WARIATE), true)) {
                return false;
            }
            for (Integer i = 0; i < records.size(); i++) {
                wariIdByKey.put(keys[i], records[i].Id);
            }
            return true;
        }

        // ---------- ④-6 従事事業実績、⑤ 従事事業割当（従事フラグ）----------
        Boolean insertJisseki() {
            List<SObject> records = new List<SObject>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_JISSEKI)) {
                String torokuNo = val(r, 'torokuNo');
                Boolean soudanin = Juj_JigyoCsvCheckController.isSoudaninNo(torokuNo);
                Id person = s.personOfNo(torokuNo);
                String hojinKey = String.isBlank(val(r, 'hojinNo')) ? null : Juj_JigyoCsvCheckController.hojinKey(val(r, 'hojinNo'), val(r, 'hojinEdaban'));
                Decimal syakingaku = dec(r, 'syakingaku');
                Decimal syakinGensen = decOr(r, 'syakinGensen', 0);
                Decimal kotuhigaku = dec(r, 'kotuhigaku');
                Decimal kotuhiGensen = dec(r, 'kotuhiGensen');
                Decimal tyosei = decOr(r, 'tyoseiKingaku', 0);
                Decimal furikomigaku = dec(r, 'furikomigaku');
                if (furikomigaku == null) {
                    furikomigaku = nz(syakingaku) - syakinGensen + nz(kotuhigaku) - nz(kotuhiGensen) + tyosei;
                }
                records.add(
                    new Juji_Jigyo_Jisseki__c(
                        Jiss_Juji_Jigyo__c = jigyoId,
                        Jiss_Juji_Jigyo_No__c = jigyo.jigyoNo,
                        Jiss_Jisi_Nendo__c = jigyo.nendo,
                        Jiss_Juji_Nengapi__c = Juj_JigyoCsvCheckController.toDate(val(r, 'jujiNengapi')),
                        Jiss_Kaisi_Jikoku__c = toTime(val(r, 'kaisiJikoku')), // D-55
                        Jiss_Syuryo_Jikoku__c = toTime(val(r, 'syuryoJikoku')),
                        Jiss_Kaiin__c = soudanin ? null : person,
                        Jiss_Soudanin_Master__c = soudanin ? person : null,
                        Jiss_Juji_Jigyo_Wariate__c = wariIdByKey.get(ownKey(r, 'jujiNengapi')), // 同じ従事者・従事年月日・時間帯の割当。ない場合は空【要確認 D-25】
                        Jiss_Oya_Zeirisi_No__c = val(r, 'oyaNo'), // 親税理士番号（12/14：org でテキスト項目に変更。補助開業は入力規則で必須）
                        Jiss_Jimusyo_Hojin__c = hojinKey == null ? null : s.hojinIdByKey.get(hojinKey), // 【要確認 D-23】
                        Jiss_Zeirisi_Kubun__c = api(r, 'zeirisiKubun'), // 1～8（7・8 は相談員。11/24 選択リストに追加。D-59）
                        Jiss_Juji_Jiseki__c = dec(r, 'jujiJiseki'),
                        Jiss_Syakingaku__c = syakingaku,
                        Jiss_Syakin_Syohi_Zeigaku__c = dec(r, 'syakinSyohi'),
                        Jiss_Syakin_Gensen_Zeigaku__c = syakinGensen,
                        Jiss_Syakin_Furikomisaki_Ginko_Code__c = text(r, 'ginkoCode'),
                        Jiss_Syakin_Furikomisaki_Siten_Code__c = text(r, 'sitenCode'),
                        Jiss_Syakin_Furikomisaki_Yokin_Syumoku__c = api(r, 'furikomiSyubetu'),
                        Jiss_Syakin_Furikomisaki_Koza_No__c = text(r, 'kozaNo'),
                        Jiss_Syakin_Furikomisaki_Koza_Meigi__c = text(r, 'kozaMeigi'),
                        Jiss_Syakin_Siharai_Hoho__c = api(r, 'syakinHoho'),
                        Jiss_Kotuhigaku__c = kotuhigaku,
                        Jiss_Kotuhi_Syohi_Zeigaku__c = dec(r, 'kotuhiSyohi'),
                        Jiss_Kotuhi_Gensen_Zeigaku__c = kotuhiGensen,
                        Jiss_Kotuhi_Siharai_Hoho__c = api(r, 'kotuhiHoho'),
                        Jiss_Kotuhi_Kazei_Kubun__c = api(r, 'kotuhiKazei'),
                        Jiss_Siharai_Tyosyo_Kubun_Syakin__c = api(r, 'tyosyoSyakin'),
                        Jiss_Siharai_Tyosyo_Kubun_Name_Syakin__c = text(r, 'tyosyoSyakinName'),
                        Jiss_Siharai_Tyosyo_Kubun_Kotuhi__c = api(r, 'tyosyoKotuhi'),
                        Jiss_Siharai_Tyosyo_Kubun_Name_Kotuhi__c = text(r, 'tyosyoKotuhiName'),
                        Jiss_Biko__c = text(r, 'biko'),
                        Jiss_Koza_Sitei__c = api(r, 'kozaSitei') == 'true', // 1：オン、0・空：オフ
                        Jiss_Tyosei_Kingaku__c = tyosei,
                        Jiss_Furikomigaku__c = furikomigaku
                    )
                );
            }
            if (!save(records, rows(F_JISSEKI), true)) {
                return false;
            }

            // ⑤ 既存の割当の従事フラグ（取込データの割当は ④-5 で設定済み）
            List<SObject> updates = new List<SObject>();
            List<Juj_JigyoCsvCheckController.RowData> updateRows = new List<Juj_JigyoCsvCheckController.RowData>();
            Set<Id> done = new Set<Id>();
            for (Juj_JigyoCsvCheckController.RowData r : rows(F_JISSEKI)) {
                Juji_Jigyo_Wariate__c existing = s.wariByKey.get(jigyoId + '|' + ownKey(r, 'jujiNengapi'));
                if (existing != null && existing.Wari_Juji_Flag__c != FLAG_ON && !done.contains(existing.Id)) {
                    done.add(existing.Id);
                    updates.add(new Juji_Jigyo_Wariate__c(Id = existing.Id, Wari_Juji_Flag__c = FLAG_ON));
                    updateRows.add(r);
                }
            }
            return save(updates, updateRows, false);
        }

        /** 行の 従事者|日付|時間帯 */
        String ownKey(Juj_JigyoCsvCheckController.RowData r, String dateItem) {
            return personDateSlotKey(
                s.personOfNo(val(r, 'torokuNo')),
                Juj_JigyoCsvCheckController.toDate(val(r, dateItem)),
                val(r, 'kaisiJikoku') + '-' + val(r, 'syuryoJikoku')
            );
        }

        /**
         * 登録・更新する（一部のレコードがエラーでも全件を試し、エラーをすべて返す）
         * @param rows    records と同じ順の行（エラーの行番号に使う）
         * @return エラーがない場合 true
         */
        Boolean save(List<SObject> records, List<Juj_JigyoCsvCheckController.RowData> rows, Boolean isInsert) {
            if (records.isEmpty()) {
                return true;
            }
            List<Database.SaveResult> saveResults = isInsert ? Database.insert(records, false) : Database.update(records, false);
            Boolean ok = true;
            for (Integer i = 0; i < saveResults.size(); i++) {
                if (!saveResults[i].isSuccess()) {
                    ok = false;
                    Juj_JigyoCsvCheckController.RowData r = rows[i];
                    result.errors.add(
                        new Juj_JigyoCsvCheckController.CheckError(r.fileKey, r.lineNo, null, MSG_REGISTER, errorText(saveResults[i].getErrors(), records[i].getSObjectType()), null, null)
                    );
                }
            }
            return ok;
        }
    }

    // ============================================================
    // 部品
    // ============================================================

    /** 登録番号から従事者を特定する（9 で始まる 7 桁なら相談員マスタ、それ以外は会員。D-16） */
    private Id personOfNo(String torokuNo) {
        return Juj_JigyoCsvCheckController.isSoudaninNo(torokuNo) ? soudaninByNo.get(torokuNo) : contactByNo.get(torokuNo);
    }

    /** 事業単位のエラー（行に対応しないもの）：従事事業の行、ない場合は事業の最初の行（ファイルの順・行番号の順）に付ける */
    @TestVisible
    private static Juj_JigyoCsvCheckController.CheckError jigyoError(
        Juj_JigyoCsvCheckController.JigyoData jigyo,
        Integer checkNo,
        String messageId,
        String x
    ) {
        Juj_JigyoCsvCheckController.RowData first = null;
        for (String fileKey : FILE_KEYS) {
            for (Juj_JigyoCsvCheckController.RowData r : rowsOf(jigyo)) {
                if (r.fileKey == fileKey && (first == null || first.fileKey != fileKey || r.lineNo < first.lineNo)) {
                    first = r;
                }
            }
            if (first != null) {
                break;
            }
        }
        return new Juj_JigyoCsvCheckController.CheckError(
            first == null ? F_JIGYO : first.fileKey,
            first == null ? 0 : first.lineNo,
            checkNo,
            messageId,
            x,
            null,
            null
        );
    }

    /** DML のエラーの文言（WLP029-0031 の xxxxx）：Salesforce のエラーメッセージ＋［項目ラベル］。複数は「／」で区切る */
    private static String errorText(List<Database.Error> errors, Schema.SObjectType sObjectType) {
        Map<String, Schema.SObjectField> fieldMap = sObjectType.getDescribe().fields.getMap();
        List<String> texts = new List<String>();
        for (Database.Error e : errors) {
            String t = e.getMessage();
            if (e.getFields() != null && !e.getFields().isEmpty()) {
                List<String> labels = new List<String>();
                for (String apiName : e.getFields()) {
                    labels.add(fieldLabel(fieldMap, apiName));
                }
                t += '［' + String.join(labels, '、') + '］';
            }
            texts.add(t);
        }
        return String.join(texts, '／');
    }

    /** 項目の API 名 → 項目ラベル（取得できない場合は API 名） */
    @TestVisible
    private static String fieldLabel(Map<String, Schema.SObjectField> fieldMap, String apiName) {
        Schema.SObjectField field = fieldMap.get(apiName);
        return field == null ? apiName : field.getDescribe().getLabel();
    }

    /** 実施時間帯明細（JSON）：[{"startTime":"HH:mm","endTime":"HH:mm","count":n}]（応募画面 JUJ081 と同じ形。D-55） */
    @TestVisible
    private static String toJikantaiJson(List<String> slots, Map<String, Integer> counts) {
        if (slots.isEmpty()) {
            return null;
        }
        JSONGenerator g = JSON.createGenerator(false);
        g.writeStartArray();
        for (String slot : slots) {
            g.writeStartObject();
            g.writeStringField('startTime', withColon(slot.substringBefore('-')));
            g.writeStringField('endTime', withColon(slot.substringAfter('-')));
            g.writeNumberField('count', counts.get(slot));
            g.writeEndObject();
        }
        g.writeEndArray();
        return g.getAsString();
    }

    /** 時間帯のうち最も遅い終了時間（HHmm） */
    private static String latestEnd(List<String> slots) {
        String latest = null;
        for (String slot : slots) {
            String e = slot.substringAfter('-');
            if (latest == null || e > latest) {
                latest = e;
            }
        }
        return latest;
    }

    private static String withColon(String hhmm) {
        return hhmm.left(2) + ':' + hhmm.right(2);
    }

    /** HHmm → 時間（空は null） */
    @TestVisible
    private static Time toTime(String hhmm) {
        if (String.isBlank(hhmm) || hhmm.length() != 4) {
            return null;
        }
        return Time.newInstance(Integer.valueOf(hhmm.left(2)), Integer.valueOf(hhmm.right(2)), 0, 0);
    }

    private static String slotKey(Time startTime, Time endTime) {
        if (startTime == null || endTime == null) {
            return '';
        }
        return hhmm(startTime) + '-' + hhmm(endTime);
    }

    private static String hhmm(Time t) {
        return String.valueOf(t.hour()).leftPad(2, '0') + String.valueOf(t.minute()).leftPad(2, '0');
    }

    private static String personDateSlotKey(Id person, Date d, String slot) {
        return person + '|' + String.valueOf(d) + '|' + slot;
    }

    private static String existingJigyoKey(String jigyoNo, Id basyoId, String nendo) {
        return jigyoNo + '|' + basyoId + '|' + nendo;
    }

    private static Id personOf(Id kaiin, Id soudanin) {
        return kaiin != null ? kaiin : soudanin;
    }

    private static String keyOf(Juj_JigyoCsvCheckController.JigyoData jigyo) {
        return String.isNotBlank(jigyo.key) ? jigyo.key : Juj_JigyoCsvCheckController.jigyoKey(jigyo.jigyoNo, jigyo.basyoNo, jigyo.nendo);
    }

    private static List<Juj_JigyoCsvCheckController.RowData> rowsOf(Juj_JigyoCsvCheckController.JigyoData jigyo) {
        return jigyo.rows == null ? new List<Juj_JigyoCsvCheckController.RowData>() : jigyo.rows;
    }

    /** CSV の値（ない場合は空文字） */
    private static String val(Juj_JigyoCsvCheckController.RowData r, String name) {
        String v = r.data == null ? null : r.data.get(name);
        return v == null ? '' : v;
    }

    /** CSV の値（空は null） */
    private static String text(Juj_JigyoCsvCheckController.RowData r, String name) {
        String v = val(r, name);
        return String.isBlank(v) ? null : v;
    }

    /** 数値（空は null） */
    private static Decimal dec(Juj_JigyoCsvCheckController.RowData r, String name) {
        String v = val(r, name);
        return String.isBlank(v) ? null : Decimal.valueOf(v);
    }

    private static Decimal decOr(Juj_JigyoCsvCheckController.RowData r, String name, Decimal defaultValue) {
        Decimal v = dec(r, name);
        return v == null ? defaultValue : v;
    }

    private static Decimal nz(Decimal v) {
        return v == null ? 0 : v;
    }

    /** コード項目の登録する値（LWC で作成済み。選択リストはコード。空・登録しない値は null） */
    private static String api(Juj_JigyoCsvCheckController.RowData r, String name) {
        String v = r.api == null ? null : r.api.get(name);
        return String.isBlank(v) ? null : v;
    }

    private static String apiOr(Juj_JigyoCsvCheckController.RowData r, String name, String defaultValue) {
        String v = api(r, name);
        return v == null ? defaultValue : v;
    }

    private static void addIfNotBlank(Set<String> values, String value) {
        if (String.isNotBlank(value)) {
            values.add(value);
        }
    }

    private static void addIfNotNull(Set<Date> values, Date value) {
        if (value != null) {
            values.add(value);
        }
    }

    // ============================================================
    // 検索（with sharing：取込ユーザの共有設定に従う）
    // 会ごとの番号で検索するマスタ。会の区別は共有設定（会の権限）に任せる（整合性チェックと同じ。C-16）
    // ============================================================

    private static List<Juji_Basyo_Master__c> queryBasyos(Set<String> basyoNos) {
        return [
            SELECT Id, JujM_Juji_Basyo_No__c, JujM_Sibu_Code__c, JujM_Kaisi_Jikan__c, JujM_Syuryo_Jikan__c, JujM_Zeirishikai__c
            FROM Juji_Basyo_Master__c
            WHERE JujM_Juji_Basyo_No__c IN :basyoNos
        ];
    }

    private static List<Soudanin_Master__c> querySoudanins(Set<String> soudaninNos) {
        return [
            SELECT Id, SouM_Sodanin_No__c
            FROM Soudanin_Master__c
            WHERE SouM_Sodanin_No__c IN :soudaninNos
        ];
    }

    /**
     * 検索（without sharing：取込ユーザに見えないレコードも使う）
     * 共有設定（G-18）が決まるまで：支部ユーザは 本会作成の事業・他支部の会員・法人 等が見えない場合がある
     */
    private without sharing class CrossQuery {
        /** 既存の従事事業：従事事業No＋従事場所マスタ＋実施年度 */
        List<Juji_Jigyo__c> jigyos(Set<String> jigyoNos, Set<String> nendos, Set<Id> basyoIds) {
            return [
                SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Juji_Basyo_Master__c, Juji_Jisi_Nendo__c, Juji_Batch_Processing_Status__c, LastModifiedDate
                FROM Juji_Jigyo__c
                WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c IN :nendos AND Juji_Juji_Basyo_Master__c IN :basyoIds
            ];
        }

        /** 既存の従事事業応募（応募明細の親） */
        List<Juji_Jigyo_Oubo__c> oubos(Set<Id> jigyoIds, Set<Id> personIds) {
            return [
                SELECT Id, Oubo_Juji_Jigyo__c, Oubo_Kaiin__c, Oubo_Soudanin_Master__c
                FROM Juji_Jigyo_Oubo__c
                WHERE Oubo_Juji_Jigyo__c IN :jigyoIds AND (Oubo_Kaiin__c IN :personIds OR Oubo_Soudanin_Master__c IN :personIds)
            ];
        }

        /** 既存の従事事業割当（実績の 従事事業割当、従事フラグの更新） */
        List<Juji_Jigyo_Wariate__c> wariates(Set<Id> jigyoIds, Set<Date> dates, Set<Id> personIds) {
            return [
                SELECT Id, Wari_Juji_Jigyo__c, Wari_Kaiin__c, Wari_Soudanin_Master__c, Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c, Wari_Juji_Flag__c
                FROM Juji_Jigyo_Wariate__c
                WHERE Wari_Juji_Jigyo__c IN :jigyoIds AND Wari_Juji_Nengapi__c IN :dates
                    AND (Wari_Kaiin__c IN :personIds OR Wari_Soudanin_Master__c IN :personIds)
            ];
        }
    }

    // ============================================================
    // 受け渡しの形
    // ============================================================

    /** 事業単位の登録結果 */
    public class RegisterResult {
        @AuraEnabled
        public String key; // 事業キー（JigyoData.key）
        @AuraEnabled
        public Boolean registered = false; // true：登録済み
        @AuraEnabled
        public List<Juj_JigyoCsvCheckController.CheckError> errors = new List<Juj_JigyoCsvCheckController.CheckError>(); // 登録のエラー（登録済みの場合は空）

        public RegisterResult(String key) {
            this.key = key;
        }
    }
}
