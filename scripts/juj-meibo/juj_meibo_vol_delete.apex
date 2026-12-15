// =====================================================================
// 応募者名簿CSV出力 大量データ 削除スクリプト（繰り返し実行）
// 内容：juj_meibo_vol.apex で登録した応募・応募明細・相談員を CHUNK 件ずつ削除する。すべて消えたら従事事業 9810099/2099 も削除する
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_vol_delete.apex --target-org <alias>
//       ログの REMAINING=0 になるまで繰り返す
//
// 誤って削除しないための確認（1 つでも当てはまれば、その回は何も削除せずにエラーで中断する）
//   1. 従事事業は、番号・年度・名称・支部（SB1）・従事場所（BS1）がすべて vol と一致するものだけを対象にする（2 件以上あれば中断）
//   2. 応募は、応募者が vol で作った相談員（相談員番号 96＋5 桁、氏名「名簿大量」＋相談員番号）で、会員が空のものだけ。
//      それ以外の応募が大量データの従事事業にあれば中断
//   3. 削除する応募・応募明細・相談員を、削除しないレコードが参照している場合は中断
//      （例：大量データの相談員が他の従事事業に応募している）
//   4. 従事事業は、応募がすべて消え、かつ他のレコードから参照されていない場合だけ削除する
//      （参照がある場合は削除せずにログを出す）
// ※ LIKE は使わない（完全一致・番号の形式のみ）
// =====================================================================

Integer CHUNK = 2000;

// ---------- キー（vol と同じ値）----------
String VOL_JIGYO_NO = '9810099';
String VOL_NENDO = '2099';
String VOL_JIGYO_NAME = 'テスト名簿大量データ';
String SIBU_ACCOUNT_NAME = 'テスト名簿東支部Acc'; // insert の SB1
String SIBU_CODE = '981';
String BASYO_NO = '9810000001'; // insert の BS1
String BASYO_NAME = 'テスト名簿会場東';
Pattern SODANIN_NO_PATTERN = Pattern.compile('96[0-9]{5}'); // 96＋5 桁
String SODANIN_NAME_PREFIX = '名簿大量';

// parentIds を参照している、削除しないレコード（deletingIds 以外）を探す（juj_meibo_delete.apex と同じ）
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
            found.add(parentType + ' ← ' + childName + '：参照を確認できません（' + e.getMessage() + '）');
            continue;
        }
        if (c > 0) {
            found.add(parentType + ' ← ' + childName + '（' + String.join(fieldsByChild.get(childName), '・') + '）' + c + ' 件');
        }
    }
    return found;
}

// ---------- 大量データの従事事業 ----------
List<Juji_Jigyo__c> jvs = new List<Juji_Jigyo__c>();
List<String> skipped = new List<String>();
for (Juji_Jigyo__c r : [
    SELECT Id, Juji_Juji_Jigyo_Name__c, Juji_Jimusyo_Hojin__r.Name, Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c,
        Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c, Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_Name__c
    FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c = :VOL_JIGYO_NO AND Juji_Jisi_Nendo__c = :VOL_NENDO
]) {
    if (r.Juji_Juji_Jigyo_Name__c == VOL_JIGYO_NAME
        && r.Juji_Jimusyo_Hojin__r?.Name == SIBU_ACCOUNT_NAME && r.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c == SIBU_CODE
        && r.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c == BASYO_NO && r.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_Name__c == BASYO_NAME) {
        jvs.add(r);
    } else {
        skipped.add('従事事業 ' + VOL_JIGYO_NO + '/' + VOL_NENDO + '（' + r.Juji_Juji_Jigyo_Name__c + '）');
    }
}
if (!skipped.isEmpty()) {
    System.debug(LoggingLevel.ERROR, '対象外（キーは一致するが内容が違うため削除しない）：' + String.join(skipped, '、'));
}
if (jvs.size() > 1) {
    throw new IllegalArgumentException('大量データの従事事業が ' + jvs.size() + ' 件あります。削除していません。');
}
if (jvs.isEmpty()) {
    System.debug(LoggingLevel.ERROR, '大量データの従事事業はありません。REMAINING=0');
    return;
}
Juji_Jigyo__c jv = jvs[0];

// ---------- 応募（vol で作った相談員の応募だけ）----------
List<Juji_Jigyo_Oubo__c> oubos = [
    SELECT Id, Oubo_Kaiin__c, Oubo_Soudanin_Master__c, Oubo_Soudanin_Master__r.SouM_Sodanin_No__c, Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c
    FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :jv.Id ORDER BY Id LIMIT :CHUNK
];
List<String> errors = new List<String>();
Set<Id> oubosIds = new Set<Id>();
Set<Id> sodaninIds = new Set<Id>();
for (Juji_Jigyo_Oubo__c o : oubos) {
    String no = o.Oubo_Soudanin_Master__r?.SouM_Sodanin_No__c;
    Boolean ours = o.Oubo_Kaiin__c == null && no != null && SODANIN_NO_PATTERN.matcher(no).matches()
        && o.Oubo_Soudanin_Master__r.SouM_Sodanin_Name__c == SODANIN_NAME_PREFIX + no;
    if (!ours) {
        if (errors.size() < 10) {
            errors.add('vol で作った相談員以外の応募があります（応募 Id ' + o.Id + '）');
        }
        continue;
    }
    oubosIds.add(o.Id);
    sodaninIds.add(o.Oubo_Soudanin_Master__c);
}
Map<Id, Juji_Jigyo_Oubo_Meisai__c> meisais = new Map<Id, Juji_Jigyo_Oubo_Meisai__c>([
    SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c IN :oubosIds
]);

Set<Id> deletingIds = new Set<Id>();
deletingIds.addAll(oubosIds);
deletingIds.addAll(sodaninIds);
deletingIds.addAll(meisais.keySet());
if (errors.isEmpty()) {
    errors.addAll(findExternalRefs(Juji_Jigyo_Oubo_Meisai__c.SObjectType, meisais.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Jigyo_Oubo__c.SObjectType, oubosIds, deletingIds));
    errors.addAll(findExternalRefs(Soudanin_Master__c.SObjectType, sodaninIds, deletingIds));
}
if (!errors.isEmpty()) {
    throw new IllegalArgumentException('削除を中断しました（この回は何も削除していません）：' + String.join(errors, '／'));
}

delete meisais.values();
delete [SELECT Id FROM Juji_Jigyo_Oubo__c WHERE Id IN :oubosIds];
delete [SELECT Id FROM Soudanin_Master__c WHERE Id IN :sodaninIds];

// ---------- 応募がなくなったら従事事業も削除（他から参照されていない場合だけ）----------
Integer remaining = [SELECT COUNT() FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :jv.Id];
String jigyoMsg = '';
if (remaining == 0) {
    List<String> refs = findExternalRefs(Juji_Jigyo__c.SObjectType, new Set<Id>{ jv.Id }, new Set<Id>{ jv.Id });
    if (refs.isEmpty()) {
        delete jv;
        jigyoMsg = '、従事事業 1 件';
    } else {
        jigyoMsg = '。従事事業は他のレコードから参照されているため削除しません：' + String.join(refs, '／');
    }
}
System.debug(LoggingLevel.ERROR, '削除：応募 ' + oubosIds.size() + ' 件、応募明細 ' + meisais.size() + ' 件、相談員 ' + sodaninIds.size()
    + ' 件' + jigyoMsg + '。REMAINING=' + remaining);
