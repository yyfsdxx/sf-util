/**
 * 従事事業CSV登録（ファイル一括登録）
 * ※ 1 ファイルに以下の部品をまとめている：メッセージ／コード変換表／ファイルレイアウト／CSV の読込／
 *   エラーの収集・出力／ファイル内チェック／事業単位の整理／整合性チェック／画面（コンポーネント）。後で差し替える部品は見出しで区切っている。
 * 処理の流れ（設計書「31」前提 4）：
 *   登録ボタン → ファイル単位のチェック（No.1～3、画面に表示）→ 確認ダイアログ
 *   → ファイルの読込（No.4・読込不可、画面に表示）→ 件数上限（No.5-2・5-3、画面に表示）→ ファイル内チェック（ログに出力）
 *   → ② 事業単位の整理 → ③④ 整合性チェック（ログに出力）→ ⑤ 事業単位の登録（設計書「32-2」）
 * ※ 行単位のエラーはコンソールログに出力し、ポップアップ・エラーログ（ダウンロード）で知らせる。画面には SYSTEM-6105（登録時は WLP029-0032）を表示する【要確認 F-8】
 */
import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLoginUserInfo from '@salesforce/apex/Juj_JigyoCsvCheckController.getLoginUserInfo';
import checkCategory2 from '@salesforce/apex/Juj_JigyoCsvCheckController.checkCategory2';
import registerJigyo from '@salesforce/apex/Juj_JigyoCsvRegisterController.registerJigyo';

// ============================================================
// メッセージ
// ============================================================
/**
 * 従事事業CSV登録 メッセージ
 * 現行のメッセージ ID・文言（設計書「30」）。xxxxx・yyyyy・zzzzz は置換文字、[ ] は文言の一部。
 * 【要確認 C-8】新システムでのメッセージの管理方法が決まったら、この部分だけを差し替える。
 */
const TEMPLATES = {
    'WLP029-0001': '対象ファイルをチェックしてください。',
    'WLP029-0002': '[xxxxx] ファイルを選択してください。',
    'WLP029-0003': '[従事事業No] と [従事場所No] と [実施年度] がファイル内で重複しています。',
    'WLP029-0004': '[従事事業No] と [従事場所No] と [実施年度] と [xxxxx] がファイル内で重複しています。',
    'WLP029-0005': '[従事事業No] と [従事場所No] と [実施年度] と [xxxxx] と [yyyyy] がファイル内で重複しています。',
    'WLP029-0006': '[従事事業No] と [従事場所No] と [実施年度] は既に登録されています。',
    'WLP029-0007': '[従事事業No] と [従事場所No] と [実施年度] と [xxxxx] は既に登録されています。',
    'WLP029-0008': '[従事事業No] と [従事場所No] と [実施年度] と [xxxxx] と [yyyyy] は既に登録されています。',
    'WLP029-0009': '[xxxxx] と [yyyyy] が一致しません。',
    'WLP029-0010': '[支部コード] が「xxxxx」の場合、[支部ユーザ操作] は「2（不可）」にしてください。',
    'WLP029-0012': '[xxxxx] と [yyyyy] はいずれかを「zzzzz」にしてください。',
    'WLP029-0013': '[xxxxx] は従事場所マスタに登録されていません。',
    'WLP029-0014': '[xxxxx] は支部マスタに登録されていません。',
    'WLP029-0015': '[xxxxx] の値が不正です。',
    'WLP029-0016': '[xxxxx] は yyyyy 以上を入力してください。',
    'WLP029-0017': '割当確定＋仮割当の人数が [募集人数] を超えます。',
    'WLP029-0018': '[従事可能曜日フラグ（日～土）] のいずれに値を入力してください。',
    // 対象税目フラグ（「42」）により「対象の科目」に変更【要確認】文言（応募画面：スキルは対象のすべての科目を選択してください。）
    'WLP029-0019': '[スキル] の対象の科目すべてに値を入力してください。（[応募時必須入力項目フラグ] が設定されています。）',
    'WLP029-0020': '[xxxxx] は入力しないでください。yyyyy',
    'WLP029-0021': '[xxxxx] が既に登録されています。',
    'WLP029-0022': '[xxxxx] がファイル内に存在します。',
    'WLP029-0023': '[割当明細] の [従事フラグ] は「1（従事済み）」にしてください。',
    'WLP029-0024': 'この事業に対する一括割当を実行中です。しばらくお待ち下さい。（[xxxxx] 開始）',
    'WLP029-0025': '自支部（連）のデータではありません。',
    'WLP029-0026': '[xxxxx] と [yyyyy] はどちらか一方を「zzzzz」にしてください。',
    'WLP029-0027': '[従事済みフラグ] が「1（従事登録済み）」ですが、[事績] が登録されていません。',
    'WLP029-0028': 'この従事に対する登録はできません。',
    'WLP029-0029': '登録番号と会員区分の組み合わせが正しくありません。',
    'WLP029-0030': '懲戒処分により業務停止中、または業務禁止中の会員です。',
    // 以下 3 件は登録（「32-2」）で追加。ID・文言は仮【要確認 C-8】
    'WLP029-0031': '登録できませんでした。（xxxxx）',
    'WLP029-0032': '登録できなかった従事事業があります。（登録済み xxxxx 件、未登録 yyyyy 件）',
    'WLP029-0033': '登録しました。（従事事業 xxxxx 件）',
    // 件数上限（No.5-2・5-3。12/10 決定、「44」）。ID・文言は仮【要確認 C-8】
    'WLP029-0034': '取込データの行数（xxxxx 行）が 1 回に登録できる上限（yyyyy 行）を超えています。ファイルを分けて登録してください。',
    'WLP029-0035': '従事事業（xxxxx）の行数（yyyyy 行）が 1 事業で 1 回に登録できる上限（zzzzz 行）を超えています。この事業のデータは複数回に分けて登録してください。',
    // No.5-4（12/23）。件数の上限値は出さず、必ず登録できる行数を案内する（No.5-3 の 6,000 行と混同しないため）
    'WLP029-0036': '従事事業（xxxxx）は、実績の登録時に登録済みの割当も更新するため、1 回に登録できる件数を超えています。この事業の実績を yyyyy 行以下に分けて登録してください。',
    'SYSTEM-5101': '[xxxxx] を入力してください。',
    'SYSTEM-5102': '[xxxxx] には [yyyyy] のみ入力可能です。zzzzz',
    'SYSTEM-5104': '[xxxxx] の入力範囲が不正です。',
    'SYSTEM-5106': '[xxxxx] の値が不正です。',
    'SYSTEM-5108': '[xxxxx] には [yyyyy] を入力してください。',
    'SYSTEM-6102': '対象ファイルには xxxxx 形式を指定してください。',
    'SYSTEM-6103': '対象ファイルにはデータが存在しません。',
    'SYSTEM-6104': '対象ファイルのフォーマットが不正です。',
    'SYSTEM-6105': '対象ファイルにエラーが見つかりました。',
    'SYSTEM-7001': '無効な [xxxxx] です。',
    'SYSTEM-7002': '[xxxxx] が登録されていません。'
};

// 確認ダイアログ（ToBe の文言）
const CONFIRM_REGISTER = { title: '登録確認', message: 'ファイルを取り込みます。よろしいですか？' };

/**
 * メッセージの文言を作る。置換値を省略した置換文字は空にする【要確認 C-15】
 * @param {string} id メッセージ ID
 * @param {string} [x] xxxxx の置換値
 * @param {string} [y] yyyyy の置換値
 * @param {string} [z] zzzzz の置換値
 */
function getMessage(id, x = '', y = '', z = '') {
    const template = TEMPLATES[id];
    if (template === undefined) {
        return id;
    }
    return template.split('xxxxx').join(x).split('yyyyy').join(y).split('zzzzz').join(z);
}

// ============================================================
// コード変換表
// ============================================================
/**
 * 従事事業CSV登録 コード変換表
 * CSV の値（現行コード）→ 名称。設計書「43」■6 6.1。
 * ・選択リストは API 参照名＝コードのため、登録ではコードをそのまま渡す（toApiValues）。表の値（名称）は参考。
 *   表は No.9 のコード値チェック、チェックボックス（口座指定）の変換に使う。
 * ・ファイル内チェックのコード値チェック（No.9）は、この表にコードがあるかで判定する。
 * ・登録時の変換も、この表（toApiValue）だけを使う。
 * 【要確認 D-54】保持場所が決まるまでここに直接記載する。
 */
const CODE_TABLE = {
    // 事業区分（選択リストの API 参照名＝コード。11/09 org で確認。表示ラベルは「00010_もしもし税金相談室」等）
    jigyoKubun: Object.fromEntries(
        ['001', '002', '003', '004', '005', '015', '006', '007', '008', '009', '010', '011', '012', '013', '014', '021', '031', '032', '033', '034', '999'].map((c) => [c, c])
    ),
    // 謝金支払方法
    syakinHoho: { 0: '謝金無', 1: '振込個人', 2: '振込支部', 3: '現金', 4: '為替' },
    // 謝金単位区分（現行コード種別 0115）
    syakinTani: { 0: '日数単位', 1: '件数単位' },
    // 謝金額内税・外税、交通費額内税・外税（現行コード種別 0090）
    zei: { 0: '外税', 1: '内税' },
    // 交通費支払方法（現行コード種別 0026）
    kotuhiHoho: { 0: '交通費無', 1: '振込個人', 2: '振込支部', 3: '現金', 4: '為替', 5: '旅費規程' },
    // 交通費課税区分（現行コード種別 0027）
    kazei: { 0: '課税無', 1: '課税有' },
    // 支払調書区分（謝金・交通費。現行コード種別 0028・0029）
    tyosyo: {
        24: '相談謝金',
        13: '講演料',
        20: '弁護士報酬',
        21: '司法書士報酬',
        22: '社会保険労務士報酬',
        29: 'その他（２号）',
        19: 'その他（１号）',
        10: '原稿料',
        16: '挿絵料'
    },
    // 応募時必須入力項目フラグ
    hisuFlag: { 0: '省略可', 1: '必須' },
    // 応募時任意入力項目フラグ
    niniFlag: { 0: '禁止', 1: '許可' },
    // インターネット募集区分
    netKubun: { 0: '募集しない', 1: '募集する' },
    // インターネット募集対象
    netTaisyo: { 0: '限定無し', 1: '自支部のみ' },
    // 支部ユーザ操作（現行コード種別 0093）
    sibuUserSosa: { 1: '可能', 2: '不可' },
    // 会員区分（現行コード種別 0010）
    kaiinKubun: { 1: '会員', 2: '非会員' }, // 新オブジェクトに会員区分はない（11/10 本人）。コード値チェック（No.9）と 会員・相談員マスタ のどちらを参照するかの判定（No.45・46）にのみ使う
    // 従事可能曜日フラグ（API 参照名＝コード）
    yobiFlag: { 0: '0', 1: '1' },
    // 従事経験（API 参照名＝コード）
    keiken: { 1: '1', 2: '2' },
    // スキル（値は同じ）
    skill: { 1: '1', 2: '2', 3: '3', 4: '4', 5: '5' },
    // 割当の追加・割当・確定・従事フラグ（API 参照名＝コード。11/09 org で確認）
    wariFlag: { 0: '0', 1: '1' },
    // 税理士区分（グローバル値セット「税理士区分」）。7・8 は相談員（非会員）の区分（D-59）。11/24 選択リストに 7・8 を追加したため登録する。11/24 ラベル変更（4～6 は「補助」、括弧・カナなし）
    zeirisi: {
        1: '開業税理士',
        2: '本店社員',
        3: '支店社員',
        4: '補助開業',
        5: '補助本店',
        6: '補助支店',
        7: '非会員個人',
        8: '非会員法人'
    },
    // 謝金振込先種別（現行コード種別 0121。3 は欠番）
    furikomiSyubetu: { 1: '普通', 2: '当座', 4: '貯蓄預金' },
    // 口座指定（チェックボックス）
    kozaSitei: { 0: false, 1: true },
    // スキルの対象税目フラグ（チェックボックス。0：対象外、1：対象。「42 スキル 対象税目フラグ」）
    taisyo: { 0: false, 1: true }
};

/** コードが変換表にあるか（No.9） */
function isValidCode(codeKey, value) {
    const table = CODE_TABLE[codeKey];
    return table !== undefined && Object.prototype.hasOwnProperty.call(table, value);
}

/** CSV のコードを選択リストの API 参照名に変換する（登録時に使用。空は null） */
function toApiValue(codeKey, value) {
    if (value === '' || value === null || value === undefined) {
        return null;
    }
    return CODE_TABLE[codeKey][value];
}

// ============================================================
// ファイルレイアウト
// ============================================================
/**
 * 従事事業CSV登録 ファイルレイアウト
 * 新機能設計書「別紙_xxxファイルレイアウト」（設計書「26」6・7 章）の列順・桁・必須。
 * ・req：必須（No.6 で判定）。条件付き必須の項目は false とし、各ファイルのチェックで判定する。
 * ・len：桁（No.7）。数値の項目は数字の桁数で判定する。
 * ・type：形式（No.8）。code はコード変換表（CODE_TABLE）のキー（No.9）。
 */

// 形式
const TYPE = {
    TEXT: 'text', // 文字（桁のみチェック）
    NUM: 'num', // 半角数字（番号・コード。マイナス不可）
    SIGNED: 'signed', // 半角数字（金額・人数等。先頭のマイナスを許可し、マイナスは各ファイルの範囲チェックで判定する）
    DECIMAL: 'decimal', // 半角数字（整数 3 桁・小数 2 桁まで。マイナスは SIGNED と同じ）
    DATE: 'date', // YYYYMMDD
    TIME: 'time', // HHmm
    YEAR: 'year', // 半角数字 4 桁
    CODE: 'code', // コード値
    NONE: 'none' // 入力不可（No.81 で判定するため単項目チェックは行わない）
};

const col = (name, label, len, type, options = {}) => ({
    name,
    label,
    len,
    type,
    req: options.req === true,
    code: options.code,
    zeroOk: options.zeroOk === true // コード値チェックで「0」をエラーにしない（各ファイルのチェックで判定する）
});

// 事業キー（全ファイルの先頭 3 列）
// スキルの対象税目フラグ（従事事業）：CSV の項目名・科目（応募のスキル 8 科目と同じ順）
const TAISYO_ZEIMOKU = [
    ['taisyoSyotoku', '所得税'],
    ['taisyoHojin', '法人税'],
    ['taisyoSisan', '資産税'],
    ['taisyoSyohi', '消費税'],
    ['taisyoKaisyaho', '会社法'],
    ['taisyoZaimu', '財務会計'],
    ['taisyoJoto', '譲渡・山林'],
    ['taisyoZoyo', '贈与税']
];

const KEY_COLUMNS = [
    col('jigyoNo', '従事事業No', 7, TYPE.NUM, { req: true }),
    col('basyoNo', '従事場所No', 10, TYPE.TEXT, { req: true }),
    col('nendo', '実施年度', 4, TYPE.YEAR, { req: true })
];

// 従事事業（FLP006、40 列）。スキルの対象税目フラグ 8 列は「応募時任意入力項目フラグ（スキル（5段階））」の後。項目名は 従事事業 の項目の表示ラベル（スキル（所得税）等。11/30 D-68）
const JIGYO = [
    ...KEY_COLUMNS,
    col('jigyoName', '従事事業名', 32, TYPE.TEXT, { req: true }),
    col('jigyoKubun', '事業区分', 3, TYPE.CODE, { req: true, code: 'jigyoKubun' }),
    col('sibuCode', '支部コード', 3, TYPE.NUM, { req: true }),
    col('syakinHoho', '謝金支払方法', 1, TYPE.CODE, { req: true, code: 'syakinHoho' }),
    col('syakinTani', '謝金単位区分', 1, TYPE.CODE, { code: 'syakinTani' }), // 条件付き必須（No.10。入力規則 8）
    col('syakingaku', '謝金額', 12, TYPE.SIGNED), // 条件付き必須（No.10）
    col('syakinZei', '謝金額内税・外税', 1, TYPE.CODE, { code: 'zei' }),
    col('kotuhiHoho', '交通費支払方法', 1, TYPE.CODE, { req: true, code: 'kotuhiHoho' }),
    col('kotuhiKazei', '交通費課税区分', 1, TYPE.CODE, { code: 'kazei' }), // 条件付き必須（No.11。入力規則 12）
    col('kotuhigaku', '交通費額', 12, TYPE.SIGNED), // 条件付き必須（No.11）
    col('kotuhiZei', '交通費額内税・外税', 1, TYPE.CODE, { code: 'zei' }),
    col('tyosyoSyakin', '支払調書区分（謝金）', 2, TYPE.CODE, { code: 'tyosyo', zeroOk: true }), // 条件付き（No.12）
    col('tyosyoSyakinName', '支払調書区分名称（謝金）', 20, TYPE.TEXT),
    col('tyosyoKotuhi', '支払調書区分（交通費）', 2, TYPE.CODE, { code: 'tyosyo', zeroOk: true }), // 条件付き（No.13）
    col('tyosyoKotuhiName', '支払調書区分名称（交通費）', 20, TYPE.TEXT),
    col('biko', '備考', 255, TYPE.TEXT),
    col('hisuYobi', '応募時必須入力項目フラグ（従事可能曜日）', 1, TYPE.CODE, { code: 'hisuFlag' }),
    col('hisuKanoHi', '応募時必須入力項目フラグ（従事可能日）', 1, TYPE.CODE, { code: 'hisuFlag' }),
    col('hisuKiboNisu', '応募時必須入力項目フラグ（希望従事日数）', 1, TYPE.CODE, { code: 'hisuFlag' }),
    col('hisuSkill', '応募時必須入力項目フラグ（スキル（5段階））', 1, TYPE.CODE, { code: 'hisuFlag' }),
    col('niniSkill', '応募時任意入力項目フラグ（スキル（5段階））', 1, TYPE.CODE, { code: 'niniFlag' }),
    ...TAISYO_ZEIMOKU.map(([name, kamoku]) => col(name, `スキル（${kamoku}）`, 1, TYPE.CODE, { code: 'taisyo' })), // 対象税目フラグ。省略時 0（対象外）
    col('niniSkillToki', '応募時任意入力項目フラグ（スキル特記事項）', 1, TYPE.CODE, { code: 'niniFlag' }),
    col('niniTyosyo', '応募時任意入力項目フラグ（主な著書、論文）', 1, TYPE.CODE, { code: 'niniFlag' }),
    col('niniSodan', '応募時任意入力項目フラグ（相談科目）', 1, TYPE.CODE, { code: 'niniFlag' }),
    col('netKubun', 'インターネット募集区分', 1, TYPE.CODE, { code: 'netKubun' }),
    col('netTaisyo', 'インターネット募集対象', 1, TYPE.CODE, { code: 'netTaisyo' }), // 条件付き（No.16）
    // 【要確認 D-34】新レイアウトの列順（38 列目 To、39 列目 From。対象税目フラグ追加前は 30・31 列目）。実際は逆の可能性あり
    col('netKikanTo', 'インターネット募集期間To', 8, TYPE.DATE),
    col('netKikanFrom', 'インターネット募集期間From', 8, TYPE.DATE),
    col('sibuUserSosa', '支部ユーザ操作', 1, TYPE.CODE, { code: 'sibuUserSosa' }) // 事務局ユーザのみ必須（No.17）
];

// 従事事業明細（FLP007、9 列）
const MEISAI = [
    ...KEY_COLUMNS,
    col('jisiNengapi', '実施年月日', 8, TYPE.DATE, { req: true }),
    col('bosyuNinzu', '募集人数', 3, TYPE.SIGNED, { req: true }),
    col('kaisiJikoku', '開始時間', 4, TYPE.TIME), // 省略時は 実施時間帯 から設定（D-55）
    col('syuryoJikoku', '終了時間', 4, TYPE.TIME),
    col('jisiJikantai', '実施時間帯', 255, TYPE.TEXT), // 「HHmm-HHmm:人数」を「;」区切り（No.35）。省略時は 開始・終了時間、なければ 従事場所マスタ（D-55）
    col('biko', '備考', 50, TYPE.TEXT)
];

// 従事事業応募（FLP008、31 列）
const OUBO = [
    ...KEY_COLUMNS,
    col('torokuNo', '登録番号', 7, TYPE.TEXT, { req: true }),
    col('uketukeNo', '受付番号', 10, TYPE.SIGNED, { req: true }),
    col('kaiinKubun', '会員区分', 1, TYPE.CODE, { req: true, code: 'kaiinKubun' }),
    col('yobiSun', '従事可能曜日フラグ（日）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('yobiMon', '従事可能曜日フラグ（月）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('yobiTue', '従事可能曜日フラグ（火）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('yobiWed', '従事可能曜日フラグ（水）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('yobiThu', '従事可能曜日フラグ（木）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('yobiFri', '従事可能曜日フラグ（金）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('yobiSat', '従事可能曜日フラグ（土）', 1, TYPE.CODE, { code: 'yobiFlag' }),
    col('kiboNisu', '希望従事日数', 3, TYPE.SIGNED),
    col('jujiKeiken', '従事経験', 1, TYPE.CODE, { code: 'keiken' }),
    col('skillSyotoku', 'スキル（所得税）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillHojin', 'スキル（法人税）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillSisan', 'スキル（資産税）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillSyohi', 'スキル（消費税）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillKaisyaho', 'スキル（会社法）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillZaimu', 'スキル（財務会計）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillJoto', 'スキル（譲渡・山林）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillZoyo', 'スキル（贈与税）', 1, TYPE.CODE, { code: 'skill' }),
    col('skillToki', 'スキル特記事項', 100, TYPE.TEXT),
    col('tyosyoRonbun', '主な著書、論文', 100, TYPE.TEXT),
    col('sodanKamoku', '相談科目', 32, TYPE.TEXT),
    col('biko', '備考', 255, TYPE.TEXT),
    col('kotei', '連絡先（固定電話）', 14, TYPE.TEXT), // 形式は No.41。連絡先（TEL）を 固定電話・携帯電話 に分割（11/11 本人。D-9）
    col('keitai', '連絡先（携帯電話）', 14, TYPE.TEXT), // 形式は No.41
    col('fax', '連絡先（FAX）', 14, TYPE.TEXT), // 形式は No.41
    col('mail', '連絡先（Mail）', 255, TYPE.TEXT)
];

// 従事事業応募明細（FLP009、7 列）
const OUBO_MEISAI = [
    ...KEY_COLUMNS,
    col('torokuNo', '登録番号', 7, TYPE.TEXT, { req: true }),
    col('jujiKanoBi', '従事可能日', 8, TYPE.DATE, { req: true }),
    col('kaisiJikoku', '開始時間', 4, TYPE.TIME, { req: true }), // 明細の時間帯と一致（No.60。D-55）
    col('syuryoJikoku', '終了時間', 4, TYPE.TIME, { req: true })
];

// 従事事業割当（FLP010、12 列）。フラグは省略時 0。今回フラグは新システムで使わないためレイアウトから削除（11/27。D-61）
const WARIATE = [
    ...KEY_COLUMNS,
    col('jujiNengapi', '従事年月日', 8, TYPE.DATE, { req: true }),
    col('torokuNo', '登録番号', 7, TYPE.TEXT, { req: true }),
    col('kaisiJikoku', '開始時間', 4, TYPE.TIME, { req: true }), // 明細の時間帯と一致（No.69。D-55）
    col('syuryoJikoku', '終了時間', 4, TYPE.TIME, { req: true }),
    col('tuikaFlag', '追加フラグ', 1, TYPE.CODE, { code: 'wariFlag' }),
    col('wariFlag', '割当フラグ', 1, TYPE.CODE, { code: 'wariFlag' }),
    col('kakuteiFlag', '確定フラグ', 1, TYPE.CODE, { code: 'wariFlag' }),
    col('jujiFlag', '従事フラグ', 1, TYPE.CODE, { code: 'wariFlag' }),
    col('biko', '備考', 100, TYPE.TEXT) // 【要確認 D-35】新レイアウト 100 桁
];

// 従事事業実績（FLP011、38 列）
const JISSEKI = [
    ...KEY_COLUMNS,
    col('jujiNengapi', '従事年月日', 8, TYPE.DATE, { req: true }),
    col('torokuNo', '登録番号', 7, TYPE.TEXT, { req: true }),
    col('kaisiJikoku', '開始時間', 4, TYPE.TIME, { req: true }), // 明細の時間帯と一致（No.92。D-55）
    col('syuryoJikoku', '終了時間', 4, TYPE.TIME, { req: true }),
    col('zeirisiKubun', '税理士区分', 1, TYPE.CODE, { req: true, code: 'zeirisi' }),
    col('oyaNo', '親税理士番号', 7, TYPE.TEXT), // 条件付き（No.75）
    col('hojinNo', '法人番号', 6, TYPE.TEXT), // 条件付き（No.75）
    col('hojinEdaban', '法人枝番', 3, TYPE.TEXT), // 条件付き（No.75）
    col('jujiJiseki', '従事事績', 5, TYPE.DECIMAL, { req: true }),
    col('syakingaku', '謝金額', 12, TYPE.SIGNED),
    col('syakinSyohi', '謝金消費税額', 12, TYPE.SIGNED),
    col('syakinGensen', '謝金源泉税額', 12, TYPE.SIGNED),
    col('ginkoCode', '謝金振込先銀行コード', 4, TYPE.NUM),
    col('sitenCode', '謝金振込先支店コード', 3, TYPE.NUM),
    col('furikomiSyubetu', '謝金振込先種別', 1, TYPE.CODE, { code: 'furikomiSyubetu' }),
    col('kozaNo', '謝金振込先口座番号', 7, TYPE.NUM),
    col('kozaMeigi', '謝金振込先口座名義', 30, TYPE.TEXT),
    col('syakinHoho', '謝金支払方法', 1, TYPE.CODE, { req: true, code: 'syakinHoho' }), // 支払がない場合は 0（12/24）
    col('kotuhigaku', '交通費額', 12, TYPE.SIGNED),
    col('kotuhiSyohi', '交通費消費税額', 12, TYPE.SIGNED),
    col('kotuhiGensen', '交通費源泉税額', 12, TYPE.SIGNED),
    col('kotuhiHoho', '交通費支払方法', 1, TYPE.CODE, { req: true, code: 'kotuhiHoho' }), // 支払がない場合は 0（12/24）
    col('kotuhiKazei', '交通費課税区分', 1, TYPE.CODE, { code: 'kazei' }),
    col('tyosyoSyakin', '支払調書区分（謝金）', 2, TYPE.CODE, { code: 'tyosyo' }),
    col('tyosyoSyakinName', '支払調書区分名称（謝金）', 20, TYPE.TEXT),
    col('tyosyoKotuhi', '支払調書区分（交通費）', 2, TYPE.CODE, { code: 'tyosyo' }),
    col('tyosyoKotuhiName', '支払調書区分名称（交通費）', 20, TYPE.TEXT),
    col('biko', '備考', 255, TYPE.TEXT),
    col('siharaiNengapi', '支払年月日', 8, TYPE.NONE),
    col('siharaiJikoDate', '支払出力実行日', 8, TYPE.NONE),
    col('siharaiJikoTime', '支払出力実行時刻', 5, TYPE.NONE),
    col('siharaiUserId', '支払出力ユーザID', 5, TYPE.NONE),
    col('kozaSitei', '口座指定', 1, TYPE.CODE, { code: 'kozaSitei' }),
    col('tyoseiKingaku', '調整金額', 12, TYPE.SIGNED),
    col('furikomigaku', '振込額', 12, TYPE.SIGNED)
];

// 登録対象（画面の行の順）
const FILE_KEY = {
    JIGYO: 'jigyo',
    MEISAI: 'meisai',
    OUBO: 'oubo',
    OUBO_MEISAI: 'ouboMeisai',
    WARIATE: 'wariate',
    JISSEKI: 'jisseki'
};

const LAYOUTS = {
    [FILE_KEY.JIGYO]: JIGYO,
    [FILE_KEY.MEISAI]: MEISAI,
    [FILE_KEY.OUBO]: OUBO,
    [FILE_KEY.OUBO_MEISAI]: OUBO_MEISAI,
    [FILE_KEY.WARIATE]: WARIATE,
    [FILE_KEY.JISSEKI]: JISSEKI
};

// ============================================================
// CSV の読込
// ============================================================
/**
 * 従事事業CSV登録 CSV の読込
 * 【確認済み】A-4 Shift_JIS／A-9 カンマ区切り。囲み文字（ダブルクォート）は任意（Excel で保存した値のカンマ・ダブルクォート。12/22）／A-10 CRLF／D-49 見出し行あり
 *       項目内の改行は不可（囲み文字が閉じていない行は列数のエラー No.5）
 * 【仮】A-11 空行（カンマのみの行を含む。Excel で保存すると空行がカンマのみになるため）は末尾・途中とも読み飛ばす
 *       D-49 行番号は見出し行を 1 行目とするファイルの行番号
 */
const ENCODING = 'shift_jis';
const DELIMITER = ',';
const QUOTE = '"';
const LINE_BREAK = /\r\n|\n/; // CRLF（LF のみの改行も受け付ける）
const HEADER_LINES = 1;
const HAS_NO_HEADER = /^[0-9]+$/; // 1 行目の先頭の項目（従事事業No）が数字の場合は見出し行がない（1 件目のデータの読み飛ばしを防ぐ）
const BLANK_LINE = /^,*$/; // 空行・カンマのみの行

function readAsArrayBuffer(file) {
    return new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result);
        reader.onerror = () => reject(reader.error);
        reader.readAsArrayBuffer(file);
    });
}

/**
 * CSV ファイルを読み込む
 * @param {File} file
 * @returns {Promise<{ok: boolean, rows: Array<{lineNo: number, values: string[]}>}>}
 *   ok：false はファイルが読み込めない（Shift_JIS として不正なバイトを含む、見出し行がない）
 */
async function readCsv(file) {
    let text;
    try {
        const buffer = await readAsArrayBuffer(file);
        text = new TextDecoder(ENCODING, { fatal: true }).decode(buffer);
    } catch (e) {
        return { ok: false, rows: [] };
    }

    const lines = text.split(LINE_BREAK);
    if (HAS_NO_HEADER.test(splitCsvLine(lines[0])[0])) {
        return { ok: false, rows: [] };
    }
    const rows = [];
    lines.forEach((line, index) => {
        const lineNo = index + 1;
        if (lineNo <= HEADER_LINES || BLANK_LINE.test(line)) {
            return;
        }
        rows.push({ lineNo, values: splitCsvLine(line) });
    });
    return { ok: true, rows };
}

/**
 * 1 行を項目に分ける。ダブルクォートで囲んだ項目は 囲みの中のカンマを値に含め、"" を " とする（A-9）
 * @param {string} line
 * @returns {string[]} 囲み文字が閉じていない・閉じた後にカンマ以外がある場合は空の配列（列数のエラー No.5）
 */
function splitCsvLine(line) {
    const values = [];
    let i = 0;
    for (;;) {
        let value = '';
        if (line[i] === QUOTE) {
            i++;
            for (;;) {
                if (i >= line.length) {
                    return [];
                }
                if (line[i] === QUOTE) {
                    if (line[i + 1] !== QUOTE) {
                        i++;
                        break;
                    }
                    i++;
                }
                value += line[i];
                i++;
            }
            if (i < line.length && line[i] !== DELIMITER) {
                return [];
            }
        } else {
            const next = line.indexOf(DELIMITER, i);
            const end = next < 0 ? line.length : next;
            value = line.slice(i, end);
            i = end;
        }
        values.push(value);
        if (i >= line.length) {
            return values;
        }
        i++; // 区切り文字
    }
}

// ============================================================
// エラーの収集・出力
// ============================================================
/**
 * 従事事業CSV登録 エラーの収集・出力
 * 【要確認 F-8】当面は行単位のエラーをブラウザのコンソールログに出力する。出力先を変えるときは outputLog だけを差し替える。
 * ログの形式：
 *   【ファイル内チェック】エラー 2 件
 *   取り込みファイル1.csv
 *       523行目_[従事場所No] には [半角数字] のみ入力可能です。
 */

const KUBUN = {
    CATEGORY1: 1,
    CATEGORY2: 2,
    REGISTER: 3
};

// ※ 区分（1：ファイル内チェック、2：整合性チェック、3：登録。設計書「31」前提 4・「32-2」）は内部の分類のため、画面・ログには表示しない

/**
 * エラー 1 件
 * @param {object} file    対象ファイル（fileKey・fileName・order・label）
 * @param {?number} lineNo 行番号（ファイル単位のエラーは null）
 * @param {number} checkNo チェック No.（設計書「43」■4。並べ替えに使うため数値。5-4 は 5.4）
 * @param {string} messageId メッセージ ID
 * @param {string} [x] @param {string} [y] @param {string} [z] 置換値
 */
function createError(kubun, file, lineNo, checkNo, messageId, x, y, z) {
    return {
        kubun,
        fileKey: file.fileKey,
        label: file.label,
        fileName: file.fileName,
        order: file.order,
        lineNo,
        checkNo,
        messageId,
        message: getMessage(messageId, x, y, z)
    };
}

/** ログの文字列を作る（ファイルの順 → 行番号。同じ行はチェックした順＝項目の順。ファイル単位のエラーは行番号なし） */
function formatLog(errors) {
    const sorted = [...errors].sort((a, b) => a.order - b.order || a.lineNo - b.lineNo);
    const lines = [`エラー ${errors.length} 件`];
    let currentFile = null;
    sorted.forEach((e) => {
        if (e.fileKey !== currentFile) {
            currentFile = e.fileKey;
            lines.push(e.fileName);
        }
        lines.push(`    ${e.lineNo === null ? '' : `${e.lineNo}行目_`}${e.message}`);
    });
    return lines.join('\n');
}

/** ログに出力する（エラーがある場合のみ。詳細なエラー情報・区分はデバッグ用に console.debug へ） */
function outputLog(kubun, errors) {
    if (errors.length === 0) {
        // eslint-disable-next-line no-console
        console.debug(`区分 ${kubun}：エラーなし`);
        return;
    }
    // eslint-disable-next-line no-console
    console.log(formatLog(errors));
    // eslint-disable-next-line no-console
    console.debug(errors);
}

// ============================================================
// エラーログ（ポップアップ・ダウンロード）
// ============================================================
/**
 * 行単位のエラーがある場合、ポップアップにエラー件数・ファイルごとの件数（ファイル単位のエラーを含む）を表示し、
 * コンソールログと同じ内容をテキストファイルでダウンロードできるようにする。【要確認 F-8】
 */
const ERROR_LOG = {
    title: 'ファイル一括登録 エラーログ',
    fileName: 'ファイル一括登録_エラーログ_',
    newLine: '\r\n', // Windows のメモ帳で開けるよう CRLF・BOM 付き UTF-8 とする
    bom: '\uFEFF'
};

const pad2 = (n) => String(n).padStart(2, '0');

function formatDateTime(d) {
    return `${d.getFullYear()}/${pad2(d.getMonth() + 1)}/${pad2(d.getDate())} ${pad2(d.getHours())}:${pad2(d.getMinutes())}:${pad2(d.getSeconds())}`;
}

function formatFileDateTime(d) {
    return `${d.getFullYear()}${pad2(d.getMonth() + 1)}${pad2(d.getDate())}_${pad2(d.getHours())}${pad2(d.getMinutes())}${pad2(d.getSeconds())}`;
}

/** 事業の表示（エラーログの登録結果） */
const jigyoLabel = (g) => `従事事業No ${g.jigyoNo}／従事場所No ${g.basyoNo}／実施年度 ${g.nendo}`;

/** 登録結果（エラーログの先頭に出力する。「32-2」） */
function formatRegisterSummary(summary) {
    const lines = [`【登録結果】登録済み ${summary.registered.length} 件、未登録 ${summary.failed.length} 件`];
    lines.push('登録済みの従事事業（再度取り込む場合は、CSV ファイルから削除してください）');
    summary.registered.forEach((g) => lines.push(`    ${jigyoLabel(g)}`));
    lines.push('未登録の従事事業');
    summary.failed.forEach((g) => lines.push(`    ${jigyoLabel(g)}`));
    return lines.join('\n');
}

/**
 * エラーログを作る
 * @param {Array} errors エラーがあった区分のエラー（エラーがあればその区分で終了する）
 * @param {Date} [now]
 * @param {{registered: Array, failed: Array}} [summary] 登録結果（登録時のみ。事業の整理結果のリスト）
 * @returns {{total, files, fileName, text, summary}}
 */
function createErrorLog(errors, now = new Date(), summary = null) {
    const byFile = new Map();
    errors.forEach((e) => {
        const f = byFile.get(e.fileKey) || { key: e.fileKey, order: e.order, label: e.label, fileName: e.fileName, count: 0 };
        f.count++;
        byFile.set(e.fileKey, f);
    });
    const lines = [ERROR_LOG.title, `出力日時：${formatDateTime(now)}`, ''];
    if (summary) {
        lines.push(formatRegisterSummary(summary), '');
    }
    lines.push(formatLog(errors));
    return {
        summary,
        total: errors.length,
        files: [...byFile.values()].sort((a, b) => a.order - b.order),
        fileName: `${ERROR_LOG.fileName}${formatFileDateTime(now)}.txt`,
        text: lines.join('\n').replace(/\n/g, ERROR_LOG.newLine)
    };
}

/** テキストファイルをダウンロードする */
function downloadText(fileName, text) {
    const content = ERROR_LOG.bom + text;
    const link = document.createElement('a');
    let objectUrl = null;
    try {
        objectUrl = URL.createObjectURL(new Blob([content], { type: 'text/plain;charset=utf-8' }));
        link.href = objectUrl;
    } catch (e) {
        link.href = `data:text/plain;charset=utf-8,${encodeURIComponent(content)}`;
    }
    link.download = fileName;
    link.style.display = 'none';
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    if (objectUrl) {
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => URL.revokeObjectURL(objectUrl), 0);
    }
}

// ============================================================
// ファイル内チェック
// ============================================================
/**
 * 従事事業CSV登録 ファイル内チェック
 * 対象ファイルの 1 行（キー重複はファイル内）だけで判定するチェック（設計書「31」区分 1）。
 * ・全ファイル・全行・全チェックを行う（エラーがあっても次の行・ファイルを続ける）。
 * ・原因のエラーのみ出力する（「31」前提 4 (3)）：
 *     列数が一致しない行は他のチェックを行わない／単項目は 1 項目につき No.6→7→8→9 の最初のエラーのみ／
 *     相関・範囲チェックは参照する項目が単項目でエラーなら行わない／キー重複はキー項目がエラーの行を対象外とする。
 * ・No.1～4（ファイル単位）は画面（コンポーネント）で判定する。
 */

// ユーザ種別（Juj_JigyoCsvCheckController.getLoginUserInfo の userType）
const USER_TYPE = {
    SUPER: 'SUPER', // スーパーユーザ
    JIMUKYOKU: 'JIMUKYOKU', // 事務局
    SIBUREN: 'SIBUREN', // 支部連
    SIBU: 'SIBU' // 支部
};

const HONKAI_SIBU_CODE = '000'; // 本会の支部コード（取込ユーザの本会が分からない場合のみ使う）【要確認 D-31】
const CODE_NASI = '0'; // 謝金支払方法「謝金無」・交通費支払方法「交通費無」
const CODE_FURIKOMI_KOJIN = '1'; // 支払方法「振込個人」
const CODE_KOZA_SITEI = '1'; // 口座指定「1：指定あり」
const CODE_KAZEI_NASI = '0'; // 交通費課税区分「課税無」
const CODE_RYOHI_KITEI = '5'; // 交通費支払方法「旅費規程」

// ---------- 時間帯（D-55） ----------
const JIKANTAI_SEPARATOR = ';';
const JIKANTAI_PATTERN = /^([0-9]{4})-([0-9]{4}):([0-9]{1,3})$/;
const isTime = (v) => /^([01][0-9]|2[0-3])[0-5][0-9]$/.test(v);
/** 時間帯のキー（HHmm-HHmm）。Apex の slotKey と同じ */
const slotKey = (start, end) => `${start}-${end}`;

/**
 * 実施時間帯 を解析する（No.35）
 * @returns {{ slots: Array<{start, end, count}>, error: (null|'format'|'range'|'count'|'duplicate') }}
 */
function parseJikantai(value) {
    const slots = [];
    for (const part of value.split(JIKANTAI_SEPARATOR)) {
        const m = JIKANTAI_PATTERN.exec(part.trim());
        if (!m || !isTime(m[1]) || !isTime(m[2])) {
            return { slots: [], error: 'format' };
        }
        if (m[1] >= m[2]) {
            return { slots: [], error: 'range' };
        }
        if (Number(m[3]) < 1) {
            return { slots: [], error: 'count' };
        }
        if (slots.some((x) => x.start === m[1] && x.end === m[2])) {
            return { slots: [], error: 'duplicate' };
        }
        slots.push({ start: m[1], end: m[2], count: Number(m[3]) });
    }
    return { slots, error: null };
}

/**
 * 明細の行の時間帯（CSV だけで決まる場合）。実施時間帯 → 開始時間・終了時間 の順。
 * どちらもない場合は null（従事場所マスタの時間を使うため Apex で決める）
 */
function meisaiSlots(d) {
    if (!isEmpty(d.jisiJikantai)) {
        return parseJikantai(d.jisiJikantai).slots;
    }
    if (!isEmpty(d.kaisiJikoku) && !isEmpty(d.syuryoJikoku)) {
        return [{ start: d.kaisiJikoku, end: d.syuryoJikoku, count: Number(d.bosyuNinzu) }];
    }
    return null;
}

/** Apex に渡す 明細の時間帯（「HHmm-HHmm:人数;…」。従事場所マスタの時間を使う場合は「DEFAULT:募集人数」） */
function toJikantaiText(d) {
    const slots = meisaiSlots(d);
    return slots ? slots.map((x) => `${slotKey(x.start, x.end)}:${x.count}`).join(JIKANTAI_SEPARATOR) : `DEFAULT:${d.bosyuNinzu}`;
}

/** 相談員番号か（登録番号が 9 で始まる 7 桁。Apex の isSoudaninNo と同じ。12/01。D-16） */
const isSoudaninNo = (no) => typeof no === 'string' && no.length === 7 && no.charAt(0) === '9';
/** No.13・80：支払調書区分（交通費）を空とする場合（交通費支払方法＝交通費無 または 交通費課税区分＝課税無。課税区分が空の場合は 課税無 としない） */
const isKotuhiTyosyoNasi = (d) => d.kotuhiHoho === CODE_NASI || d.kotuhiKazei === CODE_KAZEI_NASI;
/** No.11・13：交通費額・交通費課税区分・支払調書区分（交通費）を必須としない 交通費支払方法（交通費無・旅費規程。入力規則 11～14） */
const isKotuhiNinni = (d) => d.kotuhiHoho === CODE_NASI || d.kotuhiHoho === CODE_RYOHI_KITEI;
const CODE_BOSYU_SURU = '1'; // インターネット募集区分「募集する」
const CODE_SOSA_KANO = '1'; // 支部ユーザ操作「可能」
const FLAG_ON = '1';
const FLAG_OFF = '0';

// ---------- 判定の部品 ----------
const isEmpty = (v) => v === '';
const isZeroOrEmpty = (v) => v === '' || Number(v) === 0;
const toNumber = (v) => (v === '' ? 0 : Number(v));
// 実施年度内：実施年度の 4/1 ≦ 日付 ≦ 翌年 3/31（日付は YYYYMMDD）
const inNendo = (nendo, date) => date >= `${nendo}0401` && date <= `${Number(nendo) + 1}0331`;

function isValidDate(v) {
    if (!/^[0-9]{8}$/.test(v)) {
        return false;
    }
    const y = Number(v.slice(0, 4));
    const m = Number(v.slice(4, 6));
    const d = Number(v.slice(6, 8));
    const date = new Date(y, m - 1, d);
    return date.getFullYear() === y && date.getMonth() === m - 1 && date.getDate() === d;
}

// 形式（No.8）。label は SYSTEM-5102 の yyyyy
const FORMATS = {
    [TYPE.NUM]: { test: (v) => /^[0-9]+$/.test(v), label: '半角数字' },
    [TYPE.SIGNED]: { test: (v) => /^-?[0-9]+$/.test(v), label: '半角数字' },
    [TYPE.DECIMAL]: { test: (v) => /^-?[0-9]{1,3}(\.[0-9]{1,2})?$/.test(v), label: '半角数字（整数 3 桁・小数 2 桁まで）' },
    [TYPE.DATE]: { test: isValidDate, label: '日付' },
    [TYPE.TIME]: { test: (v) => /^([01][0-9]|2[0-3])[0-5][0-9]$/.test(v), label: '時間' },
    [TYPE.YEAR]: { test: (v) => /^[0-9]{4}$/.test(v), label: '年度' }
};

// 桁数（No.7）。数値の項目はマイナス・小数点を除いた桁数
const NUMERIC_TYPES = new Set([TYPE.NUM, TYPE.SIGNED, TYPE.DECIMAL]);
const lengthOf = (column, v) => (NUMERIC_TYPES.has(column.type) ? v.replace(/[-.]/g, '').length : v.length);

/** 単項目チェック（No.6～9）。最初のエラーのみ返す */
function checkItem(column, v) {
    if (isEmpty(v)) {
        return column.req ? { no: 6, id: 'SYSTEM-5101', x: column.label } : null;
    }
    if (column.type === TYPE.NONE) {
        return null;
    }
    if (lengthOf(column, v) > column.len) {
        return { no: 7, id: 'WLP029-0015', x: column.label };
    }
    const format = FORMATS[column.type];
    if (format && !format.test(v)) {
        return { no: 8, id: 'SYSTEM-5102', x: column.label, y: format.label };
    }
    if (column.type === TYPE.CODE && !(column.zeroOk && v === '0') && !isValidCode(column.code, v)) {
        return { no: 9, id: 'WLP029-0015', x: column.label };
    }
    return null;
}

// ---------- 相関・範囲チェック（ファイルごと） ----------
// refs：参照する項目（いずれかが単項目でエラーなら行わない）
// run(d, ctx, L, bad)：d＝行の値、ctx＝取込ユーザ、L＝項目名、bad＝単項目でエラーの項目。[メッセージID, x, y, z] の配列を返す

const ZEIRISI_GROUPS = {
    1: 'A', // 開業税理士
    7: 'A', // 非会員個人
    8: 'A', // 非会員法人
    4: 'B', // 補助開業
    2: 'C', // 本店社員
    3: 'C', // 支店社員
    5: 'C', // 補助本店
    6: 'C' // 補助支店
};
const NG = 'NG'; // 入力不可
const REQ = 'REQ'; // 必須
// No.75 の税理士区分ごとの入力可否【要確認 D-22】
const ZEIRISI_RULES = {
    A: { oyaNo: NG, hojinNo: NG, hojinEdaban: NG },
    B: { oyaNo: REQ, hojinNo: NG, hojinEdaban: NG },
    C: { oyaNo: NG, hojinNo: REQ, hojinEdaban: REQ }
};
// No.78 謝金源泉税額を入力できる税理士区分（開業税理士・補助開業・非会員個人）【要確認 D-28】
const GENSEN_KUBUN = new Set(['1', '4', '7']);
// No.76 相談員（非会員）の税理士区分
const ZEIRISI_HIKAIIN = new Set(['7', '8']);
const JISSEKI_AMOUNTS = ['syakingaku', 'syakinSyohi', 'syakinGensen', 'kotuhigaku', 'kotuhiSyohi', 'kotuhiGensen'];
const FURIKOMI_ITEMS = ['ginkoCode', 'sitenCode', 'furikomiSyubetu', 'kozaNo', 'kozaMeigi'];
const SIHARAI_ITEMS = ['siharaiNengapi', 'siharaiJikoDate', 'siharaiJikoTime', 'siharaiUserId'];
// No.41 連絡先（TEL・FAX）の形式（11/11 本人）：「数字 2～5 桁-数字 1～4 桁-数字 4 桁」または「数字 4 桁-数字 3 桁-数字 3 桁」
const TEL_PATTERN = /^(?:[0-9]{2,5}-[0-9]{1,4}-[0-9]{4}|[0-9]{4}-[0-9]{3}-[0-9]{3})$/;

const ROW_CHECKS = {
    [FILE_KEY.JIGYO]: [
        {
            no: 10, // 謝金無 以外は 謝金額（0 以上）・謝金単位区分 必須（入力規則 7・8）、謝金無 は 謝金額 0・空
            refs: ['syakinHoho', 'syakingaku'],
            run: (d, ctx, L) => {
                if (d.syakinHoho !== CODE_NASI) {
                    return [
                        ...(toNumber(d.syakingaku) < 0 ? [['WLP029-0016', L.syakingaku, '0']] : []),
                        ...['syakingaku', 'syakinTani'].filter((name) => isEmpty(d[name])).map((name) => ['SYSTEM-5101', L[name]])
                    ];
                }
                if (d.syakinHoho === CODE_NASI && !isZeroOrEmpty(d.syakingaku)) {
                    return [['SYSTEM-5108', L.syakingaku, '0または空']];
                }
                return [];
            }
        },
        {
            no: 11, // 交通費無・旅費規程 以外は 交通費額（0 以上）・交通費課税区分 必須（入力規則 11・12。D-50）、交通費無・旅費規程 は 交通費額 0・空（新レイアウト ver0.03）
            refs: ['kotuhiHoho', 'kotuhigaku'],
            run: (d, ctx, L) => {
                if (!isKotuhiNinni(d)) {
                    return [
                        ...(toNumber(d.kotuhigaku) < 0 ? [['WLP029-0016', L.kotuhigaku, '0']] : []),
                        ...['kotuhigaku', 'kotuhiKazei'].filter((name) => isEmpty(d[name])).map((name) => ['SYSTEM-5101', L[name]])
                    ];
                }
                if (!isZeroOrEmpty(d.kotuhigaku)) {
                    return [['SYSTEM-5108', L.kotuhigaku, '0または空']];
                }
                return [];
            }
        },
        {
            no: 12,
            refs: ['syakinHoho', 'tyosyoSyakin'],
            run: (d, ctx, L) => {
                if (d.syakinHoho !== CODE_NASI && (isEmpty(d.tyosyoSyakin) || d.tyosyoSyakin === '0')) {
                    return [['SYSTEM-5108', L.tyosyoSyakin, '0以外']];
                }
                if (d.syakinHoho === CODE_NASI && !isEmpty(d.tyosyoSyakin)) {
                    return [['SYSTEM-5108', L.tyosyoSyakin, '空']];
                }
                return [];
            }
        },
        {
            no: 13, // 交通費無 または 課税無 は 空、旅費規程 は 0 以外（省略可）、それ以外は 0・空 以外（入力規則 14。D-33・D-50）
            refs: ['kotuhiHoho', 'kotuhiKazei', 'tyosyoKotuhi'],
            run: (d, ctx, L) => {
                if (isKotuhiTyosyoNasi(d)) {
                    return isEmpty(d.tyosyoKotuhi) ? [] : [['SYSTEM-5108', L.tyosyoKotuhi, '空']];
                }
                // 旅費規程 は必須にしない（入力規則 14。D-50）
                const blankNg = isEmpty(d.tyosyoKotuhi) && d.kotuhiHoho !== CODE_RYOHI_KITEI;
                return blankNg || d.tyosyoKotuhi === '0' ? [['SYSTEM-5108', L.tyosyoKotuhi, '0以外']] : [];
            }
        },
        {
            no: 14,
            refs: ['hisuYobi', 'hisuKanoHi'],
            run: (d, ctx, L) =>
                d.hisuYobi === FLAG_ON && d.hisuKanoHi === FLAG_ON
                    ? [['WLP029-0012', L.hisuYobi, L.hisuKanoHi, FLAG_OFF]]
                    : []
        },
        {
            no: 15,
            refs: ['hisuSkill', 'niniSkill'],
            run: (d, ctx, L) =>
                d.hisuSkill === FLAG_ON && d.niniSkill === FLAG_ON
                    ? [['WLP029-0012', L.hisuSkill, L.niniSkill, FLAG_OFF]]
                    : []
        },
        {
            no: 95, // スキルが必須入力または任意入力の場合、対象税目を 1 つ以上（基本情報画面と同じ。「42」。11/30 D-69）
            refs: ['hisuSkill', 'niniSkill', ...TAISYO_ZEIMOKU.map(([name]) => name)],
            run: (d) =>
                (d.hisuSkill === FLAG_ON || d.niniSkill === FLAG_ON) && !TAISYO_ZEIMOKU.some(([name]) => d[name] === FLAG_ON)
                    ? [['SYSTEM-5108', 'スキル（所得税）～スキル（贈与税）', 'いずれか 1 つ以上に「1」']]
                    : []
        },
        {
            no: 16, // 【要確認 D-34】募集期間の列順。From ＞ To は募集区分に関係なく判定（入力規則 2）
            refs: ['netKubun'],
            run: (d, ctx, L, bad) => {
                const result =
                    d.netKubun === CODE_BOSYU_SURU
                        ? ['netTaisyo', 'netKikanFrom', 'netKikanTo'].filter((name) => isEmpty(d[name])).map((name) => ['SYSTEM-5101', L[name]])
                        : [];
                const from = d.netKikanFrom;
                const to = d.netKikanTo;
                if (!isEmpty(from) && !isEmpty(to) && !bad.has('netKikanFrom') && !bad.has('netKikanTo') && from > to) {
                    result.push(['SYSTEM-5104', 'インターネット募集期間']);
                }
                return result;
            }
        },
        {
            no: 17,
            refs: ['sibuUserSosa'],
            run: (d, ctx, L) => (ctx.isJimukyoku && isEmpty(d.sibuUserSosa) ? [['SYSTEM-5101', L.sibuUserSosa]] : [])
        },
        {
            no: 18, // 【要確認 D-31】
            refs: ['sibuCode', 'sibuUserSosa'],
            run: (d, ctx) =>
                ctx.isJimukyoku && d.sibuCode === ctx.honkaiSibuCode && d.sibuUserSosa === CODE_SOSA_KANO
                    ? [['WLP029-0010', ctx.honkaiSibuCode]]
                    : []
        },
        {
            no: 20, // 【要確認 D-46】
            refs: ['sibuCode'],
            run: (d, ctx) => (ctx.isSibuUser && d.sibuCode !== ctx.sibuCode ? [['WLP029-0025']] : [])
        }
    ],
    [FILE_KEY.MEISAI]: [
        {
            no: 31,
            refs: ['bosyuNinzu'],
            run: (d, ctx, L) => (Number(d.bosyuNinzu) <= 0 ? [['WLP029-0016', L.bosyuNinzu, '1']] : [])
        },
        {
            no: 32, // 開始時間・終了時間 は両方入力するか両方省略する。開始 ＜ 終了（時間帯になるため。D-55）
            refs: ['kaisiJikoku', 'syuryoJikoku'],
            run: (d, ctx, L) => {
                if (isEmpty(d.kaisiJikoku) !== isEmpty(d.syuryoJikoku)) {
                    return [['SYSTEM-5101', isEmpty(d.kaisiJikoku) ? L.kaisiJikoku : L.syuryoJikoku]];
                }
                return !isEmpty(d.kaisiJikoku) && d.kaisiJikoku >= d.syuryoJikoku ? [['SYSTEM-5104', '時間']] : [];
            }
        },
        {
            no: 35, // 実施時間帯 の形式（D-55）
            refs: ['jisiJikantai'],
            run: (d, ctx, L) => {
                if (isEmpty(d.jisiJikantai)) {
                    return [];
                }
                const { error } = parseJikantai(d.jisiJikantai);
                if (error === 'format') {
                    return [['SYSTEM-5102', L.jisiJikantai, '「開始時刻(HHmm)-終了時刻(HHmm):募集人数」の「;」区切り']];
                }
                if (error === 'range') {
                    return [['SYSTEM-5104', L.jisiJikantai]];
                }
                if (error === 'count') {
                    return [['WLP029-0016', '実施時間帯の募集人数', '1']];
                }
                return error === 'duplicate' ? [['SYSTEM-5106', L.jisiJikantai]] : [];
            }
        },
        {
            no: 36, // 募集人数＝実施時間帯の人数の合計（D-55）
            refs: ['bosyuNinzu', 'jisiJikantai'],
            run: (d, ctx, L) => {
                if (isEmpty(d.jisiJikantai)) {
                    return [];
                }
                const { slots, error } = parseJikantai(d.jisiJikantai);
                const total = slots.reduce((sum, x) => sum + x.count, 0);
                return !error && total !== Number(d.bosyuNinzu)
                    ? [['SYSTEM-5108', L.bosyuNinzu, `${total}（実施時間帯の募集人数の合計）`]]
                    : [];
            }
        },
        {
            no: 37, // 開始時間・終了時間 と 実施時間帯 の両方を入力した場合は 最も早い開始・最も遅い終了 と一致（D-55）
            refs: ['kaisiJikoku', 'syuryoJikoku', 'jisiJikantai'],
            run: (d, ctx, L) => {
                if (isEmpty(d.jisiJikantai) || isEmpty(d.kaisiJikoku) || isEmpty(d.syuryoJikoku)) {
                    return [];
                }
                const { slots, error } = parseJikantai(d.jisiJikantai);
                if (error) {
                    return [];
                }
                const first = slots.map((x) => x.start).sort()[0];
                const last = slots.map((x) => x.end).sort().pop();
                const result = [];
                if (d.kaisiJikoku !== first) {
                    result.push(['SYSTEM-5108', L.kaisiJikoku, `${first}（実施時間帯の最も早い開始時刻）`]);
                }
                if (d.syuryoJikoku !== last) {
                    result.push(['SYSTEM-5108', L.syuryoJikoku, `${last}（実施時間帯の最も遅い終了時刻）`]);
                }
                return result;
            }
        },
        {
            no: 33,
            refs: ['nendo', 'jisiNengapi'],
            run: (d, ctx, L) => (inNendo(d.nendo, d.jisiNengapi) ? [] : [['SYSTEM-5104', L.jisiNengapi]])
        }
    ],
    [FILE_KEY.OUBO]: [
        {
            no: 44, // 受付番号は 1 以上（11/11。D-58）
            refs: ['uketukeNo'],
            run: (d, ctx, L) => (Number(d.uketukeNo) < 1 ? [['WLP029-0016', L.uketukeNo, '1']] : [])
        },
        {
            no: 51, // 入力した場合は 1 以上（応募時必須入力項目フラグに関係なく。応募側 JUJ080 と同じ。11/11）。必須で未入力は Apex
            refs: ['kiboNisu'],
            run: (d, ctx, L) => (!isEmpty(d.kiboNisu) && Number(d.kiboNisu) < 1 ? [['WLP029-0016', L.kiboNisu, '1']] : [])
        },
        {
            no: 41,
            refs: ['kotei'],
            run: (d, ctx, L) => (!isEmpty(d.kotei) && !TEL_PATTERN.test(d.kotei) ? [['SYSTEM-5102', L.kotei, '電話番号']] : [])
        },
        {
            no: 41,
            refs: ['keitai'],
            run: (d, ctx, L) => (!isEmpty(d.keitai) && !TEL_PATTERN.test(d.keitai) ? [['SYSTEM-5102', L.keitai, '電話番号']] : [])
        },
        {
            no: 41,
            refs: ['fax'],
            run: (d, ctx, L) => (!isEmpty(d.fax) && !TEL_PATTERN.test(d.fax) ? [['SYSTEM-5102', L.fax, 'FAX番号']] : [])
        }
    ],
    [FILE_KEY.OUBO_MEISAI]: [
        {
            no: 56, // 開始時間 ＜ 終了時間（D-55）
            refs: ['kaisiJikoku', 'syuryoJikoku'],
            run: (d) => (d.kaisiJikoku >= d.syuryoJikoku ? [['SYSTEM-5104', '時間']] : [])
        },
        {
            no: 55,
            refs: ['nendo', 'jujiKanoBi'],
            run: (d, ctx, L) => (inNendo(d.nendo, d.jujiKanoBi) ? [] : [['SYSTEM-5104', L.jujiKanoBi]])
        }
    ],
    [FILE_KEY.WARIATE]: [
        {
            no: 56, // 開始時間 ＜ 終了時間（D-55）
            refs: ['kaisiJikoku', 'syuryoJikoku'],
            run: (d) => (d.kaisiJikoku >= d.syuryoJikoku ? [['SYSTEM-5104', '時間']] : [])
        },
        {
            no: 63,
            refs: ['wariFlag', 'kakuteiFlag'],
            run: (d, ctx, L) =>
                (d.wariFlag || FLAG_OFF) === (d.kakuteiFlag || FLAG_OFF)
                    ? [['WLP029-0026', L.wariFlag, L.kakuteiFlag, FLAG_ON]]
                    : []
        },
        {
            no: 64,
            refs: ['nendo', 'jujiNengapi'],
            run: (d, ctx, L) => (inNendo(d.nendo, d.jujiNengapi) ? [] : [['SYSTEM-5104', L.jujiNengapi]])
        }
    ],
    [FILE_KEY.JISSEKI]: [
        {
            no: 56, // 開始時間 ＜ 終了時間（D-55）
            refs: ['kaisiJikoku', 'syuryoJikoku'],
            run: (d) => (d.kaisiJikoku >= d.syuryoJikoku ? [['SYSTEM-5104', '時間']] : [])
        },
        {
            no: 75, // 7・8 は相談員（D-59）
            refs: ['zeirisiKubun'],
            run: (d, ctx, L, bad) => {
                const rules = ZEIRISI_RULES[ZEIRISI_GROUPS[d.zeirisiKubun]];
                const result = [];
                Object.entries(rules).forEach(([name, rule]) => {
                    if (bad.has(name)) {
                        return;
                    }
                    if (rule === NG && !isEmpty(d[name])) {
                        result.push(['WLP029-0020', L[name]]);
                    } else if (rule === REQ && isEmpty(d[name])) {
                        result.push(['SYSTEM-5101', L[name]]);
                    }
                });
                return result;
            }
        },
        {
            no: 77,
            refs: [],
            run: (d, ctx, L, bad) =>
                JISSEKI_AMOUNTS.filter((name) => !bad.has(name) && toNumber(d[name]) < 0).map((name) => [
                    'WLP029-0016',
                    L[name],
                    '0'
                ])
        },
        {
            no: 78, // 【要確認 D-28】
            refs: ['zeirisiKubun', 'syakinGensen'],
            run: (d, ctx, L) =>
                !GENSEN_KUBUN.has(d.zeirisiKubun) && !isZeroOrEmpty(d.syakinGensen)
                    ? [['SYSTEM-5108', L.syakinGensen, '0または空']]
                    : []
        },
        {
            no: 79, // 振込個人 または 口座指定あり は 振込先 必須（口座指定は実績の入力規則。12/14）
            refs: ['syakinHoho', 'kotuhiHoho', 'kozaSitei'],
            run: (d, ctx, L) => {
                if (d.syakinHoho !== CODE_FURIKOMI_KOJIN && d.kotuhiHoho !== CODE_FURIKOMI_KOJIN && d.kozaSitei !== CODE_KOZA_SITEI) {
                    return [];
                }
                return FURIKOMI_ITEMS.filter((name) => isEmpty(d[name])).map((name) => ['SYSTEM-5101', L[name]]);
            }
        },
        {
            no: 80, // 交通費無 または 課税無 は 空（現行 FLP011 No.29。D-33）
            refs: ['kotuhiHoho', 'kotuhiKazei', 'tyosyoKotuhi'],
            run: (d, ctx, L) =>
                isKotuhiTyosyoNasi(d) && !isEmpty(d.tyosyoKotuhi) ? [['SYSTEM-5108', L.tyosyoKotuhi, '空']] : []
        },
        {
            no: 81, // 【要確認 D-38】
            refs: [],
            run: (d, ctx, L) => SIHARAI_ITEMS.filter((name) => !isEmpty(d[name])).map((name) => ['WLP029-0020', L[name]])
        },
        {
            no: 82,
            refs: ['furikomigaku'],
            run: (d, ctx, L, bad) => {
                let amount;
                if (!isEmpty(d.furikomigaku)) {
                    amount = Number(d.furikomigaku);
                } else {
                    // 空の場合は 謝金額－謝金源泉税額＋交通費額－交通費源泉税額＋調整金額
                    const items = ['syakingaku', 'syakinGensen', 'kotuhigaku', 'kotuhiGensen', 'tyoseiKingaku'];
                    if (items.some((name) => bad.has(name))) {
                        return [];
                    }
                    amount =
                        toNumber(d.syakingaku) -
                        toNumber(d.syakinGensen) +
                        toNumber(d.kotuhigaku) -
                        toNumber(d.kotuhiGensen) +
                        toNumber(d.tyoseiKingaku);
                }
                return amount < 0 ? [['WLP029-0016', L.furikomigaku, '0']] : [];
            }
        },
        {
            no: 76, // 税理士区分 と 登録番号 の組み合わせ：1～6 は会員、7・8 は相談員（登録番号が 9 で始まる 7 桁）（11/12。D-59）
            refs: ['zeirisiKubun', 'torokuNo'],
            run: (d, ctx, L) => {
                const soudanin = isSoudaninNo(d.torokuNo);
                if (soudanin === ZEIRISI_HIKAIIN.has(d.zeirisiKubun)) {
                    return [];
                }
                return [['SYSTEM-5108', L.zeirisiKubun, soudanin ? '7 または 8（相談員）' : '1～6（会員）']];
            }
        },
        {
            no: 85, // 従事事績は 0 より大きい（11/11。D-57）
            refs: ['jujiJiseki'],
            run: (d, ctx, L) => (Number(d.jujiJiseki) <= 0 ? [['SYSTEM-5108', L.jujiJiseki, '0より大きい値']] : [])
        },
        {
            no: 83,
            refs: ['nendo', 'jujiNengapi'],
            run: (d, ctx, L) => (inNendo(d.nendo, d.jujiNengapi) ? [] : [['SYSTEM-5104', L.jujiNengapi]])
        }
    ]
};

// ---------- キー重複チェック（ファイル内） ----------
const KEY_NAMES = ['jigyoNo', 'basyoNo', 'nendo'];
const DUPLICATE_CHECKS = {
    [FILE_KEY.JIGYO]: { no: 19, keys: KEY_NAMES, id: 'WLP029-0003' },
    [FILE_KEY.MEISAI]: { no: 34, keys: [...KEY_NAMES, 'jisiNengapi'], id: 'WLP029-0004', x: '実施年月日' },
    [FILE_KEY.OUBO]: [
        { no: 42, keys: [...KEY_NAMES, 'torokuNo'], id: 'WLP029-0004', x: '登録番号' },
        { no: 43, keys: [...KEY_NAMES, 'uketukeNo'], id: 'WLP029-0004', x: '受付番号' } // 受付番号は同じ事業で重複不可（11/11。D-58）
    ],
    [FILE_KEY.OUBO_MEISAI]: {
        no: 57,
        keys: [...KEY_NAMES, 'torokuNo', 'jujiKanoBi', 'kaisiJikoku', 'syuryoJikoku'], // 時間帯ごと（D-55）
        id: 'WLP029-0005',
        x: '登録番号',
        y: '従事可能日・時間帯'
    },
    [FILE_KEY.WARIATE]: {
        no: 65,
        keys: [...KEY_NAMES, 'jujiNengapi', 'torokuNo', 'kaisiJikoku', 'syuryoJikoku'], // 時間帯ごと（D-55）
        id: 'WLP029-0005',
        x: '従事年月日・時間帯',
        y: '登録番号'
    },
    [FILE_KEY.JISSEKI]: {
        no: 84,
        keys: [...KEY_NAMES, 'jujiNengapi', 'torokuNo', 'kaisiJikoku', 'syuryoJikoku'], // 時間帯ごと（D-55）
        id: 'WLP029-0005',
        x: '従事年月日・時間帯',
        y: '登録番号'
    }
};

/** 重複する行はすべてエラーとする。キー項目が単項目でエラーの行は対象外 */
function checkDuplicates(file, rows, errors) {
    [].concat(DUPLICATE_CHECKS[file.fileKey]).forEach((check) => checkDuplicate(file, rows, errors, check));
}

function checkDuplicate(file, rows, errors, check) {
    const groups = new Map();
    rows.forEach((row) => {
        if (check.keys.some((name) => row.bad.has(name))) {
            return;
        }
        // 受付番号は数値として比較する（01 と 1 は同じ）
        const key = JSON.stringify(check.keys.map((name) => (name === 'uketukeNo' ? String(Number(row.data[name])) : row.data[name])));
        if (!groups.has(key)) {
            groups.set(key, []);
        }
        groups.get(key).push(row);
    });
    groups.forEach((sameRows) => {
        if (sameRows.length > 1) {
            sameRows.forEach((row) => {
                errors.push(createError(KUBUN.CATEGORY1, file, row.lineNo, check.no, check.id, check.x, check.y));
            });
        }
    });
}

// ---------- 本体 ----------
/**
 * ファイル内チェック
 * @param {Array} files 読み込んだファイル [{ fileKey, label, fileName, order, rows: [{ lineNo, values }] }]
 * @param {{userType: string, sibuCode: string, honkaiSibuCode: string}} user 取込ユーザ（honkaiSibuCode：取込ユーザの会の本会の支部コード）
 * @returns {{errors: Array, parsedFiles: Array}}
 *   parsedFiles：ファイルごとの行（項目名をキーにした値）。整合性チェック・事業単位の整理で使用する
 */
function checkCategory1(files, user) {
    const ctx = {
        isJimukyoku: user.userType === USER_TYPE.SUPER || user.userType === USER_TYPE.JIMUKYOKU,
        isSibuUser: user.userType === USER_TYPE.SIBUREN || user.userType === USER_TYPE.SIBU,
        sibuCode: user.sibuCode,
        honkaiSibuCode: user.honkaiSibuCode || HONKAI_SIBU_CODE // No.18
    };
    const errors = [];
    const parsedFiles = [];

    files.forEach((file) => {
        const columns = LAYOUTS[file.fileKey];
        const labels = Object.fromEntries(columns.map((c) => [c.name, c.label]));
        // 支部ユーザの場合、支部ユーザ操作はチェックせず取り込まない（新レイアウト）
        const skipColumns = new Set(file.fileKey === FILE_KEY.JIGYO && ctx.isSibuUser ? ['sibuUserSosa'] : []);
        const rows = [];

        file.rows.forEach(({ lineNo, values }) => {
            // No.5 列数（その行の他のチェックは行わない）
            if (values.length !== columns.length) {
                errors.push(createError(KUBUN.CATEGORY1, file, lineNo, 5, 'SYSTEM-6104'));
                return;
            }
            const data = {};
            columns.forEach((column, i) => {
                data[column.name] = values[i];
            });

            // No.6～9 単項目
            const bad = new Set();
            columns.forEach((column) => {
                if (skipColumns.has(column.name)) {
                    return;
                }
                const error = checkItem(column, data[column.name]);
                if (error) {
                    bad.add(column.name);
                    errors.push(createError(KUBUN.CATEGORY1, file, lineNo, error.no, error.id, error.x, error.y));
                }
            });

            // 相関・範囲チェック
            (ROW_CHECKS[file.fileKey] || []).forEach((check) => {
                if (check.refs.some((name) => bad.has(name))) {
                    return;
                }
                check.run(data, ctx, labels, bad).forEach(([id, x, y, z]) => {
                    errors.push(createError(KUBUN.CATEGORY1, file, lineNo, check.no, id, x, y, z));
                });
            });

            rows.push({ lineNo, data, bad });
        });

        checkDuplicates(file, rows, errors);
        parsedFiles.push({
            fileKey: file.fileKey,
            label: file.label,
            fileName: file.fileName,
            order: file.order,
            rows: rows.map(({ lineNo, data }) => ({ lineNo, data }))
        });
    });

    return { errors, parsedFiles };
}

// ============================================================
// ② 事業単位の整理
// ============================================================
/**
 * 従事事業CSV登録 事業単位の整理（②）
 * ファイル内チェックが全件 OK の行を、事業キー（従事事業No＋従事場所No＋実施年度）ごとにまとめる。
 * 整合性チェック・登録は、この単位で行う。
 */

const FILE_KEYS = Object.values(FILE_KEY);

const jigyoKeyOf = (data) => [data.jigyoNo, data.basyoNo, data.nendo].join('|');

// ============================================================
// 件数上限（No.5-2・5-3）
// ============================================================
/**
 * 従事事業CSV登録 件数上限（12/10 決定。測定結果と根拠は「44」）
 * 読込の直後、ファイル内チェックの前に判定する。超えた場合は画面頭部に表示し、チェック・登録を行わない。
 * 行数：見出し行・空行を除くデータ行（6 ファイルの合計）。事業は各ファイルの先頭 3 列（事業キー）の値で分ける（値の形式はまだチェックしない）
 */
const MAX_ROWS_PER_IMPORT = 120000; // No.5-2 1 回の取込（画面の待ち時間 約 5 分）
const MAX_ROWS_PER_JIGYO = 6000; // No.5-3 1 事業（1 事業＝1 トランザクションのガバナ制限）

/**
 * No.5-4 1 事業の登録の DML 行数（取込データの行数 ＋ 従事フラグを更新する既存の割当の件数）
 * Salesforce の上限は 1 トランザクション 10,000 行。超えると事業ごと登録できないため、余裕をみて 9,000 で判定する（12/23）
 */
const MAX_DML_ROWS_PER_JIGYO = 9000;
/** No.5-4 のメッセージで案内する 実績の行数：1 事業 6,000 行以内なので、実績が 3,000 行以下なら 6,000＋3,000＝9,000 以下になる */
const SAFE_JISSEKI_ROWS = MAX_DML_ROWS_PER_JIGYO - MAX_ROWS_PER_JIGYO;

const formatCount = (n) => n.toLocaleString('ja-JP');

/**
 * @param {Array} files 読み込んだファイル [{ rows: [{ lineNo, values }] }]
 * @returns {string[]} 画面頭部に表示するメッセージ
 */
function checkRowLimits(files) {
    const messages = [];
    const total = files.reduce((sum, file) => sum + file.rows.length, 0);
    if (total > MAX_ROWS_PER_IMPORT) {
        messages.push(getMessage('WLP029-0034', formatCount(total), formatCount(MAX_ROWS_PER_IMPORT)));
    }
    const counts = new Map();
    files.forEach((file) => {
        file.rows.forEach(({ values }) => {
            const [jigyoNo = '', basyoNo = '', nendo = ''] = values;
            const key = jigyoKeyOf({ jigyoNo, basyoNo, nendo });
            const count = counts.get(key);
            counts.set(key, count ? { ...count, rows: count.rows + 1 } : { jigyoNo, basyoNo, nendo, rows: 1 });
        });
    });
    counts.forEach((g) => {
        if (g.rows > MAX_ROWS_PER_JIGYO) {
            messages.push(getMessage('WLP029-0035', jigyoLabel(g), formatCount(g.rows), formatCount(MAX_ROWS_PER_JIGYO)));
        }
    });
    return messages;
}

/**
 * @param {Array} parsedFiles checkCategory1 の parsedFiles
 * @returns {Array<{key: string, jigyoNo: string, basyoNo: string, nendo: string, files: object}>}
 *   files：登録対象ごとの行 [{ file, lineNo, data }]（file はエラー出力に使う対象ファイルの情報）
 */
function groupByJigyo(parsedFiles) {
    const groups = new Map();
    parsedFiles.forEach((parsed) => {
        const file = { fileKey: parsed.fileKey, label: parsed.label, fileName: parsed.fileName, order: parsed.order };
        parsed.rows.forEach(({ lineNo, data }) => {
            const key = jigyoKeyOf(data);
            if (!groups.has(key)) {
                const files = Object.fromEntries(FILE_KEYS.map((fileKey) => [fileKey, []]));
                groups.set(key, { key, jigyoNo: data.jigyoNo, basyoNo: data.basyoNo, nendo: data.nendo, files });
            }
            groups.get(key).files[parsed.fileKey].push({ file, lineNo, data });
        });
    });
    return [...groups.values()];
}

/**
 * 【計測】処理時間の計測（件数測定用。測定後に削除）
 * lap(名称) で前回からの経過時間を記録し、print() でコンソールに「【計測】」として出力する
 */
function createTimer() {
    const start = performance.now();
    let last = start;
    const laps = [];
    return {
        lap(name) {
            const now = performance.now();
            laps.push({ 処理: name, 秒: ((now - last) / 1000).toFixed(1) });
            last = now;
        },
        print() {
            // console.table は Proxy(Array) と表示されるため、文字列で出力する
            const lines = laps.map((l) => `  ${l.処理}：${l.秒} 秒`);
            // eslint-disable-next-line no-console
            console.log(`【計測】合計 ${((performance.now() - start) / 1000).toFixed(1)} 秒\n${lines.join('\n')}`);
        }
    };
}

/** 整理結果をログに出力する（開発用） */
function outputGroupLog(groups) {
    // eslint-disable-next-line no-console
    console.log(`【事業単位の整理】事業数 ${groups.length} 件`);
    // eslint-disable-next-line no-console
    console.table(
        groups.map((g) => ({
            従事事業No: g.jigyoNo,
            従事場所No: g.basyoNo,
            実施年度: g.nendo,
            従事事業: g.files[FILE_KEY.JIGYO].length,
            明細: g.files[FILE_KEY.MEISAI].length,
            応募: g.files[FILE_KEY.OUBO].length,
            応募明細: g.files[FILE_KEY.OUBO_MEISAI].length,
            割当: g.files[FILE_KEY.WARIATE].length,
            実績: g.files[FILE_KEY.JISSEKI].length
        }))
    );
}

// ============================================================
// 整合性チェック
// ============================================================
/**
 * 他のファイルの行・既存データとの関連を判定する（設計書「31」区分 2）。ファイル内チェックのエラーが 0 件の場合のみ行う。
 * LWC と Apex の 2 つで行い、並行して実行する（runCategory2）。
 * ・LWC：取込データの行どうしの関連（ファイル・行・事業をまたぐ検索）。他の事業の取込データとの重複はここでエラーにする。
 *   同じ事業の行の関連（応募・明細・実績の有無、募集人数、割当の件数）も LWC で求め、既存データと合わせて判定するため Apex に渡す。
 * ・Apex：既存データ（DB）との関連。同じ事業の行の関連は LWC が求めた値（行・事業に付けて渡す。toCategory2Jigyo）を使い、
 *   Apex の中では行どうしを検索しない。行を CATEGORY2_BATCH_ROWS 行・CATEGORY2_BATCH_JIGYO 事業ずつ順番に呼び出す（読み取りのみ。事業の途中で分かれる場合がある）。
 * ・Apex のエラーは { fileKey, lineNo, checkNo, messageId, x, y, z } で受け取り、文言はこのファイルのメッセージで作る。
 */
const CATEGORY2_BATCH_ROWS = 2000; // 1 回の Apex 呼出しの行数（6 ファイルの合計）【要確認 F-7】
// 1 回の Apex 呼出しの事業数。既存データは事業ごとに取得するため、事業が多いと取得行数（上限 50,000）が増える（「44」）【要確認 F-7】
const CATEGORY2_BATCH_JIGYO = 10;

// 取込データの従事事業の応募時入力項目フラグ（Apex No.49～54）
// 対象税目フラグ（No.52・96）も渡す
const OUBO_FLAG_ITEMS = [
    ...['hisuYobi', 'hisuKanoHi', 'hisuKiboNisu', 'hisuSkill', 'niniSkill', 'niniSkillToki', 'niniTyosyo', 'niniSodan'],
    ...TAISYO_ZEIMOKU.map(([name]) => name)
];

/**
 * 他の事業の取込データとの重複（No.70・71・93・94 の取込データの部分。WLP029-0022）
 * Apex は事業を分けて呼び出すため、事業をまたぐ取込データの判定は LWC で行う。
 * 同じ事業の取込データ・既存データの判定は Apex（Juj_JigyoCsvCheckController）で行う。日単位で判定する【要確認 D-45】
 */
const CROSS_JIGYO_CHECKS = [
    { fileKey: FILE_KEY.WARIATE, checkNo: 70, target: FILE_KEY.WARIATE, x: '同じ従事年月日の他事業の従事事業割当' },
    { fileKey: FILE_KEY.WARIATE, checkNo: 71, target: FILE_KEY.JISSEKI, x: '同じ従事年月日の他事業の従事事業実績' },
    { fileKey: FILE_KEY.JISSEKI, checkNo: 93, target: FILE_KEY.JISSEKI, x: '同じ従事年月日の他事業の従事事業実績' },
    { fileKey: FILE_KEY.JISSEKI, checkNo: 94, target: FILE_KEY.WARIATE, x: '同じ従事年月日の他事業の従事事業割当' }
];

function checkCategory2Lwc(groups) {
    // 従事年月日＋登録番号 → 取込データがある事業キー（割当・実績ごと）
    const personDateKey = (data) => `${data.jujiNengapi}|${data.torokuNo}`;
    const index = { [FILE_KEY.WARIATE]: new Map(), [FILE_KEY.JISSEKI]: new Map() };
    groups.forEach((g) => {
        Object.keys(index).forEach((fileKey) => {
            g.files[fileKey].forEach((r) => {
                const k = personDateKey(r.data);
                if (!index[fileKey].has(k)) {
                    index[fileKey].set(k, new Set());
                }
                index[fileKey].get(k).add(g.key);
            });
        });
    });

    const errors = [];
    groups.forEach((g) => {
        CROSS_JIGYO_CHECKS.forEach((check) => {
            g.files[check.fileKey].forEach((r) => {
                const keys = index[check.target].get(personDateKey(r.data));
                if (keys && [...keys].some((key) => key !== g.key)) {
                    errors.push(createError(KUBUN.CATEGORY2, r.file, r.lineNo, check.checkNo, 'WLP029-0022', check.x));
                }
            });
        });
    });
    return errors;
}

/**
 * 1 事業分の Apex に渡す形を作る
 * Apex は事業の一部の行だけを受け取る場合があるため、同じ事業の取込データとの関連は事業の全行からここで求める
 * @returns {{ header: object, rows: Array }} header：事業キーと事業単位の値、rows：行（csv～ に関連の判定結果）
 */
function toCategory2Jigyo(g) {
    const F = FILE_KEY;
    const ownSlot = (d) => slotKey(d.kaisiJikoku, d.syuryoJikoku);
    const personDateSlot = (d, date) => `${d.torokuNo}|${date}|${ownSlot(d)}`;
    const meisaiJikantai = new Map(g.files[F.MEISAI].map((r) => [r.data.jisiNengapi, toJikantaiText(r.data)])); // 実施年月日 → 時間帯（D-55）
    const flaggedCount = new Map(); // 従事年月日 → 時間帯 → 割当フラグ＝1 または 確定フラグ＝1 の割当の件数（D-44：時間帯単位）
    g.files[F.WARIATE].forEach(({ data }) => {
        if (data.wariFlag === FLAG_ON || data.kakuteiFlag === FLAG_ON) {
            const bySlot = flaggedCount.get(data.jujiNengapi) || new Map();
            bySlot.set(ownSlot(data), (bySlot.get(ownSlot(data)) || 0) + 1);
            flaggedCount.set(data.jujiNengapi, bySlot);
        }
    });
    const flaggedText = (date) => [...(flaggedCount.get(date) || new Map())].map(([k, n]) => `${k}:${n}`).join(JIKANTAI_SEPARATOR);
    const ouboNos = new Set(g.files[F.OUBO].map((r) => r.data.torokuNo));
    const ouboMeisaiNos = new Set(g.files[F.OUBO_MEISAI].map((r) => r.data.torokuNo));
    const jissekiKeys = new Set(g.files[F.JISSEKI].map((r) => personDateSlot(r.data, r.data.jujiNengapi)));

    // ファイルごとの 行の関連（Apex RowData の csv～）
    const relationOf = {
        [F.JIGYO]: () => ({}),
        [F.MEISAI]: (d) => ({ csvFlaggedBySlot: flaggedText(d.jisiNengapi) }), // No.39
        [F.OUBO]: (d) => ({ csvHasOuboMeisai: ouboMeisaiNos.has(d.torokuNo) }), // No.50
        [F.OUBO_MEISAI]: (d) => ({
            csvHasOubo: ouboNos.has(d.torokuNo), // No.59
            csvHasMeisai: meisaiJikantai.has(d.jujiKanoBi), // No.60
            csvMeisaiJikantai: meisaiJikantai.get(d.jujiKanoBi) ?? null // No.60（時間帯）
        }),
        [F.WARIATE]: (d) => ({
            csvHasMeisai: meisaiJikantai.has(d.jujiNengapi), // No.69
            csvMeisaiJikantai: meisaiJikantai.get(d.jujiNengapi) ?? null, // No.69・72
            csvFlaggedCount: flaggedCount.get(d.jujiNengapi)?.get(ownSlot(d)) || 0, // No.72（同じ時間帯）
            csvHasJisseki: jissekiKeys.has(personDateSlot(d, d.jujiNengapi)) // No.73（同じ時間帯）
        }),
        [F.JISSEKI]: (d) => ({
            csvHasMeisai: meisaiJikantai.has(d.jujiNengapi), // No.92
            csvMeisaiJikantai: meisaiJikantai.get(d.jujiNengapi) ?? null // No.92（時間帯）
        })
    };

    const csvJigyo = g.files[F.JIGYO][0]; // キー重複はファイル内チェック済みのため 1 行
    const header = {
        key: g.key,
        jigyoNo: g.jigyoNo,
        basyoNo: g.basyoNo,
        nendo: g.nendo,
        hasCsvJigyo: Boolean(csvJigyo), // No.29
        hasCsvMeisai: g.files[F.MEISAI].length > 0, // No.69・92
        csvJigyoFlags: csvJigyo ? Object.fromEntries(OUBO_FLAG_ITEMS.map((n) => [n, csvJigyo.data[n] ?? ''])) : null // No.49～54
    };
    const rows = FILE_KEYS.flatMap((fileKey) =>
        g.files[fileKey].map((r) => ({ fileKey, lineNo: r.lineNo, data: r.data, ...relationOf[fileKey](r.data) }))
    );
    return { header, rows };
}

/**
 * Apex に渡すリクエスト（JSON 文字列）を CATEGORY2_BATCH_ROWS 行・CATEGORY2_BATCH_JIGYO 事業ずつ作る。
 * 行が多い事業は複数のリクエストに分ける
 */
function toCategory2Requests(groups, batchRows = CATEGORY2_BATCH_ROWS, batchJigyo = CATEGORY2_BATCH_JIGYO) {
    const requests = [];
    let jigyoList = [];
    let count = 0;
    const flush = () => {
        if (jigyoList.length > 0) {
            requests.push(JSON.stringify({ jigyoList }));
            jigyoList = [];
            count = 0;
        }
    };
    groups.forEach((g) => {
        const { header, rows } = toCategory2Jigyo(g);
        if (jigyoList.length >= batchJigyo) {
            flush();
        }
        for (let i = 0; i < rows.length; ) {
            const take = Math.min(batchRows - count, rows.length - i);
            jigyoList.push({ ...header, rows: rows.slice(i, i + take) });
            count += take;
            i += take;
            if (count >= batchRows) {
                flush();
            }
        }
    });
    flush();
    return requests;
}

/** Apex のエラーを共通の形にする（null の置換値は空にする） */
function fromApexError(e, filesByKey, kubun = KUBUN.CATEGORY2) {
    return createError(
        kubun,
        filesByKey[e.fileKey],
        e.lineNo,
        e.checkNo,
        e.messageId,
        e.x ?? '',
        e.y ?? '',
        e.z ?? ''
    );
}

// ============================================================
// 登録
// ============================================================
/**
 * 事業単位の登録（設計書「32-2」）。チェック（区分 1・2）でエラーが 0 件の場合のみ行う。
 * ・事業を行数でまとめて Apex（registerJigyo）に渡し、順番に呼び出す（toRegisterPacks）。Apex は事業ごとに Savepoint を設定し、
 *   エラーの事業だけ取り消す（1 事業＝1 トランザクション相当。一部の事業の失敗を許容する。F-2）。
 *   1 回の呼出しは 1 トランザクションのため、ガバナ制限（DML 文 150・SOQL 100 等）はまとめた事業の合計で数える。
 *   ガバナ制限のエラーはその呼出しの事業がすべて未登録になる（「44」）。
 * ・登録のエラーはチェックのエラーと同じ形で集め、登録結果（登録済み・未登録の事業）と合わせてエラーログに出力する（F-3）。
 * ・失敗した事業の再取込：登録済みの事業を CSV から削除して取り込み直す（11/12 本人）。
 */
// 1 回の Apex 呼出しにまとめる上限（「44」。小さい事業が多い取込で呼出しの往復を減らす）【要確認 A-1・F-7】
// ・行数：6 ファイルの行の合計。これを超える事業は 1 事業だけで呼び出す
// ・事業数：DML 文（1 事業 最大 9）・SOQL（実績のトリガ等で 1 事業 約 3）の合計を抑える
const REGISTER_ROWS_PER_CALL = 2000;
const REGISTER_JIGYO_PER_CALL = 10;

/** 6 ファイルの行の合計 */
const rowCountOf = (g) => FILE_KEYS.reduce((sum, fileKey) => sum + g.files[fileKey].length, 0);

/**
 * No.5-4 1 事業の登録の DML 行数（エラーは実績の最初の行に付ける。既存の割当の件数が必要なため、整合性チェックで判定する）
 * 既存の割当の更新は実績の行だけで発生するため、超える場合は必ず実績の行がある（取込データの行数だけなら No.5-3 で 6,000 行以内）
 * @param {Map<string, number>} wariUpdateCounts 事業キー → 従事フラグを更新する既存の割当の件数（Apex の整合性チェックの結果）
 */
function checkDmlRows(groups, wariUpdateCounts) {
    return groups
        .filter((g) => rowCountOf(g) + (wariUpdateCounts.get(g.key) || 0) > MAX_DML_ROWS_PER_JIGYO)
        .map((g) => {
            const first = g.files[FILE_KEY.JISSEKI].reduce((a, b) => (b.lineNo < a.lineNo ? b : a));
            return createError(KUBUN.CATEGORY2, first.file, first.lineNo, 5.4, 'WLP029-0036', jigyoLabel(g), formatCount(SAFE_JISSEKI_ROWS));
        });
}

/** 登録の呼出し単位にまとめる（事業の順番のまま。REGISTER_ROWS_PER_CALL 行・REGISTER_JIGYO_PER_CALL 事業まで） */
function toRegisterPacks(groups, maxRows = REGISTER_ROWS_PER_CALL, maxJigyo = REGISTER_JIGYO_PER_CALL) {
    const packs = [];
    let pack = [];
    let rows = 0;
    groups.forEach((g) => {
        const n = rowCountOf(g);
        if (pack.length > 0 && (rows + n > maxRows || pack.length >= maxJigyo)) {
            packs.push(pack);
            pack = [];
            rows = 0;
        }
        pack.push(g);
        rows += n;
    });
    if (pack.length > 0) {
        packs.push(pack);
    }
    return packs;
}

/** コード変換表の値をそのまま渡すコード項目（選択リストではない項目。口座指定＝チェックボックス）。それ以外はコードをそのまま渡す */
const NON_PICKLIST_CODES = new Set(['kozaSitei', 'taisyo']);

/**
 * 登録時の コード項目 → 登録する値（値がない項目は含めない）
 * ・選択リスト：コードをそのまま渡す（全オブジェクトの選択リストは API 参照名＝コード。従事事業 11/16、実績 11/19 本人。D-53）
 * ・NON_PICKLIST_CODES：コード変換表（CODE_TABLE）の値を渡す
 */
function toApiValues(fileKey, data) {
    const api = {};
    LAYOUTS[fileKey].forEach((column) => {
        if (column.type !== TYPE.CODE) {
            return;
        }
        const code = data[column.name];
        const value = toApiValue(column.code, code);
        if (value !== null && value !== undefined) {
            api[column.name] = NON_PICKLIST_CODES.has(column.code) ? String(value) : String(code);
        }
    });
    return api;
}

/** 1 事業分の登録の形（整合性チェックと同じ形＋行の api。事業の全行） */
function toRegisterJigyo(g) {
    const { header, rows } = toCategory2Jigyo(g);
    return { ...header, rows: rows.map((r) => ({ ...r, api: toApiValues(r.fileKey, r.data) })) };
}

/** 事業の最初の行（ファイルの順・行番号の順。Apex の呼出しが失敗した場合のエラーの行） */
function firstRowOf(g) {
    for (const fileKey of FILE_KEYS) {
        if (g.files[fileKey].length > 0) {
            return g.files[fileKey].reduce((a, b) => (b.lineNo < a.lineNo ? b : a));
        }
    }
    return null;
}

// ============================================================
// 画面（コンポーネント）
// ============================================================
const CSV_EXTENSION = /\.csv$/i;
const UNEXPECTED_ERROR = '予期しないエラーが発生しました。';

export default class JujJigyoCsvUploader extends LightningElement {
    // モーダルの表示状態を管理するフラグ（true: 表示, false: 非表示）
    @track isModalOpen = false;
    modalTitle = '';
    modalMessage = '';
    isLoading = false;
    // 画面上部のエラーメッセージ（ファイル単位のエラー）
    headerMessages = [];
    successMessage = ''; // 登録成功のメッセージ（画面頭部。次の操作まで表示）
    // 取込ユーザ（ユーザ種別・支部コード）。共通部品 Juj_CommonController.getLoginUserInfo から取得（コントローラで変換）
    loginUser;
    // 選択したファイル（行の id → File）
    selectedFiles = {};
    // 行単位のエラー（ポップアップ・ダウンロード用。createErrorLog の戻り値）
    errorLog = null;
    // 登録の進捗（登録中のみ）
    progressMessage = '';
    isErrorModalOpen = false;

    @track rows = [
        { id: '1', fileKey: FILE_KEY.JIGYO, label: '従事事業ヘッダ', fileName: '', isChecked: false },
        { id: '2', fileKey: FILE_KEY.MEISAI, label: '従事事業明細', fileName: '', isChecked: false },
        { id: '3', fileKey: FILE_KEY.OUBO, label: '従事事業応募ヘッダ', fileName: '', isChecked: false },
        { id: '4', fileKey: FILE_KEY.OUBO_MEISAI, label: '従事事業応募明細', fileName: '', isChecked: false },
        { id: '5', fileKey: FILE_KEY.WARIATE, label: '従事事業割当', fileName: '', isChecked: false },
        { id: '6', fileKey: FILE_KEY.JISSEKI, label: '従事事業実績', fileName: '', isChecked: false }
    ];

    connectedCallback() {
        this.loadLoginUser();
    }

    async loadLoginUser() {
        try {
            this.loginUser = await getLoginUserInfo();
        } catch (error) {
            this.showHeaderMessages([error?.body?.message || UNEXPECTED_ERROR]);
        }
    }

    handleBrowseClick(event) {
        const rowId = event.target.dataset.id;
        const fileInput = this.template.querySelector(`input[data-fileid="${rowId}"]`);
        if (fileInput) {
            // 同じファイル（修正後の CSV 等）を選び直した場合も change が発生するよう、選択値を空にしてから開く
            fileInput.value = null;
            fileInput.click();
        }
    }

    handleFileChange(event) {
        const rowId = event.target.dataset.fileid;
        const file = event.target.files[0];

        if (file) {
            const rowIndex = this.rows.findIndex((row) => row.id === rowId);

            if (rowIndex !== -1) {
                // event.target.value を使用してブラウザが提供できる最大のパス情報（fakepath）を取得
                this.rows[rowIndex].fileName = event.target.value;
                this.selectedFiles[rowId] = file;
                // ファイルを選択したら当該行のチェックボックスをオンにする（12/14。オフにすれば登録対象外）
                this.rows[rowIndex].isChecked = true;
                // ファイルを選び直したら、前回の取込のエラー（画面のメッセージ・エラー内容）を消す
                this.clearErrors();
            }
        }
    }

    handleCheckboxChange(event) {
        const rowId = event.target.dataset.id;
        const checked = event.target.checked;
        const rowIndex = this.rows.findIndex((row) => row.id === rowId);

        if (rowIndex !== -1) {
            this.rows[rowIndex].isChecked = checked;
        }
    }

    handleClear() {
        this.rows = this.rows.map((row) => {
            return { ...row, fileName: '', isChecked: false };
        });
        this.selectedFiles = {};
        this.headerMessages = [];
        this.successMessage = '';
        this.errorLog = null;

        // 画面のチェックは row.isChecked と連動（checked={row.isChecked}）。念のため DOM も外す
        // （lightning-input の type は属性に出ないため [type="checkbox"] では取得できない。data-id で取得する）
        const checkboxes = this.template.querySelectorAll('lightning-input[data-id]');
        checkboxes.forEach((checkbox) => {
            checkbox.checked = false;
        });

        const fileInputs = this.template.querySelectorAll('input[type="file"]');
        fileInputs.forEach((input) => {
            input.value = null;
        });
    }

    // 戻るボタン：従事事業メニュー（juj_JigyoMenu）が遷移元の画面に戻す（応募画面と同じ back イベント）
    handleBack() {
        this.dispatchEvent(new CustomEvent('back'));
    }

    // 登録ボタン：ファイル単位のチェック（No.1～3）の後、確認ダイアログを表示する
    handleRegisterClick() {
        this.headerMessages = [];
        this.successMessage = '';
        this.errorLog = null;
        const errors = this.checkSelectedFiles();
        if (errors.length > 0) {
            this.showHeaderMessages(errors);
            return;
        }
        this.modalTitle = CONFIRM_REGISTER.title;
        this.modalMessage = CONFIRM_REGISTER.message;
        this.isModalOpen = true;
    }

    // 「登録」ボタン押下時にモーダルを表示する処理
    openModal() {
        this.isModalOpen = true;
    }

    // モーダル内の「キャンセル」や「×」アイコン押下時にモーダルを閉じる処理
    closeModal() {
        this.isModalOpen = false;
        this.buttonFlg = 0;
    }

    // モーダル内の「はい」：取込（チェック → 登録）
    async handleConfirmSave() {
        this.isModalOpen = false;
        this.isLoading = true;
        try {
            await this.runImport();
        } catch (error) {
            this.showHeaderMessages([error?.body?.message || error?.message || UNEXPECTED_ERROR]);
        } finally {
            this.isLoading = false;
        }
    }

    // ========== 取込 ==========

    // No.1 対象ファイル選択／No.2 ファイル必須選択／No.3 ファイル形式
    checkSelectedFiles() {
        const checkedRows = this.rows.filter((row) => row.isChecked);
        if (checkedRows.length === 0) {
            return [getMessage('WLP029-0001')];
        }
        const errors = [];
        checkedRows.forEach((row) => {
            const file = this.selectedFiles[row.id];
            if (!file) {
                errors.push(getMessage('WLP029-0002', row.label));
            } else if (!CSV_EXTENSION.test(file.name)) {
                errors.push(`${row.label}：${getMessage('SYSTEM-6102', 'CSV')}`);
            }
        });
        return errors;
    }

    async runImport() {
        const timer = createTimer(); // 【計測】件数測定用（測定後に削除）
        if (!this.loginUser) {
            await this.loadLoginUser();
            if (!this.loginUser) {
                return;
            }
        }

        // ファイルの読込（No.4 データ存在・読込不可は画面に表示し、そのファイルのチェックは行わない）
        const checkedRows = this.rows.filter((row) => row.isChecked);
        const results = await Promise.all(checkedRows.map((row) => readCsv(this.selectedFiles[row.id])));
        const fileErrors = [];
        const files = [];
        checkedRows.forEach((row, i) => {
            const result = results[i];
            const file = {
                fileKey: row.fileKey,
                label: row.label,
                fileName: this.selectedFiles[row.id].name,
                order: Number(row.id),
                rows: result.rows
            };
            if (!result.ok) {
                fileErrors.push(createError(KUBUN.CATEGORY1, file, null, 5, 'SYSTEM-6104'));
            } else if (result.rows.length === 0) {
                fileErrors.push(createError(KUBUN.CATEGORY1, file, null, 4, 'SYSTEM-6103'));
            } else {
                files.push(file);
            }
        });
        const screenErrors = fileErrors.map((e) => `${e.label}：${e.message}`);

        // No.5-2・5-3 件数上限（超えた場合はチェック・登録を行わない）
        const limitErrors = checkRowLimits(files);
        if (limitErrors.length > 0) {
            this.showHeaderMessages([...screenErrors, ...limitErrors]);
            timer.print();
            return;
        }

        // ファイル内チェック（行単位のエラーはログに出力する。ファイル単位のエラーもある場合は、見落とさないようログ・ポップアップに含める）
        let parsedFiles = [];
        if (files.length > 0) {
            const category1 = checkCategory1(files, this.loginUser);
            const logErrors = category1.errors.length > 0 ? [...fileErrors, ...category1.errors] : [];
            outputLog(KUBUN.CATEGORY1, logErrors);
            if (logErrors.length > 0) {
                screenErrors.push(getMessage('SYSTEM-6105'));
                this.showErrorLog(logErrors);
            }
            parsedFiles = category1.parsedFiles;
        }
        timer.lap('読込・ファイル内チェック');
        if (screenErrors.length > 0) {
            this.showHeaderMessages(screenErrors);
            timer.print();
            return;
        }

        // ② 事業単位の整理
        const groups = groupByJigyo(parsedFiles);
        outputGroupLog(groups);

        // ③④ 整合性チェック（行単位のエラーはログに出力する）
        const category2Errors = await this.runCategory2(groups, parsedFiles);
        timer.lap(`整合性チェック（エラー ${category2Errors.length} 件）`);
        outputLog(KUBUN.CATEGORY2, category2Errors);
        if (category2Errors.length > 0) {
            this.showHeaderMessages([getMessage('SYSTEM-6105')]);
            this.showErrorLog(category2Errors);
            timer.lap('エラー表示');
            timer.print();
            return;
        }

        // ⑤ 事業単位の登録
        await this.runRegister(groups, parsedFiles);
        timer.lap(`登録（事業 ${groups.length} 件、行 ${parsedFiles.reduce((sum, f) => sum + f.rows.length, 0)} 行）`);
        timer.print();
    }

    /**
     * 事業単位の登録（「32-2」）。事業を行数でまとめて順番に Apex に渡す（toRegisterPacks。並列にしない。F-7）
     * ・すべて登録済み：完了メッセージを表示し、画面を初期表示の状態に戻す
     * ・未登録の事業あり：WLP029-0032 を表示し、エラーログ（登録結果＋エラー）をポップアップで知らせる
     */
    async runRegister(groups, parsedFiles) {
        const filesByKey = Object.fromEntries(parsedFiles.map((f) => [f.fileKey, f]));
        const groupByKey = new Map(groups.map((g) => [g.key, g]));
        const registered = [];
        const failed = [];
        const errors = [];
        // 進捗：事業の件数と、全ファイルの行数（1 回の呼出しが終わるごとに更新）
        const totalRows = groups.reduce((sum, g) => sum + rowCountOf(g), 0);
        const fmt = (n) => n.toLocaleString('ja-JP');
        let doneJigyo = 0;
        let doneRows = 0;
        try {
            for (const chunk of toRegisterPacks(groups)) {
                this.progressMessage = `登録中です（${fmt(doneJigyo)} / ${fmt(groups.length)} 件、${fmt(doneRows)} / ${fmt(totalRows)} 行）`;
                try {
                    // eslint-disable-next-line no-await-in-loop
                    const result = await registerJigyo({ requestJson: JSON.stringify({ jigyoList: chunk.map(toRegisterJigyo) }) });
                    (result.results || []).forEach((r) => {
                        const g = groupByKey.get(r.key);
                        if (r.registered) {
                            registered.push(g);
                        } else {
                            failed.push(g);
                            errors.push(...(r.errors || []).map((e) => fromApexError(e, filesByKey, KUBUN.REGISTER)));
                        }
                    });
                } catch (e) {
                    // 呼出し自体のエラー（ガバナ制限 等）：この呼出しの事業はすべて未登録（Apex のトランザクションごと取り消される）
                    const message = e?.body?.message || e?.message || UNEXPECTED_ERROR;
                    chunk.forEach((g) => {
                        failed.push(g);
                        const first = firstRowOf(g);
                        errors.push(createError(KUBUN.REGISTER, first.file, first.lineNo, null, 'WLP029-0031', message));
                    });
                }
                doneJigyo += chunk.length;
                doneRows += chunk.reduce((sum, g) => sum + rowCountOf(g), 0);
            }
        } finally {
            this.progressMessage = '';
        }

        outputLog(KUBUN.REGISTER, errors);
        if (failed.length === 0) {
            const message = getMessage('WLP029-0033', String(registered.length));
            this.dispatchEvent(new ShowToastEvent({ title: message, variant: 'success' }));
            this.handleClear();
            // トーストは数秒で消えるため、画面頭部にも表示する（次の操作まで残す）
            this.successMessage = message;
            return;
        }
        this.showHeaderMessages([getMessage('WLP029-0032', String(registered.length), String(failed.length))]);
        this.showErrorLog(errors, { registered, failed });
    }

    /**
     * 整合性チェック：LWC（取込データの行どうしの関連）と Apex（既存データとの関連）を並行して行う
     * Apex の呼出しを先に開始し、応答を待つ間に LWC のチェックを行う
     */
    async runCategory2(groups, parsedFiles) {
        const filesByKey = Object.fromEntries(parsedFiles.map((f) => [f.fileKey, f]));
        const apexResult = this.callCategory2Apex(toCategory2Requests(groups), filesByKey);
        const lwcErrors = checkCategory2Lwc(groups);
        const { errors: apexErrors, wariUpdateCounts } = await apexResult;
        const errors = [...lwcErrors, ...apexErrors, ...checkDmlRows(groups, wariUpdateCounts)];
        // 同じ行はチェック No. の順にする（LWC と Apex のエラーが混ざるため）
        return errors.sort((a, b) => a.order - b.order || a.lineNo - b.lineNo || a.checkNo - b.checkNo);
    }

    /** Apex の整合性チェックを順番に呼び出す（5 秒を超える同期リクエストは組織全体で同時 10 件までのため、並列にしない【要確認 F-7】） */
    async callCategory2Apex(requests, filesByKey) {
        const errors = [];
        const wariUpdateCounts = new Map(); // 事業キー → 従事フラグを更新する既存の割当の件数（事業が複数の呼出しに分かれるため合計する。No.5-4）
        for (const requestJson of requests) {
            // eslint-disable-next-line no-await-in-loop
            const result = await checkCategory2({ requestJson });
            errors.push(...(result.errors || []).map((e) => fromApexError(e, filesByKey)));
            Object.entries(result.wariUpdateCounts || {}).forEach(([key, n]) => {
                wariUpdateCounts.set(key, (wariUpdateCounts.get(key) || 0) + n);
            });
        }
        return { errors, wariUpdateCounts };
    }

    // ========== メッセージ ==========

    showHeaderMessages(messages) {
        this.headerMessages = [...new Set(messages)]; // 同一文言は 1 件（html の key の重複防止）
    }

    get hasHeaderMessages() {
        return this.headerMessages.length > 0;
    }

    // ========== エラーログのポップアップ ==========

    // チェック終了時に自動で表示する（閉じた後は画面の「エラー内容を表示」から再表示できる）
    showErrorLog(errors, summary = null) {
        this.errorLog = createErrorLog(errors, new Date(), summary);
        this.isErrorModalOpen = true;
    }

    clearErrors() {
        this.headerMessages = [];
        this.successMessage = '';
        this.errorLog = null;
        this.isErrorModalOpen = false;
    }

    get hasErrorLog() {
        return this.errorLog !== null;
    }

    get errorModalMessage() {
        return `エラーが ${this.errorLog.total} 件見つかりました。`;
    }

    // 登録時のエラー（一部の事業は登録済みの場合がある）
    get isRegisterErrorLog() {
        return Boolean(this.errorLog?.summary);
    }

    get registerSummaryMessage() {
        const { registered, failed } = this.errorLog.summary;
        return `登録済み ${registered.length} 件、未登録 ${failed.length} 件（従事事業）`;
    }

    get hasProgressMessage() {
        return this.progressMessage !== '';
    }

    openErrorModal() {
        this.isErrorModalOpen = true;
    }

    closeErrorModal() {
        this.isErrorModalOpen = false;
    }

    handleDownloadErrorLog() {
        downloadText(this.errorLog.fileName, this.errorLog.text);
        this.isErrorModalOpen = false;
    }
}
