/**
 * @description 従事事業に関する共通処理を提供するユーティリティクラス。
 *              キー生成、バッチ実行中の物理ロックチェック、および楽観的排他制御を行います。
 */
public with sharing class Juj_CommonController {

    // 支部区分（Account.Jims_sibu_kubun__c）
    public static final String SIBU_KUBUN_HONKAI = '0';  // 本会
    public static final String SIBU_KUBUN_SIBUREN = '1'; // 支部連
    public static final String SIBU_KUBUN_SIBU = '2';    // 支部

    /**
     * @description 業務複合キーの生成 (事業No_場所No_年度)
     * @param jobNo 従事事業No
     * @param locationNo 従事場所No
     * @param fiscalYear 実施年度
     * @return String 生成された複合キー
     */
    public static String buildCompositeKey(String jobNo, String locationNo, String fiscalYear) {
        return jobNo + '_' + locationNo + '_' + fiscalYear;
    }

    /**
     * @description ログインユーザの初期情報取得用ラッパークラス
     */
    public class UserInitInfo {
        @AuraEnabled public Boolean isSystemAdmin;
        @AuraEnabled public Boolean isShibuUser;
        @AuraEnabled public String shibuId;
        @AuraEnabled public String shibuCode;
        @AuraEnabled public String shibuName;
        // ★ 追加：ユーザー区分コード（'0':事務局・システム管理者, '1':支部連, '2':支部）
        @AuraEnabled public String userType;
        // 所属税理士会（本会の Account Id）。本会は所属事務局自身、支部連・支部は所属事務局の所属税理士会。
        // 所属事務局に支部区分がないユーザ（内部ユーザ等）は null
        @AuraEnabled public String kaiId;
    }

    /**
     * @description 【機能1】バッチ実行中チェック（物理ロック版）
     *              該当の従事事業レコードの「一括割当ステータス（Checkbox）」を参照し、
     *              true（処理中）であれば例外をスローして画面操作をブロックします。
     * @param parentId 従事事業のレコードID
     * @param checkKeys 複合キーのSet（※物理ロックでは親IDのみで判定可能ですが互換性のため保持）
     */
    public static void checkIkkatsuExecution(Id parentId, Set<String> checkKeys) {
        if (parentId == null) return;

        List<Juji_Jigyo__c> jigyoList = [
            SELECT Id, Juji_Batch_Processing_Status__c, LastModifiedDate
            FROM Juji_Jigyo__c
            WHERE Id = :parentId
            LIMIT 1
        ];

        // 処理中の場合は、LWC側で赤字メッセージとして判定するための特殊タグ「【一括割当処理中】」を付与
       if (!jigyoList.isEmpty() && jigyoList[0].Juji_Batch_Processing_Status__c == true) {
        // 日付を日本時間の「yyyy年M月d日 HH:mm」形式にフォーマット
        String startTimeStr = jigyoList[0].LastModifiedDate.format('yyyy年M月d日 HH:mm', 'Asia/Tokyo');

        // エラーメッセージに開始時間を結合
        String errMsg = '【一括割当処理中】この事業に対する一括割当を実行中です。しばらくお待ち下さい。（' + startTimeStr + '開始）';

        AuraHandledException e = new AuraHandledException(errMsg);
            e.setMessage(errMsg);
            throw e;
        }
    }

    /**
     * @description 【機能2】楽観的排他チェック (SystemModstamp比較)
     *              画面読み込み時のタイムスタンプとDBの最新タイムスタンプを比較し、
     *              他ユーザーによる更新があった場合はエラーとします。
     * @param clientStamps レコードIDと画面表示時点のSystemModstampのMap
     * @param sObjectName 対象のオブジェクトAPI参照名
     */
    public static void checkOptimisticLock(Map<Id, Datetime> clientStamps, String sObjectName) {
        if (clientStamps == null || clientStamps.isEmpty()) return;

        // 動的SOQLで直接 .keySet() は呼び出せないため、一度Set変数に格納する
        Set<Id> targetIds = clientStamps.keySet();

        // 抽出した Set 変数をバインド変数として使用する
        String query = 'SELECT Id, SystemModstamp FROM ' + String.escapeSingleQuotes(sObjectName) +
                       ' WHERE Id IN :targetIds ';

        List<SObject> dbRecords = Database.query(query);

        for (SObject dbRecord : dbRecords) {
            Id recordId = (Id)dbRecord.get('Id');
            Datetime dbStamp = (Datetime)dbRecord.get('SystemModstamp');
            Datetime clientStamp = clientStamps.get(recordId);

            if (clientStamp != null && dbStamp > clientStamp) {
                String errMsg = '他のユーザーによってデータが更新されたため、保存できません。画面を再読み込みしてください。';
                AuraHandledException e = new AuraHandledException(errMsg);
                e.setMessage(errMsg);
                throw e;
            }
        }
    }

    /**
     * @description 保存直前の統合バリデーション（一括処理チェック ＋ 楽観排他）
     * @param parentId 従事事業のレコードID
     * @param checkKeys 複合キーのSet
     * @param clientStamps レコードIDとSystemModstampのMap
     * @param sObjectName 対象のオブジェクトAPI参照名
     */
    public static void validateBeforeSave(Id parentId, Set<String> checkKeys, Map<Id, Datetime> clientStamps, String sObjectName) {
        checkIkkatsuExecution(parentId, checkKeys);
        if (clientStamps != null && !clientStamps.isEmpty()) {
            checkOptimisticLock(clientStamps, sObjectName);
        }
    }


    /**
     * @description 汎用マスタから対象年度を取得する共通メソッド
     * @return String 対象年度（HanM_Code_Value__c）
     */
    @AuraEnabled(cacheable=true)
    public static String getHanyouMasterTaisyoNendo() {
        try {
            List<Hanyou_Master__c> masterList = [
                SELECT HanM_Code_Value__c
                FROM Hanyou_Master__c
                WHERE HanM_Code_Syubetu__c = '0120'
                LIMIT 1
            ];
            if (!masterList.isEmpty() && masterList[0].HanM_Code_Value__c != null) {
                String nendoStr = masterList[0].HanM_Code_Value__c;
                return nendoStr;
            }
            return '';
        } catch (Exception e) {
            throw new AuraHandledException('汎用マスタからの対象年度取得に失敗しました: ' + e.getMessage());
        }
    }

   /**
     * @description 画面初期表示時のログインユーザ情報（システム管理者、支部ユーザ等）を取得する共通メソッド
     * @return UserInitInfo ログインユーザの権限および所属支部情報
     */
    @AuraEnabled(cacheable=true)
    public static UserInitInfo getLoginUserInfo() {
        UserInitInfo info = new UserInitInfo();
        info.isSystemAdmin = false;
        info.isShibuUser = false;
        info.userType = '';

        Id userId = UserInfo.getUserId();
        String userType = UserInfo.getUserType();

        // 1. システム管理者判定
        // ※ コミュニティユーザ（外部ユーザ）はProfileオブジェクトにアクセスできないため、
        // 内部ユーザ（Standard）の場合のみProfileをクエリする
        if (userType == 'Standard') {
            List<Profile> profileList = [SELECT Name FROM Profile WHERE Id = :UserInfo.getProfileId() LIMIT 1];
            if (!profileList.isEmpty() && profileList[0].Name == 'システム管理者') {
                info.isSystemAdmin = true;
                // システム管理者は全権限を持つため、事務局権限コード（'0'）として設定
                info.userType = '0';
            }
        }

        // 2. 現在のログインユーザの取引先(支部)情報を取得
        // ※ 内部事務局ユーザー（Contactなし）と外部コミュニティユーザー（Contactあり）の双方に対応
        List<User> currentUserList = [
            SELECT Id,
                   Account.Id,
                   Account.Jims_Sibu_Name__c,
                   Account.Jims_Sibu_Code__c,
                   Account.Jims_sibu_kubun__c,
                   Account.Jims_Shozoku_Zerisikai__c,
                   Contact.AccountId,
                   Contact.Account.Jims_Sibu_Name__c,
                   Contact.Account.Jims_Sibu_Code__c,
                   Contact.Account.Jims_sibu_kubun__c,
                   Contact.Account.Jims_Shozoku_Zerisikai__c
            FROM User
            WHERE Id = :userId
            LIMIT 1
        ];

        if (!currentUserList.isEmpty()) {
            User u = currentUserList[0];

            String rawKubun = '';
            String rawBranchCode = '';
            String rawBranchName = '';
            Id rawAccountId = null;
            Id rawKaiId = null;

            // 取引先情報の抽出（User.Accountを優先し、未設定の場合はContact.Accountを参照）
            if (u.Account != null && String.isNotBlank(u.Account.Jims_sibu_kubun__c)) {
                rawKubun = u.Account.Jims_sibu_kubun__c;
                rawBranchCode = u.Account.Jims_Sibu_Code__c;
                rawBranchName = u.Account.Jims_Sibu_Name__c;
                rawAccountId = u.Account.Id;
                rawKaiId = u.Account.Jims_Shozoku_Zerisikai__c;
            } else if (u.Contact != null && u.Contact.Account != null) {
                rawKubun = u.Contact.Account.Jims_sibu_kubun__c;
                rawBranchCode = u.Contact.Account.Jims_Sibu_Code__c;
                rawBranchName = u.Contact.Account.Jims_Sibu_Name__c;
                rawAccountId = u.Contact.AccountId;
                rawKaiId = u.Contact.Account.Jims_Shozoku_Zerisikai__c;
            }

            // 支部区分に応じた権限フラグおよび所属支部情報の設定
            if (String.isNotBlank(rawKubun)) {
                if (rawKubun.startsWith('0')) {
                    // 本会・事務局ユーザー（全国データ検索可能）
                    info.userType = '0';
                    info.shibuId = rawAccountId;
                    info.shibuCode = rawBranchCode;
                    info.shibuName = rawBranchName;
                } else if (rawKubun.startsWith('1')) {
                    // 支部連ユーザー（自支部限定）
                    info.userType = '1';
                    info.shibuId = rawAccountId;
                    info.shibuCode = rawBranchCode;
                    info.shibuName = rawBranchName;
                } else if (rawKubun.startsWith('2')) {
                    // 支部ユーザー（自支部限定）
                    info.userType = '2';
                    info.isShibuUser = true;
                    info.shibuId = rawAccountId;
                    info.shibuCode = rawBranchCode;
                    info.shibuName = rawBranchName;
                }
                // 所属税理士会：本会は所属事務局自身、支部連・支部は所属事務局の所属税理士会
                info.kaiId = rawKubun.startsWith(SIBU_KUBUN_HONKAI) ? rawAccountId : rawKaiId;
            }
        }

        return info;
    }
}