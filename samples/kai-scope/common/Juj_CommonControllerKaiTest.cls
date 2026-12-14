/**
 * Juj_CommonController.getLoginUserInfo() の kaiId（所属税理士会）のテスト
 *
 * 外部ユーザ（本会・支部の職員）を作成して getLoginUserInfo().kaiId を確認する。
 * ・外部ユーザの取引先の所有者はロールが必要なため、ロール付きのユーザで取引先・取引先責任者・外部ユーザを作成する
 * ・外部ユーザのプロファイルは UserType で取得する（実際のプロファイル名が決まっていれば、名前で取得してもよい）
 */
@IsTest
private class Juj_CommonControllerKaiTest {

    private static final String KAI_STAFF = '本会職員（会テスト）';
    private static final String SIBU_STAFF = '支部職員（会テスト）';

    @TestSetup
    static void setup() {
        Id adminProfileId = [SELECT Id FROM Profile WHERE Name IN ('システム管理者', 'System Administrator') LIMIT 1].Id;
        UserRole role = new UserRole(Name = '会テスト用ロール');
        insert role;
        User owner = newUser('owner', adminProfileId, null);
        owner.UserRoleId = role.Id;
        insert owner;

        System.runAs(owner) {
            Account kai = new Account(Name = '近畿税理士会', Jims_Sibu_Code__c = '000', Jims_Sibu_Name__c = 'テスト税理士会',
                Jims_sibu_kubun__c = '0');
            insert kai;
            Account sibu = new Account(Name = 'テスト東支部', Jims_Sibu_Code__c = '001', Jims_Sibu_Name__c = '東支部',
                Jims_sibu_kubun__c = '2', Jims_Shozoku_Zerisikai__c = kai.Id);
            insert sibu;

            Contact kaiStaff = new Contact(LastName = KAI_STAFF, AccountId = kai.Id);
            Contact sibuStaff = new Contact(LastName = SIBU_STAFF, AccountId = sibu.Id);
            insert new List<Contact>{ kaiStaff, sibuStaff };

            Id portalProfileId = [
                SELECT Id FROM Profile
                WHERE UserType IN ('PowerCustomerSuccess', 'CspLitePortal', 'CustomerSuccess', 'PowerPartner')
                LIMIT 1
            ].Id;
            insert new List<User>{
                newUser('kai', portalProfileId, kaiStaff.Id),
                newUser('sibu', portalProfileId, sibuStaff.Id)
            };
        }
    }

    // ==================== ヘルパー ====================
    private static User newUser(String key, Id profileId, Id contactId) {
        String uname = 'juj.kaitest.' + key + '.' + System.now().getTime() + '@example.com';
        return new User(
            Username = uname, Email = uname, LastName = '会テスト ' + key, Alias = ('kt' + key).left(8),
            ProfileId = profileId, ContactId = contactId,
            TimeZoneSidKey = 'Asia/Tokyo', LocaleSidKey = 'ja_JP', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'ja'
        );
    }

    private static User staffUser(String contactName) {
        return [SELECT Id FROM User WHERE Contact.LastName = :contactName LIMIT 1];
    }

    private static Id kaiId() {
        return [SELECT Id FROM Account WHERE Name = '近畿税理士会' AND Jims_sibu_kubun__c = '0' LIMIT 1].Id;
    }

    // ==================== getLoginUserInfo().kaiId ====================
    // 本会の職員：会＝所属事務局自身
    @IsTest
    static void getLoginUserInfo_honkaiStaff_kaiIsSelf() {
        Id expected = kaiId();
        Juj_CommonController.UserInitInfo info;
        System.runAs(staffUser(KAI_STAFF)) {
            Test.startTest();
            info = Juj_CommonController.getLoginUserInfo();
            Test.stopTest();
        }
        Assert.areEqual('0', info.userType, '本会・事務局ユーザ');
        Assert.areEqual(String.valueOf(expected), info.kaiId, '本会の職員の会は所属事務局自身');
    }

    // 支部の職員：会＝所属事務局（支部）の 所属税理士会
    @IsTest
    static void getLoginUserInfo_sibuStaff_kaiIsShozokuZeirishikai() {
        Id expected = kaiId();
        Juj_CommonController.UserInitInfo info;
        System.runAs(staffUser(SIBU_STAFF)) {
            Test.startTest();
            info = Juj_CommonController.getLoginUserInfo();
            Test.stopTest();
        }
        Assert.areEqual('2', info.userType, '支部ユーザ');
        Assert.areEqual(String.valueOf(expected), info.kaiId, '支部の職員の会は支部の所属税理士会');
    }

    // 内部ユーザ（所属事務局なし）：会は null
    @IsTest
    static void getLoginUserInfo_internalUser_kaiNull() {
        Test.startTest();
        Juj_CommonController.UserInitInfo info = Juj_CommonController.getLoginUserInfo();
        Test.stopTest();
        Assert.isNull(info.kaiId, '内部ユーザは会なし（会で絞らない）');
    }
}
