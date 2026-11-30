/**
 * 従事場所No. 入力（候補表示）
 * JUJ080 従事事業応募登録・JUJ082 応募情報検索の 従事場所No. で使用する。
 * 入力すると従事場所No. の前方一致で候補（従事場所No.・従事場所名）を下に表示し、選択すると従事場所No. を設定する。
 * 値はテキストのまま（候補を選択しなくてもよい。従来の lightning-input と同じ）。
 *
 * 呼出し元：
 *   <c-juj_-basyo-no-combobox label="従事場所No." value={...} disabled={...} data-field="jujiBasyoNo" oncommit={...}></c-juj_-basyo-no-combobox>
 * イベント：
 *   commit … フォーカスアウト時・候補の選択時（従来の lightning-input の blur と同じタイミング）。値は event.target.value
 * メソッド（lightning-input と同じ。呼出し元の必須チェックで使用）：
 *   setCustomValidity(message)・reportValidity()・checkValidity()・focus()
 */
import { LightningElement, api } from 'lwc';
import searchBasyo from '@salesforce/apex/Juj_BasyoNoComboboxController.searchBasyo';

const SEARCH_DELAY_MS = 300; // 入力が止まってから検索するまでの待ち時間

export default class JujBasyoNoCombobox extends LightningElement {
    @api label = '従事場所No.';
    @api disabled = false;

    _value = '';
    @api
    get value() {
        return this._value;
    }
    set value(v) {
        this._value = v == null ? '' : String(v);
    }

    options = []; // 候補 [{ id, basyoNo, basyoName }]
    isOpen = false;
    activeIndex = -1; // キー操作で選択中の候補
    hasFocus = false;
    searchTimer;
    searchSeq = 0; // 古い検索結果で上書きしないための連番
    skipNextCommit = false; // 候補の選択で commit 済みの場合、直後のフォーカスアウトでは commit しない

    // ========== lightning-input と同じメソッド ==========
    @api
    setCustomValidity(message) {
        this.input?.setCustomValidity(message);
    }

    @api
    reportValidity() {
        return this.input ? this.input.reportValidity() : true;
    }

    @api
    checkValidity() {
        return this.input ? this.input.checkValidity() : true;
    }

    @api
    focus() {
        this.input?.focus();
    }

    get input() {
        return this.template.querySelector('lightning-input');
    }

    // ========== 表示 ==========
    get comboboxClass() {
        return `slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click${this.isOpen ? ' slds-is-open' : ''}`;
    }

    get ariaExpanded() {
        return String(this.isOpen);
    }

    get optionItems() {
        return this.options.map((option, index) => {
            const isActive = index === this.activeIndex;
            return {
                ...option,
                index,
                isActive: String(isActive),
                className:
                    'slds-media slds-listbox__option slds-listbox__option_entity slds-listbox__option_has-meta' +
                    (isActive ? ' slds-has-focus' : '')
            };
        });
    }

    // ========== 入力・検索 ==========
    handleInput(event) {
        this._value = event.detail.value;
        this.skipNextCommit = false;
        this.scheduleSearch();
    }

    scheduleSearch() {
        clearTimeout(this.searchTimer);
        const term = this._value.trim();
        if (!term) {
            this.searchSeq++;
            this.close();
            return;
        }
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.searchTimer = setTimeout(() => this.search(term), SEARCH_DELAY_MS);
    }

    async search(term) {
        const seq = ++this.searchSeq;
        try {
            const result = await searchBasyo({ prefix: term });
            if (seq !== this.searchSeq) {
                return;
            }
            this.options = result || [];
            this.activeIndex = -1;
            this.isOpen = this.hasFocus && this.options.length > 0;
        } catch (error) {
            // 候補の表示のみのため、取得できない場合は候補を表示しない（入力はそのまま使える）
            this.close();
        }
    }

    // ========== フォーカス ==========
    handleFocus() {
        this.hasFocus = true;
    }

    // フォーカスアウト：候補を閉じ、従来の lightning-input の blur と同じく commit する
    handleBlur() {
        this.hasFocus = false;
        clearTimeout(this.searchTimer);
        this.searchSeq++;
        this.close();
        if (this.skipNextCommit) {
            this.skipNextCommit = false;
            return;
        }
        this.commit();
    }

    // ========== 候補の選択 ==========
    handleDropdownMouseDown(event) {
        event.preventDefault();
    }

    handleOptionClick(event) {
        this.select(Number(event.currentTarget.dataset.index));
    }

    handleKeyDown(event) {
        if (!this.isOpen) {
            return;
        }
        const count = this.options.length;
        if (event.key === 'ArrowDown') {
            event.preventDefault();
            this.activeIndex = (this.activeIndex + 1) % count;
        } else if (event.key === 'ArrowUp') {
            event.preventDefault();
            this.activeIndex = this.activeIndex <= 0 ? count - 1 : this.activeIndex - 1;
        } else if (event.key === 'Enter' && this.activeIndex >= 0) {
            event.preventDefault();
            this.select(this.activeIndex);
        } else if (event.key === 'Escape') {
            event.preventDefault();
            this.close();
        }
    }

    // 選択した候補の従事場所No. を設定して commit する（フォーカスは入力欄に残る）
    select(index) {
        const option = this.options[index];
        if (!option) {
            return;
        }
        this._value = option.basyoNo || '';
        this.close();
        this.skipNextCommit = true;
        this.commit();
    }

    close() {
        this.isOpen = false;
        this.activeIndex = -1;
    }

    commit() {
        this.dispatchEvent(new CustomEvent('commit'));
    }

    disconnectedCallback() {
        clearTimeout(this.searchTimer);
    }
}
