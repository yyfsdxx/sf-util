/**
 * 従事事業CSV登録（ファイル一括登録）整合性チェック
 *
 * LWC（juj_JigyoCsvUploader）から呼び出す。登録は Juj_JigyoCsvRegisterController。
 * ・getLoginUserInfo：取込ユーザの情報（画面の初期表示時。ファイル内チェックで使う）
 * ・checkCategory2：設計書「31」■4.入力チェック の区分 2（整合性チェック）のうち、同じ事業の取込データ・既存データで判定するもの
 *   ・LWC から行を一定の行数ずつ受け取る（事業の途中で分かれる場合がある）。行は事業（事業キー＝従事事業No＋従事場所No＋実施年度）ごとにまとめて渡される。
 *   ・同じ事業の取込データとの関連（応募・明細・実績の有無、募集人数、割当の件数）は、LWC が事業の全行から求めて
 *     行の csv～ 項目・事業の hasCsv～ 項目で渡す。リクエスト内の行どうしでは判定しない。
 *   ・他の事業の取込データとの重複（No.70・71・93・94 の取込データの部分）は LWC で判定する。
 *   ・DB は読み取りのみ。既存データは事業・項目ごとに IN 条件でまとめて取得する（ループ内で SOQL を発行しない）。
 *   ・エラーはチェック No. の順に追加する。メッセージの文言は LWC で作る。
 *   ・No.25・30 一括割当実行中は、共通部品 Juj_CommonController.checkIkkatsuExecution と同じ判定
 *     （従事事業.バッチ処理ステータス＝true、開始日時＝従事事業の最終更新日時）を事業をまとめて行う（共通部品は 1 件ずつ例外を発生させるため使わない）。
 * ・LWC との受け渡しは、引数を JSON 文字列、戻り値を Map とする。受け渡しの形（JigyoData・RowData・CheckError）は登録と共通。
 *
 * 共有：クラスは with sharing。取込ユーザに見えないレコードも判定に使う検索のみ、without sharing の内部クラス（CrossQuery）で行う。
 * ・取込ユーザごとの制限（自支部 No.20・26、登録権限 No.27）は共有ではなくユーザ情報で判定する。
 */
public with sharing class Juj_JigyoCsvCheckController {

    // ============================================================
    // 定数
    // ============================================================

    // ファイルの種類（LWC の FILE_KEY と同じ値）
    @TestVisible
    private static final String F_JIGYO = 'jigyo';
    @TestVisible
    private static final String F_MEISAI = 'meisai';
    @TestVisible
    private static final String F_OUBO = 'oubo';
    @TestVisible
    private static final String F_OUBO_MEISAI = 'ouboMeisai';
    @TestVisible
    private static final String F_WARIATE = 'wariate';
    @TestVisible
    private static final String F_JISSEKI = 'jisseki';

    // CSV のコード
    private static final String CSV_ON = '1'; // フラグ・応募時入力項目フラグの 1
    private static final String CSV_KAIIN = '1'; // 会員区分：会員
    private static final String CSV_HIKAIIN = '2'; // 会員区分：非会員

    // 既存データ（選択リスト）の値
    private static final String FLAG_ON = '1'; // 割当フラグ・確定フラグ・従事フラグ【要確認 D-21】
    private static final String HISU_ON = '1'; // 応募時必須入力項目フラグ「必須」（0：省略可。従事事業の選択リストはコード。D-53）
    private static final String NINI_ON = '1'; // 応募時任意入力項目フラグ「許可」（0：禁止）
    private static final String SOSA_KANO = '1'; // 支部ユーザ操作「可能」（2：不可）
    private static final Set<String> TYOKAI_KUBUN_TEISI = new Set<String>{ '業務停止', '業務禁止' }; // No.67 懲戒区分（API 参照名＝表示ラベル）
    private static final String IKKATSU_START_FORMAT = 'yyyy年M月d日 HH:mm'; // No.25・30 開始日時（共通部品と同じ形式）
    private static final String TIME_ZONE = 'Asia/Tokyo';

    // ユーザ種別（USER_TYPE_SIBU・USER_TYPE_SIBUREN）
    private static final Set<String> SIBU_USER_TYPES = new Set<String>{ 'SIBU', 'SIBUREN' };

    // スキル（8 科目）の CSV の項目名
    private static final List<String> SKILLS = new List<String>{
        'skillSyotoku', 'skillHojin', 'skillSisan', 'skillSyohi', 'skillKaisyaho', 'skillZaimu', 'skillJoto', 'skillZoyo'
    };
    // スキルの対象税目フラグ（従事事業。SKILLS と同じ順）：CSV の項目名・従事事業の項目・応募のスキルの項目名（No.96）（「42」）
    private static final List<String> TAISYO = new List<String>{
        'taisyoSyotoku', 'taisyoHojin', 'taisyoSisan', 'taisyoSyohi', 'taisyoKaisyaho', 'taisyoZaimu', 'taisyoJoto', 'taisyoZoyo'
    };
    private static final List<SObjectField> TAISYO_FIELDS = new List<SObjectField>{
        Juji_Jigyo__c.Juji_Skill_Syotoku_Zei__c,
        Juji_Jigyo__c.Juji_Skill_Hojin_Zei__c,
        Juji_Jigyo__c.Juji_Skill_Sisan_Zei__c,
        Juji_Jigyo__c.Juji_Skill_Syohi_Zei__c,
        Juji_Jigyo__c.Juji_Skill_Kaisyaho__c,
        Juji_Jigyo__c.Juji_Skill_Zaimu_Kaikei__c,
        Juji_Jigyo__c.Juji_Skill_Joto_Sanrin__c,
        Juji_Jigyo__c.Juji_Skill_Zoyo_Zei__c
    };
    private static final List<String> SKILL_NAMES = new List<String>{
        'スキル（所得税）', 'スキル（法人税）', 'スキル（資産税）', 'スキル（消費税）',
        'スキル（会社法）', 'スキル（財務会計）', 'スキル（譲渡・山林）', 'スキル（贈与税）'
    };
    // 従事可能曜日フラグ（日～土）の CSV の項目名
    private static final List<String> YOBI = new List<String>{
        'yobiSun', 'yobiMon', 'yobiTue', 'yobiWed', 'yobiThu', 'yobiFri', 'yobiSat'
    };

    // メッセージの置換値
    private static final String X_SIBU_CODE = '支部コード';
    private static final String X_BASYO_NO = '従事場所No';
    private static final String X_BASYO_SIBU_CODE = '従事場所Noの支部コード';
    private static final String X_JIGYO = '従事事業';
    private static final String X_TOROKU_NO = '登録番号';
    private static final String X_UKETUKE_NO = '受付番号';
    private static final String X_OYA_NO = '親税理士番号';
    private static final String X_HOJIN_NO = '法人番号';
    private static final String X_ZEIRISI_KUBUN = '税理士区分';
    private static final String X_JISI_JIKANTAI = '実施時間帯';
    private static final String X_JIKANTAI = '時間帯';
    private static final String X_JUJI_KANOBI_JIKANTAI = '従事可能日・時間帯';
    private static final String X_JUJI_NENGAPI_JIKANTAI = '従事年月日・時間帯';
    private static final String X_MEISAI_SLOT_OF_KANOBI = '従事可能日と同じ実施年月日・時間帯の従事事業明細';
    private static final String X_MEISAI_SLOT_OF_NENGAPI = '従事年月日と同じ実施年月日・時間帯の従事事業明細';
    private static final String JIKANTAI_DEFAULT = 'DEFAULT:'; // LWC：明細に時間帯がない（従事場所マスタの時間を使う）
    // No.87 相談員マスタ.個人法人区分 → CSV の税理士区分（現行 M_相談員 の 個人法人区分 も 7:個人・8:法人）
    private static final Map<String, String> ZEIRISI_BY_KOJIN_HOJIN = new Map<String, String>{ '個人' => '7', '法人' => '8' };
    private static final Map<String, String> ZEIRISI_LABEL = new Map<String, String>{ '7' => '7（非会員個人）', '8' => '8（非会員法人）' };
    private static final String X_GINKO_CODE = '謝金振込先銀行コード';
    private static final String X_SITEN_CODE = '謝金振込先支店コード';
    private static final String X_JISI_NENGAPI = '実施年月日';
    private static final String X_JUJI_KANOBI = '従事可能日';
    private static final String X_JUJI_NENGAPI = '従事年月日';
    private static final String X_OUBO = '従事事業応募';
    private static final String X_OUBO_MEISAI = '従事事業応募明細';
    private static final String X_KIBO_NISU = '希望従事日数';
    private static final String X_SKILL = 'スキル';
    private static final String X_MEISAI_OF_KANOBI = '従事可能日と同じ実施年月日の従事事業明細';
    private static final String X_MEISAI_OF_NENGAPI = '従事年月日と同じ実施年月日の従事事業明細';
    private static final String X_WARI_JISS_OF_KANOBI = '従事可能日の従事事業割当または従事事業実績';
    private static final String X_OTHER_WARIATE = '同じ従事年月日の他事業の従事事業割当';
    private static final String X_OTHER_JISSEKI = '同じ従事年月日の他事業の従事事業実績';

    // No.54：CSV の項目名 → 置換値（応募時任意入力項目フラグはファイル順に対応）
    private static final List<String> NINI_ITEMS = new List<String>{ 'skillToki', 'tyosyoRonbun', 'sodanKamoku' };
    private static final Map<String, String> NINI_ITEM_NAMES = new Map<String, String>{
        'skillToki' => 'スキル特記事項',
        'tyosyoRonbun' => '主な著書、論文',
        'sodanKamoku' => '相談科目'
    };

    // ============================================================
    // 取込ユーザ
    // ============================================================

    // ユーザ種別（LWC の USER_TYPE と同じ値）
    @TestVisible
    private static final String USER_TYPE_SUPER = 'SUPER'; // スーパーユーザ
    @TestVisible
    private static final String USER_TYPE_JIMUKYOKU = 'JIMUKYOKU'; // 事務局
    @TestVisible
    private static final String USER_TYPE_SIBUREN = 'SIBUREN'; // 支部連
    @TestVisible
    private static final String USER_TYPE_SIBU = 'SIBU'; // 支部

    // 共通部品（Juj_CommonController.UserInitInfo.userType）のユーザー区分コード
    private static final String COMMON_TYPE_SIBUREN = '1'; // 支部連
    private static final String COMMON_TYPE_SIBU = '2'; // 支部

    /**
     * 支部コードで 事務所・法人 を検索するときの会（取込ユーザの会の本会の Account）。null は会で絞らない（会の分からないシステム管理者 等）
     * 事務所・法人 は全件参照（公開）のため共有では会を区別できない。支部コードは会ごとの番号のため、会で絞る（12/13）
     */
    @TestVisible
    private static Id kaiIdForQuery;

    @TestVisible
    private static final String HONKAI_SIBU_CODE = '000'; // 本会の支部コード（事務局ユーザの作成支部コード）【要確認 D-31】

    /**
     * 取込ユーザの情報（画面の初期表示時に取得する。ファイル内チェックで使う）
     * @return userType：ユーザ種別（SUPER／JIMUKYOKU／SIBUREN／SIBU）、sibuCode：支部コード（事務局は本会の支部コード）、
     *         honkaiSibuCode：取込ユーザの会の本会の支部コード（No.18）
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getLoginUserInfo() {
        return resolveLoginUser();
    }

    /**
     * ログインユーザのユーザ種別・支部コード（共通部品 Juj_CommonController.getLoginUserInfo から取得する）
     * 整合性チェック・登録では画面から受け取らず、ここで取得し直す（登録：Juj_JigyoCsvRegisterController）
     */
    public static Map<String, Object> resolveLoginUser() {
        Juj_CommonController.UserInitInfo info = Juj_CommonController.getLoginUserInfo();
        Map<String, Object> user = toLoginUser(info);
        Account kai = String.isBlank(info?.shibuId) ? null : resolveKai(Id.valueOf(info.shibuId));
        String honkaiSibuCode = kai == null || String.isBlank(kai.Jims_Sibu_Code__c) ? HONKAI_SIBU_CODE : kai.Jims_Sibu_Code__c;
        user.put('honkaiSibuCode', honkaiSibuCode); // No.18・27 の本会の判定
        user.put('kaiId', kai?.Id); // 支部コードで 事務所・法人 を検索するときの会の条件（No.21・登録）
        if (user.get('userType') == USER_TYPE_SUPER || user.get('userType') == USER_TYPE_JIMUKYOKU) {
            user.put('sibuCode', honkaiSibuCode); // 事務局ユーザの支部コード（作成支部コード）＝本会の支部コード
        }
        return user;
    }

    /**
     * 共通部品のユーザ情報 → 本機能のユーザ種別・支部コード
     * ・システム管理者 → SUPER、ユーザー区分 '1' → SIBUREN、'2' → SIBU、それ以外（'0'・空）→ JIMUKYOKU
     *   （空は 支部区分 のある取引先に紐付かない内部ユーザ。共通部品と同じく支部の制限なしとする【要確認 C-5】）
     * ・事務局ユーザ（SUPER・JIMUKYOKU）の支部コードはここでは 000 とし、resolveLoginUser で 取込ユーザの会の本会の支部コードに置き換える
     *   （本会が分からない場合（Account のないシステム管理者 等）は 000 のまま【要確認 D-31】）
     */
    @TestVisible
    private static Map<String, Object> toLoginUser(Juj_CommonController.UserInitInfo info) {
        String userType = USER_TYPE_JIMUKYOKU;
        if (info != null && info.isSystemAdmin == true) {
            userType = USER_TYPE_SUPER;
        } else if (info != null && info.userType == COMMON_TYPE_SIBUREN) {
            userType = USER_TYPE_SIBUREN;
        } else if (info != null && info.userType == COMMON_TYPE_SIBU) {
            userType = USER_TYPE_SIBU;
        }
        Boolean sibuUser = userType == USER_TYPE_SIBUREN || userType == USER_TYPE_SIBU;
        return new Map<String, Object>{
            'userType' => userType,
            'sibuCode' => sibuUser ? info.shibuCode : HONKAI_SIBU_CODE,
            'shibuId' => info?.shibuId // 取込ユーザの Account（会の判定に使う）
        };
    }

    // ============================================================
    // 整合性チェック（LWC）
    // ============================================================

    /**
     * 整合性チェック（同じ事業の取込データ・既存データとの関連チェック）
     * LWC が行を一定の行数ずつに分けて呼び出す（事業の途中で分かれる場合がある）。DB は読み取りのみ。
     * @param requestJson CheckRequest の JSON
     * @return errors：List<CheckError>（0 件ならエラーなし）
     */
    @AuraEnabled
    public static Map<String, Object> checkCategory2(String requestJson) {
        CheckRequest request = (CheckRequest) JSON.deserialize(requestJson, CheckRequest.class);
        Map<String, Object> user = resolveLoginUser();
        kaiIdForQuery = (Id) user.get('kaiId');
        Juj_JigyoCsvCheckController service = run(
            request.jigyoList,
            (String) user.get('userType'),
            (String) user.get('sibuCode'),
            (String) user.get('honkaiSibuCode')
        );
        return new Map<String, Object>{ 'errors' => service.errors, 'wariUpdateCounts' => service.wariUpdateCounts };
    }

    // ============================================================
    // 状態
    // ============================================================

    private final String userType;
    private final String userSibuCode;
    private final String honkaiSibuCode; // 取込ユーザの会の本会の支部コード（No.27）
    private final List<CheckError> errors = new List<CheckError>();

    // 既存データ
    private Map<String, Juji_Basyo_Master__c> basyoByNo = new Map<String, Juji_Basyo_Master__c>(); // 従事場所No → 従事場所マスタ
    private Set<String> sibuCodes = new Set<String>(); // 事務所・法人にある支部コード
    private Map<String, Juji_Jigyo__c> jigyoByKey = new Map<String, Juji_Jigyo__c>(); // 従事事業No|従事場所マスタ ID|実施年度 → 従事事業
    private Map<String, Id> contactByNo = new Map<String, Id>(); // 登録番号 → 会員
    private Map<String, Id> soudaninByNo = new Map<String, Id>(); // 相談員番号 → 相談員マスタ
    private Map<String, String> kojinHojinBySoudaninNo = new Map<String, String>(); // 相談員番号 → 個人法人区分（No.87）
    private Map<Id, Map<Date, Decimal>> meisaiByJigyo = new Map<Id, Map<Date, Decimal>>(); // 従事事業 → 実施年月日 → 募集人数
    private Map<Id, Map<Date, Map<String, Integer>>> meisaiSlotsByJigyo = new Map<Id, Map<Date, Map<String, Integer>>>(); // 従事事業 → 実施年月日 → 時間帯（HHmm-HHmm）→ 募集人数（D-55）
    private Set<String> wariSameKeys = new Set<String>(); // 従事事業|従事者|従事年月日|時間帯（No.68・73・74）
    private Set<String> wariNoJujiKeys = new Set<String>(); // wariSameKeys のうち 従事フラグ≠1 のもの（実績の登録時に従事フラグを更新する割当。No.5-4）
    @TestVisible
    private Map<String, Integer> wariUpdateCounts = new Map<String, Integer>(); // 事業キー → 実績の登録時に従事フラグを更新する既存の割当の件数（No.5-4。LWC が全呼出し分を合計して判定する）
    private Set<String> jissSameKeys = new Set<String>(); // 従事事業|従事者|従事年月日|時間帯（No.73・74・91）
    private Set<String> ouboKeys = new Set<String>(); // 従事事業|従事者
    private Map<String, Id> ouboPersonByUketukeNo = new Map<String, Id>(); // 従事事業|受付番号 → 従事者（No.48）
    private Set<String> ouboMeisaiKeys = new Set<String>(); // 従事事業|従事者|従事可能日|時間帯
    private Map<String, Integer> flaggedWariCounts = new Map<String, Integer>(); // 従事事業|従事年月日|時間帯 → 割当フラグ＝1 または 確定フラグ＝1 の件数（D-44：時間帯単位）
    private Map<String, Set<Id>> wariJigyoByPersonDate = new Map<String, Set<Id>>(); // 従事者|従事年月日 → 従事事業割当の従事事業（全事業）
    private Map<String, Set<Id>> jissJigyoByPersonDate = new Map<String, Set<Id>>(); // 従事者|従事年月日 → 従事事業実績の従事事業（全事業）
    private Set<String> hojinKeys = new Set<String>(); // 法人番号|法人番号枝番（事務所・法人）
    private Set<String> ginkoCodes = new Set<String>(); // 銀行コード（銀行マスタ）
    private Set<String> sitenKeys = new Set<String>(); // 銀行コード|支店コード（銀行支店マスタ）
    private Map<Id, List<Tyokai_Syobun_Rireki__c>> tyokaiByKaiin = new Map<Id, List<Tyokai_Syobun_Rireki__c>>(); // 会員 → 懲戒処分等履歴（業務停止・業務禁止）

    @TestVisible
    private Juj_JigyoCsvCheckController(String userType, String userSibuCode) {
        this(userType, userSibuCode, null);
    }

    private Juj_JigyoCsvCheckController(String userType, String userSibuCode, String honkaiSibuCode) {
        this.userType = userType;
        this.userSibuCode = userSibuCode;
        this.honkaiSibuCode = String.isBlank(honkaiSibuCode) ? HONKAI_SIBU_CODE : honkaiSibuCode;
    }

    /**
     * 整合性チェックを行う
     * @param jigyoList    事業ごとの取込データ
     * @param userType     取込ユーザのユーザ種別（SUPER／JIMUKYOKU／SIBUREN／SIBU）
     * @param userSibuCode 取込ユーザの支部コード
     * @return エラー（0 件ならエラーなし）
     */
    public static List<CheckError> check(
        List<JigyoData> jigyoList,
        String userType,
        String userSibuCode
    ) {
        return check(jigyoList, userType, userSibuCode, null);
    }

    /**
     * 整合性チェックを行う
     * @param honkaiSibuCode 取込ユーザの会の本会の支部コード（No.27 の本会作成の判定）。空の場合は 000【要確認 D-31】
     */
    public static List<CheckError> check(
        List<JigyoData> jigyoList,
        String userType,
        String userSibuCode,
        String honkaiSibuCode
    ) {
        return run(jigyoList, userType, userSibuCode, honkaiSibuCode).errors;
    }

    /** 整合性チェックを行い、結果（errors・wariUpdateCounts）を持つインスタンスを返す */
    @TestVisible
    private static Juj_JigyoCsvCheckController run(
        List<JigyoData> jigyoList,
        String userType,
        String userSibuCode,
        String honkaiSibuCode
    ) {
        Juj_JigyoCsvCheckController service = new Juj_JigyoCsvCheckController(userType, userSibuCode, honkaiSibuCode);
        if (jigyoList == null || jigyoList.isEmpty()) {
            return service;
        }
        List<Ctx> contexts = new List<Ctx>();
        for (JigyoData jigyo : jigyoList) {
            contexts.add(new Ctx(jigyo));
        }
        service.load(contexts);
        for (Ctx c : contexts) {
            service.checkJigyo(c);
        }
        return service;
    }

    /**
     * 取込ユーザの会（税理士会＝本会の Account）を求める
     * ・取込ユーザの Account（共通部品の shibuId）の支部区分が本会（0 で始まる）なら その Account 自身
     * ・それ以外（支部・支部連）は その Account の 所属税理士会（Jims_Shozoku_Zerisikai__c）
     *   【要確認：所属税理士会 の参照先が 支部区分＝本会 の Account か】
     * ・Account がない（システム管理者 等）場合は null（会で絞らない・本会の支部コードは 000）【要確認 D-31】
     * @return Id・支部コード（Jims_Sibu_Code__c）。見つからない場合は null
     */
    public static Account resolveKai(Id shibuId) {
        if (shibuId == null) {
            return null;
        }
        CrossQuery cross = new CrossQuery();
        List<Account> accounts = cross.account(shibuId);
        if (accounts.isEmpty()) {
            return null;
        }
        Account a = accounts[0];
        if (String.isNotBlank(a.Jims_sibu_kubun__c) && a.Jims_sibu_kubun__c.startsWith('0')) {
            return a;
        }
        if (a.Jims_Shozoku_Zerisikai__c == null) {
            return null;
        }
        // 所属税理士会 は Account の自己参照で、子リレーション名も Jims_Shozoku_Zerisikai__r のため、
        // a.Jims_Shozoku_Zerisikai__r は親の Account ではなく子のリスト（空）になる。親は Id で取得し直す（AG 指摘。sandboxdev で確認）
        List<Account> kais = cross.account(a.Jims_Shozoku_Zerisikai__c);
        return kais.isEmpty() ? null : kais[0];
    }

    /** 取込ユーザの会の Id（resolveKai の Id） */
    public static Id resolveKaiId(Id shibuId) {
        return resolveKai(shibuId)?.Id;
    }

    // ============================================================
    // 事業ごとの取込データ
    // ============================================================

    private class Ctx {
        final String key;
        final String jigyoNo;
        final String nendo;
        final Map<String, List<RowData>> rowsByFile = new Map<String, List<RowData>>();
        final String basyoNo;
        final Boolean hasCsvJigyo; // 取込データに従事事業の行がある（他のリクエストの行を含む）
        final Boolean hasCsvMeisai; // 取込データに従事事業明細の行がある（他のリクエストの行を含む）
        final Map<String, String> csvJigyoFlags; // 取込データの従事事業の応募時入力項目フラグ（No.49～54）
        Juji_Jigyo__c existing; // 既存の従事事業
        Juji_Basyo_Master__c basyo; // 従事場所マスタ

        Ctx(JigyoData jigyo) {
            this.key = jigyoKey(jigyo.jigyoNo, jigyo.basyoNo, jigyo.nendo);
            this.jigyoNo = jigyo.jigyoNo;
            this.nendo = jigyo.nendo;
            this.basyoNo = jigyo.basyoNo;
            this.hasCsvJigyo = jigyo.hasCsvJigyo == true;
            this.hasCsvMeisai = jigyo.hasCsvMeisai == true;
            this.csvJigyoFlags = jigyo.csvJigyoFlags;
            for (String fileKey : new List<String>{ F_JIGYO, F_MEISAI, F_OUBO, F_OUBO_MEISAI, F_WARIATE, F_JISSEKI }) {
                rowsByFile.put(fileKey, new List<RowData>());
            }
            for (RowData row : jigyo.rows == null ? new List<RowData>() : jigyo.rows) {
                if (rowsByFile.containsKey(row.fileKey)) {
                    rowsByFile.get(row.fileKey).add(row);
                }
            }
        }

        List<RowData> rows(String fileKey) {
            return rowsByFile.get(fileKey);
        }
    }

    // ============================================================
    // 既存データの取得
    // ============================================================

    private void load(List<Ctx> contexts) {
        Set<String> basyoNos = new Set<String>();
        Set<String> csvSibuCodes = new Set<String>();
        Set<String> jigyoNos = new Set<String>();
        Set<String> nendos = new Set<String>();
        Set<String> torokuNos = new Set<String>();
        Set<String> oyaNos = new Set<String>();
        Set<Decimal> uketukeNos = new Set<Decimal>();
        Set<Date> dates = new Set<Date>();
        Set<Date> flaggedDates = new Set<Date>(); // 割当の件数（No.39・72）：明細の実施年月日・割当の従事年月日
        Set<Date> ouboMeisaiDates = new Set<Date>(); // 応募明細（No.61）：応募明細の従事可能日
        Set<String> ouboMeisaiTorokuNos = new Set<String>(); // 応募明細（No.61）：応募明細の登録番号
        Set<String> hojinNos = new Set<String>();
        Set<String> csvGinkoCodes = new Set<String>();
        for (Ctx c : contexts) {
            for (RowData r : c.rows(F_JISSEKI)) {
                addIfNotBlank(hojinNos, val(r, 'hojinNo'));
                addIfNotBlank(csvGinkoCodes, val(r, 'ginkoCode'));
            }
            basyoNos.add(c.basyoNo);
            for (RowData r : c.rows(F_JIGYO)) {
                csvSibuCodes.add(val(r, 'sibuCode'));
            }
            // 既存データの取得は、使うファイルの行がある場合だけ、その行のキーで行う（取得行数を抑える）
            for (RowData r : c.rows(F_MEISAI)) {
                addIfNotNull(flaggedDates, toDate(val(r, 'jisiNengapi')));
            }
            for (RowData r : c.rows(F_WARIATE)) {
                addIfNotNull(flaggedDates, toDate(val(r, 'jujiNengapi')));
            }
            for (RowData r : c.rows(F_OUBO_MEISAI)) {
                addIfNotNull(ouboMeisaiDates, toDate(val(r, 'jujiKanoBi')));
                addIfNotBlank(ouboMeisaiTorokuNos, val(r, 'torokuNo'));
            }
            for (List<RowData> rows : c.rowsByFile.values()) {
                for (RowData r : rows) {
                    jigyoNos.add(val(r, 'jigyoNo'));
                    nendos.add(val(r, 'nendo'));
                    addIfNotBlank(torokuNos, val(r, 'torokuNo'));
                    addIfNotBlank(oyaNos, val(r, 'oyaNo'));
                    if (String.isNotBlank(val(r, 'uketukeNo')) && val(r, 'uketukeNo').isNumeric()) {
                        uketukeNos.add(Decimal.valueOf(val(r, 'uketukeNo')));
                    }
                    addIfNotNull(dates, toDate(val(r, 'jisiNengapi')));
                    addIfNotNull(dates, toDate(val(r, 'jujiKanoBi')));
                    addIfNotNull(dates, toDate(val(r, 'jujiNengapi')));
                }
            }
        }

        // 従事場所マスタ（No.22・23・26・28）
        // 従事場所No は会ごとの番号。会の区別は共有設定に任せる（with sharing）
        CrossQuery cross = new CrossQuery();
        for (Juji_Basyo_Master__c b : queryBasyos(basyoNos)) {
            basyoByNo.put(b.JujM_Juji_Basyo_No__c, b);
        }

        // 事務所・法人（No.21）：支部コードで検索する（11/10）
        // ・支部区分 があるもの（本会・支部連・支部）のみ。事務所・法人 の Account を除く（D-52）
        // ・有効期間内（現行 M_支部 と同じく 現在日付が 有効期間FROM～TO の範囲内。空は期限なしとする）（D-41）
        // ・支部コードは会ごとの番号。取込ユーザの会の 本会・支部連・支部 に絞る（事務所・法人 は公開のため共有では絞れない。12/13）
        if (!csvSibuCodes.isEmpty()) {
            for (Account a : querySibus(csvSibuCodes, kaiIdForQuery)) {
                sibuCodes.add(a.Jims_Sibu_Code__c);
            }
        }

        // 事務所・法人（No.89）：法人番号＋法人番号枝番【要確認 D-23】。従事事業の会の法人に絞る（12/23）
        if (!hojinNos.isEmpty()) {
            for (Account a : queryHojins(hojinNos, jigyoKaiIds(basyoByNo.values(), kaiIdForQuery))) {
                hojinKeys.add(hojinKey(a.Jims_Hojin_No__c, a.Jims_Hojin_No_Edaban__c));
            }
        }

        // 銀行マスタ・銀行支店マスタ（No.90）。有効期間では絞らない【要確認 C-4】
        if (!csvGinkoCodes.isEmpty()) {
            for (Ginko_Master__c g : [SELECT GinM_Ginko_Code__c FROM Ginko_Master__c WHERE GinM_Ginko_Code__c IN :csvGinkoCodes]) {
                ginkoCodes.add(g.GinM_Ginko_Code__c);
            }
            for (Ginko_Siten_Master__c st : [
                SELECT GiSM_Ginko_Code__c, GiSM_Siten_Code__c
                FROM Ginko_Siten_Master__c
                WHERE GiSM_Ginko_Code__c IN :csvGinkoCodes
            ]) {
                sitenKeys.add(st.GiSM_Ginko_Code__c + '|' + st.GiSM_Siten_Code__c);
            }
        }

        // 従事事業（No.24・27・29 ほか）：従事事業No＋従事場所マスタ（ID）＋実施年度 で検索する（「35」G-8）。
        // 従事場所マスタは会ごとのレコードのため、このキーは org 全体で一意（会で絞る必要がない）
        Set<Id> basyoIds = new Map<Id, Juji_Basyo_Master__c>(basyoByNo.values()).keySet();
        for (Juji_Jigyo__c j : cross.jigyos(jigyoNos, nendos, basyoIds)) {
            jigyoByKey.put(existingJigyoKey(j.Juji_Juji_Jigyo_No__c, j.Juji_Juji_Basyo_Master__c, j.Juji_Jisi_Nendo__c), j);
        }

        Set<Id> jigyoIds = new Set<Id>();
        for (Ctx c : contexts) {
            c.basyo = basyoByNo.get(c.basyoNo);
            c.existing = c.basyo == null ? null : jigyoByKey.get(existingJigyoKey(c.jigyoNo, c.basyo.Id, c.nendo));
            if (c.existing != null) {
                jigyoIds.add(c.existing.Id);
            }
        }

        // 会員・相談員マスタ（No.45・58・66・86・88）。退会者も含める【要確認 D-42】
        // 登録番号が 9 で始まる 7 桁なら相談員、それ以外は会員（12/01。D-16）。親税理士番号は会員のみ
        // 会員は 従事事業の会（従事場所マスタの税理士会）の Contact に絞る（転会すると会ごとに同じ登録番号の Contact がある。B-31）
        Set<String> kaiinNos = new Set<String>(oyaNos);
        Set<String> soudaninNos = new Set<String>();
        for (String no : torokuNos) {
            (isSoudaninNo(no) ? soudaninNos : kaiinNos).add(no);
        }
        Set<Id> personIds = new Set<Id>();
        if (!kaiinNos.isEmpty() || !soudaninNos.isEmpty()) {
            for (Contact k : queryMembers(kaiinNos, jigyoKaiIds(basyoByNo.values(), kaiIdForQuery))) {
                if (!contactByNo.containsKey(k.Kaii_Toroku_No__c)) {
                    contactByNo.put(k.Kaii_Toroku_No__c, k.Id);
                }
                personIds.add(k.Id);
            }
            // 懲戒処分等履歴（No.67）：業務停止・業務禁止。会員で紐付け、処理区分レコードタイプでは絞らない
            if (!contactByNo.isEmpty()) {
                Set<Id> kaiinIds = new Set<Id>(contactByNo.values());
                for (Tyokai_Syobun_Rireki__c t : cross.tyokais(kaiinIds)) {
                    if (!tyokaiByKaiin.containsKey(t.Chok_Kaiin__c)) {
                        tyokaiByKaiin.put(t.Chok_Kaiin__c, new List<Tyokai_Syobun_Rireki__c>());
                    }
                    tyokaiByKaiin.get(t.Chok_Kaiin__c).add(t);
                }
            }
            // 相談員番号は会ごとの番号。会の区別は共有設定に任せる（with sharing）。税理士の登録番号は全国で一意のため 会員 は CrossQuery（G-13）
            for (Soudanin_Master__c s : querySoudanins(soudaninNos)) {
                soudaninByNo.put(s.SouM_Sodanin_No__c, s.Id);
                kojinHojinBySoudaninNo.put(s.SouM_Sodanin_No__c, s.SouM_Kojin_Hojin_Kubun__c);
                personIds.add(s.Id);
            }
        }

        if (!jigyoIds.isEmpty()) {
            // 従事事業明細（No.38・60・69・72・92）：既存の事業の全明細（No.69 は明細の有無も見るため日付で絞らない）
            for (Juji_Jigyo_Meisai__c m : [
                SELECT
                    Juji_Meisai_Juji_Jigyo__c,
                    Juji_Meisai_Jisi_Nengapi__c,
                    Juji_Meisai_Bosyu_Ninzu__c,
                    Juji_Meisai_Kaisi_Jikoku__c,
                    Juji_Meisai_Syuryo_Jikoku__c,
                    Juji_Meisai_JisshiJikantai_Meisai__c
                FROM Juji_Jigyo_Meisai__c
                WHERE Juji_Meisai_Juji_Jigyo__c IN :jigyoIds
            ]) {
                if (!meisaiByJigyo.containsKey(m.Juji_Meisai_Juji_Jigyo__c)) {
                    meisaiByJigyo.put(m.Juji_Meisai_Juji_Jigyo__c, new Map<Date, Decimal>());
                    meisaiSlotsByJigyo.put(m.Juji_Meisai_Juji_Jigyo__c, new Map<Date, Map<String, Integer>>());
                }
                meisaiByJigyo.get(m.Juji_Meisai_Juji_Jigyo__c).put(m.Juji_Meisai_Jisi_Nengapi__c, m.Juji_Meisai_Bosyu_Ninzu__c);
                meisaiSlotsByJigyo.get(m.Juji_Meisai_Juji_Jigyo__c).put(m.Juji_Meisai_Jisi_Nengapi__c, existingSlots(m));
            }

            // 従事事業割当（No.39・72）：割当フラグ＝1 または 確定フラグ＝1 の件数【要確認 D-44】。明細・割当の行の日付に限る
            if (!flaggedDates.isEmpty()) {
                for (Juji_Jigyo_Wariate__c w : [
                    SELECT Wari_Juji_Jigyo__c, Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c
                    FROM Juji_Jigyo_Wariate__c
                    WHERE
                        Wari_Juji_Jigyo__c IN :jigyoIds
                        AND Wari_Juji_Nengapi__c IN :flaggedDates
                        AND (Wari_Wriate_Flag__c = :FLAG_ON
                        OR Wari_Kakutei_Flag__c = :FLAG_ON)
                ]) {
                    String k = jigyoDateKey(w.Wari_Juji_Jigyo__c, w.Wari_Juji_Nengapi__c) + '|' + slotKey(w.Wari_Kaisi_Jikoku__c, w.Wari_Syuryo_Jikoku__c);
                    flaggedWariCounts.put(k, (flaggedWariCounts.containsKey(k) ? flaggedWariCounts.get(k) : 0) + 1);
                }
            }
        }

        if (!jigyoIds.isEmpty() && !personIds.isEmpty()) {
            // 従事事業応募（No.47・59）
            for (Juji_Jigyo_Oubo__c o : cross.oubos(jigyoIds, personIds)) {
                ouboKeys.add(o.Oubo_Juji_Jigyo__c + '|' + personOf(o.Oubo_Kaiin__c, o.Oubo_Soudanin_Master__c));
            }
        }
        if (!jigyoIds.isEmpty() && !uketukeNos.isEmpty()) {
            // 従事事業応募の受付番号（No.48）：同じ事業で同じ受付番号の応募
            for (Juji_Jigyo_Oubo__c o : cross.oubosByUketukeNo(jigyoIds, uketukeNos)) {
                ouboPersonByUketukeNo.put(
                    o.Oubo_Juji_Jigyo__c + '|' + o.Oubo_Uketuke_No__c.longValue(),
                    personOf(o.Oubo_Kaiin__c, o.Oubo_Soudanin_Master__c)
                );
            }
        }
        // 従事事業応募明細（No.61）：応募明細の行の 従事者・従事可能日 に限る（判定は 事業＋従事者＋従事可能日＋時間帯 のため、他は不要）
        Set<Id> ouboMeisaiPersonIds = new Set<Id>();
        for (String no : ouboMeisaiTorokuNos) {
            Id person = personOfNo(no);
            if (person != null) {
                ouboMeisaiPersonIds.add(person);
            }
        }
        if (!jigyoIds.isEmpty() && !ouboMeisaiPersonIds.isEmpty()) {
            if (!ouboMeisaiDates.isEmpty()) {
                for (Juji_Jigyo_Oubo_Meisai__c om : cross.ouboMeisais(jigyoIds, ouboMeisaiDates, ouboMeisaiPersonIds)) {
                    Id person = personOf(
                        om.Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__c,
                        om.Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__c
                    );
                    ouboMeisaiKeys.add(
                        om.Oubo_Meisa_Juji_Jigyo__c + '|' + personDateKey(person, om.Oubo_Meisa_Juji_Kano_Nengapi__c) + '|' +
                        slotKey(om.Oubo_Meisai_Kaisi_Jikoku__c, om.Oubo_Meisai_Syuryo_Jikoku__c)
                    );
                }
            }
        }

        if (!personIds.isEmpty() && !dates.isEmpty()) {
            // 従事事業割当・従事事業実績（全事業。No.62・68・70・71・73・74・91・93・94）【要確認 D-45】
            for (Juji_Jigyo_Wariate__c w : cross.wariates(dates, personIds)) {
                String wariKey = w.Wari_Juji_Jigyo__c + '|' + personDateKey(personOf(w.Wari_Kaiin__c, w.Wari_Soudanin_Master__c), w.Wari_Juji_Nengapi__c) + '|' +
                    slotKey(w.Wari_Kaisi_Jikoku__c, w.Wari_Syuryo_Jikoku__c);
                wariSameKeys.add(wariKey);
                if (w.Wari_Juji_Flag__c != FLAG_ON) {
                    wariNoJujiKeys.add(wariKey);
                }
                addToIndex(
                    wariJigyoByPersonDate,
                    personDateKey(personOf(w.Wari_Kaiin__c, w.Wari_Soudanin_Master__c), w.Wari_Juji_Nengapi__c),
                    w.Wari_Juji_Jigyo__c
                );
            }
            for (Juji_Jigyo_Jisseki__c js : cross.jissekis(dates, personIds)) {
                jissSameKeys.add(
                    js.Jiss_Juji_Jigyo__c + '|' + personDateKey(personOf(js.Jiss_Kaiin__c, js.Jiss_Soudanin_Master__c), js.Jiss_Juji_Nengapi__c) + '|' +
                    slotKey(js.Jiss_Kaisi_Jikoku__c, js.Jiss_Syuryo_Jikoku__c)
                );
                addToIndex(
                    jissJigyoByPersonDate,
                    personDateKey(personOf(js.Jiss_Kaiin__c, js.Jiss_Soudanin_Master__c), js.Jiss_Juji_Nengapi__c),
                    js.Jiss_Juji_Jigyo__c
                );
            }
        }
    }

    // ============================================================
    // チェック（事業ごと）
    // ============================================================

    private void checkJigyo(Ctx c) {
        for (RowData r : c.rows(F_JIGYO)) {
            checkJigyoRow(c, r);
        }
        for (RowData r : c.rows(F_MEISAI)) {
            if (checkCommon(c, r, F_MEISAI)) {
                checkMeisaiRow(c, r);
            }
        }
        for (RowData r : c.rows(F_OUBO)) {
            if (checkCommon(c, r, F_OUBO)) {
                checkOuboRow(c, r);
            }
        }
        for (RowData r : c.rows(F_OUBO_MEISAI)) {
            if (checkCommon(c, r, F_OUBO_MEISAI)) {
                checkOuboMeisaiRow(c, r);
            }
        }
        for (RowData r : c.rows(F_WARIATE)) {
            if (checkCommon(c, r, F_WARIATE)) {
                checkWariateRow(c, r);
            }
        }
        for (RowData r : c.rows(F_JISSEKI)) {
            if (checkCommon(c, r, F_JISSEKI)) {
                checkJissekiRow(c, r);
            }
        }
    }

    /** 【従事事業】No.21～25 */
    private void checkJigyoRow(Ctx c, RowData r) {
        String sibuCode = val(r, 'sibuCode');
        if (!sibuCodes.contains(sibuCode)) {
            add(r, 21, 'WLP029-0014', X_SIBU_CODE);
        }
        if (c.basyo == null) {
            add(r, 22, 'WLP029-0013', X_BASYO_NO);
        } else if (c.basyo.JujM_Sibu_Code__c != sibuCode) {
            add(r, 23, 'WLP029-0009', X_SIBU_CODE, X_BASYO_SIBU_CODE);
        }
        if (c.existing != null) {
            add(r, 24, 'WLP029-0006');
        }
        if (isIkkatsuRunning(c)) {
            add(r, 25, 'WLP029-0024', ikkatsuStart(c));
        }
    }

    /**
     * 【従事事業明細～従事事業実績 共通】No.26～30
     * @return 親の従事事業がある場合 true（ない場合は、そのファイルのチェックを行わない）
     */
    private Boolean checkCommon(Ctx c, RowData r, String fileKey) {
        Boolean sibuUser = SIBU_USER_TYPES.contains(userType);
        if (sibuUser && c.basyo != null && c.basyo.JujM_Sibu_Code__c != userSibuCode) {
            add(r, 26, 'WLP029-0025');
        }
        if (sibuUser && c.existing != null && !canRegister(c.existing, fileKey)) {
            add(r, 27, 'WLP029-0028');
        }
        if (c.basyo == null) {
            add(r, 28, 'WLP029-0013', X_BASYO_NO);
        }
        Boolean hasParent = c.existing != null || c.hasCsvJigyo;
        if (!hasParent) {
            add(r, 29, 'SYSTEM-7002', X_JIGYO);
        }
        if (isIkkatsuRunning(c)) {
            add(r, 30, 'WLP029-0024', ikkatsuStart(c));
        }
        return hasParent;
    }

    /** No.25・30：既存の従事事業が一括割当の実行中か（共通部品 checkIkkatsuExecution と同じ判定） */
    private static Boolean isIkkatsuRunning(Ctx c) {
        return c.existing != null && c.existing.Juji_Batch_Processing_Status__c == true;
    }

    /** No.25・30：一括割当の開始日時（従事事業の最終更新日時。共通部品と同じ） */
    private static String ikkatsuStart(Ctx c) {
        return ikkatsuStart(c.existing.LastModifiedDate);
    }

    public static String ikkatsuStart(Datetime lastModifiedDate) {
        return lastModifiedDate == null ? '' : lastModifiedDate.format(IKKATSU_START_FORMAT, TIME_ZONE);
    }

    /**
     * No.67：会員が 従事年月日 または システム日付 に業務停止・業務禁止の期間中か
     * 期間＝懲戒処分年月日（開始）～（終了）。終了が空の場合は無期限、開始が空の履歴は対象外。相談員は判定しない
     */
    private Boolean isTeisiTyu(Id kaiinId, Date nengapi) {
        if (kaiinId == null || !tyokaiByKaiin.containsKey(kaiinId)) {
            return false;
        }
        Date today = Date.today();
        for (Tyokai_Syobun_Rireki__c t : tyokaiByKaiin.get(kaiinId)) {
            if (inPeriod(t, nengapi) || inPeriod(t, today)) {
                return true;
            }
        }
        return false;
    }

    private static Boolean inPeriod(Tyokai_Syobun_Rireki__c t, Date d) {
        Date kaisi = t.Chok_Tyokai_Syobun_Nengapi_Kaisi__c;
        Date syuryo = t.Chok_Tyokai_Syobun_Nengapi_Syuryo__c;
        return d != null && kaisi != null && kaisi <= d && (syuryo == null || d <= syuryo);
    }

    /** No.27：支部ユーザが既存の従事事業に登録できるか（取込データの従事事業は判定しない）【要確認 C-6・D-31・D-46】 */
    private Boolean canRegister(Juji_Jigyo__c jigyo, String fileKey) {
        String sakusei = jigyo.Juji_Sakusei_Sibu_Code__c;
        if (sakusei == userSibuCode) {
            return true;
        }
        if (fileKey == F_WARIATE || fileKey == F_JISSEKI) {
            return sakusei == honkaiSibuCode &&
                jigyo.Juji_Sibu_User_Sosa__c == SOSA_KANO &&
                jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c == userSibuCode;
        }
        return false;
    }

    /** 【従事事業明細】No.38・39 */
    private void checkMeisaiRow(Ctx c, RowData r) {
        Date jisiNengapi = toDate(val(r, 'jisiNengapi'));
        if (c.existing != null && existingMeisai(c).containsKey(jisiNengapi)) {
            add(r, 38, 'WLP029-0007', X_JISI_NENGAPI);
        }
        // No.40 実施時間帯・開始時間・終了時間 を省略し、従事場所マスタの 開始時間・終了時間 もない（D-55）
        // 従事場所マスタが取得できない場合（No.22・28）は判定しない（参照先が取得できない行は、その参照先を使うチェックを行わない）
        Map<String, Integer> slots = csvMeisaiSlots(c.basyo, csvJikantaiOf(r));
        if (slots.isEmpty()) {
            if (c.basyo != null) {
                add(r, 40, 'SYSTEM-5101', X_JISI_JIKANTAI);
            }
            return;
        }
        // No.39 募集人数超過：時間帯ごと（D-44）
        Map<String, Integer> csvFlagged = parseCounts(r.csvFlaggedBySlot);
        for (String slot : slots.keySet()) {
            Integer count = (csvFlagged.containsKey(slot) ? csvFlagged.get(slot) : 0) + existingFlaggedCount(c, jisiNengapi, slot);
            if (count > slots.get(slot)) {
                add(r, 39, 'WLP029-0017');
                break;
            }
        }
    }

    /** 【従事事業応募】No.45～54 */
    private void checkOuboRow(Ctx c, RowData r) {
        String torokuNo = val(r, 'torokuNo');
        Id person = personOfNo(torokuNo);
        if (person == null) {
            add(r, 45, 'SYSTEM-7001', X_TOROKU_NO);
        }
        // No.46 会員区分：登録番号の形式だけで判定するため、No.45 に関係なく行う
        String kubun = val(r, 'kaiinKubun');
        if ((kubun == CSV_KAIIN && isSoudaninNo(torokuNo)) || (kubun == CSV_HIKAIIN && !isSoudaninNo(torokuNo))) {
            add(r, 46, 'WLP029-0029');
        }
        // No.48 受付番号：同じ事業の登録済みの応募（他の従事者）と重複
        // 従事者が取得できない場合（No.45）は判定しない（同じ従事者の応募か判断できないため）
        String uketukeNo = val(r, 'uketukeNo');
        if (person != null && c.existing != null && String.isNotBlank(uketukeNo) && uketukeNo.isNumeric()) {
            String k = c.existing.Id + '|' + Decimal.valueOf(uketukeNo).longValue();
            if (ouboPersonByUketukeNo.containsKey(k) && ouboPersonByUketukeNo.get(k) != person) {
                add(r, 48, 'WLP029-0007', X_UKETUKE_NO);
            }
        }
        if (person != null && c.existing != null && ouboKeys.contains(c.existing.Id + '|' + person)) {
            add(r, 47, 'WLP029-0007', X_TOROKU_NO);
        }

        OuboFlags flags = ouboFlags(c);
        if (flags.hisuYobi && !anyOn(r, YOBI)) {
            add(r, 49, 'WLP029-0018');
        }
        if (flags.hisuKanoHi && r.csvHasOuboMeisai != true) {
            add(r, 50, 'SYSTEM-7002', X_OUBO_MEISAI);
        }
        // 入力ありで 1 未満は LWC（ファイル内チェック）で判定するため、ここでは 必須 で未入力のみ
        if (flags.hisuKiboNisu && String.isBlank(val(r, 'kiboNisu'))) {
            add(r, 51, 'WLP029-0016', X_KIBO_NISU, '1');
        }
        // No.52 必須入力：対象の科目（対象税目フラグ＝オン）に空がある（対象外の科目は空でよい。「42」）
        Boolean targetBlank = false;
        for (Integer i = 0; i < SKILLS.size(); i++) {
            targetBlank |= flags.taisyo[i] && String.isBlank(val(r, SKILLS[i]));
        }
        if (flags.hisuSkill && targetBlank) {
            add(r, 52, 'WLP029-0019');
        }
        if (!flags.hisuSkill && !flags.niniSkill && anyFilled(r, SKILLS)) {
            add(r, 53, 'WLP029-0020', X_SKILL);
        } else {
            // No.96 必須入力・任意入力：対象外の科目（対象税目フラグ＝オフ）に値がある（画面では非活性。科目ごと。「42」）
            for (Integer i = 0; i < SKILLS.size(); i++) {
                if (!flags.taisyo[i] && String.isNotBlank(val(r, SKILLS[i]))) {
                    add(r, 96, 'WLP029-0020', SKILL_NAMES[i]);
                }
            }
        }
        for (Integer i = 0; i < NINI_ITEMS.size(); i++) {
            String item = NINI_ITEMS[i];
            if (!flags.niniItems[i] && String.isNotBlank(val(r, item))) {
                add(r, 54, 'WLP029-0020', NINI_ITEM_NAMES.get(item));
            }
        }
    }

    /** 【従事事業応募明細】No.58～62 */
    private void checkOuboMeisaiRow(Ctx c, RowData r) {
        String torokuNo = val(r, 'torokuNo');
        Id person = personOfNo(torokuNo);
        Date kanoBi = toDate(val(r, 'jujiKanoBi'));
        String slot = ownSlot(r);
        if (person == null) {
            add(r, 58, 'SYSTEM-7001', X_TOROKU_NO);
        } else {
            Boolean ouboExists =
                (c.existing != null && ouboKeys.contains(c.existing.Id + '|' + person)) || r.csvHasOubo == true;
            if (!ouboExists) {
                add(r, 59, 'SYSTEM-7002', X_OUBO);
            }
        }
        if (!hasMeisai(c, r, kanoBi)) {
            add(r, 60, 'SYSTEM-7002', X_MEISAI_OF_KANOBI);
        } else if (isOutOfSlots(meisaiSlots(c, r, kanoBi), slot)) {
            add(r, 60, 'SYSTEM-7002', X_MEISAI_SLOT_OF_KANOBI); // 時間帯が明細の時間帯にない（D-55）
        }
        if (person != null) {
            if (c.existing != null && ouboMeisaiKeys.contains(c.existing.Id + '|' + personDateKey(person, kanoBi) + '|' + slot)) {
                add(r, 61, 'WLP029-0008', X_TOROKU_NO, X_JUJI_KANOBI_JIKANTAI);
            }
            String k = personDateKey(person, kanoBi);
            if (wariJigyoByPersonDate.containsKey(k) || jissJigyoByPersonDate.containsKey(k)) {
                add(r, 62, 'WLP029-0021', X_WARI_JISS_OF_KANOBI);
            }
        }
    }

    /** 【従事事業割当】No.66～74 */
    private void checkWariateRow(Ctx c, RowData r) {
        String torokuNo = val(r, 'torokuNo');
        Id person = personOfNo(torokuNo);
        Date nengapi = toDate(val(r, 'jujiNengapi'));
        String k = personDateKey(person, nengapi);
        String slot = ownSlot(r);
        String sameKey = c.existing == null ? null : c.existing.Id + '|' + k + '|' + slot;
        if (person == null) {
            add(r, 66, 'SYSTEM-7001', X_TOROKU_NO);
        }
        if (isTeisiTyu(contactByNo.get(torokuNo), nengapi)) {
            add(r, 67, 'WLP029-0030');
        }
        if (person != null && wariSameKeys.contains(sameKey)) {
            add(r, 68, 'WLP029-0008', X_JUJI_NENGAPI_JIKANTAI, X_TOROKU_NO);
        }
        Map<String, Integer> slots = meisaiSlots(c, r, nengapi);
        if (hasAnyMeisai(c) && !hasMeisai(c, r, nengapi)) {
            add(r, 69, 'SYSTEM-7002', X_MEISAI_OF_NENGAPI);
        } else if (hasMeisai(c, r, nengapi) && isOutOfSlots(slots, slot)) {
            add(r, 69, 'SYSTEM-7002', X_MEISAI_SLOT_OF_NENGAPI); // 時間帯が明細の時間帯にない（D-55）
        }
        if (person != null && hasOtherJigyo(c, wariJigyoByPersonDate.get(k))) {
            add(r, 70, 'WLP029-0021', X_OTHER_WARIATE);
        }
        if (person != null && hasOtherJigyo(c, jissJigyoByPersonDate.get(k))) {
            add(r, 71, 'WLP029-0021', X_OTHER_JISSEKI);
        }
        // No.72 募集人数超過：時間帯ごと（D-44）
        Integer csvCount = r.csvFlaggedCount == null ? 0 : r.csvFlaggedCount;
        if (isFlagged(r) && slots.containsKey(slot) && csvCount + existingFlaggedCount(c, nengapi, slot) > slots.get(slot)) {
            add(r, 72, 'WLP029-0017');
        }
        // No.73・74：同じ日・同じ時間帯の実績（D-55）
        if (person != null) {
            Boolean existingJisseki = jissSameKeys.contains(sameKey);
            if (val(r, 'jujiFlag') == CSV_ON && !existingJisseki && r.csvHasJisseki != true) {
                add(r, 73, 'WLP029-0027');
            }
            if (val(r, 'jujiFlag') != CSV_ON && existingJisseki) {
                add(r, 74, 'WLP029-0023');
            }
        }
    }

    /** 【従事事業実績】No.86～94 */
    private void checkJissekiRow(Ctx c, RowData r) {
        Id person = personOfNo(val(r, 'torokuNo'));
        Date nengapi = toDate(val(r, 'jujiNengapi'));
        String k = personDateKey(person, nengapi);
        String slot = ownSlot(r);
        if (person == null) {
            add(r, 86, 'SYSTEM-7001', X_TOROKU_NO);
        }
        // No.87 相談員の 個人・法人 は相談員マスタを正とする → CSV の 7（個人）・8（法人）と一致すること（11/12。D-59。11/24 から 7・8 も登録する）
        String zeirisiKubun = val(r, 'zeirisiKubun');
        String kojinHojin = kojinHojinBySoudaninNo.get(val(r, 'torokuNo'));
        if (person != null && ZEIRISI_BY_KOJIN_HOJIN.containsKey(kojinHojin) && ZEIRISI_BY_KOJIN_HOJIN.values().contains(zeirisiKubun)
                && ZEIRISI_BY_KOJIN_HOJIN.get(kojinHojin) != zeirisiKubun) {
            add(r, 87, 'SYSTEM-5108', X_ZEIRISI_KUBUN, ZEIRISI_LABEL.get(ZEIRISI_BY_KOJIN_HOJIN.get(kojinHojin)));
        }
        String oyaNo = val(r, 'oyaNo');
        if (String.isNotBlank(oyaNo) && !contactByNo.containsKey(oyaNo)) {
            add(r, 88, 'SYSTEM-7001', X_OYA_NO);
        }
        String hojinNo = val(r, 'hojinNo');
        String hojinEdaban = val(r, 'hojinEdaban');
        if ((String.isNotBlank(hojinNo) || String.isNotBlank(hojinEdaban)) && !hojinKeys.contains(hojinKey(hojinNo, hojinEdaban))) {
            add(r, 89, 'SYSTEM-7001', X_HOJIN_NO);
        }
        String ginkoCode = val(r, 'ginkoCode');
        String sitenCode = val(r, 'sitenCode');
        if (String.isNotBlank(ginkoCode) && !ginkoCodes.contains(ginkoCode)) {
            add(r, 90, 'WLP029-0015', X_GINKO_CODE);
        } else if (String.isNotBlank(sitenCode) && (String.isBlank(ginkoCode) || !sitenKeys.contains(ginkoCode + '|' + sitenCode))) {
            // 銀行コードが空で支店コードのみの場合もエラー（振込個人の場合は No.79 でファイル内チェックのエラーになり、ここには来ない）
            add(r, 90, 'WLP029-0015', X_SITEN_CODE);
        }
        if (person != null && c.existing != null && jissSameKeys.contains(c.existing.Id + '|' + k + '|' + slot)) {
            add(r, 91, 'WLP029-0008', X_JUJI_NENGAPI_JIKANTAI, X_TOROKU_NO);
        }
        // No.5-4：登録時に従事フラグを更新する既存の割当を数える（登録の更新条件と同じ。判定は LWC）
        if (person != null && c.existing != null && wariNoJujiKeys.contains(c.existing.Id + '|' + k + '|' + slot)) {
            Integer count = wariUpdateCounts.get(c.key);
            wariUpdateCounts.put(c.key, count == null ? 1 : count + 1);
        }
        if (hasAnyMeisai(c) && !hasMeisai(c, r, nengapi)) {
            add(r, 92, 'SYSTEM-7002', X_MEISAI_OF_NENGAPI);
        } else if (hasMeisai(c, r, nengapi) && isOutOfSlots(meisaiSlots(c, r, nengapi), slot)) {
            add(r, 92, 'SYSTEM-7002', X_MEISAI_SLOT_OF_NENGAPI); // 時間帯が明細の時間帯にない（D-55）
        }
        if (person != null && hasOtherJigyo(c, jissJigyoByPersonDate.get(k))) {
            add(r, 93, 'WLP029-0021', X_OTHER_JISSEKI);
        }
        if (person != null && hasOtherJigyo(c, wariJigyoByPersonDate.get(k))) {
            add(r, 94, 'WLP029-0021', X_OTHER_WARIATE);
        }
    }

    // ============================================================
    // 判定の部品
    // ============================================================

    /** 応募時入力項目フラグ（No.49～54）。既存の従事事業を優先し、ない場合は取込データの従事事業 */
    private class OuboFlags {
        Boolean hisuYobi = false;
        Boolean hisuKanoHi = false;
        Boolean hisuKiboNisu = false;
        Boolean hisuSkill = false;
        Boolean niniSkill = false; // true＝許可
        List<Boolean> niniItems = new List<Boolean>{ false, false, false }; // スキル特記事項・主な著書、論文・相談科目
        List<Boolean> taisyo = new List<Boolean>{ true, true, true, true, true, true, true, true }; // 対象税目（SKILLS と同じ順）
    }

    private OuboFlags ouboFlags(Ctx c) {
        OuboFlags f = new OuboFlags();
        if (c.existing != null) {
            // 既存：空白は 省略可・禁止 とする（登録時の省略値と同じ。D-43）
            Juji_Jigyo__c j = c.existing;
            f.hisuYobi = j.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c == HISU_ON;
            f.hisuKanoHi = j.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c == HISU_ON;
            f.hisuKiboNisu = j.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c == HISU_ON;
            f.hisuSkill = j.Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c == HISU_ON;
            f.niniSkill = j.Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c == NINI_ON;
            f.niniItems = new List<Boolean>{
                j.Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c == NINI_ON,
                j.Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c == NINI_ON,
                j.Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c == NINI_ON
            };
            for (Integer i = 0; i < TAISYO_FIELDS.size(); i++) {
                f.taisyo[i] = j.get(TAISYO_FIELDS[i]) == true;
            }
        } else if (c.csvJigyoFlags != null) {
            // 取込：登録時の省略値（必須＝省略可、任意＝禁止）とする（「32」(3)②-1）
            Map<String, String> j = c.csvJigyoFlags;
            f.hisuYobi = j.get('hisuYobi') == CSV_ON;
            f.hisuKanoHi = j.get('hisuKanoHi') == CSV_ON;
            f.hisuKiboNisu = j.get('hisuKiboNisu') == CSV_ON;
            f.hisuSkill = j.get('hisuSkill') == CSV_ON;
            f.niniSkill = j.get('niniSkill') == CSV_ON;
            f.niniItems = new List<Boolean>{
                j.get('niniSkillToki') == CSV_ON,
                j.get('niniTyosyo') == CSV_ON,
                j.get('niniSodan') == CSV_ON
            };
            // 対象税目：省略時は 0（対象外）
            for (Integer i = 0; i < TAISYO.size(); i++) {
                f.taisyo[i] = j.get(TAISYO[i]) == CSV_ON;
            }
        }
        return f;
    }

    /** 既存の従事事業の明細（実施年月日 → 募集人数） */
    private Map<Date, Decimal> existingMeisai(Ctx c) {
        Map<Date, Decimal> meisai = c.existing == null ? null : meisaiByJigyo.get(c.existing.Id);
        return meisai == null ? new Map<Date, Decimal>() : meisai;
    }

    // 取込データとの関連（同じ事業の他の行）は LWC が事業の全行から求めて 行の csv～ 項目・事業の hasCsv～ 項目で渡す。
    // 1 回のリクエストには事業の一部の行しか含まれない場合があるため、リクエスト内の行からは判定しない。

    /** 従事事業明細（既存データ・取込データ）が 1 件以上あるか（No.69・92） */
    private Boolean hasAnyMeisai(Ctx c) {
        return !existingMeisai(c).isEmpty() || c.hasCsvMeisai;
    }

    /** 実施年月日が d の従事事業明細（既存データ・取込データ）があるか（No.60・69・92） */
    private Boolean hasMeisai(Ctx c, RowData r, Date d) {
        return existingMeisai(c).containsKey(d) || r.csvHasMeisai == true;
    }

    // ------------------------------------------------------------
    // 時間帯（D-55）。時間帯のキーは「HHmm-HHmm」
    // ------------------------------------------------------------

    /** 実施年月日が d の従事事業明細の時間帯 → 募集人数（既存データを優先。ない場合は取込データ。どちらもない場合は空） */
    private Map<String, Integer> meisaiSlots(Ctx c, RowData r, Date d) {
        if (c.existing != null && meisaiSlotsByJigyo.containsKey(c.existing.Id) && meisaiSlotsByJigyo.get(c.existing.Id).containsKey(d)) {
            return meisaiSlotsByJigyo.get(c.existing.Id).get(d);
        }
        return csvMeisaiSlots(c.basyo, r.csvMeisaiJikantai);
    }

    /**
     * 時間帯が明細の時間帯にない（No.60・69・92）。
     * 明細の時間帯が求められない場合（従事場所マスタが取得できない No.28、従事場所マスタの時間もない No.40）は判定しない
     * （参照先が取得できない行は、その参照先を使うチェックを行わない）
     */
    private static Boolean isOutOfSlots(Map<String, Integer> slots, String slot) {
        return !slots.isEmpty() && !slots.containsKey(slot);
    }

    /**
     * 取込データの明細の時間帯（LWC が作る「HHmm-HHmm:人数;…」）。
     * 「DEFAULT:募集人数」は 実施時間帯・開始時間・終了時間 を省略した明細 → 従事場所マスタの 開始時間・終了時間 を 1 つの時間帯とする（ない場合は空）
     */
    private static Map<String, Integer> csvMeisaiSlots(Juji_Basyo_Master__c basyo, String text) {
        if (String.isBlank(text)) {
            return new Map<String, Integer>();
        }
        if (text.startsWith(JIKANTAI_DEFAULT)) {
            Map<String, Integer> slots = new Map<String, Integer>();
            if (basyo != null && String.isNotBlank(basyo.JujM_Kaisi_Jikan__c) && String.isNotBlank(basyo.JujM_Syuryo_Jikan__c)) {
                slots.put(basyo.JujM_Kaisi_Jikan__c + '-' + basyo.JujM_Syuryo_Jikan__c, Integer.valueOf(text.substringAfter(JIKANTAI_DEFAULT)));
            }
            return slots;
        }
        return parseCounts(text);
    }

    /**
     * 登録用：取込データの明細の行の時間帯（HHmm-HHmm → 人数）。実施時間帯 → 開始時間・終了時間 → 従事場所マスタの時間 の順（D-55）
     * チェックと同じ部品で求める（登録の 実施時間帯明細（JSON）・開始時間・終了時間 に使う）
     */
    public static Map<String, Integer> csvMeisaiSlotsOf(RowData meisai, Juji_Basyo_Master__c basyo) {
        return csvMeisaiSlots(basyo, csvJikantaiOf(meisai));
    }

    /** 明細の行（取込データ）の時間帯を LWC と同じ形にする：実施時間帯 → 開始時間・終了時間 → DEFAULT */
    private static String csvJikantaiOf(RowData meisai) {
        String jikantai = val(meisai, 'jisiJikantai');
        if (String.isNotBlank(jikantai)) {
            return jikantai.deleteWhitespace();
        }
        if (String.isNotBlank(val(meisai, 'kaisiJikoku')) && String.isNotBlank(val(meisai, 'syuryoJikoku'))) {
            return val(meisai, 'kaisiJikoku') + '-' + val(meisai, 'syuryoJikoku') + ':' + val(meisai, 'bosyuNinzu');
        }
        return JIKANTAI_DEFAULT + val(meisai, 'bosyuNinzu');
    }

    /** 「キー:件数;キー:件数」→ Map */
    private static Map<String, Integer> parseCounts(String text) {
        Map<String, Integer> result = new Map<String, Integer>();
        if (String.isBlank(text)) {
            return result;
        }
        for (String part : text.split(';')) {
            if (part.contains(':')) {
                result.put(part.substringBeforeLast(':'), Integer.valueOf(part.substringAfterLast(':')));
            }
        }
        return result;
    }

    /**
     * 既存の従事事業明細の時間帯 → 募集人数。実施時間帯明細（JSON：startTime・endTime は HH:mm、count）から作る。
     * JSON がない明細は 開始時間・終了時間 を 1 つの時間帯（人数＝募集人数）とする
     */
    @TestVisible
    private static Map<String, Integer> existingSlots(Juji_Jigyo_Meisai__c m) {
        Map<String, Integer> slots = new Map<String, Integer>();
        if (String.isNotBlank(m.Juji_Meisai_JisshiJikantai_Meisai__c)) {
            try {
                for (Object o : (List<Object>) JSON.deserializeUntyped(m.Juji_Meisai_JisshiJikantai_Meisai__c)) {
                    Map<String, Object> slot = (Map<String, Object>) o;
                    Object count = slot.get('count');
                    slots.put(
                        String.valueOf(slot.get('startTime')).remove(':') + '-' + String.valueOf(slot.get('endTime')).remove(':'),
                        count == null ? 0 : Decimal.valueOf(String.valueOf(count)).intValue()
                    );
                }
            } catch (Exception e) {
                slots.clear(); // 解析できない JSON は 開始時間・終了時間 を使う
            }
        }
        if (slots.isEmpty() && m.Juji_Meisai_Kaisi_Jikoku__c != null && m.Juji_Meisai_Syuryo_Jikoku__c != null) {
            Decimal ninzu = m.Juji_Meisai_Bosyu_Ninzu__c;
            slots.put(slotKey(m.Juji_Meisai_Kaisi_Jikoku__c, m.Juji_Meisai_Syuryo_Jikoku__c), ninzu == null ? 0 : ninzu.intValue());
        }
        return slots;
    }

    /** 既存の従事事業割当のうち、同じ事業・日・時間帯で 割当フラグ＝1 または 確定フラグ＝1 の件数（No.39・72） */
    private Integer existingFlaggedCount(Ctx c, Date d, String slot) {
        if (c.existing == null) {
            return 0;
        }
        String k = jigyoDateKey(c.existing.Id, d) + '|' + slot;
        return flaggedWariCounts.containsKey(k) ? flaggedWariCounts.get(k) : 0;
    }

    /** 行（応募明細・割当・実績）の時間帯 */
    private static String ownSlot(RowData r) {
        return val(r, 'kaisiJikoku') + '-' + val(r, 'syuryoJikoku');
    }

    /** 時間（Time 型）の時間帯のキー。どちらかが空の場合は空文字（どの時間帯とも一致しない） */
    private static String slotKey(Time startTime, Time endTime) {
        if (startTime == null || endTime == null) {
            return '';
        }
        return hhmm(startTime) + '-' + hhmm(endTime);
    }

    private static String hhmm(Time t) {
        return String.valueOf(t.hour()).leftPad(2, '0') + String.valueOf(t.minute()).leftPad(2, '0');
    }

    private static Boolean isFlagged(RowData wariate) {
        return val(wariate, 'wariFlag') == CSV_ON || val(wariate, 'kakuteiFlag') == CSV_ON;
    }

    /** 既存データの従事事業に、この事業以外の従事事業が含まれるか（この事業が既存にない場合は、すべて他の事業） */
    private static Boolean hasOtherJigyo(Ctx c, Set<Id> jigyoIds) {
        if (jigyoIds == null || jigyoIds.isEmpty()) {
            return false;
        }
        if (c.existing == null) {
            return true;
        }
        return jigyoIds.size() > 1 || !jigyoIds.contains(c.existing.Id);
    }

    /** 登録番号から従事者を特定する（9 で始まる 7 桁なら相談員マスタ、それ以外は会員。D-16） */
    private Id personOfNo(String torokuNo) {
        return isSoudaninNo(torokuNo) ? soudaninByNo.get(torokuNo) : contactByNo.get(torokuNo);
    }

    /** 相談員番号か（登録番号が 9 で始まる 7 桁。12/01 本人。11/11 の「7 桁目が 9」から変更） */
    public static Boolean isSoudaninNo(String torokuNo) {
        return torokuNo != null && torokuNo.length() == 7 && torokuNo.startsWith('9');
    }

    private static Id personOf(Id kaiin, Id soudanin) {
        return kaiin != null ? kaiin : soudanin;
    }

    // ============================================================
    // 共通の部品
    // ============================================================

    private void add(RowData r, Integer checkNo, String messageId) {
        add(r, checkNo, messageId, null, null);
    }

    private void add(RowData r, Integer checkNo, String messageId, String x) {
        add(r, checkNo, messageId, x, null);
    }

    private void add(RowData r, Integer checkNo, String messageId, String x, String y) {
        errors.add(new CheckError(r.fileKey, r.lineNo, checkNo, messageId, x, y, null));
    }

    public static String jigyoKey(String jigyoNo, String basyoNo, String nendo) {
        return jigyoNo + '|' + basyoNo + '|' + nendo;
    }

    /** 既存の従事事業の検索キー（従事事業No＋従事場所マスタ ID＋実施年度） */
    private static String existingJigyoKey(String jigyoNo, Id basyoId, String nendo) {
        return jigyoNo + '|' + basyoId + '|' + nendo;
    }

    // ============================================================
    // 検索（with sharing：取込ユーザの共有設定に従う）
    // 会ごとの番号で検索するマスタ。会の区別は共有設定（会の権限）に任せる（11/10 本人。C-16）
    // ============================================================

    /**
     * 会員を 登録番号＋会 で取得する（without sharing。登録時も同じ条件で取得する）
     * 転会すると 元の会の Contact は退会として残り、転会先の会に同じ登録番号の Contact が作られる（登録番号は会ごとに 1 件。B-31）
     * 論理削除された会員は除く。退会者も対象に含める（D-42）
     * @param kaiIds 会（jigyoKaiIds）。空の場合は会で絞らない
     */
    public static List<Contact> queryMembers(Set<String> kaiinNos, Set<Id> kaiIds) {
        return new CrossQuery().contacts(kaiinNos, kaiIds);
    }

    /**
     * 事務所・法人（法人）を 法人番号＋会（所属税理士会）で取得する（without sharing。登録時も同じ条件で取得する）
     * 事務所・法人 は公開のため共有では絞れない（12/23）。枝番は hojinKey で比較する
     * 退会していない法人が先（同じ番号が複数ある場合は先頭を使う）
     * @param kaiIds 会（jigyoKaiIds）。空の場合は会で絞らない
     */
    public static List<Account> queryHojins(Set<String> hojinNos, Set<Id> kaiIds) {
        return new CrossQuery().hojins(hojinNos, kaiIds);
    }

    /**
     * 会員・法人を絞る会：取込データの従事事業の会（従事場所マスタの税理士会）。従事場所に税理士会がない場合は取込ユーザの会
     * 【要確認 B-31】1 回の取込に複数の会の事業がある場合（会のない内部ユーザ）、同じ登録番号の会員が複数の会にいると先に作成された Contact を使う
     */
    public static Set<Id> jigyoKaiIds(List<Juji_Basyo_Master__c> basyos, Id loginKaiId) {
        Set<Id> kaiIds = new Set<Id>();
        for (Juji_Basyo_Master__c b : basyos) {
            if (b.JujM_Zeirishikai__c != null) {
                kaiIds.add(b.JujM_Zeirishikai__c);
            }
        }
        if (kaiIds.isEmpty() && loginKaiId != null) {
            kaiIds.add(loginKaiId);
        }
        return kaiIds;
    }

    /** 従事場所マスタ（No.22・23・26・28） */
    private static List<Juji_Basyo_Master__c> queryBasyos(Set<String> basyoNos) {
        return [
            SELECT Id, JujM_Juji_Basyo_No__c, JujM_Sibu_Code__c, JujM_Kaisi_Jikan__c, JujM_Syuryo_Jikan__c, JujM_Zeirishikai__c
            FROM Juji_Basyo_Master__c
            WHERE JujM_Juji_Basyo_No__c IN :basyoNos
        ];
    }

    /**
     * 支部（No.21・登録の 事務所・法人）：支部区分あり（本会・支部連・支部）・有効期間内（空は期限なし）・取込ユーザの会
     * @param kaiId 取込ユーザの会（本会の Account）。本会自身（Id）とその配下（所属税理士会）に絞る。null は絞らない
     */
    public static List<Account> querySibus(Set<String> sibuCodes, Id kaiId) {
        Date today = Date.today();
        String soql = 'SELECT Id, Jims_Sibu_Code__c FROM Account'
            + ' WHERE Jims_Sibu_Code__c IN :sibuCodes AND Jims_sibu_kubun__c != null'
            + ' AND (Jims_Yuko_Kikan_From__c = null OR Jims_Yuko_Kikan_From__c <= :today)'
            + ' AND (Jims_Yuko_Kikan_To__c = null OR Jims_Yuko_Kikan_To__c >= :today)'
            + (kaiId == null ? '' : ' AND (Id = :kaiId OR Jims_Shozoku_Zerisikai__c = :kaiId)')
            + ' ORDER BY Jims_Sibu_Code__c, CreatedDate';
        return Database.queryWithBinds(
            soql,
            new Map<String, Object>{ 'sibuCodes' => sibuCodes, 'today' => today, 'kaiId' => kaiId },
            AccessLevel.SYSTEM_MODE
        );
    }

    /** 相談員マスタ（No.45・58・66・86） */
    private static List<Soudanin_Master__c> querySoudanins(Set<String> soudaninNos) {
        return [
            SELECT Id, SouM_Sodanin_No__c, SouM_Kojin_Hojin_Kubun__c
            FROM Soudanin_Master__c
            WHERE SouM_Sodanin_No__c IN :soudaninNos
        ];
    }

    /**
     * 検索（without sharing：取込ユーザに見えないレコードも判定に使う）
     * 結果はエラーの有無・置換値のみに使い、レコードの内容は画面に返さない。
     * ・常に必要：割当・実績（全事業。他支部の事業との重複）、懲戒処分等履歴（支部ユーザは参照できない）
     * ・共有設定（G-18）が決まるまで：会員・従事事業・事務所・法人（支部ユーザに見えない場合がある）
     */
    private without sharing class CrossQuery {
        /** 取込ユーザの Account・その会の Account（会の判定。支部ユーザは会の Account が見えない場合がある） */
        List<Account> account(Id accountId) {
            return [
                SELECT Id, Jims_Sibu_Code__c, Jims_sibu_kubun__c, Jims_Shozoku_Zerisikai__c
                FROM Account
                WHERE Id = :accountId
                LIMIT 1
            ];
        }

        /** 事務所・法人（No.89、実績.事務所・法人）：法人番号＋会（所属税理士会）*/
        List<Account> hojins(Set<String> hojinNos, Set<Id> kaiIds) {
            if (kaiIds.isEmpty()) {
                return [
                    SELECT Id, Jims_Hojin_No__c, Jims_Hojin_No_Edaban__c FROM Account
                    WHERE Jims_Hojin_No__c IN :hojinNos
                    ORDER BY Jims_TaikaiNengetubi__c NULLS FIRST, CreatedDate
                ];
            }
            return [
                SELECT Id, Jims_Hojin_No__c, Jims_Hojin_No_Edaban__c FROM Account
                WHERE Jims_Hojin_No__c IN :hojinNos AND Jims_Shozoku_Zerisikai__c IN :kaiIds
                ORDER BY Jims_TaikaiNengetubi__c NULLS FIRST, CreatedDate
            ];
        }

        /** 従事事業（No.24・25・27 ほか）：従事事業No＋従事場所マスタ＋実施年度 */
        List<Juji_Jigyo__c> jigyos(Set<String> jigyoNos, Set<String> nendos, Set<Id> basyoIds) {
            return [
                SELECT
                    Id,
                    Juji_Juji_Jigyo_No__c,
                    Juji_Juji_Basyo_No__c,
                    Juji_Juji_Basyo_Master__c,
                    Juji_Jisi_Nendo__c,
                    Juji_Sakusei_Sibu_Code__c,
                    Juji_Sibu_User_Sosa__c,
                    Juji_Batch_Processing_Status__c,
                    LastModifiedDate,
                    Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c,
                    Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c,
                    Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c,
                    Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c,
                    Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c,
                    Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c,
                    Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c,
                    Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c,
                    Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c,
                    Juji_Skill_Syotoku_Zei__c,
                    Juji_Skill_Hojin_Zei__c,
                    Juji_Skill_Sisan_Zei__c,
                    Juji_Skill_Syohi_Zei__c,
                    Juji_Skill_Kaisyaho__c,
                    Juji_Skill_Zaimu_Kaikei__c,
                    Juji_Skill_Joto_Sanrin__c,
                    Juji_Skill_Zoyo_Zei__c
                FROM Juji_Jigyo__c
                WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c IN :nendos AND Juji_Juji_Basyo_Master__c IN :basyoIds
            ];
        }

        /** 会員（No.45・58・66・86・88）：登録番号＋会（Contact の 事務所・法人 の所属税理士会。JUJ080 の会員検索と同じ条件）*/
        List<Contact> contacts(Set<String> kaiinNos, Set<Id> kaiIds) {
            if (kaiIds.isEmpty()) {
                return [
                    SELECT Id, Kaii_Toroku_No__c FROM Contact
                    WHERE Kaii_Toroku_No__c IN :kaiinNos AND Kaii_Ronri_Sakujyo_Flag__c = false
                    ORDER BY CreatedDate
                ];
            }
            return [
                SELECT Id, Kaii_Toroku_No__c FROM Contact
                WHERE Kaii_Toroku_No__c IN :kaiinNos AND Account.Jims_Shozoku_Zerisikai__c IN :kaiIds
                    AND Kaii_Ronri_Sakujyo_Flag__c = false
                ORDER BY CreatedDate
            ];
        }

        /** 懲戒処分等履歴（No.67）：業務停止・業務禁止 */
        List<Tyokai_Syobun_Rireki__c> tyokais(Set<Id> kaiinIds) {
            return [
                SELECT Chok_Kaiin__c, Chok_Tyokai_Syobun_Nengapi_Kaisi__c, Chok_Tyokai_Syobun_Nengapi_Syuryo__c
                FROM Tyokai_Syobun_Rireki__c
                WHERE Chok_Kaiin__c IN :kaiinIds AND Chok_Tyokai_Kubun__c IN :TYOKAI_KUBUN_TEISI
            ];
        }

        /** 従事事業応募（同じ事業。No.47・59）：従事者（支部ユーザに見えない応募がある場合のため。12/20）*/
        List<Juji_Jigyo_Oubo__c> oubos(Set<Id> jigyoIds, Set<Id> personIds) {
            return [
                SELECT Oubo_Juji_Jigyo__c, Oubo_Kaiin__c, Oubo_Soudanin_Master__c
                FROM Juji_Jigyo_Oubo__c
                WHERE Oubo_Juji_Jigyo__c IN :jigyoIds AND (Oubo_Kaiin__c IN :personIds OR Oubo_Soudanin_Master__c IN :personIds)
            ];
        }

        /** 従事事業応募（同じ事業。No.48）：受付番号 */
        List<Juji_Jigyo_Oubo__c> oubosByUketukeNo(Set<Id> jigyoIds, Set<Decimal> uketukeNos) {
            return [
                SELECT Oubo_Juji_Jigyo__c, Oubo_Uketuke_No__c, Oubo_Kaiin__c, Oubo_Soudanin_Master__c
                FROM Juji_Jigyo_Oubo__c
                WHERE Oubo_Juji_Jigyo__c IN :jigyoIds AND Oubo_Uketuke_No__c IN :uketukeNos
            ];
        }

        /** 従事事業応募明細（同じ事業。No.61）：従事者＋従事可能日 */
        List<Juji_Jigyo_Oubo_Meisai__c> ouboMeisais(Set<Id> jigyoIds, Set<Date> dates, Set<Id> personIds) {
            return [
                SELECT
                    Oubo_Meisa_Juji_Jigyo__c,
                    Oubo_Meisa_Juji_Kano_Nengapi__c,
                    Oubo_Meisai_Kaisi_Jikoku__c,
                    Oubo_Meisai_Syuryo_Jikoku__c,
                    Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__c,
                    Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__c
                FROM Juji_Jigyo_Oubo_Meisai__c
                WHERE
                    Oubo_Meisa_Juji_Jigyo__c IN :jigyoIds
                    AND Oubo_Meisa_Juji_Kano_Nengapi__c IN :dates
                    AND (Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__c IN :personIds
                    OR Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__c IN :personIds)
            ];
        }

        /** 従事事業割当（全事業。No.62・68・70・71・73・74）：従事者＋従事年月日 */
        List<Juji_Jigyo_Wariate__c> wariates(Set<Date> dates, Set<Id> personIds) {
            return [
                SELECT Wari_Juji_Jigyo__c, Wari_Juji_Nengapi__c, Wari_Kaiin__c, Wari_Soudanin_Master__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c, Wari_Juji_Flag__c
                FROM Juji_Jigyo_Wariate__c
                WHERE Wari_Juji_Nengapi__c IN :dates AND (Wari_Kaiin__c IN :personIds OR Wari_Soudanin_Master__c IN :personIds)
            ];
        }

        /** 従事事業実績（全事業。No.91・93・94）：従事者＋従事年月日 */
        List<Juji_Jigyo_Jisseki__c> jissekis(Set<Date> dates, Set<Id> personIds) {
            return [
                SELECT Jiss_Juji_Jigyo__c, Jiss_Juji_Nengapi__c, Jiss_Kaiin__c, Jiss_Soudanin_Master__c, Jiss_Kaisi_Jikoku__c, Jiss_Syuryo_Jikoku__c
                FROM Juji_Jigyo_Jisseki__c
                WHERE Jiss_Juji_Nengapi__c IN :dates AND (Jiss_Kaiin__c IN :personIds OR Jiss_Soudanin_Master__c IN :personIds)
            ];
        }
    }

    /**
     * 法人番号|法人番号枝番。枝番は 3 桁に 0 埋めして比較する（CSV は Excel で保存すると 001 → 1 になる。12/23）
     * 空は 000（事務所・法人.法人番号枝番（検索用）の数式と同じ）
     */
    public static String hojinKey(String hojinNo, String edaban) {
        return (hojinNo == null ? '' : hojinNo) + '|' + (String.isBlank(edaban) ? '000' : edaban.leftPad(3, '0'));
    }

    private static String jigyoDateKey(Id jigyoId, Date d) {
        return jigyoId + '|' + String.valueOf(d);
    }

    private static String personDateKey(Id person, Date d) {
        return person + '|' + String.valueOf(d);
    }

    private static void addToIndex(Map<String, Set<Id>> index, String key, Id value) {
        if (!index.containsKey(key)) {
            index.put(key, new Set<Id>());
        }
        index.get(key).add(value);
    }

    /** CSV の値（ない場合は空文字） */
    private static String val(RowData r, String name) {
        String v = r.data == null ? null : r.data.get(name);
        return v == null ? '' : v;
    }

    /** YYYYMMDD → 日付（ファイル内チェックで形式は確認済み。空の場合は null） */
    public static Date toDate(String value) {
        if (String.isBlank(value) || value.length() != 8) {
            return null;
        }
        return Date.newInstance(Integer.valueOf(value.left(4)), Integer.valueOf(value.mid(4, 2)), Integer.valueOf(value.right(2)));
    }

    private static Integer toInteger(String value) {
        return String.isBlank(value) ? 0 : Integer.valueOf(value);
    }

    private static Boolean anyOn(RowData r, List<String> items) {
        for (String item : items) {
            if (val(r, item) == CSV_ON) {
                return true;
            }
        }
        return false;
    }

    private static Boolean anyFilled(RowData r, List<String> items) {
        for (String item : items) {
            if (String.isNotBlank(val(r, item))) {
                return true;
            }
        }
        return false;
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
    // 受け渡しの形
    // ============================================================

    /** 整合性チェックのリクエスト */
    public class CheckRequest {
        public List<JigyoData> jigyoList;
    }

    /**
     * 事業（事業キー＝従事事業No＋従事場所No＋実施年度）ごとの取込データ
     * rows はこのリクエストに含まれる行のみ。hasCsv～・csvJigyoFlags は事業の全行（他のリクエストの行を含む）から LWC が求めた値
     */
    public class JigyoData {
        public String key;
        public String jigyoNo; // 従事事業No
        public String basyoNo; // 従事場所No
        public String nendo; // 実施年度
        public List<RowData> rows; // 6 ファイルの行（ファイルの並び・行番号の順）
        public Boolean hasCsvJigyo; // 取込データに従事事業の行がある（No.29）
        public Boolean hasCsvMeisai; // 取込データに従事事業明細の行がある（No.69・92）
        public Map<String, String> csvJigyoFlags; // 取込データの従事事業の応募時入力項目フラグ 8 項目（No.49～54。従事事業の行がない場合は null）
    }

    /** 取込データの 1 行 */
    public class RowData {
        public String fileKey; // jigyo／meisai／oubo／ouboMeisai／wariate／jisseki（LWC の FILE_KEY）
        public Integer lineNo; // CSV の行番号（ヘッダ行を 1 行目とする）
        public Map<String, String> data; // 項目名（LWC のレイアウトの name）→ CSV の値
        public Map<String, String> api; // 登録時のみ：コード項目の名前 → 登録する値（選択リストはコード、口座指定は true／false。空・登録しない値は含めない）
        // 同じ事業の取込データとの関連（LWC が事業の全行から求める。該当しない行は null）
        public Boolean csvHasOubo; // 応募明細：同じ登録番号の応募がある（No.59）
        public Boolean csvHasOuboMeisai; // 応募：同じ登録番号の応募明細がある（No.50）
        public Boolean csvHasMeisai; // 応募明細・割当・実績：同じ日の従事事業明細がある（No.60・69・92）
        public Boolean csvHasJisseki; // 割当：同じ登録番号・同じ日の実績がある（No.73）
        public Integer csvFlaggedCount; // 割当：同じ日・同じ時間帯の 割当フラグ＝1 または 確定フラグ＝1 の割当の件数（No.72。D-44）
        public String csvFlaggedBySlot; // 明細：同じ日の 割当フラグ＝1 または 確定フラグ＝1 の割当の件数（時間帯ごと「HHmm-HHmm:件数;…」）（No.39）
        public String csvMeisaiJikantai; // 応募明細・割当・実績：同じ日の明細の時間帯（「HHmm-HHmm:人数;…」、または「DEFAULT:募集人数」＝従事場所マスタの時間）（No.60・69・72・92。D-55）
    }

    /** チェックエラー（文言は LWC で messageId と x／y／z から作る） */
    public class CheckError {
        @AuraEnabled
        public String fileKey;
        @AuraEnabled
        public Integer lineNo;
        @AuraEnabled
        public Integer checkNo; // 設計書「31」のチェック No（登録時のエラー（WLP029-0031）は null）
        @AuraEnabled
        public String messageId;
        @AuraEnabled
        public String x;
        @AuraEnabled
        public String y;
        @AuraEnabled
        public String z;

        public CheckError(String fileKey, Integer lineNo, Integer checkNo, String messageId, String x, String y, String z) {
            this.fileKey = fileKey;
            this.lineNo = lineNo;
            this.checkNo = checkNo;
            this.messageId = messageId;
            this.x = x;
            this.y = y;
            this.z = z;
        }
    }
}
