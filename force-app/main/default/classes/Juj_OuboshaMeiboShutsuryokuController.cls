public with sharing class Juj_OuboshaMeiboShutsuryokuController {
    
    @AuraEnabled
    public static List<Juji_Jigyo_Oubo__c> getCsvDataChunk(Map<String, String> searchParams, Id lastRecordId) {
        // 基本のクエリ文字列
        String query = 'SELECT Id, ' +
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
            // ★修正：ここに漏れていた「個人法人区分(SouM_Kojin_Hojin_Kubun__c)」を追加しました
            'Oubo_Soudanin_Master__r.SouM_Jimusyo_Tel_No__c, Oubo_Soudanin_Master__r.SouM_Jimusyo_Fax_No__c, Oubo_Soudanin_Master__r.SouM_Kojin_Hojin_Kubun__c ' +
            'FROM Juji_Jigyo_Oubo__c ' ;
        
        List<String> conditions = new List<String>();

        // ページネーション用（2回目以降の取得）
        if (lastRecordId != null) {
            conditions.add('Id > :lastRecordId');
        }

        // --- WHERE句の動的生成 ---
        
        // 1. 実施年度
        String nendoStart = searchParams.get('nendoStart');
        String nendoEnd = searchParams.get('nendoEnd');
        conditions.add('Oubo_Juji_Jigyo__r.Juji_Jisi_Nendo__c >= :nendoStart');
        conditions.add('Oubo_Juji_Jigyo__r.Juji_Jisi_Nendo__c <= :nendoEnd');

        // 2. 従事事業No. (今回追加した条件)
        String jigyoStart = searchParams.get('jigyoStart');
        String jigyoEnd = searchParams.get('jigyoEnd');
        if (String.isNotBlank(jigyoStart)) conditions.add('Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c >= :jigyoStart');
        if (String.isNotBlank(jigyoEnd)) conditions.add('Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c <= :jigyoEnd');

        // 3. 従事場所No.
        String bashoStart = searchParams.get('bashoStart');
        String bashoEnd = searchParams.get('bashoEnd');
        if (String.isNotBlank(bashoStart)) conditions.add('Oubo_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c >= :bashoStart');
        if (String.isNotBlank(bashoEnd)) conditions.add('Oubo_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c <= :bashoEnd');

        // 4. 支部コード
        String shibuStart = searchParams.get('shibuStart');
        String shibuEnd = searchParams.get('shibuEnd');
        if (String.isNotBlank(shibuStart)) conditions.add('Oubo_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c >= :shibuStart');
        if (String.isNotBlank(shibuEnd)) conditions.add('Oubo_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c <= :shibuEnd');

        // 条件を WHERE で結合
        if (!conditions.isEmpty()) {
            query += ' WHERE ' + String.join(conditions, ' AND ');
        }
        
        // 常にIDでソートし、1万件ずつ取得
        query += ' ORDER BY Id ASC LIMIT 10000';
        
        return Database.query(query);
    }

    @AuraEnabled
    public static List<SObject> getCsvKanoNichiChunk(Map<String, String> searchParams, Id lastRecordId) {
        String query = 'SELECT Id, Oubo_Meisa_Juji_Kano_Nengapi__c, ' +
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
            
            // 従事事業情報 (直接参照：Oubo_Meisa_Juji_Jigyo__r)
            'Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_Name__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Jisi_Nendo__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c, ' +
            'Oubo_Meisa_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Name__c, ' +
            'Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c, Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_Name__c ' +
            
            'FROM Juji_Jigyo_Oubo_Meisai__c ';
        
        List<String> conditions = new List<String>();

        if (lastRecordId != null) {
            conditions.add('Id > :lastRecordId');
        }

        // WHERE条件
        String nendoStart = searchParams.get('nendoStart');
        String nendoEnd = searchParams.get('nendoEnd');
        conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Jisi_Nendo__c >= :nendoStart');
        conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Jisi_Nendo__c <= :nendoEnd');

        String jigyoStart = searchParams.get('jigyoStart');
        String jigyoEnd = searchParams.get('jigyoEnd');
        if (String.isNotBlank(jigyoStart)) conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c >= :jigyoStart');
        if (String.isNotBlank(jigyoEnd)) conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c <= :jigyoEnd');

        String bashoStart = searchParams.get('bashoStart');
        String bashoEnd = searchParams.get('bashoEnd');
        if (String.isNotBlank(bashoStart)) conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c >= :bashoStart');
        if (String.isNotBlank(bashoEnd)) conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c <= :bashoEnd');

        String shibuStart = searchParams.get('shibuStart');
        String shibuEnd = searchParams.get('shibuEnd');
        if (String.isNotBlank(shibuStart)) conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c >= :shibuStart');
        if (String.isNotBlank(shibuEnd)) conditions.add('Oubo_Meisa_Juji_Jigyo__r.Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c <= :shibuEnd');

        if (!conditions.isEmpty()) {
            query += ' WHERE ' + String.join(conditions, ' AND ');
        }
        
        query += ' ORDER BY Id ASC LIMIT 10000';
        return Database.query(query);
    }
}
