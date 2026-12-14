/**
 * サンプル：公開のマスタ（会員・相談員マスタ 等）の検索を、ログインユーザの税理士会（会）に絞る
 *
 * ※ 配備用のクラスではない（samples 配下。force-app には置かない）。各画面の Controller に必要な部分をコピーして使う。
 * ※ 共通部品 Juj_CommonController の変更案（common/Juj_CommonController.cls の ★1〜★3）を前提とする。
 *     ・getLoginUserInfo().kaiId        … ログインユーザの会（本会の Account Id。内部ユーザは null）
 *     ・addKaiScope(パス, kaiId, binds)  … 会で絞る条件 ' AND <パス> = :kaiScopeId' を返し、binds に設定
 *     ・addSibuKaiScope(kaiId, binds)    … 支部（Account）用
 *
 * 背景
 * ・事務所・法人（Account）・相談員マスタ・従事場所マスタ 等は 全件参照（公開）のため、共有では会を区別できない。
 * ・番号は会ごとの体系のもの（支部コード・従事場所No. 等）があり、会で絞らないと他の会のレコードを取得してしまう。
 * ・各オブジェクトには会（本会の Account）への参照項目がある。これを条件に追加して絞る。
 *
 * 会の参照項目（すべて「本会の Account」を指す）
 *   相談員マスタ        Soudanin_Master__c.SouM_Zeirishikai__c
 *   従事場所マスタ      Juji_Basyo_Master__c.JujM_Zeirishikai__c
 *   汎用マスタ          Hanyou_Master__c.HanM_Zeirishikai__c
 *   会員（Contact）     Contact.Account.Jims_Shozoku_Zerisikai__c（所属事務所・法人の 所属税理士会）
 *   支部（Account）     Account.Id（本会自身）または Account.Jims_Shozoku_Zerisikai__c（支部・支部連）→ addSibuKaiScope
 *
 * 会員と相談員マスタは「参照項目のパス」が違うだけで、絞り方は同じ（addKaiScope に項目のパスを渡す）。
 *
 * 使い方（3 ステップ）
 *   1. 会を取得する      String kaiId = Juj_CommonController.getLoginUserInfo().kaiId;
 *   2. 条件を追加する    soql += Juj_CommonController.addKaiScope('<会の参照項目のパス>', kaiId, binds);
 *   3. 実行する          Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
 */
public with sharing class Juj_KaiScopeSample {

    // ============================================================
    // 画面から呼ばれる入口（@AuraEnabled）の例
    // ・会は入口で1回だけ取得し、各検索に渡す（getLoginUserInfo は SOQL を最大2回使うため、繰り返し呼ばない）
    // ============================================================

    @AuraEnabled
    public static Map<String, Object> getNames(String sodaninNo, String torokuNo, String sibuCode) {
        try {
            String kaiId = Juj_CommonController.getLoginUserInfo().kaiId; // ← 1. 会を取得

            Soudanin_Master__c sodanin = findSodanin(sodaninNo, kaiId);
            Contact member = findMember(torokuNo, kaiId);
            Account sibu = findSibu(sibuCode, kaiId);
            return new Map<String, Object>{
                'sodaninName' => sodanin?.SouM_Sodanin_Name__c,
                'memberName' => member?.Name,
                'sibuName' => sibu?.Jims_Sibu_Name__c
            };
        } catch (Exception e) {
            AuraHandledException ex = new AuraHandledException(e.getMessage());
            ex.setMessage(e.getMessage());
            throw ex;
        }
    }

    // ============================================================
    // 使用例：元の条件に会の条件を追加する
    // ============================================================

    /**
     * 例1：相談員マスタを相談員番号で取得（会の相談員のみ）
     *   元：SELECT ... FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c = :no WITH USER_MODE LIMIT 1
     */
    public static Soudanin_Master__c findSodanin(String sodaninNo, String kaiId) {
        Map<String, Object> binds = new Map<String, Object>{ 'no' => sodaninNo };
        String soql = 'SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c'
            + ' WHERE SouM_Sodanin_No__c = :no'
            + Juj_CommonController.addKaiScope('SouM_Zeirishikai__c', kaiId, binds) // ← 2. 追加
            + ' LIMIT 1';
        List<Soudanin_Master__c> recs = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE); // ← 3.
        return recs.isEmpty() ? null : recs[0];
    }

    /**
     * 例2：会員を登録番号で取得（会の会員のみ）
     *   元：SELECT ... FROM Contact WHERE Kaii_Toroku_No__c = :no WITH USER_MODE LIMIT 1
     *   会員の会＝所属事務所・法人（AccountId）の 所属税理士会。パスが違うだけで例1と同じ
     *
     * ※ 登録番号は全国で一意のため、他の会の会員を取得してしまうことはない。会で絞るのは
     *   「他の会の会員を従事者にしない」という業務上の制限が必要な場合のみ（要否は要確認）
     * ※ 会員（Contact）は公開ではなく、支部ユーザは支部をまたぐ会員を参照できない。
     *   参照できない会員も取得する場合は、without sharing の内部クラスで検索する（47 5章 ⑤。例3）
     */
    public static Contact findMember(String torokuNo, String kaiId) {
        Map<String, Object> binds = new Map<String, Object>{ 'no' => torokuNo };
        String soql = 'SELECT Id, Kaii_Toroku_No__c, Name FROM Contact'
            + ' WHERE Kaii_Toroku_No__c = :no'
            + Juj_CommonController.addKaiScope('Account.Jims_Shozoku_Zerisikai__c', kaiId, binds) // ← 追加
            + ' LIMIT 1';
        List<Contact> recs = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
        return recs.isEmpty() ? null : recs[0];
    }

    /**
     * 例3：共有で見えないレコードも会の中で検索する（会員の存在確認 等）
     * ・with sharing のクラスで AccessLevel.SYSTEM_MODE を指定しても、レコードの共有はクラスの共有モードに従う。
     *   共有を無視するには without sharing の内部クラスが必要（CSV 登録の CrossQuery と同じ形）
     * ・会で絞ることで、共有を無視しても他の会のレコードは取得しない
     * ・共有を無視する検索は共通部品にせず、画面ごとに用途を限定して書く（結果は存在確認・Id の取得のみに使う）
     */
    private without sharing class CrossQuery {
        Id memberId(String torokuNo, String kaiId) {
            Map<String, Object> binds = new Map<String, Object>{ 'no' => torokuNo };
            String soql = 'SELECT Id FROM Contact'
                + ' WHERE Kaii_Toroku_No__c = :no'
                + Juj_CommonController.addKaiScope('Account.Jims_Shozoku_Zerisikai__c', kaiId, binds)
                + ' LIMIT 1';
            List<Contact> recs = Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
            return recs.isEmpty() ? null : recs[0].Id;
        }
    }

    public static Id findMemberIdIgnoringSharing(String torokuNo, String kaiId) {
        return new CrossQuery().memberId(torokuNo, kaiId);
    }

    /**
     * 例4：支部コードで支部を取得（会の支部のみ。支部コードは会ごとの番号）
     *   元：SELECT ... FROM Account WHERE Jims_Sibu_Code__c = :code AND Jims_sibu_kubun__c != null LIMIT 1
     */
    public static Account findSibu(String sibuCode, String kaiId) {
        Map<String, Object> binds = new Map<String, Object>{ 'code' => sibuCode };
        String soql = 'SELECT Id, Jims_Sibu_Code__c, Jims_Sibu_Name__c FROM Account'
            + ' WHERE Jims_Sibu_Code__c = :code AND Jims_sibu_kubun__c != null'
            + Juj_CommonController.addSibuKaiScope(kaiId, binds) // ← 追加
            + ' LIMIT 1';
        List<Account> recs = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
        return recs.isEmpty() ? null : recs[0];
    }

    /**
     * 例5：内部ユーザ（会なし）を 0 件にしたい画面の場合
     * ・addKaiScope は会なしで '' を返す（絞らない）。0 件にする場合は呼出し前に判定する
     */
    public static Soudanin_Master__c findSodaninKaiRequired(String sodaninNo, String kaiId) {
        if (String.isBlank(kaiId)) {
            return null;
        }
        return findSodanin(sodaninNo, kaiId);
    }
}
