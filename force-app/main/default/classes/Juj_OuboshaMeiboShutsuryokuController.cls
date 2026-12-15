/**
 * 応募者名簿CSV出力（LWC juj_OuboshaMeiboShutsuryoku）のコントローラ
 * 抽出条件（実施年度・従事事業No.・従事場所No.・支部コード）はすべて従事事業の項目のため、
 * 先に条件に合う従事事業を絞り込み（番号は 0 埋して比較する）、その従事事業の応募・応募明細を取得する
 */
public with sharing class Juj_OuboshaMeiboShutsuryokuController {

    // 1 回の取得件数（LWC の CHUNK_SIZE と同じ値にする）
    private static final Integer CHUNK_SIZE = 10000;
    // 0 埋めの桁数（設計書 3. 入力チェック）
    private static final Integer LEN_NENDO = 4;
    private static final Integer LEN_JIGYO = 7;
    private static final Integer LEN_SIBU = 3;
    private static final Integer LEN_BASYO = 10;

    // CSV出力：従事事業応募の取得項目（設計書 ■5 5.1）
    private static final String OUBO_FIELDS = 'Id, ' +
        'Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, Oubo_Uketuke_No__c, Oubo_Toroku_No__c, ' +
        'Oubo_Renrakusaki_Kotei_No__c, Oubo_Renrakusaki_Tel_No__c, Oubo_Renrakusaki_Fax_No__c, Oubo_Renrakusaki_Mail__c, ' +
        'Oubo_Juji_Kano_Yobi_Flag_Sun__c, Oubo_Juji_Kano_Yobi_Flag_Mon__c, Oubo_Juji_Kano_Yobi_Flag_Tue__c, ' +
        'Oubo_Juji_Kano_Yobi_Flag_Wed__c, Oubo_Juji_Kano_Yobi_Flag_Thu__c, Oubo_Juji_Kano_Yobi_Flag_Fri__c, Oubo_Juji_Kano_Yobi_Flag_Sat__c, ' +
        'Oubo_Kibo_Juji_Nisu__c, Oubo_Juji_Keiken__c, ' +
        'Oubo_Skill_Syotoku_Zei__c, Oubo_Skill_Hojin_Zei__c, Oubo_Skill_Sisan_Zei__c, Oubo_Skill_Syohi_Zei__c, ' +
        'Oubo_Skill_Kaisyaho__c, Oubo_Skill_Zaimu_Kaikei__c, Oubo_Skill_Joto_Sanrin__c, Oubo_Skill_Zoyo_Zei__c, Oubo_Biko__c, ' +
        'Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_Name__c, Oubo_Juji_Jigyo__r.Juji_Jisi_Nendo__c, ' +
        'Oubo_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c, Oubo_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Name__c, ' +
        'Oubo_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c, Oubo_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_Name__c, ' +
        'Oubo_Kaiin__c, Oubo_Kaiin__r.LastName, Oubo_Kaiin__r.FirstName, ' +
        'Oubo_Kaiin__r.Kaii_Kaiin_Name_Furigana_Sei__c, Oubo_Kaiin__r.Kaii_Kaiin_Name_Furigana_Mei__c, ' +
        'Oubo_Kaiin__r.Kaii_Sibu_Code__c, Oubo_Kaiin__r.Kaii_Sibu__r.Jims_Sibu_Name__c, ' +
        'Oubo_Kaiin__r.Kaii_Jimusyo_Yubin_No__c, Oubo_Kaiin__r.Kaii_Jimusyo_Syozaiti__c, Oubo_Kaiin__r.Kaii_Jimusyo_Name__c, ' +
        'Oubo_Kaiin__r.Kaii_Jimusyo_Tel_No__c, Oubo_Kaiin__r.Kaii_Jimusyo_Fax_No__c, Oubo_Kaiin__r.Kaii_Zeirisi_Kubun__c, ' +
        'Oubo_Kaiin__r.Kaii_Taikai_Nengapi__c, Oubo_Kaiin__r.Kaii_Taikai_Riyu__c, Oubo_Kaiin__r.Kaii_Oya_Zeirisi_Toroku_No__c, ' +
        'Oubo_Kaiin__r.Kaii_Hojin_No__c, Oubo_Kaiin__r.Kaii_Hojin_No_Edaban__c, ' +
        'Oubo_Soudanin_Master__c, Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c, Oubo_Soudanin_Master__r.SouM_Sodanin_Name_Furigana__c, ' +
        'Oubo_Soudanin_Master__r.SouM_Jimusyo_Yubin_No__c, Oubo_Soudanin_Master__r.SouM_Jimusyo_Jusyo__c, ' +
        'Oubo_Soudanin_Master__r.SouM_Jimusyo_Tel_No__c, Oubo_Soudanin_Master__r.SouM_Jimusyo_Fax_No__c, Oubo_Soudanin_Master__r.SouM_Kojin_Hojin_Kubun__c';

    // CSV出力（従事可能日）：従事事業応募明細の取得項目（設計書 ■5 5.2）
    // 応募（Oubo_Meisa_Juji_Jigyo_Oubo__c）は、LWC で同じ応募・同じ日の明細を 1 行にまとめるために使う
    private static final String MEISAI_FIELDS = 'Id, Oubo_Meisa_Juji_Jigyo_Oubo__c, Oubo_Meisa_Juji_Kano_Nengapi__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Uketuke_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Toroku_No__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Renrakusaki_Kotei_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Renrakusaki_Tel_No__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Renrakusaki_Fax_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Renrakusaki_Mail__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kibo_Juji_Nisu__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Juji_Keiken__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Syotoku_Zei__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Hojin_Zei__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Sisan_Zei__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Syohi_Zei__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Kaisyaho__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Zaimu_Kaikei__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Joto_Sanrin__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Skill_Zoyo_Zei__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Biko__c, ' +
        // 会員情報
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.LastName, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.FirstName, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Kaiin_Name_Furigana_Sei__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Kaiin_Name_Furigana_Mei__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Sibu_Code__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Sibu__r.Jims_Sibu_Name__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Jimusyo_Yubin_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Jimusyo_Syozaiti__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Jimusyo_Name__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Jimusyo_Tel_No__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Jimusyo_Fax_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Zeirisi_Kubun__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Taikai_Nengapi__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Taikai_Riyu__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Oya_Zeirisi_Toroku_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Hojin_No__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Kaiin__r.Kaii_Hojin_No_Edaban__c, ' +
        // 相談員マスタ情報
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Sodanin_Name_Furigana__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Jimusyo_Yubin_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Jimusyo_Jusyo__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Jimusyo_Tel_No__c, Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Jimusyo_Fax_No__c, ' +
        'Oubo_Meisa_Juji_Jigyo_Oubo__r.Oubo_Soudanin_Master__r.SouM_Kojin_Hojin_Kubun__c, ' +
        // 従事事業情報（直接参照：Oubo_Meisa_Juji_Jigyo__r）
        'Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_Name__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Jisi_Nendo__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, ' +
        'Oubo_Meisa_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Name__c, ' +
        'Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_Name__c';

    /**
     * 出力対象のデータがあるか（設計書 ■4 No.8。保存ダイアログの前に確認する）
     * @param searchParams 抽出条件
     * @param kanoNichi true：CSV出力（従事可能日）、false：CSV出力
     */
    @AuraEnabled
    public static Boolean existsCsvData(Map<String, String> searchParams, Boolean kanoNichi) {
        Set<Id> jigyoIds = getTargetJigyoIds(searchParams);
        if (jigyoIds.isEmpty()) {
            return false;
        }
        if (kanoNichi == true) {
            return ![SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :jigyoIds LIMIT 1].isEmpty();
        }
        return ![SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyoIds LIMIT 1].isEmpty();
    }

    /**
     * CSV出力：従事事業応募を Id 順に CHUNK_SIZE 件ずつ取得する（設計書 ■5 5.1）
     * @param lastRecordId 前回取得した最後の Id（初回は null）
     */
    @AuraEnabled
    public static List<Juji_Jigyo_Oubo__c> getCsvDataChunk(Map<String, String> searchParams, Id lastRecordId) {
        Set<Id> jigyoIds = getTargetJigyoIds(searchParams);
        if (jigyoIds.isEmpty()) {
            return new List<Juji_Jigyo_Oubo__c>();
        }
        String query = 'SELECT ' + OUBO_FIELDS + ' FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyoIds'
            + (lastRecordId != null ? ' AND Id > :lastRecordId' : '')
            + ' ORDER BY Id ASC LIMIT ' + CHUNK_SIZE;
        return Database.query(query);
    }

    /**
     * CSV出力（従事可能日）：従事事業応募明細を Id 順に CHUNK_SIZE 件ずつ取得する（設計書 ■5 5.2）
     * @param lastRecordId 前回取得した最後の Id（初回は null）
     */
    @AuraEnabled
    public static List<Juji_Jigyo_Oubo_Meisai__c> getCsvKanoNichiChunk(Map<String, String> searchParams, Id lastRecordId) {
        Set<Id> jigyoIds = getTargetJigyoIds(searchParams);
        if (jigyoIds.isEmpty()) {
            return new List<Juji_Jigyo_Oubo_Meisai__c>();
        }
        String query = 'SELECT ' + MEISAI_FIELDS + ' FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo__c IN :jigyoIds'
            + (lastRecordId != null ? ' AND Id > :lastRecordId' : '')
            + ' ORDER BY Id ASC LIMIT ' + CHUNK_SIZE;
        return Database.query(query);
    }

    /**
     * 抽出条件に合う従事事業の Id（設計書 ■5 Where 句）
     * 実施年度で従事事業を取得し、従事事業No.・従事場所No.・支部コードは 0 埋めした値で範囲を判定する（設計書 3.）
     */
    private static Set<Id> getTargetJigyoIds(Map<String, String> searchParams) {
        String nendoStart = pad(searchParams.get('nendoStart'), LEN_NENDO);
        String nendoEnd = pad(searchParams.get('nendoEnd'), LEN_NENDO);
        Set<Id> jigyoIds = new Set<Id>();
        if (String.isBlank(nendoStart) || String.isBlank(nendoEnd)) {
            return jigyoIds;
        }
        for (Juji_Jigyo__c jigyo : [
            SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c, Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c
            FROM Juji_Jigyo__c
            WHERE Juji_Jisi_Nendo__c >= :nendoStart AND Juji_Jisi_Nendo__c <= :nendoEnd
        ]) {
            if (inRange(jigyo.Juji_Juji_Jigyo_No__c, searchParams.get('jigyoStart'), searchParams.get('jigyoEnd'), LEN_JIGYO)
                && inRange(jigyo.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c, searchParams.get('bashoStart'), searchParams.get('bashoEnd'), LEN_BASYO)
                && inRange(jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c, searchParams.get('shibuStart'), searchParams.get('shibuEnd'), LEN_SIBU)) {
                jigyoIds.add(jigyo.Id);
            }
        }
        return jigyoIds;
    }

    // From・To の範囲に入るか（0 埋めした値で比較。From・To が空の場合はその側の条件なし）
    @TestVisible
    private static Boolean inRange(String value, String fromValue, String toValue, Integer len) {
        String padded = pad(value, len);
        if (String.isNotBlank(fromValue) && padded.compareTo(pad(fromValue, len)) < 0) {
            return false;
        }
        if (String.isNotBlank(toValue) && padded.compareTo(pad(toValue, len)) > 0) {
            return false;
        }
        return true;
    }

    // 先頭を 0 で埋めて len 桁にする（空の場合は空）
    @TestVisible
    private static String pad(String value, Integer len) {
        return String.isBlank(value) ? '' : value.trim().leftPad(len, '0');
    }
}
