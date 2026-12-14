/**
 * サンプル：公開のマスタ（会員・相談員マスタ 等）の検索を、ログインユーザの税理士会（会）に絞る
 *
 * ※ 配備用のクラスではない（samples 配下。force-app には置かない）。各画面の Controller に必要な部分をコピーして使う。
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
 *   支部（Account）     Account.Id（本会自身）または Account.Jims_Shozoku_Zerisikai__c（支部・支部連）
 *
 * 会員と相談員マスタは「参照項目のパス」が違うだけで、絞り方は同じ（KaiScope.condition に項目のパスを渡す）。
 */
public with sharing class Juj_KaiScopeSample {

    // 支部区分（API 参照名）：0＝本会、1＝支部連、2＝支部
    private static final String KUBUN_HONKAI = '0';

    // ============================================================
    // 1. ログインユーザの会
    // ============================================================

    /**
     * ログインユーザの会（本会の Account）の Id
     * ・ユーザの所属事務局（User.AccountId）の支部区分が 本会（'0'）なら その Account 自身
     * ・支部・支部連（'2'・'1'）なら その Account の 所属税理士会（Jims_Shozoku_Zerisikai__c）
     * ・内部ユーザ（システム管理者・日税連職員 等。AccountId なし）は null ＝ 会で絞らない
     *
     * ※ 共通部品 Juj_CommonController.getLoginUserInfo() の shibuId（所属事務局の Account Id）から求めてもよい
     *   （CSV 登録 Juj_JigyoCsvCheckController.resolveKai はこの方法）
     * ※ 所属税理士会 は Account の自己参照。Apex で a.Jims_Shozoku_Zerisikai__r を使うと 親ではなく子のリストになるため、
     *   親の項目が必要な場合は Id で取得し直す（ここでは Id のみ使う）
     */
    public static Id loginUserKaiId() {
        Id accountId = [SELECT AccountId FROM User WHERE Id = :UserInfo.getUserId()].AccountId;
        if (accountId == null) {
            return null;
        }
        // 支部ユーザは本会の Account が見えない場合があるが、自分の所属事務局は参照できる（事務所・法人は公開）
        List<Account> recs = [
            SELECT Id, Jims_sibu_kubun__c, Jims_Shozoku_Zerisikai__c
            FROM Account
            WHERE Id = :accountId
            LIMIT 1
        ];
        if (recs.isEmpty()) {
            return null;
        }
        Account a = recs[0];
        if (a.Jims_sibu_kubun__c == KUBUN_HONKAI) {
            return a.Id; // 本会の職員
        }
        return a.Jims_Shozoku_Zerisikai__c; // 支部・支部連の職員
    }

    // ============================================================
    // 2. 会の条件（共通）
    // ============================================================

    /**
     * 会で絞る条件を作る（※ Apex の内部クラスは static メンバを持てないため、インスタンスで使う）
     * ・kaiId が null（内部ユーザ）の場合は条件を付けない（全件）。絞らない／0 件にする のどちらにするかは画面ごとに決める
     * ・バインド変数名は :kaiId 固定（Database.queryWithBinds の binds に 'kaiId' を入れる）
     */
    public class KaiScope {
        public final Id kaiId;

        public KaiScope(Id kaiId) {
            this.kaiId = kaiId;
        }

        /**
         * @param kaiFieldPath 会の参照項目のパス（例：'SouM_Zeirishikai__c'、'Account.Jims_Shozoku_Zerisikai__c'）
         * @return ' AND <パス> = :kaiId'（会で絞らない場合は ''）
         */
        public String condition(String kaiFieldPath) {
            return kaiId == null ? '' : ' AND ' + kaiFieldPath + ' = :kaiId';
        }

        /** 支部（Account）用：本会自身 または 所属税理士会が会 */
        public String sibuCondition() {
            return kaiId == null ? '' : ' AND (Id = :kaiId OR Jims_Shozoku_Zerisikai__c = :kaiId)';
        }

        /** binds に kaiId を追加する（会で絞る場合のみ） */
        public Map<String, Object> binds(Map<String, Object> binds) {
            if (kaiId != null) {
                binds.put('kaiId', kaiId);
            }
            return binds;
        }
    }

    // ============================================================
    // 3. 使用例：元の条件に会の条件を追加する
    // ============================================================

    /**
     * 例1：相談員マスタを相談員番号で取得（会の相談員のみ）
     *   元：SELECT ... FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c = :no WITH USER_MODE LIMIT 1
     */
    public static Soudanin_Master__c findSodanin(String sodaninNo) {
        KaiScope scope = new KaiScope(loginUserKaiId());
        String soql = 'SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c'
            + ' WHERE SouM_Sodanin_No__c = :no'
            + scope.condition('SouM_Zeirishikai__c') // ← 追加
            + ' LIMIT 1';
        List<Soudanin_Master__c> recs = Database.queryWithBinds(
            soql,
            scope.binds(new Map<String, Object>{ 'no' => sodaninNo }),
            AccessLevel.USER_MODE
        );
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
    public static Contact findMember(String torokuNo) {
        KaiScope scope = new KaiScope(loginUserKaiId());
        String soql = 'SELECT Id, Kaii_Toroku_No__c, Name FROM Contact'
            + ' WHERE Kaii_Toroku_No__c = :no'
            + scope.condition('Account.Jims_Shozoku_Zerisikai__c') // ← 追加
            + ' LIMIT 1';
        List<Contact> recs = Database.queryWithBinds(
            soql,
            scope.binds(new Map<String, Object>{ 'no' => torokuNo }),
            AccessLevel.USER_MODE
        );
        return recs.isEmpty() ? null : recs[0];
    }

    /**
     * 例3：共有で見えないレコードも会の中で検索する（会員の存在確認 等）
     * ・with sharing のクラスで AccessLevel.SYSTEM_MODE を指定しても、レコードの共有はクラスの共有モードに従う。
     *   共有を無視するには without sharing の内部クラスが必要（CSV 登録の CrossQuery と同じ形）
     * ・会で絞ることで、共有を無視しても他の会のレコードは取得しない
     * ・結果は存在確認・Id の取得に使い、画面に返す項目は必要最小限にする
     */
    private without sharing class CrossQuery {
        Contact member(String torokuNo, KaiScope scope) {
            String soql = 'SELECT Id, Kaii_Toroku_No__c FROM Contact'
                + ' WHERE Kaii_Toroku_No__c = :no'
                + scope.condition('Account.Jims_Shozoku_Zerisikai__c')
                + ' LIMIT 1';
            List<Contact> recs = Database.queryWithBinds(
                soql,
                scope.binds(new Map<String, Object>{ 'no' => torokuNo }),
                AccessLevel.SYSTEM_MODE
            );
            return recs.isEmpty() ? null : recs[0];
        }
    }

    public static Id findMemberIdIgnoringSharing(String torokuNo) {
        Contact c = new CrossQuery().member(torokuNo, new KaiScope(loginUserKaiId()));
        return c?.Id;
    }

    /**
     * 例4：支部コードで支部を取得（会の支部のみ。支部コードは会ごとの番号）
     *   元：SELECT ... FROM Account WHERE Jims_Sibu_Code__c = :code AND Jims_sibu_kubun__c != null LIMIT 1
     */
    public static Account findSibu(String sibuCode) {
        KaiScope scope = new KaiScope(loginUserKaiId());
        String soql = 'SELECT Id, Jims_Sibu_Code__c, Jims_Sibu_Name__c FROM Account'
            + ' WHERE Jims_Sibu_Code__c = :code AND Jims_sibu_kubun__c != null'
            + scope.sibuCondition() // ← 追加
            + ' LIMIT 1';
        List<Account> recs = Database.queryWithBinds(
            soql,
            scope.binds(new Map<String, Object>{ 'code' => sibuCode }),
            AccessLevel.USER_MODE
        );
        return recs.isEmpty() ? null : recs[0];
    }
}
