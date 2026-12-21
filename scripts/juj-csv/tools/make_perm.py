#!/usr/bin/env python3
"""
従事事業CSV登録 権限テスト（「48」8 章）用の CSV 作成ツール
  python3 make_perm.py [出力フォルダ（省略時は ../data）] [--sibu 支部ユーザの支部コード（省略時は 971）]

前提：org に apex/e2e/juj_csv_e2e_insert.apex → apex/perm/juj_csv_perm_insert.apex を実行しておく
取込ユーザ：--sibu の支部の支部ユーザ（perm_insert.apex の USER_SIBU_ID の支部の支部コード）
支部コード が入るのは perm_1・perm_2 の 従事事業 のみ（他は 従事場所No.）。支部コードを変えた場合は作り直す
出力（Shift_JIS・CRLF・見出し行あり。列は make_testdata.py と同じ）
  perm/perm_1_jigyo/      8-1：新規の事業の 自支部チェック（No.20）
  perm/perm_2_jigyo_ok/   8-2・8-5：支部ユーザ操作 を取り込まない・作成支部コード（登録まで成功）
  perm/perm_3_child/      8-3・8-4・8-7：既存の事業 ア～オ への登録権限（No.26・27）、他事業の割当（No.70）
  perm/perm_4_child_ok/   8-4・8-6：ア・イ への登録、他支部の会員（登録まで成功）
  expected_perm.md        各行の期待結果
"""
import os
import sys

from make_e2e import r, M1, M2, M3, M4, M6, M7, M8
from make_testdata import FILES, header, to_line, write_csv

SIBU = sys.argv[sys.argv.index('--sibu') + 1] if '--sibu' in sys.argv else '971'  # 取込ユーザの支部（S）
OTHER = '971' if SIBU == '972' else '972'  # 他支部（O）
CU = 'C000000005'  # 取込ユーザの支部の従事場所（perm_insert.apex で作成）
CO = 'C000000003' if OTHER == '972' else 'C000000001'  # 他支部の従事場所（e2e）
# 既存の事業（perm_insert.apex）：取込ユーザから見た ア～オ と、明細のある日
A, I, U, E, O = ('9980061', CU), ('9980062', CU), ('9980063', CO), ('9980064', CU), ('9980065', CU)
DAY = {A: '20261120', I: '20261121', U: '20261122', E: '20261123', O: '20261124'}
NAME = {A: f'ア 作成＝{SIBU}', I: f'イ 作成＝本会・可能・支部 {SIBU}', U: f'ウ 作成＝本会・可能・支部 {OTHER}（従事場所 {CO}）',
        E: 'エ 作成＝本会・不可', O: f'オ 作成＝{OTHER}（他支部）'}
M_OTHER = '8810061'  # 他支部（O）の会員（perm_insert.apex）

# (ファイル, 行, 説明, 支部ユーザ 971 の期待（No.）, 事務局ユーザの期待（No.）)
CASES = {
    'perm_1_jigyo': [
        ('jigyo', r('jigyo', ('9980071', CU), jigyoName='権限 新規 自支部', sibuCode=SIBU, sibuUserSosa=''), f'8-1：支部コード {SIBU}（自支部）', [], [17]),
        ('jigyo', r('jigyo', ('9980072', CO), jigyoName='権限 新規 他支部', sibuCode=OTHER), f'8-1：支部コード {OTHER}（他支部）', [20], []),
    ],
    'perm_2_jigyo_ok': [
        ('jigyo', r('jigyo', ('9980073', CU), jigyoName='権限 新規 可能', sibuCode=SIBU, sibuUserSosa='1'), '8-2：支部ユーザ操作＝1（可能）→ 取り込まず 2（不可）で登録', [], []),
        ('jigyo', r('jigyo', ('9980074', CU), jigyoName='権限 新規 空', sibuCode=SIBU, sibuUserSosa=''), '8-2：支部ユーザ操作＝空 → No.17 にならず 2（不可）で登録', [], [17]),
    ],
    'perm_3_child': [],
    'perm_4_child_ok': [
        ('meisai', r('meisai', A, jisiNengapi='20261211'), 'ア：明細', [], []),
        ('oubo', r('oubo', A, torokuNo=M6, uketukeNo='2'), 'ア：応募', [], []),
        ('oubo', r('oubo', A, torokuNo=M_OTHER, uketukeNo='3'), '8-6：ア：他支部の会員の応募', [], []),
        ('ouboMeisai', r('ouboMeisai', A, torokuNo=M6, jujiKanoBi=DAY[A]), 'ア：応募明細', [], []),
        ('ouboMeisai', r('ouboMeisai', A, torokuNo=M_OTHER, jujiKanoBi=DAY[A]), '8-6：ア：他支部の会員の応募明細', [], []),
        ('wariate', r('wariate', A, torokuNo=M7, jujiNengapi=DAY[A], wariFlag='1', kakuteiFlag='0'), 'ア：割当', [], []),
        ('wariate', r('wariate', A, torokuNo=M_OTHER, jujiNengapi=DAY[A], jujiFlag='1'), '8-6：ア：他支部の会員の割当（実績あり・従事フラグ 1）', [], []),
        ('wariate', r('wariate', I, torokuNo=M7, jujiNengapi=DAY[I], wariFlag='1', kakuteiFlag='0'), 'イ：割当（本会作成・可能・自支部）', [], []),
        ('jisseki', r('jisseki', A, torokuNo=M8, jujiNengapi=DAY[A]), 'ア：実績', [], []),
        ('jisseki', r('jisseki', A, torokuNo=M_OTHER, jujiNengapi=DAY[A]), '8-6：ア：他支部の会員の実績', [], []),
        ('jisseki', r('jisseki', I, torokuNo=M8, jujiNengapi=DAY[I]), 'イ：実績（本会作成・可能・自支部）', [], []),
    ],
}

# perm_3_child：ア～オ に 明細・応募・応募明細・割当・実績 を 1 行ずつ
for i, x in enumerate((A, I, U, E, O)):
    kid = [27] if x != A else []                       # 明細・応募・応募明細：自支部作成（ア）以外は不可
    wj = [27] if x not in (A, I) else []               # 割当・実績：ア と イ（本会作成・可能・自支部）のみ可
    c26 = [26] if x == U else []                        # 他支部の従事場所
    rows = [
        ('meisai', r('meisai', x, jisiNengapi=f'202612{i + 1:02d}'), '明細', c26 + kid),
        ('oubo', r('oubo', x, torokuNo=M1, uketukeNo='1'), '応募', c26 + kid),
        ('ouboMeisai', r('ouboMeisai', x, torokuNo=M1, jujiKanoBi=DAY[x]), '応募明細', c26 + kid),
        ('wariate', r('wariate', x, torokuNo=M2, jujiNengapi=DAY[x], wariFlag='1', kakuteiFlag='0'), '割当', c26 + wj),
        ('jisseki', r('jisseki', x, torokuNo=M3, jujiNengapi=DAY[x]), '実績', c26 + wj),
    ]
    CASES['perm_3_child'] += [(k, row, f'8-4：{NAME[x]}：{d}', exp, []) for k, row, d, exp in rows]
CASES['perm_3_child'].append(
    ('wariate', r('wariate', A, torokuNo=M4, jujiNengapi='20261125'), '8-7：ア：ウ（他支部の事業）に同じ日の割当がある会員', [70], [70]))


def no_text(checks):
    return '・'.join(f'No.{c}' for c in checks) if checks else 'エラーなし'


def main(out_dir):
    base = os.path.join(out_dir, 'perm')
    md = ['# 権限テスト（「48」8 章）の期待結果', '',
          f'> 前提：e2e_insert → perm_insert（USER_SIBU_ID＝支部 {SIBU} の Account ID）を実行済み。取込ユーザ：支部 {SIBU} の支部ユーザ（参考として事務局ユーザの結果も記載）。'
          'フォルダ内のファイルをすべてチェックありで取り込む。行番号は見出し行を 1 行目とする。',
          '> エラーが 1 件でもあると何も登録されない。perm_2・perm_4 は登録まで成功する（やり直しは perm_delete → perm_insert）。',
          f'> 支部ユーザに 従事場所 {CO}（支部 {OTHER}）が見えない場合、ウ の行・perm_1 の 3 行目は No.26・23 の代わりに No.22・28（従事場所 存在）になる（共有設定による）。'
          f'{CU} が見えない場合は perm_insert の OWNER_ID に支部ユーザを指定する。', '']
    for folder, cases in CASES.items():
        os.makedirs(os.path.join(base, folder), exist_ok=True)
        lines = {}
        md += [f'## {folder}', '', f'| ファイル | 行 | 事業 | 内容 | 支部ユーザ（{SIBU}）| 事務局ユーザ |', '|---|---|---|---|---|---|']
        for key, row, desc, exp_sibu, exp_jim in cases:
            lines.setdefault(key, [header(key)]).append(to_line(key, row))
            md.append(f'| {key} | {len(lines[key])} | {row["jigyoNo"]} | {desc} | {no_text(exp_sibu)} | {no_text(exp_jim)} |')
        md.append('')
        for key, _label, name in FILES:
            if key in lines:
                write_csv(os.path.join(base, folder, name), lines[key])
    md += ['## 登録後の確認（perm_2・perm_4）', '',
           f'- perm_2：9980073・9980074 の 作成支部コード＝{SIBU}、支部ユーザ操作＝2（不可）、所有者＝取込ユーザ（8-2・8-5）',
           '- perm_4：ア 9980061 に 明細 1・応募 2・応募明細 2・割当 2・実績 2、イ 9980062 に 割当 1・実績 1 が登録される。'
           f'8810061（支部 {OTHER} の会員）も登録される（8-6）', '']
    with open(os.path.join(out_dir, 'expected_perm.md'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(md))
    print(f'作成しました：{os.path.abspath(base)}（支部ユーザの支部コード {SIBU}、他支部 {OTHER}）')


if __name__ == '__main__':
    args = [a for i, a in enumerate(sys.argv[1:], 1) if a != '--sibu' and sys.argv[i - 1] != '--sibu']
    main(args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data'))
