/**
 * サンプル：検索をログインユーザの所属税理士会（会）に絞る
 *
 * ・会は Juj_CommonController.getLoginUserInfo().kaiId で取得する
 * ・各オブジェクトの「会の参照項目」= kaiId の条件を追加する
 * ・kaiId が null（内部ユーザ等）の場合は条件を追加しない
 * ・公開のマスタ（相談員マスタ 等）は例1、公開でない会員は例2（without sharing）
 */
public with sharing class Juj_KaiScopeSample {

    /**
     * 例1：相談員マスタを相談員番号で取得
     *   会の参照項目：SouM_Zeirishikai__c
     */
    public static Soudanin_Master__c findSodanin(String sodaninNo) {
        String kaiId = Juj_CommonController.getLoginUserInfo().kaiId;

        Map<String, Object> binds = new Map<String, Object>{ 'no' => sodaninNo };
        String soql = 'SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c'
            + ' WHERE SouM_Sodanin_No__c = :no';
        if (kaiId != null) {
            soql += ' AND SouM_Zeirishikai__c = :kaiId';
            binds.put('kaiId', kaiId);
        }
        soql += ' LIMIT 1';

        List<Soudanin_Master__c> recs = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
        return recs.isEmpty() ? null : recs[0];
    }

    /**
     * 例2：会員を登録番号で取得
     *   会の参照項目：Account.Jims_Shozoku_Zerisikai__c（所属事務所・法人の所属税理士会）
     *   会員は公開ではない（支部ユーザは他の支部の会員を参照できない）ため、
     *   without sharing で検索し、会の条件で他の会の会員を除く。
     *   kaiId が null の場合は without sharing にせず、共有に従って検索する
     */
    public static Contact findMember(String torokuNo) {
        String kaiId = Juj_CommonController.getLoginUserInfo().kaiId;

        Map<String, Object> binds = new Map<String, Object>{ 'no' => torokuNo };
        String soql = 'SELECT Id, Kaii_Toroku_No__c, Name FROM Contact'
            + ' WHERE Kaii_Toroku_No__c = :no';
        List<Contact> recs;
        if (kaiId != null) {
            soql += ' AND Account.Jims_Shozoku_Zerisikai__c = :kaiId LIMIT 1';
            binds.put('kaiId', kaiId);
            recs = new CrossQuery().members(soql, binds);
        } else {
            recs = Database.queryWithBinds(soql + ' LIMIT 1', binds, AccessLevel.USER_MODE);
        }
        return recs.isEmpty() ? null : recs[0];
    }

    // 共有を無視する検索（条件に必ず会を含めること）
    private without sharing class CrossQuery {
        List<Contact> members(String soql, Map<String, Object> binds) {
            return (List<Contact>) Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
        }
    }
}
