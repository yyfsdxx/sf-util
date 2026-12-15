import { LightningElement, track, wire } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import LightningAlert from 'lightning/alert';
import getLoginUserInfo from '@salesforce/apex/Juj_CommonController.getLoginUserInfo';
import existsCsvData from '@salesforce/apex/Juj_OuboshaMeiboShutsuryokuController.existsCsvData';
import getCsvDataChunk from '@salesforce/apex/Juj_OuboshaMeiboShutsuryokuController.getCsvDataChunk';
import getCsvKanoNichiChunk from '@salesforce/apex/Juj_OuboshaMeiboShutsuryokuController.getCsvKanoNichiChunk';
// ★ 修正：詳細設計書に基づき、共通コントローラから汎用マスタの対象年度を取得するメソッドをインポート
import getHanyouMasterTaisyoNendo from '@salesforce/apex/Juj_CommonController.getHanyouMasterTaisyoNendo';

const JIGYO_FIELDS = [
    'Juji_Jigyo__c.Juji_Juji_Jigyo_No__c',
    'Juji_Jigyo__c.Juji_Juji_Jigyo_Name__c',
    'Juji_Jigyo__c.Juji_Juji_Basyo_Master__c',
    'Juji_Jigyo__c.Juji_Jimusyo_Hojin__c'
];
const SHIBU_FIELDS = ['Account.Jims_Sibu_Code__c', 'Account.Jims_Sibu_Name__c'];
// 従事場所マスタにない項目を指定すると getRecord がエラーになるため、存在する項目のみとする
const BASHO_FIELDS = [
    'Juji_Basyo_Master__c.JujM_Juji_Basyo_No__c',
    'Juji_Basyo_Master__c.JujM_Juji_Basyo_Name__c',
    'Juji_Basyo_Master__c.JujM_Zeirishikai__c'
];

// 0 埋めの桁数（設計書 3. 入力チェック）
const LEN_NENDO = 4;
const LEN_JIGYO = 7;
const LEN_SIBU = 3;
const LEN_BASYO = 10;
// 1 回の取得件数（Apex の CHUNK_SIZE と同じ値）
const CHUNK_SIZE = 10000;
// 出力対象のデータがない場合のメッセージ（設計書 ■4 No.8）
const MSG_NO_DATA = '該当するデータが存在しません。';
// ファイル名（設計書 4.）
const FILE_NAME_MEIBO = '応募者名簿.csv';
const FILE_NAME_KANONICHI = '応募者名簿（従事可能日）.csv';
// CSV の先頭に付ける BOM（Excel で UTF-8 として開くため。見えない文字のため文字コードで書く）
const BOM = String.fromCharCode(0xfeff);

const formatYYYYMMDD = (dateStr) => {
    if (!dateStr) return '';
    return String(dateStr).substring(0, 10).replace(/-/g, '');
};

// 前後の空白を除いて、先頭を 0 で埋めて len 桁にする（Apex の pad と同じ）
const padZero = (val, len) => {
    if (val === null || val === undefined) return ''.padStart(len, '0');
    return String(val).trim().padStart(len, '0');
};

// 姓と名を全角空白でつなぐ（設計書 ■5 No.33・34。どちらかが空の場合は空白を入れない）
const joinName = (sei, mei) => [sei, mei].filter((v) => v).join('　');

export default class Juj_OuboshaMeiboShutsuryoku extends LightningElement {
    // ★ 修正：システム日付の年ではなく、初期値を空（または未定義）にしておき、Wireで汎用マスタから取得した値をセットする
    @track jisshiNendoStart = '';
    @track jisshiNendoEnd = '';

    // クリア時にも汎用マスタの値を復元できるように保持用変数を追加
    defaultNendo = '';

    @track isExporting = false;
    @track exportStatus = '';

    jigyoDisplayInfo = { primaryField: 'Juji_Juji_Jigyo_No__c', additionalFields: ['Juji_Juji_Jigyo_Name__c'] };
    jigyoMatchingInfo = { primaryField: { fieldPath: 'Juji_Juji_Jigyo_No__c' } };

    shibuDisplayInfo = { primaryField: 'Jims_Sibu_Code__c', additionalFields: ['Jims_Sibu_Name__c'] };
    shibuMatchingInfo = { primaryField: { fieldPath: 'Jims_Sibu_Code__c' } };

    bashoDisplayInfo = { primaryField: 'JujM_Juji_Basyo_No__c', additionalFields: ['JujM_Juji_Basyo_Name__c'] };
    bashoMatchingInfo = { primaryField: { fieldPath: 'JujM_Juji_Basyo_No__c' } };

    @track jigyoIdStart = null;
    @track jigyoIdEnd = null;
    @track shibuIdStart = null;
    @track shibuIdEnd = null;
    @track bashoIdStart = null;
    @track bashoIdEnd = null;

    @track jigyoDataStart = {};
    @track jigyoDataEnd = {};
    @track shibuDataStart = {};
    @track shibuDataEnd = {};
    @track bashoDataStart = {};
    @track bashoDataEnd = {};

    @track jigyoStartErrorMsg = '';
    @track shibuStartErrorMsg = '';
    @track bashoStartErrorMsg = '';

    baseFormClass = 'slds-col slds-size_6-of-12 slds-form-element';

    get jigyoStartFormClass() {
        return this.jigyoStartErrorMsg ? `${this.baseFormClass} slds-has-error` : this.baseFormClass;
    }
    get shibuStartFormClass() {
        return this.shibuStartErrorMsg ? `${this.baseFormClass} slds-has-error` : this.baseFormClass;
    }
    get bashoStartFormClass() {
        return this.bashoStartErrorMsg ? `${this.baseFormClass} slds-has-error` : this.baseFormClass;
    }

    @track isShibuDisabled = false;
    defaultShibuId = null;

    @track isJigyoStartModalOpen = false;
    @track isJigyoEndModalOpen = false;
    get isJigyoModalOpen() {
        return this.isJigyoStartModalOpen || this.isJigyoEndModalOpen;
    }

    @track isShibuStartModalOpen = false;
    @track isShibuEndModalOpen = false;
    get isShibuModalOpen() {
        return this.isShibuStartModalOpen || this.isShibuEndModalOpen;
    }

    @track isBashoStartModalOpen = false;
    @track isBashoEndModalOpen = false;
    get isBashoModalOpen() {
        return this.isBashoStartModalOpen || this.isBashoEndModalOpen;
    }

    @track isModalOpen = false;
    @track label = '';
    @track message = '';
    currentAction = '';

    // ★ 追加：汎用マスタから対象年度を取得し、初期表示としてセットする
    @wire(getHanyouMasterTaisyoNendo)
    wiredNendo({ error, data }) {
        if (data) {
            this.defaultNendo = data;
            if (!this.jisshiNendoStart) this.jisshiNendoStart = data;
            if (!this.jisshiNendoEnd) this.jisshiNendoEnd = data;
        } else if (error) {
            console.error('汎用マスタからの対象年度取得に失敗しました', error);
            // 取得失敗時のフォールバックとして現在の年をセット
            const currentYear = String(new Date().getFullYear());
            this.defaultNendo = currentYear;
            if (!this.jisshiNendoStart) this.jisshiNendoStart = currentYear;
            if (!this.jisshiNendoEnd) this.jisshiNendoEnd = currentYear;
        }
    }

    @wire(getLoginUserInfo)
    wiredUserInfo({ error, data }) {
        if (data) {
            if (data.userType === '1' || data.userType === '2') {
                this.isShibuDisabled = true;
                this.defaultShibuId = data.shibuId;
                this.shibuIdStart = data.shibuId;
                this.shibuIdEnd = data.shibuId;
            }
        } else if (error) {
            console.error('ユーザ情報の取得に失敗しました', error);
        }
    }

    @wire(getRecord, { recordId: '$jigyoIdStart', fields: JIGYO_FIELDS })
    wiredJigyoStart({ error, data }) {
        if (data) {
            this.jigyoDataStart = {
                Id: data.id,
                Juji_Juji_Jigyo_No__c: data.fields.Juji_Juji_Jigyo_No__c?.value,
                Juji_Juji_Jigyo_Name__c: data.fields.Juji_Juji_Jigyo_Name__c?.value,
                Juji_Juji_Basyo_Master__c: data.fields.Juji_Juji_Basyo_Master__c?.value,
                Juji_Jimusyo_Hojin__c: data.fields.Juji_Jimusyo_Hojin__c?.value
            };
        } else if (error) this.jigyoDataStart = {};
    }

    @wire(getRecord, { recordId: '$jigyoIdEnd', fields: JIGYO_FIELDS })
    wiredJigyoEnd({ error, data }) {
        if (data) {
            this.jigyoDataEnd = {
                Id: data.id,
                Juji_Juji_Jigyo_No__c: data.fields.Juji_Juji_Jigyo_No__c?.value,
                Juji_Juji_Jigyo_Name__c: data.fields.Juji_Juji_Jigyo_Name__c?.value,
                Juji_Juji_Basyo_Master__c: data.fields.Juji_Juji_Basyo_Master__c?.value,
                Juji_Jimusyo_Hojin__c: data.fields.Juji_Jimusyo_Hojin__c?.value
            };
        } else if (error) this.jigyoDataEnd = {};
    }

    @wire(getRecord, { recordId: '$shibuIdStart', fields: SHIBU_FIELDS })
    wiredShibuStart({ error, data }) {
        if (data) {
            this.shibuDataStart = {
                Id: data.id,
                Jims_Sibu_Code__c: data.fields.Jims_Sibu_Code__c?.value,
                Jims_Sibu_Name__c: data.fields.Jims_Sibu_Name__c?.value
            };
        } else if (error) this.shibuDataStart = {};
    }

    @wire(getRecord, { recordId: '$shibuIdEnd', fields: SHIBU_FIELDS })
    wiredShibuEnd({ error, data }) {
        if (data) {
            this.shibuDataEnd = {
                Id: data.id,
                Jims_Sibu_Code__c: data.fields.Jims_Sibu_Code__c?.value,
                Jims_Sibu_Name__c: data.fields.Jims_Sibu_Name__c?.value
            };
        } else if (error) this.shibuDataEnd = {};
    }

    @wire(getRecord, { recordId: '$bashoIdStart', fields: BASHO_FIELDS })
    wiredBashoStart({ error, data }) {
        if (data) {
            this.bashoDataStart = {
                Id: data.id,
                JujM_Juji_Basyo_No__c: data.fields.JujM_Juji_Basyo_No__c?.value,
                JujM_Juji_Basyo_Name__c: data.fields.JujM_Juji_Basyo_Name__c?.value,
                JujM_Zeirishikai__c: data.fields.JujM_Zeirishikai__c?.value
            };
        } else if (error) this.bashoDataStart = {};
    }

    @wire(getRecord, { recordId: '$bashoIdEnd', fields: BASHO_FIELDS })
    wiredBashoEnd({ error, data }) {
        if (data) {
            this.bashoDataEnd = {
                Id: data.id,
                JujM_Juji_Basyo_No__c: data.fields.JujM_Juji_Basyo_No__c?.value,
                JujM_Juji_Basyo_Name__c: data.fields.JujM_Juji_Basyo_Name__c?.value,
                JujM_Zeirishikai__c: data.fields.JujM_Zeirishikai__c?.value
            };
        } else if (error) this.bashoDataEnd = {};
    }

    handleJigyoStartChange(event) {
        this.jigyoIdStart = event.detail.recordId;
        if (!this.jigyoIdStart) {
            this.jigyoDataStart = {};
        } else if (!this.jigyoIdEnd) {
            this.jigyoIdEnd = this.jigyoIdStart;
        }
    }
    handleJigyoEndChange(event) {
        this.jigyoIdEnd = event.detail.recordId;
        if (!this.jigyoIdEnd) this.jigyoDataEnd = {};
    }

    handleShibuStartChange(event) {
        this.shibuIdStart = event.detail.recordId;
        if (!this.shibuIdStart) {
            this.shibuDataStart = {};
        } else if (!this.shibuIdEnd) {
            this.shibuIdEnd = this.shibuIdStart;
        }
    }
    handleShibuEndChange(event) {
        this.shibuIdEnd = event.detail.recordId;
        if (!this.shibuIdEnd) this.shibuDataEnd = {};
    }

    handleBashoStartChange(event) {
        this.bashoIdStart = event.detail.recordId;
        if (!this.bashoIdStart) {
            this.bashoDataStart = {};
        } else if (!this.bashoIdEnd) {
            this.bashoIdEnd = this.bashoIdStart;
        }
    }
    handleBashoEndChange(event) {
        this.bashoIdEnd = event.detail.recordId;
        if (!this.bashoIdEnd) this.bashoDataEnd = {};
    }

    openJigyoStartModal() {
        this.isJigyoStartModalOpen = true;
    }
    openJigyoEndModal() {
        this.isJigyoEndModalOpen = true;
    }
    handleJigyoModalClose() {
        this.isJigyoStartModalOpen = false;
        this.isJigyoEndModalOpen = false;
    }
    handleSearchModalSelect(event) {
        const selected = event.detail.selectedRecord;
        if (!selected) return;
        if (this.isJigyoStartModalOpen) {
            this.jigyoIdStart = selected.Id;
            if (!this.jigyoIdEnd) this.jigyoIdEnd = this.jigyoIdStart;
        } else if (this.isJigyoEndModalOpen) {
            this.jigyoIdEnd = selected.Id;
        }
        this.isJigyoStartModalOpen = false;
        this.isJigyoEndModalOpen = false;
    }

    openShibuStartModal() {
        this.isShibuStartModalOpen = true;
    }
    openShibuEndModal() {
        this.isShibuEndModalOpen = true;
    }
    handleShibuModalClose() {
        this.isShibuStartModalOpen = false;
        this.isShibuEndModalOpen = false;
    }
    handleShibuSearchModalSelect(event) {
        const selected = event.detail.selectedRecord;
        if (!selected) return;
        if (this.isShibuStartModalOpen) {
            this.shibuIdStart = selected.Id;
            if (!this.shibuIdEnd) this.shibuIdEnd = this.shibuIdStart;
        } else if (this.isShibuEndModalOpen) {
            this.shibuIdEnd = selected.Id;
        }
        this.isShibuStartModalOpen = false;
        this.isShibuEndModalOpen = false;
    }

    openBashoStartModal() {
        this.isBashoStartModalOpen = true;
    }
    openBashoEndModal() {
        this.isBashoEndModalOpen = true;
    }
    handleBashoModalClose() {
        this.isBashoStartModalOpen = false;
        this.isBashoEndModalOpen = false;
    }
    handleBashoSearchModalSelect(event) {
        const selected = event.detail.selectedRecord;
        if (!selected) return;
        if (this.isBashoStartModalOpen) {
            this.bashoIdStart = selected.Id;
            if (!this.bashoIdEnd) this.bashoIdEnd = this.bashoIdStart;
        } else if (this.isBashoEndModalOpen) {
            this.bashoIdEnd = selected.Id;
        }
        this.isBashoStartModalOpen = false;
        this.isBashoEndModalOpen = false;
    }

    handleInputChange(event) {
        const fieldName = event.target.name;
        this[fieldName] = event.target.value;
    }

    handleNendoBlur() {
        if (this.jisshiNendoStart && !this.jisshiNendoEnd) {
            this.jisshiNendoEnd = this.jisshiNendoStart;
        }
    }

    // CSV出力ボタン：入力チェック → データ存在チェック → 保存ダイアログ → 出力（設計書 ■1 No.14。出力確認ダイアログはなし）
    async handleCsvOutput() {
        if (!this.validateInputs()) return;
        await this.downloadCSV();
    }

    // CSV出力（従事可能日）ボタン（設計書 ■1 No.15）
    async handleCsvOutputKanoNichi() {
        if (!this.validateInputs()) return;
        await this.downloadCSVKanoNichi();
    }

    handleClearClick() {
        this.currentAction = 'clear';
        this.label = 'クリア確認';
        this.message = '入力された情報を消去し､画面表示時の状態に戻します。\nよろしいですか？';
        this.isModalOpen = true;
    }

    // 戻るボタン（設計書 ■1 No.16）
    handleBackClick() {
        this.currentAction = 'back';
        this.label = '戻る確認';
        this.message = '入力された情報を消去してメニューに戻ってよろしいですか？';
        this.isModalOpen = true;
    }

    // From ＞ To（0 埋めした値で比較する。設計書 3.）
    isReversed(fromValue, toValue, len) {
        if (!fromValue || !toValue) return false;
        return padZero(fromValue, len) > padZero(toValue, len);
    }

    validateInputs() {
        let isValid = true;
        const numReg = /^[0-9]+$/;

        this.jigyoStartErrorMsg = '';
        this.shibuStartErrorMsg = '';
        this.bashoStartErrorMsg = '';

        // 入力して候補を選択していない検索欄（設計書 ■1 No.4・5・8・9・11・13。メッセージは標準のもの）
        this.template.querySelectorAll('lightning-record-picker').forEach((picker) => {
            if (!picker.disabled && !picker.reportValidity()) {
                isValid = false;
            }
        });

        const nendoStartCmp = this.template.querySelector('[data-id="jisshiNendoStart"]');
        const nendoEndCmp = this.template.querySelector('[data-id="jisshiNendoEnd"]');

        if (nendoStartCmp && nendoEndCmp) {
            nendoStartCmp.setCustomValidity('');
            nendoEndCmp.setCustomValidity('');

            let isNendoValid = true;
            if (!this.jisshiNendoStart) {
                nendoStartCmp.setCustomValidity('実施年度（From）は必須入力項目です。');
                isNendoValid = false;
            } else if (!numReg.test(this.jisshiNendoStart)) {
                nendoStartCmp.setCustomValidity('実施年度は半角数字で入力してください。');
                isNendoValid = false;
            }

            if (!this.jisshiNendoEnd) {
                nendoEndCmp.setCustomValidity('実施年度（To）は必須入力項目です。');
                isNendoValid = false;
            } else if (!numReg.test(this.jisshiNendoEnd)) {
                nendoEndCmp.setCustomValidity('実施年度は半角数字で入力してください。');
                isNendoValid = false;
            }

            if (isNendoValid && this.isReversed(this.jisshiNendoStart, this.jisshiNendoEnd, LEN_NENDO)) {
                nendoStartCmp.setCustomValidity('実施年度（From）は実施年度（To）以下の値を入力してください。');
                isNendoValid = false;
            }
            if (!isNendoValid) isValid = false;
            nendoStartCmp.reportValidity();
            nendoEndCmp.reportValidity();
        }

        if (this.isReversed(this.jigyoDataStart?.Juji_Juji_Jigyo_No__c, this.jigyoDataEnd?.Juji_Juji_Jigyo_No__c, LEN_JIGYO)) {
            this.jigyoStartErrorMsg = '従事事業№（From）は従事事業№（To）以下の値を入力してください。';
            isValid = false;
        }
        if (this.isReversed(this.shibuDataStart?.Jims_Sibu_Code__c, this.shibuDataEnd?.Jims_Sibu_Code__c, LEN_SIBU)) {
            this.shibuStartErrorMsg = '支部コード（From）は支部コード（To）以下の値を入力してください。';
            isValid = false;
        }
        if (this.isReversed(this.bashoDataStart?.JujM_Juji_Basyo_No__c, this.bashoDataEnd?.JujM_Juji_Basyo_No__c, LEN_BASYO)) {
            this.bashoStartErrorMsg = '従事場所№（From）は従事場所№（To）以下の値を入力してください。';
            isValid = false;
        }
        return isValid;
    }

    // 抽出条件（番号の 0 埋めは Apex で行う）
    buildSearchParams() {
        return {
            nendoStart: String(this.jisshiNendoStart),
            nendoEnd: String(this.jisshiNendoEnd),
            jigyoStart: this.jigyoDataStart?.Juji_Juji_Jigyo_No__c || '',
            jigyoEnd: this.jigyoDataEnd?.Juji_Juji_Jigyo_No__c || '',
            bashoStart: this.bashoDataStart?.JujM_Juji_Basyo_No__c || '',
            bashoEnd: this.bashoDataEnd?.JujM_Juji_Basyo_No__c || '',
            shibuStart: this.shibuDataStart?.Jims_Sibu_Code__c || '',
            shibuEnd: this.shibuDataEnd?.Jims_Sibu_Code__c || ''
        };
    }

    // 出力対象のデータがあるか確認する。ない場合はエラーダイアログを表示する（設計書 ■4 No.8。保存ダイアログの前）
    async checkDataExists(params, kanoNichi) {
        try {
            const exists = await existsCsvData({ searchParams: params, kanoNichi: kanoNichi });
            if (!exists) {
                await LightningAlert.open({ message: MSG_NO_DATA, theme: 'error', label: 'エラー' });
            }
            return exists;
        } catch (error) {
            console.error('データ存在チェックエラー: ', error);
            await LightningAlert.open({
                message: 'ファイルの保存処理中にエラーが発生しました。',
                theme: 'error',
                label: 'エラー'
            });
            return false;
        }
    }

    executeClearData() {
        this.jigyoStartErrorMsg = '';
        this.shibuStartErrorMsg = '';
        this.bashoStartErrorMsg = '';
        this.jigyoIdStart = null;
        this.jigyoIdEnd = null;
        this.bashoIdStart = null;
        this.bashoIdEnd = null;
        this.jigyoDataStart = {};
        this.jigyoDataEnd = {};
        this.bashoDataStart = {};
        this.bashoDataEnd = {};

        if (!this.isShibuDisabled) {
            this.shibuIdStart = null;
            this.shibuIdEnd = null;
            this.shibuDataStart = {};
            this.shibuDataEnd = {};
        } else {
            this.shibuIdStart = this.defaultShibuId;
            this.shibuIdEnd = this.defaultShibuId;
        }

        // ★ 修正：システム日付の年ではなく、Wireで取得・保持しておいた汎用マスタの対象年度に戻す
        this.jisshiNendoStart = this.defaultNendo || String(new Date().getFullYear());
        this.jisshiNendoEnd = this.defaultNendo || String(new Date().getFullYear());

        const nendoStartCmp = this.template.querySelector('[data-id="jisshiNendoStart"]');
        const nendoEndCmp = this.template.querySelector('[data-id="jisshiNendoEnd"]');
        if (nendoStartCmp && nendoEndCmp) {
            nendoStartCmp.setCustomValidity('');
            nendoStartCmp.reportValidity();
            nendoEndCmp.setCustomValidity('');
            nendoEndCmp.reportValidity();
        }

        const pickers = this.template.querySelectorAll('lightning-record-picker');
        if (pickers) {
            pickers.forEach((picker) => {
                if (!picker.disabled) picker.clearSelection();
            });
        }
    }

    handleNo() {
        this.isModalOpen = false;
    }

    async handleYes() {
        this.isModalOpen = false;
        if (this.currentAction === 'clear') {
            this.executeClearData();
        } else if (this.currentAction === 'back') {
            this.dispatchEvent(new CustomEvent('back'));
        }
    }

    async downloadCSV() {
        const params = this.buildSearchParams();
        // データがない場合は保存ダイアログを表示しない（設計書 3.・4.）
        if (!(await this.checkDataExists(params, false))) return false;

        let fileHandle;
        try {
            fileHandle = await window.showSaveFilePicker({
                suggestedName: FILE_NAME_MEIBO,
                types: [{ description: 'CSV ファイル', accept: { 'text/csv': ['.csv'] } }]
            });
        } catch (error) {
            if (error.name === 'AbortError') return false;
            console.error('File Picker Error:', error);
            await LightningAlert.open({ message: '保存先の選択に失敗しました。', theme: 'error', label: 'エラー' });
            return false;
        }

        this.isExporting = true;
        this.exportStatus = 'データ取得準備中...';

        try {
            let allRecords = [];
            let lastRecordId = null;
            let hasMore = true;

            while (hasMore) {
                const chunk = await getCsvDataChunk({ searchParams: params, lastRecordId: lastRecordId });
                allRecords = allRecords.concat(chunk);
                this.exportStatus = `${allRecords.length} 件のデータを取得済み...`;

                if (chunk.length === CHUNK_SIZE) {
                    lastRecordId = chunk[chunk.length - 1].Id;
                } else {
                    hasMore = false;
                }
            }

            // 存在チェックの後に削除された場合
            if (allRecords.length === 0) {
                this.isExporting = false;
                await LightningAlert.open({ message: MSG_NO_DATA, theme: 'error', label: 'エラー' });
                return false;
            }

            this.exportStatus = 'CSVファイルを生成中...';

            allRecords.sort((a, b) => {
                const aNendo = padZero(a.Oubo_Juji_Jigyo__r?.Juji_Jisi_Nendo__c, 4);
                const bNendo = padZero(b.Oubo_Juji_Jigyo__r?.Juji_Jisi_Nendo__c, 4);
                if (aNendo !== bNendo) return aNendo.localeCompare(bNendo);

                const aJigyo = padZero(a.Oubo_Juji_Jigyo__r?.Juji_Juji_Jigyo_No__c, 7);
                const bJigyo = padZero(b.Oubo_Juji_Jigyo__r?.Juji_Juji_Jigyo_No__c, 7);
                if (aJigyo !== bJigyo) return aJigyo.localeCompare(bJigyo);

                const aBasho = padZero(a.Oubo_Juji_Jigyo__r?.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c, 10);
                const bBasho = padZero(b.Oubo_Juji_Jigyo__r?.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c, 10);
                if (aBasho !== bBasho) return aBasho.localeCompare(bBasho);

                const aToroku = padZero(a.Oubo_Toroku_No__c, 7);
                const bToroku = padZero(b.Oubo_Toroku_No__c, 7);
                return aToroku.localeCompare(bToroku);
            });

            const headers = [
                '従事事業No',
                '従事事業名',
                '従事場所No',
                '従事場所名',
                '実施年度',
                '支部コード',
                '支部名',
                '受付番号',
                '登録番号',
                '氏名',
                '氏名フリガナ',
                '連絡先(固定電話)',
                '連絡先(携帯電話)',
                '連絡先(FAX)',
                '連絡先(Mail)',
                '従事可能曜日フラグ(日)',
                '従事可能曜日フラグ(月)',
                '従事可能曜日フラグ(火)',
                '従事可能曜日フラグ(水)',
                '従事可能曜日フラグ(木)',
                '従事可能曜日フラグ(金)',
                '従事可能曜日フラグ(土)',
                '希望従事日数',
                '会員支部コード',
                '会員支部名',
                '事務所郵便番号',
                '事務所所在地',
                '事務所名称',
                '事務所電話番号',
                '事務所FAX番号',
                '税理士区分',
                '親税理士番号',
                '税理士法人番号',
                '税理士法人枝番',
                '従事経験',
                'スキル（所得税）',
                'スキル（法人税）',
                'スキル（資産税）',
                'スキル（消費税）',
                'スキル（会社法）',
                'スキル（財務会計）',
                'スキル（譲渡・山林）',
                'スキル（贈与税）',
                '備考',
                '退会年月日',
                '退会理由'
            ];

            let csvContent = BOM + headers.join(',') + '\n';
            const escapeCsv = (str) =>
                str === null || str === undefined || str === '' ? '""' : `"${String(str).replace(/"/g, '""')}"`;

            allRecords.forEach((record) => {
                const isKaiin = !!record.Oubo_Kaiin__c;
                const shimei = isKaiin
                    ? joinName(record.Oubo_Kaiin__r?.LastName, record.Oubo_Kaiin__r?.FirstName)
                    : record.Oubo_Soudanin_Master__r?.SouM_Sodanin_Name__c || '';
                const furigana = isKaiin
                    ? joinName(
                          record.Oubo_Kaiin__r?.Kaii_Kaiin_Name_Furigana_Sei__c,
                          record.Oubo_Kaiin__r?.Kaii_Kaiin_Name_Furigana_Mei__c
                      )
                    : record.Oubo_Soudanin_Master__r?.SouM_Sodanin_Name_Furigana__c || '';
                const yubinNo = isKaiin
                    ? record.Oubo_Kaiin__r?.Kaii_Jimusyo_Yubin_No__c
                    : record.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Yubin_No__c;
                const shozaichi = isKaiin
                    ? record.Oubo_Kaiin__r?.Kaii_Jimusyo_Syozaiti__c
                    : record.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Jusyo__c;
                const telNo = isKaiin
                    ? record.Oubo_Kaiin__r?.Kaii_Jimusyo_Tel_No__c
                    : record.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Tel_No__c;
                const faxNo = isKaiin
                    ? record.Oubo_Kaiin__r?.Kaii_Jimusyo_Fax_No__c
                    : record.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Fax_No__c;
                const zeirishiKubun = isKaiin
                    ? record.Oubo_Kaiin__r?.Kaii_Zeirisi_Kubun__c
                    : record.Oubo_Soudanin_Master__r?.SouM_Kojin_Hojin_Kubun__c;

                const row = [
                    record.Oubo_Juji_Jigyo__r?.Juji_Juji_Jigyo_No__c,
                    record.Oubo_Juji_Jigyo__r?.Juji_Juji_Jigyo_Name__c,
                    record.Oubo_Juji_Jigyo__r?.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c,
                    record.Oubo_Juji_Jigyo__r?.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_Name__c,
                    record.Oubo_Juji_Jigyo__r?.Juji_Jisi_Nendo__c,
                    record.Oubo_Juji_Jigyo__r?.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c,
                    record.Oubo_Juji_Jigyo__r?.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Name__c,
                    record.Oubo_Uketuke_No__c,
                    record.Oubo_Toroku_No__c,
                    shimei,
                    furigana,
                    record.Oubo_Renrakusaki_Kotei_No__c,
                    record.Oubo_Renrakusaki_Tel_No__c,
                    record.Oubo_Renrakusaki_Fax_No__c,
                    record.Oubo_Renrakusaki_Mail__c,
                    // 従事可能曜日フラグは項目の値（0：不可、1：可）をそのまま出力する（設計書 ■5 5.1 No.8〜14）
                    record.Oubo_Juji_Kano_Yobi_Flag_Sun__c,
                    record.Oubo_Juji_Kano_Yobi_Flag_Mon__c,
                    record.Oubo_Juji_Kano_Yobi_Flag_Tue__c,
                    record.Oubo_Juji_Kano_Yobi_Flag_Wed__c,
                    record.Oubo_Juji_Kano_Yobi_Flag_Thu__c,
                    record.Oubo_Juji_Kano_Yobi_Flag_Fri__c,
                    record.Oubo_Juji_Kano_Yobi_Flag_Sat__c,
                    record.Oubo_Kibo_Juji_Nisu__c,
                    record.Oubo_Kaiin__r?.Kaii_Sibu_Code__c,
                    record.Oubo_Kaiin__r?.Kaii_Sibu__r?.Jims_Sibu_Name__c,
                    yubinNo,
                    shozaichi,
                    record.Oubo_Kaiin__r?.Kaii_Jimusyo_Name__c,
                    telNo,
                    faxNo,
                    zeirishiKubun,
                    record.Oubo_Kaiin__r?.Kaii_Oya_Zeirisi_Toroku_No__c,
                    record.Oubo_Kaiin__r?.Kaii_Hojin_No__c,
                    record.Oubo_Kaiin__r?.Kaii_Hojin_No_Edaban__c,
                    record.Oubo_Juji_Keiken__c,
                    record.Oubo_Skill_Syotoku_Zei__c,
                    record.Oubo_Skill_Hojin_Zei__c,
                    record.Oubo_Skill_Sisan_Zei__c,
                    record.Oubo_Skill_Syohi_Zei__c,
                    record.Oubo_Skill_Kaisyaho__c,
                    record.Oubo_Skill_Zaimu_Kaikei__c,
                    record.Oubo_Skill_Joto_Sanrin__c,
                    record.Oubo_Skill_Zoyo_Zei__c,
                    record.Oubo_Biko__c,
                    formatYYYYMMDD(record.Oubo_Kaiin__r?.Kaii_Taikai_Nengapi__c),
                    record.Oubo_Kaiin__r?.Kaii_Taikai_Riyu__c
                ].map(escapeCsv);

                csvContent += row.join(',') + '\n';
            });

            this.exportStatus = 'CSVファイルを保存中...';

            const writable = await fileHandle.createWritable();
            await writable.write(csvContent);
            await writable.close();

            this.isExporting = false;
            await LightningAlert.open({ message: 'CSVファイルを出力しました。', theme: 'default', label: '出力完了' });
            return true;
        } catch (error) {
            this.isExporting = false;
            console.error('保存処理中断またはエラー: ', error);
            await LightningAlert.open({
                message: 'ファイルの保存処理中にエラーが発生しました。',
                theme: 'error',
                label: 'エラー'
            });
            return false;
        }
    }

    async downloadCSVKanoNichi() {
        const params = this.buildSearchParams();
        // データがない場合は保存ダイアログを表示しない（設計書 3.・4.）
        if (!(await this.checkDataExists(params, true))) return false;

        let fileHandle;
        try {
            fileHandle = await window.showSaveFilePicker({
                suggestedName: FILE_NAME_KANONICHI,
                types: [{ description: 'CSV ファイル', accept: { 'text/csv': ['.csv'] } }]
            });
        } catch (error) {
            if (error.name === 'AbortError') return false;
            console.error('File Picker Error:', error);
            await LightningAlert.open({ message: '保存先の選択に失敗しました。', theme: 'error', label: 'エラー' });
            return false;
        }

        this.isExporting = true;
        this.exportStatus = 'データ取得準備中...';

        try {
            let allRecords = [];
            let lastRecordId = null;
            let hasMore = true;

            while (hasMore) {
                const chunk = await getCsvKanoNichiChunk({ searchParams: params, lastRecordId: lastRecordId });
                allRecords = allRecords.concat(chunk);
                this.exportStatus = `${allRecords.length} 件のデータを取得済み...`;

                if (chunk.length === CHUNK_SIZE) {
                    lastRecordId = chunk[chunk.length - 1].Id;
                } else {
                    hasMore = false;
                }
            }

            // 1 従事可能日 1 行にする（設計書 4.）。応募明細は 1 時間帯 1 件のため、同じ応募・同じ日の明細は最初の 1 件だけ残す
            const seenKeys = new Set();
            allRecords = allRecords.filter((record) => {
                const key = `${record.Oubo_Meisa_Juji_Jigyo_Oubo__c}_${record.Oubo_Meisa_Juji_Kano_Nengapi__c}`;
                if (seenKeys.has(key)) return false;
                seenKeys.add(key);
                return true;
            });

            // 存在チェックの後に削除された場合
            if (allRecords.length === 0) {
                this.isExporting = false;
                await LightningAlert.open({ message: MSG_NO_DATA, theme: 'error', label: 'エラー' });
                return false;
            }

            this.exportStatus = 'CSVファイルを生成中...';

            allRecords.sort((a, b) => {
                const aNendo = padZero(a.Oubo_Meisa_Juji_Jigyo__r?.Juji_Jisi_Nendo__c, 4);
                const bNendo = padZero(b.Oubo_Meisa_Juji_Jigyo__r?.Juji_Jisi_Nendo__c, 4);
                if (aNendo !== bNendo) return aNendo.localeCompare(bNendo);

                const aJigyo = padZero(a.Oubo_Meisa_Juji_Jigyo__r?.Juji_Juji_Jigyo_No__c, 7);
                const bJigyo = padZero(b.Oubo_Meisa_Juji_Jigyo__r?.Juji_Juji_Jigyo_No__c, 7);
                if (aJigyo !== bJigyo) return aJigyo.localeCompare(bJigyo);

                const aBasho = padZero(
                    a.Oubo_Meisa_Juji_Jigyo__r?.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c,
                    10
                );
                const bBasho = padZero(
                    b.Oubo_Meisa_Juji_Jigyo__r?.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c,
                    10
                );
                if (aBasho !== bBasho) return aBasho.localeCompare(bBasho);

                const aToroku = padZero(a.Oubo_Meisa_Juji_Jigyo_Oubo__r?.Oubo_Toroku_No__c, 7);
                const bToroku = padZero(b.Oubo_Meisa_Juji_Jigyo_Oubo__r?.Oubo_Toroku_No__c, 7);
                if (aToroku !== bToroku) return aToroku.localeCompare(bToroku);

                const aDate = String(a.Oubo_Meisa_Juji_Kano_Nengapi__c || '');
                const bDate = String(b.Oubo_Meisa_Juji_Kano_Nengapi__c || '');
                return aDate.localeCompare(bDate);
            });

            const headers = [
                '従事事業No',
                '従事事業名',
                '従事場所No',
                '従事場所名',
                '実施年度',
                '支部コード',
                '支部名',
                '受付番号',
                '登録番号',
                '氏名',
                '氏名フリガナ',
                '連絡先(固定電話)',
                '連絡先(携帯電話)',
                '連絡先(FAX)',
                '連絡先(Mail)',
                '従事可能年月日',
                '希望従事日数',
                '会員支部コード',
                '会員支部名',
                '事務所郵便番号',
                '事務所所在地',
                '事務所名称',
                '事務所電話番号',
                '事務所FAX番号',
                '税理士区分',
                '親税理士番号',
                '税理士法人番号',
                '税理士法人枝番',
                '従事経験',
                'スキル（所得税）',
                'スキル（法人税）',
                'スキル（資産税）',
                'スキル（消費税）',
                'スキル（会社法）',
                'スキル（財務会計）',
                'スキル（譲渡・山林）',
                'スキル（贈与税）',
                '備考',
                '退会年月日',
                '退会理由'
            ];

            let csvContent = BOM + headers.join(',') + '\n';
            const escapeCsv = (str) =>
                str === null || str === undefined || str === '' ? '""' : `"${String(str).replace(/"/g, '""')}"`;

            allRecords.forEach((record) => {
                const oubo = record.Oubo_Meisa_Juji_Jigyo_Oubo__r || {};
                const jigyo = record.Oubo_Meisa_Juji_Jigyo__r || {};

                const isKaiin = !!oubo.Oubo_Kaiin__c;
                const shimei = isKaiin
                    ? joinName(oubo.Oubo_Kaiin__r?.LastName, oubo.Oubo_Kaiin__r?.FirstName)
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Sodanin_Name__c || '';
                const furigana = isKaiin
                    ? joinName(
                          oubo.Oubo_Kaiin__r?.Kaii_Kaiin_Name_Furigana_Sei__c,
                          oubo.Oubo_Kaiin__r?.Kaii_Kaiin_Name_Furigana_Mei__c
                      )
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Sodanin_Name_Furigana__c || '';
                const yubinNo = isKaiin
                    ? oubo.Oubo_Kaiin__r?.Kaii_Jimusyo_Yubin_No__c
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Yubin_No__c;
                const shozaichi = isKaiin
                    ? oubo.Oubo_Kaiin__r?.Kaii_Jimusyo_Syozaiti__c
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Jusyo__c;
                const telNo = isKaiin
                    ? oubo.Oubo_Kaiin__r?.Kaii_Jimusyo_Tel_No__c
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Tel_No__c;
                const faxNo = isKaiin
                    ? oubo.Oubo_Kaiin__r?.Kaii_Jimusyo_Fax_No__c
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Jimusyo_Fax_No__c;
                const zeirishiKubun = isKaiin
                    ? oubo.Oubo_Kaiin__r?.Kaii_Zeirisi_Kubun__c
                    : oubo.Oubo_Soudanin_Master__r?.SouM_Kojin_Hojin_Kubun__c;

                const row = [
                    jigyo.Juji_Juji_Jigyo_No__c,
                    jigyo.Juji_Juji_Jigyo_Name__c,
                    jigyo.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_No__c,
                    jigyo.Juji_Juji_Basyo_Master__r?.JujM_Juji_Basyo_Name__c,
                    jigyo.Juji_Jisi_Nendo__c,
                    jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Code__c,
                    jigyo.Juji_Jimusyo_Hojin__r?.Jims_Sibu_Name__c,
                    oubo.Oubo_Uketuke_No__c,
                    oubo.Oubo_Toroku_No__c,
                    shimei,
                    furigana,
                    oubo.Oubo_Renrakusaki_Kotei_No__c,
                    oubo.Oubo_Renrakusaki_Tel_No__c,
                    oubo.Oubo_Renrakusaki_Fax_No__c,
                    oubo.Oubo_Renrakusaki_Mail__c,
                    formatYYYYMMDD(record.Oubo_Meisa_Juji_Kano_Nengapi__c),
                    oubo.Oubo_Kibo_Juji_Nisu__c,
                    oubo.Oubo_Kaiin__r?.Kaii_Sibu_Code__c,
                    oubo.Oubo_Kaiin__r?.Kaii_Sibu__r?.Jims_Sibu_Name__c,
                    yubinNo,
                    shozaichi,
                    oubo.Oubo_Kaiin__r?.Kaii_Jimusyo_Name__c,
                    telNo,
                    faxNo,
                    zeirishiKubun,
                    oubo.Oubo_Kaiin__r?.Kaii_Oya_Zeirisi_Toroku_No__c,
                    oubo.Oubo_Kaiin__r?.Kaii_Hojin_No__c,
                    oubo.Oubo_Kaiin__r?.Kaii_Hojin_No_Edaban__c,
                    oubo.Oubo_Juji_Keiken__c,
                    oubo.Oubo_Skill_Syotoku_Zei__c,
                    oubo.Oubo_Skill_Hojin_Zei__c,
                    oubo.Oubo_Skill_Sisan_Zei__c,
                    oubo.Oubo_Skill_Syohi_Zei__c,
                    oubo.Oubo_Skill_Kaisyaho__c,
                    oubo.Oubo_Skill_Zaimu_Kaikei__c,
                    oubo.Oubo_Skill_Joto_Sanrin__c,
                    oubo.Oubo_Skill_Zoyo_Zei__c,
                    oubo.Oubo_Biko__c,
                    formatYYYYMMDD(oubo.Oubo_Kaiin__r?.Kaii_Taikai_Nengapi__c),
                    oubo.Oubo_Kaiin__r?.Kaii_Taikai_Riyu__c
                ].map(escapeCsv);

                csvContent += row.join(',') + '\n';
            });

            this.exportStatus = 'CSVファイルを保存中...';

            const writable = await fileHandle.createWritable();
            await writable.write(csvContent);
            await writable.close();

            this.isExporting = false;
            await LightningAlert.open({ message: 'CSVファイルを出力しました。', theme: 'default', label: '出力完了' });
            return true;
        } catch (error) {
            this.isExporting = false;
            console.error('保存処理中断またはエラー: ', error);
            await LightningAlert.open({
                message: 'ファイルの保存処理中にエラーが発生しました。',
                theme: 'error',
                label: 'エラー'
            });
            return false;
        }
    }
}
