/**
 * JUJ080 従事事業応募登録 コントローラ
 * ※ 従事事業応募明細は1件＝1従事可能日の1時間帯（開始時間・終了時間）。
 *   画面とは日付ごと（kanoubiDates: [{ kanoubiDate, timeSlots: [{ startTime, endTime }] }]）に受け渡し、本クラスで変換する。
 *   変更モードの登録では、変更のあった時間帯のみ削除・登録する（変わらない時間帯はそのまま残す）。
 * ※ 排他チェック：応募は共通部品、応募明細は件数＋最新のシステム更新日時（明細の版）で行う。
 * ※ 参照範囲は共有設定に従う（SOQL・DML はユーザモードで実行し、支部の条件は付けない）。
 * ※ 業務エラーは JujiOboException で発生させ、AuraHandledException に変換して画面へ返す。
 *   一括割当実行中・排他のチェックは共通部品（Juj_CommonController）が AuraHandledException を発生させる。
 *   いずれもトランザクションはロールバックされる。
 * ※ LWC との受け渡しは、引数を基本型または JSON 文字列、戻り値を Map とする。
 */
public with sharing class Juj_JigyoOboTourokuController {

    private static final String TYPE_MEMBER = 'MEMBER'; // 会員
    private static final String TYPE_SODANIN = 'SODANIN'; // 相談員

    // 従事可能曜日フラグの値（API 参照名。表示ラベルは 1＝可、0＝不可）
    @TestVisible
    private static final String WEEKDAY_KA = '1';
    @TestVisible
    private static final String WEEKDAY_FUKA = '0';

    // 従事可能曜日（画面の値）と従事可能曜日フラグの項目
    @TestVisible
    private static final List<String> WEEKDAYS = new List<String>{ '日', '月', '火', '水', '木', '金', '土' };
    @TestVisible
    private static final Map<String, String> WEEKDAY_FIELDS = new Map<String, String>{
        '日' => 'Oubo_Juji_Kano_Yobi_Flag_Sun__c',
        '月' => 'Oubo_Juji_Kano_Yobi_Flag_Mon__c',
        '火' => 'Oubo_Juji_Kano_Yobi_Flag_Tue__c',
        '水' => 'Oubo_Juji_Kano_Yobi_Flag_Wed__c',
        '木' => 'Oubo_Juji_Kano_Yobi_Flag_Thu__c',
        '金' => 'Oubo_Juji_Kano_Yobi_Flag_Fri__c',
        '土' => 'Oubo_Juji_Kano_Yobi_Flag_Sat__c'
    };

    // スキル（8科目）の項目。画面とは項目の API 名をキーに受け渡す
    @TestVisible
    private static final List<String> SKILL_FIELDS = new List<String>{
        'Oubo_Skill_Syotoku_Zei__c', // 所得税
        'Oubo_Skill_Kaisyaho__c', // 会社法
        'Oubo_Skill_Hojin_Zei__c', // 法人税
        'Oubo_Skill_Zaimu_Kaikei__c', // 財務会計
        'Oubo_Skill_Sisan_Zei__c', // 資産税
        'Oubo_Skill_Joto_Sanrin__c', // 譲渡山林
        'Oubo_Skill_Syohi_Zei__c', // 消費税
        'Oubo_Skill_Zoyo_Zei__c' // 贈与税
    };

    // スキル（8科目）の項目 → 従事事業の対象税目フラグ（チェックボックス。ON の科目のみ入力可）
    @TestVisible
    private static final Map<String, String> SKILL_TARGET_FIELDS = new Map<String, String>{
        'Oubo_Skill_Syotoku_Zei__c' => 'Juji_Skill_Syotoku_Zei__c', // 所得税
        'Oubo_Skill_Kaisyaho__c' => 'Juji_Skill_Kaisyaho__c', // 会社法
        'Oubo_Skill_Hojin_Zei__c' => 'Juji_Skill_Hojin_Zei__c', // 法人税
        'Oubo_Skill_Zaimu_Kaikei__c' => 'Juji_Skill_Zaimu_Kaikei__c', // 財務会計
        'Oubo_Skill_Sisan_Zei__c' => 'Juji_Skill_Sisan_Zei__c', // 資産税
        'Oubo_Skill_Joto_Sanrin__c' => 'Juji_Skill_Joto_Sanrin__c', // 譲渡・山林
        'Oubo_Skill_Syohi_Zei__c' => 'Juji_Skill_Syohi_Zei__c', // 消費税
        'Oubo_Skill_Zoyo_Zei__c' => 'Juji_Skill_Zoyo_Zei__c' // 贈与税
    };

    // メッセージ（{メッセージID, 文言}）。末尾は 4.入力チェックの No.【要確認 QA-20】ID は暫定
    @TestVisible
    private static final List<String> E_JIGYO_NOT_FOUND = new List<String>{ 'JUJ080-E001', '従事事業が存在しません。' }; // No.16
    @TestVisible
    private static final List<String> E_JUJISHA_NOT_FOUND = new List<String>{ 'WLP007-0009', '従事者が存在しません。' }; // No.17
    @TestVisible
    private static final List<String> E_NO_JISSHIBI = new List<String>{ 'JUJ080-E002', '実施日が登録されていません。' }; // No.14
    // 【要確認】メッセージ ID・文言は暫定。{0}：退会日／退任日、{1}：退会年月日
    @TestVisible
    private static final List<String> E_TAIKAI = new List<String>{
        'JUJ080-E005',
        '従事可能日に{0}（{1}）より後の日付が含まれています。'
    }; // No.17-2
    @TestVisible
    private static final List<String> E_ALREADY_EXISTS = new List<String>{
        'JUJ080-E003',
        '指定された従事者の応募情報はすでに登録されています。応募情報表示ボタンで登録内容を表示してください。'
    }; // No.18
    @TestVisible
    private static final List<String> E_UPDATE_NOT_FOUND = new List<String>{ 'JUJ080-E004', '更新するレコードが存在しません。' }; // No.19
    // 【要確認】共通部品（checkOptimisticLock）の排他エラーと同じ文言にする
    @TestVisible
    private static final List<String> E_DETAIL_UPDATED = new List<String>{
        'JUJ080-E006',
        '他のユーザにより更新されています。再度表示してから操作してください。'
    }; // No.20
    @TestVisible
    private static final List<String> E_APPLICATION_NOT_FOUND = new List<String>{ 'WLP007-0008', '指定された応募情報は登録されていません。' }; // No.21
    @TestVisible
    private static final List<String> E_ASSIGNED = new List<String>{ 'WLP007-0006', 'すでに割当されているため削除できません。' }; // No.22
    // 全削除で応募を削除できない場合（1件の応募の応募明細が1回の上限を超える等。通常は発生しない）【要確認】ID・文言は暫定
    @TestVisible
    private static final List<String> E_DELETE_ALL_STUCK = new List<String>{
        'JUJ080-E008',
        '応募情報を削除できませんでした。システム管理者に連絡してください。'
    };
    // 【要確認】メッセージ ID・文言は暫定
    @TestVisible
    private static final List<String> E_ASSIGNED_REMOVED = new List<String>{
        'JUJ080-E007',
        '割当済みの従事可能日は削除できません。従事可能日を入力し直してください。'
    }; // No.17-3（2026/12/08 変更：割当済みの応募明細の削除を不可とする）
    // 希望従事日数の形式（画面でもチェック済み。サーバ側は防御用。2026/12/25）【要確認】ID は暫定
    @TestVisible
    private static final List<String> E_KIBOU_NISSU = new List<String>{
        'JUJ080-E009',
        '希望従事日数は3桁以内の1以上の半角数字で入力してください。'
    }; // No.10
    private static final String KIBOU_NISSU_PATTERN = '(?=.*[1-9])[0-9]{1,3}'; // 1以上・3桁以内の半角数字

    // 割当フラグ（仮割当）・確定フラグの ON の値
    @TestVisible
    private static final String FLAG_ON = '1';

    @TestVisible
    private static final String REQUIRED_ON = '1'; // 必須入力フラグの API 参照名（1＝必須、0＝省略可）
    @TestVisible
    private static final String OPTIONAL_ON = '1'; // 任意入力フラグの API 参照名（1＝許可、0＝禁止）

    // 共通部品の引数
    private static final String OBO_OBJECT_NAME = 'Juji_Jigyo_Oubo__c'; // 排他チェックの対象
    private static final Set<String> NO_CHECK_KEYS = new Set<String>(); // 一括割当実行中チェックの checkKeys（未使用）

    /**
     * 従事場所名・従事事業の取得（画面アクション No.2・No.18）
     * 戻り値：{ basyoName, jigyo: { jigyoName, shibuCode, shibuName, lastUketukeNo, inputControl } | null }
     */
    @AuraEnabled
    public static Map<String, Object> getJigyo(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        JigyoKey jigyoKey = toKey(jujiJigyoNo, jujiBasyoNo, jisiNendo);
        JigyoResult result = new JigyoResult();
        if (String.isNotBlank(jigyoKey.jujiBasyoNo)) {
            Juji_Basyo_Master__c basyo = selectBasyo(jigyoKey.jujiBasyoNo);
            result.basyoName = basyo == null ? null : basyo.JujM_Juji_Basyo_Name__c;
        }
        Juji_Jigyo__c jigyo = selectJigyo(jigyoKey, false);
        if (jigyo != null) {
            result.jigyo = toJigyoInfo(jigyo);
        }
        return toMap(result);
    }

    /**
     * 従事者の取得（画面アクション No.19）
     * 戻り値：従事者情報部（取得できない場合は null。エラーとしない）
     */
    @AuraEnabled
    public static Map<String, Object> getJujisha(String jujishaNo) {
        return toMap(findJujisha(jujishaNo));
    }

    /**
     * 応募の読込（画面アクション No.7・No.8・No.20、5.データ更新 (1)）
     * 応募情報表示：従事事業キー＋登録番号/相談員番号で取得する（applicationId は null）
     * 応募情報検索からの戻り：applicationId で取得する
     * 戻り値：{ jigyoKey, jujishaNo, jujisha, application }（応募がない場合は application = null → 追加モード）
     */
    @AuraEnabled
    public static Map<String, Object> loadApplication(
        Id applicationId,
        String jujiJigyoNo,
        String jujiBasyoNo,
        String jisiNendo,
        String jujishaNo
    ) {
        try {
            LoadApplicationResult result = applicationId != null
                ? loadApplicationById(applicationId)
                : loadApplicationByJujisha(toKey(jujiJigyoNo, jujiBasyoNo, jisiNendo), jujishaNo);
            return toMap(result);
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    // 応募情報表示
    private static LoadApplicationResult loadApplicationByJujisha(JigyoKey key, String jujishaNo) {
        // 従事事業の存在は画面でもチェック済み（サーバ側は防御用）
        Juji_Jigyo__c jigyo = selectJigyo(key, false);
        if (jigyo == null) {
            throw error(E_JIGYO_NOT_FOUND);
        }
        JujishaInfo jujisha = findJujisha(jujishaNo);
        if (jujisha == null) {
            throw error(E_JUJISHA_NOT_FOUND);
        }
        Juji_Jigyo_Oubo__c app = selectApplicationByJujisha(jigyo.Id, jujisha);
        LoadApplicationResult result = new LoadApplicationResult();
        result.jigyoKey = key;
        result.jujishaNo = jujishaNo;
        result.jujisha = jujisha;
        result.application = app == null ? null : toApplicationInfo(app);
        return result;
    }

    // 応募情報検索からの戻り（応募の従事事業キー・番号も返す）
    private static LoadApplicationResult loadApplicationById(Id applicationId) {
        Juji_Jigyo_Oubo__c app = selectApplicationById(applicationId);
        if (app == null) {
            throw error(E_APPLICATION_NOT_FOUND);
        }
        LoadApplicationResult result = new LoadApplicationResult();
        result.jigyoKey = toKey(
            app.Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c,
            app.Oubo_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c,
            app.Oubo_Juji_Jigyo__r.Juji_Jisi_Nendo__c
        );
        // 会員は共有で参照できない場合（他の支部の会員）に Oubo_Kaiin__r が取得できないため、Id から取得する（2026/12/22）
        result.jujishaNo = app.Oubo_Kaiin__c != null
            ? new MemberQuery().torokuNo(app.Oubo_Kaiin__c)
            : app.Oubo_Soudanin_Master__r?.SouM_Sodanin_No__c;
        result.jujisha = findJujisha(result.jujishaNo);
        result.application = toApplicationInfo(app);
        return result;
    }

    /**
     * 従事事業の状態チェック（4.入力チェック No.14・No.15・No.18）
     * 従事可能日入力（checkJisshibi = true）：実施日の有無・一括割当実行中
     *   追加モードの場合（jujishaNo を指定）は二重登録もチェックする（登録時にエラーとなるため、従事可能日を入力させない）
     * 登録の確認前（checkJisshibi = false、jujishaNo = null）：一括割当実行中（登録処理内でも再チェックする）
     */
    @AuraEnabled
    public static void checkJigyo(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo, Boolean checkJisshibi, String jujishaNo) {
        try {
            // 従事事業の存在は画面でもチェック済み（サーバ側は防御用）
            Juji_Jigyo__c jigyo = selectJigyo(toKey(jujiJigyoNo, jujiBasyoNo, jisiNendo), false);
            if (jigyo == null) {
                throw error(E_JIGYO_NOT_FOUND);
            }
            if (checkJisshibi == true && !hasJisshibi(jigyo.Id)) {
                throw error(E_NO_JISSHIBI);
            }
            checkBulkAssigning(jigyo.Id);
            // 二重登録：追加モードで、同じ事業に同じ従事者の応募がある場合はエラー（従事者の存在は画面でもチェック済み）
            if (String.isNotBlank(jujishaNo)) {
                JujishaInfo jujisha = findJujisha(jujishaNo);
                if (jujisha == null) {
                    throw error(E_JUJISHA_NOT_FOUND);
                }
                if (selectApplicationByJujisha(jigyo.Id, jujisha) != null) {
                    throw error(E_ALREADY_EXISTS);
                }
            }
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    /**
     * 登録（画面アクション No.12、5.データ更新 (2) 追加モード・(3) 変更モード）
     * 引数：SaveRequest の JSON 文字列（applicationId が null の場合は追加モード）
     * 戻り値：{ uketukeNo }（採番しなかった場合は null）
     */
    @AuraEnabled
    public static Map<String, Object> saveApplication(String requestJson) {
        try {
            SaveRequest request = (SaveRequest) JSON.deserialize(requestJson, SaveRequest.class);
            Boolean isAdd = request.applicationId == null;
            checkKibouNissu(request.form);

            // 従事事業をロックして取得する（受付番号の採番の重複を防ぐ）
            Juji_Jigyo__c jigyo = selectJigyo(request.jigyoKey, true);
            if (jigyo == null) {
                throw error(E_JIGYO_NOT_FOUND);
            }
            checkBulkAssigning(jigyo.Id);
            JujishaInfo jujisha = findJujisha(request.jujishaNo);
            if (jujisha == null) {
                throw error(E_JUJISHA_NOT_FOUND);
            }
            checkTaikai(jujisha, request.kanoubiDates);
            // 変更モードは応募をロックしてから取得する（応募明細の排他チェックから登録までの間に、明細が変更されないようにする）
            if (!isAdd) {
                lockApplication(jigyo.Id, jujisha);
            }
            Juji_Jigyo_Oubo__c existing = selectApplicationByJujisha(jigyo.Id, jujisha);
            if (isAdd && existing != null) {
                throw error(E_ALREADY_EXISTS);
            }
            if (!isAdd && existing == null) {
                throw error(E_UPDATE_NOT_FOUND);
            }
            if (!isAdd) {
                checkUpdated(existing.Id, request.systemModstamp);
                checkDetailsUpdated(existing.Oubo_Meisa_Juji_Jigyo_Oubo__r, request.meisaiVersion);
                checkAssignedNotRemoved(jigyo.Id, jujisha, existing.Oubo_Meisa_Juji_Jigyo_Oubo__r, request.kanoubiDates);
            }

            // 受付番号の採番：追加モード、または登録済みの受付番号が 0・未設定（マイページからの応募）の場合、最大値＋1
            Decimal uketukeNo = null;
            if (isAdd || existing.Oubo_Uketuke_No__c == null || existing.Oubo_Uketuke_No__c == 0) {
                uketukeNo = selectMaxUketukeNo(jigyo.Id) + 1;
            }

            Juji_Jigyo_Oubo__c rec;
            if (isAdd) {
                rec = new Juji_Jigyo_Oubo__c(Oubo_Juji_Jigyo__c = jigyo.Id);
                if (jujisha.jujishaType == TYPE_MEMBER) {
                    rec.Oubo_Kaiin__c = jujisha.recordId;
                } else {
                    rec.Oubo_Soudanin_Master__c = jujisha.recordId;
                }
            } else {
                // 変更モードでは従事事業・会員・相談員は更新しない
                rec = new Juji_Jigyo_Oubo__c(Id = existing.Id);
            }
            if (uketukeNo != null) {
                rec.Oubo_Uketuke_No__c = uketukeNo;
            }
            applyForm(rec, request.form);
            if (isAdd) {
                clearNotEditable(rec, getInputControl(jigyo));
                Database.insert(rec, AccessLevel.USER_MODE);
            } else {
                Database.update(rec, AccessLevel.USER_MODE);
            }

            // 従事事業応募明細：変更のあった時間帯のみ削除・登録する
            saveDetails(
                rec.Id,
                jigyo.Id,
                isAdd ? new List<Juji_Jigyo_Oubo_Meisai__c>() : existing.Oubo_Meisa_Juji_Jigyo_Oubo__r,
                request.kanoubiDates
            );

            // 採番した場合のみ返す（画面で最終受付番号に設定する）
            SaveResult result = new SaveResult();
            result.uketukeNo = uketukeNo;
            return toMap(result);
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    // 従事事業応募明細を画面の従事可能日に合わせる（5.データ更新 (3)④）
    // 時間帯（従事可能日・開始時間・終了時間）で照合し、画面で外した時間帯は削除、新たに選択した時間帯は登録する。
    // 変わらない時間帯はそのまま残す（同じ時間帯が重複して登録されている場合は1件のみ残す）
    private static void saveDetails(
        Id applicationId,
        Id jigyoId,
        List<Juji_Jigyo_Oubo_Meisai__c> currentList,
        List<KanoubiDate> kanoubiDates
    ) {
        Map<String, Juji_Jigyo_Oubo_Meisai__c> current = new Map<String, Juji_Jigyo_Oubo_Meisai__c>();
        List<Juji_Jigyo_Oubo_Meisai__c> deleteList = new List<Juji_Jigyo_Oubo_Meisai__c>();
        for (Juji_Jigyo_Oubo_Meisai__c detail : currentList) {
            String key = slotKey(detail.Oubo_Meisa_Juji_Kano_Nengapi__c, detail.Oubo_Meisai_Kaisi_Jikoku__c, detail.Oubo_Meisai_Syuryo_Jikoku__c);
            if (current.containsKey(key)) {
                deleteList.add(detail);
            } else {
                current.put(key, detail);
            }
        }

        Set<String> selectedKeys = new Set<String>();
        List<Juji_Jigyo_Oubo_Meisai__c> insertList = new List<Juji_Jigyo_Oubo_Meisai__c>();
        if (kanoubiDates != null) {
            for (KanoubiDate kanoubi : kanoubiDates) {
                // 時間帯が選択されていない日付は登録しない
                if (kanoubi.timeSlots == null) {
                    continue;
                }
                Date kanoubiDate = Date.valueOf(kanoubi.kanoubiDate);
                for (TimeSlot slot : kanoubi.timeSlots) {
                    Time startTime = toTime(slot.startTime);
                    Time endTime = toTime(slot.endTime);
                    String key = slotKey(kanoubiDate, startTime, endTime);
                    // 登録済みの時間帯、画面で重複している時間帯は登録しない
                    if (!selectedKeys.add(key) || current.containsKey(key)) {
                        continue;
                    }
                    insertList.add(
                        new Juji_Jigyo_Oubo_Meisai__c(
                            Oubo_Meisa_Juji_Jigyo_Oubo__c = applicationId,
                            Oubo_Meisa_Juji_Jigyo__c = jigyoId,
                            Oubo_Meisa_Juji_Kano_Nengapi__c = kanoubiDate,
                            Oubo_Meisai_Kaisi_Jikoku__c = startTime,
                            Oubo_Meisai_Syuryo_Jikoku__c = endTime
                        )
                    );
                }
            }
        }
        for (String key : current.keySet()) {
            if (!selectedKeys.contains(key)) {
                deleteList.add(current.get(key));
            }
        }

        if (!deleteList.isEmpty()) {
            Database.delete(deleteList, AccessLevel.USER_MODE);
        }
        if (!insertList.isEmpty()) {
            Database.insert(insertList, AccessLevel.USER_MODE);
        }
    }

    /**
     * 削除（画面アクション No.13、5.データ更新 (4)）
     * systemModstamp：応募読込時のシステム更新日時（排他チェック用）
     */
    @AuraEnabled
    public static void deleteApplication(
        String jujiJigyoNo,
        String jujiBasyoNo,
        String jisiNendo,
        String jujishaNo,
        Datetime systemModstamp
    ) {
        try {
            Juji_Jigyo__c jigyo = selectJigyo(toKey(jujiJigyoNo, jujiBasyoNo, jisiNendo), true);
            if (jigyo == null) {
                throw error(E_JIGYO_NOT_FOUND);
            }
            checkBulkAssigning(jigyo.Id);
            JujishaInfo jujisha = findJujisha(jujishaNo);
            if (jujisha == null) {
                throw error(E_JUJISHA_NOT_FOUND);
            }
            Juji_Jigyo_Oubo__c app = selectApplicationByJujisha(jigyo.Id, jujisha);
            if (app == null) {
                throw error(E_APPLICATION_NOT_FOUND);
            }
            checkUpdated(app.Id, systemModstamp);
            if (hasAssignment(jigyo.Id, new List<Juji_Jigyo_Oubo__c>{ app })) {
                throw error(E_ASSIGNED);
            }
            // 従事事業応募明細は応募と参照関係のため（主従は従事事業。2026/12/22）、先に削除する
            deleteDetails(new List<Juji_Jigyo_Oubo__c>{ app });
            Database.delete(new Juji_Jigyo_Oubo__c(Id = app.Id), AccessLevel.USER_MODE);
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    /**
     * 全削除の事前チェック（画面アクション No.14。確認ダイアログの前）
     * 従事事業の存在・一括割当実行中・割当の有無をチェックする（全削除の処理内でも再チェックする）
     */
    @AuraEnabled
    public static void checkDeleteAll(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        try {
            selectDeleteAllTargets(toKey(jujiJigyoNo, jujiBasyoNo, jisiNendo), false);
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    /**
     * 全削除（画面アクション No.14、5.データ更新 (5)）
     * 1件でも割当がある場合はエラーとし、1件も削除しない。応募が0件の場合もエラーとしない
     * 応募が多い場合（応募＋応募明細が1回の上限を超える場合）は、1回の呼出しで応募単位（応募とその応募明細）に一部を削除する。
     * 画面は戻り値が true の間、繰り返し呼び出す（呼出しごとに別のトランザクション。途中で中断した場合も応募単位で削除済み。2026/12/22）
     * 戻り値：削除していない応募が残っている場合は true
     */
    @AuraEnabled
    public static Boolean deleteAllApplications(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        try {
            // 事前チェック（checkDeleteAll）と同じチェックを、従事事業をロックして呼出しごとに行う（防御用）
            JigyoKey key = toKey(jujiJigyoNo, jujiBasyoNo, jisiNendo);
            List<Juji_Jigyo_Oubo__c> apps = selectDeleteAllTargets(key, true);
            if (apps.isEmpty()) {
                return false;
            }
            List<Juji_Jigyo_Oubo__c> targets = selectDeleteChunk(apps[0].Oubo_Juji_Jigyo__c);
            if (targets.isEmpty()) {
                // 1件の応募の応募明細が上限を超える等で削除できない場合（通常は発生しない。画面の繰り返しを止める）
                throw error(E_DELETE_ALL_STUCK);
            }
            // 従事事業応募明細は応募と参照関係のため（主従は従事事業。2026/12/22）、先に削除する
            deleteDetails(targets);
            Database.delete(targets, AccessLevel.USER_MODE);
            return targets.size() < apps.size();
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    // 全削除の1回の呼出しで削除する件数の上限（応募＋応募明細。DML 行数の上限 10,000 未満）。テストでは件数を変更する
    @TestVisible
    private static Integer deleteRowsPerCall = 9000;

    /**
     * 全削除の1回分の応募（応募とその応募明細の合計が上限以内。応募単位で、応募明細が一部だけの応募は含めない）
     * ① 応募明細を応募の順に上限件数まで取得し、応募ごとに件数を数えて、上限以内に収まる応募を選ぶ
     *    （上限件数ちょうど取得した場合、最後の応募は応募明細が残っている可能性があるため除く）
     * ② 残りの件数で、応募明細のない応募を選ぶ
     */
    private static List<Juji_Jigyo_Oubo__c> selectDeleteChunk(Id jigyoId) {
        Integer budget = deleteRowsPerCall;
        List<Juji_Jigyo_Oubo_Meisai__c> details = [
            SELECT Id, Oubo_Meisa_Juji_Jigyo_Oubo__c
            FROM Juji_Jigyo_Oubo_Meisai__c
            WHERE Oubo_Meisa_Juji_Jigyo__c = :jigyoId AND Oubo_Meisa_Juji_Jigyo_Oubo__c != null
            WITH USER_MODE
            ORDER BY Oubo_Meisa_Juji_Jigyo_Oubo__c, Id
            LIMIT :budget
        ];
        // 応募ごとの応募明細の件数（取得順）
        List<Id> appOrder = new List<Id>();
        Map<Id, Integer> detailCounts = new Map<Id, Integer>();
        for (Juji_Jigyo_Oubo_Meisai__c d : details) {
            Id appId = d.Oubo_Meisa_Juji_Jigyo_Oubo__c;
            if (!detailCounts.containsKey(appId)) {
                appOrder.add(appId);
                detailCounts.put(appId, 0);
            }
            detailCounts.put(appId, detailCounts.get(appId) + 1);
        }
        if (details.size() == budget && !appOrder.isEmpty()) {
            appOrder.remove(appOrder.size() - 1);
        }
        List<Juji_Jigyo_Oubo__c> targets = new List<Juji_Jigyo_Oubo__c>();
        Integer used = 0;
        for (Id appId : appOrder) {
            Integer rows = detailCounts.get(appId) + 1;
            if (used + rows > budget) {
                break;
            }
            targets.add(new Juji_Jigyo_Oubo__c(Id = appId));
            used += rows;
        }
        Integer rest = budget - used;
        if (rest > 0) {
            targets.addAll([
                SELECT Id
                FROM Juji_Jigyo_Oubo__c
                WHERE Oubo_Juji_Jigyo__c = :jigyoId
                AND Id NOT IN (
                    SELECT Oubo_Meisa_Juji_Jigyo_Oubo__c FROM Juji_Jigyo_Oubo_Meisai__c
                    WHERE Oubo_Meisa_Juji_Jigyo__c = :jigyoId AND Oubo_Meisa_Juji_Jigyo_Oubo__c != null
                )
                WITH USER_MODE
                LIMIT :rest
            ]);
        }
        return targets;
    }

    // 応募の従事事業応募明細を削除する（応募と明細は参照関係のため、応募の削除では連動削除されない）
    private static void deleteDetails(List<Juji_Jigyo_Oubo__c> apps) {
        List<Juji_Jigyo_Oubo_Meisai__c> details = [
            SELECT Id
            FROM Juji_Jigyo_Oubo_Meisai__c
            WHERE Oubo_Meisa_Juji_Jigyo_Oubo__c IN :apps
            WITH USER_MODE
        ];
        if (!details.isEmpty()) {
            Database.delete(details, AccessLevel.USER_MODE);
        }
    }

    // 全削除の対象の応募を取得する（従事事業の存在・一括割当実行中・割当の有無をチェック）
    private static List<Juji_Jigyo_Oubo__c> selectDeleteAllTargets(JigyoKey key, Boolean forUpdate) {
        Juji_Jigyo__c jigyo = selectJigyo(key, forUpdate);
        if (jigyo == null) {
            throw error(E_JIGYO_NOT_FOUND);
        }
        checkBulkAssigning(jigyo.Id);
        List<Juji_Jigyo_Oubo__c> apps = [
            SELECT Id, Oubo_Juji_Jigyo__c, Oubo_Kaiin__c, Oubo_Soudanin_Master__c
            FROM Juji_Jigyo_Oubo__c
            WHERE Oubo_Juji_Jigyo__c = :jigyo.Id
            WITH USER_MODE
        ];
        if (!apps.isEmpty() && hasAssignment(jigyo.Id, apps)) {
            throw error(E_ASSIGNED);
        }
        return apps;
    }

    // ==================== Selector ====================
    private static Juji_Basyo_Master__c selectBasyo(String basyoNo) {
        List<Juji_Basyo_Master__c> recs = [
            SELECT Id, JujM_Juji_Basyo_Name__c
            FROM Juji_Basyo_Master__c
            WHERE JujM_Juji_Basyo_No__c = :basyoNo
            WITH USER_MODE
            LIMIT 1
        ];
        return recs.isEmpty() ? null : recs[0];
    }

    // 従事事業キーが揃っていない場合は null。forUpdate＝true の場合はロックする
    private static Juji_Jigyo__c selectJigyo(JigyoKey key, Boolean forUpdate) {
        if (key == null || !key.isComplete()) {
            return null;
        }
        String soql =
            'SELECT Id, Juji_Juji_Jigyo_Name__c, Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c, Juji_Jimusyo_Hojin__r.Jims_Sibu_Name__c,' +
            ' Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c, Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c,' +
            ' Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c, Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c,' +
            ' Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c, Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c,' +
            ' Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c, Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c, ' +
            String.join(SKILL_TARGET_FIELDS.values(), ', ') +
            ' FROM Juji_Jigyo__c' +
            ' WHERE Juji_Juji_Jigyo_No__c = :jigyoNo' +
            ' AND Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c = :basyoNo' +
            ' AND Juji_Jisi_Nendo__c = :nendo' +
            ' LIMIT 1' +
            (forUpdate ? ' FOR UPDATE' : '');
        Map<String, Object> binds = new Map<String, Object>{
            'jigyoNo' => key.jujiJigyoNo,
            'basyoNo' => key.jujiBasyoNo,
            'nendo' => key.jisiNendo
        };
        List<Juji_Jigyo__c> recs = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
        return recs.isEmpty() ? null : recs[0];
    }

    // 受付番号の最大値（応募がない場合は 0）
    private static Decimal selectMaxUketukeNo(Id jigyoId) {
        List<AggregateResult> results = [
            SELECT MAX(Oubo_Uketuke_No__c) maxNo
            FROM Juji_Jigyo_Oubo__c
            WHERE Oubo_Juji_Jigyo__c = :jigyoId
            WITH USER_MODE
        ];
        Decimal maxNo = (Decimal) results[0].get('maxNo');
        return maxNo == null ? 0 : maxNo;
    }

    // ログインユーザの所属税理士会（共通部品 Juj_CommonController.getLoginUserInfo().kaiId。内部ユーザ等は null）
    // 1トランザクション内で1回だけ取得する
    @TestVisible
    private static String kaiIdForTest; // テスト用（外部ユーザを作成せずに所属税理士会を指定する）
    private static Boolean kaiIdLoaded = false;
    private static String loginKaiId;

    private static String loginUserKaiId() {
        if (Test.isRunningTest() && kaiIdForTest != null) {
            return kaiIdForTest;
        }
        if (!kaiIdLoaded) {
            loginKaiId = Juj_CommonController.getLoginUserInfo().kaiId;
            kaiIdLoaded = true;
        }
        return loginKaiId;
    }

    /**
     * 会員の検索（without sharing。2026/12/14）
     * ・会員は共有で支部ごとに参照が限られるため、支部をまたいで応募できるよう共有を無視して検索し、
     *   ログインユーザの所属税理士会の会員に限る（所属事務所・法人の所属税理士会。47 5章 ⑤）
     * ・所属税理士会がないユーザ（内部ユーザ等）は会で絞れないため、USER_MODE（共有に従う）で検索する
     */
    private without sharing class MemberQuery {
        Contact find(String jujishaNo, String kaiId) {
            Map<String, Object> binds = new Map<String, Object>{ 'jujishaNo' => jujishaNo };
            String soql = 'SELECT Id, Kaii_Toroku_No__c, Name, Kaii_Kaiin_Name_Furigana_Sei__c, Kaii_Kaiin_Name_Furigana_Mei__c,'
                + ' Kaii_Sibu__r.Jims_Sibu_Code__c, Kaii_Sibu__r.Jims_Sibu_Name__c,'
                + ' Kaii_Jimusyo_Syozaiti__c, Kaii_Jimusyo_Tel_No__c, Kaii_Jimusyo_Fax_No__c, Kaii_Taikai_Nengapi__c'
                + ' FROM Contact'
                + ' WHERE Kaii_Toroku_No__c = :jujishaNo'
                + ' AND Kaii_Ronri_Sakujyo_Flag__c = false'; // 論理削除された会員は除く（CSV 登録と同じ。2026/12/25）
            AccessLevel mode = AccessLevel.USER_MODE;
            if (kaiId != null) {
                soql += ' AND Account.Jims_Shozoku_Zerisikai__c = :kaiId';
                binds.put('kaiId', kaiId);
                mode = AccessLevel.SYSTEM_MODE;
            }
            soql += ' LIMIT 1';
            List<Contact> recs = Database.queryWithBinds(soql, binds, mode);
            return recs.isEmpty() ? null : recs[0];
        }

        // 応募の会員の登録番号（ユーザモードで取得できた応募の会員に限って使う）
        String torokuNo(Id memberId) {
            List<Contact> recs = Database.queryWithBinds(
                'SELECT Kaii_Toroku_No__c FROM Contact WHERE Id = :memberId LIMIT 1',
                new Map<String, Object>{ 'memberId' => memberId },
                AccessLevel.SYSTEM_MODE
            );
            return recs.isEmpty() ? null : recs[0].Kaii_Toroku_No__c;
        }
    }

    // 会員 → 相談員の順に取得する（取得できない場合は null）
    private static JujishaInfo findJujisha(String jujishaNo) {
        if (String.isBlank(jujishaNo)) {
            return null;
        }
        // 会員：支部コード・支部名は支部（参照）Kaii_Sibu__c の事務所・法人から、事務所住所・電話番号・FAX番号は会員から取得する
        // （AccountId は会員の事務所・法人であり、支部ではない）
        Contact m = new MemberQuery().find(jujishaNo, loginUserKaiId());
        if (m != null) {
            JujishaInfo info = new JujishaInfo();
            info.jujishaType = TYPE_MEMBER;
            info.recordId = m.Id;
            info.jujishaNo = m.Kaii_Toroku_No__c;
            info.name = m.Name;
            info.furigana = joinName(m.Kaii_Kaiin_Name_Furigana_Sei__c, m.Kaii_Kaiin_Name_Furigana_Mei__c);
            info.shibuCode = m.Kaii_Sibu__r?.Jims_Sibu_Code__c;
            info.shibuName = m.Kaii_Sibu__r?.Jims_Sibu_Name__c;
            info.address = m.Kaii_Jimusyo_Syozaiti__c;
            info.tel = m.Kaii_Jimusyo_Tel_No__c;
            info.fax = m.Kaii_Jimusyo_Fax_No__c;
            info.taikaiDate = m.Kaii_Taikai_Nengapi__c;
            return info;
        }
        // 相談員：支部コード・支部名は空白
        List<Soudanin_Master__c> sodanins = [
            SELECT Id, SouM_Sodanin_No__c, SouM_Sodanin_Name__c, SouM_Sodanin_Name_Furigana__c,
                SouM_Jimusyo_Jusyo__c, SouM_Jimusyo_Tel_No__c, SouM_Jimusyo_Fax_No__c, SouM_Tainin_Nengapi__c
            FROM Soudanin_Master__c
            WHERE SouM_Sodanin_No__c = :jujishaNo
            WITH USER_MODE
            LIMIT 1
        ];
        if (!sodanins.isEmpty()) {
            Soudanin_Master__c s = sodanins[0];
            JujishaInfo info = new JujishaInfo();
            info.jujishaType = TYPE_SODANIN;
            info.recordId = s.Id;
            info.jujishaNo = s.SouM_Sodanin_No__c;
            info.name = s.SouM_Sodanin_Name__c;
            info.furigana = s.SouM_Sodanin_Name_Furigana__c;
            info.address = s.SouM_Jimusyo_Jusyo__c;
            info.tel = s.SouM_Jimusyo_Tel_No__c;
            info.fax = s.SouM_Jimusyo_Fax_No__c;
            info.taikaiDate = s.SouM_Tainin_Nengapi__c;
            return info;
        }
        return null;
    }

    private static Juji_Jigyo_Oubo__c selectApplicationById(Id applicationId) {
        if (applicationId == null) {
            return null;
        }
        List<Juji_Jigyo_Oubo__c> recs = Database.queryWithBinds(
            applicationSoql('Id = :applicationId'),
            new Map<String, Object>{ 'applicationId' => applicationId },
            AccessLevel.USER_MODE
        );
        return recs.isEmpty() ? null : recs[0];
    }

    private static Juji_Jigyo_Oubo__c selectApplicationByJujisha(Id jigyoId, JujishaInfo jujisha) {
        List<Juji_Jigyo_Oubo__c> recs = Database.queryWithBinds(
            applicationSoql(JUJISHA_CONDITION),
            jujishaBinds(jigyoId, jujisha),
            AccessLevel.USER_MODE
        );
        return recs.isEmpty() ? null : recs[0];
    }

    // 応募をロックする（応募明細を変更する処理も応募をロックするため、ロック中は他のユーザが明細を変更できない）
    // ※ FOR UPDATE はサブクエリ・ORDER BY と併用できないため、応募の取得とは別に行う
    private static void lockApplication(Id jigyoId, JujishaInfo jujisha) {
        Database.queryWithBinds(
            'SELECT Id FROM Juji_Jigyo_Oubo__c WHERE ' + JUJISHA_CONDITION + ' FOR UPDATE',
            jujishaBinds(jigyoId, jujisha),
            AccessLevel.USER_MODE
        );
    }

    // 従事事業・従事者が一致する応募の条件
    // 応募は会員・相談員のどちらか一方のみ設定されるため、もう一方は null で検索する
    private static final String JUJISHA_CONDITION =
        'Oubo_Juji_Jigyo__c = :jigyoId AND Oubo_Kaiin__c = :memberId AND Oubo_Soudanin_Master__c = :sodaninId';

    private static Map<String, Object> jujishaBinds(Id jigyoId, JujishaInfo jujisha) {
        return new Map<String, Object>{
            'jigyoId' => jigyoId,
            'memberId' => jujisha.jujishaType == TYPE_MEMBER ? jujisha.recordId : null,
            'sodaninId' => jujisha.jujishaType == TYPE_SODANIN ? jujisha.recordId : null
        };
    }

    // 従事事業応募と応募明細（従事可能日・開始時間の昇順）を取得する SOQL
    private static String applicationSoql(String whereClause) {
        List<String> fields = new List<String>{
            'Id',
            'Oubo_Uketuke_No__c',
            'SystemModstamp',
            'Oubo_Kaiin__c',
            'Oubo_Kaiin__r.Kaii_Toroku_No__c',
            'Oubo_Soudanin_Master__c',
            'Oubo_Soudanin_Master__r.SouM_Sodanin_No__c',
            'Oubo_Juji_Jigyo__r.Juji_Juji_Jigyo_No__c',
            'Oubo_Juji_Jigyo__r.Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c',
            'Oubo_Juji_Jigyo__r.Juji_Jisi_Nendo__c',
            'Oubo_Renrakusaki_Kotei_No__c',
            'Oubo_Renrakusaki_Tel_No__c',
            'Oubo_Renrakusaki_Fax_No__c',
            'Oubo_Renrakusaki_Mail__c',
            'Oubo_Biko__c',
            'Oubo_Kibo_Juji_Nisu__c',
            'Oubo_Juji_Keiken__c',
            'Oubo_Skill_Toki_Jiko__c',
            'Oubo_Tyosyo_Ronbun__c',
            'Oubo_Sodan_Kamoku__c'
        };
        fields.addAll(WEEKDAY_FIELDS.values());
        fields.addAll(SKILL_FIELDS);
        return 'SELECT ' + String.join(fields, ', ') +
            ', (SELECT Id, Oubo_Meisa_Juji_Kano_Nengapi__c, Oubo_Meisai_Kaisi_Jikoku__c, Oubo_Meisai_Syuryo_Jikoku__c, SystemModstamp' +
            ' FROM Oubo_Meisa_Juji_Jigyo_Oubo__r ORDER BY Oubo_Meisa_Juji_Kano_Nengapi__c, Oubo_Meisai_Kaisi_Jikoku__c)' +
            ' FROM Juji_Jigyo_Oubo__c' +
            ' WHERE ' + whereClause +
            ' LIMIT 1';
    }

    // ==================== 変換 ====================
    private static JigyoKey toKey(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        JigyoKey key = new JigyoKey();
        key.jujiJigyoNo = jujiJigyoNo;
        key.jujiBasyoNo = jujiBasyoNo;
        key.jisiNendo = jisiNendo;
        return key;
    }

    // 姓・名を半角スペースで連結する（いずれかが空の場合は空でない方のみ）
    @TestVisible
    private static String joinName(String sei, String mei) {
        List<String> parts = new List<String>();
        if (String.isNotBlank(sei)) {
            parts.add(sei);
        }
        if (String.isNotBlank(mei)) {
            parts.add(mei);
        }
        return String.join(parts, ' ');
    }

    // 内部クラス → Map（JSON 経由のため transient の項目は含まれない）
    @TestVisible
    private static Map<String, Object> toMap(Object dto) {
        if (dto == null) {
            return null;
        }
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(dto));
    }

    // 'HH:mm' → 時間型
    @TestVisible
    private static Time toTime(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        List<String> parts = value.split(':');
        return Time.newInstance(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]), 0, 0);
    }

    // 時間型 → 'HH:mm'（タイムゾーンの影響を受けないよう時・分から組み立てる）
    @TestVisible
    private static String toTimeText(Time value) {
        if (value == null) {
            return null;
        }
        return String.valueOf(value.hour()).leftPad(2, '0') + ':' + String.valueOf(value.minute()).leftPad(2, '0');
    }

    // 応募明細の照合キー（従事可能日＋開始時間＋終了時間。時間は時・分で比較する）
    private static String slotKey(Date kanoubiDate, Time startTime, Time endTime) {
        return String.valueOf(kanoubiDate) + ' ' + toTimeText(startTime) + '-' + toTimeText(endTime);
    }

    // 応募明細の版（件数＋システム更新日時の最大値）。読込後に他のユーザが明細を追加・削除・更新すると変わる
    @TestVisible
    private static String meisaiVersion(List<Juji_Jigyo_Oubo_Meisai__c> details) {
        Long latest = 0;
        for (Juji_Jigyo_Oubo_Meisai__c detail : details) {
            latest = Math.max(latest, detail.SystemModstamp.getTime());
        }
        return details.size() + '_' + latest;
    }

    private static JigyoInfo toJigyoInfo(Juji_Jigyo__c jigyo) {
        JigyoInfo info = new JigyoInfo();
        info.jigyoName = jigyo.Juji_Juji_Jigyo_Name__c;
        info.shibuCode = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c;
        info.shibuName = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Name__c;
        // 最終受付番号：最大値が 0 または応募なしの場合は空白
        Decimal maxNo = selectMaxUketukeNo(jigyo.Id);
        info.lastUketukeNo = maxNo == 0 ? null : maxNo;
        info.inputControl = getInputControl(jigyo);
        return info;
    }

    private static ApplicationInfo toApplicationInfo(Juji_Jigyo_Oubo__c app) {
        ApplicationForm form = new ApplicationForm();
        form.telFixed = app.Oubo_Renrakusaki_Kotei_No__c;
        form.telMobile = app.Oubo_Renrakusaki_Tel_No__c;
        form.fax = app.Oubo_Renrakusaki_Fax_No__c;
        form.mail = app.Oubo_Renrakusaki_Mail__c;
        form.biko = app.Oubo_Biko__c;
        // 全日程従事可能は専用項目がないため、読込時は OFF とする【要確認 QA-17④】
        form.allDays = false;
        form.weekdays = new List<String>();
        for (String day : WEEKDAYS) {
            if (app.get(WEEKDAY_FIELDS.get(day)) == WEEKDAY_KA) {
                form.weekdays.add(day);
            }
        }
        // 画面の形式チェック（半角数字のみ）に合うよう、小数点を付けずに返す
        form.kibouNissu = app.Oubo_Kibo_Juji_Nisu__c == null ? null : String.valueOf(app.Oubo_Kibo_Juji_Nisu__c.intValue());
        form.keiken = app.Oubo_Juji_Keiken__c;
        form.skills = new List<SkillValue>();
        for (String field : SKILL_FIELDS) {
            String value = (String) app.get(field);
            if (String.isNotBlank(value)) {
                SkillValue skill = new SkillValue();
                skill.field = field;
                skill.value = value;
                form.skills.add(skill);
            }
        }
        form.skillNote = app.Oubo_Skill_Toki_Jiko__c;
        form.chosho = app.Oubo_Tyosyo_Ronbun__c;
        form.sodanKamoku = app.Oubo_Sodan_Kamoku__c;

        ApplicationInfo info = new ApplicationInfo();
        info.applicationId = app.Id;
        info.uketukeNo = app.Oubo_Uketuke_No__c;
        info.systemModstamp = app.SystemModstamp; // 排他チェック用
        info.meisaiVersion = meisaiVersion(app.Oubo_Meisa_Juji_Jigyo_Oubo__r); // 応募明細の排他チェック用
        info.form = form;
        // 応募明細（1件＝1時間帯）を従事可能日ごとにまとめる
        info.kanoubiDates = new List<KanoubiDate>();
        Map<String, KanoubiDate> byDate = new Map<String, KanoubiDate>();
        for (Juji_Jigyo_Oubo_Meisai__c detail : app.Oubo_Meisa_Juji_Jigyo_Oubo__r) {
            String dateText = String.valueOf(detail.Oubo_Meisa_Juji_Kano_Nengapi__c);
            KanoubiDate kanoubi = byDate.get(dateText);
            if (kanoubi == null) {
                kanoubi = new KanoubiDate();
                kanoubi.kanoubiDate = dateText;
                kanoubi.timeSlots = new List<TimeSlot>();
                byDate.put(dateText, kanoubi);
                info.kanoubiDates.add(kanoubi);
            }
            TimeSlot slot = new TimeSlot();
            slot.startTime = toTimeText(detail.Oubo_Meisai_Kaisi_Jikoku__c);
            slot.endTime = toTimeText(detail.Oubo_Meisai_Syuryo_Jikoku__c);
            kanoubi.timeSlots.add(slot);
        }
        return info;
    }

    // 画面の入力値を従事事業応募に設定する
    private static void applyForm(Juji_Jigyo_Oubo__c rec, ApplicationForm form) {
        if (form == null) {
            form = new ApplicationForm();
        }
        rec.Oubo_Renrakusaki_Kotei_No__c = form.telFixed;
        rec.Oubo_Renrakusaki_Tel_No__c = form.telMobile;
        rec.Oubo_Renrakusaki_Fax_No__c = form.fax;
        rec.Oubo_Renrakusaki_Mail__c = form.mail;
        rec.Oubo_Biko__c = form.biko;
        // 従事可能曜日：選択＝「可」、未選択＝「不可」。全日程従事可能が ON の場合はすべて「可」
        // ※ Apex は大文字・小文字を区別しないため、定数 WEEKDAYS と同名（weekdays）の変数は使わないこと
        Set<String> selectedDays = form.weekdays == null ? new Set<String>() : new Set<String>(form.weekdays);
        for (String day : WEEKDAYS) {
            Boolean isKa = form.allDays == true || selectedDays.contains(day);
            rec.put(WEEKDAY_FIELDS.get(day), isKa ? WEEKDAY_KA : WEEKDAY_FUKA);
        }
        rec.Oubo_Kibo_Juji_Nisu__c = String.isBlank(form.kibouNissu) ? null : Decimal.valueOf(form.kibouNissu);
        rec.Oubo_Juji_Keiken__c = form.keiken;
        // スキル：SKILL_FIELDS の項目のみ設定し、未選択の科目は空とする
        Map<String, String> skillValues = new Map<String, String>();
        if (form.skills != null) {
            for (SkillValue skill : form.skills) {
                skillValues.put(skill.field, skill.value);
            }
        }
        for (String field : SKILL_FIELDS) {
            String value = skillValues.get(field);
            rec.put(field, String.isBlank(value) ? null : value);
        }
        rec.Oubo_Skill_Toki_Jiko__c = form.skillNote;
        rec.Oubo_Tyosyo_Ronbun__c = form.chosho;
        rec.Oubo_Sodan_Kamoku__c = form.sodanKamoku;
    }

    // 希望従事日数の形式チェック（4.入力チェック No.10）。未入力は対象外（必須チェックは画面で行う）
    private static void checkKibouNissu(ApplicationForm form) {
        if (form == null || String.isBlank(form.kibouNissu)) {
            return;
        }
        if (!Pattern.matches(KIBOU_NISSU_PATTERN, form.kibouNissu)) {
            throw error(E_KIBOU_NISSU);
        }
    }

    // 追加モードの登録時、事業の設定で入力不可の項目は空（従事可能曜日は「不可」）とする（2026/12/25）
    // 応募を表示した後に番号を変更して追加モードになった場合、入力内容は保持されるため、
    // 入力不可の項目に前の従事者の値が残っていても登録しないようにする（変更モードでは登録済みの値を変えないため行わない）
    private static void clearNotEditable(Juji_Jigyo_Oubo__c rec, InputControl ctrl) {
        if (ctrl.requiredKanoubi) {
            for (String day : WEEKDAYS) {
                rec.put(WEEKDAY_FIELDS.get(day), WEEKDAY_FUKA);
            }
        }
        Boolean isSkillEditable = ctrl.requiredSkill || ctrl.optionalSkill;
        for (String field : SKILL_FIELDS) {
            if (!isSkillEditable || !ctrl.skillTargets.contains(field)) {
                rec.put(field, null);
            }
        }
        if (!ctrl.optionalSkillNote) {
            rec.Oubo_Skill_Toki_Jiko__c = null;
        }
        if (!ctrl.optionalChosho) {
            rec.Oubo_Tyosyo_Ronbun__c = null;
        }
        if (!ctrl.optionalSodanKamoku) {
            rec.Oubo_Sodan_Kamoku__c = null;
        }
    }

    // 事業の必須入力フラグ・任意入力フラグ → 画面の入力制御
    // 未設定の場合は、必須入力フラグは「省略可」、任意入力フラグは「禁止」として扱う（CSV 登録と同じ）
    private static InputControl getInputControl(Juji_Jigyo__c jigyo) {
        InputControl ctrl = new InputControl();
        ctrl.requiredWeekday = jigyo.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Yobi__c == REQUIRED_ON;
        ctrl.requiredKanoubi = jigyo.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kano_Hi__c == REQUIRED_ON;
        ctrl.requiredKibouNissu = jigyo.Juji_Ouboji_Hisu_Nyuryoku_Flag_Kibo_Nisu__c == REQUIRED_ON;
        ctrl.requiredSkill = jigyo.Juji_Ouboji_Hisu_Nyuryoku_Flag_5Dankai__c == REQUIRED_ON;
        ctrl.optionalSkill = jigyo.Juji_Ouboji_Nini_Nyuryoku_Flag_5Dankai__c == OPTIONAL_ON;
        ctrl.optionalSkillNote = jigyo.Juji_Ouboji_Nini_Nyuryoku_Flag_Skill_Tok__c == OPTIONAL_ON;
        ctrl.optionalChosho = jigyo.Juji_Ouboji_Nini_Nyuryoku_Flag_Tyosyo__c == OPTIONAL_ON;
        ctrl.optionalSodanKamoku = jigyo.Juji_Ouboji_Nini_Nyuryoku_Flag_Sodan__c == OPTIONAL_ON;
        // スキルの対象税目：対象税目フラグが ON の科目（応募の項目名。画面の表示順）
        ctrl.skillTargets = new List<String>();
        for (String field : SKILL_FIELDS) {
            if (jigyo.get(SKILL_TARGET_FIELDS.get(field)) == true) {
                ctrl.skillTargets.add(field);
            }
        }
        return ctrl;
    }

    // 実施日（従事事業明細）が1件以上あるか
    private static Boolean hasJisshibi(Id jigyoId) {
        return [SELECT COUNT() FROM Juji_Jigyo_Meisai__c WHERE Juji_Meisai_Juji_Jigyo__c = :jigyoId WITH USER_MODE] > 0;
    }

    // ==================== 共通部品のチェック ====================
    // 一括割当実行中の場合はエラー
    // 退会チェック：時間帯を選択した従事可能日に、退会日（相談員は退任日）より後の日付があればエラー（同日は可、退会日が空ならチェックしない）
    // メッセージには退会日（相談員は退任日）を表示する（取り消す日付が分かるように）
    @TestVisible
    private static void checkTaikai(JujishaInfo jujisha, List<KanoubiDate> kanoubiDates) {
        if (jujisha.taikaiDate == null || kanoubiDates == null) {
            return;
        }
        for (KanoubiDate kanoubi : kanoubiDates) {
            if (kanoubi.timeSlots == null || kanoubi.timeSlots.isEmpty() || String.isBlank(kanoubi.kanoubiDate)) {
                continue;
            }
            if (Date.valueOf(kanoubi.kanoubiDate) > jujisha.taikaiDate) {
                JujiOboException e = error(E_TAIKAI);
                e.setMessage(String.format(E_TAIKAI[1], new List<Object>{
                    jujisha.jujishaType == TYPE_MEMBER ? '退会日' : '退任日',
                    toSlashDate(jujisha.taikaiDate)
                }));
                throw e;
            }
        }
    }

    // 日付 → 'yyyy/MM/dd'
    private static String toSlashDate(Date d) {
        return String.valueOf(d.year()) + '/' + String.valueOf(d.month()).leftPad(2, '0') + '/' + String.valueOf(d.day()).leftPad(2, '0');
    }

    // 割当チェック（変更モード）：登録済みの応募明細のうち、画面で外した（削除する）時間帯に本人の割当（仮割当を含む）がある場合はエラー
    // ※ 割当は応募明細を参照するため、割当済みの応募明細は削除できない。JUJ081 では本人割当済の時間帯を変更不可とするが、
    //    JUJ081 の表示後に割当が追加された場合等に発生する。応募明細にない割当の時間帯は補完しない（2026/12/08 変更）
    @TestVisible
    private static void checkAssignedNotRemoved(
        Id jigyoId,
        JujishaInfo jujisha,
        List<Juji_Jigyo_Oubo_Meisai__c> currentList,
        List<KanoubiDate> kanoubiDates
    ) {
        Set<String> selected = new Set<String>();
        if (kanoubiDates != null) {
            for (KanoubiDate kanoubi : kanoubiDates) {
                if (kanoubi.timeSlots == null || String.isBlank(kanoubi.kanoubiDate)) {
                    continue;
                }
                for (TimeSlot slot : kanoubi.timeSlots) {
                    selected.add(slotKey(Date.valueOf(kanoubi.kanoubiDate), toTime(slot.startTime), toTime(slot.endTime)));
                }
            }
        }
        Set<String> removed = new Set<String>();
        for (Juji_Jigyo_Oubo_Meisai__c meisai : currentList == null ? new List<Juji_Jigyo_Oubo_Meisai__c>() : currentList) {
            String key = slotKey(meisai.Oubo_Meisa_Juji_Kano_Nengapi__c, meisai.Oubo_Meisai_Kaisi_Jikoku__c, meisai.Oubo_Meisai_Syuryo_Jikoku__c);
            if (!selected.contains(key)) {
                removed.add(key);
            }
        }
        if (removed.isEmpty()) {
            return;
        }
        Id memberId = jujisha.jujishaType == TYPE_MEMBER ? jujisha.recordId : null;
        Id sodaninId = jujisha.jujishaType == TYPE_MEMBER ? null : jujisha.recordId;
        for (Juji_Jigyo_Wariate__c wariate : [
            SELECT Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c
            FROM Juji_Jigyo_Wariate__c
            WHERE Wari_Juji_Jigyo__c = :jigyoId
            AND Wari_Kaiin__c = :memberId
            AND Wari_Soudanin_Master__c = :sodaninId
            AND (Wari_Wriate_Flag__c = :FLAG_ON OR Wari_Kakutei_Flag__c = :FLAG_ON)
            WITH USER_MODE
        ]) {
            if (removed.contains(slotKey(wariate.Wari_Juji_Nengapi__c, wariate.Wari_Kaisi_Jikoku__c, wariate.Wari_Syuryo_Jikoku__c))) {
                throw error(E_ASSIGNED_REMOVED);
            }
        }
    }

    private static void checkBulkAssigning(Id jigyoId) {
        Juj_CommonController.checkIkkatsuExecution(jigyoId, NO_CHECK_KEYS);
    }

    // 応募読込時から他のユーザにより更新されている場合はエラー
    // ※ 削除済みは検出されないため、呼出し前に応募の存在を確認すること
    private static void checkUpdated(Id applicationId, Datetime systemModstamp) {
        Juj_CommonController.checkOptimisticLock(new Map<Id, Datetime>{ applicationId => systemModstamp }, OBO_OBJECT_NAME);
    }

    // 応募読込時から他のユーザにより応募明細が追加・削除・更新されている場合はエラー（4.入力チェック No.20）
    // ※ 共通部品の排他チェックは明細の追加・削除を検出できないため、明細の版（件数＋最新のシステム更新日時）で判定する
    private static void checkDetailsUpdated(List<Juji_Jigyo_Oubo_Meisai__c> details, String clientVersion) {
        if (!meisaiVersion(details).equals(String.valueOf(clientVersion))) {
            throw error(E_DETAIL_UPDATED);
        }
    }

    // 応募の従事者に、同じ事業の割当（仮割当を含む）があるか
    // ※ 割当は応募を参照しないため、会員・相談員で照合する
    private static Boolean hasAssignment(Id jigyoId, List<Juji_Jigyo_Oubo__c> apps) {
        Set<Id> memberIds = new Set<Id>();
        Set<Id> sodaninIds = new Set<Id>();
        for (Juji_Jigyo_Oubo__c app : apps) {
            if (app.Oubo_Kaiin__c != null) {
                memberIds.add(app.Oubo_Kaiin__c);
            }
            if (app.Oubo_Soudanin_Master__c != null) {
                sodaninIds.add(app.Oubo_Soudanin_Master__c);
            }
        }
        if (memberIds.isEmpty() && sodaninIds.isEmpty()) {
            return false;
        }
        return [
            SELECT COUNT()
            FROM Juji_Jigyo_Wariate__c
            WHERE Wari_Juji_Jigyo__c = :jigyoId
            AND (Wari_Wriate_Flag__c = :FLAG_ON OR Wari_Kakutei_Flag__c = :FLAG_ON)
            AND (Wari_Kaiin__c IN :memberIds OR Wari_Soudanin_Master__c IN :sodaninIds)
            WITH USER_MODE
        ] > 0;
    }

    // ==================== 例外 ====================
    public class JujiOboException extends Exception {
        public String messageId;
    }

    private static JujiOboException error(List<String> msg) {
        JujiOboException e = new JujiOboException(msg[1]);
        e.messageId = msg[0];
        return e;
    }

    // setMessage しないと画面に文言が渡らない
    private static AuraHandledException toAuraException(JujiOboException e) {
        AuraHandledException ae = new AuraHandledException(e.getMessage());
        ae.setMessage(e.getMessage());
        return ae;
    }

    // ==================== DTO ====================
    public class JigyoKey {
        public String jujiJigyoNo;
        public String jujiBasyoNo;
        public String jisiNendo;

        public Boolean isComplete() {
            return String.isNotBlank(jujiJigyoNo) && String.isNotBlank(jujiBasyoNo) && String.isNotBlank(jisiNendo);
        }
    }

    public class JigyoResult {
        public String basyoName;
        public JigyoInfo jigyo;
    }

    public class JigyoInfo {
        public String jigyoName;
        public String shibuCode;
        public String shibuName;
        public Decimal lastUketukeNo;
        public InputControl inputControl;
    }

    public class InputControl {
        public Boolean requiredWeekday;
        public Boolean requiredKanoubi;
        public Boolean requiredKibouNissu;
        public Boolean requiredSkill;
        public Boolean optionalSkill;
        public Boolean optionalSkillNote;
        public Boolean optionalChosho;
        public Boolean optionalSodanKamoku;
        // スキルの対象税目（応募の項目名）。対象外の科目は入力不可
        public List<String> skillTargets;
    }

    public class JujishaInfo {
        public String jujishaType;
        public String jujishaNo;
        public String name;
        public String furigana;
        public String shibuCode;
        public String shibuName;
        public String address;
        public String tel;
        public String fax;
        // 会員ID または相談員ID（画面には返さない）
        public transient Id recordId;
        // 退会年月日（会員）または退任年月日（相談員）（画面には返さない）
        public transient Date taikaiDate;
    }

    public class LoadApplicationResult {
        public JigyoKey jigyoKey;
        public String jujishaNo;
        public JujishaInfo jujisha;
        public ApplicationInfo application;
    }

    public class ApplicationInfo {
        public Id applicationId;
        public Decimal uketukeNo;
        public Datetime systemModstamp;
        public String meisaiVersion; // 応募明細の版（排他チェック用）
        public ApplicationForm form;
        public List<KanoubiDate> kanoubiDates;
    }

    // 従事可能日（日付とその日に選択した時間帯）
    public class KanoubiDate {
        public String kanoubiDate; // 'yyyy-MM-dd'
        public List<TimeSlot> timeSlots;
    }

    public class TimeSlot {
        public String startTime; // 'HH:mm'
        public String endTime; // 'HH:mm'
    }

    public class ApplicationForm {
        public String telFixed;
        public String telMobile;
        public String fax;
        public String mail;
        public String biko;
        public Boolean allDays;
        public List<String> weekdays;
        public String kibouNissu;
        public String keiken; // 有／無
        public List<SkillValue> skills;
        public String skillNote;
        public String chosho;
        public String sodanKamoku;
    }

    public class SkillValue {
        public String field; // 項目の API 名
        public String value;
    }

    public class SaveRequest {
        public JigyoKey jigyoKey;
        public String jujishaNo;
        public Id applicationId;
        public Datetime systemModstamp;
        public String meisaiVersion; // 応募明細の版（排他チェック用）
        public ApplicationForm form;
        public List<KanoubiDate> kanoubiDates;
    }

    public class SaveResult {
        public Decimal uketukeNo;
    }
}
