import { on } from "@ember/modifier";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";

const MAX_NAME_LENGTH = 255;

// 分區端點由 discourse-ark-wiki 外掛提供，主題只負責對話框與請求。
export default class ArkWikiSectionModal extends Component {
  @tracked sections = [];
  @tracked currentSectionId = null;
  @tracked selected = null;
  @tracked query = "";
  @tracked loading = true;
  @tracked loadError = null;
  @tracked saving = false;
  @tracked saveError = null;
  @tracked addingSection = false;
  @tracked newSectionName = "";

  constructor(owner, args) {
    super(owner, args);
    this.load();
  }

  get sectionUrl() {
    return `/ark-wiki/topics/${this.args.model.topic.id}/section.json`;
  }

  get maxNameLength() {
    return MAX_NAME_LENGTH;
  }

  get trimmedNewName() {
    return this.newSectionName.trim();
  }

  get canDismiss() {
    return !this.saving;
  }

  get saveDisabled() {
    return this.loading || this.saving || !!this.loadError ||
      (this.addingSection
        ? !this.trimmedNewName
        : !this.selected || this.selected === this.currentSectionId);
  }

  get options() {
    return this.sections.map((section) => ({
      key: section.id,
      name: section.name,
      current: section.id === this.currentSectionId,
      selected: !this.addingSection && section.id === this.selected,
      auto: section.auto_index,
    }));
  }

  get filteredOptions() {
    const query = this.query.trim().toLocaleLowerCase();
    if (!query) {
      return this.options;
    }

    return this.options.filter((option) =>
      option.name.toLocaleLowerCase().includes(query)
    );
  }

  @action
  async load() {
    this.loading = true;
    this.loadError = null;
    this.saveError = null;

    try {
      const response = await ajax(this.sectionUrl);
      this.sections = response.sections.slice().sort((a, b) =>
        Number(b.id === response.current_section_id) - Number(a.id === response.current_section_id)
      );
      this.currentSectionId = response.current_section_id;
      this.selected = this.currentSectionId;
    } catch (error) {
      this.loadError =
        serverError(error) || i18n(themePrefix("section_modal.load_error"));
    } finally {
      this.loading = false;
    }
  }

  @action
  updateQuery(event) {
    this.query = event.target.value;
  }

  @action
  updateNewName(event) {
    this.newSectionName = event.target.value;
    this.saveError = null;
  }

  @action
  focusNewSection(element) {
    element?.focus?.();
  }

  @action
  handleNewNameKeydown(event) {
    if (event.isComposing || event.key !== "Enter") {
      return;
    }

    event.preventDefault();
    this.save();
  }

  @action
  select(event) {
    if (this.saving) {
      return;
    }

    this.selected = Number(event.target.value);
    this.addingSection = false;
    this.newSectionName = "";
    this.saveError = null;
  }

  @action
  startAdd() {
    if (this.saving) {
      return;
    }

    this.addingSection = true;
    this.saveError = null;
  }

  @action
  cancelAdd() {
    if (this.saving) {
      return;
    }

    this.addingSection = false;
    this.newSectionName = "";
    this.saveError = null;
  }

  @action
  async save() {
    if (this.saveDisabled) {
      return;
    }
    const payload = this.addingSection
      ? { new_section_name: this.trimmedNewName }
      : { section_id: this.selected };

    this.saving = true;
    this.saveError = null;

    let response;
    try {
      response = await ajax(this.sectionUrl, {
        type: "PUT",
        data: JSON.stringify(payload),
        contentType: "application/json; charset=utf-8",
        dataType: "json",
      });
    } catch (error) {
      this.saveError =
        serverError(error) || i18n(themePrefix("section_modal.save_error"));
      return;
    } finally {
      this.saving = false;
    }

    this.args.model?.onSaved?.(response);
    this.args.closeModal?.();
  }

  <template>
    <DModal
      @title={{i18n (themePrefix "section_modal.title")}}
      @subtitle={{@model.topic.title}}
      @closeModal={{@closeModal}}
      @bodyClass="ark-wiki-section-modal"
      @dismissable={{this.canDismiss}}
      @submitOnEnter={{false}}
    >
      <:body>
        {{#if this.loading}}
          <div
            class="ark-wiki-section-modal__loading"
            role="status"
            aria-live="polite"
          >
            <div class="spinner"></div>
            <span>{{i18n (themePrefix "section_modal.loading")}}</span>
          </div>
        {{else if this.loadError}}
          <div class="ark-wiki-section-modal__error" role="alert">
            <p class="ark-wiki-section-modal__error-text">
              {{this.loadError}}
            </p>
              <DButton
                class="btn-default ark-wiki-section-modal__retry"
                @action={{this.load}}
                @icon="arrow-rotate-right"
                @translatedLabel={{i18n (themePrefix "section_modal.retry")}}
              />
          </div>
        {{else}}
          <div class="ark-wiki-section-modal__search">
            <label
              class="ark-wiki-section-modal__search-label"
              for="ark-wiki-section-search"
            >
              {{i18n (themePrefix "section_modal.search_label")}}
            </label>
            <input
              id="ark-wiki-section-search"
              class="ark-wiki-section-modal__search-input"
              type="search"
              value={{this.query}}
              placeholder={{i18n
                (themePrefix "section_modal.search_placeholder")
              }}
              autocomplete="off"
              disabled={{this.saving}}
              {{on "input" this.updateQuery}}
            />
          </div>

          <div
            class="ark-wiki-section-modal__list"
            role="radiogroup"
            aria-label={{i18n (themePrefix "section_modal.list_label")}}
          >
            {{#each this.filteredOptions as |option|}}
              <label
                class="ark-wiki-section-modal__option {{if option.selected 'is-selected'}}"
              >
                <input
                  class="ark-wiki-section-modal__radio"
                  type="radio"
                  name="ark-wiki-section"
                  value={{option.key}}
                  checked={{option.selected}}
                  disabled={{this.saving}}
                  {{on "change" this.select}}
                />
                <span class="ark-wiki-section-modal__option-body">
                  <span class="ark-wiki-section-modal__option-name">
                    {{option.name}}
                  </span>
                </span>
                <span class="ark-wiki-section-modal__option-tags">
                  {{#if option.current}}
                    <span
                      class="ark-wiki-section-modal__tag is-current"
                    >{{i18n (themePrefix "section_modal.current")}}</span>
                  {{/if}}
                  {{#if option.auto}}
                    <span
                      class="ark-wiki-section-modal__tag is-auto"
                      title={{i18n (themePrefix "section_modal.auto_hint")}}
                    >{{i18n (themePrefix "section_modal.auto_badge")}}</span>
                  {{/if}}
                </span>
              </label>
            {{else}}
              <p class="ark-wiki-section-modal__empty">
                {{i18n (themePrefix "section_modal.empty")}}
              </p>
            {{/each}}
          </div>

          <div
            class="ark-wiki-section-modal__add {{if this.addingSection 'is-open'}}"
          >
            {{#if this.addingSection}}
              <label
                class="ark-wiki-section-modal__new-label"
                for="ark-wiki-section-new-name"
              >
                {{i18n (themePrefix "section_modal.new_section_label")}}
              </label>
              <div class="ark-wiki-section-modal__new-row">
                <input
                  id="ark-wiki-section-new-name"
                  class="ark-wiki-section-modal__new-input"
                  type="text"
                  value={{this.newSectionName}}
                  placeholder={{i18n
                    (themePrefix "section_modal.new_section_placeholder")
                  }}
                  maxlength={{this.maxNameLength}}
                  autocomplete="off"
                  disabled={{this.saving}}
                  {{didInsert this.focusNewSection}}
                  {{on "input" this.updateNewName}}
                  {{on "keydown" this.handleNewNameKeydown}}
                />
                <DButton
                  class="btn-flat ark-wiki-section-modal__cancel-add"
                  @action={{this.cancelAdd}}
                  @disabled={{this.saving}}
                  @translatedLabel={{i18n
                    (themePrefix "section_modal.cancel_add")
                  }}
                />
              </div>
              <p class="ark-wiki-section-modal__hint">
                {{i18n (themePrefix "section_modal.new_section_hint")}}
              </p>
            {{else}}
              <DButton
                class="btn-default ark-wiki-section-modal__add-button"
                @action={{this.startAdd}}
                @icon="plus"
                @disabled={{this.saving}}
                @translatedLabel={{i18n
                  (themePrefix "section_modal.add_section")
                }}
              />
            {{/if}}
          </div>

          {{#if this.saveError}}
            <p class="ark-wiki-section-modal__error-message" role="alert">
              {{this.saveError}}
            </p>
          {{/if}}
        {{/if}}
      </:body>

      <:footer>
        <DButton
          class="btn-primary ark-wiki-section-modal__save"
          @action={{this.save}}
          @isLoading={{this.saving}}
          @disabled={{this.saveDisabled}}
          @translatedLabel={{i18n (themePrefix "section_modal.save")}}
        />
        <DButton
          class="btn-flat ark-wiki-section-modal__cancel"
          @action={{@closeModal}}
          @disabled={{this.saving}}
          @translatedLabel={{i18n "cancel"}}
        />
      </:footer>
    </DModal>
  </template>
}

function serverError(error) {
  if (typeof error === "string" && error.trim()) {
    return error.trim();
  }

  for (const payload of [
    error?.jqXHR?.responseJSON,
    error?.responseJSON,
    error,
  ]) {
    const errors = payload?.errors;
    if (Array.isArray(errors)) {
      const first = errors.find(
        (item) => typeof item === "string" && item.trim()
      );
      if (first) {
        return first.trim();
      }
    }

    const message = payload?.error;
    if (typeof message === "string" && message.trim()) {
      return message.trim();
    }
  }

  return null;
}
