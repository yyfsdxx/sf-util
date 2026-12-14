#!/usr/bin/env python3
"""
従事事業CSV登録 テストデータ作成ツール
  python3 make_testdata.py [出力フォルダ（省略時は ./out）]

出力（Shift_JIS・CRLF・見出し行あり）
  ok/       全件 OK のデータ（2 事業。ファイル内チェックエラーなし → 事業単位の整理まで進む）
  ng/       ファイル内チェックのエラーデータ（1 行＝1 ケース。期待結果は expected_ng.md）
  file_ng/  ファイル単位のエラー（画面に表示されるもの）
  expected_ng.md  ng/ の各行で出るべきエラー（チェック No.・メッセージ）

ケースを追加するときは NG_CASES に (ファイル, 説明, 変更する項目, 期待するチェック No.) を足す。
列の並びは LWC（juj_JigyoCsvUploader.js）のファイルレイアウト と同じにすること（ずれると全行が No.5 フォーマットエラーになる）。
"""
import os
import sys

KEY = ['jigyoNo', 'basyoNo', 'nendo']

# 列の並び（LWC juj_JigyoCsvUploader.js のファイルレイアウトと同じ）
COLUMNS = {
    'jigyo': KEY + [
        'jigyoName', 'jigyoKubun', 'sibuCode', 'syakinHoho', 'syakinTani', 'syakingaku', 'syakinZei',
        'kotuhiHoho', 'kotuhiKazei', 'kotuhigaku', 'kotuhiZei', 'tyosyoSyakin', 'tyosyoSyakinName',
        'tyosyoKotuhi', 'tyosyoKotuhiName', 'biko', 'hisuYobi', 'hisuKanoHi', 'hisuKiboNisu', 'hisuSkill',
        'niniSkill', 'taisyoSyotoku', 'taisyoHojin', 'taisyoSisan', 'taisyoSyohi', 'taisyoKaisyaho', 'taisyoZaimu', 'taisyoJoto', 'taisyoZoyo', 'niniSkillToki', 'niniTyosyo', 'niniSodan', 'netKubun', 'netTaisyo', 'netKikanTo',
        'netKikanFrom', 'sibuUserSosa'],
    'meisai': KEY + ['jisiNengapi', 'bosyuNinzu', 'kaisiJikoku', 'syuryoJikoku', 'jisiJikantai', 'biko'],
    'oubo': KEY + [
        'torokuNo', 'uketukeNo', 'kaiinKubun', 'yobiSun', 'yobiMon', 'yobiTue', 'yobiWed', 'yobiThu',
        'yobiFri', 'yobiSat', 'kiboNisu', 'jujiKeiken', 'skillSyotoku', 'skillHojin', 'skillSisan',
        'skillSyohi', 'skillKaisyaho', 'skillZaimu', 'skillJoto', 'skillZoyo', 'skillToki', 'tyosyoRonbun',
        'sodanKamoku', 'biko', 'kotei', 'keitai', 'fax', 'mail'],
    'ouboMeisai': KEY + ['torokuNo', 'jujiKanoBi', 'kaisiJikoku', 'syuryoJikoku'],
    'wariate': KEY + ['jujiNengapi', 'torokuNo', 'kaisiJikoku', 'syuryoJikoku', 'tuikaFlag', 'wariFlag', 'kakuteiFlag', 'jujiFlag',
                      'biko'],
    'jisseki': KEY + [
        'jujiNengapi', 'torokuNo', 'kaisiJikoku', 'syuryoJikoku', 'zeirisiKubun', 'oyaNo', 'hojinNo', 'hojinEdaban', 'jujiJiseki',
        'syakingaku', 'syakinSyohi', 'syakinGensen', 'ginkoCode', 'sitenCode', 'furikomiSyubetu', 'kozaNo',
        'kozaMeigi', 'syakinHoho', 'kotuhigaku', 'kotuhiSyohi', 'kotuhiGensen', 'kotuhiHoho', 'kotuhiKazei',
        'tyosyoSyakin', 'tyosyoSyakinName', 'tyosyoKotuhi', 'tyosyoKotuhiName', 'biko', 'siharaiNengapi',
        'siharaiJikoDate', 'siharaiJikoTime', 'siharaiUserId', 'kozaSitei', 'tyoseiKingaku', 'furikomigaku'],
}

# 見出し行（新機能設計書のファイルレイアウトの項目名。チェックでは読み飛ばす）
HEADERS = {
    'jigyo': ['従事事業No', '従事場所No', '実施年度', '従事事業名', '事業区分', '支部コード', '謝金支払方法', '謝金単位区分', '謝金額', '謝金額内税・外税', '交通費支払方法', '交通費課税区分', '交通費額', '交通費額内税・外税', '支払調書区分（謝金）', '支払調書区分名称（謝金）', '支払調書区分（交通費）', '支払調書区分名称（交通費）', '備考', '応募時必須入力項目フラグ（従事可能曜日）', '応募時必須入力項目フラグ（従事可能日）', '応募時必須入力項目フラグ（希望従事日数）', '応募時必須入力項目フラグ（スキル（5段階））', '応募時任意入力項目フラグ（スキル（5段階））', 'スキル（所得税）', 'スキル（法人税）', 'スキル（資産税）', 'スキル（消費税）', 'スキル（会社法）', 'スキル（財務会計）', 'スキル（譲渡・山林）', 'スキル（贈与税）', '応募時任意入力項目フラグ（スキル特記事項）', '応募時任意入力項目フラグ（主な著書、論文）', '応募時任意入力項目フラグ（相談科目）', 'インターネット募集区分', 'インターネット募集対象', 'インターネット募集期間To', 'インターネット募集期間From', '支部ユーザ操作'],
    'meisai': ['従事事業No', '従事場所No', '実施年度', '実施年月日', '募集人数', '開始時間', '終了時間', '実施時間帯', '備考'],
    'oubo': ['従事事業No', '従事場所No', '実施年度', '登録番号', '受付番号', '会員区分', '従事可能曜日フラグ（日）', '従事可能曜日フラグ（月）', '従事可能曜日フラグ（火）', '従事可能曜日フラグ（水）', '従事可能曜日フラグ（木）', '従事可能曜日フラグ（金）', '従事可能曜日フラグ（土）', '希望従事日数', '従事経験', 'スキル（所得税）', 'スキル（法人税）', 'スキル（資産税）', 'スキル（消費税）', 'スキル（会社法）', 'スキル（財務会計）', 'スキル（譲渡・山林）', 'スキル（贈与税）', 'スキル特記事項', '主な著書、論文', '相談科目', '備考', '連絡先（固定電話）', '連絡先（携帯電話）', '連絡先（FAX）', '連絡先（Mail）'],
    'ouboMeisai': ['従事事業No', '従事場所No', '実施年度', '登録番号', '従事可能日', '開始時間', '終了時間'],
    'wariate': ['従事事業No', '従事場所No', '実施年度', '従事年月日', '登録番号', '開始時間', '終了時間', '追加フラグ', '割当フラグ', '確定フラグ', '従事フラグ', '備考'],
    'jisseki': ['従事事業No', '従事場所No', '実施年度', '従事年月日', '登録番号', '開始時間', '終了時間', '税理士区分', '親税理士番号', '法人番号', '法人枝番', '従事事績', '謝金額', '謝金消費税額', '謝金源泉税額', '謝金振込先銀行コード', '謝金振込先支店コード', '謝金振込先種別', '謝金振込先口座番号', '謝金振込先口座名義', '謝金支払方法', '交通費額', '交通費消費税額', '交通費源泉税額', '交通費支払方法', '交通費課税区分', '支払調書区分（謝金）', '支払調書区分名称（謝金）', '支払調書区分（交通費）', '支払調書区分名称（交通費）', '備考', '支払年月日', '支払出力実行日', '支払出力実行時刻', '支払出力ユーザID', '口座指定', '調整金額', '振込額'],
}

FILES = [  # (キー, 画面の行, ファイル名)
    ('jigyo', '従事事業', '01_従事事業.csv'),
    ('meisai', '従事事業明細', '02_従事事業明細.csv'),
    ('oubo', '従事事業応募', '03_従事事業応募.csv'),
    ('ouboMeisai', '従事事業応募明細', '04_従事事業応募明細.csv'),
    ('wariate', '従事事業割当', '05_従事事業割当.csv'),
    ('jisseki', '従事事業実績', '06_従事事業実績.csv'),
]

# ---------- OK データ（ファイル内チェックをすべて通る行） ----------
JIGYO1 = dict(jigyoNo='0000001', basyoNo='B001', nendo='2026')
JIGYO2 = dict(jigyoNo='0000002', basyoNo='B002', nendo='2026')

BASE = {
    'jigyo': dict(
        jigyoName='テスト相談会', jigyoKubun='001', sibuCode='001', syakinHoho='1', syakinTani='0',
        syakingaku='5000', syakinZei='1', kotuhiHoho='1', kotuhiKazei='1', kotuhigaku='1000', kotuhiZei='1',
        tyosyoSyakin='24', tyosyoSyakinName='相談謝金', tyosyoKotuhi='24', tyosyoKotuhiName='相談謝金',
        biko='', hisuYobi='1', hisuKanoHi='0', hisuKiboNisu='1', hisuSkill='1', niniSkill='0',
        taisyoSyotoku='1', taisyoHojin='1', taisyoSisan='1', taisyoSyohi='1', taisyoKaisyaho='1', taisyoZaimu='1', taisyoJoto='1', taisyoZoyo='1',
        niniSkillToki='1', niniTyosyo='1', niniSodan='1', netKubun='1', netTaisyo='0',
        netKikanTo='20260430', netKikanFrom='20260401', sibuUserSosa='2'),
    'meisai': dict(jisiNengapi='20260410', bosyuNinzu='5', kaisiJikoku='0900', syuryoJikoku='1700', jisiJikantai='', biko=''),
    'oubo': dict(
        torokuNo='1234567', uketukeNo='1', kaiinKubun='1', yobiSun='0', yobiMon='1', yobiTue='1',
        yobiWed='0', yobiThu='0', yobiFri='1', yobiSat='0', kiboNisu='3', jujiKeiken='1',
        skillSyotoku='5', skillHojin='4', skillSisan='3', skillSyohi='2', skillKaisyaho='1',
        skillZaimu='3', skillJoto='3', skillZoyo='3', skillToki='', tyosyoRonbun='', sodanKamoku='所得税',
        biko='', kotei='03-1234-5678', keitai='090-1234-5678', fax='', mail='test@example.com'),
    'ouboMeisai': dict(torokuNo='1234567', jujiKanoBi='20260410', kaisiJikoku='0900', syuryoJikoku='1700'),
    'wariate': dict(jujiNengapi='20260410', torokuNo='1234567', kaisiJikoku='0900', syuryoJikoku='1700', tuikaFlag='0', wariFlag='0', kakuteiFlag='1',
                    jujiFlag='1', biko=''),
    'jisseki': dict(
        jujiNengapi='20260410', torokuNo='1234567', kaisiJikoku='0900', syuryoJikoku='1700', zeirisiKubun='1', oyaNo='', hojinNo='', hojinEdaban='',
        jujiJiseki='1.0', syakingaku='5000', syakinSyohi='500', syakinGensen='510', ginkoCode='0001',
        sitenCode='001', furikomiSyubetu='1', kozaNo='1234567', kozaMeigi='ﾃｽﾄ ﾀﾛｳ', syakinHoho='1',
        kotuhigaku='1000', kotuhiSyohi='0', kotuhiGensen='0', kotuhiHoho='1', kotuhiKazei='1',
        tyosyoSyakin='24', tyosyoSyakinName='相談謝金', tyosyoKotuhi='24', tyosyoKotuhiName='相談謝金',
        biko='', siharaiNengapi='', siharaiJikoDate='', siharaiJikoTime='', siharaiUserId='', kozaSitei='1',
        tyoseiKingaku='0', furikomigaku=''),
}

OK_ROWS = {
    'jigyo': [
        {**JIGYO1, **BASE['jigyo']},
        # 謝金無・交通費無・募集しない・本会作成の事業
        {**JIGYO2, **BASE['jigyo'], 'jigyoName': 'テスト講習会', 'sibuCode': '000', 'syakinHoho': '0',
         'syakingaku': '', 'tyosyoSyakin': '', 'tyosyoSyakinName': '', 'kotuhiHoho': '0', 'kotuhigaku': '0',
         'tyosyoKotuhi': '', 'tyosyoKotuhiName': '', 'netKubun': '0', 'netTaisyo': '', 'netKikanTo': '',
         'netKikanFrom': ''},
    ],
    'meisai': [
        {**JIGYO1, **BASE['meisai']},
        # 実施時間帯（2 時間帯。開始・終了時間は省略 → 実施時間帯から設定）
        {**JIGYO1, **BASE['meisai'], 'jisiNengapi': '20260411', 'kaisiJikoku': '', 'syuryoJikoku': '',
         'jisiJikantai': '0900-1200:3;1300-1500:2'},
        {**JIGYO2, **BASE['meisai'], 'jisiNengapi': '20270331', 'kaisiJikoku': '', 'syuryoJikoku': ''},  # 年度末日。時間帯は従事場所マスタ
    ],
    'oubo': [
        {**JIGYO1, **BASE['oubo']},
        {**JIGYO1, **BASE['oubo'], 'torokuNo': '9654321', 'uketukeNo': '2', 'kaiinKubun': '2', 'kotei': '', 'keitai': '',
         'fax': '0120-123-456'},
    ],
    'ouboMeisai': [
        {**JIGYO1, **BASE['ouboMeisai']},
        {**JIGYO1, **BASE['ouboMeisai'], 'jujiKanoBi': '20260411', 'kaisiJikoku': '0900', 'syuryoJikoku': '1200'},
        {**JIGYO1, **BASE['ouboMeisai'], 'torokuNo': '9654321', 'jujiKanoBi': '20260411', 'kaisiJikoku': '1300', 'syuryoJikoku': '1500'},
    ],
    'wariate': [
        {**JIGYO1, **BASE['wariate']},
        {**JIGYO1, **BASE['wariate'], 'torokuNo': '9654321', 'jujiNengapi': '20260411', 'kaisiJikoku': '1300', 'syuryoJikoku': '1500', 'wariFlag': '1',
         'kakuteiFlag': '', 'jujiFlag': '0'},
    ],
    'jisseki': [
        {**JIGYO1, **BASE['jisseki']},
        # 本店社員：法人番号・枝番が必須、源泉税額は 0
        {**JIGYO1, **BASE['jisseki'], 'torokuNo': '2345678', 'zeirisiKubun': '2', 'hojinNo': '000001',
         'hojinEdaban': '001', 'syakinGensen': '0'},
        # 補助開業：親税理士番号が必須
        {**JIGYO1, **BASE['jisseki'], 'torokuNo': '3456788', 'zeirisiKubun': '4', 'oyaNo': '1234567',
         'syakinHoho': '3', 'kotuhiHoho': '3', 'ginkoCode': '', 'sitenCode': '', 'furikomiSyubetu': '',
         'kozaNo': '', 'kozaMeigi': '', 'furikomigaku': '5490', 'kozaSitei': '0'},  # 振込先なし → 口座指定なし（入力規則）
    ],
}

# ---------- NG データ（ファイル内チェック） ----------
# (ファイル, 説明, 変更する項目, 期待するチェック No. のリスト)
# 行ごとに従事事業No. を変えて、重複チェック以外で重複しないようにする
NG_CASES = [
    ('jigyo', '必須：従事事業名が空', dict(jigyoName=''), [6]),
    ('jigyo', '桁数：従事事業名が 33 文字', dict(jigyoName='あ' * 33), [7]),
    ('jigyo', '形式：従事事業No. に英字', dict(jigyoNo='12A4567'), [8]),
    ('jigyo', '形式：実施年度が 2 桁', dict(nendo='26'), [8]),
    ('jigyo', '形式：募集期間To が存在しない日付（No.16 の大小比較は行わない）', dict(netKikanTo='20260230'), [8]),
    ('jigyo', 'コード：謝金支払方法＝9（No.10・12 は行わない）', dict(syakinHoho='9'), [9]),
    ('jigyo', 'コード＋形式：謝金支払方法＝9、謝金額＝abc（No.10 は行わない）', dict(syakinHoho='9', syakingaku='abc'), [8, 9]),
    ('jigyo', 'No.10：謝金支払方法≠謝金無で謝金額が空', dict(syakingaku=''), [10]),
    ('jigyo', 'No.10：謝金無で謝金額が 100', dict(syakinHoho='0', syakingaku='100', tyosyoSyakin='', tyosyoSyakinName=''), [10]),
    ('jigyo', 'No.10：謝金支払方法≠謝金無で謝金単位区分が空', dict(syakinTani=''), [10]),
    ('jigyo', 'No.11：交通費無で交通費額が 50', dict(kotuhiHoho='0', kotuhigaku='50', tyosyoKotuhi='', tyosyoKotuhiName=''), [11]),
    ('jigyo', 'No.11：交通費支払方法＝振込個人で交通費課税区分が空', dict(kotuhiKazei=''), [11]),
    ('jigyo', 'No.12：支払調書区分（謝金）＝0', dict(tyosyoSyakin='0'), [12]),
    ('jigyo', 'No.12：謝金無で支払調書区分（謝金）＝24', dict(syakinHoho='0', syakingaku=''), [12]),
    ('jigyo', 'No.13：支払調書区分（交通費）が空', dict(tyosyoKotuhi=''), [13]),
    ('jigyo', 'No.13：課税無で支払調書区分（交通費）あり', dict(kotuhiKazei='0'), [13]),
    ('jigyo', 'No.14：必須フラグ 従事可能曜日・従事可能日 がどちらも 1', dict(hisuKanoHi='1'), [14]),
    ('jigyo', 'No.15：スキルの必須・任意フラグがどちらも 1', dict(niniSkill='1'), [15]),
    ('jigyo', 'No.95：スキル 必須入力で対象税目フラグがすべて 0', dict(taisyoSyotoku='0', taisyoHojin='0', taisyoSisan='0', taisyoSyohi='0', taisyoKaisyaho='0', taisyoZaimu='0', taisyoJoto='0', taisyoZoyo='0'), [95]),
    ('jigyo', 'No.95：スキル 任意入力で対象税目フラグがすべて 0', dict(hisuSkill='0', niniSkill='1', taisyoSyotoku='0', taisyoHojin='0', taisyoSisan='0', taisyoSyohi='0', taisyoKaisyaho='0', taisyoZaimu='0', taisyoJoto='0', taisyoZoyo='0'), [95]),
    ('jigyo', 'No.16：募集する で募集対象が空', dict(netTaisyo=''), [16]),
    ('jigyo', 'No.16：募集期間From＞To', dict(netKikanFrom='20260501'), [16]),
    ('jigyo', 'No.16：募集しない で募集期間From＞To', dict(netKubun='0', netTaisyo='', netKikanFrom='20260501'), [16]),
    ('jigyo', 'No.17：支部ユーザ操作が空（事務局ユーザ）', dict(sibuUserSosa=''), [17]),
    ('jigyo', 'No.18：支部コード 000 で支部ユーザ操作＝可能（事務局ユーザ）', dict(sibuCode='000', sibuUserSosa='1'), [18]),
    ('jigyo', 'No.19：事業キー重複（1 行目）', dict(jigyoNo='9999999'), [19]),
    ('jigyo', 'No.19：事業キー重複（2 行目）', dict(jigyoNo='9999999'), [19]),
    ('jigyo', 'No.5：列が 1 つ足りない', '__SHORT__', [5]),
    ('meisai', 'No.31：募集人数＝0', dict(bosyuNinzu='0'), [31]),
    ('meisai', 'No.32：開始時間＞終了時間', dict(kaisiJikoku='1700', syuryoJikoku='0900'), [32]),
    ('meisai', 'No.32：終了時間のみ', dict(kaisiJikoku=''), [32]),
    ('meisai', 'No.35：実施時間帯の形式（区切りなし）', dict(jisiJikantai='0900-1200'), [35]),
    ('meisai', 'No.35：実施時間帯 開始＞終了', dict(jisiJikantai='1200-0900:5'), [35]),
    ('meisai', 'No.35：実施時間帯 人数 0', dict(jisiJikantai='0900-1200:0'), [35]),
    ('meisai', 'No.35：実施時間帯 重複', dict(jisiJikantai='0900-1200:2;0900-1200:3', kaisiJikoku='', syuryoJikoku=''), [35]),
    ('meisai', 'No.36：募集人数≠時間帯の合計', dict(jisiJikantai='0900-1200:2;1300-1700:2', kaisiJikoku='', syuryoJikoku=''), [36]),
    ('meisai', 'No.37：開始時間≠最も早い開始', dict(jisiJikantai='1000-1200:2;1300-1700:3'), [37]),
    ('meisai', 'No.33：実施年月日が年度外（翌年度 4/1）', dict(jisiNengapi='20270401'), [33]),
    ('meisai', '形式：開始時間＝2460', dict(kaisiJikoku='2460'), [8]),
    ('meisai', 'No.34：重複（1 行目）', dict(jigyoNo='9999999'), [34]),
    ('meisai', 'No.34：重複（2 行目）', dict(jigyoNo='9999999'), [34]),
    ('oubo', 'No.41：連絡先（固定電話）に英字', dict(kotei='03-abc'), [41]),
    ('oubo', 'No.41：連絡先（FAX）に括弧', dict(fax='03(1234)5678'), [41]),
    ('oubo', 'No.51：希望従事日数が 0', dict(kiboNisu='0'), [51]),
    ('oubo', 'No.44：受付番号が 0', dict(uketukeNo='0'), [44]),
    ('oubo', 'No.41：連絡先（携帯電話）がハイフンなし', dict(keitai='0312345678'), [41]),
    ('oubo', 'No.41：連絡先（固定電話）の末尾が 3 桁（4-3-3 以外）', dict(kotei='03-1234-567'), [41]),
    ('oubo', 'コード：会員区分＝3', dict(kaiinKubun='3'), [9]),
    ('oubo', 'コード：従事可能曜日フラグ（月）＝2', dict(yobiMon='2'), [9]),
    ('oubo', 'コード：スキル（所得税）＝6', dict(skillSyotoku='6'), [9]),
    ('oubo', 'No.42：重複（1 行目）', dict(jigyoNo='9999999'), [42]),
    ('oubo', 'No.42：重複（2 行目）', dict(jigyoNo='9999999', uketukeNo='2'), [42]),
    ('oubo', 'No.43：受付番号重複（1 行目）', dict(jigyoNo='9999998'), [43]),
    ('oubo', 'No.43：受付番号重複（2 行目）', dict(jigyoNo='9999998', torokuNo='1234568'), [43]),
    ('ouboMeisai', 'No.55：従事可能日が年度外（3/31）', dict(jujiKanoBi='20260331'), [55]),
    ('ouboMeisai', 'No.56：開始時間＝終了時間', dict(syuryoJikoku='0900'), [56]),
    ('ouboMeisai', 'No.57：重複（1 行目）', dict(jigyoNo='9999999'), [57]),
    ('ouboMeisai', 'No.57：重複（2 行目）', dict(jigyoNo='9999999'), [57]),
    ('wariate', 'No.63：割当フラグ・確定フラグがどちらも 0（空＝0）', dict(kakuteiFlag=''), [63]),
    ('wariate', 'No.63：割当フラグ・確定フラグがどちらも 1', dict(wariFlag='1'), [63]),
    ('wariate', 'No.64：従事年月日が年度外', dict(jujiNengapi='20260101'), [64]),
    ('wariate', 'コード：従事フラグ＝2', dict(jujiFlag='2'), [9]),
    ('wariate', 'No.65：重複（1 行目）', dict(jigyoNo='9999999'), [65]),
    ('wariate', 'No.65：重複（2 行目）', dict(jigyoNo='9999999'), [65]),
    ('jisseki', 'No.75：開業税理士で親税理士番号あり', dict(oyaNo='1234567'), [75]),
    ('jisseki', 'No.75：補助開業で親税理士番号なし', dict(zeirisiKubun='4'), [75]),
    ('jisseki', 'No.75：本店社員で法人番号・枝番なし（2 件）', dict(zeirisiKubun='2', syakinGensen='0'), [75, 75]),
    ('jisseki', 'No.77：謝金額がマイナス', dict(syakingaku='-1'), [77]),
    ('jisseki', 'No.78：本店社員で謝金源泉税額あり', dict(zeirisiKubun='2', hojinNo='000001', hojinEdaban='001'), [78]),
    ('jisseki', 'No.76：会員で税理士区分＝7', dict(zeirisiKubun='7'), [76]),
    ('jisseki', 'No.76：相談員で税理士区分＝1', dict(torokuNo='9654321'), [76]),
    ('jisseki', 'No.9：税理士区分＝9', dict(zeirisiKubun='9'), [9]),
    ('jisseki', 'No.85：従事事績が 0', dict(jujiJiseki='0'), [85]),
    ('jisseki', 'No.79：振込個人で振込先がすべて空（5 件）',
     dict(ginkoCode='', sitenCode='', furikomiSyubetu='', kozaNo='', kozaMeigi=''), [79, 79, 79, 79, 79]),
    ('jisseki', 'No.80：交通費無で支払調書区分（交通費）あり', dict(kotuhiHoho='0'), [80]),
    ('jisseki', 'No.80：課税無で支払調書区分（交通費）あり', dict(kotuhiKazei='0'), [80]),
    ('jisseki', 'No.81：支払年月日あり', dict(siharaiNengapi='20260501'), [81]),
    ('jisseki', 'No.82：振込額が空で計算値がマイナス', dict(tyoseiKingaku='-9999'), [82]),
    ('jisseki', 'No.83：従事年月日が年度外', dict(jujiNengapi='20270401'), [83]),
    ('jisseki', '形式：従事事績＝12.345', dict(jujiJiseki='12.345'), [8]),
    ('jisseki', 'コード：謝金振込先種別＝3（欠番）', dict(furikomiSyubetu='3'), [9]),
    ('jisseki', 'No.84：重複（1 行目）', dict(jigyoNo='9999999'), [84]),
    ('jisseki', 'No.84：重複（2 行目）', dict(jigyoNo='9999999'), [84]),
]


def to_line(file_key, row):
    return ','.join(row.get(name, '') for name in COLUMNS[file_key])


def header(file_key):
    return ','.join(HEADERS[file_key])


def write_csv(path, lines, encoding='cp932'):
    with open(path, 'wb') as f:
        f.write('\r\n'.join(lines).encode(encoding) + b'\r\n')


def main(out_dir):
    for sub in ('ok', 'ng', 'file_ng'):
        os.makedirs(os.path.join(out_dir, sub), exist_ok=True)

    # OK
    for key, _label, name in FILES:
        write_csv(os.path.join(out_dir, 'ok', name), [header(key)] + [to_line(key, r) for r in OK_ROWS[key]])

    # NG（ファイルごとに 2 行目から）
    expected = ['# NG データの期待結果（ファイル内チェック）', '',
                '> 取込ユーザ：事務局（Apex の仮の値のまま）。行番号は見出し行を 1 行目とする', '']
    lines_by_file = {key: [header(key)] for key, _l, _n in FILES}
    seq = 0
    for key, desc, change, checks in NG_CASES:
        seq += 1
        row = {**JIGYO1, **BASE[key], 'jigyoNo': f'{9000000 + seq:07d}'}
        if change == '__SHORT__':
            line = ','.join(to_line(key, row).split(',')[:-1])
        else:
            row.update(change)
            line = to_line(key, row)
        lines_by_file[key].append(line)
        checks_text = '・'.join(str(c) for c in checks)
        expected.append(f'- {key} {len(lines_by_file[key])}行目：{desc} → No.{checks_text}')
    for key, _label, name in FILES:
        write_csv(os.path.join(out_dir, 'ng', name), lines_by_file[key])
    with open(os.path.join(out_dir, 'expected_ng.md'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(expected) + '\n\n'
                '## ファイル単位（file_ng、画面に表示）\n\n'
                '- 01_見出しのみ.csv → 対象ファイルにはデータが存在しません。（SYSTEM-6103）\n'
                '- 02_UTF8.csv → 対象ファイルのフォーマットが不正です。（SYSTEM-6104）\n'
                '- 03_拡張子.txt → 対象ファイルには CSV 形式を指定してください。（SYSTEM-6102）\n'
                '- 04_空行のみ.csv → データなし（空行・カンマのみの行は読み飛ばす）（SYSTEM-6103）\n'
                '\n## 支部ユーザで確認するもの\n\n'
                '支部コード 001 の支部ユーザで ok/01 を取り込む（権限の設定後。「48」No.8）\n'
                '- 2 行目（支部コード 001）→ エラーなし、3 行目（支部コード 000）→ No.20 自支部（連）のデータではありません。\n'
                '- 支部ユーザ操作 はチェックしない（No.17・18 は出ない）\n')

    # ファイル単位
    jigyo_ok = [header('jigyo'), to_line('jigyo', OK_ROWS['jigyo'][0])]
    write_csv(os.path.join(out_dir, 'file_ng', '01_見出しのみ.csv'), [header('jigyo')])
    write_csv(os.path.join(out_dir, 'file_ng', '02_UTF8.csv'), jigyo_ok, encoding='utf-8')
    write_csv(os.path.join(out_dir, 'file_ng', '03_拡張子.txt'), jigyo_ok)
    write_csv(os.path.join(out_dir, 'file_ng', '04_空行のみ.csv'), [header('jigyo'), '', ',,,,', ''])

    print(f'作成しました：{os.path.abspath(out_dir)}')


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data'))
