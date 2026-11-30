/**
 * 従事場所No. 入力（候補表示）juj_BasyoNoCombobox のコントローラ
 * JUJ080 従事事業応募登録・JUJ082 応募情報検索の 従事場所No. で共通に使用する。
 */
public with sharing class Juj_BasyoNoComboboxController {

    @TestVisible
    private static final Integer MAX_ROWS = 20; // 候補の最大件数

    /**
     * 従事場所No. の前方一致で従事場所マスタを検索する（従事場所No. の昇順、最大 MAX_ROWS 件）
     * ※ 候補の表示のみに使うため、取得できない場合（権限なし等）は画面側で候補を表示しない
     */
    @AuraEnabled
    public static List<BasyoOption> searchBasyo(String prefix) {
        List<BasyoOption> options = new List<BasyoOption>();
        if (String.isBlank(prefix)) {
            return options;
        }
        // LIKE の特殊文字（\ % _）は通常の文字として検索する
        String escaped = prefix.trim().replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
        Map<String, Object> binds = new Map<String, Object>{ 'pattern' => escaped + '%' };
        String soql =
            'SELECT Id, JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c' +
            ' FROM Juji_Basyo_Master__c' +
            ' WHERE JujM_Juji_Basyo_No__c LIKE :pattern' +
            ' ORDER BY JujM_Juji_Basyo_No__c ASC' +
            ' LIMIT ' + MAX_ROWS;
        for (Juji_Basyo_Master__c basyo : (List<Juji_Basyo_Master__c>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE)) {
            BasyoOption option = new BasyoOption();
            option.id = basyo.Id;
            option.basyoNo = basyo.JujM_Juji_Basyo_No__c;
            option.basyoName = basyo.JujM_Juji_Basyo_Name__c;
            options.add(option);
        }
        return options;
    }

    // 候補（従事場所No.・従事場所名）
    public class BasyoOption {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String basyoNo;
        @AuraEnabled
        public String basyoName;
    }
}
