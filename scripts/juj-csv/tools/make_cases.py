#!/usr/bin/env python3
"""
単体テスト仕様書「48」のケースごとのデータを作成する（ok・e2e_ok・件数測定データを元に、ケースに必要な部分だけ変更）
  python3 make_cases.py [出力フォルダ] [--folders]      （既定：../data/cases。--folders：件数上限・大量データも zip にせずフォルダで出力）
出力
  小さいデータ：cases/<ケースNo.>/（取り込むファイルのみ。ほかのファイルは「48-2」の指定どおり ok・e2e_ok 等を使う）
  件数上限・大量データ：cases/<ケースNo.>.zip（6 ファイル。org のデータは不要。7-6 のみ juj_csv_vol_setup.apex が必要）
  一覧：cases/README.md
"""
import os
import shutil
import sys
import zipfile

import make_e2e
import make_testdata
import make_volume
from make_testdata import FILES, header, to_line, write_csv

FILE_NAME = {key: name for key, _label, name in FILES}
TAISYO = ['taisyoSyotoku', 'taisyoHojin', 'taisyoSisan', 'taisyoSyohi', 'taisyoKaisyaho', 'taisyoZaimu', 'taisyoJoto', 'taisyoZoyo']

CASES = []  # (ケースNo., 内容)
FOLDERS = '--folders' in sys.argv  # 件数上限・大量データを zip にせずフォルダで出力する


def write_files(folder, rows_by_key):
    os.makedirs(folder, exist_ok=True)
    for key, rows in rows_by_key.items():
        write_csv(os.path.join(folder, FILE_NAME[key]), [header(key)] + [r if isinstance(r, str) else to_line(key, r) for r in rows])


def short_line(key, row):
    """列が 1 つ足りない行（ファイル内チェック No.5 で止めるため）"""
    return to_line(key, row).rsplit(',', 1)[0]


def small(out, case_no, desc, rows_by_key):
    write_files(os.path.join(out, case_no), rows_by_key)
    CASES.append((case_no, desc))


def volume(out, case_no, desc, params, t=1, edit=None):
    rows, _members = make_volume.build(*params, t=t)
    lines = {key: [to_line(key, r) for r in rows[key]] for key, _l, _n in FILES}
    if edit:
        edit(rows, lines)
    total = sum(len(v) for v in lines.values())
    tmp = os.path.join(out, case_no if FOLDERS else f'_{case_no}')
    os.makedirs(tmp, exist_ok=True)
    paths = []
    for key, _l, name in FILES:
        path = os.path.join(tmp, name)
        write_csv(path, [header(key)] + lines[key])
        paths.append(path)
    if FOLDERS:
        CASES.append((case_no, f'{desc}（合計 {total:,} 行）'))
        return
    with zipfile.ZipFile(os.path.join(out, f'{case_no}.zip'), 'w', zipfile.ZIP_DEFLATED) as z:
        for path in paths:
            z.write(path, os.path.join(case_no, os.path.basename(path)))
    shutil.rmtree(tmp)
    CASES.append((f'{case_no}.zip', f'{desc}（合計 {total:,} 行）'))


def main(out):
    if os.path.isdir(out):
        shutil.rmtree(out)
    os.makedirs(out)
    ok = make_testdata.OK_ROWS
    e2e = make_e2e.OK_ROWS

    # ---------- 3. ファイル内チェック（org のデータ不要。指定のファイルだけ取り込む）----------
    j = ok['jigyo'][0]
    small(out, '3-10', '01 のみ。No.11 旅費規程：2 行目 交通費額 1000（エラー）、3 行目 0・4 行目 空（エラーなし）', {'jigyo': [
        {**j, 'kotuhiHoho': '5', 'kotuhigaku': '1000'},
        {**j, 'jigyoNo': '0000011', 'kotuhiHoho': '5', 'kotuhigaku': '0'},
        {**j, 'jigyoNo': '0000012', 'kotuhiHoho': '5', 'kotuhigaku': ''},
    ]})
    small(out, '3-13', '01 のみ。No.95：スキル 必須・任意とも 0 で対象税目がすべて 0（エラーなし）', {'jigyo': [
        {**j, 'hisuSkill': '0', 'niniSkill': '0', **{k: '0' for k in TAISYO}},
    ]})
    o = ok['oubo']
    small(out, '3-20', '03 のみ。No.41：連絡先の形式（03-1234-5678・090-1234-5678・0120-123-456・12345-1-2345。エラーなし）', {'oubo': [
        {**o[0], 'kotei': '03-1234-5678', 'keitai': '090-1234-5678', 'fax': ''},
        {**o[1], 'kotei': '12345-1-2345', 'keitai': '', 'fax': '0120-123-456'},
    ]})
    js = ok['jisseki'][1]
    small(out, '3-24', '06 のみ。No.76：相談員 9654321 で 税理士区分 7（2 行目）・8（3 行目、謝金源泉税額 0）（エラーなし）', {'jisseki': [
        {**js, 'torokuNo': '9654321', 'zeirisiKubun': '7', 'hojinNo': '', 'hojinEdaban': ''},
        {**js, 'torokuNo': '9654321', 'zeirisiKubun': '8', 'hojinNo': '', 'hojinEdaban': '', 'syakinGensen': '0',
         'kaisiJikoku': '1300', 'syuryoJikoku': '1700'},
    ]})
    js0 = ok['jisseki'][0]
    nobank = {'syakinHoho': '3', 'kotuhiHoho': '3', 'ginkoCode': '', 'sitenCode': '', 'furikomiSyubetu': '', 'kozaNo': '', 'kozaMeigi': ''}
    small(out, '3-26', '06 のみ。No.79：支払方法は振込以外・振込先すべて空で、口座指定＝1（2 行目。エラー 5 件）・0（3 行目。エラーなし）', {'jisseki': [
        {**js0, **nobank, 'kozaSitei': '1'},
        {**js0, **nobank, 'kozaSitei': '0', 'kaisiJikoku': '1300', 'syuryoJikoku': '1700'},
    ]})
    jg0 = ok['jigyo'][0]
    small(out, '3-27', '01 のみ。囲み文字（A-9）：2 行目は 従事事業名 をダブルクォートで囲みカンマ・「""」を含む（エラーなし。値は CSV,テスト "事業"）、3 行目は囲みが閉じていない（No.5）', {'jigyo': [
        {**jg0, 'jigyoName': '"CSV,テスト ""事業"""'},
        {**jg0, 'jigyoNo': '9990009', 'jigyoName': '"閉じていない'},
    ]})

    # ---------- 4. 整合性チェック（前提：juj_csv_e2e_insert.apex）----------
    w = {**make_e2e.WB, 'jigyoNo': '9980001', 'basyoNo': 'C000000001', 'nendo': '2026', 'torokuNo': '8810005'}
    small(out, '4-11', '05 のみ。前提：juj_csv_case_4-11.apex（8810005 の懲戒処分を 2026/11/01～11/06 に変更）。'
                       '2 行目 11/06（終了日。エラー）、3 行目 11/07（翌日。エラーなし）',
          {'wariate': [{**w, 'jujiNengapi': '20261106'}, {**w, 'jujiNengapi': '20261107'}]})

    # ---------- 6. 登録（前提：juj_csv_e2e_insert.apex。登録後は juj_csv_e2e_delete_registered.apex）----------
    def e2e_copy(edit_jigyo=None, edit_row=None, keys=None):
        result = {}
        for key, _l, _n in FILES:
            if keys and key not in keys:
                continue
            rows = []
            for r in e2e[key]:
                if keys and r['jigyoNo'] != '9980001':
                    continue
                r = dict(r)
                if key == 'jigyo' and edit_jigyo:
                    r.update(edit_jigyo)
                if edit_row and r['jigyoNo'] == '9980011' and key in edit_row:
                    r.update(edit_row[key])
                rows.append(r)
            result[key] = rows
        return result

    small(out, '6-4', '6 ファイル。e2e_ok の 9980011 の省略可の項目を空（内税・外税、インターネット募集区分、応募時必須入力項目フラグ（曜日・可能日・希望日数）、'
                      '応募の曜日フラグ、割当の追加フラグ、実績の謝金源泉税額・調整金額・振込額）',
          e2e_copy(edit_jigyo={'syakinZei': '', 'kotuhiZei': '', 'netKubun': '', 'hisuYobi': '', 'hisuKanoHi': '', 'hisuKiboNisu': ''},
                   edit_row={'oubo': {k: '' for k in ('yobiSun', 'yobiMon', 'yobiTue', 'yobiWed', 'yobiThu', 'yobiFri', 'yobiSat')},
                             'wariate': {'tuikaFlag': ''},
                             'jisseki': {'syakinGensen': '', 'tyoseiKingaku': '', 'furikomigaku': ''}}))
    small(out, '6-5', '6 ファイル。e2e_ok の 9980011 の対象税目 法人税＝0・資産税＝空、応募の スキル（法人税）・（資産税）を空',
          e2e_copy(edit_jigyo={'taisyoHojin': '0', 'taisyoSisan': ''},
                   edit_row={'oubo': {'skillHojin': '', 'skillSisan': ''}}))
    small(out, '6-12', '02～06 のみ（01 なし）。e2e_ok の 9980001（既存の事業）の行だけ',
          e2e_copy(keys=['meisai', 'oubo', 'ouboMeisai', 'wariate', 'jisseki']))

    # ---------- 2. 件数上限（org のデータ不要）----------
    def pad_ouboMeisai(count):
        def edit(rows, lines):
            first = rows['ouboMeisai'][0]
            lines['ouboMeisai'] += [to_line('ouboMeisai', first)] * count + [short_line('ouboMeisai', first)]
        return edit

    def short_jigyo(rows, lines):
        lines['jigyo'].append(short_line('jigyo', rows['jigyo'][0]))

    volume(out, '2-8', '1 事業 6,026 行（No.5-3 エラー）', (1, 30, 55, 3, 1))
    volume(out, '2-9-1', '1 事業 6,000 行（vol_1J6000 の 04 に 82 行＋列不足の 1 行。上限エラーなし → No.5 等でファイル内チェックのエラー）',
           (1, 30, 54, 3, 1), edit=pad_ouboMeisai(82))
    volume(out, '2-9-2', '1 事業 6,001 行（2-9-1 に 1 行追加。No.5-3 エラー）', (1, 30, 54, 3, 1), edit=pad_ouboMeisai(83))
    volume(out, '2-10', '21 事業 × 5,917 行（No.5-2 エラー。No.5-3 なし）', (21, 30, 54, 3, 1))
    volume(out, '2-11', 'vol_20J6000 の 01 に列不足の 1 行（上限エラーなし → No.5 のエラー 1 件）', (20, 30, 54, 3, 1), edit=short_jigyo)
    volume(out, '2-12', '2 事業 × 6,026 行（No.5-3 エラーが 2 事業分）', (2, 30, 55, 3, 1))

    # ---------- 7. 大量データ（前提：juj_csv_vol_setup.apex（会員 500 人））----------
    volume(out, '7-6', 'vol_S を 1 日 3 時間帯（0900-1140・1140-1420・1420-1700）', (20, 15, 5, 3, 1), t=3)

    with open(os.path.join(out, 'README.md'), 'w', encoding='utf-8') as f:
        f.write('# 単体テスト ケース別データ（「48」「48-2」）\n\n'
                '`make_cases.py` で作成。ok・e2e_ok・件数測定データ（make_volume.py）を元に、ケースに必要な部分だけ変更したもの。\n\n'
                '| ケース | 内容 |\n|---|---|\n' + ''.join(f'| {c} | {d} |\n' for c, d in CASES))
    for c, d in CASES:
        print(c, d)


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if a != '--folders']
    main(args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data', 'cases'))
