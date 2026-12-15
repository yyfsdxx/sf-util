// =====================================================================
// 応募者名簿CSV出力 単体テスト用データ 削除スクリプト
// 内容：juj_meibo_insert.apex で登録したデータを削除する（応募明細 → 応募 → 従事事業 → 従事場所マスタ → 会員 → 相談員 → 支部）
// 実行：sf apex run --file scripts/juj-meibo/juj_meibo_delete.apex --target-org <alias>
//
// 誤って削除しないための確認（1 つでも当てはまれば何も削除せずにエラーで中断する）
//   1. キー（番号）だけでなく、名称・支部などの内容がすべて insert と一致するレコードだけを対象にする
//      キーは一致するが内容が違うレコードは対象外として「対象外」にログを出す（削除しない）
//   2. 件数が insert の件数を超える場合は中断
//   3. テストの従事事業に、テストの会員・相談員以外の応募がある場合は中断
//   4. 削除するレコードを、削除しないレコードが参照している場合は中断
//      （カスタムオブジェクト・取引先・取引先責任者の参照項目をすべて確認する。
//        例：他の人の会員がテストの支部に所属している、他の従事事業がテストの従事場所を使っている）
//   5. 大量データ（従事事業 9810099/2099）の応募が残っている場合は中断（先に juj_meibo_vol_delete.apex）
//
// DRY_RUN = true（既定）：確認だけ行い、削除する件数と内容をログに出す。削除はしない
// DRY_RUN = false：確認がすべて通った場合だけ削除する（エラーの場合はすべて取り消される）
// ※ LIKE は使わない（完全一致のみ）
// =====================================================================

Boolean DRY_RUN = true;

// ---------- テストデータの内容（insert と同じ値）----------
// 支部：Name, 支部コード, 支部名
List<List<String>> SIBU_DEFS = new List<List<String>>{
    new List<String>{ 'テスト名簿東支部Acc', '981', 'テスト名簿東支部' },
    new List<String>{ 'テスト名簿西支部Acc', '982', 'テスト名簿西支部' },
    new List<String>{ 'テスト名簿南支部Acc', '983', 'テスト名簿南支部' }
};
// 従事場所マスタ：従事場所No., 従事場所名, 支部コード
List<List<String>> BASYO_DEFS = new List<List<String>>{
    new List<String>{ '9810000001', 'テスト名簿会場東', '981' },
    new List<String>{ '9810000002', 'テスト名簿会場西', '982' },
    new List<String>{ '9810000003', 'テスト名簿会場南', '983' },
    new List<String>{ '98101', 'テスト名簿会場（短番号）', '981' }
};
// 従事事業：従事事業No., 実施年度, 従事事業名（最後は大量データの事業。応募が残っていなければ一緒に削除する）
List<List<String>> JIGYO_DEFS = new List<List<String>>{
    new List<String>{ '9810001', '2026', 'テスト名簿事業A' },
    new List<String>{ '9810002', '2026', 'テスト名簿事業B' },
    new List<String>{ '9810003', '2026', 'テスト名簿事業C' },
    new List<String>{ '9810004', '2026', 'テスト名簿事業D' },
    new List<String>{ '9810001', '2025', 'テスト名簿事業A2025' },
    new List<String>{ '9810001', '2027', 'テスト名簿事業A2027' },
    new List<String>{ '98199', '2026', 'テスト名簿事業E短番号' },
    new List<String>{ '9810008', '2026', 'テスト名簿事業F応募なし' },
    new List<String>{ '9810002', '2026', 'テスト名簿事業B短場所' },
    new List<String>{ '9810099', '2099', 'テスト名簿大量データ' }
};
String VOL_JIGYO_NAME = 'テスト名簿大量データ';
// 会員：登録番号, 姓, 名（名なしは空文字）
List<List<String>> KAIIN_DEFS = new List<List<String>>{
    new List<String>{ '8981001', '名簿', '一郎' },
    new List<String>{ '8981002', '名簿', '二郎' },
    new List<String>{ '8981003', '名簿', '三郎' },
    new List<String>{ '8981004', '名簿', '四郎' },
    new List<String>{ '8981005', '名簿五郎', '' }
};
// 相談員：相談員番号, 氏名
List<List<String>> SODANIN_DEFS = new List<List<String>>{
    new List<String>{ '9981001', '名簿 花子' },
    new List<String>{ '9981002', '名簿法人相談' }
};
// 件数の上限（insert の件数。これを超える場合は中断）
Integer MAX_OUBO = 13;
Integer MAX_MEISAI = 13;

// ---------- 確認用の関数 ----------
// 空文字と null を同じに扱って比較する
Boolean same(String a, String b) {
    return (String.isBlank(a) ? '' : a) == (String.isBlank(b) ? '' : b);
}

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

List<String> errors = new List<String>(); // 1 つでもあれば中断
List<String> skipped = new List<String>(); // キーは一致するが内容が違うため対象外

// ---------- 1. 支部 ----------
Set<String> sibuNames = new Set<String>();
for (List<String> d : SIBU_DEFS) sibuNames.add(d[0]);
Map<Id, Account> sibus = new Map<Id, Account>();
Map<String, Id> sibuIdByCode = new Map<String, Id>();
for (Account r : [
    SELECT Id, Name, Jims_Sibu_Code__c, Jims_Sibu_Name__c, Jims_sibu_kubun__c FROM Account WHERE Name IN :sibuNames
]) {
    Boolean ok = false;
    for (List<String> d : SIBU_DEFS) {
        if (r.Name == d[0] && r.Jims_Sibu_Code__c == d[1] && r.Jims_Sibu_Name__c == d[2] && r.Jims_sibu_kubun__c == '2') {
            ok = true;
            if (sibuIdByCode.containsKey(d[1])) {
                errors.add('支部 ' + d[0] + '（' + d[1] + '）が 2 件以上あります');
            }
            sibuIdByCode.put(d[1], r.Id);
        }
    }
    if (ok) {
        sibus.put(r.Id, r);
    } else {
        skipped.add('支部 ' + r.Name + '（支部コード ' + r.Jims_Sibu_Code__c + '、支部名 ' + r.Jims_Sibu_Name__c + '）');
    }
}

// ---------- 2. 従事場所マスタ ----------
Set<String> basyoNos = new Set<String>();
for (List<String> d : BASYO_DEFS) basyoNos.add(d[0]);
Map<Id, Juji_Basyo_Master__c> basyos = new Map<Id, Juji_Basyo_Master__c>();
for (Juji_Basyo_Master__c r : [
    SELECT Id, JujM_Juji_Basyo_No__c, JujM_Juji_Basyo_Name__c, JujM_Sibu_Code__c FROM Juji_Basyo_Master__c
    WHERE JujM_Juji_Basyo_No__c IN :basyoNos
]) {
    Boolean ok = false;
    for (List<String> d : BASYO_DEFS) {
        if (r.JujM_Juji_Basyo_No__c == d[0] && r.JujM_Juji_Basyo_Name__c == d[1] && r.JujM_Sibu_Code__c == d[2]) {
            ok = true;
        }
    }
    if (ok) {
        basyos.put(r.Id, r);
    } else {
        skipped.add('従事場所 ' + r.JujM_Juji_Basyo_No__c + '（' + r.JujM_Juji_Basyo_Name__c + '）');
    }
}
if (basyos.size() > BASYO_DEFS.size()) {
    errors.add('従事場所マスタが ' + basyos.size() + ' 件あります（上限 ' + BASYO_DEFS.size() + '）');
}

// ---------- 3. 従事事業（番号・年度・名称が一致し、事業の支部がテストの支部のもの）----------
Set<String> jigyoNos = new Set<String>();
Set<String> nendos = new Set<String>();
for (List<String> d : JIGYO_DEFS) {
    jigyoNos.add(d[0]);
    nendos.add(d[1]);
}
Map<Id, Juji_Jigyo__c> jigyos = new Map<Id, Juji_Jigyo__c>();
Id volJigyoId;
for (Juji_Jigyo__c r : [
    SELECT Id, Juji_Juji_Jigyo_No__c, Juji_Jisi_Nendo__c, Juji_Juji_Jigyo_Name__c, Juji_Jimusyo_Hojin__c, Juji_Juji_Basyo_Master__c
    FROM Juji_Jigyo__c WHERE Juji_Juji_Jigyo_No__c IN :jigyoNos AND Juji_Jisi_Nendo__c IN :nendos
]) {
    Boolean keyMatch = false;
    Boolean ok = false;
    for (List<String> d : JIGYO_DEFS) {
        if (r.Juji_Juji_Jigyo_No__c == d[0] && r.Juji_Jisi_Nendo__c == d[1]) {
            keyMatch = true;
            if (r.Juji_Juji_Jigyo_Name__c == d[2] && sibus.containsKey(r.Juji_Jimusyo_Hojin__c)
                && basyos.containsKey(r.Juji_Juji_Basyo_Master__c)) {
                ok = true;
            }
        }
    }
    if (!keyMatch) {
        continue; // 番号と年度の組み合わせが違う（例：9810008/2025）
    }
    if (ok) {
        jigyos.put(r.Id, r);
        if (r.Juji_Juji_Jigyo_Name__c == VOL_JIGYO_NAME) {
            volJigyoId = r.Id;
        }
    } else {
        skipped.add('従事事業 ' + r.Juji_Juji_Jigyo_No__c + '/' + r.Juji_Jisi_Nendo__c + '（' + r.Juji_Juji_Jigyo_Name__c + '）');
    }
}
if (jigyos.size() > JIGYO_DEFS.size()) {
    errors.add('従事事業が ' + jigyos.size() + ' 件あります（上限 ' + JIGYO_DEFS.size() + '）');
}
if (volJigyoId != null) {
    Integer volCount = [SELECT COUNT() FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c = :volJigyoId];
    if (volCount > 0) {
        errors.add('大量データの応募が ' + volCount + ' 件残っています。先に juj_meibo_vol_delete.apex を REMAINING=0 まで実行してください');
    }
}

// ---------- 4. 会員（登録番号・姓・名が一致し、所属事務所・法人がテストの支部のもの）----------
Set<String> kaiinNos = new Set<String>();
for (List<String> d : KAIIN_DEFS) kaiinNos.add(d[0]);
Map<Id, Contact> members = new Map<Id, Contact>();
for (Contact r : [SELECT Id, Kaii_Toroku_No__c, LastName, FirstName, AccountId FROM Contact WHERE Kaii_Toroku_No__c IN :kaiinNos]) {
    Boolean ok = false;
    for (List<String> d : KAIIN_DEFS) {
        if (r.Kaii_Toroku_No__c == d[0] && same(r.LastName, d[1]) && same(r.FirstName, d[2]) && sibus.containsKey(r.AccountId)) {
            ok = true;
        }
    }
    if (ok) {
        members.put(r.Id, r);
    } else {
        skipped.add('会員 ' + r.Kaii_Toroku_No__c + '（' + r.LastName + ' ' + (r.FirstName == null ? '' : r.FirstName) + '）');
    }
}
if (members.size() > KAIIN_DEFS.size()) {
    errors.add('会員が ' + members.size() + ' 件あります（上限 ' + KAIIN_DEFS.size() + '）');
}

// ---------- 5. 相談員（相談員番号・氏名が一致するもの）----------
Set<String> sodaninNos = new Set<String>();
for (List<String> d : SODANIN_DEFS) sodaninNos.add(d[0]);
Map<Id, Soudanin_Master__c> sodanins = new Map<Id, Soudanin_Master__c>();
for (Soudanin_Master__c r : [
    SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c FROM Soudanin_Master__c WHERE SouM_Sodanin_No__c IN :sodaninNos
]) {
    Boolean ok = false;
    for (List<String> d : SODANIN_DEFS) {
        if (r.SouM_Sodanin_No__c == d[0] && r.SouM_Sodanin_Name__c == d[1]) {
            ok = true;
        }
    }
    if (ok) {
        sodanins.put(r.Id, r);
    } else {
        skipped.add('相談員 ' + r.SouM_Sodanin_No__c + '（' + r.SouM_Sodanin_Name__c + '）');
    }
}
if (sodanins.size() > SODANIN_DEFS.size()) {
    errors.add('相談員が ' + sodanins.size() + ' 件あります（上限 ' + SODANIN_DEFS.size() + '）');
}

// ---------- 6. 応募・応募明細（テストの従事事業の応募。応募者がテストの会員・相談員でない応募があれば中断）----------
Map<Id, Juji_Jigyo_Oubo__c> oubos = new Map<Id, Juji_Jigyo_Oubo__c>([
    SELECT Id, Oubo_Kaiin__c, Oubo_Soudanin_Master__c, Oubo_Uketuke_No__c FROM Juji_Jigyo_Oubo__c WHERE Oubo_Juji_Jigyo__c IN :jigyos.keySet()
]);
for (Juji_Jigyo_Oubo__c o : oubos.values()) {
    Boolean ours = (o.Oubo_Kaiin__c != null && members.containsKey(o.Oubo_Kaiin__c))
        || (o.Oubo_Soudanin_Master__c != null && sodanins.containsKey(o.Oubo_Soudanin_Master__c));
    if (!ours) {
        errors.add('テストの従事事業に、テストの会員・相談員以外の応募があります（応募 Id ' + o.Id + '）');
    }
}
if (oubos.size() > MAX_OUBO) {
    errors.add('応募が ' + oubos.size() + ' 件あります（上限 ' + MAX_OUBO + '）');
}
Map<Id, Juji_Jigyo_Oubo_Meisai__c> meisais = new Map<Id, Juji_Jigyo_Oubo_Meisai__c>([
    SELECT Id FROM Juji_Jigyo_Oubo_Meisai__c WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c IN :oubos.keySet()
]);
if (meisais.size() > MAX_MEISAI) {
    errors.add('応募明細が ' + meisais.size() + ' 件あります（上限 ' + MAX_MEISAI + '）');
}

// ---------- 7. 削除しないレコードからの参照 ----------
Set<Id> deletingIds = new Set<Id>();
deletingIds.addAll(sibus.keySet());
deletingIds.addAll(basyos.keySet());
deletingIds.addAll(jigyos.keySet());
deletingIds.addAll(members.keySet());
deletingIds.addAll(sodanins.keySet());
deletingIds.addAll(oubos.keySet());
deletingIds.addAll(meisais.keySet());
if (errors.isEmpty()) {
    errors.addAll(findExternalRefs(Juji_Jigyo_Oubo_Meisai__c.SObjectType, meisais.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Jigyo_Oubo__c.SObjectType, oubos.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Jigyo__c.SObjectType, jigyos.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Juji_Basyo_Master__c.SObjectType, basyos.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Contact.SObjectType, members.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Soudanin_Master__c.SObjectType, sodanins.keySet(), deletingIds));
    errors.addAll(findExternalRefs(Account.SObjectType, sibus.keySet(), deletingIds));
}

// ---------- 結果 ----------
String summary = '応募明細 ' + meisais.size() + '、応募 ' + oubos.size() + '、従事事業 ' + jigyos.size() + '、従事場所マスタ ' + basyos.size()
    + '、会員 ' + members.size() + '、相談員 ' + sodanins.size() + '、支部 ' + sibus.size();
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
delete sodanins.values();
delete sibus.values();

System.debug(LoggingLevel.ERROR, '削除完了：' + summary);
