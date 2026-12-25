/**
 * JUJ081 従事可能日指定 コントローラ
 * ※ DB は更新しない。選択した従事可能日は JUJ080 へ返し、JUJ080 の登録時に登録する。
 * ※ 従事事業明細は1件＝1実施日（時間帯は実施時間帯明細の JSON）、従事事業割当は1件＝1従事者の1日の1時間帯（開始時間・終了時間）。
 *   時間帯は 'HH:mm' の開始時間＋終了時間で照合する。
 * ※ 参照範囲は共有設定に従う（SOQL はユーザモードで実行し、支部の条件は付けない）。
 */
public with sharing class Juj_JyujijigyouJisshibiShiteiController {

    // メッセージ（{メッセージID, 文言}）【要確認 QA-20】ID は暫定
    // JUJ080 で事業・従事者を確認してから開くため、正常な操作では発生しない
    @TestVisible
    private static final List<String> E_JIGYO_NOT_FOUND = new List<String>{ 'JUJ081-E001', '従事事業が存在しません。' };
    @TestVisible
    private static final List<String> E_JUJISHA_NOT_FOUND = new List<String>{ 'WLP007-0009', '従事者が存在しません。' };

    private static final String TIME_FORMAT = 'HH:mm';

    // 一括割当実行中チェック（共通）の checkKeys（未使用）
    private static final Set<String> NO_CHECK_KEYS = new Set<String>();

    // 割当フラグ（仮割当）・確定フラグの ON の値
    @TestVisible
    private static final String FLAG_ON = '1';

    /**
     * 画面初期化（画面アクション No.21）
     * 戻り値：{ jigyo: { jigyoName, shibuCode, shibuName, basyoName }, jujishaName,
     *          ownAssigned: [{ kanoubiDate, timeSlots: [{ startTime, endTime }] }],
     *          minJisshibi: 'yyyy-MM-dd' | null, maxJisshibi: 'yyyy-MM-dd' | null }
     * 従事事業・従事者が取得できない場合はエラー（画面を閉じ、JUJ080 に表示する）
     */
    @AuraEnabled
    public static Map<String, Object> init(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo, String jujishaNo) {
        try {
            Juji_Jigyo__c jigyo = selectJigyo(jujiJigyoNo, jujiBasyoNo, jisiNendo);
            if (jigyo == null) {
                throw error(E_JIGYO_NOT_FOUND);
            }
            Jujisha jujisha = findJujisha(jujishaNo);
            if (jujisha == null) {
                throw error(E_JUJISHA_NOT_FOUND);
            }

            InitResult result = new InitResult();
            result.jigyo = new JigyoInfo();
            result.jigyo.jigyoName = jigyo.Juji_Juji_Jigyo_Name__c;
            result.jigyo.shibuCode = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c;
            result.jigyo.shibuName = jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Name__c;
            result.jigyo.basyoName = jigyo.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_Name__c;
            result.jujishaName = jujisha.name;

            // 本人の割当（仮割当を含む）の時間帯
            result.ownAssigned = selectOwnAssignments(jigyo.Id, jujisha);

            // 最も早い実施日・最も遅い実施日（実施日がない場合は null）
            AggregateResult agg = [
                SELECT MIN(Juji_Meisai_Jisi_Nengapi__c) minDate, MAX(Juji_Meisai_Jisi_Nengapi__c) maxDate
                FROM Juji_Jigyo_Meisai__c
                WHERE Juji_Meisai_Juji_Jigyo__c = :jigyo.Id
                WITH USER_MODE
            ];
            result.minJisshibi = toDateText((Date) agg.get('minDate'));
            result.maxJisshibi = toDateText((Date) agg.get('maxDate'));
            return toMap(result);
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    /**
     * 一覧表示（画面アクション No.34、5.データ更新 (6)）
     * 引数：fromDate・toDate（'yyyy-MM-dd'。表示年月の1日〜末日）
     * 戻り値：表示期間内の実施日
     *   [{ jisshibi, boshuNinzu, startTime, endTime, biko, wariateNinzu,
     *      timeSlots: [{ startTime, endTime, count, wariateNinzu }] }]
     */
    @AuraEnabled
    public static List<Map<String, Object>> getDays(
        String jujiJigyoNo, String jujiBasyoNo, String jisiNendo, String fromDate, String toDate
    ) {
        try {
            Juji_Jigyo__c jigyo = selectJigyo(jujiJigyoNo, jujiBasyoNo, jisiNendo);
            if (jigyo == null) {
                throw error(E_JIGYO_NOT_FOUND);
            }
            Date fromD = Date.valueOf(fromDate);
            Date toD = Date.valueOf(toDate);

            List<Juji_Jigyo_Meisai__c> recs = [
                SELECT Juji_Meisai_Jisi_Nengapi__c, Juji_Meisai_Bosyu_Ninzu__c, Juji_Meisai_Kaisi_Jikoku__c,
                    Juji_Meisai_Syuryo_Jikoku__c, Juji_Meisai_Biko__c, Juji_Meisai_JisshiJikantai_Meisai__c
                FROM Juji_Jigyo_Meisai__c
                WHERE Juji_Meisai_Juji_Jigyo__c = :jigyo.Id
                AND Juji_Meisai_Jisi_Nengapi__c >= :fromD
                AND Juji_Meisai_Jisi_Nengapi__c <= :toD
                WITH USER_MODE
                ORDER BY Juji_Meisai_Jisi_Nengapi__c
            ];

            Map<Date, List<Assignment>> assignments = selectConfirmedAssignments(jigyo.Id, fromD, toD);

            List<Map<String, Object>> days = new List<Map<String, Object>>();
            for (Juji_Jigyo_Meisai__c rec : recs) {
                List<Assignment> dayAssignments = assignments.containsKey(rec.Juji_Meisai_Jisi_Nengapi__c)
                    ? assignments.get(rec.Juji_Meisai_Jisi_Nengapi__c)
                    : new List<Assignment>();
                DayInfo day = new DayInfo();
                day.jisshibi = toDateText(rec.Juji_Meisai_Jisi_Nengapi__c);
                day.boshuNinzu = rec.Juji_Meisai_Bosyu_Ninzu__c;
                day.startTime = toTimeText(rec.Juji_Meisai_Kaisi_Jikoku__c);
                day.endTime = toTimeText(rec.Juji_Meisai_Syuryo_Jikoku__c);
                day.biko = rec.Juji_Meisai_Biko__c;
                // 割当人数：時間帯行はその時間帯の確定した割当の件数、日付行は各時間帯行の合計（募集人数と同じ数え方）
                day.timeSlots = new List<SlotInfo>();
                day.wariateNinzu = 0;
                for (SlotInfo slot : sortSlots(parseSlots(rec.Juji_Meisai_JisshiJikantai_Meisai__c))) {
                    slot.wariateNinzu = 0;
                    for (Assignment a : dayAssignments) {
                        if (a.slotKeys.contains(slotKey(slot.startTime, slot.endTime))) {
                            slot.wariateNinzu++;
                        }
                    }
                    day.wariateNinzu += slot.wariateNinzu;
                    day.timeSlots.add(slot);
                }
                days.add(toMap(day));
            }
            return days;
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    /**
     * 保存前のチェック（画面アクション No.30、4.入力チェック No.23）
     * 一括割当実行中の場合はエラー（共通部品が AuraHandledException を発生させる）
     */
    @AuraEnabled
    public static void checkSave(String jujiJigyoNo, String jujiBasyoNo, String jisiNendo) {
        try {
            Juji_Jigyo__c jigyo = selectJigyo(jujiJigyoNo, jujiBasyoNo, jisiNendo);
            if (jigyo == null) {
                throw error(E_JIGYO_NOT_FOUND);
            }
            Juj_CommonController.checkIkkatsuExecution(jigyo.Id, NO_CHECK_KEYS);
        } catch (JujiOboException e) {
            throw toAuraException(e);
        }
    }

    // ==================== Selector ====================
    // 3項目のいずれかが未入力の場合は null
    private static Juji_Jigyo__c selectJigyo(String jigyoNo, String basyoNo, String nendo) {
        if (String.isBlank(jigyoNo) || String.isBlank(basyoNo) || String.isBlank(nendo)) {
            return null;
        }
        List<Juji_Jigyo__c> recs = [
            SELECT Id, Juji_Juji_Jigyo_Name__c, Juji_Jimusyo_Hojin__r.Jims_Sibu_Code__c,
                Juji_Jimusyo_Hojin__r.Jims_Sibu_Name__c, Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_Name__c
            FROM Juji_Jigyo__c
            WHERE Juji_Juji_Jigyo_No__c = :jigyoNo
            AND Juji_Juji_Basyo_Master__r.JujM_Juji_Basyo_No__c = :basyoNo
            AND Juji_Jisi_Nendo__c = :nendo
            WITH USER_MODE
            LIMIT 1
        ];
        return recs.isEmpty() ? null : recs[0];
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
     * 会員の検索（without sharing。JUJ080 と同じ。2026/12/22）
     * ・会員は共有で支部ごとに参照が限られるため、共有を無視して検索し、ログインユーザの所属税理士会の会員に限る
     *   （JUJ080 で支部をまたいで選択した会員でも本画面を開けるようにする）
     * ・所属税理士会がないユーザ（内部ユーザ等）は会で絞れないため、USER_MODE（共有に従う）で検索する
     */
    private without sharing class MemberQuery {
        Contact find(String jujishaNo, String kaiId) {
            Map<String, Object> binds = new Map<String, Object>{ 'jujishaNo' => jujishaNo };
            String soql = 'SELECT Id, Name FROM Contact WHERE Kaii_Toroku_No__c = :jujishaNo'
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
    }

    // 会員 → 相談員の順に取得する（取得できない場合は null）
    private static Jujisha findJujisha(String jujishaNo) {
        if (String.isBlank(jujishaNo)) {
            return null;
        }
        Contact member = new MemberQuery().find(jujishaNo, loginUserKaiId());
        if (member != null) {
            Jujisha j = new Jujisha();
            j.memberId = member.Id;
            j.name = member.Name;
            return j;
        }
        List<Soudanin_Master__c> sodanins = [
            SELECT Id, SouM_Sodanin_Name__c
            FROM Soudanin_Master__c
            WHERE SouM_Sodanin_No__c = :jujishaNo
            WITH USER_MODE
            LIMIT 1
        ];
        if (!sodanins.isEmpty()) {
            Jujisha j = new Jujisha();
            j.sodaninId = sodanins[0].Id;
            j.name = sodanins[0].SouM_Sodanin_Name__c;
            return j;
        }
        return null;
    }

    // 本人の割当（仮割当を含む）の時間帯を日付ごとにまとめる
    @TestVisible
    private static List<KanoubiDate> selectOwnAssignments(Id jigyoId, Jujisha jujisha) {
        Id memberId = jujisha.memberId;
        Id sodaninId = jujisha.sodaninId;
        List<Juji_Jigyo_Wariate__c> recs = [
            SELECT Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c
            FROM Juji_Jigyo_Wariate__c
            WHERE Wari_Juji_Jigyo__c = :jigyoId
            AND Wari_Kaiin__c = :memberId
            AND Wari_Soudanin_Master__c = :sodaninId
            AND (Wari_Wriate_Flag__c = :FLAG_ON OR Wari_Kakutei_Flag__c = :FLAG_ON)
            WITH USER_MODE
            ORDER BY Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c
        ];
        Map<Date, Set<String>> keysByDate = new Map<Date, Set<String>>();
        for (Juji_Jigyo_Wariate__c rec : recs) {
            if (!keysByDate.containsKey(rec.Wari_Juji_Nengapi__c)) {
                keysByDate.put(rec.Wari_Juji_Nengapi__c, new Set<String>());
            }
            keysByDate.get(rec.Wari_Juji_Nengapi__c).add(
                slotKey(toTimeText(rec.Wari_Kaisi_Jikoku__c), toTimeText(rec.Wari_Syuryo_Jikoku__c))
            );
        }
        List<KanoubiDate> result = new List<KanoubiDate>();
        for (Date d : keysByDate.keySet()) {
            KanoubiDate k = new KanoubiDate();
            k.kanoubiDate = toDateText(d);
            k.timeSlots = new List<TimeSlotKey>();
            for (String key : keysByDate.get(d)) {
                TimeSlotKey slot = new TimeSlotKey();
                slot.startTime = key.substringBefore('-');
                slot.endTime = key.substringAfter('-');
                k.timeSlots.add(slot);
            }
            result.add(k);
        }
        return result;
    }

    // 表示期間内の確定した割当（日付ごと）
    @TestVisible
    private static Map<Date, List<Assignment>> selectConfirmedAssignments(Id jigyoId, Date fromD, Date toD) {
        Map<Date, List<Assignment>> result = new Map<Date, List<Assignment>>();
        for (Juji_Jigyo_Wariate__c rec : [
            SELECT Wari_Juji_Nengapi__c, Wari_Kaisi_Jikoku__c, Wari_Syuryo_Jikoku__c
            FROM Juji_Jigyo_Wariate__c
            WHERE Wari_Juji_Jigyo__c = :jigyoId
            AND Wari_Juji_Nengapi__c >= :fromD
            AND Wari_Juji_Nengapi__c <= :toD
            AND Wari_Kakutei_Flag__c = :FLAG_ON
            WITH USER_MODE
        ]) {
            Assignment a = new Assignment();
            a.slotKeys.add(slotKey(toTimeText(rec.Wari_Kaisi_Jikoku__c), toTimeText(rec.Wari_Syuryo_Jikoku__c)));
            if (!result.containsKey(rec.Wari_Juji_Nengapi__c)) {
                result.put(rec.Wari_Juji_Nengapi__c, new List<Assignment>());
            }
            result.get(rec.Wari_Juji_Nengapi__c).add(a);
        }
        return result;
    }

    // ==================== 変換 ====================
    // 実施時間帯明細（JSON）→ 時間帯（未設定・形式不正の場合は空。使用しない項目は無視する）
    @TestVisible
    private static List<SlotInfo> parseSlots(String value) {
        if (String.isBlank(value)) {
            return new List<SlotInfo>();
        }
        try {
            return (List<SlotInfo>) JSON.deserialize(value, List<SlotInfo>.class);
        } catch (JSONException e) {
            return new List<SlotInfo>();
        }
    }

    // 開始時間の昇順に並べる（'HH:mm' の文字列比較）
    private static List<SlotInfo> sortSlots(List<SlotInfo> slots) {
        List<String> keys = new List<String>();
        Map<String, SlotInfo> byKey = new Map<String, SlotInfo>();
        for (Integer i = 0; i < slots.size(); i++) {
            String k = slots[i].startTime + '|' + slots[i].endTime + '|' + String.valueOf(i).leftPad(4, '0');
            keys.add(k);
            byKey.put(k, slots[i]);
        }
        keys.sort();
        List<SlotInfo> sorted = new List<SlotInfo>();
        for (String k : keys) {
            sorted.add(byKey.get(k));
        }
        return sorted;
    }

    // 時間帯の照合キー（開始時間＋終了時間）
    @TestVisible
    private static String slotKey(String startTime, String endTime) {
        return startTime + '-' + endTime;
    }

    private static String toDateText(Date d) {
        return d == null ? null : String.valueOf(d); // 'yyyy-MM-dd'
    }

    // 時間型 → 'HH:mm'（時間型以外はそのまま文字列にする）
    @TestVisible
    private static String toTimeText(Object value) {
        if (value == null) {
            return null;
        }
        if (value instanceof Time) {
            Time t = (Time) value;
            return Datetime.newInstance(Date.today(), t).format(TIME_FORMAT);
        }
        return String.valueOf(value);
    }

    private static Map<String, Object> toMap(Object dto) {
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(dto));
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

    private static AuraHandledException toAuraException(JujiOboException e) {
        AuraHandledException ae = new AuraHandledException(e.getMessage());
        ae.setMessage(e.getMessage());
        return ae;
    }

    // ==================== DTO ====================
    public class InitResult {
        public JigyoInfo jigyo;
        public String jujishaName;
        public List<KanoubiDate> ownAssigned;
        public String minJisshibi;
        public String maxJisshibi;
    }

    public class JigyoInfo {
        public String jigyoName;
        public String shibuCode;
        public String shibuName;
        public String basyoName;
    }

    public class Jujisha {
        public Id memberId;
        public Id sodaninId;
        public String name;
    }

    // 日付行
    public class DayInfo {
        public String jisshibi; // 'yyyy-MM-dd'
        public Decimal boshuNinzu;
        public String startTime;
        public String endTime;
        public String biko;
        public Integer wariateNinzu;
        public List<SlotInfo> timeSlots;
    }

    // 時間帯行（count＝募集人数）
    public class SlotInfo {
        public String startTime;
        public String endTime;
        public Integer count;
        public Integer wariateNinzu;
    }

    // 従事可能日（日付と時間帯）
    public class KanoubiDate {
        public String kanoubiDate;
        public List<TimeSlotKey> timeSlots;
    }

    public class TimeSlotKey {
        public String startTime;
        public String endTime;
    }

    // 確定した割当1件の時間帯キー
    public class Assignment {
        public Set<String> slotKeys = new Set<String>();
    }
}
