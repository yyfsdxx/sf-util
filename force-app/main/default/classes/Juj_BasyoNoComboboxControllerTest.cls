/**
 * Juj_BasyoNoComboboxController のテストクラス
 */
@IsTest
private class Juj_BasyoNoComboboxControllerTest {

    @TestSetup
    static void setup() {
        insert new List<Juji_Basyo_Master__c>{
            new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = '0000000012', JujM_Juji_Basyo_Name__c = '場所12', JujM_Sibu_Code__c = '001'),
            new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = '0000000011', JujM_Juji_Basyo_Name__c = '場所11', JujM_Sibu_Code__c = '001'),
            new Juji_Basyo_Master__c(JujM_Juji_Basyo_No__c = '0000000021', JujM_Juji_Basyo_Name__c = '場所21', JujM_Sibu_Code__c = '001')
        };
    }

    // 前方一致・従事場所No. の昇順
    @IsTest
    static void searchBasyo_prefix_sorted() {
        List<Juj_BasyoNoComboboxController.BasyoOption> options = Juj_BasyoNoComboboxController.searchBasyo('000000001');
        Assert.areEqual(2, options.size());
        Assert.areEqual('0000000011', options[0].basyoNo);
        Assert.areEqual('場所11', options[0].basyoName);
        Assert.isNotNull(options[0].id);
        Assert.areEqual('0000000012', options[1].basyoNo);
    }

    // 前後の空白は除いて検索する
    @IsTest
    static void searchBasyo_trimmed() {
        Assert.areEqual(1, Juj_BasyoNoComboboxController.searchBasyo(' 0000000021 ').size());
    }

    // 未入力は検索しない
    @IsTest
    static void searchBasyo_blank_empty() {
        Assert.areEqual(0, Juj_BasyoNoComboboxController.searchBasyo('').size());
        Assert.areEqual(0, Juj_BasyoNoComboboxController.searchBasyo(null).size());
    }

    // LIKE の特殊文字は通常の文字として検索する（全件ヒットしない）
    @IsTest
    static void searchBasyo_wildcard_escaped() {
        Assert.areEqual(0, Juj_BasyoNoComboboxController.searchBasyo('%').size());
        Assert.areEqual(0, Juj_BasyoNoComboboxController.searchBasyo('_').size());
    }

    // 最大件数
    @IsTest
    static void searchBasyo_maxRows() {
        List<Juji_Basyo_Master__c> basyos = new List<Juji_Basyo_Master__c>();
        for (Integer i = 0; i < Juj_BasyoNoComboboxController.MAX_ROWS + 5; i++) {
            basyos.add(new Juji_Basyo_Master__c(
                JujM_Juji_Basyo_No__c = '9' + String.valueOf(i).leftPad(9, '0'),
                JujM_Juji_Basyo_Name__c = '場所',
                JujM_Sibu_Code__c = '001'
            ));
        }
        insert basyos;
        Assert.areEqual(Juj_BasyoNoComboboxController.MAX_ROWS, Juj_BasyoNoComboboxController.searchBasyo('9').size());
    }
}
