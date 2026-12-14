/**
 * 【変更案】Juj_CommonController に「ログインユーザの会」と「会で絞る条件」を追加する
 *
 * ※ 共通担当への提案用。差分は ★ の箇所のみ。それ以外は既存のまま（変更なし）。
 *   既存メソッド（buildCompositeKey / checkIkkatsuExecution / checkOptimisticLock /
 *   validateBeforeSave / getHanyouMasterTaisyoNendo）は省略している。
 *
 * 変更内容
 *   ★1 UserInitInfo に kaiId（ログインユーザの会＝本会の Account Id）を追加
 *   ★2 getLoginUserInfo の既存 SOQL に 所属税理士会 を2項目追加し、kaiId を設定（SOQL の回数は変わらない）
 *   ★3 支部区分の定数、会で絞る条件を作る static メソッド（addKaiScope / addSibuKaiScope）を追加
 *
 * 既存の呼出し元への影響
 *   ・項目・メソッドの追加のみ。既存の項目・戻り値・例外は変更しない
 *   ・kaiId を求められない場合（内部ユーザ 等）は null。例外は発生させない
 */
public with sharing class Juj_CommonController {

    // ============================================================
    // ★3 支部区分（Account.Jims_sibu_kubun__c の API 参照名）
    // ============================================================
    public static final String SIBU_KUBUN_HONKAI = '0';  // 本会
    public static final String SIBU_KUBUN_SIBUREN = '1'; // 支部連
    public static final String SIBU_KUBUN_SIBU = '2';    // 支部

    /** 会で絞る条件のバインド変数名（呼出し元のバインド変数と重ならない名前にする） */
    public static final String KAI_SCOPE_BIND = 'kaiScopeId';

    // （既存）buildCompositeKey …… 省略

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
        // ★1 追加：ログインユーザの会（本会の Account Id）
        //   本会の職員＝所属事務局自身、支部連・支部の職員＝所属事務局の 所属税理士会。
        //   内部ユーザ（システム管理者・日税連職員 等。所属事務局なし）は null
        @AuraEnabled public String kaiId;
    }

    // （既存）checkIkkatsuExecution / checkOptimisticLock / validateBeforeSave / getHanyouMasterTaisyoNendo …… 省略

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
        // ★2 追加：Account.Jims_Shozoku_Zerisikai__c、Contact.Account.Jims_Shozoku_Zerisikai__c（所属税理士会）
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
            Id rawKaiId = null; // ★2 追加：所属事務局の 所属税理士会

            // 取引先情報の抽出（User.Accountを優先し、未設定の場合はContact.Accountを参照）
            if (u.Account != null && String.isNotBlank(u.Account.Jims_sibu_kubun__c)) {
                rawKubun = u.Account.Jims_sibu_kubun__c;
                rawBranchCode = u.Account.Jims_Sibu_Code__c;
                rawBranchName = u.Account.Jims_Sibu_Name__c;
                rawAccountId = u.Account.Id;
                rawKaiId = u.Account.Jims_Shozoku_Zerisikai__c; // ★2 追加
            } else if (u.Contact != null && u.Contact.Account != null) {
                rawKubun = u.Contact.Account.Jims_sibu_kubun__c;
                rawBranchCode = u.Contact.Account.Jims_Sibu_Code__c;
                rawBranchName = u.Contact.Account.Jims_Sibu_Name__c;
                rawAccountId = u.Contact.AccountId;
                rawKaiId = u.Contact.Account.Jims_Shozoku_Zerisikai__c; // ★2 追加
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
                // ★2 追加：会＝本会は所属事務局自身、支部連・支部は所属事務局の 所属税理士会
                info.kaiId = rawKubun.startsWith(SIBU_KUBUN_HONKAI) ? rawAccountId : rawKaiId;
            }
        }

        return info;
    }

    // ============================================================
    // ★3 会で絞る条件（動的 SOQL 用）
    // ============================================================

    /**
     * @description 会で絞る WHERE 条件を返し、バインド変数（:kaiScopeId）を binds に設定する。
     *   kaiId が空（内部ユーザ 等）の場合は '' を返す（会で絞らない）。
     *   絞らない／0件にする のどちらにするかは各画面で決める（0件にする場合は呼出し前に kaiId を判定する）。
     * @param kaiFieldPath 会の参照項目のパス（例：'SouM_Zeirishikai__c'、'Account.Jims_Shozoku_Zerisikai__c'）。
     *   ※ SOQL にそのまま連結するため、画面の入力値は渡さないこと（コード上の固定値のみ）
     * @param kaiId 会（本会の Account Id）。通常は getLoginUserInfo().kaiId
     * @param binds Database.queryWithBinds に渡すバインド変数の Map
     * @return String ' AND <パス> = :kaiScopeId'（会で絞らない場合は ''）
     */
    public static String addKaiScope(String kaiFieldPath, String kaiId, Map<String, Object> binds) {
        if (String.isBlank(kaiId)) {
            return '';
        }
        binds.put(KAI_SCOPE_BIND, kaiId);
        return ' AND ' + kaiFieldPath + ' = :' + KAI_SCOPE_BIND;
    }

    /**
     * @description 支部（Account）を会で絞る WHERE 条件（本会自身 または 所属税理士会が会）
     * @param kaiId 会（本会の Account Id）
     * @param binds Database.queryWithBinds に渡すバインド変数の Map
     * @return String ' AND (Id = :kaiScopeId OR Jims_Shozoku_Zerisikai__c = :kaiScopeId)'（会で絞らない場合は ''）
     */
    public static String addSibuKaiScope(String kaiId, Map<String, Object> binds) {
        if (String.isBlank(kaiId)) {
            return '';
        }
        binds.put(KAI_SCOPE_BIND, kaiId);
        return ' AND (Id = :' + KAI_SCOPE_BIND + ' OR Jims_Shozoku_Zerisikai__c = :' + KAI_SCOPE_BIND + ')';
    }
}
