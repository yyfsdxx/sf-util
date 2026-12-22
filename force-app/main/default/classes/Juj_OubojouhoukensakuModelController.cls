/**
 * JUJ082 応募情報検索 コントローラ
 * ※ 参照範囲は共有設定に従う（SOQL はユーザモードで実行し、支部の条件は付けない）。
 * ※ LWC との受け渡しは、引数を基本型または JSON 文字列、戻り値を Map／List<Map> とする。
 */
public with sharing class Juj_OubojouhoukensakuModelController {

    // 名称取得の種別（getName の nameType）
    @TestVisible
    private static final String NAME_TOROKU = 'TOROKU'; // 登録番号 → 会員氏名
    @TestVisible
    private static final String NAME_SHIBU = 'SHIBU'; // 支部コード → 支部名
    @TestVisible
    private static final String NAME_SODANIN = 'SODANIN'; // 相談員番号 → 相談員氏名

    private static final String DATETIME_FORMAT = 'yyyy/MM/dd HH:mm:ss';

    // 支部の Account の支部区分（本会・支部連・支部。事務所・法人は空白）
    private static final List<String> SIBU_KUBUNS = new List<String>{ '0', '1', '2' }; // API 参照名（表示ラベル：0:本会・1:支部連・2:支部。2026/12/10 変更）

    // 相関（区間）チェックのメッセージ（{メッセージID, 文言}。{0} は項目名）【要確認 QA-20】ID は暫定
    @TestVisible
    private static final List<String> E_RANGE = new List<String>{
        'SYSTEM-5104',
        '{0}(From)は{0}(To)以下の値を入力してください。'
    };
    // 検索結果の最大表示件数。超える場合はエラー（2026/12/15）。テストでは件数を変更する
    @TestVisible
    private static Integer maxRows = 1000;
    // 最大表示件数超過のメッセージ（{メッセージID, 文言}）【要確認】ID は暫定
    @TestVisible
    private static final List<String> E_TOO_MANY = new List<String>{
        'JUJ082-E001',
        '検索結果が最大表示件数を超えています。条件を絞り込んで再検索してください。'
    };
    @TestVisible
    private static final String LABEL_UKETUKE_NO = '受付番号';
    @TestVisible
    private static final String LABEL_TOROKU_NO = '登録番号';
    @TestVisible
    private static final String LABEL_SHIBU_CODE = '支部コード';
    @TestVisible
    private static final String LABEL_SODANIN_NO = '相談員番号';

    /**
     * 従事場所名・従事事業の取得（画面アクション No.36）
     * 戻り値：{ basyoName, jigyo: { jigyoName, shibuCode, shibuName } | null }
     */
    @AuraEnabled
    public static Map<String, Object> getJigyo(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        JigyoResult result = new JigyoResult();
        if (String.isNotBlank(jujiBasyoNo)) {
            List<Juji_Basyo_Master__c> basyos = [
                SELECT JujM_Juji_Basyo_Name__c
                FROM Juji_Basyo_Master__c
                WHERE JujM_Juji_Basyo_No__c = :jujiBasyoNo
                WITH USER_MODE
                LIMIT 1
            ];
            result.basyoName = basyos.isEmpty() ? null : basyos[0].JujM_Juji_Basyo_Name__c;
        }
        Juji_Jigyo__c jigyo = selectJigyo(jujiJigyoNo, jujiBasyoNo, jisiNendo);
        if (jigyo != null) {
            JigyoInfo info = new JigyoInfo();
            info.jigyoName = jigyo.Juji_Juji_Jigyo_Name__c;
            info.shibuCode = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c;
            info.shibuName = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Name__c;
            result.jigyo = info;
        }
        return toMap(result);
    }

    /**
     * 検索条件の名称の取得（画面アクション No.39）
     * 支部コードの支部名は、画面の従事事業の税理士会の支部から取得する（支部コードは税理士会ごとに一意。2026/12/08）
     * 戻り値：名称（未入力・取得できない場合は null。エラーとしない）
     */
    @AuraEnabled
    public static String getName(String nameType, String code, String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        if (String.isBlank(code)) {
            return null;
        }
        // 従事事業の税理士会。従事事業が取得できない場合は、ログインユーザの税理士会とする（防御用。内部ユーザは null）
        Id kaiId = kaiIdOf(selectJigyo(jujiJigyoNo, jujiBasyoNo, jisiNendo));
        if (kaiId == null) {
            kaiId = loginUserKaiId();
        }
        if (nameType == NAME_TOROKU) {
            // 会員は税理士会の会員に限り、共有に関係なく取得する（支部ユーザが他の支部の会員の氏名も表示できるように。2026/12/22）
            return new MemberQuery().name(code, kaiId);
        }
        if (nameType == NAME_SHIBU) {
            // 従事事業の税理士会に所属する支部（支部区分あり）のうち、支部コードが一致するもの（税理士会自身を含む）
            if (kaiId == null) {
                return null;
            }
            List<Account> recs = [
                SELECT Jims_Sibu_Name__c FROM Account
                WHERE Jims_Sibu_Code__c = :code
                AND Jims_sibu_kubun__c IN :SIBU_KUBUNS
                AND (Jims_Shozoku_Zerisikai__c = :kaiId OR Id = :kaiId)
                WITH USER_MODE
                LIMIT 1
            ];
            return recs.isEmpty() ? null : recs[0].Jims_Sibu_Name__c;
        }
        if (nameType == NAME_SODANIN) {
            List<Soudanin_Master__c> recs = [
                SELECT SouM_Sodanin_Name__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c = :code WITH USER_MODE LIMIT 1
            ];
            return recs.isEmpty() ? null : recs[0].SouM_Sodanin_Name__c;
        }
        return null;
    }

    /**
     * 応募の検索（画面アクション No.42、5.データ更新 (7)）
     * 引数：SearchCondition の JSON 文字列
     * 戻り値：検索結果（受付番号の昇順。未採番（未設定・0）は先頭）
     */
    @AuraEnabled
    public static List<Map<String, Object>> search(String conditionJson) {
        try {
            SearchCondition cond = (SearchCondition) JSON.deserialize(conditionJson, SearchCondition.class);
            // 画面でもチェック済み（サーバ側は防御用）
            validateRanges(cond);

            // 従事事業キーが未入力、または従事事業が存在しない場合は 0件（エラーとしない）
            Juji_Jigyo__c jigyo = selectJigyo(cond.jujiJigyoNo, cond.jujiBasyoNo, cond.jisiNendo);
            if (jigyo == null) {
                return new List<Map<String, Object>>();
            }

            // 最大表示件数＋1件まで取得し、超える場合はエラー
            List<Juji_Jigyo_Oubo__c> apps = selectApplications(jigyo, cond);
            if (apps.size() > maxRows) {
                JujiOboException tooMany = new JujiOboException(E_TOO_MANY[1]);
                tooMany.messageId = E_TOO_MANY[0];
                throw tooMany;
            }
            List<Map<String, Object>> rows = new List<Map<String, Object>>();
            for (Juji_Jigyo_Oubo__c app : apps) {
                rows.add(toMap(toRow(app)));
            }
            return rows;
        } catch (JujiOboException e) {
            AuraHandledException ae = new AuraHandledException(e.getMessage());
            ae.setMessage(e.getMessage());
            throw ae;
        }
    }

    // 相関（区間）チェック（4.入力チェック No.24〜27）。最初にエラーとなった項目のみ返す
    private static void validateRanges(SearchCondition cond) {
        // 受付番号は数値、それ以外は文字列として比較する
        if (cond.uketukeNoFrom != null && cond.uketukeNoTo != null && cond.uketukeNoFrom > cond.uketukeNoTo) {
            throw rangeError(LABEL_UKETUKE_NO);
        }
        if (isReversed(cond.torokuNoFrom, cond.torokuNoTo)) {
            throw rangeError(LABEL_TOROKU_NO);
        }
        if (isReversed(cond.shibuCodeFrom, cond.shibuCodeTo)) {
            throw rangeError(LABEL_SHIBU_CODE);
        }
        if (isReversed(cond.sodaninNoFrom, cond.sodaninNoTo)) {
            throw rangeError(LABEL_SODANIN_NO);
        }
    }

    private static Boolean isReversed(String fromValue, String toValue) {
        return String.isNotBlank(fromValue) && String.isNotBlank(toValue) && fromValue.compareTo(toValue) > 0;
    }

    // ==================== Selector ====================
    // 3項目のいずれかが未入力の場合は null
    private static Juji_Jigyo__c selectJigyo(String jigyoNo, String basyoNo, String nendo) {
        if (String.isBlank(jigyoNo) || String.isBlank(basyoNo) || String.isBlank(nendo)) {
            return null;
        }
        List<Juji_Jigyo__c> recs = [
            SELECT Id, Juji_Juji_Jigyo_Name__c, Juji_Jimusyo_Hojin__c, Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c,
                Juji_Jimusyo_Hojin__r.Jims_Sibu_Name__c, Juji_Jimusyo_Hojin__r.Jims_Shozoku_Zerisikai__c
            FROM Juji_Jigyo__c
            WHERE Juji_Juji_Jigyo_No__c = :jigyoNo
            AND Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c = :basyoNo
            AND Juji_Jisi_Nendo__c = :nendo
            WITH USER_MODE
            LIMIT 1
        ];
        return recs.isEmpty() ? null : recs[0];
    }

    // 従事事業の税理士会：事務所・法人（支部）の所属税理士会。所属税理士会がない場合（本会の事業）は事務所・法人自身
    private static Id kaiIdOf(Juji_Jigyo__c jigyo) {
        if (jigyo == null || jigyo.Juji_Jimusyo_Hojin__c == null) {
            return null;
        }
        Id shozoku = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Shozoku_Zerisikai__c;
        return shozoku != null ? shozoku : jigyo.Juji_Jimusyo_Hojin__c;
    }

    // ログインユーザの税理士会：所属事務局（User.AccountId）の所属税理士会。ない場合（本会の職員）は所属事務局自身。
    // 内部ユーザ（AccountId なし）は null
    @TestVisible
    private static Id loginAccountIdForTest; // テスト用（外部ユーザを作成せずに所属事務局を指定する）

    private static Id loginUserKaiId() {
        Id accountId = Test.isRunningTest() && loginAccountIdForTest != null
            ? loginAccountIdForTest
            : [SELECT AccountId FROM User WHERE Id = :UserInfo.getUserId() WITH USER_MODE].AccountId;
        if (accountId == null) {
            return null;
        }
        List<Account> recs = [SELECT Id, Jims_Shozoku_Zerisikai__c FROM Account WHERE Id = :accountId WITH USER_MODE];
        if (recs.isEmpty()) {
            return null;
        }
        return recs[0].Jims_Shozoku_Zerisikai__c != null ? recs[0].Jims_Shozoku_Zerisikai__c : recs[0].Id;
    }

    // 従事事業応募の検索。条件は入力された項目のみ付ける
    private static List<Juji_Jigyo_Oubo__c> selectApplications(Juji_Jigyo__c jigyo, SearchCondition cond) {
        Id jigyoId = jigyo.Id;
        Map<String, Object> binds = new Map<String, Object>{ 'jigyoId' => jigyoId };
        List<String> wheres = new List<String>();
        wheres.add('Oubo_Juji_Jigyo__c = :jigyoId');

        if (cond.uketukeNoFrom != null) {
            wheres.add('Oubo_Uketuke_No__c >= :uketukeNoFrom');
            binds.put('uketukeNoFrom', cond.uketukeNoFrom);
        }
        if (cond.uketukeNoTo != null) {
            wheres.add('Oubo_Uketuke_No__c <= :uketukeNoTo');
            binds.put('uketukeNoTo', cond.uketukeNoTo);
        }

        // 氏名は会員・相談員共通の部分一致（「%」「_」は通常の文字として扱う）
        String namePattern = String.isBlank(cond.name) ? null : '%' + escapeLike(cond.name) + '%';
        if (namePattern != null) {
            binds.put('namePattern', namePattern);
        }

        List<String> memberConds = new List<String>{ 'Oubo_Kaiin__c != null' };
        addRange(memberConds, binds, 'Oubo_Kaiin__r.Kaii_Toroku_No__c', 'torokuNo', cond.torokuNoFrom, cond.torokuNoTo);
        addRange(memberConds, binds, 'Oubo_Kaiin__r.Kaii_Sibu__r.Jims_Sibu_Code__c', 'shibuCode', cond.shibuCodeFrom, cond.shibuCodeTo);
        // 支部コードは税理士会ごとに一意のため、従事事業の税理士会の支部に限る（2026/12/08）
        if (isEntered(cond.shibuCodeFrom, cond.shibuCodeTo)) {
            memberConds.add('(Oubo_Kaiin__r.Kaii_Sibu__r.Jims_Shozoku_Zerisikai__c = :kaiId OR Oubo_Kaiin__r.Kaii_Sibu__c = :kaiId)');
            binds.put('kaiId', kaiIdOf(jigyo));
        }
        if (namePattern != null) {
            memberConds.add('Oubo_Kaiin__r.Name LIKE :namePattern');
        }

        List<String> sodaninConds = new List<String>{ 'Oubo_Soudanin_Master__c != null' };
        addRange(
            sodaninConds, binds, 'Oubo_Soudanin_Master__r.SouM_Sodanin_No__c', 'sodaninNo', cond.sodaninNoFrom, cond.sodaninNoTo
        );
        if (namePattern != null) {
            sodaninConds.add('Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c LIKE :namePattern');
        }

        // 検索対象：会員側（登録番号・支部コード）のみ入力 → 会員、相談員側（相談員番号）のみ入力 → 相談員、
        // 両方とも入力または両方とも未入力 → 両方
        Boolean memberSide = isEntered(cond.torokuNoFrom, cond.torokuNoTo)
            || isEntered(cond.shibuCodeFrom, cond.shibuCodeTo);
        Boolean sodaninSide = isEntered(cond.sodaninNoFrom, cond.sodaninNoTo);
        String memberWhere = '(' + String.join(memberConds, ' AND ') + ')';
        String sodaninWhere = '(' + String.join(sodaninConds, ' AND ') + ')';
        if (memberSide && !sodaninSide) {
            wheres.add(memberWhere);
        } else if (sodaninSide && !memberSide) {
            wheres.add(sodaninWhere);
        } else {
            wheres.add('(' + memberWhere + ' OR ' + sodaninWhere + ')');
        }

        return new ApplicationQuery().search(jigyoId, wheres, binds, maxRows + 1);
    }

    /**
     * 応募の検索（without sharing。2026/12/22）
     * ・応募は従事事業の主従のため、従事事業が見えれば応募もすべて見える。ただし応募の会員は共有で支部ごとに参照が限られ、
     *   USER_MODE では他の支部の会員の項目（登録番号・氏名・支部）が取得できず、条件にも一致しない。
     *   このため、ユーザモードで取得できた従事事業（selectJigyo）の応募に限り、共有を無視して検索する
     * ・従事事業の条件は本クラスで必ず追加する
     */
    private without sharing class ApplicationQuery {
        List<Juji_Jigyo_Oubo__c> search(Id jigyoId, List<String> wheres, Map<String, Object> binds, Integer limitRows) {
            binds.put('scopeJigyoId', jigyoId);
            // 受付番号の昇順。未採番（未設定・0）は先頭（未設定 → 0 → 1 … の順。同じ受付番号は登録順）
            String soql =
                'SELECT Id, Oubo_Uketuke_No__c, CreatedDate, Oubo_Kaiin__c, Oubo_Kaiin__r.Kaii_Toroku_No__c, Oubo_Kaiin__r.Name,' +
                ' Oubo_Soudanin_Master__c, Oubo_Soudanin_Master__r.SouM_Sodanin_No__c, Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c' +
                ' FROM Juji_Jigyo_Oubo__c' +
                ' WHERE Oubo_Juji_Jigyo__c = :scopeJigyoId AND ' + String.join(wheres, ' AND ') +
                ' ORDER BY Oubo_Uketuke_No__c ASC NULLS FIRST, Id ASC' +
                ' LIMIT ' + limitRows;
            return Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * 会員の氏名（without sharing。JUJ080 の会員の検索と同じ。2026/12/22）
     * ・税理士会の会員（会員の事務所・法人の所属税理士会が一致）に限り、共有を無視して取得する
     * ・税理士会がない場合（内部ユーザ等）は USER_MODE（共有に従う）で取得する
     */
    private without sharing class MemberQuery {
        String name(String torokuNo, Id kaiId) {
            Map<String, Object> binds = new Map<String, Object>{ 'torokuNo' => torokuNo };
            String soql = 'SELECT Name FROM Contact WHERE Kaii_Toroku_No__c = :torokuNo';
            AccessLevel mode = AccessLevel.USER_MODE;
            if (kaiId != null) {
                soql += ' AND Account.Jims_Shozoku_Zerisikai__c = :kaiId';
                binds.put('kaiId', kaiId);
                mode = AccessLevel.SYSTEM_MODE;
            }
            soql += ' LIMIT 1';
            List<Contact> recs = Database.queryWithBinds(soql, binds, mode);
            return recs.isEmpty() ? null : recs[0].Name;
        }
    }

    private static void addRange(
        List<String> conds, Map<String, Object> binds, String field, String bindName, String fromValue, String toValue
    ) {
        if (String.isNotBlank(fromValue)) {
            conds.add(field + ' >= :' + bindName + 'From');
            binds.put(bindName + 'From', fromValue);
        }
        if (String.isNotBlank(toValue)) {
            conds.add(field + ' <= :' + bindName + 'To');
            binds.put(bindName + 'To', toValue);
        }
    }

    private static Boolean isEntered(String fromValue, String toValue) {
        return String.isNotBlank(fromValue) || String.isNotBlank(toValue);
    }

    // LIKE の特殊文字（\ % _）をエスケープする
    @TestVisible
    private static String escapeLike(String value) {
        return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
    }

    // ==================== 変換 ====================
    // 従事事業No.・従事事業名・従事場所No.・従事場所名・実施年度は画面側で設定する
    private static SearchRow toRow(Juji_Jigyo_Oubo__c app) {
        SearchRow row = new SearchRow();
        row.applicationId = app.Id;
        row.uketukeNo = app.Oubo_Uketuke_No__c;
        row.createdDate = app.CreatedDate?.format(DATETIME_FORMAT);
        if (app.Oubo_Kaiin__c != null) {
            row.torokuNo = app.Oubo_Kaiin__r?.Kaii_Toroku_No__c;
            row.name = app.Oubo_Kaiin__r?.Name;
        } else {
            row.sodaninNo = app.Oubo_Soudanin_Master__r?.SouM_Sodanin_No__c;
            row.name = app.Oubo_Soudanin_Master__r?.SouM_Sodanin_Name__c;
        }
        return row;
    }

    private static Map<String, Object> toMap(Object dto) {
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(dto));
    }

    // ==================== 例外 ====================
    public class JujiOboException extends Exception {
        public String messageId;
    }

    private static JujiOboException rangeError(String label) {
        JujiOboException e = new JujiOboException(String.format(E_RANGE[1], new List<Object>{ label }));
        e.messageId = E_RANGE[0];
        return e;
    }

    // ==================== DTO ====================
    public class JigyoResult {
        public String basyoName;
        public JigyoInfo jigyo;
    }

    public class JigyoInfo {
        public String jigyoName;
        public String shibuCode;
        public String shibuName;
    }

    public class SearchCondition {
        public String jujiJigyoNo;
        public String jujiBasyoNo;
        public String jisiNendo;
        public Decimal uketukeNoFrom;
        public Decimal uketukeNoTo;
        public String torokuNoFrom;
        public String torokuNoTo;
        public String shibuCodeFrom;
        public String shibuCodeTo;
        public String sodaninNoFrom;
        public String sodaninNoTo;
        public String name;
    }

    public class SearchRow {
        public Id applicationId;
        public Decimal uketukeNo;
        public String torokuNo; // 会員の場合のみ
        public String sodaninNo; // 相談員の場合のみ
        public String name;
        public String createdDate;
    }
}
