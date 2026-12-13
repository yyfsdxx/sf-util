-- =====================================================================
-- 従事事業CSV登録：現行 DB の確認用 SQL（参照のみ）
-- 対象：現行 DB（T_会員従事事業ヘッダー／明細、T_応募ヘッダー／明細、T_割当明細、T_事績）
-- 列名は「26 現行⇔新 項目対応表」の現行項目 ID。標準 SQL（Oracle 12c 以降・PostgreSQL で動作する書き方）
-- 結果は件数・値の分布のみ。個人情報は出力しない
-- 各 SQL の先頭のコメント：対応する確認事項（luz docs「27」「35」）
-- =====================================================================

-- ---------------------------------------------------------------------
-- Q1【F-1】事業キーごとの最大件数（6 表の合計の上位 20 事業）
-- ---------------------------------------------------------------------
SELECT juji_jigyo_no, juji_basyo_no, jisi_nendo, SUM(cnt) AS total, MAX(CASE WHEN tbl = 'wariate' THEN cnt END) AS wariate, MAX(CASE WHEN tbl = 'jiseki' THEN cnt END) AS jiseki
FROM (
    SELECT 'meisai' AS tbl, juji_jigyo_no, juji_basyo_no, jisi_nendo, COUNT(*) AS cnt FROM t_kaiin_juji_jigyo_meisai GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo
    UNION ALL SELECT 'obo_h', juji_jigyo_no, juji_basyo_no, jisi_nendo, COUNT(*) FROM t_obo_header GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo
    UNION ALL SELECT 'obo_m', juji_jigyo_no, juji_basyo_no, jisi_nendo, COUNT(*) FROM t_obo_meisai GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo
    UNION ALL SELECT 'wariate', juji_jigyo_no, juji_basyo_no, jisi_nendo, COUNT(*) FROM t_wariate_meisai GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo
    UNION ALL SELECT 'jiseki', juji_jigyo_no, juji_basyo_no, jisi_nendo, COUNT(*) FROM t_jiseki GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo
) x
GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo
ORDER BY total DESC
FETCH FIRST 20 ROWS ONLY;

-- ---------------------------------------------------------------------
-- Q2【A-1】年度別の件数（取込 1 回分の規模の目安）
-- ---------------------------------------------------------------------
SELECT 'header' AS tbl, jisi_nendo, COUNT(*) AS cnt FROM t_kaiin_juji_jigyo_header GROUP BY jisi_nendo
UNION ALL SELECT 'meisai', jisi_nendo, COUNT(*) FROM t_kaiin_juji_jigyo_meisai GROUP BY jisi_nendo
UNION ALL SELECT 'obo_h', jisi_nendo, COUNT(*) FROM t_obo_header GROUP BY jisi_nendo
UNION ALL SELECT 'obo_m', jisi_nendo, COUNT(*) FROM t_obo_meisai GROUP BY jisi_nendo
UNION ALL SELECT 'wariate', jisi_nendo, COUNT(*) FROM t_wariate_meisai GROUP BY jisi_nendo
UNION ALL SELECT 'jiseki', jisi_nendo, COUNT(*) FROM t_jiseki GROUP BY jisi_nendo
ORDER BY 1, 2;

-- ---------------------------------------------------------------------
-- Q3【D-6・D-13】新の 255 桁を超える 備考・連絡先(Mail) があるか
-- ---------------------------------------------------------------------
SELECT 'header.biko' AS col, COUNT(*) AS over255, MAX(LENGTH(biko)) AS maxlen FROM t_kaiin_juji_jigyo_header WHERE LENGTH(biko) > 255
UNION ALL SELECT 'obo_h.biko', COUNT(*), MAX(LENGTH(biko)) FROM t_obo_header WHERE LENGTH(biko) > 255
UNION ALL SELECT 'obo_h.renrakusaki_mail', COUNT(*), MAX(LENGTH(renrakusaki_mail)) FROM t_obo_header WHERE LENGTH(renrakusaki_mail) > 255
UNION ALL SELECT 'jiseki.biko', COUNT(*), MAX(LENGTH(biko)) FROM t_jiseki WHERE LENGTH(biko) > 255;

-- 【D-35】割当 備考 が 100 桁（新レイアウト）を超えるか（新オブジェクトは 300）
SELECT COUNT(*) AS over100, MAX(LENGTH(biko)) AS maxlen FROM t_wariate_meisai WHERE LENGTH(biko) > 100;

-- ---------------------------------------------------------------------
-- Q4【D-8】明細 開始時刻・終了時刻 の形式（HHmm 4 桁か）
-- ---------------------------------------------------------------------
SELECT LENGTH(kaisi_jikoku) AS len_kaisi, LENGTH(syuryo_jikoku) AS len_syuryo, COUNT(*) AS cnt,
       MIN(kaisi_jikoku) AS min_kaisi, MAX(kaisi_jikoku) AS max_kaisi, MIN(syuryo_jikoku) AS min_syuryo, MAX(syuryo_jikoku) AS max_syuryo
FROM t_kaiin_juji_jigyo_meisai
GROUP BY LENGTH(kaisi_jikoku), LENGTH(syuryo_jikoku);
-- HHmm として不正な値（分が 60 以上、時が 24 以上）
SELECT kaisi_jikoku, syuryo_jikoku, COUNT(*) AS cnt
FROM t_kaiin_juji_jigyo_meisai
WHERE (kaisi_jikoku IS NOT NULL AND (SUBSTR(kaisi_jikoku, 1, 2) > '23' OR SUBSTR(kaisi_jikoku, 3, 2) > '59'))
   OR (syuryo_jikoku IS NOT NULL AND (SUBSTR(syuryo_jikoku, 1, 2) > '23' OR SUBSTR(syuryo_jikoku, 3, 2) > '59'))
GROUP BY kaisi_jikoku, syuryo_jikoku;

-- ---------------------------------------------------------------------
-- Q5【D-37・D-56・D-50】支払方法 × 内税・外税・金額 の組合せ（新の入力規則 7・9・11・13 に反しないか）
--   謝金：0=謝金無、内税・外税：0=外税 1=内税
-- ---------------------------------------------------------------------
SELECT syakin_siharai_hoho, syakingaku_utizei_sotozei, CASE WHEN syakingaku IS NULL THEN 'NULL' ELSE 'あり' END AS syakingaku, COUNT(*) AS cnt
FROM t_kaiin_juji_jigyo_header
GROUP BY syakin_siharai_hoho, syakingaku_utizei_sotozei, CASE WHEN syakingaku IS NULL THEN 'NULL' ELSE 'あり' END
ORDER BY 1, 2, 3;
--   交通費：0=交通費無 5=旅費規程、課税区分：0=課税無
SELECT kotuhi_siharai_hoho, kotuhi_kazei_kubun, kotuhigaku_utizei_sotozei, CASE WHEN kotuhigaku IS NULL THEN 'NULL' ELSE 'あり' END AS kotuhigaku,
       CASE WHEN siharai_tyosyo_kubun_kotuhi IS NULL THEN 'NULL' ELSE 'あり' END AS tyosyo_kotuhi, COUNT(*) AS cnt
FROM t_kaiin_juji_jigyo_header
GROUP BY kotuhi_siharai_hoho, kotuhi_kazei_kubun, kotuhigaku_utizei_sotozei, CASE WHEN kotuhigaku IS NULL THEN 'NULL' ELSE 'あり' END,
         CASE WHEN siharai_tyosyo_kubun_kotuhi IS NULL THEN 'NULL' ELSE 'あり' END
ORDER BY 1, 2, 3;

-- ---------------------------------------------------------------------
-- Q6【D-34】インターネット募集期間 FROM ＞ TO のデータがあるか（列の入れ替わりの手掛かり）
-- ---------------------------------------------------------------------
SELECT internet_bosyu_kubun, COUNT(*) AS cnt,
       SUM(CASE WHEN internet_bosyu_kikan_from > internet_bosyu_kikan_to THEN 1 ELSE 0 END) AS from_gt_to
FROM t_kaiin_juji_jigyo_header
GROUP BY internet_bosyu_kubun;

-- ---------------------------------------------------------------------
-- Q7【B-12・D-47】割当のフラグの組合せ（割当フラグ・確定フラグが同時に 1 になるか、フラグの意味）
-- ---------------------------------------------------------------------
SELECT tuika_flag, wriate_flag, kakutei_flag, juji_flag, konkai_flag, COUNT(*) AS cnt
FROM t_wariate_meisai
GROUP BY tuika_flag, wriate_flag, kakutei_flag, juji_flag, konkai_flag
ORDER BY cnt DESC;

-- ---------------------------------------------------------------------
-- Q8【G-3】同じ事業で受付番号が重複する応募があるか（新は CSV の受付番号をそのまま登録、応募画面は MAX＋1 で採番）
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS dup_groups
FROM (
    SELECT juji_jigyo_no, juji_basyo_no, jisi_nendo, uketuke_no
    FROM t_obo_header
    GROUP BY juji_jigyo_no, juji_basyo_no, jisi_nendo, uketuke_no
    HAVING COUNT(*) > 1
) d;

-- ---------------------------------------------------------------------
-- Q9【D-22】事績の 税理士区分 の分布（7 非会員個人・8 非会員法人 の件数）
-- ---------------------------------------------------------------------
SELECT zeirisi_kubun, COUNT(*) AS cnt FROM t_jiseki GROUP BY zeirisi_kubun ORDER BY 1;

-- ---------------------------------------------------------------------
-- Q10【D-25・G-10】対応する割当がない事績の件数（新では 実績.登録番号 が割当経由の数式のため空になる）
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS jiseki_total,
       SUM(CASE WHEN w.juji_jigyo_no IS NULL THEN 1 ELSE 0 END) AS no_wariate
FROM t_jiseki j
LEFT JOIN t_wariate_meisai w
  ON w.juji_jigyo_no = j.juji_jigyo_no AND w.juji_basyo_no = j.juji_basyo_no AND w.jisi_nendo = j.jisi_nendo
 AND w.juji_nengapi = j.juji_nengapi AND w.toroku_no = j.toroku_no;

-- ---------------------------------------------------------------------
-- Q11【D-45】同じ人・同じ日に 他事業 の割当が複数あるか（日単位の重複チェックが実データで守られているか）
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS dup_person_days
FROM (
    SELECT toroku_no, juji_nengapi
    FROM t_wariate_meisai
    GROUP BY toroku_no, juji_nengapi
    HAVING COUNT(DISTINCT juji_jigyo_no || '-' || juji_basyo_no || '-' || jisi_nendo) > 1
) d;

-- ---------------------------------------------------------------------
-- Q12【D-11】応募明細（従事可能日）がない応募の件数（従事可能日入力状況 の設定方法）
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS obo_total,
       SUM(CASE WHEN EXISTS (SELECT 1 FROM t_obo_meisai m
                             WHERE m.juji_jigyo_no = h.juji_jigyo_no AND m.juji_basyo_no = h.juji_basyo_no
                               AND m.jisi_nendo = h.jisi_nendo AND m.toroku_no = h.toroku_no) THEN 0 ELSE 1 END) AS no_meisai
FROM t_obo_header h;
