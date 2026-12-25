/**
 * JUJ082 応募情報検索（JUJ080 の子コンポーネントとしてモーダル表示する）
 *
 * 呼出し元（JUJ080）：
 *   <c-juj_-oubojouhoukensaku-model jigyo-key={jigyoKey} jigyo={jigyo} basyo-name={basyoName} key-readonly={isJigyoKeyReadonly}
 *             onselect={...} onclose={...}></c-juj_-oubojouhoukensaku-model>
 * イベント：
 *   select … 応募行の「選択」押下時。detail = { applicationId }
 *   close  … 閉じるボタン押下時
 */
import { LightningElement, api, wire } from 'lwc';
import { getObjectInfos } from 'lightning/uiObjectInfoApi';
// 汎用マスタの対象年度（取得できない場合は ''）
import getHanyouMasterTaisyoNendo from '@salesforce/apex/Juj_CommonController.getHanyouMasterTaisyoNendo';

import apexSearch from '@salesforce/apex/Juj_OubojouhoukensakuModelController.search';
import getJigyo from '@salesforce/apex/Juj_OubojouhoukensakuModelController.getJigyo';
import getName from '@salesforce/apex/Juj_OubojouhoukensakuModelController.getName';

// ========== 多重押下防止（Apex 実行中のスピナー管理。実装ガイド 案2：各画面に内包する） ==========
// Apex の実行中は画面全体をスピナーで覆い、クリック等の操作を受け付けない
let pendingApexCount = 0;
const pendingApexListeners = new Set();

function notifyApexPendingChanged() {
    const isRunning = pendingApexCount > 0;
    pendingApexListeners.forEach((listener) => listener(isRunning));
}

function subscribeApexPending(listener) {
    pendingApexListeners.add(listener);
    listener(pendingApexCount > 0);
    return () => pendingApexListeners.delete(listener);
}

// 処理（Promise）が終わるまでスピナーを表示する
function trackApexPending(promise) {
    pendingApexCount++;
    if (pendingApexCount === 1) {
        notifyApexPendingChanged();
    }
    return Promise.resolve(promise).finally(() => {
        pendingApexCount--;
        if (pendingApexCount === 0) {
            notifyApexPendingChanged();
        }
    });
}

// Apex メソッドをスピナー表示付きの関数にする（@wire のメソッドは対象外）
function withApexSpinner(apexMethod) {
    return (...args) => {
        let promise;
        try {
            promise = apexMethod(...args);
        } catch (error) {
            promise = Promise.reject(error);
        }
        return trackApexPending(promise);
    };
}

// ※ getHanyouMasterTaisyoNendo・getJigyo・getName はラップしない（JUJ080 と同じ。フォーカスアウトで呼び出すため）。
//   画面ロード・子画面からの戻り・ボタンの処理では、呼出し側で trackApexPending によりスピナーを表示する
const search = withApexSpinner(apexSearch);

// メッセージ【要確認 QA-20】
const MSG = {
    RANGE: (label) => `${label}(From)は${label}(To)以下の値を入力してください。`,
    NENDO_FORMAT: '実施年度は4桁の半角数字（西暦）で入力してください。',
    NUMBER_FORMAT: (label) => `${label}は半角数字で入力してください。`, // 【要確認】文言は暫定（2026/12/25）
    UNEXPECTED: '予期しないエラーが発生しました。'
};

// 実施年度：半角数字4桁（西暦）
const NENDO_PATTERN = /^[0-9]{4}$/;
// 受付番号（From・To）：半角数字
const NUMBER_PATTERN = /^[0-9]+$/;

// 項目ラベルの取得元オブジェクト
const OBO_OBJECT = 'Juji_Jigyo_Oubo__c'; // 従事事業応募
const JIGYO_OBJECT = 'Juji_Jigyo__c'; // 従事事業
const BASYO_OBJECT = 'Juji_Basyo_Master__c'; // 従事場所マスタ
const MEMBER_OBJECT = 'Contact'; // 会員（取引先責任者）
const SODANIN_OBJECT = 'Soudanin_Master__c'; // 相談員マスタ
const OFFICE_OBJECT = 'Account'; // 事務所・法人

// 画面項目 → [オブジェクト, 項目名, 既定ラベル]（項目ラベルを取得できない場合は既定ラベル。検索条件・検索結果の列名で共通）
const LABEL_FIELDS = {
    jujiJigyoNo: [JIGYO_OBJECT, 'Juji_Juji_Jigyo_No__c', '従事事業No.'],
    jigyoName: [JIGYO_OBJECT, 'Juji_Juji_Jigyo_Name__c', '従事事業名'],
    jisiNendo: [JIGYO_OBJECT, 'Juji_Jisi_Nendo__c', '実施年度'],
    jujiBasyoNo: [BASYO_OBJECT, 'JujM_Juji_Basyo_No__c', '従事場所No.'],
    basyoName: [BASYO_OBJECT, 'JujM_Juji_Basyo_Name__c', '従事場所名'],
    shibuCode: [OFFICE_OBJECT, 'Jims_Sibu_Code__c', '支部コード'],
    uketukeNo: [OBO_OBJECT, 'Oubo_Uketuke_No__c', '受付番号'],
    torokuNo: [MEMBER_OBJECT, 'Kaii_Toroku_No__c', '登録番号'],
    sodaninNo: [SODANIN_OBJECT, 'SouM_Sodanin_No__c', '相談員番号'],
    name: [SODANIN_OBJECT, 'SouM_Sodanin_Name__c', '氏名']
};

// 相関（区間）チェックの From／To（画面項目名, 数値比較か）
const RANGES = [
    ['uketukeNo', true],
    ['torokuNo', false],
    ['shibuCode', false],
    ['sodaninNo', false]
];

// 番号 → 名称取得の種別（Apex getName の nameType）
const NAME_TYPES = {
    torokuNo: 'TOROKU', // 登録番号 → 会員氏名
    shibuCode: 'SHIBU', // 支部コード → 支部名
    sodaninNo: 'SODANIN' // 相談員番号 → 相談員氏名
};

// 検索結果の列（列名は labels から設定する。登録日時は固定）
const buildColumns = (labels) => [
    {
        type: 'button',
        initialWidth: 70,
        typeAttributes: { label: '選択', name: 'select_row', title: '選択', variant: 'base' }
    },
    { label: labels.uketukeNo, fieldName: 'uketukeNo', type: 'number', sortable: true, cellAttributes: { alignment: 'left' } },
    { label: labels.torokuNo, fieldName: 'torokuNo', sortable: true },
    { label: labels.sodaninNo, fieldName: 'sodaninNo', sortable: true },
    { label: labels.name, fieldName: 'name', sortable: true },
    { label: labels.jujiJigyoNo, fieldName: 'jujiJigyoNo', sortable: true },
    { label: labels.jigyoName, fieldName: 'jigyoName', sortable: true },
    { label: labels.jujiBasyoNo, fieldName: 'jujiBasyoNo', sortable: true },
    { label: labels.basyoName, fieldName: 'basyoName', sortable: true },
    { label: labels.jisiNendo, fieldName: 'jisiNendo', sortable: true },
    { label: '登録日時', fieldName: 'createdDate', sortable: true }
];

// 共通の検索子画面の重なり順（本画面がモーダルのため 2）
const SUB_SCREEN_LEVEL = 2;
const SUB_JIGYO = 'JUJ110'; // 従事事業検索
const SUB_BASYO = 'JUJ120'; // 従事場所検索
const SUB_SHIBU = 'JUJ130'; // 支部検索
const SUB_JUJISHA = 'JUJ140'; // 従事対象者検索
const SUB_SODANIN = 'JUJ150'; // 相談員情報検索

// 検索子画面の戻り値は数値の場合もあるため文字列にする
const toText = (value) => (value == null ? '' : String(value));

// 入力欄の値の前後の空白を除いて返す（空白のみの入力は未入力として扱う。2026/12/25）
// ※ 除いた結果が画面の保持値と同じ場合は再描画されないため、入力欄にも設定する
const trimInput = (el) => {
    const value = toText(el.value).trim();
    if (el.value !== value) {
        el.value = value;
    }
    return value;
};

const emptyKey = () => ({ jujiJigyoNo: '', jujiBasyoNo: '', jisiNendo: '' });

const emptyCondition = () => ({
    uketukeNoFrom: '',
    uketukeNoTo: '',
    torokuNoFrom: '',
    torokuNoTo: '',
    shibuCodeFrom: '',
    shibuCodeTo: '',
    sodaninNoFrom: '',
    sodaninNoTo: '',
    name: ''
});

// 番号の横に表示する名称
const emptyNames = () => ({
    torokuNoFrom: '',
    torokuNoTo: '',
    shibuCodeFrom: '',
    shibuCodeTo: '',
    sodaninNoFrom: '',
    sodaninNoTo: ''
});

export default class JujOubojouhoukensakuModel extends LightningElement {
    // JUJ080 からの引継ぎ
    @api jigyoKey; // { jujiJigyoNo, jujiBasyoNo, jisiNendo }
    @api jigyo; // 取得済みの事業 { jigyoName, shibuCode, shibuName }
    @api basyoName;
    @api keyReadonly = false; // true＝従事事業基本情報から遷移（従事事業キーは入力不可）

    // 従事事業キー部（画面の値）
    key = emptyKey();
    prevKey = emptyKey();
    currentJigyo = {}; // { jigyoName, shibuCode, shibuName }。{}＝未取得
    currentBasyoName = '';
    isJigyoLoadFailed = false; // 直前の従事事業の取得がエラー（値が変わっていなくても次のフォーカスアウトで取得し直す）

    // 検索条件・結果
    condition = emptyCondition();
    names = emptyNames();
    searchData = [];
    sortBy;
    sortDirection;

    headerMessages = []; // 画面頭部のエラーメッセージ
    isApexRunning = false; // Apex の実行中（スピナーを表示する）
    unsubscribeApexPending;

    // 共通の検索子画面
    subScreenId = null; // 表示中の子画面（null＝非表示）
    subScreenField = null; // 戻り値を設定する検索条件の項目（例：torokuNoFrom）
    subScreenLevel = SUB_SCREEN_LEVEL;

    // 項目ラベルの取得
    objectApiNames = [OBO_OBJECT, JIGYO_OBJECT, BASYO_OBJECT, MEMBER_OBJECT, SODANIN_OBJECT, OFFICE_OBJECT];
    objectInfos;
    // 検索結果の列（項目ラベルの取得後に列名を設定し直す）
    // ※ 再描画のたびに作り直すと列幅・折り返しの設定がリセットされるため、取得時のみ設定する
    columns = buildColumns(this.labels);

    @wire(getObjectInfos, { objectApiNames: '$objectApiNames' })
    wiredObjectInfos(result) {
        this.objectInfos = result;
        this.columns = buildColumns(this.labels);
    }

    // ========== 画面初期化 ==========
    connectedCallback() {
        this.unsubscribeApexPending = subscribeApexPending((isRunning) => {
            this.isApexRunning = isRunning;
        });
        this.lockPageScroll();
        this.initKey();
    }

    disconnectedCallback() {
        if (this.unsubscribeApexPending) {
            this.unsubscribeApexPending();
            this.unsubscribeApexPending = undefined;
        }
        this.unlockPageScroll();
    }

    // 表示中は背面の画面（JUJ080）がマウスホイールでスクロールしないよう、ページのスクロールを止める
    // （閉じたとき＝本コンポーネントが削除されたときに元に戻す）
    // ※ ページの要素を操作できない環境（Lightning Locker 等）では何もしない（画面の処理は続ける）
    lockPageScroll() {
        try {
            this.pageOverflow = document.body.style.overflow;
            document.body.style.overflow = 'hidden';
        } catch (e) {
            // スクロールを止められない場合はそのまま表示する
        }
    }

    unlockPageScroll() {
        try {
            document.body.style.overflow = this.pageOverflow || '';
        } catch (e) {
            // 同上
        }
    }

    // 従事事業キー部を初期表示の状態にする（初期表示・クリアで使用）
    initKey() {
        this.key = { ...emptyKey(), ...(this.jigyoKey || {}) };
        this.prevKey = { ...this.key };
        this.currentJigyo = { ...(this.jigyo || {}) };
        this.currentBasyoName = this.basyoName || '';
        this.isJigyoLoadFailed = false;
        // 従事事業メニューから遷移し、実施年度が空白の場合は汎用マスタの対象年度を設定して事業を取得する
        if (!this.keyReadonly && !this.key.jisiNendo) {
            // 検索・クリア等のボタンの処理で完了を待てるよう、処理中の Promise を保持する
            this.trackInput(trackApexPending(this.setDefaultNendo()));
        }
    }

    async setDefaultNendo() {
        try {
            const nendo = await getHanyouMasterTaisyoNendo();
            // 取得中に実施年度が入力された場合（フォーカスアウト前を含む）は、入力値を優先する
            const isEntered = !!this.key.jisiNendo || !!toText(this.nendoInput?.value).trim();
            if (nendo && !isEntered) {
                this.key = { ...this.key, jisiNendo: nendo };
                await this.onKeyChanged();
            }
        } catch (error) {
            this.showError(error);
        }
    }

    // ========== 従事事業キーのフォーカスアウト ==========
    handleKeyBlur(event) {
        const field = event.target.dataset.field;
        this.key = { ...this.key, [field]: trimInput(event.target) };
        // 実施年度の形式エラーは次の検索ボタン押下まで表示しない
        if (field === 'jisiNendo') {
            this.clearNendoError();
        }
        this.onKeyChanged();
    }

    // ========== フォーカスアウトの処理の待ち合わせ（JUJ080 と同じ）==========
    // 入力後に空白部分をクリックせず直接ボタンを押下すると、フォーカスアウトの処理（従事事業の取得）の完了前に
    // ボタンの処理が動き、検索後に検索結果が消去される等が起きる。そのため、ボタンの処理の最初で完了を待つ
    pendingInputs = new Set();

    trackInput(promise) {
        this.pendingInputs.add(promise);
        promise.finally(() => this.pendingInputs.delete(promise));
        return promise;
    }

    async waitForInputs() {
        while (this.pendingInputs.size > 0) {
            // eslint-disable-next-line no-await-in-loop
            await trackApexPending(Promise.allSettled([...this.pendingInputs]));
        }
    }

    // 従事事業キーの変更（ボタンの処理で完了を待てるよう、処理中の Promise を保持する）
    onKeyChanged() {
        return this.trackInput(this.applyKeyChange());
    }

    async applyKeyChange() {
        // 値が変わっていない場合は何もしない（直前の取得がエラーの場合は取得し直す。2026/12/25）
        const isChanged = !this.isSameKey(this.key, this.prevKey);
        if (!isChanged && !this.isJigyoLoadFailed) {
            return;
        }
        await this.loadJigyo();
        // キーが変わった場合は検索結果を消去する
        if (isChanged) {
            this.searchData = [];
        }
    }

    // 従事場所名・従事事業の取得（JUJ080 と同じ。最終受付番号・入力制御は扱わない）
    // 取得を始めた時点のキーを prevKey（変更前の値）とする
    async loadJigyo() {
        const key = { ...this.key };
        const prevKey = this.prevKey;
        this.prevKey = key;
        this.isJigyoLoadFailed = false;
        // 表示のちらつき防止のため、変わっていない場合は取得結果が返るまで現在の表示を保持する
        if (key.jujiBasyoNo !== prevKey.jujiBasyoNo) {
            this.currentBasyoName = '';
        }
        if (!this.isSameKey(key, prevKey)) {
            this.currentJigyo = {};
        }
        // 従事場所No. がない場合は取得するものがない
        if (!key.jujiBasyoNo) {
            return;
        }
        try {
            const result = await getJigyo({ ...key });
            // 取得中にキーが変わった場合は、古い取得結果を表示しない
            if (!this.isSameKey(key, this.key)) {
                return;
            }
            this.currentBasyoName = result.basyoName || '';
            this.currentJigyo = result.jigyo || {};
        } catch (error) {
            if (!this.isSameKey(key, this.key)) {
                return;
            }
            this.isJigyoLoadFailed = true;
            this.showError(error);
        }
    }

    // ========== 検索条件の入力 ==========
    handleConditionChange(event) {
        const field = event.target.dataset.field;
        this.condition = { ...this.condition, [field]: event.detail.value };
        // 受付番号の形式エラーは入力し直したら消去する（次の検索ボタン押下時に再度チェックする）
        if (event.target.dataset.format === 'number') {
            this.setInputError(event.target, '');
        }
    }

    // ========== 登録番号／支部コード／相談員番号のフォーカスアウト ==========
    // 横に名称を表示する（未入力・取得できない場合は空白）
    // ボタンの処理で完了を待てるよう、処理中の Promise を保持する（クリアの後に名称が表示されるのを防ぐ。2026/12/25）
    handleNoBlur(event) {
        const field = event.target.dataset.field;
        const code = trimInput(event.target);
        this.condition = { ...this.condition, [field]: code };
        this.trackInput(this.loadName(field, code));
    }

    async loadName(field, code) {
        const nameType = NAME_TYPES[field.replace(/(From|To)$/, '')];
        try {
            // 支部名は従事事業の税理士会の支部から取得するため、従事事業キーも渡す
            const name = code ? await getName({ nameType, code, ...this.key }) : null;
            // 取得中に番号が変わった場合は、古い取得結果を表示しない
            if (this.condition[field] === code) {
                this.names = { ...this.names, [field]: name || '' };
            }
        } catch (error) {
            this.showError(error);
        }
    }

    // ========== 検索 ==========
    async handleSearchAction() {
        await this.waitForInputs();
        this.headerMessages = [];
        // 前後の空白を除く（空白のみの入力は未入力として扱う）
        this.condition = Object.fromEntries(Object.entries(this.condition).map(([key, value]) => [key, toText(value).trim()]));
        // すべてチェックしてからまとめて表示する
        const isNumberValid = this.validateNumberFormat();
        const isRangeValid = this.validateRanges();
        const isNendoValid = this.validateNendoFormat();
        if (!isNumberValid || !isRangeValid || !isNendoValid) {
            return;
        }
        try {
            // 従事事業キーが未入力、または従事事業が存在しない場合は 0件
            const result = await search({ conditionJson: JSON.stringify(this.buildCondition()) });
            // 従事事業No.・従事事業名・従事場所No.・従事場所名・実施年度は画面の値を設定する
            this.searchData = result.map((row) => ({
                ...row,
                jujiJigyoNo: this.key.jujiJigyoNo,
                jigyoName: this.currentJigyo.jigyoName,
                jujiBasyoNo: this.key.jujiBasyoNo,
                basyoName: this.currentBasyoName,
                jisiNendo: this.key.jisiNendo
            }));
            this.sortBy = undefined;
            this.sortDirection = undefined;
        } catch (error) {
            // 最大表示件数超過等のエラーは、前回の検索結果をクリアする
            this.searchData = [];
            this.showError(error);
        }
    }

    // 相関（区間）チェック：From ＞ To の場合はエラー（頭部）
    validateRanges() {
        const c = this.condition;
        const labels = this.labels;
        const errors = RANGES.filter(([key, isNumber]) => {
            const from = c[key + 'From'];
            const to = c[key + 'To'];
            if (!from || !to) {
                return false;
            }
            return isNumber ? Number(from) > Number(to) : from > to;
        }).map(([key]) => MSG.RANGE(labels[key]));
        this.headerMessages = errors;
        return errors.length === 0;
    }

    // 受付番号（From・To）：半角数字以外はエラー（項目の下）。未入力はエラーとしない
    validateNumberFormat() {
        const message = MSG.NUMBER_FORMAT(this.labels.uketukeNo);
        return this.numberInputs.reduce((ok, el) => {
            const value = this.condition[el.dataset.field];
            const isValid = !value || NUMBER_PATTERN.test(value);
            this.setInputError(el, isValid ? '' : message);
            return isValid && ok;
        }, true);
    }

    get numberInputs() {
        return [...this.template.querySelectorAll('lightning-input[data-format="number"]')];
    }

    // 項目の下のエラーを設定する（空文字の場合は消去する）
    setInputError(el, message) {
        el.setCustomValidity(message);
        el.reportValidity();
    }

    // 実施年度：入力可の場合のみ、半角数字4桁以外はエラー（項目の下）。未入力はエラーとしない（0件）
    validateNendoFormat() {
        const nendo = this.key.jisiNendo;
        const isValid = this.keyReadonly || !nendo || NENDO_PATTERN.test(nendo);
        const el = this.nendoInput;
        if (el) {
            el.setCustomValidity(isValid ? '' : MSG.NENDO_FORMAT);
            el.reportValidity();
        }
        return isValid;
    }

    clearNendoError() {
        const el = this.nendoInput;
        if (el) {
            el.setCustomValidity('');
            el.reportValidity();
        }
    }

    get nendoInput() {
        return this.template.querySelector('lightning-input[data-field="jisiNendo"]');
    }

    // サーバへ渡す検索条件
    buildCondition() {
        const c = this.condition;
        return {
            ...this.key,
            uketukeNoFrom: c.uketukeNoFrom === '' ? null : Number(c.uketukeNoFrom),
            uketukeNoTo: c.uketukeNoTo === '' ? null : Number(c.uketukeNoTo),
            torokuNoFrom: c.torokuNoFrom,
            torokuNoTo: c.torokuNoTo,
            shibuCodeFrom: c.shibuCodeFrom,
            shibuCodeTo: c.shibuCodeTo,
            sodaninNoFrom: c.sodaninNoFrom,
            sodaninNoTo: c.sodaninNoTo,
            name: c.name
        };
    }

    // ========== 検索結果の並べ替え（画面内。再検索は行わない） ==========
    handleSort(event) {
        const { fieldName, sortDirection } = event.detail;
        const sign = sortDirection === 'asc' ? 1 : -1;
        // 空白は昇順・降順とも末尾とする。ただし受付番号の空白（未採番）は 0 として扱う（昇順で先頭）
        const isBlank = (v) => v === null || v === undefined || v === '';
        const value = (row) => (fieldName === 'uketukeNo' && isBlank(row.uketukeNo) ? 0 : row[fieldName]);
        this.searchData = [...this.searchData].sort((a, b) => {
            const x = value(a);
            const y = value(b);
            if (isBlank(x) || isBlank(y)) {
                return isBlank(x) - isBlank(y);
            }
            return x > y ? sign : x < y ? -sign : 0;
        });
        this.sortBy = fieldName;
        this.sortDirection = sortDirection;
    }

    // ========== 選択（応募IDを JUJ080 に返す） ==========
    handleRowAction(event) {
        if (event.detail.action.name === 'select_row') {
            const applicationId = event.detail.row.applicationId;
            this.dispatchEvent(new CustomEvent('select', { detail: { applicationId } }));
        }
    }

    // ========== 共通の検索子画面（JUJ110・120・130・140・150） ==========
    // 【要確認】共通担当の子画面の組込み方
    // フォーカスアウトと同じ扱いのため、メッセージは消去しない
    async handleSubSearchClick(event) {
        const { screen, field } = event.target.dataset;
        await this.waitForInputs();
        this.subScreenId = screen;
        this.subScreenField = field || null;
    }

    // JUJ110・120：キーを設定して事業を取得する（戻り値の名称は使用しない）
    // JUJ130・140・150：番号と戻り値の名称を設定する
    handleSubScreenSelect(event) {
        const rec = event.detail.selectedRecord;
        const screenId = this.subScreenId;
        const field = this.subScreenField;
        this.closeSubScreen();
        if (screenId === SUB_JIGYO) {
            this.key = { jujiJigyoNo: toText(rec.jigyoNo), jujiBasyoNo: toText(rec.bashoNo), jisiNendo: toText(rec.nendo) };
            trackApexPending(this.onKeyChanged());
        } else if (screenId === SUB_BASYO) {
            this.key = { ...this.key, jujiBasyoNo: toText(rec.bashoNo) };
            trackApexPending(this.onKeyChanged());
        } else if (screenId === SUB_SHIBU) {
            this.setConditionNo(field, rec.shibuCode, rec.shibuName);
        } else if (screenId === SUB_JUJISHA) {
            // 登録番号の検索ボタン（2026/12/09 復活）
            // 相談員（登録番号なし）が選択された場合は設定しない
            if (rec.torokuNo) {
                this.setConditionNo(field, rec.torokuNo, rec.name);
            }
        } else if (screenId === SUB_SODANIN) {
            this.setConditionNo(field, rec.sodanNo, rec.sodanName);
        }
    }

    handleSubScreenClose() {
        this.closeSubScreen();
    }

    closeSubScreen() {
        this.subScreenId = null;
        this.subScreenField = null;
    }

    // 検索条件の番号と、番号の横に表示する名称を設定する
    setConditionNo(field, no, name) {
        this.condition = { ...this.condition, [field]: toText(no) };
        this.names = { ...this.names, [field]: toText(name) };
    }

    // ========== クリア ==========
    // 画面を開いた時の状態に戻す（従事事業キー部は JUJ080 から引き継いだ値に戻す）
    async handleClearSearch() {
        await this.waitForInputs();
        this.initKey();
        this.condition = emptyCondition();
        this.names = emptyNames();
        this.searchData = [];
        this.sortBy = undefined;
        this.sortDirection = undefined;
        this.headerMessages = [];
        this.clearNendoError();
        this.numberInputs.forEach((el) => this.setInputError(el, ''));
    }

    pageOverflow = ''; // 表示前のページのスクロール設定（閉じたときに戻す）

    // ========== 閉じる（JUJ080 に返さない） ==========
    closeSearchModal() {
        this.dispatchEvent(new CustomEvent('close'));
    }

    // ========== 共通 ==========
    showError(error) {
        this.headerMessages = [error?.body?.message || MSG.UNEXPECTED];
    }

    isSameKey(a, b) {
        return a.jujiJigyoNo === b.jujiJigyoNo && a.jujiBasyoNo === b.jujiBasyoNo && a.jisiNendo === b.jisiNendo;
    }

    getFieldInfos(objectApiName) {
        const results = this.objectInfos?.data?.results || [];
        const info = results.find((r) => r.result && r.result.apiName === objectApiName);
        return info ? info.result.fields : {};
    }

    // ========== Getter ==========
    // 従事事業基本情報から遷移した場合は従事事業キーが入力不可、検索ボタンが非活性
    get isInputDisabled() {
        return this.keyReadonly;
    }

    get hasHeaderMessages() {
        return this.headerMessages.length > 0;
    }

    // 共通の検索子画面の表示有無
    get isJigyoSearchOpen() {
        return this.subScreenId === SUB_JIGYO;
    }

    get isBasyoSearchOpen() {
        return this.subScreenId === SUB_BASYO;
    }

    get isShibuSearchOpen() {
        return this.subScreenId === SUB_SHIBU;
    }

    get isJujishaSearchOpen() {
        return this.subScreenId === SUB_JUJISHA;
    }

    get isSodaninSearchOpen() {
        return this.subScreenId === SUB_SODANIN;
    }

    // 画面項目のラベル（項目ラベル。取得できない場合は既定ラベル）
    get labels() {
        const labels = {};
        Object.entries(LABEL_FIELDS).forEach(([key, [objectApiName, field, defaultLabel]]) => {
            const fieldInfo = this.getFieldInfos(objectApiName)[field];
            labels[key] = fieldInfo ? fieldInfo.label : defaultLabel;
        });
        return labels;
    }
}
