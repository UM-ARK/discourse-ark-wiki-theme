import { on } from "@ember/modifier";
import { action } from "@ember/object";
import Component from "@glimmer/component";
import Composer from "discourse/models/composer";
import { i18n } from "discourse-i18n";
import { anonymousState } from "../lib/anonymous-edit";

// 只負責呈現匿名選項；狀態、草稿與附件限制由 ../lib/anonymous-edit 管理。
export default class ArkWikiAnonymousToggle extends Component {
  get model() {
    return this.args.outletArgs?.model;
  }

  get state() {
    return anonymousState(this.model);
  }

  // 原生儲存與匿名儲存期間都不容許改變選項，避免提交狀態與畫面不一致。
  get saving() {
    const model = this.model;
    return model?.loading === true || model?.composeState === Composer.SAVING || this.state?.pendingImages > 0;
  }

  @action
  toggle(event) {
    const state = this.state;
    if (!state || this.saving) {
      return;
    }

    state.enabled = event.target.checked;
  }

  <template>
    {{#if this.state}}
      <label class="ark-wiki-anonymous-toggle">
        <input
          type="checkbox"
          class="ark-wiki-anonymous-toggle__input"
          checked={{this.state.enabled}}
          disabled={{this.saving}}
          {{on "change" this.toggle}}
        />
        <span class="ark-wiki-anonymous-toggle__label">
          {{i18n (themePrefix "anonymous_toggle.label")}}
        </span>
        {{#if this.state.pendingImages}}
          <span role="status">
            {{i18n (themePrefix "anonymous_toggle.uploading")}}
          </span>
        {{/if}}
      </label>
    {{/if}}
  </template>
}
