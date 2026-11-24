#!/usr/bin/env python3
"""
従事事業CSV登録 件数（性能）測定用の CSV 作成ツール
  python3 make_volume.py [--jigyo N] [--days D] [--per-day P] [--days-per-person K] [--extra-kano E] [--name 名前] [出力フォルダ]
  python3 make_volume.py --preset S|M|L|1J3000|1J6000|300J10|20J6000|ALL      （下の PRESETS。出力：out/vol_<名前>/）

前提：org に scripts/apex/juj_csv_vol_setup.apex でマスタ・会員を登録しておく（会員数は出力の「必要な会員数」以上）
データの形（すべて新しい事業。整合性チェックのエラーなし → 登録まで成功する）
  従事事業：N 件（従事場所 C000000081・支部 981 で共通、従事事業No. 9970001～）
  明細    ：事業ごとに D 日（2026/12/01 から連続）、募集人数 P、9:00～17:00
  応募    ：事業ごとに ceil(D/K)×P 人（1 人は連続する K 日に従事。従事者は事業をまたいで重複しない）
  応募明細：従事する K 日＋次の E 日（事業の実施日の範囲内）
  割当    ：1 日 P 人（確定フラグ 1・従事フラグ 1）
  実績    ：割当と同じ（従事事業割当は登録時に紐付く）
係数は「34 取込データ量の見積り」（明細 1 日 5 人、1 人 3 日従事、応募明細は従事日の 1.5 倍）に合わせた
キー（juj_csv_vol_*.apex と同じ）
  従事事業No. 9970001～9979999、登録番号 8830000～8849999（末尾 9 を除く。会員のみ）、従事場所No. C000000081、
  支部コード 981、銀行コード 9801・支店コード 981
"""
import argparse
import datetime
import os
import zipfile

from make_testdata import BASE, FILES, header, to_line, write_csv

NENDO = '2026'
JIGYO_NO_START = 9970001
BASYO_NO = 'C000000081'
SIBU_CODE = '981'
START_DATE = datetime.date(2026, 12, 1)

PRESETS = {  # 名前: (N, D, P, K, E)
    'S': (20, 15, 5, 3, 1),  # 支部単位の平均程度（約 6 千行）
    'M': (100, 15, 5, 3, 1),  # 中規模の会（約 3 万行）
    'L': (310, 15, 5, 3, 1),  # 最大の会（関東信越）程度（約 9 万行）
    '1J3000': (1, 30, 27, 3, 1),  # 1 事業の行数上限の確認（1 事業 約 3 千行。1 回の登録＝1 トランザクション）
    '1J6000': (1, 30, 55, 3, 1),  # 同上（1 事業 約 6 千行。ガバナ制限に近い想定）
    '300J10': (300, 2, 1, 2, 0),  # 小さい事業が多い取込（本会の補録の想定。1 事業 10 行。登録の呼出しをまとめる効果の確認）
    '20J6000': (20, 30, 55, 3, 1),  # 大きい事業が多い取込（1 事業 約 6 千行 × 20。待ち時間 約 5 分で画面が止まらないかの確認）
}


def member_numbers():
    """登録番号 8830000～8849999（末尾 9 は相談員の番号のため除く）"""
    for n in range(8830000, 8850000):
        if n % 10 != 9:
            yield str(n)


def build(n, d, p, k, e):
    rows = {key: [] for key, _l, _n in FILES}
    numbers = member_numbers()
    blocks = -(-d // k)  # ceil(d / k)
    dates = [(START_DATE + datetime.timedelta(days=i)).strftime('%Y%m%d') for i in range(d)]
    for j in range(n):
        jigyo_no = str(JIGYO_NO_START + j)
        common = {'jigyoNo': jigyo_no, 'basyoNo': BASYO_NO, 'nendo': NENDO}
        rows['jigyo'].append({**BASE['jigyo'], **common, 'jigyoName': f'件数測定 事業{j + 1}', 'sibuCode': SIBU_CODE})
        for day in dates:
            rows['meisai'].append({**BASE['meisai'], **common, 'jisiNengapi': day, 'bosyuNinzu': str(p),
                                   'kaisiJikoku': '0900', 'syuryoJikoku': '1700', 'jisiJikantai': ''})
        uketuke = 0
        for b in range(blocks):
            work_days = list(range(b * k, min((b + 1) * k, d)))
            kano_days = list(range(b * k, min((b + 1) * k + e, d)))
            for _ in range(p):
                no = next(numbers)
                uketuke += 1
                rows['oubo'].append({**BASE['oubo'], **common, 'torokuNo': no, 'uketukeNo': str(uketuke)})
                for i in kano_days:
                    rows['ouboMeisai'].append({**BASE['ouboMeisai'], **common, 'torokuNo': no, 'jujiKanoBi': dates[i]})
                for i in work_days:
                    rows['wariate'].append({**BASE['wariate'], **common, 'torokuNo': no, 'jujiNengapi': dates[i],
                                            'wariFlag': '0', 'kakuteiFlag': '1', 'jujiFlag': '1'})
                    rows['jisseki'].append({**BASE['jisseki'], **common, 'torokuNo': no, 'jujiNengapi': dates[i],
                                            'ginkoCode': '9801', 'sitenCode': '981'})
    members = n * blocks * p
    return rows, members


def write(out_dir, name, params):
    n, d, p, k, e = params
    rows, members = build(n, d, p, k, e)
    folder = os.path.join(out_dir, f'vol_{name}')
    os.makedirs(folder, exist_ok=True)
    paths = []
    for key, _label, file_name in FILES:
        path = os.path.join(folder, file_name)
        write_csv(path, [header(key)] + [to_line(key, r) for r in rows[key]])
        paths.append(path)
    counts = {key: len(rows[key]) for key, _l, _n in FILES}
    total = sum(counts.values())
    summary = (f'# 件数測定データ vol_{name}\n\n'
               f'- パラメータ：事業 {n}、実施日 {d} 日、1 日 {p} 人、1 人 {k} 日従事、応募明細 ＋{e} 日\n'
               f'- 行数：' + '、'.join(f'{key} {c:,}' for key, c in counts.items()) + f'（合計 {total:,}）\n'
               f'- 必要な会員数：{members:,}（juj_csv_vol_setup.apex の MEMBERS 以上）\n'
               f'- 従事事業No.：{JIGYO_NO_START}～{JIGYO_NO_START + n - 1}\n'
               )
    with open(os.path.join(folder, 'summary.md'), 'w', encoding='utf-8') as f:
        f.write(summary)
    with zipfile.ZipFile(os.path.join(out_dir, f'vol_{name}.zip'), 'w', zipfile.ZIP_DEFLATED) as z:
        for path in paths + [os.path.join(folder, 'summary.md')]:
            z.write(path, os.path.join(f'vol_{name}', os.path.basename(path)))
    print(f'vol_{name}：合計 {total:,} 行（' + '、'.join(f'{key} {c:,}' for key, c in counts.items()) + f'）、必要な会員数 {members:,}')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('out', nargs='?', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
    ap.add_argument('--preset', choices=list(PRESETS) + ['ALL'])
    ap.add_argument('--jigyo', type=int, default=20)
    ap.add_argument('--days', type=int, default=15)
    ap.add_argument('--per-day', type=int, default=5)
    ap.add_argument('--days-per-person', type=int, default=3)
    ap.add_argument('--extra-kano', type=int, default=1)
    ap.add_argument('--name', default='custom')
    a = ap.parse_args()
    if a.preset:
        for name in (PRESETS if a.preset == 'ALL' else [a.preset]):
            write(a.out, name, PRESETS[name])
    else:
        write(a.out, a.name, (a.jigyo, a.days, a.per_day, a.days_per_person, a.extra_kano))


if __name__ == '__main__':
    main()
