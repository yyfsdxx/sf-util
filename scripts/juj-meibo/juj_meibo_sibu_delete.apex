// =====================================================================
// 応募者名簿CSV出力 支部ユーザー用テストデータ 削除スクリプト
// 内容：juj_meibo_sibu_insert.apex で登録したデータを削除する（応募明細 → 応募 → 従事事業 → 従事場所マスタ → 会員 MX1）
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_sibu_delete.apex --target-org <alias>
//       juj_meibo_delete.apex より先に実行する（M2・S1 を参照しているため）
//
// ※ 実際の支部（SIBU_ACCOUNT_ID）と、juj_meibo_insert.apex の M2・S1 は削除しない
// 誤って削除しないための確認（1 つでも当てはまれば何も削除せずにエラーで中断する）
//   1. キーだけでなく、名称・支部（SIBU_ACCOUNT_ID）・従事場所がすべて sibu_insert と一致するレコードだけを対象にする
//   2. 件数が sibu_insert の件数を超える場合は中断
//   3. テストの従事事業に、MX1・M2・S1 以外の応募がある場合は中断
//   4. 削除するレコードを、削除しないレコードが参照している場合は中断
// DRY_RUN = true（既定）：確認だけ行い、削除する件数をログに出す。DRY_RUN = false で削除する
// =====================================================================

Boolean DRY_RUN = true;

// ---------- キー（sibu_insert と同じ値）----------
Id SIBU_ACCOUNT_ID = '001BE00000db7DmYAI';
String BASYO_NO = '9820000001';
String BASYO_NAME = 'テスト名簿支部ユーザ会場';
List<List<String>> JIGYO_DEFS = new List<List<String>>{
    new List<String>{ '9820001', '2026', 'テスト名簿支部ユーザ事業A' },
    new List<String>{ '9820002', '2026', 'テスト名簿支部ユーザ事業B' }
};
String KAIIN_NO = '8982001';
String KAIIN_LAST = '名簿';
String KAIIN_FIRST = '自支部';
String OTHER_KAIIN_NO = '8981002'; // M2（削除しない）
String SODANIN_NO = '9981001'; // S1（削除しない）
Integer MAX_OUBO = 4;
Integer MAX_MEISAI = 4;

// parentIds を参照している、削除しないレコード（deletingIds 以外）を探す
// 対象：カスタムオブジェクト（共有・履歴・フィード等を除く）・取引先・取引先責任者の参照項目
List<String> findExternalRefs(Schema.SObjectType parentType, Set<Id> parentIds, Set<Id> deletingIds) {
    List<String> found = new List<String>();
    if (parentIds.isEmpty()) {
        return found;
    }
    Map<String, List<String>> fieldsByChild = new Map<String, List<String>>();
    for (Schema.ChildRelationship cr : parentType.getDescribe().getChildRelationships()) {
        Schema.DescribeSObjectResult child = cr.getChildSObject().getDescribe();
        String childName = child.getName();
        if (!(child.isCustom() || childName == 'Account' || childName == 'Contact')) {
            continue;
        }
        if (childName.endsWith('__Share') || childName.endsWith('__History') || childName.endsWith('__Feed')
            || childName.endsWith('__ChangeEvent') || childName.endsWith('__x') || childName.endsWith('__b') || !child.isQueryable()) {
            continue;
        }
        Schema.DescribeFieldResult f = cr.getField().getDescribe();
        if (!f.isFilterable()) {
            continue;
        }
        if (!fieldsByChild.containsKey(childName)) {
            fieldsByChild.put(childName, new List<String>());
        }
        fieldsByChild.get(childName).add(f.getName());
    }
    Map<String, Object> binds = new Map<String, Object>{ 'parentIds' => parentIds, 'deletingIds' => deletingIds };
    for (String childName : fieldsByChild.keySet()) {
        if (Limits.getQueries() >= Limits.getLimitQueries() - 5) {
            throw new IllegalArgumentException('参照の確認で SOQL の上限に達するため中断しました（' + parentType + '）。削除していません。');
        }
        List<String> conds = new List<String>();
        for (String field : fieldsByChild.get(childName)) {
            conds.add(field + ' IN :parentIds');
        }
        String q = 'SELECT COUNT() FROM ' + childName + ' WHERE (' + String.join(conds, ' OR ') + ') AND Id NOT IN :deletingIds';
        Integer c;
        try {
            c = Database.countQueryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);
        } catch (Exception e) {
            // 確認できない参照がある場合は安全のため中断する
            found.add(parentType + ' ← ' + childName + '：参照を確認できません（' + e.getMessage() + '）');
            continue;
        }
        if (c > 0) {
            found.add(parentType + ' ← ' + childName + '（' + String.join(fieldsByChild.get(childName), '・') + '）' + c + ' 件');
        }
    }
    return found;
}

List<String> errors = new List<String>();
List<String> skipped = new List<String>();

// ---------- 従事場所マスタ ----------
Account sibu = [SELECT Id, Jims_Sibu_Code__c FROM Account WHERE Id = :SIBU_ACCOUNT_ID];
Map<Id, Juji_Basyo_Master__c> basyos = new Map<Id, Juji_Basyo_Master__c>();
for (Juji_Basyo_Master__c r : [
    SELECT Id, JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c, JujM_Sibu_Code__c FROM Juji_Basyo_Master__c WHERE JujM_Juji_Basyo_No__c = :BASYO_NO
]) {
    if (r.JujM_Juji_Basyo_Name__c == BASYO_NAME && r.JujM_Sibu_Code__c == sibu.Jims_Sibu_Code__c) {
        basyos.put(r.Id, r);
    } else {
        skipped.add('従事場所 ' + r.JujM_Juji_Basyo_No__c + '（' + r.JujM_Juji_Basyo_Name__c + '）');
    }
}
if (basyos.size() > 1) errors.add('従事場所マスタが ' + basyos.size() + ' 件あります（上限 1）');

// ---------- 従事事業（番号・年度・名称・支部・従事場所が一致）----------
Map<Id, Juji_Jigyo__c> jigyos = new Map<Id, Juji_Jigyo__c>();
for (List<String> d : JIGYO_DEFS) {
    for (Juji_Jigyo__c r : [
        SELECT Id, Juji_Juji_Jigyo_Name__c, Juji_Jimusyo_Hojin__c, Juji_Juji_Basyo_Master__c FROM Juji_Jigyo__c
        WHERE Juji_Juji_Jigyo_No__c = :d[0] AND Juji_Jisi_Nendo__c = :d[1]
    ]) {
        if (r.Juji_Juji_Jigyo_Name__c == d[2] && r.Juji_Jimusyo_Hojin__c == SIBU_ACCOUNT_ID && basyos.containsKey(r.Juji_Juji_Basyo_Master__c)) {
            jigyos.put(r.Id, r);
        } else {
            skipped.add('従事事業 ' + d[0] + '/' + d[1] + '（' + r.Juji_Juji_Jigyo_Name__c + '）');
        }
    }
}
if (jigyos.size() > JIGYO_DEFS.size()) errors.add('従事事業が ' + jigyos.size() + ' 件あります（上限 ' + JIGYO_DEFS.size() + '）');

// ---------- 会員 MX1（登録番号・姓・名・支部が一致）----------
Map<Id, Contact> members = new Map<Id, Contact>();
for (Contact r : [SELECT Id, LastName, FirstName, AccountId FROM Contact WHERE Kaii_Toroku_No__c = :KAIIN_NO]) {
    if (r.LastName == KAIIN_LAST && r.FirstName == KAIIN_FIRST && r.AccountId == SIBU_ACCOUNT_ID) {
        members.put(r.Id, r);
    } else {
        skipped.add('会員 ' + KAIIN_NO + '（' + r.LastName + ' ' + r.FirstName + '）');
    }
}
if (members.size() > 1) errors.add('会員 ' + KAIIN_NO + ' が ' + members.size() + ' 件あります（上限 1）');

// ---------- 応募・応募明細（応募者は MX1・M2・S1 のみ）----------
Set<Id> allowedApplicants = new Set<Id>(members.keySet());
for (Contact r : [SELECT Id FROM Contact WHERE Kaii_Toroku_No__c = :OTHER_KAIIN_NO]) allowedApplicants.add(r.Id);
for (Soudanin_Master__c r : [SELECT Id FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c = :SODANIN_NO]) allowedApplicants.add(r.Id);
Map<Id, Juji_Jigyo_Oubo__c> oubos = new Map<Id, Juji_Jigyo_Oubo__c>([
    SELECT Id, Oubo_Kaiin__c, Oubo_Soudanin_Master__c FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos.keySet()
]);
for (Juji_Jigyo_Oubo__c o : oubos.values()) {
    if (!(allowedApplicants.contains(o.Oubo_Kaiin__c) || allowedApplicants.contains(o.Oubo_Soudanin_Master__c))) {
        errors.add('テストの従事事業に、テストの会員・相談員以外の応募があります（応募 Id ' + o.Id + '）');
    }
}
if (oubos.size() > MAX_OUBO) errors.add('応募が ' + oubos.size() + ' 件あります（上限 ' + MAX_OUBO + '）');
Map<Id, Juji_Jigyo_Oubo_Meisai__c> meisais = new Map<Id, Juji_Jigyo_Oubo_Meisai__c>([
    SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c IN :oubos.keySet()
]);
if (meisais.size() > MAX_MEISAI) errors.add('応募明細が ' + meisais.size() + ' 件あります（上限 ' + MAX_MEISAI + '）');

// ---------- 削除しないレコードからの参照 ----------
Set<Id> deletingIds = new Set<Id>();
deletingIds.addAll(basyos.keySet());
deletingIds.addAll(jigyos.keySet());
deletingIds.addAll(members.keySet());
deletingIds.addAll(oubos.keySet());
deletingIds.addAll(meisais.keySet());
if (deletingIds.contains(SIBU_ACCOUNT_ID)) errors.add('実際の支部が削除対象に入っています');
if (errors.isEmpty()) {
    errors.addAll(findExternalRefs(Juji_Jigyo_Oubo_Meisai__c.SObjectType, meisais.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Jigyo_Oubo__c.SObjectType, oubos.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Jigyo__c.SObjectType, jigyos.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Basyo_Master__c.SObjectType, basyos.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Contact.SObjectType, members.keySet(), deletingIds));
}

String summary = '応募明細 ' + meisais.size() + '、応募 ' + oubos.size() + '、従事事業 ' + jigyos.size()
    + '、従事場所マスタ ' + basyos.size() + '、会員 ' + members.size() + '（支部・M2・S1 は削除しない）';
if (!skipped.isEmpty()) {
    System.debug(LoggingLevel.ERROR, '対象外（キーは一致するが内容が違うため削除しない）：' + String.join(skipped, '、'));
}
if (!errors.isEmpty()) {
    throw new IllegalArgumentException('削除を中断しました（何も削除していません）：' + String.join(errors, '／'));
}
if (DRY_RUN) {
    System.debug(LoggingLevel.ERROR, '【DRY_RUN】確認 OK。削除する件数：' + summary + '。削除する場合は DRY_RUN = false にして再実行してください');
    return;
}
delete meisais.values();
delete oubos.values();
delete jigyos.values();
delete basyos.values();
delete members.values();
System.debug(LoggingLevel.ERROR, '削除完了：' + summary);
