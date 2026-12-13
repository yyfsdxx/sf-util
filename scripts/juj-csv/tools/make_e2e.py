#!/usr/bin/env python3
"""
従事事業CSV登録 結合テスト（org で取込・登録まで）用の CSV 作成ツール
  python3 make_e2e.py [出力フォルダ（省略時は ./out）]

前提：org に scripts/juj-csv/apex/e2e/juj_csv_e2e_insert.apex で既存データを登録しておく（キーの範囲は README・本ファイルの KEYS と同じ）
出力（Shift_JIS・CRLF・見出し行あり。列は make_testdata.py と同じ）
  e2e_ok/   全件 OK → 登録まで成功する（新しい事業 1 件＋既存の事業への追加）
  e2e_ng/   整合性チェックのエラー（1 行＝1 ケース。何も登録されない）
  expected_e2e.md  e2e_ok の登録結果、e2e_ng の各行で出るべきエラー（チェック No.）
取込ユーザ：システム管理者（事務局ユーザとして動く。支部ユーザのチェック No.26・27 は対象外）
"""
import os
import sys

from make_testdata import BASE, FILES, header, to_line, write_csv

NENDO = '2026'

# ---------- テストデータのキー（juj_csv_e2e_*.apex と同じ範囲）----------
# 従事事業No.   9980001～9980099（9980001～9980005：既存（insert.apex）、9980011～：CSV）
# 登録番号     会員 8810001～8810099、相談員 9881001～9881099（相談員は 9 で始まる 7 桁。12/01）
# 従事場所No.  C000000001～C000000009
# 支部コード   971～973（973 は有効期間切れの支部：No.21 用）
# 法人番号     990001（枝番 001）、銀行コード 9901・支店コード 991
C1, C2, C3, C4, C_NONE = 'C000000001', 'C000000002', 'C000000003', 'C000000004', 'C000000099'
X1, X2, X3, X4, X5 = ('9980001', C1), ('9980002', C1), ('9980003', C1), ('9980004', C1), ('9980005', C1)
N1 = ('9980011', C1)
M1, M2, M3, M4, M5, M6, M7, M8 = (f'881000{i}' for i in range(1, 9))  # 会員
S1, S2 = '9881001', '9881002'  # 相談員（S1：個人、S2：法人）
M_NONE, S_NONE = '8810088', '8810077'  # 存在しない番号

JB = {**BASE['jigyo'], 'sibuCode': '971'}
MB = dict(bosyuNinzu='1', kaisiJikoku='', syuryoJikoku='', jisiJikantai='', biko='')
OB = {**BASE['oubo']}
OMB = dict(kaisiJikoku='0900', syuryoJikoku='1700')
WB = {**BASE['wariate'], 'kaisiJikoku': '0900', 'syuryoJikoku': '1700', 'wariFlag': '0', 'kakuteiFlag': '1', 'jujiFlag': '0'}
JSB = {**BASE['jisseki'], 'kaisiJikoku': '0900', 'syuryoJikoku': '1700', 'ginkoCode': '9901', 'sitenCode': '991'}
X5_OB = {**OB, **{k: '' for k in ('skillSyotoku', 'skillHojin', 'skillSisan', 'skillSyohi', 'skillKaisyaho',
                                   'skillZaimu', 'skillJoto', 'skillZoyo', 'skillToki', 'tyosyoRonbun', 'sodanKamoku')}}
BASES = {'jigyo': JB, 'meisai': MB, 'oubo': OB, 'ouboMeisai': OMB, 'wariate': WB, 'jisseki': JSB}


def r(file_key, jigyo, **fields):
    jigyo_no, basyo_no = jigyo
    return {**BASES[file_key], 'jigyoNo': jigyo_no, 'basyoNo': basyo_no, 'nendo': NENDO, **fields}


# ---------- e2e_ok：全件 OK（登録まで成功）----------
OK_ROWS = {
    'jigyo': [r('jigyo', N1, jigyoName='E2E 新しい事業')],
    'meisai': [
        r('meisai', N1, jisiNengapi='20261110', bosyuNinzu='3', jisiJikantai='0900-1200:2;1300-1700:1'),
        r('meisai', N1, jisiNengapi='20261111', bosyuNinzu='2'),  # 時間帯は従事場所マスタ（0900-1700）
        r('meisai', X1, jisiNengapi='20261112'),  # 既存の事業に追加
    ],
    'oubo': [
        r('oubo', N1, torokuNo=M3, uketukeNo='1'),
        r('oubo', N1, torokuNo=S1, uketukeNo='2', kaiinKubun='2'),
        r('oubo', X1, torokuNo=M8, uketukeNo='2'),  # 既存の事業に追加（受付番号 1 は既存）
    ],
    'ouboMeisai': [
        r('ouboMeisai', N1, torokuNo=M3, jujiKanoBi='20261110', syuryoJikoku='1200'),
        r('ouboMeisai', N1, torokuNo=S1, jujiKanoBi='20261111'),
        r('ouboMeisai', X1, torokuNo=M8, jujiKanoBi='20261112'),
    ],
    'wariate': [
        r('wariate', N1, torokuNo=M3, jujiNengapi='20261110', syuryoJikoku='1200', jujiFlag='1'),
        r('wariate', N1, torokuNo=S1, jujiNengapi='20261111', wariFlag='1', kakuteiFlag='0'),
        r('wariate', X1, torokuNo=M8, jujiNengapi='20261112', wariFlag='1', kakuteiFlag='0'),
    ],
    'jisseki': [
        r('jisseki', N1, torokuNo=M3, jujiNengapi='20261110', syuryoJikoku='1200'),
        r('jisseki', N1, torokuNo=S2, jujiNengapi='20261110', kaisiJikoku='1300', zeirisiKubun='8', syakinGensen='0'),
        r('jisseki', N1, torokuNo=M4, jujiNengapi='20261111', zeirisiKubun='4', oyaNo=M1),
        r('jisseki', N1, torokuNo=M8, jujiNengapi='20261111', zeirisiKubun='2', hojinNo='990001', hojinEdaban='001', syakinGensen='0'),
        r('jisseki', X1, torokuNo=M1, jujiNengapi='20261104'),  # 既存の割当（従事フラグ 0）→ 1 に更新される
    ],
}

OK_EXPECTED = """## e2e_ok（登録まで成功）

- 画面：「登録しました。（従事事業 2 件）」、画面は初期表示に戻る
- 9980011（新しい事業）：従事事業 1、明細 2（11/10 の実施時間帯明細 `[{"startTime":"09:00","endTime":"12:00","count":2},{"startTime":"13:00","endTime":"17:00","count":1}]`・開始 9:00・終了 17:00、11/11 は従事場所マスタの 9:00～17:00・人数 2）、応募 2（9881001 は相談員マスタ）、応募明細 2、割当 2（8810003 は実績ありのため従事フラグ 1）、実績 4（9881002（法人の相談員）の税理士区分は 8（非会員法人）、8810008 の事務所・法人は 法人番号 990001-001、振込額は計算値）
- 9980001（既存の事業に追加）：明細 11/12、応募 8810008（受付番号 2）、応募明細・割当 8810008 11/12、実績 8810001 11/04（従事事業割当＝既存の割当）。既存の割当 8810001 11/04 の従事フラグが 0 → 1
- 取り込んだデータの削除：scripts/juj-csv/apex/e2e/juj_csv_e2e_delete_registered.apex（既存データは残す。割当の従事フラグも戻す）
"""

# ---------- e2e_ng：整合性チェックのエラー（1 行＝1 ケース）----------
# (ファイル, 行, 説明, 期待するチェック No.)
NG_CASES = [
    ('jigyo', r('jigyo', ('9980021', C4), sibuCode='973'), 'No.21：支部コード 973 の支部が有効期間外', [21]),
    ('jigyo', r('jigyo', ('9980022', C_NONE)), 'No.22：従事場所No. がない', [22]),
    ('jigyo', r('jigyo', ('9980023', C3)), 'No.23：従事場所（支部 972）と支部コード 971 が不一致', [23]),
    ('jigyo', r('jigyo', X2), 'No.24：既存の事業キー', [24]),
    ('jigyo', r('jigyo', X3), 'No.24・25：既存の事業キー、一括割当中', [24, 25]),
    ('jigyo', r('jigyo', ('9980040', C2)), '（No.40 の明細の親。エラーなし）', []),
    ('meisai', r('meisai', ('9980028', C_NONE), jisiNengapi='20261110'), 'No.28・29：従事場所No. がない（事業も特定できない）', [28, 29]),
    ('meisai', r('meisai', ('9980029', C1), jisiNengapi='20261110'), 'No.29：従事事業がない', [29]),
    ('meisai', r('meisai', X3, jisiNengapi='20261115'), 'No.30：一括割当中', [30]),
    ('meisai', r('meisai', X1, jisiNengapi='20261108'), 'No.38：既存の明細と同じ日', [38]),
    ('meisai', r('meisai', X1, jisiNengapi='20261113'), 'No.39：募集人数 1 に取込の割当 2 件（割当の 2 行は No.72）', [39]),
    ('meisai', r('meisai', ('9980040', C2), jisiNengapi='20261110'), 'No.40：時間帯なし・従事場所マスタの時間なし', [40]),
    ('oubo', r('oubo', X1, torokuNo=M_NONE, uketukeNo='11'), 'No.45：登録番号がない', [45]),
    ('oubo', r('oubo', X1, torokuNo=S1, uketukeNo='12'), 'No.46：会員区分＝会員 で相談員の番号', [46]),
    ('oubo', r('oubo', X1, torokuNo=M1, uketukeNo='13'), 'No.47：既存の応募（同じ従事者）', [47]),
    ('oubo', r('oubo', X1, torokuNo=M2, uketukeNo='1'), 'No.48：既存の応募と同じ受付番号', [48]),
    # 9980004 の対象税目は 贈与税 以外（insert.apex）→ 贈与税は空にする
    ('oubo', r('oubo', X4, torokuNo=M2, uketukeNo='1', yobiMon='0', yobiTue='0', yobiFri='0', skillZoyo=''), 'No.49：従事可能曜日 必須で全部 0', [49]),
    ('oubo', r('oubo', X4, torokuNo=M3, uketukeNo='2', kiboNisu='', skillZoyo=''), 'No.51：希望従事日数 必須で空', [51]),
    ('oubo', r('oubo', X4, torokuNo=M4, uketukeNo='3', skillSyotoku='', skillZoyo=''), 'No.52：スキル 必須で対象の科目に空あり', [52]),
    ('oubo', r('oubo', X4, torokuNo=M1, uketukeNo='4'), 'No.96：スキル 対象外の科目（贈与税）に値あり', [96]),
    ('oubo', {**r('oubo', X5, torokuNo=M2, uketukeNo='1'), **{k: v for k, v in X5_OB.items() if k.startswith(('skill', 'tyosyo', 'sodan'))}},
     'No.50：従事可能日 必須で応募明細なし', [50]),
    ('oubo', {**r('oubo', X5, torokuNo=M3, uketukeNo='2'), **{k: v for k, v in X5_OB.items() if k.startswith(('skill', 'tyosyo', 'sodan'))},
              'skillSyotoku': '3'}, 'No.53：スキル 入力不可で入力あり', [53]),
    ('oubo', {**r('oubo', X5, torokuNo=M4, uketukeNo='3'), **{k: v for k, v in X5_OB.items() if k.startswith(('skill', 'tyosyo', 'sodan'))},
              'sodanKamoku': '所得税'}, 'No.54：相談科目 入力不可で入力あり', [54]),
    ('ouboMeisai', r('ouboMeisai', X5, torokuNo=M3, jujiKanoBi='20261114'), '（No.53 の応募明細。エラーなし）', []),
    ('ouboMeisai', r('ouboMeisai', X5, torokuNo=M4, jujiKanoBi='20261114'), '（No.54 の応募明細。エラーなし）', []),
    ('ouboMeisai', r('ouboMeisai', X1, torokuNo=M_NONE, jujiKanoBi='20261105', syuryoJikoku='1200'), 'No.58：登録番号がない', [58]),
    ('ouboMeisai', r('ouboMeisai', X1, torokuNo=M6, jujiKanoBi='20261105', syuryoJikoku='1200'), 'No.59：応募がない', [59]),
    ('ouboMeisai', r('ouboMeisai', X1, torokuNo=M1, jujiKanoBi='20261120'), 'No.60：同じ日の明細がない', [60]),
    ('ouboMeisai', r('ouboMeisai', X1, torokuNo=M1, jujiKanoBi='20261105', syuryoJikoku='1200'), 'No.61：既存の応募明細', [61]),
    ('ouboMeisai', r('ouboMeisai', X1, torokuNo=M1, jujiKanoBi='20261104'), 'No.62：同じ日に既存の割当あり', [62]),
    ('wariate', r('wariate', X1, torokuNo=M2, jujiNengapi='20261113'), '（No.39 の割当 1。No.72）', [72]),
    ('wariate', r('wariate', X1, torokuNo=M3, jujiNengapi='20261113'), '（No.39 の割当 2。No.72）', [72]),
    ('wariate', r('wariate', X1, torokuNo=M_NONE, jujiNengapi='20261107'), 'No.66：登録番号がない', [66]),
    ('wariate', r('wariate', X1, torokuNo=M5, jujiNengapi='20261107'), 'No.67：懲戒処分（業務停止）', [67]),
    ('wariate', r('wariate', X1, torokuNo=M2, jujiNengapi='20261107'), 'No.68：既存の割当（同じ日・時間帯）', [68]),
    ('wariate', r('wariate', X1, torokuNo=M3, jujiNengapi='20261121'), 'No.69：同じ日の明細がない', [69]),
    ('wariate', r('wariate', X1, torokuNo=M6, jujiNengapi='20261106'), 'No.70：他の事業（9980002）に既存の割当', [70]),
    ('wariate', r('wariate', X1, torokuNo=M7, jujiNengapi='20261106'), 'No.71：他の事業（9980002）に既存の実績', [71]),
    ('wariate', r('wariate', X1, torokuNo=M3, jujiNengapi='20261104'), 'No.72：募集人数 1 に既存の割当 1 件', [72]),
    ('wariate', r('wariate', X1, torokuNo=M4, jujiNengapi='20261107', jujiFlag='1'), 'No.73：従事フラグ 1 で実績なし', [73]),
    ('wariate', r('wariate', X1, torokuNo=M2, jujiNengapi='20261105', kaisiJikoku='1300', wariFlag='1', kakuteiFlag='0'),
     'No.74：従事フラグ 0 で既存の実績あり', [74]),
    ('wariate', r('wariate', X1, torokuNo=M8, jujiNengapi='20261106'), 'No.70（取込データ）：同じ日に 9980002 の割当（次の行）', [70]),
    ('wariate', r('wariate', X2, torokuNo=M8, jujiNengapi='20261106'), 'No.70（取込データ）：同じ日に 9980001 の割当（前の行）', [70]),
    ('jisseki', r('jisseki', X1, torokuNo=M_NONE, jujiNengapi='20261107'), 'No.86：登録番号がない', [86]),
    ('jisseki', r('jisseki', X1, torokuNo=S2, jujiNengapi='20261107', zeirisiKubun='7'), 'No.87：法人の相談員に 7（個人）', [87]),
    ('jisseki', r('jisseki', X1, torokuNo=M4, jujiNengapi='20261106', zeirisiKubun='4', oyaNo=S_NONE), 'No.88：親税理士番号がない', [88]),
    ('jisseki', r('jisseki', X1, torokuNo=M3, jujiNengapi='20261107', zeirisiKubun='2', hojinNo='990001', hojinEdaban='002',
                  syakinGensen='0'), 'No.89：法人番号・枝番がない', [89]),
    ('jisseki', r('jisseki', X1, torokuNo=M8, jujiNengapi='20261107', ginkoCode='9902'), 'No.90：銀行コードがない', [90]),
    ('jisseki', r('jisseki', X1, torokuNo=M2, jujiNengapi='20261105', kaisiJikoku='1300'), 'No.91：既存の実績（同じ日・時間帯）', [91]),
    ('jisseki', r('jisseki', X1, torokuNo=M3, jujiNengapi='20261122'), 'No.92：同じ日の明細がない', [92]),
    ('jisseki', r('jisseki', X1, torokuNo=M7, jujiNengapi='20261106'), 'No.93：他の事業（9980002）に既存の実績', [93]),
    ('jisseki', r('jisseki', X1, torokuNo=M6, jujiNengapi='20261106'), 'No.94：他の事業（9980002）に既存の割当', [94]),
    ('jisseki', r('jisseki', X1, torokuNo=M3, jujiNengapi='20261106'), 'No.93（取込データ）：同じ日に 9980002 の実績（次の行）', [93]),
    ('jisseki', r('jisseki', X2, torokuNo=M3, jujiNengapi='20261106'), 'No.93（取込データ）：同じ日に 9980001 の実績（前の行）', [93]),
    ('jisseki', r('jisseki', X1, torokuNo=M4, jujiNengapi='20261108', zeirisiKubun='4', oyaNo=M2),
     'No.97：親税理士番号（8810002）が会員の親税理士登録番号（8810001）と不一致', [97]),
]


def main(out_dir):
    for sub in ('e2e_ok', 'e2e_ng'):
        os.makedirs(os.path.join(out_dir, sub), exist_ok=True)
    for key, _label, name in FILES:
        write_csv(os.path.join(out_dir, 'e2e_ok', name), [header(key)] + [to_line(key, row) for row in OK_ROWS[key]])

    lines_by_file = {key: [header(key)] for key, _l, _n in FILES}
    expected = []
    for key, row, desc, checks in NG_CASES:
        lines_by_file[key].append(to_line(key, row))
        result = '・'.join(f'No.{c}' for c in checks) if checks else 'エラーなし'
        expected.append(f'- {key} {len(lines_by_file[key])}行目（{row["jigyoNo"]}）：{desc} → {result}')
    for key, _label, name in FILES:
        write_csv(os.path.join(out_dir, 'e2e_ng', name), lines_by_file[key])

    total = sum(len(c) for _k, _r, _d, c in NG_CASES)
    with open(os.path.join(out_dir, 'expected_e2e.md'), 'w', encoding='utf-8') as f:
        f.write('# 結合テスト（e2e）の期待結果\n\n'
                '> 前提：scripts/juj-csv/apex/e2e/juj_csv_e2e_insert.apex で既存データを登録済み。取込ユーザ：システム管理者（事務局ユーザ）。'
                '6 ファイルすべてチェックありで取り込む。行番号は見出し行を 1 行目とする\n\n'
                + OK_EXPECTED +
                f'\n## e2e_ng（整合性チェックのエラー。何も登録されない）\n\n'
                f'- 画面：「対象ファイルにエラーが見つかりました。」（SYSTEM-6105）、ポップアップ「エラーが {total} 件見つかりました。」\n'
                + '\n'.join(expected) + '\n')
    print(f'作成しました：{os.path.abspath(out_dir)}（e2e_ng のエラー {total} 件）')


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data'))
